-- Plot assignment (src/server/Plots.luau against the fakes) and where the plot ring stands
-- (the placement block of src/server/World.luau, run as it is).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local Fakes = require("./helpers/fakes")
local Catalog = require("../src/shared/Catalog")
local Layout = require("../src/shared/Layout")
local UiLayout = require("../src/shared/UiLayout")
local Rules = require("../src/shared/Rules")

local PLOTS = Catalog.constants.plotCount

---------------------------------------------------------------- fake plots
local function instance(props)
	local attributes = {}
	local i = props or {}
	function i.GetAttribute(_self, name)
		return attributes[name]
	end
	function i.SetAttribute(_self, name, value)
		attributes[name] = value
	end
	function i.IsDescendantOf()
		return true
	end
	function i.IsA()
		return true
	end
	return i
end

local function makePlot(index)
	local platform = instance({
		Size = { X = 56, Y = 2, Z = 36 },
		CFrame = {
			PointToObjectSpace = function(_self, p)
				return p
			end,
		},
	})
	local model = instance()
	model:SetAttribute("PlotIndex", index)
	function model.GetDescendants()
		return {}
	end
	function model.FindFirstChild(_self, name)
		return if name == "Platform" then platform else nil
	end
	function model.GetPivot()
		return setmetatable({}, {
			__mul = function()
				return setmetatable({ name = "plot" }, getmetatable(model:GetPivot()))
			end,
		})
	end
	return model
end

-- A world with Data running and Plots loaded. `built = false` leaves the plots out until build().
local function setup(options)
	options = options or {}
	local w = Fakes.new()
	w.Data.start()
	local plots = {}
	local handlers = {}
	local teleports = {}
	function w.build()
		for i = 1, PLOTS do
			table.insert(plots, makePlot(i))
		end
	end
	if options.built ~= false then
		w.build()
	end
	local cframeMeta = {
		__mul = function(a)
			return a
		end,
	}
	local travel = {
		go = function(_player, target, options)
			if w.travelReason then
				return false, w.travelReason
			end
			w.how = options
			table.insert(teleports, options.via)
			table.insert(teleports, target)
			return true
		end,
	}
	local services = {
		Siblings = { Travel = travel },
		CollectionService = {
			GetTagged = function(_self, name)
				return if name == "Plot" then plots else {}
			end,
			HasTag = function()
				return false
			end,
		},
		ReplicatedStorage = { Shared = { Catalog = Catalog, Rules = Rules, Layout = Layout } },
		Remotes = {
			handle = function(name, f)
				handlers[name] = f
			end,
		},
	}
	local globals = {
		workspace = {},
		CFrame = {
			new = function(x, y, z)
				return setmetatable({ x = x, y = y, z = z }, cframeMeta)
			end,
			Angles = function()
				return setmetatable({}, cframeMeta)
			end,
		},
		require = function(m)
			return m
		end,
	}
	local source = process.env.PLOTS_SRC or "src/server/Plots.luau" -- for mutation checks on a copy
	local Plots = w.load(source, services, globals)
	w.teleports, w.plots = teleports, plots
	Plots.start()
	w.Plots = Plots

	-- Makes reading plot `index`'s cubes throw.
	function w.breakPlot(index)
		plots[index].GetDescendants = function()
			error("broken plot")
		end
	end

	-- The owner names written on the plots, by index.
	function w.owners()
		local out = {}
		for i, plot in plots do
			out[i] = plot:GetAttribute("OwnerName")
		end
		return out
	end
	function w.plotsOf(player)
		local out = {}
		for i = 1, PLOTS do
			if w.owners()[i] == player.Name then
				table.insert(out, i)
			end
		end
		return out
	end
	-- Nobody holds two plots and no plot names someone who has left.
	function w.check(present)
		local names = {}
		for _, p in present do
			names[p.Name] = true
		end
		local held = {}
		local count = 0
		for _, name in w.owners() do
			if held[name] then
				error(name .. " holds two plots", 0)
			end
			if not names[name] then
				error(name .. " owns a plot but has left", 0)
			end
			held[name] = true
			count += 1
		end
		return count
	end
	return w
end

local function joinMany(w, from, to)
	local players = {}
	for id = from, to do
		table.insert(players, w.join(id))
	end
	return players
end

-- A gate's footprint in its own frame (the store gate, which covers the built one too): half
-- its width, how far it reaches out to the rim and in toward the station centre.
local GATE_HALF, GATE_BACK, GATE_FRONT = 15.3, 5, 14.1

local function toGate(gate, x, z)
	local a = math.rad(gate.angle)
	local dx, dz = x - gate.pos.x, z - gate.pos.z
	local outward = dx * math.cos(a) + dz * math.sin(a)
	local deep = math.max(outward - GATE_BACK, -outward - GATE_FRONT, 0)
	local across = math.max(math.abs(dz * math.cos(a) - dx * math.sin(a)) - GATE_HALF, 0)
	return math.sqrt(deep * deep + across * across)
end

---------------------------------------------------------------- placement block
local worldSource = fs.readFile("src/server/World.luau")

local function placementBlock()
	local block = string.match(worldSource, "%-%- BEGIN plot placement.-\n(.-)%-%- END plot placement")
	return assert(block, "World.luau has no plot placement block")
end

local function placement()
	local block = placementBlock()
		.. [[
return {
	flightClearance = flightClearance, plotAngleOffset = plotAngleOffset, segmentToBox = segmentToBox,
	pointToSegment = pointToSegment, lampSpots = lampSpots, cubeSpot = cubeSpot, width = PLOT_W,
	depth = PLOT_D, walkwayWidth = WALKWAY_W, walkwayFrom = WALKWAY_FROM, lampCount = LAMP_COUNT,
	lampRadius = LAMP_RADIUS,
}]]
	return luau.load(luau.compile(block), { debugName = "placement", environment = setmetatable(
		{ Catalog = Catalog },
		{ __index = getfenv() }
	) })()
end

-- Runs World's own buildPlot / buildPlotsInner with stand-ins that record what they are asked to make.
-- `plated`: the pedestals' material variant is there.
local function buildAllPlots(plated)
	local builders = string.match(worldSource, "(%-%- One plot: a platform on the ring.-)%-%- One plot failing")
	assert(builders, "World.luau has no plot builders")
	local made = {}
	local anything
	anything = setmetatable({}, {
		__index = function()
			return anything
		end,
		__call = function()
			return anything
		end,
		__mul = function()
			return anything
		end,
	})
	local function thing(name)
		local i = { Name = name, attributes = {}, tags = {} }
		function i.SetAttribute(_self, key, value)
			i.attributes[key] = value
		end
		table.insert(made, i)
		return i
	end
	local env = {
		Layout = Layout,
		Catalog = Catalog,
		M = anything,
		CFrame = anything,
		Color3 = anything,
		C = function()
			return anything
		end,
		Vector3 = {
			new = function()
				return anything
			end,
		},
		V = function(v)
			return { X = v.x, Y = v.y, Z = v.z }
		end,
		Instance = {
			new = function()
				return thing("Model")
			end,
		},
		part = function(_parent, _cf, _size, _color, _material, o)
			return thing(o and o.name)
		end,
		upCyl = function(_parent, _cf, _h, _d, _color, _material, o)
			return thing(o and o.name)
		end,
		anchor = function()
			return thing("anchor")
		end,
		folder = function()
			return thing("Plots")
		end,
		sign = function() end,
		prompt = function() end,
		storePlate = function()
			return if plated then "StorePlate" else nil
		end,
		tag = function(inst, name, attributes)
			inst.tags[name] = true
			for key, value in attributes or {} do
				inst.attributes[key] = value
			end
		end,
	}
	local chunk = placementBlock() .. builders .. "return buildPlotsInner"
	local build = luau.load(luau.compile(chunk), {
		debugName = "plotBuild",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	build(thing("root"))
	return made
end

---------------------------------------------------------------- trading area
-- Runs World's own trading area builders with stand-ins that record what they are asked to make.
-- `broken` makes the ring throw.
local function buildTradingArea(broken)
	local chunk = string.match(worldSource, "(%-+ trading area\n.-)%-%- BEGIN plot placement")
	assert(chunk, "World.luau has no trading area block")
	local made = { rings = {}, signs = {}, warnings = {} }
	local env = {
		Layout = Layout,
		M = { Neon = "Neon" },
		C = function()
			return "colour"
		end,
		V = function(v)
			return { X = v.x, Y = v.y, Z = v.z }
		end,
		CFrame = {
			new = function(x, y, z)
				return { x = x, y = y, z = z }
			end,
		},
		folder = function()
			return "TradingArea"
		end,
		ring = function(_parent, cf, radius, _count, _segLen, _h, thick, _color, _material, o)
			if broken then
				error("no parts today")
			end
			table.insert(made.rings, { x = cf.x, y = cf.y, z = cf.z, radius = radius, thick = thick, deco = o.deco })
		end,
		anchor = function(_parent, cf)
			return { cf = cf }
		end,
		place = function() end, -- no store models
		sign = function(adornee, text)
			table.insert(made.signs, { text = text, x = adornee.cf.x, y = adornee.cf.y, z = adornee.cf.z })
		end,
		warn = function(text)
			table.insert(made.warnings, text)
		end,
	}
	local build = luau.load(luau.compile(chunk .. "return buildTradingArea, TRADING_RADIUS"), {
		debugName = "tradingArea",
		environment = setmetatable(env, { __index = getfenv() }),
	})
	local run, radius = build()
	run("station")
	made.radius = radius
	return made
end

return function(t)
	t.describe("Trading area", function()
		local S = Layout.station

		t.it("is one walk-through floor ring with a sign over it", function()
			local made = buildTradingArea()
			t.expect(#made.rings).toBe(1)
			local ring = made.rings[1]
			t.expect(ring.deco).toBe(true) -- no collision, and rays pass through
			t.expect(ring.y > S.deckTopY and ring.y < S.deckTopY + 1).toBe(true)
			t.expect(ring.radius + ring.thick / 2 <= made.radius).toBe(true)
			t.expect(#made.signs).toBe(1)
			t.expect(made.signs[1].text).toBe("TRADING AREA")
			t.expect(made.signs[1].x).toBe(ring.x)
			t.expect(made.signs[1].z).toBe(ring.z)
			local station = string.match(worldSource, "local function buildStation.-\nend\n")
			t.expect(string.find(station, "buildTradingArea(st)", 1, true) ~= nil).toBe(true)
		end)

		t.it("does not stop the station when it cannot be built", function()
			local made = buildTradingArea(true)
			t.expect(#made.warnings).toBe(1)
		end)

		t.it("stands clear of everything else on the deck", function()
			local made = buildTradingArea()
			local P = placement()
			local offset = P.plotAngleOffset(Layout)
			local ring = made.rings[1]
			local ax, az, r = ring.x, ring.z, made.radius
			local function away(x, z)
				return math.sqrt((ax - x) ^ 2 + (az - z) ^ 2)
			end
			local zone = S.auraZone
			local free = {
				gate = math.huge,
				shop = math.huge,
				lamp = math.huge,
				zone = away(zone.center.x, zone.center.z) - zone.radius - r,
				-- World's buildAuraShopKiosk spot, radius 4.5
				kiosk = away(
					zone.center.x + math.sin(math.rad(55)) * (zone.radius + 4),
					zone.center.z + math.cos(math.rad(55)) * (zone.radius + 4)
				) - 4.5 - r,
				spawnPad = away(S.center.x, S.center.z) - S.pad.radius - r,
				pillar = math.huge,
				walkway = P.walkwayFrom - (away(S.center.x, S.center.z) + r),
				walkToGate = math.huge,
				walkToShop = math.huge,
			}
			for _, g in S.gates do
				free.gate = math.min(free.gate, toGate(g, ax, az) - r)
				free.walkToGate = math.min(free.walkToGate,
					P.pointToSegment(ax, az, S.center.x, S.center.z, g.pos.x, g.pos.z) - r)
			end
			for _, shop in S.shops do
				free.shop = math.min(free.shop, away(shop.pos.x, shop.pos.z) - 12.5 - r)
				free.walkToShop = math.min(free.walkToShop,
					P.pointToSegment(ax, az, S.center.x, S.center.z, shop.pos.x, shop.pos.z) - r)
			end
			for _, lamp in P.lampSpots(Layout, offset) do
				free.lamp = math.min(free.lamp, away(lamp.x, lamp.z) - 0.85 - r)
			end
			for i = 0, 3 do -- the pillars round the spawn, radius 20
				local a = i / 4 * math.pi * 2 + math.pi / 4
				free.pillar = math.min(free.pillar, away(math.cos(a) * 20, math.sin(a) * 20) - 1.1 - r)
			end
			if process.env.PLOT_REPORT then
				for what, d in free do
					print("trading area free of", what, d)
				end
			end
			for what, d in free do
				if d < 5 then
					error("the trading area is " .. d .. " studs from the " .. what, 0)
				end
			end
		end)
	end)

	t.describe("Plot assignment", function()
		t.it("gives the waiting 13th player one plot when two leave one after the other", function()
			local w = setup()
			local first = joinMany(w, 1, PLOTS)
			w.settle()
			local late = w.join(13)
			w.advance(5)
			w.leave(first[3])
			w.advance(5)
			w.leave(first[7])
			w.advance(5)
			t.expect(#w.plotsOf(late)).toBe(1)
			t.expect(w.plotsOf(late)[1]).toBe(3)
			w.leave(late)
			w.advance(5)
			local present = {}
			for i, p in first do
				if i ~= 3 and i ~= 7 then
					table.insert(present, p)
				end
			end
			t.expect(w.check(present)).toBe(10)
			t.expect(#w.errors).toBe(0)
		end)

		t.it("gives one plot to a player who is loaded before the plots are built", function()
			local w = setup({ built = false })
			local p = w.join(1)
			w.advance(3)
			t.expect(w.Data.get(p) ~= nil).toBe(true)
			w.build()
			w.advance(3)
			t.expect(#w.plotsOf(p)).toBe(1)
			t.expect(w.check({ p })).toBe(1)
		end)

		t.it("still serves a player whose plot frees long after joining", function()
			local w = setup()
			local first = joinMany(w, 1, PLOTS)
			w.settle()
			local late = w.join(13)
			w.advance(70)
			t.expect(#w.plotsOf(late)).toBe(0)
			w.leave(first[1])
			t.expect(w.plotsOf(late)[1]).toBe(1)
		end)

		t.it("frees nothing twice when a player leaves before loading and rejoins", function()
			local w = setup()
			w.store.latency = function()
				return 5
			end
			local p = w.join(1)
			w.leave(p)
			w.settle()
			t.expect(w.check({})).toBe(0)
			local again = w.join(1)
			w.advance(20)
			t.expect(#w.plotsOf(again)).toBe(1)
			t.expect(w.check({ again })).toBe(1)
			t.expect(#w.errors).toBe(0)
		end)

		t.it("leaves one plot to a player who joins again while his old session is still open", function()
			local w = setup()
			local old = w.join(7)
			w.advance(1)
			t.expect(#w.plotsOf(old)).toBe(1)
			local again = w.join(7)
			w.advance(5)
			t.expect(old.Parent).toBeNil()
			t.expect(#w.plotsOf(again)).toBe(1) -- both have the same name
		end)

		t.it("never gives a waiting player a plot after they leave", function()
			local w = setup()
			local first = joinMany(w, 1, PLOTS)
			local late = w.join(13)
			w.advance(2)
			w.leave(late)
			w.leave(first[2])
			w.advance(5)
			t.expect(#w.plotsOf(late)).toBe(0)
		end)

		t.it("hands all twelve plots over when twelve leave and twelve join", function()
			local w = setup()
			local first = joinMany(w, 1, PLOTS)
			w.settle()
			local second = joinMany(w, 101, 100 + PLOTS)
			w.advance(2)
			for _, p in first do
				w.leave(p)
			end
			w.advance(5)
			t.expect(w.check(second)).toBe(PLOTS)
			for _, p in second do
				t.expect(#w.plotsOf(p)).toBe(1)
			end
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("Plot cubes", function()
		t.it("of the second row come one by one with the ascensions, all with the pass, and go with the owner", function()
			local w = setup()
			local parts = {}
			for k = 7, 12 do
				for name, solid in { cube = false, pedestal = true } do
					local part = instance({ Transparency = 1, CanCollide = false })
					part:SetAttribute("Row2", true)
					part:SetAttribute("Cube", k)
					part:SetAttribute("ShownT", if name == "cube" then 0.6 else 0)
					part:SetAttribute("Solid", solid)
					parts[name .. k] = part
				end
			end
			w.plots[1].GetDescendants = function()
				local list = {}
				for _, part in parts do
					table.insert(list, part)
				end
				return list
			end
			local function shown()
				local out = {}
				for k = 7, 12 do
					local cube, pedestal = parts["cube" .. k], parts["pedestal" .. k]
					t.expect(cube.Transparency).toBe(if pedestal.CanCollide then 0.6 else 1)
					t.expect({ pedestal.Transparency, pedestal.CanQuery == true, cube.CanCollide }).toEqual({ if pedestal.CanCollide then 0 else 1, pedestal.CanCollide, false })
					if pedestal.CanCollide then
						table.insert(out, k)
					end
				end
				return out
			end
			local player = w.join(1)
			w.settle()
			t.expect(w.plotsOf(player)).toEqual({ 1 })
			local profile = w.Data.get(player)
			for ascension, cubes in { [0] = {}, { 7 }, { 7, 8 }, { 7, 8, 9 }, { 7, 8, 9 } } do
				profile.ascension = ascension
				w.Data.changed(player)
				t.expect(shown()).toEqual(cubes)
			end
			profile.passes.cubes = true
			w.Data.changed(player)
			t.expect(shown()).toEqual({ 7, 8, 9, 10, 11, 12 })
			w.leave(player)
			w.advance(1)
			t.expect(shown()).toEqual({})
		end)
	end)

	t.describe("Plot errors", function()
		t.it("keeps serving others and keeps retrying when setting up one plot throws", function()
			local w = setup({ built = false })
			local a, b = w.join(1), w.join(2)
			w.advance(2)
			w.build()
			w.breakPlot(1)
			w.advance(3)
			t.expect(#w.plotsOf(a)).toBe(1)
			t.expect(#w.plotsOf(b)).toBe(1)
			t.expect(#w.warnings > 0).toBe(true)
			-- the retry loop must still start for someone who has to wait later
			local others = joinMany(w, 3, PLOTS)
			local late = w.join(50)
			w.advance(2)
			w.leave(others[1])
			w.advance(3)
			t.expect(#w.plotsOf(late)).toBe(1)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("Plot reach and travel", function()
		local function at(x, y, z, trusted)
			local w = setup()
			if trusted then
				w.Flight.position = function()
					return trusted
				end
			end
			local p = w.join(1)
			w.settle()
			p.Character = {
				FindFirstChild = function()
					return { Position = { X = x, Y = y, Z = z } }
				end,
			}
			local _, reason = w.Plots.clear(p, 1)
			return reason
		end

		t.it("counts every corner of the platform and a margin around it", function()
			t.expect(at(28, 4, -18)).toBeNil()
			t.expect(at(-28, 4, 18)).toBeNil()
			t.expect(at(37, 4, 0)).toBeNil()
			t.expect(at(39, 4, 0)).toBe("too_far")
			t.expect(at(0, 4, -29)).toBe("too_far")
			t.expect(at(0, 60, 0)).toBe("too_far")
		end)
		t.it("goes by where the server takes the player to be, not by what the client says", function()
			t.expect(at(0, 4, 0, { X = 500, Y = 4, Z = 0 })).toBe("too_far")
			t.expect(at(500, 4, 0, { X = 0, Y = 4, Z = 0 })).toBeNil()
		end)

		t.it("sets the fall return to the station before travelling to the plot", function()
			local w = setup()
			local p = w.join(1)
			w.settle()
			t.expect(w.Plots.goTo(p)).toBe(true)
			t.expect(#w.teleports).toBe(2)
			-- the first stop must be where Flight counts it as standing on the station pad
			local padTop = tonumber(string.match(worldSource, 'PlanetId = "station", TopY = (%d+)'))
			local flight = fs.readFile("src/server/Flight.luau")
			local band = tonumber(string.match(flight, "local PAD_BAND = (%d+)"))
			local below = tonumber(string.match(flight, "pos%.Y >= top %- (%d+) and pos%.Y <= top %+ PAD_BAND"))
			t.expect(w.teleports[1].y >= padTop - below and w.teleports[1].y <= padTop + band).toBe(true)
			t.expect(w.teleports[1].y > padTop).toBe(true) -- above the pad, not inside it
			t.expect(w.teleports[2].name).toBe("plot")
			t.expect(w.teleports[1].x).toBe(Layout.station.pad.pos.x)
			t.expect(w.teleports[1].z).toBe(Layout.station.pad.pos.z)
		end)

		t.it("turns the camera on arrival, wherever it looked, so that the panel is before it and shows its prompt", function()
			local w = setup()
			local p = w.join(1)
			w.settle()
			w.Plots.goTo(p)
			local at, panel = Layout.plotArrival, Layout.plotPanel
			t.expect({ w.how.turn, w.how.tilt }).toEqual({ true, at.tilt })
			-- how many degrees beside the middle of the view it stands, for a camera so far behind the player
			local a = math.rad(at.turn)
			for _, behind in { 0, 12.5, 30 } do
				local x, z = panel.x - at.x + behind * math.sin(a), panel.z - at.z + behind * math.cos(a)
				local beside = math.deg(math.atan2(x, z)) - at.turn
				t.expect(beside > 3 and beside < 35).toBe(true) -- 4:3 shows 43 to each side
			end
			t.expect(math.sqrt((panel.x - at.x) ^ 2 + 4 ^ 2 + (panel.z - at.z) ^ 2) < panel.reach - 1).toBe(true)
			t.expect(math.abs(at.x) < 4 or at.z > -18).toBe(true) -- on the walkway or the platform
			-- in first person, where it stands furthest to the left, it is not behind the menu's second column
			local right, ahead = panel.x - at.x, panel.z - at.z
			local side, deep = right * math.cos(a) - ahead * math.sin(a), right * math.sin(a) + ahead * math.cos(a)
			for _, screen in { { 1280, 720, false }, { 1920, 1080, false }, { 1024, 768, false }, { 900, 560, false }, { 800, 600, false }, { 1024, 768, true }, { 1180, 820, true }, { 1366, 1024, true }, { 1000, 700, true }, { 800, 360, true }, { 640, 360, true } } do
				for _, setting in { 0.9, 1, 1.15 } do
					local view = UiLayout.view(screen[1], screen[2], screen[3], setting)
					local half = screen[2] / 2 / math.tan(math.rad(35)) -- the camera sees 70 degrees from top to bottom
					local x = screen[1] / 2 - (side + 0.7) / deep * half -- three quarters of it are to the right of this
					for id, box in UiLayout.boxes(view, { menu = 6 }) do
						if view.kind ~= "phone" and string.find(id, "^menu") then
							local free = x - (box.x + box.w) * view.scale
							t.expect(if free > 0 then "free" else `{screen[1]}x{screen[2]} at {setting}: {id} hides {-free} of it`).toBe("free")
						end
					end
					t.expect(x > 0).toBe(true)
				end
			end
		end)

		t.it("says why somebody cannot travel to the plot", function()
			local w = setup()
			local p = w.join(1)
			w.settle()
			w.travelReason = "busy"
			local ok, reason = w.Plots.goTo(p)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("busy")
		end)
	end)

	t.describe("Plot placement", function()
		local P = placement()
		local offset, margin = P.plotAngleOffset(Layout)
		local ring = Layout.station.plotRing

		if process.env.PLOT_REPORT then
			print("offset", offset, "margin", margin)
			for _, o in { 15, 18, 18.5, 19 } do
				print("  at", o, P.flightClearance(Layout, o))
			end
		end

		t.it("measures a segment against a box", function()
			t.expect(P.segmentToBox(-10, 0, 10, 0, 1, 1)).toBe(0)
			t.expect(P.segmentToBox(-10, 3, 10, 3, 1, 1)).toBeCloseTo(2)
			t.expect(P.segmentToBox(4, 5, 4, 9, 1, 1)).toBeCloseTo(5)
		end)

		t.it("keeps all real flight lines at least 1.5 studs from every platform and pedestal", function()
			t.expect(margin >= 1.5).toBe(true) -- 1.87 when written
			t.expect(P.flightClearance(Layout, offset)).toBeCloseTo(margin)
		end)

		-- The walkways start at WALKWAY_FROM and run outwards, so anything wholly inside that radius
		-- cannot touch one, at any ring offset.
		t.it("keeps the walkways outside every building on the deck", function()
			local S = Layout.station
			local function radius(x, z)
				return math.sqrt((x - S.center.x) ^ 2 + (z - S.center.z) ^ 2)
			end
			local farthest = {}
			local gates = 0
			for _, g in S.gates do
				gates = math.max(gates, math.sqrt((radius(g.pos.x, g.pos.z) + GATE_BACK) ^ 2 + GATE_HALF ^ 2))
			end
			farthest.gates = gates
			farthest.shops = 0
			for _, shop in S.shops do
				farthest.shops = math.max(farthest.shops, radius(shop.pos.x, shop.pos.z) + 12.5)
			end
			-- the Aura Shop (radius 4.5) stands 4 studs outside the zone ring
			farthest.auraZone = radius(S.auraZone.center.x, S.auraZone.center.z) + S.auraZone.radius + 9
			farthest.lamps = P.lampRadius + 0.85
			if process.env.PLOT_REPORT then
				print("farthest", farthest.gates, farthest.shops, farthest.auraZone, farthest.lamps)
			end
			for what, r in farthest do
				if r >= P.walkwayFrom then
					error(what .. " reaches radius " .. r, 0)
				end
			end
			t.expect(ring.radius - P.depth / 2 > S.deckRadius).toBe(true)
		end)

		t.it("stands every lamp well to the side of every walkway and off both flight lines", function()
			local S = Layout.station
			local nearestWalkway, nearestLine = math.huge, math.huge
			local to = ring.radius - P.depth / 2 + 2 -- World's walkway end
			for _, lamp in P.lampSpots(Layout, offset) do
				local x, z = lamp.x, lamp.z
				for w = 0, ring.count - 1 do
					local b = math.rad(offset + w * 360 / ring.count)
					local d = P.pointToSegment(x - S.center.x, z - S.center.z, math.cos(b) * P.walkwayFrom,
						math.sin(b) * P.walkwayFrom, math.cos(b) * to, math.sin(b) * to)
					nearestWalkway = math.min(nearestWalkway, d)
				end
				for _, gate in S.gates do
					local planet = Layout.planets[gate.planetId]
					if planet then
						nearestLine = math.min(nearestLine,
							P.pointToSegment(x, z, gate.pos.x, gate.pos.z, planet.center.x, planet.center.z))
					end
				end
			end
			if process.env.PLOT_REPORT then
				print("lamps: nearest walkway axis", nearestWalkway, "nearest flight line", nearestLine)
			end
			t.expect(nearestWalkway >= P.walkwayWidth / 2 + 5).toBe(true)
			t.expect(nearestLine >= 5).toBe(true)
		end)

		t.it("stands no lamp inside a gate, a shop, the Aura Zone or its shop", function()
			local S = Layout.station
			local zone = S.auraZone
			local kiosk = { -- World's buildAuraShopKiosk spot: 4 studs outside the ring at 55 degrees
				x = zone.center.x + math.sin(math.rad(55)) * (zone.radius + 4),
				z = zone.center.z + math.cos(math.rad(55)) * (zone.radius + 4),
			}
			local free = { gate = math.huge, shop = math.huge, zone = math.huge, kiosk = math.huge }
			for _, lamp in P.lampSpots(Layout, offset) do
				local x, z = lamp.x, lamp.z
				for _, g in S.gates do
					free.gate = math.min(free.gate, toGate(g, x, z) - 0.85)
				end
				for _, shop in S.shops do
					local d = math.sqrt((x - shop.pos.x) ^ 2 + (z - shop.pos.z) ^ 2)
					free.shop = math.min(free.shop, d - 12.5 - 0.85)
				end
				free.zone = math.min(free.zone,
					math.sqrt((x - zone.center.x) ^ 2 + (z - zone.center.z) ^ 2) - zone.radius - 0.85)
				free.kiosk = math.min(free.kiosk, math.sqrt((x - kiosk.x) ^ 2 + (z - kiosk.z) ^ 2) - 4.5 - 0.85)
			end
			if process.env.PLOT_REPORT then
				print("lamps free of: gate", free.gate, "shop", free.shop, "zone", free.zone, "kiosk", free.kiosk)
			end
			for what, d in free do
				if d <= 0 then
					error("a lamp stands in the " .. what, 0)
				end
			end
		end)

		t.it("leaves out every lamp that would show in the middle of a gate", function()
			local S = Layout.station
			local lamps = P.lampSpots(Layout, offset)
			t.expect(#lamps).toBe(P.lampCount) -- with the gates where they are, none does
			for _, lamp in lamps do
				local dx, dz = lamp.x - S.center.x, lamp.z - S.center.z
				for _, gate in S.gates do
					local g = math.rad(gate.angle)
					if dx * math.cos(g) + dz * math.sin(g) > 0 then
						t.expect(math.abs(dx * math.sin(g) - dz * math.cos(g)) >= 5).toBe(true)
					end
				end
			end
		end)

		t.it("places the deck lamps with the same function", function()
			local station = string.match(worldSource, "local function buildStation.-%-%- spawn pad")
			t.expect(string.find(station, "in lampSpots(Layout, (plotAngleOffset(Layout)))", 1, true) ~= nil).toBe(true)
			t.expect(string.find(station, "lampAngle", 1, true)).toBeNil()
		end)

		t.it("builds every cube on every plot, the cubes-pass row hidden", function()
			local cubes = {}
			for _, inst in buildAllPlots() do
				if inst.tags.PlotCube then
					local plot, k = inst.attributes.PlotIndex, inst.attributes.Cube
					cubes[plot] = cubes[plot] or {}
					t.expect(cubes[plot][k]).toBeNil()
					cubes[plot][k] = inst
				end
			end
			t.expect(#cubes).toBe(Catalog.constants.plotCount)
			for _, plot in cubes do
				t.expect(#plot).toBe(Catalog.constants.plotCubesPass)
				for k, cube in plot do
					t.expect(cube.attributes.Row2 == true).toBe(k > Catalog.constants.plotCubes)
				end
			end
		end)

		t.it("shows one plain pedestal per cube, the second row hidden", function()
			local pedestals = 0
			for _, inst in buildAllPlots() do
				local name = inst.Name or ""
				t.expect(string.match(name, "^PedestalArt")).toBe(nil)
				if string.match(name, "^Pedestal%d+$") then
					pedestals += 1
					if inst.attributes.Row2 then
						t.expect(inst.attributes.ShownT).toBe(0)
						t.expect(inst.attributes.Solid).toBe(true)
						t.expect(inst.attributes.Cube).toBe(tonumber(string.match(name, "%d+$")))
					end
				end
			end
			t.expect(pedestals).toBe(Catalog.constants.plotCount * Catalog.constants.plotCubesPass)
		end)

		t.it("plates the pedestals only when the material is there", function()
			for _, plated in { true, false } do
				for _, inst in buildAllPlots(plated) do
					if string.match(inst.Name or "", "^Pedestal%d+$") then
						t.expect(inst.MaterialVariant).toBe(if plated then "StorePlate" else nil)
					end
				end
			end
		end)

		t.it("keeps all the cubes inside the platform", function()
			for k = 1, Catalog.constants.plotCubesPass do
				local x, z = P.cubeSpot(k)
				t.expect(math.abs(x) + 3.5 <= P.width / 2 and math.abs(z) + 3.5 <= P.depth / 2).toBe(true)
			end
		end)
	end)
end

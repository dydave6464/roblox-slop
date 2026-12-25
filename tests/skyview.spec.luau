-- SkyView: where a far planet's stand-in goes, when it fades, and the module run against
-- stand-ins for the camera and the instances.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Layout = require("../src/shared/Layout")
local Assets = require("../src/shared/Assets")
local Outlands = require("../src/shared/Outlands")
local PlanetLooks = require("../src/shared/PlanetLooks")
local FarShape = require("../src/shared/FarShape")
local wide = require("./helpers/wide")

local V3, CF = roblox.Vector3, roblox.CFrame

local function signal()
	local s = { handlers = {} }
	function s.Connect(_self, fn)
		table.insert(s.handlers, fn)
	end
	function s.fire(...)
		for _, fn in s.handlers do
			fn(...)
		end
	end
	return s
end

local function load(options)
	options = options or {}
	local w = { parts = {}, welds = {}, glows = {}, moves = 0, sky = {}, tagged = {}, added = {}, removed = {}, render = signal() }
	-- the far land: which planets have it (true, or how far away it ends), and its own distance rule
	w.lands = {}
	w.threads = {}
	w.level = options.level or 10 -- the graphics level, 0 for Automatic
	local FarLand = {
		step = function() end,
		reach = function()
			return ({ 480, 780, 1150, 1550 })[math.clamp(w.level, 1, 4)], w.level > 0
		end,
		prepare = function(unlocked)
			w.unlocked = unlocked
		end,
		has = function(id)
			return w.lands[id] ~= nil
		end,
		deep = function(id)
			return tonumber(w.lands[id]) or 0
		end,
		edge = function(at, center, radius)
			return math.max(0, V3.new(at.X - center.X, 0, at.Z - center.Z).Magnitude - radius)
		end,
	}
	w.camera = { CFrame = CF.new(options.at or V3.new(0, 510, 0)) }
	local function signalOf(list, tag)
		list[tag] = list[tag] or signal()
		return list[tag]
	end
	local services = {
		CollectionService = {
			GetTagged = function(_, tag)
				return w.tagged[tag] or {}
			end,
			GetInstanceAddedSignal = function(_, tag)
				return signalOf(w.added, tag)
			end,
			GetInstanceRemovedSignal = function(_, tag)
				return signalOf(w.removed, tag)
			end,
		},
		ReplicatedStorage = {
			WaitForChild = function()
				return {
					WaitForChild = function(_, name)
						return name
					end,
				}
			end,
		},
		RunService = { RenderStepped = w.render },
		ContentProvider = {
			-- like the engine: only an instance's pictures load, never a bare id; it reports the sun and
			-- the moon too, and may spell an id in another way. `missing` fails for `until_` tries.
			PreloadAsync = function(_, list, callback)
				w.tries = (w.tries or 0) + 1
				local i = 0
				for _, id in Assets.sky.faces do
					i += 1
					local gone = i == options.missing and w.tries <= (options.until_ or math.huge)
					local ok = not gone and type(list[1]) == "table" and list[1].ClassName == "Sky"
					local name = if i % 2 == 0 then "http://www.roblox.com/asset/?id=" .. string.match(id, "%d+") else id
					callback(name, if ok then roblox.Enum.AssetFetchStatus.Success else roblox.Enum.AssetFetchStatus.Failure)
				end
				for _, extra in { "rbxasset://sky/sun.jpg", "rbxassetid://6444320592" } do
					callback(extra, roblox.Enum.AssetFetchStatus.Success)
				end
			end,
		},
		Lighting = {
			WaitForChild = function()
				return w.sky
			end,
		},
		UserInputService = { TouchEnabled = options.touch or false },
	}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		require = function(name)
			return assert(({ Layout = options.layout or Layout, Assets = Assets, Outlands = Outlands, PlanetLooks = PlanetLooks, FarShape = FarShape, FarLand = FarLand, State = { get = function() return w.profile end } })[name], "unexpected module " .. tostring(name))
		end,
		workspace = { CurrentCamera = w.camera },
		script = { Parent = { WaitForChild = function(_, name) return name end } },
		Instance = {
			new = function(class)
				local values = { ClassName = class }
				local inst = setmetatable({}, {
					__index = values,
					__newindex = function(_, key, value)
						if key == "Position" then
							w.moves += 1
						elseif key == "Size" then
							w.sizes = (w.sizes or 0) + 1
						end
						values[key] = value
					end,
				})
				if class == "ImageLabel" then
					table.insert(w.glows, inst)
				elseif class == "Part" then
					table.insert(w.parts, inst)
				elseif class == "Weld" then
					table.insert(w.welds, inst)
				end
				return inst
			end,
		},
		Random = {
			new = function()
				local rng = 1
				return {
					NextNumber = function(_, a, b)
						rng = (rng * 1103515245 + 12345) % 2147483648
						return a + rng / 2147483648 * (b - a)
					end,
				}
			end,
		},
		Vector3 = V3,
		CFrame = CF,
		Color3 = roblox.Color3,
		UDim2 = roblox.UDim2,
		task = if options.later -- threads that wait for the next frame, which w.heartbeat brings
			then {
				spawn = function(f, ...)
					local thread = coroutine.create(f)
					table.insert(w.threads, thread)
					assert(coroutine.resume(thread, ...))
				end,
				wait = function()
					coroutine.yield()
				end,
			}
			else { spawn = function(f, ...) f(...) end, wait = function() end },
		Enum = roblox.Enum,
		warn = function(...)
			table.insert(w.warnings, table.concat({ ... }, " "))
		end,
	}
	w.warnings = {}
	w.SkyView = luau.load(luau.compile(fs.readFile("src/client/SkyView.luau")), {
		debugName = "SkyView",
		environment = setmetatable(env, { __index = getfenv() }),
	})()

	function w.frames(n)
		for _ = 1, n or 1 do
			w.render.fire(1 / 60)
		end
	end
	function w.heartbeat()
		for _, thread in w.threads do
			if coroutine.status(thread) == "suspended" then
				assert(coroutine.resume(thread))
			end
		end
	end
	function w.moveTo(position)
		w.camera.CFrame = CF.new(position)
	end
	function w.named(name)
		local list = {}
		for _, part in w.parts do
			if part.Name == name then
				table.insert(list, part)
			end
		end
		return list
	end
	function w.glowOf(name)
		for _, image in w.glows do
			if image.Parent.Parent.Name == name .. "Glow" then
				return image
			end
		end
		error("no glow for " .. name)
	end
	-- the pieces World tags on a planet stream in (or out)
	w.pieces = {}
	function w.stream(planetId, on)
		local tags = { LandingPad = 1, Arena = 1, SummonDevice = 1, Merchant = 1, HiddenSpot = 3, PlanetRim = 8 }
		for tag, count in tags do
			for i = 1, count do
				local key = planetId .. tag .. i
				w.pieces[key] = w.pieces[key]
					or {
						GetAttribute = function(_, name)
							return if name == "PlanetId" then planetId else nil
						end,
					}
				local signals = if on then w.added else w.removed
				if signals[tag] then
					signals[tag].fire(w.pieces[key])
				end
			end
		end
	end
	return w
end

local function vector(p)
	return V3.new(p.x, p.y, p.z)
end

local CRYSTAL = vector(Layout.places.crystal.center)
local VOLCANIC = vector(Layout.places.volcanic.center)
local RADIUS = Layout.places.crystal.radius

-- a camera so many studs from the crystal planet's edge, on the station's side
local function atEdge(studs)
	return CRYSTAL - V3.new(RADIUS + studs, 0, 0)
end

return function(t)
	local pure = load().SkyView

	t.describe("SkyView.placement", function()
		t.it("puts the stand-in at 1,000 studs in the true direction", function()
			local eye, center = V3.new(10, 520, -30), V3.new(3000, 900, 4000)
			local offset = pure.placement(eye, center, 250)
			t.expect(offset.Magnitude).toBeCloseTo(1000, 0.01)
			local true_ = (center - eye).Unit
			t.expect(offset.Unit:Dot(true_)).toBeCloseTo(1, 1e-5)
		end)

		t.it("keeps the true angle", function()
			local offset, size = pure.placement(V3.new(0, 0, 0), V3.new(3600, 0, 0), 250)
			t.expect(size / offset.Magnitude).toBeCloseTo(500 / 3600, 1e-4)
			-- also when it is drawn at another distance
			local further, bigger = pure.placement(V3.new(0, 0, 0), V3.new(3600, 0, 0), 250, 2000)
			t.expect(further.Magnitude).toBeCloseTo(2000, 0.01)
			t.expect(bigger / 2000).toBeCloseTo(500 / 3600, 1e-4)
		end)

		t.it("never gets smaller than 2.2 degrees", function()
			for _, away in { 13500, 30000, 200000 } do
				local offset, size = pure.placement(V3.new(0, 0, 0), V3.new(0, 0, away), 250)
				t.expect(math.deg(2 * math.atan(size / 2 / offset.Magnitude)) >= 2.2 - 1e-3).toBe(true)
			end
			local _, far = pure.placement(V3.new(0, 0, 0), V3.new(0, 0, 200000), 250)
			t.expect(math.deg(2 * math.atan(far / 2 / 1000))).toBeCloseTo(2.2, 1e-3)
		end)

		t.it("answers real numbers from inside the planet", function()
			local offset, size = pure.placement(V3.new(5, 5, 5), V3.new(5, 5, 5), 250)
			t.expect(offset.Magnitude).toBeCloseTo(1000, 0.01)
			t.expect(size == size and size <= 2000).toBe(true)
		end)
	end)

	t.describe("SkyView distance and strength", function()
		t.it("never draws where the real planet's surface is", function()
			for away = math.max(600, RADIUS + 20), 9000, 10 do
				local half = pure.half(away, RADIUS)
				local drawn = pure.drawDistance(away, half)
				t.expect(drawn >= 520 and drawn * (1 + half) <= 1528).toBe(true) -- in front of the stars
				-- near it, behind what is loaded of the real one; further away clearly in front of it
				t.expect(if away < 850 then drawn >= away * 1.02 - 1e-6 else drawn <= away * 0.9 + 1e-6).toBe(true)
			end
		end)

		t.it("fades between 1,500 and 900 studs from the edge of a loaded planet", function()
			t.expect(pure.strength(1600, true)).toBe(1)
			t.expect(pure.strength(1500, true)).toBe(1)
			t.expect(pure.strength(900, true)).toBe(0)
			t.expect(pure.strength(200, true)).toBe(0)
			local last = 1
			for edge = 1500, 900, -50 do
				local now = pure.strength(edge, true)
				t.expect(now <= last).toBe(true)
				last = now
			end
			t.expect(pure.strength(1200, true)).toBeCloseTo(0.5, 1e-6)
			t.expect(pure.strength(400, true, true)).toBe(1) -- a wide one: its ground is drawn from 500 on
			t.expect(pure.strength(180, true, true)).toBe(0)
		end)

		t.it("stays until the real planet is there, but is gone on arrival", function()
			t.expect(pure.strength(900, false)).toBe(1)
			t.expect(pure.strength(160, false)).toBe(1)
			t.expect(pure.strength(20, false)).toBe(0)
			t.expect(pure.strength(-250, false)).toBe(0)
		end)
	end)

	t.describe("SkyView.covers", function()
		local function covers(from, to)
			return pure.covers(from, (to - from).Unit, 1500)
		end
		t.it("knows what a land and the rock below it cover", function()
			local above, below = V3.new(-3000, 200, 0), V3.new(-3000, -900, 0)
			t.expect(covers(above, V3.new(500, 0, 300))).toBe(true)
			t.expect(covers(above, V3.new(3000, 200, 0))).toBe(false) -- level: over it
			t.expect(covers(above, V3.new(0, 0, 2000))).toBe(false) -- beside it
			t.expect(covers(above, V3.new(-6000, -100, 0))).toBe(false) -- behind one
			t.expect(covers(above, V3.new(0, -200, 0))).toBe(true) -- the rock
			t.expect(covers(above, V3.new(0, -2000, 0))).toBe(false) -- far below it
			t.expect(covers(below, V3.new(500, 0, 0))).toBe(true) -- from below
			t.expect(covers(below, V3.new(-1600, 0, 0))).toBe(false) -- past the rim, up
		end)
	end)

	t.describe("SkyView.bodies", function()
		t.it("lists the station, the arena and the open planets, not the hidden or reserved places", function()
			local ids = {}
			for _, body in pure.bodies(Layout) do
				table.insert(ids, body.id)
				t.expect(body.radius > 0 and body.expected > 0).toBe(true)
			end
			table.sort(ids)
			t.expect(ids).toEqual({ "celestial", "crystal", "frozen", "star_arena", "station", "toxic", "volcanic" })
		end)

		t.it("knows how many pieces of the station World builds", function()
			local ring = Layout.station.plotRing
			for _, body in pure.bodies(Layout) do
				if body.id == "station" then
					t.expect(body.expected).toBe(1 + math.min(ring.count, Catalog.constants.plotCount))
					t.expect(body.radius >= ring.radius).toBe(true)
				end
			end
		end)

		t.it("shows the station the true way and at least 2.2 degrees wide from every place", function()
			for _, body in pure.bodies(Layout) do
				if body.id == "station" then
					for _, place in Layout.places do
						local eye = vector(place.center)
						local offset, size = pure.placement(eye, body.center, body.radius)
						t.expect(offset.Unit:Dot((body.center - eye).Unit)).toBeCloseTo(1, 1e-5)
						t.expect(math.deg(2 * math.atan(size / 2 / offset.Magnitude)) >= 2.2 - 1e-3).toBe(true)
					end
				end
			end
		end)
	end)

	-- what the arrangement needs to know about a body, for a camera at `eye`
	local function entry(eye, center, radius)
		return { away = (center - eye).Magnitude, toward = (center - eye).Unit, half = pure.half((center - eye).Magnitude, radius) }
	end

	t.describe("SkyView.arrange", function()
		t.it("draws a planet behind a nearer body it touches in the sky", function()
			-- 3,000 studs west of the station, Crystal is right behind the ring
			local eye = V3.new(-3000, 500, 0)
			local home, planet = entry(eye, V3.new(0, 500, 0), 185), entry(eye, CRYSTAL, RADIUS)
			pure.arrange({ planet, home })
			t.expect(home.drawn > 850 and home.drawn <= 1000).toBe(true)
			t.expect(home.drawn * (1 + home.half) <= planet.drawn * (1 - planet.half) + 1e-3).toBe(true)
		end)

		t.it("leaves bodies in different directions at 1,000 studs", function()
			local eye = V3.new(0, 500, 5000)
			local home, planet = entry(eye, V3.new(0, 500, 0), 185), entry(eye, CRYSTAL, RADIUS)
			pure.arrange({ home, planet })
			t.expect(home.drawn).toBe(1000)
			t.expect(planet.drawn).toBe(pure.drawDistance(planet.away, planet.half))
		end)

		t.it("changes nothing to see when two bodies swap order", function()
			local eye = V3.new(0, 0, 0)
			local seen = {}
			for i, shift in { -10, 10 } do
				local a, b = V3.new(5000, 0, 0), V3.new(5000 + shift, 100, 0)
				local first, second = entry(eye, a, 250), entry(eye, b, 250)
				pure.arrange({ first, second })
				t.expect((first.drawn < second.drawn) == (shift > 0)).toBe(true) -- they did swap
				seen[i] = {}
				for k, body in { { a, first.drawn }, { b, second.drawn } } do
					local offset, size = pure.placement(eye, body[1], 250, body[2])
					seen[i][k] = { offset.Unit, size / offset.Magnitude }
				end
			end
			for k = 1, 2 do
				-- 20 studs of real movement at 5,000 studs, and nothing on top of it
				t.expect((seen[1][k][1] - seen[2][k][1]).Magnitude < 5e-4).toBe(true)
				t.expect(math.abs(seen[1][k][2] - seen[2][k][2]) < 5e-4).toBe(true)
			end
		end)

		t.it("keeps every shown body in order, its far rim included, and in front of the stars", function()
			local bodies, overlaps = pure.bodies(Layout), 0
			for _, from in bodies do
				for _, to in bodies do
					for step = -40, 80 do
						if from == to then
							continue
						end
						local eye = from.center + (to.center - from.center) * (step / 40) + V3.new(0, 60, 0)
						local list = {}
						for _, body in bodies do
							if pure.strength((body.center - eye).Magnitude - body.radius, false) == 1 then
								table.insert(list, entry(eye, body.center, body.radius))
							end
						end
						pure.arrange(list)
						for i, body in list do
							t.expect(body.drawn * (1 + body.half) <= pure.STAR_DISTANCE - 11).toBe(true)
							for j = 1, i - 1 do
								local nearer = list[j]
								-- so near that the loaded half of the real one hides the others
								if nearer.away < 850 then
									continue
								end
								if (nearer.toward - body.toward).Magnitude < nearer.half + body.half then
									overlaps += 1
									t.expect(nearer.drawn * (1 + nearer.half) <= body.drawn * (1 - body.half) + 1e-3).toBe(true)
								end
							end
						end
					end
				end
			end
			t.expect(overlaps > 10).toBe(true)
		end)
	end)

	t.describe("SkyView.comeNear", function()
		-- how near the nearest and how far the farthest piece of a body lies
		local function rims(body, drawn)
			return drawn * (1 - body.half), drawn * (1 + body.half)
		end

		local function near(eye, limit, real, sight, change)
			local list, sorted = {}, {}
			for _, body in pure.bodies(Layout) do
				local item = entry(eye, body.center, body.radius)
				item.id = body.id
				if change then
					change(item)
				end
				table.insert(sorted, item)
				list[body.id] = item
			end
			pure.arrange(sorted)
			pure.comeNear(sorted, limit, real or {}, sight or math.huge)
			return list, sorted
		end

		t.it("brings all of every body within what the graphics level draws, in the same order", function()
			local touched = 0
			for _, from in pure.bodies(Layout) do
				for _, to in pure.bodies(Layout) do
					for step = -30, 30, 3 do
						if from == to then
							continue
						end
						local eye = from.center + (to.center - from.center) * (step / 10) + V3.new(0, 60, 0)
						for _, limit in { 480, 780 } do
							local _, sorted = near(eye, limit)
							for i, body in sorted do
								local first, final = rims(body, body.near)
								t.expect(body.near <= body.drawn).toBe(true)
								t.expect(body.near == body.drawn or first >= 250 and final <= limit + 1e-3).toBe(true)
								for j = 1, i - 1 do
									local other = sorted[j]
									if other.away > 850 and (other.toward - body.toward).Magnitude < other.half + body.half then
										touched += 1
										local _, rim = rims(other, other.near)
										t.expect(rim <= first + 1e-3).toBe(true)
									end
								end
							end
						end
					end
				end
			end
			t.expect(touched > 10).toBe(true)
		end)

		t.it("leaves a body where it is when something real would lie behind it that is not hidden now", function()
			local eye = vector(Layout.station.center) + V3.new(0, 20, 0)
			local toward = (VOLCANIC - eye).Unit
			local function drawnNear(thing, sight)
				thing.toward = thing.toward or toward
				thing.radius = thing.radius or 15
				local planet = near(eye, 480, { thing }, sight).volcanic
				return planet.near < planet.drawn
			end
			t.expect(drawnNear({ away = 700 })).toBe(false) -- a hidden place on the way there
			t.expect(drawnNear({ away = 200 })).toBe(true) -- in front of it anyway
			t.expect(drawnNear({ away = 3000 })).toBe(true) -- covered as it is
			t.expect(drawnNear({ away = 700, toward = -toward })).toBe(true)
			t.expect(drawnNear({ away = 700 }, 600)).toBe(true) -- not drawn itself
			t.expect(drawnNear({ away = 100, radius = 185, toward = -toward })).toBe(true) -- the station one stands on
			t.expect(drawnNear({ away = 400, radius = 500, toward = -toward })).toBe(false) -- a planet one stands on
			t.expect(drawnNear({ away = 700, id = "volcanic" })).toBe(true) -- its own ground
		end)

		t.it("leaves a body behind the land that hides it, and what lies behind that one, too", function()
			local eye = vector(Layout.station.center) - V3.new(3000, 0, 0)
			local list = near(eye, 480)
			t.expect(list.station.near < list.station.drawn and list.crystal.near < list.crystal.drawn).toBe(true)
			t.expect(list.station.near < list.crystal.near).toBe(true)
			list = near(eye, 480, nil, nil, function(item)
				item.least = if item.id == "station" then 900 else 0
			end)
			t.expect(list.station.near).toBe(list.station.drawn)
			t.expect(list.crystal.near).toBe(list.crystal.drawn)
			t.expect(list.toxic.near < list.toxic.drawn).toBe(true)
		end)
	end)

	t.describe("SkyView over a wide land", function()
		t.it("finds the edge of the land in every direction", function()
			t.expect(pure.landAhead(0, 0, 1, 0, 1500)).toBeCloseTo(1500, 1e-6)
			t.expect(pure.landAhead(-1000, 0, 1, 0, 1500)).toBeCloseTo(2500, 1e-6)
			t.expect(pure.landAhead(-1000, 0, -3, 0, 1500)).toBeCloseTo(500, 1e-6)
			t.expect(pure.landAhead(-2000, 0, 1, 0, 1500)).toBeCloseTo(3500, 1e-6)
			t.expect(pure.landAhead(-2000, 0, -1, 0, 1500)).toBe(0)
			t.expect(pure.landAhead(-2000, 0, 0, 1, 1500)).toBe(0)
			t.expect(pure.landAhead(0, 0, 0, 0, 1500)).toBe(0)
		end)

		t.it("draws a body so far away that it covers next to nothing of the land in front of it", function()
			for _, high in { 5, 20, 100, 400, 1000 } do
				for out = 100, 3000, 100 do
					local drawn = pure.behindLand(high, out)
					t.expect(drawn <= out and drawn <= 3200).toBe(true)
					t.expect(high / drawn - high / out <= 0.0201).toBe(true)
				end
			end
			t.expect(pure.behindLand(16, 3000) < 800).toBe(true) -- on foot everything stays as it is
			t.expect(pure.behindLand(-10, 3000)).toBe(0)
		end)

		t.it("hides the stars below the horizon of a wide land, and no other", function()
			local down, level, up = V3.new(1, -0.2, 0).Unit, V3.new(1, 0, 0), V3.new(1, 0.2, 0).Unit
			t.expect(pure.starHidden(down, 100, 2800)).toBe(true)
			t.expect(pure.starHidden(level, 20, 2800)).toBe(true) -- behind the hills
			t.expect(pure.starHidden(up, 20, 2800)).toBe(false)
			t.expect(pure.starHidden(down, 900, 2800)).toBe(false) -- over the far edge
			t.expect(pure.starHidden(down, 100, 900)).toBe(false) -- the land itself covers it
			t.expect(pure.starHidden(V3.new(0, -1, 0), 100, 0)).toBe(false)
		end)
	end)

	t.describe("SkyView in the world", function()
		t.it("shows the far planets from anywhere on the station at the graphics levels that draw least", function()
			local station = vector(Layout.station.center)
			for level, drawn in { 500, 800, 1200, 1600 } do
				for angle = 0, 330, 30 do
					local out = V3.new(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle)))
					local eye = station + out * 170 + V3.new(0, 25, 0)
					local w, strong = load({ level = level, at = eye }), load({ at = eye })
					w.SkyView.start()
					strong.SkyView.start()
					w.frames(1)
					strong.frames(1)
					for id in Layout.planets do
						if id == "crystal" then -- so near that its far land is there
							continue
						end
						local far = strong.named(id)
						for i, part in w.named(id) do
							local offset, other = part.Position - eye, far[i].Position - eye
							t.expect(offset.Magnitude + part.Size.Magnitude / 2 <= drawn).toBe(true)
							t.expect(offset.Magnitude > 250).toBe(true)
							-- the same picture: in the same direction, under the same angle
							t.expect(offset.Unit:Dot(other.Unit)).toBeCloseTo(1, 1e-5)
							t.expect(part.Size.X / offset.Magnitude).toBeCloseTo(far[i].Size.X / other.Magnitude, 1e-4)
						end
						local glow, same = w.glowOf(id).Parent, strong.glowOf(id).Parent -- and the glow as it was
						t.expect(glow.Parent.Position).toBe(same.Parent.Position)
						t.expect(glow.Size).toBe(same.Size)
					end
				end
			end
		end)

		t.it("leaves everything where a strong device has it while the level is Automatic: finds, players and shots float before it", function()
			local station = vector(Layout.station.center)
			local places = { station + V3.new(0, 20, 0), station + V3.new(-170, 30, 60), V3.new(-3000, 500, 0), V3.new(1800, 500, 5000), atEdge(3000), atEdge(100) }
			for _, eye in places do
				local w, strong = load({ level = 0, at = eye }), load({ at = eye })
				w.SkyView.start()
				strong.SkyView.start()
				w.frames(5)
				strong.frames(5)
				for i, part in w.parts do
					t.expect(part.Position).toEqual(strong.parts[i].Position)
					t.expect(part.Size).toEqual(strong.parts[i].Size)
				end
			end
		end)

		t.it("follows the graphics level at once when the player changes it", function()
			local eye = vector(Layout.station.center) + V3.new(0, 20, 0)
			local w = load({ level = 0, at = eye })
			w.SkyView.start()
			local body = w.named("volcanic")[1]
			for _, case in { { 0, false }, { 1, true }, { 10, false }, { 2, true }, { 0, false } } do
				w.level = case[1]
				w.frames(1)
				t.expect((body.Position - eye).Magnitude < 780).toBe(case[2])
			end
		end)

		t.it("gives way to the far land, but keeps the planet's glow in space", function()
			local w = load({ at = atEdge(3000) })
			w.SkyView.start()
			w.frames(60)
			local body, glow = w.named("crystal")[1], w.glowOf("crystal")
			t.expect(body.Transparency).toBe(0)
			w.lands.crystal = true
			w.frames(1)
			t.expect(body.Transparency > 0 and body.Transparency < 1).toBe(true) -- the camera did not move
			w.frames(60)
			for _, part in w.named("crystal") do
				t.expect(part.Transparency).toBe(1)
			end
			t.expect(glow.ImageTransparency < 0.5).toBe(true)
			w.moveTo(atEdge(800))
			w.frames(60)
			t.expect(glow.ImageTransparency).toBe(1)
			w.lands.crystal = nil
			w.moveTo(atEdge(3000))
			w.frames(60)
			t.expect(body.Transparency).toBe(0)
			t.expect(glow.ImageTransparency < 0.5).toBe(true)
		end)

		t.it("draws other planets behind a land seen from space, and hides the stars it covers", function()
			local crystal, volcanic = Layout.places.crystal, Layout.places.volcanic
			local away = vector(crystal.center) - vector(volcanic.center)
			local eye = vector(crystal.center) + away.Unit * (crystal.radius + 1600) + V3.new(0, 60, 0) -- crystal stands right before volcanic
			local w = load({ at = eye })
			w.SkyView.start()
			w.lands.crystal = 2300
			w.frames(60)
			t.expect((w.named("volcanic")[1].Position - eye).Magnitude > 2300).toBe(true)
			local hidden, all = 0, 0
			for _, star in w.named("Star") do
				all += 1
				hidden += star.Transparency
				if star.CFrame.Position.Y > 0 then
					t.expect(star.Transparency).toBe(0)
				end
			end
			t.expect(hidden > 0 and hidden < all / 3).toBe(true)
			w.lands.crystal = 900 -- all of it nearer than the stars: it hides them by itself
			w.moveTo(eye + V3.new(0, 5, 0))
			w.frames(1)
			for _, star in w.named("Star") do
				t.expect(star.Transparency).toBe(0)
			end
		end)

		t.it("puts the glow of a planet behind its own far land", function()
			local eye = atEdge(3000)
			local w = load({ at = eye })
			w.SkyView.start()
			for _, deep in { 900, 1700, 3200 } do
				w.lands.crystal = deep
				eye += V3.new(0, 5, 0)
				w.moveTo(eye)
				w.frames(60)
				local gui = w.glowOf("crystal").Parent
				t.expect((gui.Parent.Position - eye).Magnitude - gui.StudsOffset.Z >= deep).toBe(true)
			end
		end)

		t.it("has the lands of the unlocked planets worked out ahead", function()
			local w = load({})
			w.SkyView.start()
			t.expect(w.unlocked()).toBeNil() -- the profile is not there yet
			w.profile = { unlocked = { crystal = true, frozen = true } }
			t.expect(w.unlocked()).toEqual({ crystal = true, frozen = true })
		end)

		t.it("puts the arranged depth on the parts", function()
			local eye = V3.new(-3000, 500, 0)
			local w = load({ at = eye })
			w.SkyView.start()
			w.frames(1)
			local ring, planet = w.named("station")[1], w.named("crystal")[1]
			t.expect((planet.Position - eye).Magnitude > (ring.CFrame.Position - eye).Magnitude + 100).toBe(true)
		end)

		t.it("leaves no hole when the planet unloads or loads", function()
			if 2 * RADIUS > 1024 then
				-- never all of it at once: the stand-in stays until one is there, or gives way to the far land
				local w = load({ at = atEdge(900) })
				w.SkyView.start()
				for edge = 900, 161, -20 do
					w.moveTo(atEdge(edge))
					w.frames(1)
					t.expect(w.named("crystal")[1].Transparency).toBe(0)
				end
				w.moveTo(atEdge(-50))
				w.frames(120)
				t.expect(w.named("crystal")[1].Transparency).toBe(1)
				return
			end
			-- between Crystal and the station at 60 studs/s; everything is there within 1,024 studs
			local P = Layout.planets.crystal
			local pieces = {
				{ "LandingPad", P.pad.pos }, { "Merchant", P.merchant.pos },
				{ "Arena", P.arena.center }, { "SummonDevice", P.device.pos },
			}
			for _, spot in P.spots do
				table.insert(pieces, { "HiddenSpot", spot.center })
			end
			for i = 0, 7 do -- about where World's rim rocks lie
				local a = i / 8 * 2 * math.pi
				table.insert(pieces, { "PlanetRim", CRYSTAL + V3.new(math.cos(a), 0, math.sin(a)) * 470 })
			end
			local function missing(edge)
				local eye, all, out = atEdge(edge), 0, 0
				for x = -RADIUS, RADIUS, 20 do
					for z = -RADIUS, RADIUS, 20 do
						if P.relief.inside(x, z) > 0 then
							all += 1
							out += if (CRYSTAL + V3.new(x, 0, z) - eye).Magnitude > 1024 then 1 else 0
						end
					end
				end
				return out / all
			end
			local w, body
			local insts = {}
			local function moveTo(edge)
				w.moveTo(atEdge(edge))
				for i, piece in pieces do
					local at = if typeof(piece[2]) == "Vector3" then piece[2] else vector(piece[2])
					local near = (at - atEdge(edge)).Magnitude <= 1024
					if near and not insts[i] then
						insts[i] = {
							GetAttribute = function()
								return "crystal"
							end,
						}
						w.added[piece[1]].fire(insts[i])
					elseif not near and insts[i] then
						w.removed[piece[1]].fire(insts[i])
						insts[i] = nil
					end
				end
				w.frames(1)
			end

			-- leaving
			w = load({ at = atEdge(-100) })
			w.SkyView.start()
			body = w.named("crystal")[1]
			moveTo(-100)
			w.frames(120)
			t.expect(body.Transparency).toBe(1)
			local back = nil
			for edge = -99, 900 do
				moveTo(edge)
				if not back and body.Transparency < 1 then
					back = edge
				end
			end
			-- a strip at the far edge, over 1,000 studs away; one rim rock may come and go before that
			t.expect(back ~= nil and missing(back) <= 0.06).toBe(true)
			t.expect(body.Transparency).toBe(0)

			-- arriving: it must not start to go for good before everything is there
			insts = {}
			w = load({ at = atEdge(900) })
			w.SkyView.start()
			body = w.named("crystal")[1]
			local left = nil
			for edge = 900, -100, -1 do
				moveTo(edge)
				if not left and body.Transparency > 0.5 then
					left = edge
				end
			end
			t.expect(left ~= nil and missing(left) <= 0.02).toBe(true)
		end)

		t.it("draws the open planets with at most 30 plain parts each, and the stars", function()
			local w = load()
			w.SkyView.start()
			local open = 0
			for _, place in Layout.places do
				local parts = #w.named(place.id)
				if place.kind == "planet" and not place.soon then
					open += 1
					t.expect(parts >= 1 and parts <= 30).toBe(true)
				elseif place.kind == "arena" then
					t.expect(parts >= 1 and parts <= 10).toBe(true)
				else
					t.expect(parts).toBe(0)
				end
			end
			t.expect(open).toBe(5)
			t.expect(#w.named("Star")).toBe(160)
			for _, part in w.parts do
				t.expect((part.Anchored or part.Name == "Star") and not part.CanCollide and not part.CanQuery and not part.CanTouch).toBe(true) -- the stars hang on an anchored one
				t.expect(part.CastShadow).toBe(false)
			end
		end)

		t.it("shows the arena's great star and beam as they are built, only smaller", function()
			local w = load()
			w.SkyView.start()
			w.frames(120)
			local pieces, spec = w.named("star_arena"), Layout.starArena
			local disc = 0
			for _, part in pieces do
				if part.Color == roblox.Color3.fromRGB(52, 44, 82) then
					disc = math.max(disc, part.Size.X, part.Size.Y, part.Size.Z)
				end
			end
			local scale = disc / (spec.radius * 2)
			t.expect(scale > 0).toBe(true)
			for i, want in spec.landmark do
				local part = pieces[#pieces - #spec.landmark + i]
				local size = if want.beam then { part.Size.X, part.Size.Y } else { part.Size.Y, part.Size.X }
				t.expect(size[1] / scale).toBeCloseTo(want.size.y, 1)
				t.expect(size[2] / scale).toBeCloseTo(want.size.x, 1)
				t.expect(part.Color).toBe(roblox.Color3.fromRGB(table.unpack(want.color)))
				t.expect(part.Transparency).toBeCloseTo(want.clear, 1e-3)
			end
		end)

		t.it("keeps the stars within the 1,600 studs Roblox draws at graphics levels 4 to 10", function()
			local w = load()
			w.SkyView.start()
			for _, star in w.named("Star") do
				t.expect(pure.STAR_DISTANCE + star.Size.X / 2 < 1600).toBe(true)
			end
		end)

		t.it("uses 100 stars on touch devices", function()
			local w = load({ touch = true })
			w.SkyView.start()
			t.expect(#w.named("Star")).toBe(100)
		end)

		t.it("shows a planet in the rock of the real one, with nothing see-through round it", function()
			local w = load()
			w.SkyView.start()
			for id in Layout.planets do
				local rock = PlanetLooks.of(id)
				local parts = w.named(id)
				t.expect(parts[1].Color).toBe(roblox.Color3.fromRGB(table.unpack(rock.rock)))
				t.expect(parts[2].Color).toBe(roblox.Color3.fromRGB(table.unpack(rock.under)))
				for _, part in parts do
					t.expect(part.Transparency).toBe(0)
				end
			end
		end)

		t.it("makes no ground while the game starts, and then the nearest planet's first, a little in every frame", function()
			local own = wide()("Layout")
			local function made(key)
				local list = {}
				for id, P in own.planets do
					if rawget(P, key) ~= nil then
						table.insert(list, id)
					end
				end
				return list
			end
			local w = load({ at = VOLCANIC + V3.new(0, 400, RADIUS + 600), layout = own, later = true })
			w.SkyView.start()
			t.expect(made("relief")).toEqual({}) -- whoever starts after it need not wait
			w.frames(1)
			local plain = {}
			for id in own.planets do -- already there, but for their hills and landmarks
				plain[id] = #w.named(id)
				t.expect(plain[id] >= 4 and w.glowOf(id).ImageTransparency < 1).toBe(true)
			end
			local order, frames = {}, 0
			while #made("keepOut") < 5 and frames < 5000 do
				frames += 1
				w.heartbeat()
				w.frames(1)
				local relief = made("relief")
				if #relief > #order then
					t.expect(#relief).toBe(#order + 1) -- one after the other
					for _, id in relief do
						if not table.find(order, id) then
							table.insert(order, id)
						end
					end
					if #order == 1 then
						w.moveTo(vector(own.places.toxic.center) + V3.new(0, 400, RADIUS + 600)) -- through a gate
					end
				end
				if #made("wilds") > 0 then
					t.expect(#made("regions")).toBe(5) -- the sky first
				end
			end
			t.expect(#order).toBe(5)
			t.expect(order[1]).toBe("volcanic")
			t.expect(order[2]).toBe("toxic")
			t.expect(frames > 10).toBe(true)
			-- in the end it is all as if it had been there from the start
			local whole = load({ at = w.camera.CFrame.Position, layout = own })
			whole.SkyView.start()
			whole.frames(1)
			w.frames(120)
			for id in own.planets do
				local parts, others = w.named(id), whole.named(id)
				t.expect(#parts > plain[id] + 8 - 1).toBe(true)
				t.expect(#parts).toBe(#others)
				for i, part in parts do
					t.expect(part.Color).toBe(others[i].Color)
					t.expect(part.Transparency).toBeCloseTo(others[i].Transparency, 1e-3)
					if part.Transparency < 1 then
						t.expect((part.Size - others[i].Size).Magnitude < 0.01 * others[i].Size.Magnitude).toBe(true)
						t.expect((part.Position - others[i].Position).Magnitude < 5).toBe(true)
					end
				end
			end
		end)

		t.it("shows a planet without its hills when its ground could not be made, and goes on with the others", function()
			local own = wide({ OutlandsToxic = function(outlands)
				outlands.regions[2].nodes.common = 4000
			end })("Layout")
			local w = load({ layout = own })
			w.SkyView.start()
			w.frames(1)
			t.expect(#w.named("toxic")).toBe(4)
			t.expect(#w.named("crystal") > 12 and #w.named("celestial") > 12).toBe(true)
			t.expect(#w.warnings).toBe(2) -- the sky's round and the one for the wilds
			t.expect(w.unlocked ~= nil).toBe(true)
		end)

		t.it("fades the soft glow with its planet", function()
			local w = load({ at = CRYSTAL })
			w.SkyView.start()
			w.frames(120)
			t.expect(#w.glows).toBe(7) -- the station, the arena and five planets
			local hidden = 0
			for _, glow in w.glows do
				hidden += if glow.ImageTransparency == 1 then 1 else 0
			end
			t.expect(hidden).toBe(1)
		end)

		t.it("hangs up all six pictures of the sky, or none", function()
			local w = load()
			w.SkyView.start()
			for face, id in Assets.sky.faces do
				t.expect(w.sky[face]).toBe(id)
			end
			t.expect(w.sky.SkyboxOrientation).toBe(V3.new(0, Assets.sky.turn, 0))
			for missing = 1, 6 do
				local broken = load({ missing = missing })
				broken.SkyView.start()
				t.expect(next(broken.sky)).toBeNil()
				t.expect(broken.tries).toBe(4)
				local late = load({ missing = missing, until_ = 1 })
				late.SkyView.start()
				t.expect(late.tries).toBe(2)
				t.expect(late.sky.SkyboxBk).toBe(Assets.sky.faces.SkyboxBk)
			end
		end)

		t.it("puts each soft glow behind its body", function()
			local w = load({ at = V3.new(1800, 500, 5000) }) -- far from everything
			w.SkyView.start()
			w.frames(1)
			t.expect(#w.glows).toBe(7)
			for _, glow in w.glows do
				t.expect(glow.Parent.StudsOffset.Z < 0).toBe(true) -- positive is toward the camera
			end
		end)

		t.it("moves nothing until the camera has moved more than 3 studs", function()
			local w = load()
			w.SkyView.start()
			w.frames(3)
			w.moves = 0
			w.frames(100)
			w.moveTo(V3.new(2.5, 510, 0))
			w.frames(10)
			t.expect(w.moves).toBe(0)
			w.moveTo(V3.new(4, 510, 0))
			w.frames(1)
			t.expect(w.moves > 0).toBe(true)
			t.expect(w.named("Middle")[1].CFrame.X).toBeCloseTo(4, 1e-3)
			for _, star in w.named("Star") do -- all of them hang on it, each in its place
				t.expect(star.Anchored).toBe(false)
			end
			t.expect(#w.welds).toBe(160)
			for _, weld in w.welds do
				t.expect(weld.Part0).toBe(w.named("Middle")[1])
				t.expect(weld.C0.Position.Magnitude).toBeCloseTo(w.SkyView.STAR_DISTANCE, 0.01)
			end
			w.moves = 0
			w.frames(10)
			t.expect(w.moves).toBe(0)
		end)

		t.it("leaves what is faded out where it is, and brings it back in its right place and size", function()
			local eye = atEdge(3000)
			local w = load({ at = eye })
			w.SkyView.start()
			w.lands.crystal = 2300 -- its far land stands there instead
			w.frames(60)
			local rock = w.named("crystal")[2] -- the first one carries the glow
			t.expect(rock.Transparency).toBe(1)
			local at = rock.Position
			w.moveTo(eye + V3.new(0, 300, 0))
			w.frames(5)
			t.expect(rock.Position).toBe(at)
			w.lands.crystal = nil
			w.frames(60)
			local new = load({ at = eye + V3.new(0, 300, 0) })
			new.SkyView.start()
			new.frames(60)
			for i, part in w.named("crystal") do
				local fresh = new.named("crystal")[i]
				t.expect(part.Transparency).toBe(fresh.Transparency)
				t.expect((part.Position - fresh.Position).Magnitude < 0.01).toBe(true)
				t.expect((part.Size - fresh.Size).Magnitude < 0.01).toBe(true)
			end
		end)

		t.it("sizes a stand-in again only when one can see it, and never shows it wrong", function()
			local w = load({ at = V3.new(-2000, 1500, 0) })
			w.SkyView.start()
			for _ = 1, 60 do
				w.render.fire(1 / 60)
			end
			local eye, wrong = V3.new(0, 0, 0), 0
			w.sizes, w.moves = 0, 0
			for i = 1, 300 do -- ten seconds of flight toward Crystal
				eye = V3.new(-2000 - i * 3.67, 1500, 0)
				w.camera.CFrame = CF.new(eye)
				w.render.fire(1 / 30)
			end
			t.expect(w.moves > 10000).toBe(true)
			t.expect(w.sizes < w.moves / 2).toBe(true)
			-- against a sky placed afresh from there
			local new = load({ at = eye })
			new.SkyView.start()
			for _ = 1, 60 do
				new.render.fire(1 / 60)
			end
			for i, part in w.parts do
				if part.Name ~= "Star" and part.Name ~= "Middle" and part.Transparency < 1 and new.parts[i].Transparency < 1 then
					wrong = math.max(wrong, math.abs(part.Size.X / new.parts[i].Size.X - 1))
				end
			end
			t.expect(wrong <= 0.0011).toBe(true) -- a pixel on a body as wide as the screen
		end)

		t.it("gives way to the ground of a wide planet once some of it is there, without a far land", function()
			-- where no mesh can be made the engine still draws the ground; all of it is never loaded at once
			if 2 * RADIUS <= 1024 then
				return
			end
			local w = load({ at = atEdge(3000) })
			w.SkyView.start()
			w.frames(1)
			local rock = {
				GetAttribute = function()
					return "crystal"
				end,
			}
			w.added.PlanetRim.fire(rock)
			-- the lowest graphics level draws the ground 500 studs far: until then the planet would be gone
			for edge = 1500, 400, -50 do
				w.moveTo(atEdge(edge))
				w.frames(60)
				t.expect(w.named("crystal")[1].Transparency).toBe(0)
			end
			w.moveTo(atEdge(160))
			w.frames(120)
			for _, part in w.named("crystal") do
				t.expect(part.Transparency).toBe(1)
			end
			w.removed.PlanetRim.fire(rock)
			w.moveTo(atEdge(170))
			w.frames(120)
			t.expect(w.named("crystal")[1].Transparency).toBe(0)
		end)

		t.it("shows the twelve largest landmarks of a planet with many, in their order", function()
			local marks = {}
			for i = 1, 30 do
				marks[i] = { size = { 10, if i % 3 == 0 then 100 + i else i, 10 } } -- ten large ones, twenty small
			end
			local shown = pure.landmarks(marks)
			t.expect(#shown).toBe(12)
			local last, large = 0, 0
			for _, mark in shown do
				local i = table.find(marks, mark) :: number
				t.expect(i > last).toBe(true)
				last = i
				large += if i % 3 == 0 then 1 else 0
			end
			t.expect(large).toBe(10)
			t.expect(#pure.landmarks({ marks[1], marks[2] })).toBe(2)
		end)

		t.it("shows the landmarks as big as they are and where their regions lie", function()
			local w = load({ at = atEdge(3000) })
			w.SkyView.start()
			w.frames(1)
			for id, planet in Layout.planets do
				local parts, marks = w.named(id), pure.landmarks(FarShape.marks(planet, id))
				local plate = parts[1] -- lies in the planet's middle, 1.86 radii across
				local scale = plate.Size.Y / (1.86 * planet.landRadius)
				local middle = plate.Position + V3.new(0, 0.03 * planet.landRadius * scale, 0)
				for i, mark in marks do
					local part = parts[#parts - #marks + i]
					local high = if mark.kind == "cylinder" then part.Size.X else part.Size.Y
					t.expect(high / scale).toBeCloseTo(mark.size[2], 0.5)
					t.expect((part.Position - middle).X / scale).toBeCloseTo(mark.at[1], 0.5)
					t.expect((part.Position - middle).Z / scale).toBeCloseTo(mark.at[3], 0.5)
				end
			end
		end)

		t.it("crosses over once the real planet has streamed in, and back", function()
			local near = if 2 * RADIUS > 1024 then atEdge(170) else atEdge(700)
			local w = load({ at = near })
			w.SkyView.start()
			w.frames(1)
			local body = w.named("crystal")[1]
			t.expect(body.Transparency).toBe(0)
			w.stream("crystal", true)
			w.frames(1)
			t.expect(body.Transparency > 0 and body.Transparency < 1).toBe(true) -- not at once
			w.frames(120)
			for _, part in w.named("crystal") do
				t.expect(part.Transparency).toBe(1)
			end
			local before = body.Position
			w.moveTo(near + V3.new(5, 0, 0))
			w.frames(1)
			t.expect(body.Position).toBe(before) -- a hidden stand-in stays where it was
			-- one piece at the edge of the loaded area coming and going does not bring it back
			w.removed.Arena.fire(w.pieces.crystalArena1)
			w.frames(120)
			t.expect(body.Transparency).toBe(1)
			w.stream("crystal", false)
			w.frames(120)
			t.expect(body.Transparency).toBe(0)
		end)

		t.it("never leaves the station's ring half faded", function()
			-- its black middle would let the bright disc behind it through
			local radius = 0
			for _, body in pure.bodies(Layout) do
				radius = if body.id == "station" then body.radius else radius
			end
			local function at(edge)
				return V3.new(radius + edge, Layout.station.center.y, 0)
			end
			local w = load({ at = at(1500) })
			w.SkyView.start()
			w.added.LandingPad.fire({
				GetAttribute = function()
					return "station"
				end,
			})
			for i = 1, Layout.station.plotRing.count do
				w.added.Plot.fire({ index = i })
			end
			local disc, seen = w.named("station")[1], {}
			for edge = 1500, 900, -50 do
				w.moveTo(at(edge))
				w.frames(60)
				t.expect(disc.Transparency == 0 or disc.Transparency == 1).toBe(true)
				seen[disc.Transparency] = true
			end
			t.expect(seen[0] and seen[1]).toBe(true)
		end)

		t.it("does not count a piece twice", function()
			local w = load({ at = atEdge(700) })
			w.SkyView.start()
			w.stream("crystal", true)
			w.stream("crystal", true)
			w.stream("crystal", false)
			w.frames(120)
			t.expect(w.named("crystal")[1].Transparency).toBe(0)
		end)

		t.it("switches at once after a jump through a portal", function()
			local w = load()
			w.SkyView.start()
			w.frames(1)
			t.expect(w.named("crystal")[1].Transparency).toBe(0)
			w.moveTo(CRYSTAL)
			w.frames(1)
			t.expect(w.named("crystal")[1].Transparency).toBe(1)
			w.moveTo(V3.new(0, 510, 0))
			w.frames(1)
			t.expect(w.named("crystal")[1].Transparency).toBe(0)
		end)
	end)
end

-- The portals as World builds them (its own functions with real Lune instances) and as PortalView
-- shows them to a player.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local reserved = require("./helpers/reserved")

local parts = fs.readFile("src/server/WorldParts.luau")
local portals = fs.readFile("src/server/PortalBuilder.luau")
local V3, CF, C3 = roblox.Vector3, roblox.CFrame, roblox.Color3

local function run(chunk, name, env)
	return luau.load(luau.compile(chunk), {
		debugName = name,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

-- World's helpers and gate builders. storeDisc = { height, diameter } stands in for the store gate.
local function builders(storeDisc)
	local tags = {}
	local env = {
		Instance = roblox.Instance,
		Vector3 = V3,
		CFrame = CF,
		Color3 = C3,
		ColorSequence = roblox.ColorSequence,
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		Vector2 = roblox.Vector2,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		Layout = Layout,
		Explore = Explore,
		WorldLight = require("../src/shared/WorldLight"),
		CollectionService = {
			AddTag = function(_, inst, tag)
				tags[tag] = tags[tag] or {}
				table.insert(tags[tag], inst)
			end,
		},
	}
	local top = string.match(parts, "\n(local PI = .-)\n%-%-%-%-%-+ store models")
	local gates = string.match(portals, "\n(local function buildRing.-)\nPortalBuilder%.gate")
	assert(top and gates, "blocks of WorldParts and PortalBuilder not found")
	env.place = function(parent, cf, name)
		if not storeDisc or name ~= "gate" then
			return nil
		end
		local art = roblox.Instance.new("Model")
		local disc = roblox.Instance.new("Part")
		disc.Name = "Disc"
		disc.Size = V3.new(0.5, storeDisc[2], storeDisc[2])
		disc.CFrame = cf * CF.new(0, storeDisc[1], 0) * CF.Angles(0, math.pi / 2, 0)
		disc.Parent = art
		roblox.Instance.new("Texture").Parent = disc
		art.Parent = parent
		return art
	end
	env.eachOf = function(inst, class, fn)
		for _, d in inst:GetDescendants() do
			if d:IsA(class) then
				fn(d)
			end
		end
	end
	local built = run(top .. "\n" .. gates .. "\nreturn { gate = buildGate, home = buildHomePortal }", "gates", env)
	return built, tags
end

local function gateOf(planetId)
	for _, g in Layout.station.gates do
		if g.planetId == planetId then
			return g
		end
	end
	error("no gate " .. planetId)
end

local function build(planetId, storeDisc)
	local built, tags = builders(storeDisc)
	local folder = roblox.Instance.new("Folder")
	built.gate(folder, gateOf(planetId))
	return folder:GetChildren()[1], tags.Portal, tags
end

local function descendant(root, name, class)
	for _, d in root:GetDescendants() do
		if d.Name == name and (class == nil or d:IsA(class)) then
			return d
		end
	end
	return nil
end

local function parts(root)
	local n = 0
	for _, d in root:GetDescendants() do
		n += if d:IsA("BasePart") then 1 else 0
	end
	return n
end

-- Makes garbage until something that nothing holds has been collected.
local function collect()
	local canary = setmetatable({}, { __mode = "k" })
	canary[{}] = true
	for _ = 1, 2 do -- twice: what the first round only marked goes in the second
		canary[{}] = true
		local rounds = 0
		while next(canary) and rounds < 20000 do
			rounds += 1
			local _ = table.create(2000, rounds)
		end
		assert(next(canary) == nil, "nothing was collected")
	end
end

-- PortalView with these markers loaded.
local function view(markers)
	local w = { reduced = false, added = {}, removed = {}, deferred = {}, now = 0 }
	local function signal(name)
		return {
			Connect = function(_, f)
				w[name] = f
			end,
		}
	end
	local GuiService = setmetatable({
		GetPropertyChangedSignal = function()
			return signal("reducedChanged")
		end,
	}, {
		__index = function()
			return w.reduced
		end,
	})
	local services = {
		CollectionService = {
			GetTagged = function()
				return markers
			end,
			GetInstanceAddedSignal = function()
				return signal("add")
			end,
			GetInstanceRemovedSignal = function()
				return signal("remove")
			end,
		},
		GuiService = GuiService,
		RunService = { Heartbeat = signal("beat") },
		ReplicatedStorage = {
			WaitForChild = function()
				return {
					WaitForChild = function()
						return Explore
					end,
				}
			end,
		},
	}
	local module = run(fs.readFile("src/client/PortalView.luau"), "PortalView", {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = {
			Parent = {
				Remotes = {
					event = function()
						return { OnClientEvent = signal("states") }
					end,
				},
			},
		},
		require = function(m)
			return m
		end,
		task = {
			defer = function(f)
				table.insert(w.deferred, f)
			end,
		},
		os = {
			clock = function()
				return w.now
			end,
		},
		Color3 = C3,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
	})
	module.start()
	return w
end

return function(t)
	t.describe("Portals as World builds them", function()
		t.it("marks every gate, facing the station's middle", function()
			for _, g in Layout.station.gates do
				local gate, markers = build(g.planetId)
				t.expect(#markers).toBe(1)
				local m = markers[1]
				t.expect(m:GetAttribute("PlaceId")).toBe(g.planetId)
				t.expect(m:GetAttribute("At")).toBe("station")
				t.expect(m:GetAttribute("Radius")).toBe(Layout.portalDisc.gate.radius)
				t.expect(m:GetAttribute("Height")).toBe(Layout.portalDisc.gate.height)
				t.expect(m.Transparency).toBe(1)
				t.expect(m.CanCollide).toBe(false)
				local before = (m.CFrame * CF.new(0, 0, 12)).Position
				t.expect(V3.new(before.X, 0, before.Z).Magnitude).toBeCloseTo(82, 0.01)
				t.expect(gate.ModelStreamingMode).toBe(roblox.Enum.ModelStreamingMode.Atomic)
			end
		end)

		t.it("hangs the sign of a gate behind a shop away from that shop, and higher", function()
			local crowded = 0
			for _, g in Layout.station.gates do
				for _, store in { false, { 11, 18 } } do
					local sign = descendant(build(g.planetId, store or nil), "SignPart").CFrame.Position
					local a = math.rad(g.angle)
					local off = sign - V3.new(g.pos.x, g.pos.y, g.pos.z)
					local aside = off:Dot(V3.new(-math.sin(a), 0, math.cos(a))) -- toward larger angles
					t.expect(aside).toBeCloseTo(g.signShift.side, 1e-3)
					t.expect(off.Y).toBeCloseTo((if store then 29 else 26) + g.signShift.up, 1e-3)
					for _, shop in Layout.station.shops do
						local function angleFromShop(x, z)
							return math.abs((math.deg(math.atan2(z, x) - math.atan2(shop.pos.z, shop.pos.x)) + 180) % 360 - 180)
						end
						local before = angleFromShop(g.pos.x, g.pos.z)
						if before < 15 then
							crowded += 1
							t.expect(angleFromShop(sign.X, sign.Z) > before + 3).toBe(true)
						end
					end
				end
			end
			t.expect(crowded >= 2).toBe(true)
		end)

		t.it("goes by the store gate's own disc", function()
			local _, markers, tags = build("volcanic", { 9, 15 })
			t.expect(markers[1]:GetAttribute("Radius")).toBeCloseTo(7.5, 1e-3)
			t.expect(markers[1]:GetAttribute("Height")).toBeCloseTo(9, 1e-3)
			t.expect(markers[1].CFrame.Position.Y).toBeCloseTo(509, 1e-3)
			t.expect(#tags.PlanetGate).toBe(1) -- buying at the gate still finds it
		end)

		t.it("puts a small portal home where the layout says, facing the pad", function()
			for planetId, planet in Layout.planets do
				local built, tags = builders()
				local folder = roblox.Instance.new("Folder")
				built.home(folder, planetId)
				local m, spec = tags.Portal[1], Layout.returnPortal(planetId)
				t.expect(m:GetAttribute("PlaceId")).toBe("station")
				t.expect(m:GetAttribute("At")).toBe(planetId)
				t.expect((m.CFrame.Position - V3.new(spec.pos.x, planet.groundY + 8.5, spec.pos.z)).Magnitude < 0.01).toBe(true)
				local front = (m.CFrame * CF.new(0, 0, 24)).Position
				t.expect((V3.new(front.X, 0, front.Z) - V3.new(planet.pad.pos.x, 0, planet.pad.pos.z)).Magnitude < 0.01).toBe(true)
				t.expect(parts(folder) <= 40).toBe(true)
				t.expect(folder:GetChildren()[1].ModelStreamingMode).toBe(roblox.Enum.ModelStreamingMode.Atomic)
			end
		end)
	end)

	t.describe("What is drawn and what counts", function()
		t.it("is the same disc, for a gate without the store model and for a portal home", function()
			local built, tags = builders()
			local folder = roblox.Instance.new("Folder")
			built.gate(folder, gateOf("crystal"))
			built.gate(folder, gateOf("frozen"))
			built.home(folder, "crystal")
			for i, model in folder:GetChildren() do
				local marker = tags.Portal[i]
				local radius = marker:GetAttribute("Radius")
				local faces = 0
				for _, d in model:GetDescendants() do
					if d:IsA("BasePart") and string.find(d.Name, "^Portal") and d.Transparency < 1 then
						faces += 1
						t.expect(d.Shape).toBe(roblox.Enum.PartType.Cylinder)
						t.expect(d.Size.Y).toBeCloseTo(2 * radius, 1e-3)
						t.expect((d.CFrame.Position - marker.CFrame.Position).Magnitude < 1e-3).toBe(true)
					end
				end
				t.expect(faces).toBe(1)
			end
		end)
	end)

	t.describe("PortalView", function()
		local function look(gate)
			local disc = descendant(gate, "Disc") or descendant(gate, "Portal", "BasePart")
			return {
				disc = disc,
				subtitle = descendant(gate, "Subtitle").Text,
				prompt = descendant(gate, "Prompt").Enabled,
				particles = descendant(gate, "ParticleEmitter").Enabled,
				light = descendant(gate, "PointLight").Enabled,
			}
		end

		t.it("shows the way, the price or an open portal", function()
			for _, store in { false, { 11, 18 } } do
				local gate, markers = build("volcanic", store or nil)
				local disc = look(gate).disc
				local color, transparency = disc.Color, disc.Transparency
				local w = view(markers)
				w.states({ volcanic = "locked" })
				local locked = look(gate)
				t.expect(locked.subtitle).toBe("11B Coins")
				t.expect(locked.prompt).toBe(true)
				t.expect(locked.light or locked.particles).toBe(false)
				t.expect(disc.Color.R < color.R).toBe(true)
				w.states({ volcanic = "unknown" })
				local unknown = look(gate)
				t.expect(unknown.subtitle).toBe("Fly there first: 3 min south-west")
				t.expect(unknown.prompt or unknown.light).toBe(false)
				t.expect(disc.Color.R < 0.2).toBe(true)
				w.states({ volcanic = "open" })
				local open = look(gate)
				t.expect(open.subtitle).toBe("Fly in")
				t.expect(open.light and open.particles).toBe(true)
				t.expect(open.prompt).toBe(false)
				t.expect(disc.Color).toBe(color)
				t.expect(disc.Transparency).toBeCloseTo(transparency, 1e-3)
			end
		end)

		t.it("remembers the first look of a disc that nobody holds", function()
			for _, store in { false, { 11, 18 } } do
				local gate, markers = build("volcanic", store or nil)
				local function colors()
					local disc = descendant(gate, "Disc") or descendant(gate, "Portal", "BasePart")
					return { disc.Color.R, disc.Color.G, disc.Color.B, disc.Material.Name, math.round(disc.Transparency * 1000) }
				end
				local first = colors()
				local w = view(markers)
				w.states({ volcanic = "locked" })
				collect()
				local locked = colors()
				w.states({ volcanic = "unknown" })
				collect()
				w.states({ volcanic = "locked" })
				t.expect(colors()).toEqual(locked)
				collect()
				w.states({ volcanic = "open" })
				t.expect(colors()).toEqual(first)
			end
		end)

		t.it("moves only an open portal, and none under ReducedMotion", function()
			local gate, markers = build("volcanic", { 11, 18 })
			local w = view(markers)
			local disc = descendant(gate, "Disc")
			local texture = descendant(gate, "Texture")
			w.states({ volcanic = "locked" })
			local closed = disc.Transparency
			w.now = 1
			w.beat(0.1)
			t.expect(disc.Transparency).toBe(closed)
			t.expect(texture.OffsetStudsV).toBe(0)
			w.states({ volcanic = "open" })
			local open = disc.Transparency
			w.beat(0.1)
			t.expect(disc.Transparency ~= open).toBe(true)
			t.expect(texture.OffsetStudsV > 0).toBe(true)
			w.reduced = true
			w.reducedChanged()
			local offset = texture.OffsetStudsV
			w.beat(0.1)
			t.expect(disc.Transparency).toBeCloseTo(open, 1e-6)
			t.expect(texture.OffsetStudsV).toBe(offset)
			t.expect(look(gate).particles).toBe(false)
		end)

		t.it("gives a price and the way each a line of their own", function()
			local gate, markers = build("volcanic")
			local w = view(markers)
			local subtitle = descendant(gate, "Subtitle")
			w.states({ volcanic = "open" })
			local one = subtitle.Size.Y.Scale
			w.states({ volcanic = "locked" }, { volcanic = false })
			t.expect(subtitle.Text).toBe("11B Coins\nthen fly 3 min south-west")
			t.expect(subtitle.Size.Y.Scale > 1.8 * one).toBe(true)
			t.expect(subtitle.Position.Y.Scale + subtitle.Size.Y.Scale <= 1.001).toBe(true) -- on the sign
			w.states({ volcanic = "unknown" })
			t.expect(subtitle.Size.Y.Scale).toBe(one)
		end)

		t.it("leaves a coming soon gate as it is, and works with nothing loaded", function()
			local gate, markers
			reserved("celestial", function()
				gate, markers = build("celestial")
			end)
			local disc = descendant(gate, "Portal", "BasePart")
			local color = disc.Color
			view(markers).states({ celestial = "soon" })
			t.expect(disc.Color).toBe(color)
			t.expect(descendant(gate, "Subtitle").Text).toBe("Coming soon")
			local w = view({})
			w.states({ volcanic = "open" })
			w.beat(0.1)
		end)

		t.it("draws a gate that streams in again from its first look", function()
			local gate, markers = build("volcanic")
			local disc = descendant(gate, "Portal", "BasePart")
			local color = disc.Color
			local w = view({})
			w.states({ volcanic = "unknown" })
			w.add(markers[1])
			table.remove(w.deferred)()
			t.expect(disc.Color ~= color).toBe(true)
			w.remove(markers[1])
			w.states({ volcanic = "open" })
			t.expect(disc.Color ~= color).toBe(true)
			w.add(markers[1])
			w.remove(markers[1])
			table.remove(w.deferred)() -- gone again before it was drawn
			t.expect(disc.Color ~= color).toBe(true)
			w.add(markers[1])
			table.remove(w.deferred)()
			t.expect(disc.Color).toBe(color)
		end)
	end)
end

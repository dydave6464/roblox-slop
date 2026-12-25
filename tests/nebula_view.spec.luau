-- The Whisper Nebula's clouds: the plan (NebulaClouds) and what the client draws of it (NebulaView).
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Client = require("./helpers/client")
local Layout = require("../src/shared/Layout")
local NebulaClouds = require("../src/shared/NebulaClouds")
local Overdraw = require("./helpers/overdraw")
local PlaceRules = require("../src/shared/PlaceRules")
local TrailRules = require("../src/shared/TrailRules")

local V = roblox.Vector3
local NEBULA = "whisper_nebula"

local function view(touch, quality)
	local shared = { Assets = Assets, Layout = Layout, NebulaClouds = NebulaClouds, PlaceRules = PlaceRules, TrailRules = TrailRules }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local s = { gui = { ReducedMotionEnabled = false } }
	-- a table whose changed properties can be told
	local function telling(values)
		local handlers = {}
		function values.GetPropertyChangedSignal(_, name)
			return { Connect = function(_, f)
				handlers[name] = f
			end }
		end
		function values.tell(name)
			handlers[name]()
		end
		return values
	end
	s.input = telling({ TouchEnabled = touch == true })
	s.settings = telling({ SavedQualityLevel = { Value = quality or 0 } })
	local workspace = Client.instance("Workspace")
	workspace.Terrain = Client.instance("Terrain")
	s.workspace = workspace
	local step
	local module, world = Client.load("src/client/NebulaView.luau", {
		workspace = workspace,
		services = {
			GuiService = s.gui,
			ReplicatedStorage = { WaitForChild = function()
				return shared
			end },
			RunService = { RenderStepped = { Connect = function(_, f)
				step = f
			end } },
			UserInputService = s.input,
		},
		globals = { UserSettings = function()
			return { GameSettings = s.settings }
		end },
	})
	module.start()
	s.world = world
	-- looks from a point of the nebula's frame; answers the pictures
	function s.look(p)
		local w = PlaceRules.toWorld(NEBULA, p)
		workspace.CurrentCamera = { CFrame = roblox.CFrame.new(w.x, w.y, w.z) }
		world.advance(0.1, step)
		local images = {}
		for _, holder in workspace.Terrain:GetChildren() do
			table.insert(images, holder:FindFirstChildOfClass("BillboardGui"):FindFirstChildOfClass("ImageLabel"))
		end
		return images
	end
	return s
end

local BOOSTED = 220 -- studs a second: the fastest wings with a ring's boost

return function(t)
	t.describe("NebulaClouds", function()
		t.it("lie inside the nebula", function()
			for _, cloud in NebulaClouds.list do
				t.expect(V.new(cloud.at[1], cloud.at[2], cloud.at[3]).Magnitude < Layout.places[NEBULA].radius).toBe(true)
			end
		end)
		t.it("never lie over one another too often, least on light devices", function()
			local full, light = Overdraw.worst(false, 950, 95, 16, 9), Overdraw.worst(true, 950, 95, 16, 9)
			local fullIn, lightIn = Overdraw.worst(false, 300, 60, 16, 9), Overdraw.worst(true, 300, 60, 16, 9)
			t.expect(math.max(full.layers, fullIn.layers) <= 15).toBe(true)
			t.expect(math.max(light.layers, lightIn.layers) <= 8).toBe(true)
			-- all pictures together, in full screens
			t.expect(math.max(full.screens, fullIn.screens) <= 6.8).toBe(true)
			t.expect(math.max(light.screens, lightIn.screens) <= 3.2).toBe(true)
		end)
		t.it("come and go without a step at boosted speed", function()
			t.expect(NebulaClouds.presence(NebulaClouds.APPEAR)).toBe(0)
			t.expect(NebulaClouds.presence(300)).toBe(1)
			local frame = BOOSTED / 60
			for _, light in { false, true } do
				local most = 0
				for _, cloud in NebulaClouds.list do
					t.expect(NebulaClouds.nearness(0, cloud.size, light)).toBe(0)
					t.expect(NebulaClouds.nearness(cloud.size * 1.1, cloud.size, light)).toBe(1)
					local last = 0
					for d = 0, cloud.size * 1.1, frame do
						local now = NebulaClouds.nearness(d, cloud.size, light)
						t.expect(now >= last).toBe(true)
						most, last = math.max(most, now - last), now
					end
				end
				t.expect(most < 0.125).toBe(true)
			end
			local last = 0
			for d = NebulaClouds.APPEAR, 0, -frame do
				local now = NebulaClouds.presence(d)
				t.expect(now - last < 0.02).toBe(true)
				last = now
			end
		end)
	end)

	t.describe("NebulaView", function()
		t.it("draws nothing far away, everything near, and clears up", function()
			local s = view()
			t.expect(#s.look({ 0, 0, -NebulaClouds.APPEAR - 10 })).toBe(0)
			local images = s.look({ 0, 0, -700 })
			t.expect(#images).toBe(#NebulaClouds.list)
			for i, image in images do
				t.expect(image.ImageTransparency).toBeCloseTo(NebulaClouds.list[i].clear, 1e-3)
			end
			t.expect(#s.look({ 0, 0, 2000 })).toBe(0)
			t.expect(#s.world.warnings).toBe(0)
		end)
		t.it("takes away the cloud the camera is in", function()
			local s = view()
			t.expect(s.look(NebulaClouds.list[1].at)[1].Visible).toBe(false)
		end)
		t.it("hangs every cloud in its place, as large as planned", function()
			local s = view()
			s.look({ 0, 0, -700 })
			for i, holder in s.workspace.Terrain:GetChildren() do
				local cloud = NebulaClouds.list[i]
				local w = PlaceRules.toWorld(NEBULA, cloud.at)
				t.expect((holder.WorldPosition - V.new(w.x, w.y, w.z)).Magnitude < 0.01).toBe(true)
				local size = holder:FindFirstChildOfClass("BillboardGui").Size
				t.expect({ size.X.Offset, size.Y.Offset }).toEqual({ 0, 0 })
				t.expect(size.X.Scale).toBeCloseTo(cloud.size, 0.001)
				t.expect(size.Y.Scale).toBeCloseTo(cloud.size, 0.001)
			end
		end)
		t.it("draws fewer at a low graphics level and follows every change of it", function()
			local s = view(false, 3)
			local few = #s.look({ 0, 0, -400 })
			t.expect(few < #NebulaClouds.list).toBe(true)
			s.settings.SavedQualityLevel.Value = 8
			s.settings.tell("SavedQualityLevel")
			t.expect(#s.look({ 0, 0, -400 })).toBe(#NebulaClouds.list)
			s.input.TouchEnabled = true
			s.input.tell("TouchEnabled")
			t.expect(#s.look({ 0, 0, -400 })).toBe(few)
			t.expect(#s.world.warnings).toBe(0)
		end)
		t.it("draws fewer on phones, and turns none under ReducedMotion", function()
			local s = view(true)
			t.expect(#s.look({ 0, 0, -400 }) < #NebulaClouds.list).toBe(true)
			s.gui.ReducedMotionEnabled = true
			local image = s.look({ 0, 0, -400 })[1]
			t.expect(image.Rotation).toBe(NebulaClouds.list[1].turn)
		end)
	end)
end

-- The hidden places on the client: PlaceFx (fog, whispers, lights) and DiscoveryTitle.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Client = require("./helpers/client")
local Gui = require("./helpers/map_client")
local Layout = require("../src/shared/Layout")
local PlaceRules = require("../src/shared/PlaceRules")

local V = roblox.Vector3
local NEBULA = "whisper_nebula"

local function nebula()
	local shared = { Assets = Assets, Layout = Layout, PlaceRules = PlaceRules, WorldLight = require("../src/shared/WorldLight") }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local s = { gui = { ReducedMotionEnabled = false } }
	s.lighting = Client.instance("Lighting")
	s.workspace = Client.instance("Workspace")
	s.workspace.Terrain = Client.instance("Terrain")
	s.workspace.CurrentCamera = { CFrame = roblox.CFrame.new() }
	local soundService = Client.instance("SoundService")
	s.group = Client.instance("SoundGroup", "Effects")
	s.group.Parent = soundService
	local root = Client.instance("Part", "HumanoidRootPart")
	local character = Client.instance("Model")
	root.Parent = character
	local step, fire
	local played = {}
	local module, world = Client.load("src/client/PlaceFx.luau", {
		workspace = s.workspace,
		siblings = {
			Remotes = { event = function(name)
				assert(name == "PlaceSound")
				return { OnClientEvent = { Connect = function(_, f)
					fire = f
				end } }
			end },
			Sounds = { playAt = function(name, at)
				table.insert(played, { name, at })
			end },
		},
		services = {
			GuiService = s.gui,
			Lighting = s.lighting,
			Players = { LocalPlayer = { Character = character } },
			ReplicatedStorage = { WaitForChild = function()
				return shared
			end },
			RunService = { Heartbeat = { Connect = function(_, f)
				step = f
			end } },
			SoundService = soundService,
		},
	})
	module.start()
	s.world, s.fire, s.played = world, fire, played
	-- stands at a point of the nebula's frame for some seconds
	function s.stand(p, seconds)
		local w = PlaceRules.toWorld(NEBULA, p)
		root.Position = V.new(w.x, w.y, w.z)
		s.workspace.CurrentCamera.CFrame = roblox.CFrame.new(w.x, w.y, w.z)
		world.advance(seconds or 0.3, step)
	end
	function s.voices()
		local out = {}
		for _, holder in s.workspace.Terrain:GetChildren() do
			table.insert(out, holder:FindFirstChildOfClass("Sound"))
		end
		return out
	end
	return s
end

return function(t)
	t.describe("PlaceFx", function()
		t.it("does nothing away from the nebula", function()
			local s = nebula()
			s.stand({ 0, 0, -900 }, 6)
			t.expect(#s.lighting:GetChildren() + #s.workspace:GetChildren() + #s.voices()).toBe(0)
			t.expect(#s.world.warnings).toBe(0)
		end)
		t.it("brings fog, three whispers and lights, and takes all of it away again", function()
			local s = nebula()
			s.stand({ 0, 0, -240 })
			local thin = s.lighting:FindFirstChild("WhisperFog").Density
			s.stand({ 0, 0, 0 }, 3)
			t.expect(s.lighting:FindFirstChild("WhisperFog").Density > thin).toBe(true)
			t.expect(#s.lighting:GetChildren()).toBe(1)
			t.expect(s.workspace:FindFirstChild("WhisperMist") ~= nil).toBe(true)
			t.expect(#s.voices()).toBe(3)
			for _, sound in s.voices() do
				t.expect(sound.IsPlaying).toBe(true)
				t.expect(sound.SoundGroup).toBe(s.group)
			end
			t.expect(s.workspace:FindFirstChild("WhisperLight") ~= nil).toBe(true)
			s.stand({ 0, 0, -900 }, 3)
			t.expect(#s.lighting:GetChildren() + #s.workspace:GetChildren() + #s.voices()).toBe(0)
			t.expect(#s.world.warnings).toBe(0)
		end)
		t.it("makes the true whisper the loudest at the heart", function()
			local s = nebula()
			s.stand(PlaceRules.nebula.heart)
			local v = s.voices()
			t.expect(v[1].Volume > 2 * v[2].Volume and v[1].Volume > 2 * v[3].Volume).toBe(true)
		end)
		t.it("gives the true whisper a voice of its own", function()
			local s = nebula()
			s.stand({ 0, 0, 0 })
			local v = s.voices()
			t.expect(v[1].SoundId).toBe(Assets.sounds.whisper_true.id)
			t.expect(v[2].SoundId).toBe(Assets.sounds.whisper_false.id)
			t.expect(v[3].SoundId).toBe(Assets.sounds.whisper_false.id)
			t.expect(v[2].PlaybackSpeed ~= v[3].PlaybackSpeed).toBe(true)
		end)
		t.it("plays the ship's sounds where the server says", function()
			local s = nebula()
			s.fire("vault_open", V.new(1, 2, 3))
			t.expect(s.played).toEqual({ { "vault_open", V.new(1, 2, 3) } })
		end)
		t.it("sends the light toward the heart", function()
			local s = nebula()
			s.stand({ -100, 0, 0 })
			local w = PlaceRules.toWorld(NEBULA, PlaceRules.nebula.heart)
			local from = PlaceRules.toWorld(NEBULA, { -100, 0, 0 })
			local heart, start = V.new(w.x, w.y, w.z), V.new(from.x, from.y, from.z)
			local light = s.workspace:FindFirstChild("WhisperLight")
			t.expect((light.Position - start).Unit:Dot((heart - start).Unit) > 0.999).toBe(true)
			t.expect(light.CanCollide or light.CanQuery).toBe(false)
		end)
		t.it("keeps thinner fog and a still light, without mist, under ReducedMotion", function()
			local s = nebula()
			s.stand({ 0, 0, 0 })
			local full = s.lighting:FindFirstChild("WhisperFog").Density
			s.gui.ReducedMotionEnabled = true
			s.stand({ 0, 0, 0 }, 3)
			t.expect(s.lighting:FindFirstChild("WhisperFog").Density < full * 0.6).toBe(true)
			t.expect(s.workspace:FindFirstChild("WhisperMist")).toBeNil()
			t.expect(s.workspace:FindFirstChild("WhisperLight") ~= nil).toBe(true)
		end)
	end)

	t.describe("DiscoveryTitle", function()
		local function open(size, still)
			local s = { heard = {} }
			local w = Gui.new({ width = size[1], height = size[2], touch = size[3], stubs = { Sounds = { play = function(name)
				table.insert(s.heard, name)
			end } } })
			w.guiService.ReducedMotionEnabled = still == true
			s.w, s.Ui, s.titles = w, w.load("Ui"), w.load("DiscoveryTitle")
			s.titles.start()
			function s.labels()
				local out = {}
				for _, gui in w.playerGui:GetDescendants() do
					if gui.ClassName == "TextLabel" and gui:FindFirstAncestorOfClass("ScreenGui").Name == "DiscoveryTitle" then
						table.insert(out, gui)
					end
				end
				return out
			end
			function s.shown()
				local out = {}
				for _, label in s.labels() do
					table.insert(out, label.Text)
				end
				return out
			end
			function s.clean()
				t.expect(table.concat(w.errors, "; ")).toBe("")
				t.expect(table.concat(w.warnings, "; ")).toBe("")
			end
			return s
		end
		local DESKTOP = { 1280, 662, false }
		t.it("shows one title after the other and clears them", function()
			local s = open(DESKTOP)
			s.w.fire("Discovered", { id = "hollow_moon", name = "Hollow Moon", kind = "hidden" })
			s.w.fire("Discovered", { id = "crystal", name = "Crystal Planet", kind = "planet" })
			t.expect(s.shown()).toEqual({ "Hollow Moon", "Hidden place discovered" })
			t.expect(s.titles.isShowing()).toBe(true)
			s.w.advance(4)
			t.expect(s.shown()).toEqual({ "Crystal Planet", "New planet discovered" })
			s.w.advance(4)
			t.expect(#s.shown()).toBe(0)
			t.expect(s.titles.isShowing()).toBe(false)
			t.expect(s.heard).toEqual({ "discovery", "discovery" })
			s.w.fire("Discovered", { name = "Later", kind = "hidden" })
			t.expect(s.shown()[1]).toBe("Later")
			s.clean()
		end)
		for _, size in { { 1280, 662, false, 60, 24 }, { 1024, 710, true, 60, 24 }, { 800, 302, true, 36, 18 }, { 640, 302, true, 36, 18 } } do
			t.it(`{size[1]}x{size[2]}: stands in its place, large`, function()
				local s = open(size)
				s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				local labels = s.labels()
				t.expect(#labels).toBe(2)
				t.expect({ labels[1].TextSize, labels[2].TextSize }).toEqual({ size[4], size[5] })
				local at, scale = s.Ui.box("title"), s.Ui.view().scale
				for _, label in labels do
					local box = s.w.box(label)
					t.expect(box.x >= at.x * scale - 1 and box.x + box.w <= (at.x + at.w) * scale + 1).toBe(true)
					t.expect(box.y >= at.y * scale - 1 and box.y + box.h <= (at.y + at.h) * scale + 1).toBe(true)
				end
				s.clean()
			end)
		end
		t.it("waits for the end of a fight, and leaves the tracker its room until then", function()
			for _, size in { DESKTOP, { 640, 302, true } } do
				local s = open(size)
				s.Ui.setState({ fight = true })
				s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				s.w.advance(20)
				t.expect(#s.shown() + #s.heard).toBe(0)
				t.expect(s.titles.isShowing()).toBe(false)
				s.Ui.setState({ fight = false })
				s.w.advance(0.5)
				t.expect(#s.shown()).toBe(2)
				t.expect(s.titles.isShowing()).toBe(true)
				s.clean()
			end
		end)
		t.it("comes back when a fight begins while it shows", function()
			for _, size in { DESKTOP, { 640, 302, true } } do
				local s = open(size)
				s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				s.w.advance(1)
				s.Ui.setState({ fight = true })
				s.w.advance(30)
				t.expect(s.titles.isShowing()).toBe(false)
				s.Ui.setState({ fight = false })
				s.w.advance(1)
				t.expect(#s.shown()).toBe(2)
				t.expect(s.titles.isShowing()).toBe(true)
				s.w.advance(3)
				t.expect(#s.shown()).toBe(0)
				t.expect(#s.heard).toBe(1)
				s.clean()
			end
		end)
		t.it("waits while a window is open, and comes back when one was opened over it", function()
			for _, size in { DESKTOP, { 800, 302, true } } do
				local s = open(size)
				local window = s.Ui.window("Some", { title = "Some", w = 560, h = 420, phone = { w = 480, h = 280 } })
				window.open()
				s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				s.w.advance(20)
				t.expect(#s.shown()).toBe(0)
				t.expect(table.find(s.heard, "discovery")).toBeNil()
				t.expect(s.titles.isShowing()).toBe(false)
				window.close()
				s.w.advance(1)
				t.expect(#s.shown()).toBe(2)
				t.expect(s.titles.isShowing()).toBe(true)
				window.open()
				s.w.advance(20)
				t.expect(s.titles.isShowing()).toBe(false)
				t.expect(s.labels()[1].Parent.Visible).toBe(false)
				window.close()
				table.clear(s.heard)
				s.w.advance(1)
				t.expect(s.titles.isShowing()).toBe(true)
				s.w.advance(3)
				t.expect(#s.shown()).toBe(0)
				t.expect(table.find(s.heard, "discovery")).toBeNil()
				s.clean()
			end
		end)
		t.it("is drawn again when the screen becomes another one", function()
			local s = open(DESKTOP)
			s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
			s.w.input.TouchEnabled = true
			s.w.resize(640, 302)
			s.w.advance(0.5)
			t.expect(#s.shown()).toBe(2)
			t.expect(s.labels()[1].TextSize).toBe(36)
			s.clean()
		end)
		t.it("goes without a fade under ReducedMotion, and ignores nonsense", function()
			local s = open(DESKTOP, true)
			s.w.fire("Discovered", "x")
			s.w.fire("Discovered", { kind = "hidden" })
			t.expect(#s.shown()).toBe(0)
			s.w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
			t.expect(#s.shown()).toBe(2)
			s.w.advance(3.3)
			t.expect(#s.shown()).toBe(0)
			s.clean()
		end)
	end)
end

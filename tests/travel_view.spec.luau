-- The sign while the server holds a player, and the camera's turn on arrival (src/client/TravelView).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local Fakes = require("./helpers/fakes")
local FlightRules = require("../src/shared/FlightRules")

local V, CF = roblox.Vector3, roblox.CFrame

local function setup(options)
	options = options or {}
	local w = Fakes.new()
	local s = { w = w, faced = {}, sounds = {} }
	local shown = {}
	local subject = {}
	s.camera = {
		CFrame = CF.lookAt(V.new(0, 510, 0), V.new(100, 490, 0)),
		CameraType = options.cameraType or roblox.Enum.CameraType.Custom,
		CameraSubject = if options.watching then {} else subject,
	}
	local services = {
		GuiService = { ReducedMotionEnabled = options.reduced == true },
		Players = {
			LocalPlayer = {
				Character = {
					FindFirstChildOfClass = function()
						return subject
					end,
				},
			},
		},
	}
	services.ReplicatedStorage = { WaitForChild = function()
		return { WaitForChild = function()
			return FlightRules
		end }
	end }
	local siblings = {
		FlightController = {
			face = function(look)
				table.insert(s.faced, look)
			end,
		},
		Remotes = {
			event = function()
				return {
					OnClientEvent = {
						Connect = function(_, f)
							s.hear = f
						end,
					},
				}
			end,
		},
		Sounds = {
			play = function(name)
				table.insert(s.sounds, name)
			end,
		},
		-- what the sign looks like: "Travel sign on a screen" below
		Toasts = { add = function(name)
			local sign = { Name = name, Destroy = function(self)
				table.remove(shown, table.find(shown, self))
			end }
			table.insert(shown, sign)
			return sign
		end },
		Ui = {},
		UiKit = {},
	}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = { Parent = siblings },
		require = function(m)
			return m
		end,
		workspace = { CurrentCamera = s.camera },
		task = {
			delay = function(seconds, f)
				w.spawn(function()
					w.wait(seconds)
					f()
				end)
			end,
		},
		typeof = function(v)
			return if type(v) == "userdata" then "Vector3" else type(v)
		end,
		TweenInfo = { new = function() end },
	}
	for _, name in { "Instance", "Vector3", "CFrame", "UDim", "UDim2", "Enum", "Color3" } do
		env[name] = roblox[name]
	end
	luau.load(luau.compile(fs.readFile("src/client/TravelView.luau")), {
		debugName = "TravelView",
		environment = setmetatable(env, { __index = getfenv() }),
	})().start()
	function s.signs()
		return shown
	end
	return s
end

return function(t)
	t.describe("Travel sign", function()
		t.it("shows only when the hold lasts longer than 0.3 seconds", function()
			local s = setup()
			s.hear({ label = "Travelling to Crystal Planet..." })
			s.w.advance(0.25)
			t.expect(#s.signs()).toBe(0)
			s.hear({})
			s.w.advance(1)
			t.expect(#s.signs()).toBe(0)
			s.hear({ label = "Travelling to Crystal Planet..." })
			s.w.advance(0.4)
			t.expect(#s.signs()).toBe(1)
			s.hear({})
			t.expect(#s.signs()).toBe(0)
		end)

		t.it("is heard at once on every portal trip, and not after a respawn", function()
			local s = setup()
			s.hear({ label = "Travelling to Crystal Planet...", portal = true })
			t.expect(s.sounds).toEqual({ "portal_enter" })
			s.w.advance(0.2)
			s.hear({ look = V.new(0, 0, 1) })
			s.w.advance(1)
			t.expect(#s.signs()).toBe(0)
			s.hear({ label = "Returning..." })
			s.w.advance(1)
			s.hear({})
			t.expect(#s.sounds).toBe(1)
			s.hear({ label = "Travelling to Crystal Planet...", portal = true })
			s.w.advance(1)
			t.expect(#s.sounds).toBe(2)
		end)

		t.it("belongs to the last trip, and goes by itself if the end is never heard", function()
			local s = setup()
			s.hear({ label = "One" })
			s.w.advance(0.2)
			s.hear({})
			s.hear({ label = "Two" })
			s.w.advance(0.2)
			t.expect(#s.signs()).toBe(0)
			s.w.advance(0.2)
			t.expect(#s.signs()).toBe(1)
			s.hear({ label = "Three" })
			s.w.advance(0.4)
			t.expect(#s.signs()).toBe(1)
			s.w.advance(FlightRules.HOLD_GROUND + FlightRules.HOLD_LOAD) -- the server may hold that long
			t.expect(#s.signs()).toBe(1)
			s.w.advance(2)
			t.expect(#s.signs()).toBe(0)
		end)

	end)

	t.describe("Travel sign on a screen", function()
		local LONG = "Travelling to Wingfall Graveyard..."
		local function open(size, still)
			local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
				Sounds = { play = function() end },
				FlightController = { face = function() end },
			} })
			w.guiService.ReducedMotionEnabled = still == true
			w.Ui = w.load("Ui")
			w.load("TravelView").start()
			return w
		end
		local function part(root, name)
			for _, gui in root:GetDescendants() do
				if gui.Name == name then
					return gui
				end
			end
			return nil
		end
		for _, size in { { 1280, 662, false, 440, 72, 24, 14 }, { 1024, 710, true, 440, 72, 24, 14 }, { 800, 302, true, 320, 52, 18, 10 }, { 640, 302, true, 320, 52, 18, 10 } } do
			t.it(`{size[1]}x{size[2]}: stands over a toast in the room of the toasts, and lets every tap through`, function()
				local w = open(size)
				w.Ui.notify("An offered item is gone. Check the trade again.")
				w.fire("TravelState", { label = LONG })
				w.advance(0.5)
				local sign, toast = w.find("Toasts", "Holder", "TravelSign"), w.find("Toasts", "Holder", "Toast")
				local s, area = w.Ui.view().scale, w.Ui.box("toasts")
				local box = w.box(sign)
				t.expect(box.w).toBeCloseTo(math.min(size[4], area.w) * s, 1)
				t.expect(box.h).toBeCloseTo(size[5] * s, 1)
				t.expect(box.x >= area.x * s - 1 and box.x + box.w <= (area.x + area.w) * s + 1).toBe(true)
				t.expect(w.box(toast).y >= box.y + box.h).toBe(true)
				local label, bar = nil, part(sign, "Bar")
				for _, gui in sign:GetDescendants() do
					t.expect(gui.ClassName ~= "TextButton" and gui.Active ~= true).toBe(true)
					if gui.ClassName == "TextLabel" and gui.Text == LONG then
						label = gui
					end
				end
				t.expect(label.TextSize >= (if size[6] == 18 then 16 else 18)).toBe(true)
				t.expect(w.box(bar).h).toBeCloseTo(size[7] * s, 1)
				t.expect(w.box(bar).y >= w.box(label).y + w.box(label).h).toBe(true)
				t.expect(w.box(bar).y + w.box(bar).h <= box.y + box.h).toBe(true)
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
				w.fire("TravelState", {})
				t.expect(w.find("Toasts", "Holder", "TravelSign")).toBeNil()
			end)
		end

		t.it("moves its bar inside of its frame, but not under ReducedMotion", function()
			for _, still in { false, true } do
				local w = open({ 1280, 662, false }, still)
				w.fire("TravelState", { label = LONG })
				w.advance(0.5)
				local bar = part(w.find("Toasts", "Holder", "TravelSign"), "Bar")
				local fill, outer = part(bar, "Fill"), w.box(bar)
				local places = {}
				for _ = 1, 40 do
					w.rendered:Fire(0.1)
					w.advance(0.1)
					local box = w.box(fill)
					t.expect(box.x >= outer.x - 1 and box.x + box.w <= outer.x + outer.w + 1).toBe(true)
					places[math.round(box.x)] = true
				end
				local count = 0
				for _ in places do
					count += 1
				end
				if still then
					t.expect(count).toBe(1)
				else
					t.expect(count > 5).toBe(true)
				end
				t.expect(table.concat(w.errors, "; ")).toBe("")
			end
		end)
	end)

	t.describe("Camera on arrival", function()
		t.it("looks the way the player faces, as steeply as before, and turns the flight", function()
			local s = setup()
			local before = s.camera.CFrame
			s.hear({ look = V.new(0, 0, 1) })
			local look = s.camera.CFrame.LookVector
			t.expect(math.abs(look.X) < 1e-4 and look.Z > 0.9).toBe(true)
			t.expect(look.Y).toBeCloseTo(before.LookVector.Y, 1e-3)
			t.expect((s.camera.CFrame.Position - before.Position).Magnitude < 1e-3).toBe(true)
			t.expect(#s.faced).toBe(1)
		end)

		t.it("looks up or down as far as the server says", function()
			for _, tilt in { 5, -15 } do
				local s = setup()
				local before = s.camera.CFrame.Position
				s.hear({ look = V.new(0, 0, 1), tilt = tilt })
				local look = s.camera.CFrame.LookVector
				t.expect(math.abs(look.Y - math.sin(math.rad(tilt))) < 1e-4).toBe(true)
				t.expect(math.abs(look.X) < 1e-4 and look.Z > 0.9).toBe(true)
				t.expect((s.camera.CFrame.Position - before).Magnitude < 1e-3).toBe(true)
			end
			for _, odd in { 0 / 0, 90, "5" } do
				local s = setup()
				local before = s.camera.CFrame.LookVector.Y
				s.hear({ look = V.new(0, 0, 1), tilt = odd })
				t.expect(math.abs(s.camera.CFrame.LookVector.Y - before) < 1e-3).toBe(true)
			end
		end)

		t.it("leaves a scripted camera and one that watches something else alone", function()
			for _, options in { { cameraType = roblox.Enum.CameraType.Scriptable }, { watching = true } } do
				local s = setup(options)
				local before = s.camera.CFrame
				s.hear({ look = V.new(0, 0, 1) })
				t.expect(s.camera.CFrame).toBe(before)
			end
		end)

		t.it("does not turn without a look, or for nonsense", function()
			local s = setup()
			local before = s.camera.CFrame
			s.hear({})
			s.hear(nil)
			s.hear({ look = V.new(0, 1, 0) })
			t.expect(s.camera.CFrame).toBe(before)
			t.expect(#s.faced).toBe(0)
		end)
	end)
end

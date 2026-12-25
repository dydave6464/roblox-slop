-- The Core on the screen: its window with "Give", and the column with its light and its board.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Client = require("./helpers/map_client")
local CoreRules = require("../src/shared/CoreRules")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local WorldLight = require("../src/shared/WorldLight")
local cut = require("./helpers/cut_text")

local LONG = "WWWWWWWWWWWWWWWWWWWW" -- a name can have 20 letters
-- width and height of the interface, touch, UI size
local SCREENS = {}
for _, s in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
	for _, setting in { 0.9, 1, 1.15 } do
		table.insert(SCREENS, { s[1], s[2], s[3], setting })
	end
end
local ALL = {}
for _, id in { "quartz", "amethyst", "basalt", "obsidian", "frost_ore", "blue_ice", "slime_rock", "acid_glass", "moon_silver", "star_glass" } do
	ALL[id] = 1234
end
local FAR = { { name = LONG, power = 12345 }, { name = "Ana", power = 90 }, { name = "Bo", power = 1 } }

local function start(size, minerals, state, options)
	local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = { Sounds = { play = function() end } } })
	local shared = w.remoteFolder.Parent:FindFirstChild("Shared")
	w.newInstance("ModuleScript", "CoreRules", shared).props.module = CoreRules
	w.newInstance("ModuleScript", "WorldLight", shared).props.module = WorldLight
	w.notes = {}
	w.state = state or { filled = 0.43, players = 2, mine = 0.1, best = FAR }
	function w.answer(name)
		if name == "GetCoreState" then
			return w.state
		end
		return table.unpack(options and options.answer or { { count = 20, coins = 1000 } })
	end
	local Ui = w.load("Ui")
	Ui.setUiSize(size[4] or 1)
	Ui.notify = function(text)
		table.insert(w.notes, text)
	end
	w.load("State").start()
	w.spawn(w.load("CoreUi").start)
	w.profile = Profile.new()
	w.profile.minerals = minerals or { quartz = 20, amethyst = 3, glowing_crystal = 2 }
	w.fire("Profile", w.profile)
	w.prompt("StationCore")
	w.advance(0.1)
	return w
end

local function find(root, name)
	for _, gui in root and root:GetDescendants() or {} do
		if gui.Name == name then
			return gui
		end
	end
	return nil
end
local function window(w)
	return w.find("Window_Core", "Root", "Window")
end
local function isOpen(w)
	return w.find("Window_Core").Enabled
end
local function words(root)
	local out = {}
	for _, gui in root:GetDescendants() do
		if gui.ClassName == "TextLabel" then
			table.insert(out, gui.Text)
		end
	end
	return table.concat(out, " | ")
end

return function(t)
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	local function has(text, wanted)
		t.expect(if string.find(text, wanted, 1, true) then wanted else `no "{wanted}" in: {text}`).toBe(wanted)
	end
	local function asked(w)
		local out = {}
		for _, call in w.invoked do
			if call[1] == "CoreGive" then
				table.insert(out, call[2] or "all")
			end
		end
		return out
	end

	t.describe("The window of the Core", function()
		for _, screen in SCREENS do
			t.it(`fits {screen[1]}x{screen[2] + 58} at {screen[4] * 100} %`, function()
				local later = 1100 + 3000
				for name, case in {
					usual = { nil, nil },
					everything = { ALL, nil },
					empty = { {}, { filled = 0, players = 1, mine = 0, best = {} } },
					full = { ALL, { filled = 1, players = 12, mine = 0.5, comesAt = later, best = FAR } },
					half = { ALL, { filled = 0.7, players = 12, mine = 0.5, limited = true, best = FAR } },
				} do
					local w = start(screen, case[1], case[2])
					t.expect(isOpen(w)).toBe(true)
					local texts = {}
					for _, text in cut(w, window(w)) do
						if not string.find(text, LONG, 1, true) then -- a very long name ends in dots
							table.insert(texts, text)
						end
					end
					t.expect(if #texts > 0 then name .. ": " .. table.concat(texts, "; ") else "").toBe("")
					local room, touch = w.box(find(window(w), "Body")), w.load("Ui")
					local boxes = {}
					for _, part in { "Top", "Best", "Hint", "GiveAll", "List", "Empty" } do
						local gui = find(window(w), part)
						if gui then
							local b = w.box(gui)
							t.expect(if b.x >= room.x and b.y >= room.y and b.x + b.w <= room.x + room.w + 0.5 and b.y + b.h <= room.y + room.h + 0.5 then "in" else name .. " " .. part).toBe("in")
							for other, o in boxes do
								local over = math.min(b.x + b.w, o.x + o.w) - math.max(b.x, o.x) > 0.5 and math.min(b.y + b.h, o.y + o.h) - math.max(b.y, o.y) > 0.5
								t.expect(if over then `{name}: {part} on {other}` else "apart").toBe("apart")
							end
							boxes[part] = b
						end
					end
					for _, gui in window(w):GetDescendants() do
						if gui.ClassName == "TextButton" then
							local s = touch.sizeOf(gui)
							t.expect(s.X >= 47.9 and s.Y >= 47.9).toBe(true)
						end
					end
					clean(w)
				end
			end)
		end

		t.it("shows how full it is, what it takes with its Coins, and the best helpers", function()
			local w = start(SCREENS[2])
			local text = words(window(w))
			for _, wanted in { "43 %", "Quartz", "x20", "1K", "Amethyst", "x3", "2.25K", "3.25K", "Best helpers today", "1. " .. LONG, "12.3K", "2. Ana", "half of the Coins" } do
				has(text, wanted)
			end
			t.expect(string.find(text, "Glowing", 1, true)).toBeNil()
		end)

		t.it("has a crystal as its picture, no swords", function()
			local w = start(SCREENS[2])
			local seen = {}
			for _, gui in w.find("Window_Core"):GetDescendants() do
				if gui.ClassName == "ImageLabel" then
					seen[gui.Image] = true
				end
			end
			t.expect(seen[Assets.art.crystal.image]).toBe(true)
			t.expect(seen[Assets.art.power.image]).toBeNil()
		end)

		t.it("gives one kind or all, once at a time, and says what came of it", function()
			local w = start(SCREENS[8])
			find(find(window(w), "Row_amethyst"), "Give").Activated:Fire()
			w.advance(0.1)
			t.expect(asked(w)).toEqual({ "amethyst" })
			t.expect(w.notes).toEqual({ "20 minerals for the Core: +1K Coins" })
			local answer = w.answer
			function w.answer(...)
				w.wait(1)
				return answer(...)
			end
			find(window(w), "GiveAll").Activated:Fire()
			find(window(w), "GiveAll").Activated:Fire()
			find(find(window(w), "Row_quartz"), "Give").Activated:Fire()
			t.expect(asked(w)).toEqual({ "amethyst", "all" })
			w.advance(1.5)
			t.expect(find(window(w), "GiveAll"):GetAttribute("UiEnabled")).toBe(true)
			clean(w)
		end)

		t.it("says why nothing was taken", function()
			for why, wanted in { full = "full already", half = "Others can help too: you gave your half", too_far = "closer", odd = "did not work" } do
				local w = start(SCREENS[2], nil, nil, { answer = { nil, why } })
				find(window(w), "GiveAll").Activated:Fire()
				w.advance(0.1)
				has(w.notes[1], wanted)
			end
		end)

		t.it("follows the server and the backpack while it is open", function()
			local w = start(SCREENS[2])
			w.fire("CoreState", { filled = 0.8, players = 3, mine = 0.5, limited = true, best = FAR })
			has(words(window(w)), "80 %")
			has(words(window(w)), "Others can help too: you gave your half")
			t.expect(find(window(w), "GiveAll"):GetAttribute("UiEnabled")).toBe(false)
			-- the others stopped: no limit, and not a word about one
			w.fire("CoreState", { filled = 0.8, players = 3, mine = 0.5, limited = false, best = FAR })
			t.expect(string.find(words(window(w)), "your half", 1, true)).toBeNil()
			t.expect(find(window(w), "GiveAll"):GetAttribute("UiEnabled")).toBe(true)
			w.fire("CoreState", { filled = 1, players = 3, mine = 0.5, best = FAR, comesAt = 1000 + w.now + 90 })
			has(words(window(w)), "Full! The Star Heart comes in 1:30")
			w.advance(30)
			has(words(window(w)), "Full! The Star Heart comes in 1:0")
			w.fire("CoreState", { filled = 0, players = 3, mine = 0, best = {} })
			has(words(window(w)), "0 %")
			w.profile.minerals = {}
			w.fire("Profile", w.profile)
			has(words(window(w)), "Mine common and uncommon minerals")
			clean(w)
		end)

		t.it("closes when the player goes away", function()
			local w = start(SCREENS[2])
			w.stand(40, 500, 0)
			w.advance(1)
			t.expect(isOpen(w)).toBe(false)
			clean(w)
		end)
	end)

	t.describe("CoreView", function()
		local SPOT = Layout.station.core
		local function column(options)
			local w = start(SCREENS[2])
			w.guiService.ReducedMotionEnabled = options and options.reduced or false
			local model = w.newInstance("Model", "StationCore")
			local light = w.newInstance("Part", "CoreLight", model)
			local height, width = SPOT.light.height, SPOT.light.width
			light.Size = roblox.Vector3.new(height, width, width)
			light.CFrame = roblox.CFrame.new(SPOT.pos.x, 0, SPOT.pos.z) * roblox.CFrame.Angles(0, 0, math.pi / 2)
			light.Transparency = 1
			local lamp = w.newInstance("PointLight", "PointLight", light)
			local label = w.newInstance("TextLabel", "Label", w.newInstance("BillboardGui", "Sign", w.newInstance("Part", "SignPart", model)))
			local board = w.newInstance("Part", "CoreBoard", model)
			w.collection:AddTag(light, "CoreLight")
			w.spawn(w.load("CoreView").start)
			w.collection:AddTag(board, "CoreBoard") -- streams in later
			return w, light, lamp, label, board
		end

		t.it("raises the light from the foot, for everybody the same, also with Reduced Motion", function()
			for _, reduced in { false, true } do
				local w, light, lamp, label = column({ reduced = reduced })
				for _, filled in { 0.43, 0.5, 1, 0 } do
					w.fire("CoreState", { filled = filled, players = 2, mine = 0, best = {}, comesAt = 5000 })
					local bottom = light.CFrame.Position.Y - light.Size.X / 2
					t.expect(bottom).toBeCloseTo(SPOT.pos.y + SPOT.light.from, 1e-3)
					t.expect(light.Size.X).toBeCloseTo(SPOT.light.height * math.max(filled, 0.004), 1e-3)
					t.expect(light.Size.Y).toBe(SPOT.light.width)
					t.expect(light.Transparency).toBeCloseTo(if filled > 0 then 0.1 else 1, 1e-6)
					t.expect(lamp.Brightness).toBeCloseTo(WorldLight.MAX * filled, 1e-6)
					t.expect(label.Text).toBe("THE CORE " .. CoreRules.percent(filled))
				end
				w.advance(3)
				t.expect(light.Transparency).toBe(1) -- the pulse of the full one is over
				clean(w)
			end
		end)

		t.it("writes the board: how full, the time, the names", function()
			local w, _, _, _, board = column()
			has(words(board), "43 %")
			has(words(board), "2. Ana")
			t.expect(table.concat(cut(w, board), "; ")).toBe("")
			w.fire("CoreState", { filled = 1, players = 2, mine = 0, best = { { name = "Bo", power = 7 } }, comesAt = 1000 + w.now + 90 })
			has(words(board), "Full! The Star Heart comes in 1:30")
			has(words(board), "1. Bo")
			w.advance(20)
			has(words(board), "comes in 1:1")
			board:Destroy()
			w.fire("CoreState", { filled = 0, players = 2, mine = 0, best = {} })
			clean(w)
		end)
	end)
end

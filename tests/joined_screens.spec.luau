-- Parts that different modules bring to one window, one button or one sign, with all of these modules as they are.
local roblox = require("@lune/roblox")

local Book = require("../src/shared/Book")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")

local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }

local function find(root, name)
	for _, gui in root:GetDescendants() do
		if gui.Name == name then
			return gui
		end
	end
	return nil
end

return function(t)
	local function clean(w)
		t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
	end
	local function start(size, names, stubs)
		local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = stubs })
		w.load("State").start()
		for _, name in names do
			w.load(name).start()
		end
		w.profile = Profile.new()
		w.fire("Profile", w.profile)
		w.advance(0.1)
		return w
	end

	t.describe("Codes in Settings", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: a tab beside Sound, whichever module starts first, and a code works`, function()
				for _, names in { { "Sounds", "CodesUi" }, { "CodesUi", "Sounds" } } do
					local w = start(size, names, {}) -- the real Sounds
					find(w.playerGui, "Hud_sound").Activated:Fire()
					w.advance(0.1)
					local window = w.find("Window_Settings")
					t.expect(window.Enabled).toBe(true)
					t.expect(find(window, "Mode_all") ~= nil).toBe(true) -- Sound is the first page
					local tab = find(window, "Tab_codes")
					local box = w.box(tab)
					t.expect(math.min(box.w, box.h) / w.load("Ui").view().scale >= 48).toBe(true)
					t.expect(box.x >= 0 and box.y >= 0 and box.x + box.w <= size[1] and box.y + box.h <= size[2]).toBe(true)
					tab.Activated:Fire()
					w.advance(0.1)
					t.expect(find(window, "Mode_all")).toBeNil()
					t.expect(cutText(w, window)).toEqual({})
					w.answer = function()
						return { coins = 500 }
					end
					find(window, "Field").Text = "wings"
					find(window, "Redeem").Activated:Fire()
					w.advance(0.1)
					t.expect(w.invoked[#w.invoked]).toEqual({ "RedeemCode", "wings" })
					t.expect(find(window, "Answer").Text).toBe("You got 500 Coins!")
					find(window, "Tab_sound").Activated:Fire()
					w.advance(0.1)
					t.expect(find(window, "Mode_all") ~= nil).toBe(true)
					clean(w)
				end
			end)
		end
	end)

	t.describe("The pages of Settings", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: Sound, Codes and Goal in this order, each whole and with its own choice`, function()
				for _, names in { { "Sounds", "UiSize", "CodesUi", "GoalLine", "NextGoalUi" }, { "NextGoalUi", "GoalLine", "CodesUi", "UiSize", "Sounds" } } do
					local w = start(size, names, {})
					find(w.playerGui, "Hud_sound").Activated:Fire()
					w.advance(0.1)
					local window = w.find("Window_Settings")
					local function press(name)
						find(window, name).Activated:Fire()
						w.advance(0.1)
					end
					local function onlyPage(own)
						for _, name in { "Mode_all", "Redeem", "Goal_Hide" } do
							t.expect(find(window, name) ~= nil).toBe(name == own)
						end
						t.expect(cutText(w, window)).toEqual({})
					end
					local function chosen(name)
						local ring = find(find(window, name), "Ring")
						return ring ~= nil and ring.Visible
					end
					-- beside each other on a phone, else below each other
					local along, long = if w.load("Ui").view().kind == "phone" then "x" else "y", if w.load("Ui").view().kind == "phone" then "w" else "h"
					local last = 0
					for _, name in { "Tab_sound", "Tab_codes", "Tab_goal" } do
						local box = w.box(find(window, name))
						t.expect(math.min(box.w, box.h) / w.load("Ui").view().scale >= 48).toBe(true)
						t.expect(box[along] >= last and box.x >= 0 and box.y >= 0 and box.x + box.w <= size[1] and box.y + box.h <= size[2]).toBe(true)
						last = box[along] + box[long]
					end
					onlyPage("Mode_all")
					press("Mode_musicOff")
					t.expect(w.invoked[#w.invoked]).toEqual({ "SoundMode", "musicOff" })
					press("Tab_codes")
					onlyPage("Redeem")
					press("Tab_goal")
					onlyPage("Goal_Hide")
					press("Goal_Hide")
					t.expect(w.invoked[#w.invoked]).toEqual({ "GoalOff", true })
					-- the server's answer to both, then each page still shows what was chosen
					w.fire("Profile", { soundMode = "musicOff", goalOff = true }, {})
					w.advance(0.1)
					t.expect({ chosen("Goal_Hide"), chosen("Goal_Show") }).toEqual({ true, false })
					press("Tab_sound")
					onlyPage("Mode_all")
					t.expect({ chosen("Mode_musicOff"), chosen("Mode_all") }).toEqual({ true, false })
					t.expect(#w.invoked).toBe(2)
					clean(w)
				end
			end)
		end
	end)

	-- All modules start at once and some wait for something first, so nothing may stand where it does because it came first.
	t.describe("The order in which the modules start", function()
		local NAMES = {
			"Sounds", "Hud", "Inventory", "BookUi", "PlotUi", "StoreUi", "MeditationController", "RewardsUi", "CrewUi", "CrewMarks", "CodesUi", "NextGoalUi",
			"GoalLine", "Tracker", "StarMap", "EventUi", "DiscoveryTitle", "TradeUi", "FlightController", "FlockUi", "FriendsTag", "FirstFlightUi",
		}
		local function noGuns()
			return {
				GunVisuals = { build = function()
					error("no pictures here")
				end },
				FightController = { isFighting = function()
					return false
				end, onChange = function() end },
			}
		end
		-- layers of the same height that never lie over each other: their boxes are apart (hud_screen.spec, ui_layout.spec)
		local APART = { HudButtons = true, BossBar = true, GunUi = true, Tracker = true, FlockTag = true, FriendsTag = true, CrewHealth = true }

		-- What is where: every part that stands in a layer, the height of the layer, and the tabs of the shared windows.
		local function picture(w): { [string]: string }
			local seen = {}
			for _, gui in w.playerGui:GetChildren() do
				local root = gui:FindFirstChild("Root")
				if gui.ClassName == "ScreenGui" then
					seen[gui.Name] = tostring(gui.DisplayOrder)
				end
				for _, part in if root and gui.Enabled ~= false then root:GetChildren() else {} do
					if part:IsA("GuiObject") and part.Visible then
						local box = w.box(part)
						seen[`{gui.Name}.{part.Name}`] = string.format("%.0f %.0f %.0f %.0f", box.x, box.y, box.w, box.h)
					end
				end
			end
			return seen
		end

		local ORDERS = { {}, {}, {} } -- as they lie in the folder, the other way round, and from the middle on
		for i, name in NAMES do
			ORDERS[1][i], ORDERS[2][#NAMES + 1 - i], ORDERS[3][(i + #NAMES // 2) % #NAMES + 1] = name, name, name
		end

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: gives the same screen, the same tabs and Rewards before Crew`, function()
				local first = nil
				for _, names in ORDERS do
					local w = start(size, names, noGuns())
					local seen = picture(w)
					local rewards, crew = find(w.playerGui, "Hud_rewards"), find(w.playerGui, "Hud_crew")
					if seen["HudButtons.Hud_more"] then
						find(w.playerGui, "Hud_more").Activated:Fire()
						w.advance(0.5)
						for _, button in find(w.playerGui, "Sheet"):GetDescendants() do
							if string.find(button.Name, "^Hud_") then
								seen[`More.{button.Name}`] = tostring(button.Position)
							end
						end
					end
					local a, b = w.box(rewards), w.box(crew)
					t.expect(a.y < b.y - 1 or (math.abs(a.y - b.y) <= 1 and a.x < b.x)).toBe(true)
					find(w.playerGui, "Hud_inventory").Activated:Fire()
					w.advance(0.5)
					for _, tab in w.find("Window_Wings"):GetDescendants() do
						if string.find(tab.Name, "^Tab_") then
							seen[tab.Name] = tostring(tab.Position)
						end
					end
					first = first or seen
					t.expect(seen).toEqual(first)
					clean(w)
				end
			end)
		end

		t.it("gives no two layers that can cover each other the same height", function()
			local w = start(SCREENS[1], NAMES, noGuns())
			for name, order in { GunCross = 4, MeditationFx = 0, HudMore = 15 } do -- made when they are needed
				local gui = w.find(name)
				if gui then
					t.expect(gui.DisplayOrder).toBe(order)
				else
					w.load("Ui").layer(name, order)
				end
			end
			local by = {}
			for _, gui in w.playerGui:GetChildren() do
				if gui.ClassName == "ScreenGui" and gui.Name ~= "UiRuler" and not APART[gui.Name] and not string.find(gui.Name, "^Window_") then
					if by[gui.DisplayOrder] then
						error(`{gui.Name} and {by[gui.DisplayOrder]} have the same height`, 0)
					end
					by[gui.DisplayOrder] = gui.Name
				end
			end
		end)

		t.it("shows the events in the same turn, whichever is told first", function()
			local first = nil
			for _, kinds in { { "arena", "meteor", "weather" }, { "weather", "arena", "meteor" }, { "meteor", "weather", "arena" } } do
				local w = start(SCREENS[1], {}, {})
				local Ui = w.load("Ui")
				for _, kind in kinds do
					Ui.setEvent(kind, { art = kind, color = "gold", endsAt = 1e9, onClick = function() end })
				end
				local turns = {}
				for i = 1, 6 do
					w.advance(4)
					turns[i] = find(w.playerGui, "Hud_event"):GetAttribute("Art")
				end
				first = first or turns
				t.expect(turns).toEqual(first)
			end
		end)
	end)

	t.describe("The red dot of the Book", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: shows on the Wings button while a reward waits`, function()
				local w = start(size, { "BookUi", "Inventory" })
				local button = find(w.playerGui, "Hud_inventory")
				local function dots()
					local n = 0
					for _, gui in button:GetDescendants() do
						n += if gui.ClassName == "TextLabel" and gui.Text == "!" then 1 else 0
					end
					return n
				end
				t.expect(dots()).toBe(0)
				local left = Book.steps[1].entries
				for wingType in Catalog.wings do
					for _, mutation in Book.mutations(wingType) do
						if left > 0 then
							w.profile.book[Bonus.bookKey(wingType, mutation)] = true
							left -= 1
						end
					end
				end
				t.expect(Book.stepState(w.profile, Book.steps[1].entries)).toBe("ready")
				w.fire("Profile", w.profile)
				w.fire("Profile", w.profile)
				t.expect(dots()).toBe(1)
				w.profile.book = {}
				w.fire("Profile", w.profile)
				t.expect(dots()).toBe(0)
				clean(w)
			end)
		end
	end)

	t.describe("The signs over a cube", function()
		t.it("stand in one another without a line over another, in both rows, for every wing", function()
			for wingType in Catalog.wings do
				for _, number in { 1, Catalog.constants.plotCubes + 1 } do
					local visuals = { onArrived = function() end, build = function()
						error("no models here")
					end }
					local w = Client.new({ width = 1280, height = 662, stubs = { Sounds = { play = function() end }, WingVisuals = visuals } })
					function visuals.build()
						local model = w.newInstance("Model")
						model.Clone = function()
							return model
						end
						model.Destroy, model.PivotTo, model.ScaleTo = function() end, function() end, function() end
						model.GetBoundingBox = function()
							return roblox.CFrame.new(), roblox.Vector3.new(12, 8, 3)
						end
						return model
					end
					w.camera.CFrame = roblox.CFrame.new()
					w.load("State").start()
					w.load("PlotUi").start()
					w.spawn(w.load("PlotSigns").start)
					local plot = w.newInstance("Model", "Plot")
					plot:SetAttribute("OwnerUserId", 7)
					local cube = w.newInstance("Part", "Cube", plot)
					cube.Position, cube.CFrame, cube.Transparency = roblox.Vector3.new(0, 0, -20), roblox.CFrame.new(0, 0, -20), 0.8
					for key, value in { WingType = wingType, Mutation = "charged", Stars = 3, Cube = number, Income = 123456 } do
						cube:SetAttribute(key, value)
					end
					w.collection:AddTag(cube, "PlotCube")
					w.advance(1)
					w.rendered:Fire(0.02)
					local label, income = cube:FindFirstChild("WingLabel"), cube:FindFirstChild("IncomeSign")
					t.expect(label ~= nil and income ~= nil).toBe(true)
					t.expect(income.Size == label.Size).toBe(true) -- the same board in the same place
					t.expect(income.StudsOffset == label.StudsOffset).toBe(true)
					local lowest = 0
					for _, line in label:GetChildren() do
						if line:IsA("GuiObject") then
							lowest = math.max(lowest, line.Position.Y.Scale + line.Size.Y.Scale)
						end
					end
					local line = income:FindFirstChild("Income")
					t.expect(line.Text).toBe("+123K/min")
					t.expect(line.Position.Y.Scale >= lowest and line.Position.Y.Scale + line.Size.Y.Scale <= 1).toBe(true)
					clean(w)
				end
			end
		end)
	end)
end

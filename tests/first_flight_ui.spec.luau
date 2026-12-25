-- First Flight on the screen: the line with "3/8" and the pay, the green second, the list of steps.
local Client = require("./helpers/map_client")
local Explore = require("../src/shared/Explore")
local FirstFlight = require("../src/shared/FirstFlight")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local cutText = require("./helpers/cut_text")

local ORDER = { "fly", "crystal", "mine", "sell", "pickaxe", "place", "collect", "fight" }
-- width and height of the interface, touch, smallest text
local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 }, { 1920, 1022, false, 18 }, { 932, 372, true, 16 } }

local function at(id)
	local p = Profile.new()
	p.firstFlight.fly = 0
	for _, step in ORDER do
		if step == id then
			break
		end
		p.firstFlight[step] = true
	end
	if id ~= "fly" and id ~= "crystal" then
		Explore.discover(p, "crystal")
	end
	return p
end

-- Everything that the line can say, on foot, wherever the player is.
local function everyText(touch)
	local texts, known = {}, {}
	local function add(profile, here)
		local text = FirstFlight.text(profile, touch, false, here)
		if text and not known[text] then
			known[text] = true
			table.insert(texts, text)
		end
	end
	for _, id in ORDER do
		for _, place in { "station", "crystal", "space" } do
			for _, own in { false, true } do
				for _, kind in { "none", "minerals", "coins", "energy" } do
					local p = at(id)
					p.minerals = if kind == "minerals" then { quartz = 30 } else {}
					p.coins = if kind == "coins" then 1e6 else 0
					p.energy.crystal = if kind == "energy" then 10 else nil
					for _, state in { "idle", "warning", "active", "cooldown" } do
						add(p, { place = place, plot = own, leads = own, device = { state = state, progress = 0 } })
						add(p, { place = place, at = Layout.planets.crystal.regions[1].middle, device = { state = state, progress = 0 } })
					end
				end
			end
		end
	end
	return texts
end

return function(t)
	local device = nil -- what the server said last of the first guardian
	local function start(size, profile, still)
		local sounds = {}
		local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
			Sounds = { play = function(name)
				table.insert(sounds, name)
			end },
			FlightController = { isFlying = function()
				return false
			end },
			BossFx = { stateOf = function()
				return device
			end },
		} })
		w.sounds = sounds
		w.guiService.ReducedMotionEnabled = still == true
		w.input.KeyboardEnabled = not size[3]
		w.Ui = w.load("Ui")
		w.load("State").start()
		w.goal = w.load("GoalLine")
		w.goal.start()
		w.load("FirstFlightUi").start()
		local pad = Layout.planets.crystal.pad.pos
		w.stand(pad.x, pad.y + 3, pad.z) -- where most steps are done
		if profile then
			w.fire("Profile", profile)
			w.advance(1)
		end
		return w
	end
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	local function texts(gui)
		local out = {}
		for _, one in gui:GetDescendants() do
			if one.ClassName == "TextLabel" then
				table.insert(out, (string.gsub(one.Text, "<.->", "")))
			end
		end
		return table.concat(out, " | ")
	end
	local function inside(root, name)
		for _, gui in root:GetDescendants() do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	local function has(text, part)
		return string.find(text, part, 1, true) ~= nil
	end
	local function flying(w)
		local root = w.find("RewardFx", "Root")
		local n = 0
		for _, gui in if root then root:GetChildren() else {} do
			n += if gui.ClassName == "ImageLabel" then 1 else 0
		end
		return n
	end

	t.describe("First Flight: the line", function()
		t.it("says which step it is and what it pays, the pay not on a phone", function()
			local w = start(SCREENS[1], at("mine"))
			local said = texts(w.goal.shown())
			t.expect(has(said, "2/8")).toBe(true)
			t.expect(has(said, FirstFlight.text(at("mine"), false, false))).toBe(true)
			t.expect(inside(w.goal.shown(), "Pay").Text).toBe(FirstFlight.view(at("mine"))[3].reward)
			clean(w)
			w = start(SCREENS[3], at("mine"))
			t.expect(has(texts(w.goal.shown()), FirstFlight.text(at("mine"), true, false))).toBe(true)
			t.expect(inside(w.goal.shown(), "Pay")).toBeNil()
			clean(w)
		end)

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: says how long the device recharges`, function()
				local p = at("fight")
				p.energy.crystal = 10
				local w = start(size, p)
				t.expect(has(texts(w.goal.shown()), " s")).toBe(false)
				device = { state = "cooldown", progress = 0, endsAt = 1000 + w.now + 35 }
				w.advance(0.5)
				local line = w.goal.shown()
				t.expect(has(texts(line), "35 s") or has(texts(line), "34 s")).toBe(true)
				w.advance(10)
				t.expect(has(texts(line), "25 s") or has(texts(line), "24 s")).toBe(true)
				t.expect(cutText(w, line)).toEqual({})
				local pay = inside(line, "Pay")
				for _, label in line:GetDescendants() do
					if pay and label.ClassName == "TextLabel" and label ~= pay then
						local a, b = w.box(pay), w.box(label)
						t.expect(a.x + a.w <= b.x + 0.5 or b.x + b.w <= a.x + 0.5).toBe(true)
					end
				end
				device = nil
				clean(w)
			end)
			t.it(`{size[1]}x{size[2]}: every step is shown whole, and the pay beside it`, function()
				for _, id in ORDER do
					local w = start(size, at(id))
					local line = w.goal.shown()
					for _, label in line:GetChildren() do
						if label.ClassName == "TextLabel" then
							local text = string.gsub(label.Text, "<.->", "")
							local room = w.Ui.sizeOf(label)
							local bounds = w.Ui.textBounds(text, "body", label.TextSize, room.X)
							t.expect(label.TextSize >= size[4] and bounds.Y <= room.Y and bounds.X <= room.X).toBe(true)
						end
					end
					local pay = inside(line, "Pay")
					if pay then
						local a, b = w.box(line:FindFirstChild("Text")), w.box(pay)
						t.expect(a.x + a.w <= b.x).toBe(true)
						t.expect(b.x + b.w <= w.box(line).x + w.box(line).w).toBe(true)
					end
					t.expect(w.box(inside(line, "Open")).h >= 48).toBe(true)
					clean(w)
				end
			end)
		end

		for _, size in SCREENS do
			for _, uiSize in { 0.9, 1, 1.15 } do
				t.it(`{size[1]}x{size[2]} at {uiSize * 100} %: whatever it can say is shown whole`, function()
					local w = start(size, at("fight"))
					w.Ui.setUiSize(uiSize)
					local texts = everyText(size[3])
					t.expect(#texts >= 20).toBe(true)
					local cut = {}
					for _, text in texts do
						w.goal.setSource(function()
							return { text = text, tag = "8/8", color = "gold", pay = "1K Coins, 5 Energy Crystals" }
						end)
						w.goal.refresh()
						w.advance(0.3)
						local label = w.goal.shown() and w.goal.shown():FindFirstChild("Text")
						local room = label and w.Ui.sizeOf(label)
						local bounds = label and w.Ui.textBounds(text, "body", label.TextSize, room.X)
						if not label or label.TextSize < size[4] or bounds.Y > room.Y or bounds.X > room.X then
							table.insert(cut, text)
						end
					end
					t.expect(table.concat(cut, " | ")).toBe("")
					clean(w)
				end)
			end
		end

		t.it("has room for the pay of every step on a desktop", function()
			for _, id in ORDER do
				local w = start(SCREENS[1], at(id))
				t.expect(inside(w.goal.shown(), "Pay") ~= nil).toBe(true)
			end
		end)

		t.it("is green for a second after a step, with sound and Coins that fly, then shows the next one", function()
			local w = start(SCREENS[1], at("sell"))
			local paid = at("pickaxe")
			paid.coins = 900
			w.fire("Profile", paid)
			local said = texts(w.goal.shown())
			t.expect(has(said, "Sell your minerals: done!") and has(said, "4/8")).toBe(true)
			t.expect(inside(w.goal.shown(), "Pay").Text).toBe("+" .. FirstFlight.view(at("sell"))[4].reward)
			t.expect(table.concat(w.sounds, " ")).toBe("coins_sell")
			t.expect(flying(w) > 0).toBe(true)
			w.advance(1.3)
			t.expect(has(texts(w.goal.shown()), "done!")).toBe(false)
			t.expect(has(texts(w.goal.shown()), FirstFlight.text(paid, false, false))).toBe(true)
			t.expect(flying(w)).toBe(0)
			clean(w)
		end)

		t.it("flies nothing with Reduced Motion, but still sounds and turns green", function()
			local w = start(SCREENS[3], at("sell"), true)
			local paid = at("pickaxe")
			paid.coins = 900
			w.fire("Profile", paid)
			t.expect(has(texts(w.goal.shown()), "done!")).toBe(true)
			t.expect(flying(w)).toBe(0)
			t.expect(#w.sounds).toBe(1)
			clean(w)
		end)

		t.it("shows the last step for its second too, and is gone after it", function()
			local w = start(SCREENS[1], at("fight"))
			w.fire("Profile", at("over"))
			t.expect(has(texts(w.goal.shown()), "8/8")).toBe(true)
			w.advance(1.5)
			t.expect(w.goal.shown()).toBeNil()
			clean(w)
		end)

		-- each: what hides the line, and a function that takes it away
		local HIDES = {
			window = function(w)
				local other = w.Ui.window("Shop", { title = "Shop" })
				other.open()
				return other.close
			end,
			fight = function(w)
				w.Ui.setState({ fight = true })
				return function()
					w.Ui.setState({ fight = false })
				end
			end,
			banner = function(w)
				w.Ui.banner({ color = "red", title = "An event", text = "Something happens." })
				return function()
					w.advance(8)
				end
			end,
		}
		local function pay(id, coins)
			local p = at(id)
			p.coins = coins
			return p
		end
		local function count(list, what)
			local n = 0
			for _, one in list do
				n += if one == what then 1 else 0
			end
			return n
		end
		local function isGreen(w)
			return w.goal.shown() ~= nil and has(texts(w.goal.shown()), "done!")
		end

		for name, hide in HIDES do
			t.it(`keeps a finished step behind a {name} and celebrates it once, for a whole second, afterwards`, function()
				for _, size in if name == "banner" then { SCREENS[3], SCREENS[4] } else SCREENS do
					for _, last in { false, true } do
						local w = start(size, at(if last then "fight" else "sell"))
						local stop = hide(w)
						local paid = pay(if last then "over" else "pickaxe", 900)
						w.fire("Profile", paid)
						w.advance(3)
						t.expect(w.goal.shown()).toBeNil()
						t.expect(count(w.sounds, "coins_sell")).toBe(0)
						if name == "banner" then
							while not w.goal.shown() do
								w.advance(0.1)
							end
						else
							stop()
							w.advance(0.25)
						end
						t.expect(isGreen(w)).toBe(true)
						t.expect(flying(w) > 0).toBe(true)
						t.expect(count(w.sounds, "coins_sell")).toBe(1)
						w.advance(0.6)
						t.expect(isGreen(w)).toBe(true)
						w.fire("Profile", paid) -- any other change of the profile
						w.advance(1)
						t.expect(isGreen(w)).toBe(false)
						t.expect(w.goal.shown() ~= nil).toBe(not last)
						w.advance(5)
						t.expect(count(w.sounds, "coins_sell")).toBe(1)
						t.expect(flying(w)).toBe(0)
						clean(w)
					end
				end
			end)
		end

		t.it("goes before the server's toast, and gives way to it afterwards where there is no room for both", function()
			for _, size in { SCREENS[3], SCREENS[4] } do
				for _, toastFirst in { true, false } do
					local w = start(size, at("sell"))
					if toastFirst then
						w.Ui.notify("First Flight 4/8: Sell your minerals. +1.8K Coins", "good")
					end
					w.fire("Profile", pay("pickaxe", 900))
					if not toastFirst then
						w.Ui.notify("First Flight 4/8: Sell your minerals. +1.8K Coins", "good")
					end
					t.expect(isGreen(w)).toBe(true)
					t.expect(count(w.sounds, "coins_sell")).toBe(1)
					local toast = w.find("Toasts", "Holder", "Toast")
					local a, b = w.box(w.goal.shown()), w.box(toast)
					t.expect(b.y >= a.y + a.h).toBe(true)
					w.advance(1.3)
					t.expect(isGreen(w)).toBe(false)
					w.advance(5)
					t.expect(has(texts(w.goal.shown()), FirstFlight.text(at("pickaxe"), true, false))).toBe(true)
					t.expect(count(w.sounds, "coins_sell")).toBe(1)
					clean(w)
				end
			end
		end)

		t.it("celebrates a step that comes during the second of another after it", function()
			local w = start(SCREENS[1], at("sell"))
			w.fire("Profile", at("pickaxe"))
			w.advance(0.5)
			w.fire("Profile", at("place"))
			t.expect(has(texts(w.goal.shown()), "Sell your minerals: done!")).toBe(true)
			w.advance(0.8)
			t.expect(has(texts(w.goal.shown()), "Buy the Iron Pickaxe: done!")).toBe(true)
			t.expect(#w.sounds).toBe(2)
			w.advance(1.3)
			t.expect(isGreen(w)).toBe(false)
			t.expect(#w.sounds).toBe(2)
			clean(w)
		end)

		t.it("shows the sum of what several steps pay, at once or behind a window", function()
			for _, apart in { false, true } do
				local w = start(SCREENS[1], at("place"))
				local other = w.Ui.window("Plot", { title = "Plot" })
				other.open()
				if apart then
					w.fire("Profile", at("collect"))
				end
				w.fire("Profile", at("fight"))
				other.close()
				w.advance(0.25)
				-- half a minute of Coins each, and the crystals of the second
				t.expect(FirstFlight.view(at("place"))[6].reward).toBe("951 Coins")
				t.expect(inside(w.goal.shown(), "Pay").Text).toBe("+1.9K Coins, 5 Energy Crystals")
				t.expect(has(texts(w.goal.shown()), "2 steps done!") and has(texts(w.goal.shown()), "7/8")).toBe(true)
				t.expect(count(w.sounds, "coins_sell")).toBe(1)
				clean(w)
			end
		end)

		t.it("is away in a fight on every screen, so that no tap opens the list", function()
			for _, size in SCREENS do
				local w = start(size, at("fight"))
				t.expect(w.goal.shown() ~= nil).toBe(true)
				w.Ui.setState({ fight = true })
				w.advance(0.25)
				t.expect(w.goal.shown()).toBeNil()
				w.Ui.setState({ fight = false })
				w.advance(0.25)
				t.expect(w.goal.shown() ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("does not celebrate steps that an older player is only ticked for", function()
			local old = Profile.new()
			old.pickaxe = "steel"
			local w = start(SCREENS[1], old)
			local ticked = table.clone(old)
			ticked.firstFlight = table.clone(old.firstFlight)
			t.expect(FirstFlight.tickPast(ticked)).toBe(true)
			w.fire("Profile", ticked)
			t.expect(has(texts(w.goal.shown()), "done!")).toBe(false)
			t.expect(#w.sounds).toBe(0)
			clean(w)
		end)
	end)

	t.describe("First Flight: the list", function()
		local function open(size, profile)
			local w = start(size, profile)
			inside(w.goal.shown(), "Open").Activated:Fire()
			w.advance(0.3)
			w.body = inside(w.playerGui:FindFirstChild("Window_FirstFlight"), "Body")
			return w
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: a click on the line opens eight rows inside the window`, function()
				local full = at("pickaxe")
				full.firstFlight.pickaxe = 1 -- the wing finds no room
				for _, p in { at("fly"), at("mine"), at("collect"), full } do
					local w = open(size, p)
					local body, last = w.box(w.body), nil
					for _, id in ORDER do
						local row = inside(w.body, "Step_" .. id)
						local box = w.box(row)
						t.expect(box.x >= body.x and box.x + box.w <= body.x + body.w + 0.1).toBe(true)
						t.expect(box.y >= body.y and box.y + box.h <= body.y + body.h + 0.1).toBe(true)
						t.expect(last == nil or box.y >= last.y + last.h or box.x >= last.x + last.w).toBe(true)
						last = box
						for _, label in row:GetDescendants() do
							if label.ClassName == "TextLabel" then
								t.expect(label.TextSize >= size[4]).toBe(true)
								local room = w.Ui.sizeOf(label)
								local bounds = w.Ui.textBounds(label.Text, "body", label.TextSize, if label.TextWrapped then room.X else nil)
								t.expect(bounds.X <= room.X + 0.1).toBe(true)
								t.expect(bounds.Y <= room.Y + 0.1).toBe(true)
							end
						end
					end
					clean(w)
				end
			end)
		end

		t.it("ticks what is done and shows no pay there, since some steps were never paid", function()
			local w = open(SCREENS[1], at("sell"))
			t.expect(inside(inside(w.body, "Step_fly"), "Pay")).toBeNil()
			t.expect(inside(inside(w.body, "Step_fly"), "Icon") ~= nil).toBe(true)
			t.expect(inside(inside(w.body, "Step_sell"), "Pay") ~= nil).toBe(true)
			t.expect(inside(inside(w.body, "Step_sell"), "Icon")).toBeNil()
			clean(w)
		end)

		t.it("says that a wing needs room, and how many minerals are mined", function()
			local p = at("pickaxe")
			p.firstFlight.pickaxe = 1
			local w = open(SCREENS[1], p)
			t.expect(inside(inside(w.body, "Step_pickaxe"), "Pay").Text).toBe("Make room first")
			p = at("mine")
			p.firstFlight.mine = 3
			w = open(SCREENS[1], p)
			t.expect(inside(inside(w.body, "Step_mine"), "Name").Text).toBe("Mine 5 crystals (3/5)")
			clean(w)
		end)

		t.it("follows the profile while it is open", function()
			local w = open(SCREENS[1], at("fly"))
			w.fire("Profile", at("crystal"))
			t.expect(inside(inside(w.body, "Step_fly"), "Pay")).toBeNil()
			clean(w)
		end)
	end)
end

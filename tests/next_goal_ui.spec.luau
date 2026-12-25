-- The next goal on the screen: on the goal line after First Flight and behind the arena, whole on every screen, still
-- while the Coins change; and its page in Settings, which hides it.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Explore = require("../src/shared/Explore")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local cutText = require("./helpers/cut_text")

local SCREENS = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }
local STEPS = { "fly", "crystal", "mine", "sell", "pickaxe", "place", "collect", "fight" }

local function past(coins)
	local p = Profile.new()
	for _, step in STEPS do
		p.firstFlight[step] = true
	end
	Rules.addAura(p, "ember_aura")
	Explore.discover(p, "crystal")
	p.coins = coins or 0
	return p
end

return function(t)
	local function start(size, profile)
		local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
			Sounds = { play = function() end },
			FlightController = { isFlying = function()
				return false
			end },
		} })
		w.Ui = w.load("Ui")
		w.load("State").start()
		w.goal = w.load("GoalLine")
		w.goal.start()
		w.load("NextGoalUi").start()
		w.fire("Profile", profile)
		w.advance(0.5)
		return w
	end
	local function line(w)
		for _, gui in { w.find("Toasts", "Holder", "Goal") or false, w.find("Goal", "Root", "Goal") or false } do
			if gui and gui.Visible then
				return gui
			end
		end
		return nil
	end
	local function said(w)
		local own = line(w)
		return own and own:FindFirstChildOfClass("TextLabel").Text
	end
	local function under(gui, name)
		for _, part in gui:GetDescendants() do
			if part.Name == name then
				return part
			end
		end
		return nil
	end
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end

	t.describe("The next goal on the screen", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: every kind of it is shown whole`, function()
				local all = { past(), past(3e3), past(Catalog.planets.volcanic.unlockCost), past(), past(), Profile.new() }
				for _, wingType in { "ember", "ember", "ember" } do
					Rules.addWing(all[4], wingType, 0)
				end
				all[5].unlocked = { crystal = true, volcanic = true, frozen = true, toxic = true, celestial = true }
				for _, step in STEPS do
					all[6].firstFlight[step] = true -- without an aura
				end
				for _, id in Catalog.planetOrder do -- a flight to each, and the way to the next
					local bought, there = past(), past(1e40)
					bought.unlocked[id] = true
					for _, other in Catalog.planetOrder do
						if other == id then
							break
						end
						there.unlocked[other] = true
						Explore.discover(there, other)
					end
					table.insert(all, bought)
					table.insert(all, there)
				end
				local function shops(pickaxe, backpack, blast, coins, best)
					local p = past(coins)
					for _, id in Catalog.planetOrder do
						p.unlocked[id] = true
						Explore.discover(p, id)
					end
					p.pickaxe, p.upgrades = pickaxe, { backpack = backpack, blast = blast }
					p.equippedWing = best and Rules.addWing(p, best, 0).id or p.equippedWing
					table.insert(all, p)
				end
				local lastBackpack, lastBlast = #Catalog.backpack.levels, #Catalog.blast.levels
				local order = Catalog.pickaxeOrder
				for i = 1, #order - 1 do -- each pickaxe: to save for, and to buy
					local price = Catalog.pickaxes[order[i + 1]].price
					shops(order[i], lastBackpack, lastBlast, price * 0.888, "phoenix")
					shops(order[i], lastBackpack, lastBlast, price, "phoenix")
				end
				for _, coins in { 0, 1e40 } do
					shops(order[#order], lastBackpack - 1, lastBlast, coins, "phoenix")
					shops(order[#order], lastBackpack, lastBlast - 1, coins, "phoenix")
					shops(order[#order], lastBackpack, lastBlast, coins)
				end
				for _, wing in Catalog.evolutions do -- the longest name
					local p = past()
					table.insert(p.wings, { id = "w9", wingType = Catalog.wings[wing.to].evolvedFrom, mutation = "normal", stars = 0 })
					p.materials, p.minerals = table.clone(wing.materials), table.clone(wing.minerals)
					table.insert(all, p)
				end
				for _, p in all do
					local w = start(size, p)
					t.expect(line(w) ~= nil).toBe(true)
					t.expect(table.concat(cutText(w, line(w)), "; ")).toBe("")
					clean(w)
				end
			end)
		end
		t.it("follows the Coins without being drawn anew", function()
			local w = start(SCREENS[1], past(100))
			local before = line(w)
			t.expect(said(w)).toBe("Bigger backpack: 100 of 2K Coins")
			w.fire("Profile", past(1500))
			w.advance(0.3)
			t.expect(said(w)).toBe("Bigger backpack: 1.5K of 2K Coins")
			t.expect(line(w) == before).toBe(true)
			clean(w)
		end)
		t.it("comes after First Flight and after what else the line says, and not in the moment between", function()
			local w = start(SCREENS[1], Profile.new())
			t.expect(string.find(said(w), "backpack")).toBeNil()
			local arena = { text = "Star Rain ends in", tag = "Arena", color = "purple" }
			w.goal.setSecond(function()
				return arena
			end)
			w.fire("Profile", past())
			w.advance(3)
			t.expect(said(w)).toBe("Star Rain ends in")
			arena = nil
			w.advance(1)
			t.expect(line(w)).toBeNil()
			w.advance(1.5)
			t.expect(said(w)).toBe("Bigger backpack: 0 of 2K Coins")
			t.expect(w.goal.isTaken()).toBe(false)
			t.expect(w.goal.shown()).toBeNil()
			clean(w)
		end)
		t.it("gives way to a window and to a guardian's bar", function()
			local w = start(SCREENS[1], past())
			local window = w.Ui.window("Any", { title = "Any" })
			window.open()
			w.advance(0.3)
			t.expect(line(w)).toBeNil()
			window.close()
			w.Ui.setState({ bar = true })
			w.advance(0.3)
			t.expect(line(w)).toBeNil()
			w.Ui.setState({ bar = false })
			w.advance(0.3)
			t.expect(line(w) ~= nil).toBe(true)
			clean(w)
		end)
	end)

	t.describe("The arrow and the next goal", function()
		local function flying(tracked)
			local p = past(Catalog.planets.volcanic.unlockCost)
			p.tracked = tracked
			local w = start(SCREENS[1], p)
			w.tracker = w.load("Tracker")
			w.tracker.start()
			w.load("StarMap").start()
			w.fire("Profile", p)
			w.advance(3)
			return w, p
		end
		local function leadsTo(w)
			local pill = w.find("Tracker", "Root", "Tracker", "Pill")
			return if pill and pill.Visible then under(pill, "PlaceName").Text else nil
		end
		t.it("leads where the line sends the player, also from the first target of a new player", function()
			for _, tracked in { false, "crystal" } do
				local w = flying(tracked or nil)
				t.expect(said(w)).toBe("Fly to the Volcanic Planet: " .. Explore.wayTo("volcanic"))
				t.expect(leadsTo(w)).toBe("Volcanic Planet")
				local poor = past(100) -- no flight any more
				poor.tracked = nil
				w.fire("Profile", poor)
				w.advance(1)
				t.expect(leadsTo(w)).toBeNil()
				clean(w)
			end
		end)
		t.it("leaves the arrow to what the player follows, to First Flight and to the arena", function()
			local w, p = flying("frozen")
			t.expect(leadsTo(w)).toBe("Frozen Planet")
			p.tracked = nil
			w.fire("Profile", p)
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Volcanic Planet")
			w.tracker.set("nomad", { pos = { x = 0, y = 500, z = 3000 }, name = "Nomad" })
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Nomad")
			w.tracker.set(nil)
			w.tracker.guide({ pos = { x = 0, y = 500, z = 3000 }, name = "Merchant" })
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Merchant")
			w.tracker.guide(nil)
			w.tracker.help({ pos = { x = 0, y = 500, z = 3000 }, name = "Landing pad" })
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Volcanic Planet")
			w.goal.setSecond(function()
				return { text = "Star Rain ends in", tag = "Arena", color = "purple" }
			end)
			w.player:SetAttribute("InArena", true)
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Landing pad")
			clean(w)
		end)
		t.it("stays on the flight while an event the player is not in has the line, and right after it", function()
			for _, tracked in { false, "crystal" } do
				local w, p = flying(tracked or nil)
				local function event()
					return { text = "Star Rain ends in", tag = "Arena", color = "purple" }
				end
				w.goal.setSecond(event)
				t.expect(leadsTo(w)).toBe("Volcanic Planet")
				w.advance(5)
				t.expect(said(w)).toBe("Star Rain ends in")
				t.expect(leadsTo(w)).toBe("Volcanic Planet")
				w.goal.setSecond(nil)
				w.advance(0.5)
				t.expect(line(w)).toBeNil() -- the line waits a little, the arrow does not
				t.expect(leadsTo(w)).toBe("Volcanic Planet")
				w.goal.setSecond(event)
				w.tracker.set("nomad", { pos = { x = 0, y = 500, z = 3000 }, name = "Nomad" })
				w.advance(1)
				t.expect(leadsTo(w)).toBe("Nomad")
				w.tracker.set(nil)
				w.tracker.guide({ pos = { x = 0, y = 500, z = 3000 }, name = "Merchant" })
				w.advance(1)
				t.expect(leadsTo(w)).toBe("Merchant")
				w.tracker.guide(nil)
				p.tracked, p.goalOff = nil, true -- without the goal there is no flight to lead to
				w.fire("Profile", p)
				w.advance(1)
				t.expect(leadsTo(w)).toBeNil()
				clean(w)
			end
		end)
		t.it("follows the player who chooses the first planet on the map", function()
			local w = flying("crystal")
			w.load("StarMap").toggle()
			w.advance(1)
			local function track()
				for _, gui in w.find("Window_StarMap"):GetDescendants() do
					if gui.ClassName == "TextButton" and (gui.Text == "Track" or gui.Text == "Stop") then
						local card = gui.Parent
						while card and not card:FindFirstChild("Plate") do
							card = card.Parent
						end
						if card and under(card, "Title") and under(card, "Title").Text == "Crystal Planet" then
							gui.Activated:Fire()
							w.advance(0.5)
							return
						end
					end
				end
				error("no button")
			end
			track() -- not any more
			track() -- and now by choice
			w.load("StarMap").toggle()
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Crystal Planet")
			clean(w)
		end)
		t.it("stays as it was while the goal is hidden", function()
			local w, p = flying("crystal")
			p.goalOff = true
			w.fire("Profile", p)
			w.advance(1)
			t.expect(leadsTo(w)).toBe("Crystal Planet")
			p.tracked = nil
			w.fire("Profile", p)
			w.advance(1)
			t.expect(leadsTo(w)).toBeNil()
			clean(w)
		end)
	end)

	t.describe("The page of the next goal in Settings", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: hides it, tells the server, and shows it again`, function()
				local w = start(size, past())
				w.load("CodesUi").start()
				local window = w.Ui.window("Settings", { title = "Settings", w = 560, h = 420, phone = { w = 480, h = 280 } }) -- as Sounds has it
				local function press(name)
					under(w.find("Window_Settings"), name).Activated:Fire()
					w.advance(0.3)
				end
				window.open()
				w.advance(0.1)
				press("Tab_goal")
				t.expect(table.concat(cutText(w, w.find("Window_Settings")), "; ")).toBe("")
				local body = w.box(w.find("Window_Settings", "Root", "Window", "Body"))
				for _, name in { "Goal_Show", "Goal_Hide" } do
					local box = w.box(under(w.find("Window_Settings"), name))
					t.expect(box.y + box.h <= body.y + body.h and box.x >= body.x and box.x + box.w <= body.x + body.w).toBe(true)
				end
				press("Goal_Hide")
				t.expect(w.invoked[#w.invoked]).toEqual({ "GoalOff", true })
				window.close()
				w.advance(3)
				t.expect(line(w)).toBeNil()
				window.open()
				w.advance(0.1)
				press("Tab_goal")
				press("Goal_Show")
				t.expect(w.invoked[#w.invoked]).toEqual({ "GoalOff", false })
				window.close()
				w.advance(3)
				t.expect(line(w) ~= nil).toBe(true)
				clean(w)
			end)
		end
		t.it("keeps it hidden in a later visit", function()
			local p = past()
			p.goalOff = true
			local w = start(SCREENS[1], p)
			w.advance(3)
			t.expect(line(w)).toBeNil()
			t.expect(#w.invoked).toBe(0)
			clean(w)
		end)
	end)
end

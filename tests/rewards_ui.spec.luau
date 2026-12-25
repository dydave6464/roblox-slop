-- The window Rewards: daily ladder, quests, their claims, the "!" in the menu and the offer after joining.
local bodyWidth = require("./helpers/body_width")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Daily = require("../src/shared/Daily")
local Days = require("../src/shared/Days")
local Explore = require("../src/shared/Explore")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rewards = require("../src/shared/Rewards")

-- width and height of the interface, touch, smallest text
local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 }, { 900, 502, false, 18 }, { 1920, 1022, false, 18 }, { 932, 372, true, 16 } }
local DAY = 86400
local NOON = 20000 * DAY + 12 * 3600 -- a Friday
local function half()
	return 0.5
end

-- A player in the middle of the game, with the quests of today.
local function player(now)
	local p = Profile.new()
	p.coins = 5000
	p.firstFlight = { fly = true, crystal = true, mine = true, sell = true, pickaxe = true, place = true, collect = true, fight = true }
	Explore.discover(p, "crystal")
	Quests.refresh(p, 7, now, half)
	return p
end
local function finish(p, now, id)
	p.quests.progress[id] = 1e6
	for _, period in { "daily", "weekly" } do
		for _, quest in Quests.view(p, now)[period].quests do
			if quest.id == id then
				p.quests.progress[id] = 1e6 * quest.goal / quest.progress * 1.001
			end
		end
	end
end
local function ids(p, now, period)
	local out = {}
	for _, quest in Quests.view(p, now)[period].quests do
		table.insert(out, quest.id)
	end
	return out
end

return function(t)
	local function start(size, options)
		options = options or {}
		local sounds = {}
		local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
			Sounds = { play = function(name)
				table.insert(sounds, name)
			end },
			FlightController = { isFlying = function()
				return false
			end },
			FightController = { isFighting = function()
				return options.fight == true
			end, onChange = function(f)
				options.changed = f
			end },
			WingPicture = { wing = function() end },
		} })
		w.options, w.sounds = options, sounds
		w.now = NOON - 1000 -- the server's clock is 1000 s ahead of it
		w.guiService.ReducedMotionEnabled = options.still == true
		w.Ui = w.load("Ui")
		w.load("State").start()
		w.load("RewardsUi").start()
		w.window = w.Ui.window("Rewards", { title = "" })
		w.profile = options.profile or player(NOON)
		-- the server: answers from the real rules, and sends the profile after it
		function w.answer(name, id)
			w.wait(0.2)
			local given, reason
			if name == "DailyClaim" then
				given, reason = Daily.claim(w.profile, w.now + 1000, half)
			elseif name == "QuestClaim" then
				given, reason = Quests.claim(w.profile, id, half)
			end
			if given then
				w.spawn(function()
					w.wait(0.05)
					w.fire("Profile", w.profile)
				end)
			end
			return given, reason
		end
		if options.join ~= false then
			w.fire("Profile", w.profile)
		end
		return w
	end
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	local function inside(root, name)
		for _, gui in root:GetDescendants() do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	local function button(w)
		return w.load("HudButtons").hudButton("rewards", "", function() end)
	end
	local function show(w, page)
		if not w.window.isOpen() then
			button(w).Activated:Fire()
		end
		w.window.setPage(page)
		return w.window.body
	end
	local function hasDot(w)
		return button(w):FindFirstChild("Badge") ~= nil
	end
	local function flying(w)
		local root = w.find("RewardFx", "Root")
		local n = 0
		for _, gui in if root then root:GetChildren() else {} do
			n += if gui.ClassName == "ImageLabel" then 1 else 0
		end
		return n
	end
	local function toasts(w)
		local out = {}
		for _, gui in w.find("Toasts", "Holder"):GetDescendants() do
			if gui.ClassName == "TextLabel" then
				table.insert(out, gui.Text)
			end
		end
		return table.concat(out, " | ")
	end
	local function asked(w, name)
		local n = 0
		for _, call in w.invoked do
			n += if call[1] == name then 1 else 0
		end
		return n
	end
	-- every text large enough and in its place, every part in the body, every button large enough to touch
	local function wellBuilt(w, body, least)
		local s, page = w.Ui.view().scale, w.box(body)
		for _, gui in body:GetChildren() do
			if gui:IsA("GuiObject") then
				local b = w.box(gui)
				t.expect(b.x >= page.x - 0.1 and b.x + b.w <= page.x + page.w + 0.1).toBe(true)
				t.expect(b.y >= page.y - 0.1 and b.y + b.h <= page.y + page.h + 0.1).toBe(true)
			end
		end
		for _, gui in body:GetDescendants() do
			if gui.ClassName == "TextLabel" and gui.Text ~= "" then
				local font = if string.find(tostring(gui.FontFace), "BuilderSans", 1, true) then "body" else "display"
				local room = w.Ui.sizeOf(gui)
				local bounds = w.Ui.textBounds(gui.Text, font, gui.TextSize, if gui.TextWrapped then room.X else nil)
				if gui.TextSize < least or bounds.X > room.X + 0.5 or (gui.TextWrapped and bounds.Y > room.Y + 0.5) then
					t.expect(`{gui.Name} "{gui.Text}" size {gui.TextSize}: {bounds.X}x{bounds.Y} in {room.X}x{room.Y}`).toBe("fits")
				end
			elseif gui.ClassName == "TextButton" then
				t.expect(w.box(gui).h / s >= 47.9 and w.box(gui).w / s >= 47.9).toBe(true)
			end
		end
	end

	t.describe("Rewards: the daily page", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: every day of the ladder, ready and claimed, fits`, function()
				for step = 0, 6 do
					for _, day in { 0, 20000 } do
						local p = player(NOON)
						p.daily = { day = day, step = step }
						local w = start(size, { profile = p })
						wellBuilt(w, show(w, "daily"), size[4])
						clean(w)
					end
				end
			end)
		end

		t.it("knows picture, number and words of everything the ladder gives", function()
			local w = start(SCREENS[1])
			local DailyUi = w.load("DailyUi")
			local arts = {}
			for i, day in Daily.view(w.profile, NOON) do
				arts[i] = DailyUi.gift(day.text, true).art or "wing"
			end
			t.expect(table.concat(arts, " ")).toBe("coins aura crystal coins fragment coins wing")
		end)

		t.it("claims once however often the button is pressed, with Coins that fly, a sound and a tick", function()
			local w = start(SCREENS[1])
			local body = show(w, "daily")
			local coins = w.profile.coins
			t.expect(inside(body, "Day1"):GetDescendants() ~= nil and inside(inside(body, "Day1"), "Ring") ~= nil).toBe(true)
			t.expect(hasDot(w)).toBe(true)
			w.sounds[1] = nil
			table.clear(w.sounds)
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.advance(0.21)
			inside(body, "Claim").Activated:Fire() -- paid, and the profile not here yet
			t.expect(flying(w) > 0).toBe(true)
			t.expect(table.find(w.sounds, "coins_sell") ~= nil).toBe(true)
			t.expect(inside(inside(body, "Day1"), "Tick") ~= nil).toBe(true)
			t.expect(string.find(inside(body, "Message").Text, "^You got .* Coins!$") ~= nil).toBe(true)
			w.advance(2)
			t.expect(asked(w, "DailyClaim")).toBe(1)
			t.expect(w.profile.coins > coins).toBe(true)
			t.expect(hasDot(w)).toBe(false)
			t.expect(flying(w)).toBe(0)
			t.expect(inside(body, "Claim").Text).toBe("Claimed")
			w.advance(5)
			t.expect(inside(body, "Message").Text).toBe("Next gift in 11h 59m")
			clean(w)
		end)

		t.it("flies nothing with Reduced Motion", function()
			local w = start(SCREENS[3], { still = true })
			local body = show(w, "daily")
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.advance(0.25)
			t.expect(flying(w)).toBe(0)
			t.expect(table.find(w.sounds, "coins_sell") ~= nil).toBe(true)
			t.expect(inside(inside(body, "Day1"), "Tick") ~= nil).toBe(true)
			clean(w)
		end)

		t.it("says to make room when the storage is full, and can be claimed later", function()
			local p = player(NOON)
			p.daily = { day = 19999, step = 6 }
			while Rewards.give(p, { wing = { wingType = "mechanical", mutation = "normal" } }) do
			end
			local w = start(SCREENS[1], { profile = p })
			local body = show(w, "daily")
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.advance(0.5)
			t.expect(inside(body, "Message").Text).toBe("Make room first: your wing storage is full")
			t.expect(inside(body, "Claim").Text).toBe("Claim")
			t.expect(hasDot(w)).toBe(true)
			table.remove(p.wings)
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.advance(1)
			t.expect(p.daily.step).toBe(7)
			t.expect(table.find(w.sounds, "reward_rare") ~= nil).toBe(true)
			clean(w)
		end)

		t.it("counts down to the next day and offers it when it begins, while the page is open", function()
			local p = player(NOON)
			p.daily = { day = 20000, step = 2 }
			local w = start(SCREENS[1], { profile = p })
			local body = show(w, "daily")
			t.expect(inside(body, "Message").Text).toBe("Next gift in 12h 0m")
			t.expect(hasDot(w)).toBe(false)
			w.now += 12 * 3600 - 90
			w.advance(1.1)
			t.expect(inside(body, "Message").Text).toBe("Next gift in 1m")
			w.advance(90)
			t.expect(inside(body, "Message").Text).toBe("Day 3 is ready!")
			t.expect(inside(body, "Claim").Text).toBe("Claim")
			t.expect(hasDot(w)).toBe(true)
			clean(w)
		end)

		t.it("lives with a server that breaks, and with a page closed while it asks", function()
			local w = start(SCREENS[1])
			local real = w.answer
			function w.answer()
				error("gone")
			end
			local body = show(w, "daily")
			inside(body, "Claim").Activated:Fire()
			t.expect(inside(body, "Message").Text).toBe("That did not work. Try again.")
			w.answer = real
			w.spawn(function()
				inside(body, "Claim").Activated:Fire()
			end)
			w.window.close()
			w.advance(0.3)
			t.expect(string.find(toasts(w), "Coins", 1, true) ~= nil).toBe(true)
			w.advance(1)
			t.expect(hasDot(w)).toBe(false)
			clean(w)
		end)
	end)

	t.describe("Rewards: an old answer", function()
		t.it("does not come back when the page is opened again", function()
			-- the answer comes while the window is shut, or while the other page shows
			for _, leave in { "close", "page" } do
				local w = start(SCREENS[1])
				function w.answer()
					w.wait(0.2)
					return nil, "no_profile"
				end
				local body = show(w, "daily")
				w.spawn(function()
					inside(body, "Claim").Activated:Fire()
				end)
				if leave == "close" then
					w.window.close()
				else
					w.window.setPage("quests")
				end
				w.advance(0.5)
				body = show(w, "daily")
				t.expect(inside(body, "Message").Text).toBe("Day 1 is ready!")
				clean(w)
			end
		end)
	end)

	t.describe("Rewards: the quests page", function()
		-- states of a player's quests: untouched, one ready, all ready, all claimed, bonus claimed, a wing from last week
		local function states()
			local out = {}
			for state = 1, 6 do
				local p = player(NOON)
				p.daily = { day = 20000, step = 1 }
				for _, period in { "daily", "weekly" } do
					for i, id in ids(p, NOON, period) do
						if state >= 3 or (state == 2 and i == 1) then
							finish(p, NOON, id)
						end
						if state == 4 or state == 5 then
							p.quests.claimed[id] = true
						end
					end
				end
				if state == 5 then
					p.quests.claimed.d_all, p.quests.claimed.w_all = true, true
				elseif state == 6 then
					p.quests.progress.o_wing = 2
				end
				out[state] = p
			end
			return out
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: fits in every state`, function()
				for i, p in states() do
					local w = start(size, { profile = p })
					local body = show(w, "quests")
					wellBuilt(w, body, size[4])
					t.expect(hasDot(w)).toBe(i ~= 1 and i ~= 5)
					clean(w)
				end
			end)
		end

		t.it("shows the progress of the largest numbers whole on the smallest phone", function()
			local p = player(NOON)
			p.pickaxe = Catalog.pickaxeOrder[#Catalog.pickaxeOrder]
			for _, id in Catalog.planetOrder do
				p.unlocked[id] = true
			end
			for _, period in { "daily", "weekly" } do
				for _, id in ids(p, NOON, period) do
					finish(p, NOON, id)
					p.quests.progress[id] *= 0.998
				end
			end
			local w = start(SCREENS[4], { profile = p })
			wellBuilt(w, show(w, "quests"), SCREENS[4][4])
			clean(w)
		end)
		t.it("every quest there is fits on one line on the smallest phone, with the width of the real font", function()
			local w = start(SCREENS[4], { profile = states()[1] })
			local body = show(w, "quests")
			local room = math.huge
			for _, period in { "daily", "weekly" } do
				for _, id in ids(w.profile, NOON, period) do
					room = math.min(room, w.Ui.sizeOf(inside(body:FindFirstChild(id), "Quest")).X)
				end
			end
			-- every quest a player can get, at every stage
			local texts, names = {}, {}
			for stage, pickaxe in Catalog.pickaxeOrder do
				for planets = 1, #Catalog.planetOrder do
					for user = 1, 60 do
						local p = player(NOON)
						p.pickaxe, p.quests = pickaxe, Profile.new().quests
						p.plot = { ["1"] = p.wings[1] and p.wings[1].id or 1 }
						for i = 1, planets do
							p.unlocked[Catalog.planetOrder[i]] = true
						end
						Quests.refresh(p, user * 100 + stage, NOON + user * DAY, half)
						for id in p.quests.progress do
							texts[Quests.text(p, id)] = true
							names[string.gsub(id, "^%a_", "")] = true
						end
					end
				end
			end
			for _, name in { "sell", "chest", "ring", "visit", "defeat", "dodge", "lab", "meditate", "collect" } do
				t.expect(name .. tostring(names[name])).toBe(name .. "true")
			end
			for _, id in Catalog.pickaxeOrder do
				t.expect(id .. tostring(names["mine_" .. id])).toBe(id .. "true")
			end
			for _, id in Catalog.planetOrder do
				t.expect(id .. tostring(names["damage_" .. id])).toBe(id .. "true")
			end
			for text in texts do
				local wide = bodyWidth(text, 16)
				if wide > room then
					t.expect(`"{text}" is {wide} wide, the room {room}`).toBe("fits")
				end
			end
		end)

		t.it("claims each quest once, then the bonus for all three", function()
			for _, size in { SCREENS[1], SCREENS[3] } do
				local p = states()[3]
				local w = start(size, { profile = p })
				local body = show(w, "quests")
				t.expect(inside(body:FindFirstChild("d_all"), "Claim")).toBeNil()
				for _, id in ids(p, NOON, "daily") do
					w.spawn(function()
						inside(body:FindFirstChild(id), "Claim").Activated:Fire()
					end)
					w.advance(0.1)
					inside(body:FindFirstChild(id), "Claim").Activated:Fire() -- busy
					w.advance(0.11)
					t.expect(flying(w) > 0).toBe(true)
					t.expect(inside(body:FindFirstChild(id), "Claim")).toBeNil()
					w.advance(1)
					t.expect(p.quests.claimed[id]).toBe(true)
				end
				t.expect(asked(w, "QuestClaim")).toBe(3)
				w.spawn(function()
					inside(body:FindFirstChild("d_all"), "Claim").Activated:Fire()
				end)
				w.advance(1)
				t.expect(p.quests.claimed.d_all).toBe(true)
				t.expect(inside(body:FindFirstChild("d_all"), "Tick") ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("a wing without room stays, from this week or the last", function()
			local p = states()[4]
			while Rewards.give(p, { wing = { wingType = "mechanical", mutation = "normal" } }) do
			end
			for _, id in { "w_all", "o_wing" } do
				p.quests.progress.o_wing = if id == "o_wing" then 1 else nil
				local w = start(SCREENS[1], { profile = p })
				local body = show(w, "quests")
				w.spawn(function()
					inside(body:FindFirstChild(id), "Claim").Activated:Fire()
				end)
				w.advance(0.5)
				t.expect(string.find(toasts(w), "Make room first", 1, true) ~= nil).toBe(true)
				t.expect(inside(body:FindFirstChild(id), "Claim") ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("shows the time to the reset, and the new quests when a day begins while it is open", function()
			local w = start(SCREENS[1], { profile = states()[1] })
			local body = show(w, "quests")
			t.expect(inside(body, "Time_daily").Text).toBe("New in 12h 0m")
			t.expect(inside(body, "Time_weekly").Text).toBe("New in 2d 12h")
			w.now += 12 * 3600 + 5
			Quests.refresh(w.profile, 7, w.now + 1000, half)
			w.fire("Profile", w.profile)
			w.advance(1.1)
			t.expect(Days.day(w.now + 1000)).toBe(20001)
			t.expect(inside(body, "Time_daily").Text).toBe("New in 23h 59m")
			for _, id in ids(w.profile, w.now + 1000, "daily") do
				t.expect(body:FindFirstChild(id) ~= nil).toBe(true)
			end
			clean(w)
		end)

		t.it("tells when a quest is gone because the day has changed", function()
			local p = states()[2]
			local w = start(SCREENS[1], { profile = p })
			local body = show(w, "quests")
			function w.answer()
				return nil, "unknown"
			end
			inside(body:FindFirstChild(ids(p, NOON, "daily")[1]), "Claim").Activated:Fire()
			t.expect(string.find(toasts(w), "New quests are here!", 1, true) ~= nil).toBe(true)
			clean(w)
		end)
	end)

	t.describe("Rewards: the button and the offer", function()
		t.it("opens the page that has something, and closes again", function()
			local p = player(NOON)
			p.daily = { day = 20000, step = 1 }
			finish(p, NOON, ids(p, NOON, "daily")[1])
			local w = start(SCREENS[1], { profile = p })
			button(w).Activated:Fire()
			t.expect(inside(w.window.body, "Title_daily") ~= nil).toBe(true)
			button(w).Activated:Fire()
			t.expect(w.window.isOpen()).toBe(false)
			clean(w)
		end)

		t.it("offers the daily reward once after joining, and never again", function()
			local w = start(SCREENS[1])
			w.advance(3)
			t.expect(w.window.isOpen()).toBe(false)
			w.advance(4)
			t.expect(w.window.isOpen()).toBe(true)
			t.expect(inside(w.window.body, "Day1") ~= nil).toBe(true)
			w.window.close()
			w.advance(120)
			t.expect(w.window.isOpen()).toBe(false)
			w.now += DAY
			w.fire("Profile", w.profile)
			w.advance(120)
			t.expect(w.window.isOpen()).toBe(false)
			clean(w)
		end)

		t.it("offers it to a new player after the fifth step of First Flight, in the same session, once", function()
			local p = player(NOON)
			p.firstFlight = { fly = true }
			local w = start(SCREENS[1], { profile = p })
			w.advance(900) -- much longer than anybody else is waited for
			t.expect(w.window.isOpen()).toBe(false)
			local shop = w.Ui.window("PickaxeShop", { title = "Pickaxe Shop" })
			shop.open()
			p.firstFlight.pickaxe = true
			w.fire("Profile", p)
			w.advance(100)
			t.expect(w.window.isOpen()).toBe(false)
			shop.close()
			w.advance(3)
			t.expect(w.window.isOpen()).toBe(true)
			t.expect(inside(w.window.body, "Day1") ~= nil).toBe(true)
			w.window.close()
			w.advance(120)
			t.expect(w.window.isOpen()).toBe(false)
			clean(w)
		end)

		t.it("does not offer what is claimed, nor to one who has looked", function()
			local done = player(NOON)
			done.daily = { day = 20000, step = 1 }
			local w = start(SCREENS[1], { profile = done })
			w.advance(60)
			t.expect(w.window.isOpen()).toBe(false)
			w = start(SCREENS[1])
			w.advance(1)
			button(w).Activated:Fire()
			w.window.close()
			w.advance(60)
			t.expect(w.window.isOpen()).toBe(false)
		end)

		t.it("waits for the away pay, another window, a fight, the news and a trade request", function()
			local ways = {
				window = function(w)
					local other = w.Ui.window("AwayPay", { title = "Welcome back" })
					other.open()
					return other.close
				end,
				fight = function(w)
					w.options.fight = true
					return function()
						w.options.fight = false
					end
				end,
				news = function(w)
					w.profile.portalNews = true
					w.profile.unlocked.volcanic = true
					w.profile.discovered.volcanic = nil
					t.expect(Explore.portalNews(w.profile) ~= nil).toBe(true)
					w.fire("Profile", w.profile)
					return function()
						w.profile.portalNews = nil
						w.fire("Profile", w.profile)
					end
				end,
				trade = function(w)
					w.load("Toasts").setRequest(true)
					return function()
						w.load("Toasts").setRequest(false)
					end
				end,
			}
			for name, begin in ways do
				local w = start(SCREENS[1])
				local stop = begin(w)
				w.advance(20)
				t.expect(name .. tostring(w.window.isOpen())).toBe(name .. "false")
				stop()
				w.advance(1)
				t.expect(name .. tostring(w.window.isOpen())).toBe(name .. "false")
				w.advance(2)
				t.expect(name .. tostring(w.window.isOpen())).toBe(name .. "true")
				clean(w)
			end
		end)

		t.it("closes the window it opened itself when a fight begins, not one the player opened", function()
			local w = start(SCREENS[1])
			w.advance(7)
			t.expect(w.window.isOpen()).toBe(true)
			w.options.changed() -- another weapon is no fight
			t.expect(w.window.isOpen()).toBe(true)
			w.options.fight = true
			w.options.changed()
			t.expect(w.window.isOpen()).toBe(false)
			button(w).Activated:Fire()
			w.options.changed()
			t.expect(w.window.isOpen()).toBe(true)
			clean(w)
			w = start(SCREENS[1])
			button(w).Activated:Fire()
			w.options.fight = true
			w.options.changed()
			t.expect(w.window.isOpen()).toBe(true)
			clean(w)
		end)

		t.it("gives up when a fight goes on for long", function()
			local w = start(SCREENS[1], { fight = true })
			w.advance(100)
			w.options.fight = false
			w.advance(30)
			t.expect(w.window.isOpen()).toBe(false)
			t.expect(hasDot(w)).toBe(true)
		end)
	end)
end

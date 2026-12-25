-- What stands at the top in the middle: toasts, an aura that dropped, the banner of an event (src/client/Toasts.luau).
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")

local LONG = "An offered item is gone. Check the trade again."

-- width and height of the interface, touch, smallest text
local SCREENS = {
	{ 1280, 662, false, 18 },
	{ 1920, 1022, false, 18 },
	{ 1024, 710, true, 18 },
	{ 800, 302, true, 16 },
	{ 640, 302, true, 16 },
}

local function auraOf(rare)
	for id, def in Catalog.auras do
		if (def.tier ~= "common") == rare then
			return id, def
		end
	end
	return nil
end

return function(t)
	local function open(size)
		local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
		w.Ui = w.load("Ui")
		return w
	end
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	local function named(w, name)
		local out = {}
		local holder = w.find("Toasts", "Holder")
		for _, gui in if holder then holder:GetChildren() else {} do
			if gui.Name == name then
				table.insert(out, gui)
			end
		end
		return out
	end
	local function inside(root, name)
		for _, gui in root:GetDescendants() do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	local function readable(root, least)
		for _, gui in root:GetDescendants() do
			if gui.ClassName == "TextLabel" then
				t.expect(gui.TextSize >= least).toBe(true)
			end
		end
	end
	-- a notice stands in the middle of the toasts' box and not beside it
	local function placed(w, gui)
		local box, at, s = w.box(gui), w.Ui.box("toasts"), w.Ui.view().scale
		t.expect(math.abs(box.x + box.w / 2 - (at.x + at.w / 2) * s) <= s).toBe(true)
		-- on a narrow phone it may stand as high as the request box
		local top = if w.Ui.view().kind == "phone" and w.Ui.box("request") then math.min(at.y, w.Ui.box("request").y) else at.y
		t.expect(box.y >= top * s - s).toBe(true)
		return box, { x = at.x * s, y = at.y * s, w = at.w * s, h = at.h * s }
	end

	t.describe("Toasts", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: stand in their box in every state, readable`, function()
				for _, state in { {}, { flying = true }, { bar = true }, { fight = true } } do
					local w = open(size)
					w.Ui.setState(state)
					w.Ui.notify("Sold!", "good")
					w.Ui.notify(LONG, "bad")
					local toasts = named(w, "Toast")
					local at = w.Ui.box("toasts")
					if w.Ui.view().kind ~= "phone" and at.h >= 80 then
						t.expect(#toasts).toBe(2)
					elseif at.h < 80 then
						t.expect(#toasts).toBe(1)
					end
					local under = w.Ui.box("up") or w.Ui.box("health")
					if w.Ui.view().kind == "phone" and under then
						local last = w.box(toasts[#toasts])
						t.expect(last.y + last.h <= under.y * w.Ui.view().scale).toBe(true)
					end
					local before
					for _, toast in toasts do
						local box, area = placed(w, toast)
						t.expect(box.x >= area.x - 1 and box.x + box.w <= area.x + area.w + 1).toBe(true)
						t.expect(before == nil or box.y >= before.y + before.h).toBe(true)
						before = box
						readable(toast, size[4])
					end
					t.expect(toasts[#toasts]:FindFirstChildOfClass("TextLabel").Text).toBe(LONG)
					clean(w)
				end
			end)
		end

		-- TweenService whose tweens take their time, as in Roblox: they go on writing until they end or are cancelled
		local function slowTweens(w)
			local running = {}
			getfenv(w.Ui.notify).game:GetService("TweenService").Create = function(_self, instance, _info, goals)
				local from = {}
				local tween = {}
				function tween.Play()
					for key in goals do
						from[key] = instance[key]
					end
					running[tween] = { since = w.now, step = function(share)
						for key, goal in goals do
							if key == "Position" then
								instance[key] = from[key]:Lerp(goal, share)
							elseif share == 1 then
								instance[key] = goal
							end
						end
					end }
				end
				function tween.Cancel()
					running[tween] = nil
				end
				return tween
			end
			return function(seconds)
				for _ = 1, math.round(seconds * 100) do
					w.advance(0.01)
					for tween, own in table.clone(running) do
						local share = math.min((w.now - own.since) / 0.2, 1)
						own.step(share)
						if share == 1 then
							running[tween] = nil
						end
					end
				end
			end
		end
		local function apart(w)
			local boxes = {}
			for _, gui in w.find("Toasts", "Holder"):GetChildren() do
				if gui.ClassName == "Frame" and gui.Visible then
					table.insert(boxes, w.box(gui))
				end
			end
			table.sort(boxes, function(a, b)
				return a.y < b.y
			end)
			for i = 2, #boxes do
				t.expect(boxes[i].y >= boxes[i - 1].y + boxes[i - 1].h).toBe(true)
			end
			return boxes
		end
		t.it("stand apart when the next one comes while one still drops in", function()
			for _, gap in { 0, 0.05, 0.15 } do
				local w = open(SCREENS[1])
				local run = slowTweens(w)
				w.Ui.notify("First")
				run(gap)
				w.Ui.notify("Second")
				run(0.4)
				local boxes = apart(w)
				t.expect(#boxes).toBe(2)
				t.expect(boxes[1].y).toBeCloseTo(w.Ui.box("toasts").y * w.Ui.view().scale, 1)
				clean(w)
			end
		end)
		t.it("move under a banner that comes while they drop in, and up again when one before them goes", function()
			local w = open(SCREENS[1])
			local run = slowTweens(w)
			w.Ui.notify("First")
			run(0.1)
			w.Ui.banner({ art = "star", color = "purple", title = "Banner", text = "Here." })
			run(0.4)
			t.expect(#apart(w)).toBe(2)
			w = open(SCREENS[1])
			run = slowTweens(w)
			w.Ui.notify("First")
			run(0.05)
			w.Ui.notify("Second")
			run(0.05)
			named(w, "Toast")[1]:Destroy()
			w.Ui.notify("Third")
			run(0.4)
			local boxes = apart(w)
			t.expect(#boxes).toBe(2)
			t.expect(boxes[1].y).toBeCloseTo(w.Ui.box("toasts").y * w.Ui.view().scale, 1)
			clean(w)
		end)

		t.it("show two at a time, and one beside something else", function()
			local w = open(SCREENS[1])
			for i = 1, 4 do
				w.Ui.notify("Number " .. i)
			end
			local toasts = named(w, "Toast")
			t.expect(#toasts).toBe(2)
			t.expect(toasts[1]:FindFirstChildOfClass("TextLabel").Text).toBe("Number 3")
			w.load("Toasts").add("Other", 0, function(frame)
				frame.Size = require("@lune/roblox").UDim2.fromOffset(100, 40)
			end)
			w.Ui.notify("Number 5")
			t.expect(#named(w, "Toast")).toBe(1)
			clean(w)
		end)

		t.it("go after 2 seconds, long ones after 3, and the next one moves up", function()
			local w = open(SCREENS[4])
			w.Ui.notify("Sold!")
			w.Ui.notify(string.rep("A long story. ", 6))
			local top = w.box(named(w, "Toast")[1]).y
			w.advance(2.3)
			local left = named(w, "Toast")
			t.expect(#left).toBe(1)
			t.expect(w.box(left[1]).y).toBe(top)
			w.advance(1)
			t.expect(#named(w, "Toast")).toBe(0)
			clean(w)
		end)

		t.it("show a long text whole, on more lines", function()
			local w = open(SCREENS[5])
			local text = "Power spent. " .. string.rep("The ship's power is spent and the cells return. ", 3)
			w.Ui.notify(text)
			local toast = named(w, "Toast")[1]
			local label = toast:FindFirstChildOfClass("TextLabel")
			t.expect(label.Text).toBe(text)
			t.expect(label.TextWrapped).toBe(true)
			local need = w.Ui.textBounds(text, "display", label.TextSize, w.Ui.sizeOf(label).X)
			t.expect(need.Y <= w.Ui.sizeOf(label).Y).toBe(true)
			t.expect(w.Ui.sizeOf(toast).X <= w.Ui.box("toasts").w).toBe(true)
		end)

		t.it("are drawn again when the screen gets another size", function()
			local w = open(SCREENS[1])
			w.Ui.notify(LONG)
			w.resize(640, 302)
			local toast = named(w, "Toast")[1]
			t.expect(toast:FindFirstChildOfClass("TextLabel").TextSize).toBe(16)
			placed(w, toast)
			t.expect(w.Ui.sizeOf(toast).X <= w.Ui.box("toasts").w).toBe(true)
			clean(w)
		end)

		t.it("let every tap through", function()
			local w = open(SCREENS[4])
			w.load("Hud").start()
			w.Ui.notify(LONG, "good")
			w.fire("MeditateTick", "drop", 1, (auraOf(true)))
			for _, gui in w.find("Toasts"):GetDescendants() do
				t.expect(if gui.ClassName == "TextButton" or gui.Active == true then gui.Name else "").toBe("")
			end
			clean(w)
		end)

		t.it("just come and go with Reduced Motion", function()
			local w = open(SCREENS[1])
			w.guiService.ReducedMotionEnabled = true
			w.Ui.notify("Sold!")
			placed(w, named(w, "Toast")[1])
			w.advance(2.05)
			t.expect(#named(w, "Toast")).toBe(0)
		end)
	end)

	t.describe("An aura that dropped", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: a rare one is large, a common one a toast`, function()
				local w = open(size)
				w.load("Hud").start()
				local id, def = auraOf(true)
				w.fire("MeditateTick", "drop", 1, id)
				local card = named(w, "AuraDrop")[1]
				local box, area = placed(w, card)
				t.expect(box.w <= area.w).toBe(true)
				t.expect(math.abs(w.Ui.sizeOf(card).Y - (if size[4] == 16 then 72 else 110)) < 1e-6).toBe(true)
				t.expect(inside(card, "Name").Text).toBe(def.name)
				readable(card, size[4])
				w.Ui.notify("Sold!")
				t.expect(w.box(named(w, "Toast")[1]).y >= box.y + box.h).toBe(true)
				w.advance(4)
				t.expect(#named(w, "AuraDrop")).toBe(0)
				local common, plain = auraOf(false)
				if common then
					w.fire("MeditateTick", "drop", 1, common)
					t.expect(#named(w, "AuraDrop")).toBe(0)
					t.expect(string.find(named(w, "Toast")[1]:FindFirstChildOfClass("TextLabel").Text, plain.name, 1, true) ~= nil).toBe(true)
				end
				clean(w)
			end)
		end
	end)

	t.describe("Toasts during a trade request", function()
		t.it("cover neither the request nor a button, in flight, with a guardian's bar and without", function()
			for _, size in SCREENS do
				for _, state in { {}, { flying = true }, { bar = true }, { flying = true, bar = true } } do
					local w = open(size)
					w.Ui.setState(state)
					w.load("Toasts").setRequest(true)
					w.advance(0.3)
					w.Ui.notify("Sold!")
					w.Ui.notify(LONG)
					w.advance(0.3)
					local toasts, s = named(w, "Toast"), w.Ui.view().scale
					t.expect(#toasts >= 1).toBe(true)
					for _, toast in toasts do
						local box = w.box(toast)
						t.expect(box.x >= 0 and box.x + box.w <= size[1] and box.y >= 0 and box.y + box.h <= size[2]).toBe(true)
						for _, name in { "request", "up", "down", "cruise", "main", "upper", "map", "sound", "event", "menu1", "menu2", "menu3", "menu4" } do
							local at = w.Ui.box(name)
							if at and box.x < (at.x + at.w) * s and box.x + box.w > at.x * s and box.y < (at.y + at.h) * s and box.y + box.h > at.y * s then
								error(`{size[1]}x{size[2]}{if state.flying then " in flight" else ""}: a toast lies over "{name}"`)
							end
						end
					end
					w.load("Toasts").setRequest(false) -- and back to its own place
					w.Ui.notify("Sold!")
					w.advance(0.3)
					local list = named(w, "Toast")
					placed(w, list[#list])
					clean(w)
				end
			end
		end)
	end)

	t.describe("An aura that drops while something hides it", function()
		t.it("shows for its three seconds afterwards", function()
			for _, size in { SCREENS[4], SCREENS[5] } do
				local w = open(size)
				w.load("Hud").start()
				w.load("Toasts").setRequest(true)
				w.fire("MeditateTick", "drop", 1, (auraOf(true)))
				w.advance(10)
				t.expect(#named(w, "AuraDrop")).toBe(1)
				t.expect(named(w, "AuraDrop")[1].Visible).toBe(false)
				w.load("Toasts").setRequest(false)
				w.advance(2.5)
				t.expect(named(w, "AuraDrop")[1].Visible).toBe(true)
				w.advance(1.5)
				t.expect(#named(w, "AuraDrop")).toBe(0)
				clean(w)
			end
		end)
	end)

	t.describe("The banner of an event", function()
		local function props(w, title, seconds, extra)
			local out = { art = "star", color = "purple", title = title, text = "A trader with one rare thing.", endsAt = 1000 + w.now + seconds }
			for key, value in extra or {} do
				out[key] = value
			end
			return out
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: fits, can be read and pressed`, function()
				local w = open(size)
				local pressed = 0
				w.Ui.banner(props(w, "The Nomad is here", 90, { action = "Track", onAction = function()
					pressed += 1
				end }))
				local banner = named(w, "Banner")[1]
				local box = placed(w, banner)
				t.expect(box.x >= 0 and box.x + box.w <= size[1]).toBe(true)
				local room = w.Ui.box("request").w
				t.expect(math.abs(w.Ui.sizeOf(banner).X - math.min(if size[4] == 16 then 400 else 560, room)) <= 1).toBe(true)
				t.expect(inside(banner, "Time").Text).toBe("1:30")
				readable(banner, size[4])
				w.advance(2)
				t.expect(inside(banner, "Time").Text).toBe("1:28")
				local button = inside(banner, "Action")
				local hit, s = w.box(button), w.Ui.view().scale
				t.expect(hit.h / s >= 48 and hit.w / s >= 48).toBe(true)
				for _, name in { "Title", "Words", "Time" } do
					local one = w.box(inside(banner, name))
					t.expect(one.w > 0 and one.x + one.w <= hit.x + 1 and one.y + one.h <= box.y + box.h).toBe(true)
				end
				button.Activated:Fire()
				w.advance(1)
				t.expect(pressed).toBe(1)
				t.expect(#named(w, "Banner")).toBe(0)
				clean(w)
			end)
		end

		t.it("waits for the end of a fight, and shows the rest of its time after one", function()
			for _, size in { SCREENS[1], SCREENS[5] } do
				local w = open(size)
				local over = 0
				w.Ui.setState({ fight = true })
				w.Ui.banner(props(w, "Waits", 60, { onDone = function()
					over += 1
				end }))
				w.advance(10)
				t.expect(#named(w, "Banner")).toBe(0)
				w.Ui.setState({ fight = false })
				w.advance(1)
				t.expect(named(w, "Banner")[1].Visible).toBe(true)
				w.Ui.setState({ fight = true })
				t.expect(named(w, "Banner")[1].Visible).toBe(false)
				w.advance(10)
				t.expect(over).toBe(0)
				w.Ui.setState({ fight = false })
				w.advance(3)
				t.expect(named(w, "Banner")[1].Visible).toBe(true)
				w.advance(4)
				t.expect(#named(w, "Banner")).toBe(0)
				t.expect(over).toBe(1)
				-- one whose event ends in the fight does not come any more
				w.Ui.setState({ fight = true })
				w.Ui.banner(props(w, "Too late", 5, { onDone = function()
					over += 1
				end }))
				w.advance(8)
				w.Ui.setState({ fight = false })
				w.advance(1)
				t.expect(#named(w, "Banner")).toBe(0)
				t.expect(over).toBe(2)
				clean(w)
			end
		end)

		t.it("on a phone in flight stays off the Up button, and makes room for a toast", function()
			for _, size in { SCREENS[4], SCREENS[5] } do
				local w = open(size)
				w.Ui.setState({ flying = true })
				w.Ui.banner(props(w, "The Nomad", 60))
				local function shown()
					local out = {}
					for _, gui in w.find("Toasts", "Holder"):GetChildren() do
						if gui.ClassName == "Frame" and gui.Visible then
							local box = w.box(gui)
							t.expect(box.y + box.h <= w.Ui.box("up").y * w.Ui.view().scale).toBe(true)
							out[gui.Name] = true
						end
					end
					return out
				end
				t.expect(shown().Banner).toBe(true)
				w.advance(1)
				w.Ui.notify("Sold!")
				t.expect(shown().Toast).toBe(true)
				w.advance(2.5)
				t.expect(shown().Toast).toBeNil()
				t.expect(shown().Banner).toBe(true)
				clean(w)
			end
		end)

		t.it("stays 6 seconds, the next one waits, and one whose event is over does not come", function()
			local w = open(SCREENS[1])
			w.Ui.banner(props(w, "First", 60))
			w.Ui.banner(props(w, "Short", 3))
			w.Ui.banner(props(w, "Third", 60))
			local function title()
				local banner = named(w, "Banner")[1]
				return if banner then inside(banner, "Title").Text else nil
			end
			w.advance(5)
			t.expect(title()).toBe("First")
			w.advance(2.5)
			t.expect(title()).toBe("Third")
			w.advance(7)
			t.expect(title()).toBeNil()
			w.Ui.banner({ color = "red", title = "Plain", text = "Without time, picture and button." })
			t.expect(title()).toBe("Plain")
			w.advance(7)
			t.expect(title()).toBeNil()
			clean(w)
		end)
	end)

	t.describe("Notices and an open window", function()
		local function over(a, b)
			return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
		end
		local function seen(w, name)
			local out = {}
			for _, gui in named(w, name) do
				if gui.Visible then
					table.insert(out, gui)
				end
			end
			return out
		end
		local function words(gui)
			return gui:FindFirstChildOfClass("TextLabel").Text
		end
		local function all(w)
			local out = {}
			for i, toast in seen(w, "Toast") do
				out[i] = words(toast)
			end
			return out
		end
		local BANNER = { color = "red", title = "Meteor Shower", text = "Minerals rain on the Toxic Planet" }
		-- the parts of the open window that nothing may lie over: its title, its X, its tabs, what was won
		local function free(w, window)
			local out = {}
			for _, gui in w.find(window):GetDescendants() do
				if gui.Name == "Title" or gui.Name == "Close" or string.find(gui.Name, "^Tab_") or string.find(gui.Name, "^Won%d") then
					table.insert(out, gui)
				end
			end
			return out
		end
		local function rewards(size)
			local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
				Sounds = { play = function() end, playAt = function() end, setBoss = function() end },
				FightController = { isFighting = function() return false end },
			} })
			w.Ui = w.load("Ui")
			w.Ui.start()
			w.load("BossFx").start()
			w.fire("BossRewards", { bossId = "star_warden", share = 1, coins = 5e24, material = "wardens_light", count = 2, wing = { wingType = "seraph", mutation = "celestial" } })
			w.advance(1.6)
			t.expect(w.Ui.anyOpen()).toBe(true)
			w.advance(1.2) -- all prizes are there
			return w
		end

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: the banner and the news wait for the reward window to close`, function()
				local w = rewards(size)
				w.Ui.banner(BANNER)
				w.fire("Notify", "Quest done: Defeat a guardian", "good")
				w.fire("Notify", "The guardian vanished...", "info")
				w.advance(5)
				t.expect({ #seen(w, "Banner"), #seen(w, "Toast") }).toEqual({ 0, 0 })
				w.Ui.closeAll()
				w.advance(0.5)
				local heard, banner = {}, false
				for _ = 1, 70 do
					banner = banner or #seen(w, "Banner") == 1
					for _, toast in seen(w, "Toast") do
						if heard[#heard] ~= words(toast) then
							table.insert(heard, words(toast))
						end
					end
					w.advance(0.1)
				end
				t.expect({ heard[1], heard[2] }).toEqual({ "Quest done: Defeat a guardian", "The guardian vanished..." })
				t.expect({ banner, #seen(w, "Toast") }).toEqual({ true, 0 })
				clean(w)
			end)
			t.it(`{size[1]}x{size[2]}: what is there already goes and comes back`, function()
				local w = open(size)
				w.Ui.start()
				local window = w.Ui.window("Test", { title = "Test" })
				w.Ui.banner(BANNER)
				w.advance(1)
				window.open()
				t.expect(#seen(w, "Banner")).toBe(0)
				w.advance(20)
				window.close()
				t.expect(#seen(w, "Banner")).toBe(1)
				w.advance(4)
				t.expect(#seen(w, "Banner")).toBe(1) -- its 6 seconds are those in which it is seen
				w.advance(2)
				t.expect(#named(w, "Banner")).toBe(0)
				w.fire("Notify", "The guardian vanished...", "info")
				w.advance(0.5)
				window.open()
				t.expect(#seen(w, "Toast")).toBe(0)
				w.advance(5)
				window.close()
				t.expect(#seen(w, "Toast")).toBe(1)
				clean(w)
			end)
			t.it(`{size[1]}x{size[2]}: an answer shows at once, over no title, tab or prize`, function()
				local function check(w, name)
					for _, text in { { "Sold!", "good" }, { LONG, "bad" }, { "You do not own that wing.", "bad" } } do
						w.Ui.notify(text[1], text[2])
						w.advance(0.3)
						local toasts = seen(w, "Toast")
						t.expect(#toasts).toBe(1)
						t.expect(words(toasts[1])).toBe(text[1])
						local box, parts = w.box(toasts[1]), free(w, name)
						t.expect(box.x >= 0 and box.y >= 0 and box.x + box.w <= size[1] and box.y + box.h <= size[2]).toBe(true)
						t.expect(#parts >= 2).toBe(true)
						for _, part in parts do
							t.expect(if over(box, w.box(part)) then `over {part.Name}` else "").toBe("")
						end
					end
				end
				local w = rewards(size)
				t.expect(inside(w.find("Window_BossRewards"), "Won3") ~= nil).toBe(true)
				check(w, "Window_BossRewards")
				w.Ui.closeAll()
				clean(w)
				-- the largest window, with tabs
				w = open(size)
				local window = w.Ui.window("Test", { title = "Test" })
				for i = 1, 3 do
					w.Ui.addPage("Test", { id = "page" .. i, title = "Page " .. i, art = "star", order = i, show = function() end, hide = function() end })
				end
				window.open()
				check(w, "Window_Test")
				-- it goes on in its usual place when the window closes
				window.close()
				placed(w, seen(w, "Toast")[1])
				clean(w)
			end)
		end
		t.it("the server's answers show in the windows that get theirs from there", function()
			for name, shows in { Trade = 1, Store = 1, Lab = 0 } do
				local w = open(SCREENS[1])
				w.Ui.start()
				w.Ui.window(name, { title = name }).open()
				w.fire("Notify", LONG, "info")
				t.expect(#seen(w, "Toast")).toBe(shows)
				w.fire("Notify", "Backpack full", "bad")
				t.expect(#seen(w, "Toast")).toBe(1) -- a refusal shows anywhere
				clean(w)
			end
		end)
		-- everything that shows in the next seconds, in its order, and how long each was there
		local function hear(w, seconds)
			local heard, times, there = {}, {}, {}
			for _ = 1, math.round(seconds * 10) do
				local now = {}
				for _, toast in seen(w, "Toast") do
					now[toast] = true
					if not there[toast] then
						table.insert(heard, words(toast))
						there[toast] = #heard
					end
					times[there[toast]] = (times[there[toast]] or 0) + 0.1
				end
				w.advance(0.1)
			end
			return heard, times
		end
		local function behind(size)
			local w = open(size)
			w.Ui.start()
			local window = w.Ui.window("Test", { title = "Test" })
			window.open()
			return w, window
		end
		local FAR, WAKES, GONE = "The Star Warden is waking up on the Celestial Planet", "The Star Warden is waking up!", "The guardian vanished..."

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: all five notices of a kill come after the reward window, one after the other`, function()
				local w = rewards(size)
				local texts = {
					"Quest done: Defeat a guardian", "First Flight 8/9: Defeat a guardian. +5M Coins", "New in your collection: Seraph Wings, +2 % Coins",
					"Past quests: +5M Coins", "Discovered: Star Gate",
				}
				for _, text in texts do
					w.fire("Notify", text, "good")
				end
				w.advance(5)
				t.expect(#seen(w, "Toast")).toBe(0)
				w.Ui.closeAll()
				w.advance(0.2)
				t.expect(#seen(w, "Toast") <= 2).toBe(true)
				local heard, times = hear(w, 20)
				t.expect(heard).toEqual(texts)
				t.expect(times[1] < 1.9).toBe(true) -- four more wait
				t.expect(times[5] >= 1.9).toBe(true)
				for _, seconds in times do
					t.expect(seconds >= 1.2).toBe(true)
				end
				clean(w)
			end)
		end
		t.it("with many waiting, each stays as long as it takes to read, but never longer than usual", function()
			local letters = string.rep("Coins and ", 8)
			local cases = { -- text, seconds
				{ "Sold", 1.5 },
				{ "First Flight 7/8: Collect from your plot. +930 Coins, 5 Energy Crystals (Crystal)", 3 },
				{ string.sub(letters, 1, 44), 2.2 },
				{ string.rep("\u{e9}\u{e8}\u{ea} ", 11), 2.2 }, -- 44 characters, 77 bytes
				{ `<font color="rgb(255,255,255)">{string.sub(letters, 11, 54)}</font>`, 2.2 }, -- the tags are not read
			}
			local w, window = behind(SCREENS[5])
			for _, case in cases do
				w.fire("Notify", case[1], "good")
			end
			for i = 1, 3 do
				w.fire("Notify", "More " .. i, "good")
			end
			window.close()
			local heard, times = hear(w, 30)
			t.expect(#heard).toBe(8)
			for i, case in cases do
				t.expect(heard[i]).toBe(case[1])
				t.expect(math.abs(times[i] - 0.2 - case[2]) < 0.16).toBe(true) -- 0.2 to fade
			end
			clean(w)
		end)
		t.it("one that was pushed away shows for the rest of its time, and not at all when it had it", function()
			for _, case in { { 0.5, 1.5 }, { 1.5, 1 }, { 2.1, nil } } do -- pushed after, shows again for
				local w = open(SCREENS[5])
				w.Ui.start()
				w.fire("Notify", "Own", "good")
				w.advance(case[1])
				w.Ui.notify("Sold!", "good")
				local heard, times = hear(w, 8)
				t.expect(heard).toEqual(if case[2] then { "Sold!", "Own" } else { "Sold!" })
				if case[2] then
					t.expect(math.abs(times[2] - 0.2 - case[2]) < 0.16).toBe(true)
				end
				clean(w)
			end
		end)
		t.it("one that is pushed away again and again does not come for ever", function()
			local w = open(SCREENS[5])
			w.Ui.start()
			w.fire("Notify", "Own", "good")
			local own, last = 0, nil
			for i = 1, 240 do
				if i % 30 == 15 then
					w.Ui.notify("Sold!", "good")
				end
				local toast = seen(w, "Toast")[1]
				if toast and toast ~= last and words(toast) == "Own" then
					own += 1
				end
				last = toast
				w.advance(0.1)
			end
			t.expect(own).toBe(2)
			-- the seconds behind a window do not count
			w.advance(4)
			local window = w.Ui.window("Test", { title = "Test" })
			w.fire("Notify", "Own", "good")
			w.advance(0.5)
			window.open()
			w.advance(20)
			w.Ui.notify("Sold!", "good")
			w.advance(4)
			window.close()
			local heard, times = hear(w, 6)
			t.expect(heard).toEqual({ "Own" })
			t.expect(math.abs(times[1] - 1.7) < 0.16).toBe(true)
			clean(w)
		end)
		t.it("one that names a time goes when that is not true any more", function()
			for _, case in { { 8, 2 }, { 12, 1 }, { 31, 0 } } do
				local w, window = behind(SCREENS[1])
				w.fire("Notify", "The vault is open for 60 seconds!", "good", 10)
				w.fire("Notify", "The vault is shut.", "info", 30)
				w.advance(case[1])
				window.close()
				t.expect(#(hear(w, 6))).toBe(case[2])
				clean(w)
			end
		end)
		t.it("the player's own news outlast a window that is open for two minutes, those about guardians do not", function()
			local w, window = behind(SCREENS[1])
			for _, news in { { FAR, "far" }, { WAKES, "waking" }, { GONE, "vanished" }, { "Past quests: +5M Coins", "good" }, { "Rejoin to receive your pass", "purchase" }, { "Plain" } } do
				w.fire("Notify", news[1], news[2])
			end
			w.advance(120)
			window.close()
			t.expect((hear(w, 12))).toEqual({ "Past quests: +5M Coins", "Rejoin to receive your pass", "Plain" })
			clean(w)
		end)
		t.it("an awakening is old after 10 seconds, the end of a guardian after 60", function()
			for _, case in { { 2, { WAKES, GONE, FAR } }, { 8, { WAKES, GONE } }, { 12, { GONE } }, { 58, { GONE } }, { 62, {} } } do
				local w, window = behind(SCREENS[5])
				w.fire("Notify", FAR, "far")
				w.fire("Notify", WAKES, "waking")
				w.fire("Notify", GONE, "vanished")
				w.advance(case[1])
				window.close()
				t.expect((hear(w, 10))).toEqual(case[2])
				clean(w)
			end
		end)
		t.it("an awakening that a window hides while it shows does not come back when it is old", function()
			for _, case in { { 3, 1 }, { 20, 0 } } do
				local w = open(SCREENS[1])
				w.Ui.start()
				local window = w.Ui.window("Test", { title = "Test" })
				w.fire("Notify", WAKES, "waking")
				w.advance(0.5)
				window.open()
				w.advance(case[1])
				window.close()
				t.expect(#seen(w, "Toast")).toBe(case[2])
				clean(w)
			end
		end)
		t.it("only three about guardians wait, those far away go first, and they cost the player nothing", function()
			local w, window = behind(SCREENS[5])
			for i = 1, 5 do
				w.fire("Notify", "Own " .. i, "good")
			end
			w.fire("Notify", FAR, "far")
			w.fire("Notify", "One vanished", "vanished")
			w.fire("Notify", "Two vanished", "vanished")
			w.fire("Notify", "Golem defeated", "defeated")
			w.advance(1)
			window.close()
			t.expect((hear(w, 25))).toEqual({ "Own 1", "Own 2", "Own 3", "Own 4", "Own 5", "One vanished", "Two vanished", "Golem defeated" })
			w.advance(1)
			window.open()
			for i = 1, 4 do
				w.fire("Notify", "Guardian " .. i, "vanished")
			end
			window.close()
			t.expect((hear(w, 12))).toEqual({ "Guardian 2", "Guardian 3", "Guardian 4" })
			clean(w)
		end)
		t.it("far too many: guardians go, then the oldest plain one, never what the player got", function()
			local w, window = behind(SCREENS[5])
			w.fire("Notify", GONE, "vanished")
			w.fire("Notify", "Rejoin to receive your pass", "purchase")
			w.fire("Notify", "Plain 1", "info")
			w.fire("Notify", "Plain 2")
			local all = { "Rejoin to receive your pass", "Plain 2" }
			for i = 1, 10 do
				w.fire("Notify", `Quest {i}: +5M Coins`, "good")
				table.insert(all, `Quest {i}: +5M Coins`)
			end
			w.advance(1)
			window.close()
			t.expect((hear(w, 40))).toEqual(all)
			w.advance(1)
			window.open()
			all = {}
			for i = 1, 15 do -- nothing plain among them
				w.fire("Notify", `Quest {i}: +5M Coins`, "good")
				table.insert(all, `Quest {i}: +5M Coins`)
			end
			window.close()
			t.expect((hear(w, 40))).toEqual(all)
			clean(w)
		end)
		t.it("several with the same words are one line that counts them", function()
			local w, window = behind(SCREENS[1])
			for _ = 1, 3 do
				w.fire("Notify", "New aura: Glow", "good")
			end
			w.fire("Notify", "Sold", "good")
			window.close()
			t.expect((hear(w, 6))).toEqual({ "New aura: Glow (x3)", "Sold" })
			clean(w)
		end)
		t.it("what an answer pushes away comes again, also with nothing or very much waiting", function()
			local w = open(SCREENS[5])
			w.Ui.start()
			w.fire("Notify", "Rejoin to receive your pass", "purchase")
			w.advance(0.5)
			w.Ui.notify("Sold!", "good")
			t.expect((hear(w, 6))).toEqual({ "Sold!", "Rejoin to receive your pass" })
			w.fire("Notify", "Plain", "info")
			for i = 1, 12 do
				w.fire("Notify", "Own " .. i, "good")
			end
			w.fire("Notify", "Other", "info")
			t.expect(all(w)).toEqual({ "Plain" })
			w.Ui.notify("Sold!", "good")
			local heard = hear(w, 40)
			t.expect({ heard[1], heard[2], heard[3], heard[14] }).toEqual({ "Sold!", "Plain", "Own 1", "Own 12" })
			t.expect(#heard).toBe(14) -- "Other" went, not the one that came back
			clean(w)
		end)
		t.it("the answer to a prompt shows at once, also with a window open, and without the sound of a refusal", function()
			for _, size in { SCREENS[1], SCREENS[5] } do
				local w, window = behind(size)
				local sounds = {}
				w.load("Sounds").play = function(name)
					table.insert(sounds, name)
				end
				w.fire("Notify", "Nothing left in here this time.", "answer")
				t.expect(all(w)).toEqual({ "Nothing left in here this time." })
				t.expect(#sounds).toBe(0)
				window.close()
				w.advance(4)
				w.fire("Notify", "Own", "good")
				w.fire("Notify", "Find a power cell first. The ship has three.", "answer")
				local shown = all(w)
				t.expect(shown[#shown]).toBe("Find a power cell first. The ship has three.")
				clean(w)
			end
		end)
		t.it("news wait for one another; those about others come last and go first", function()
			local w = open(SCREENS[5]) -- a small phone: one at a time
			w.Ui.start()
			w.fire("Notify", FAR, "far")
			t.expect(all(w)).toEqual({ FAR })
			w.fire("Notify", "Quest done", "good")
			t.expect(all(w)).toEqual({ "Quest done" }) -- the other one is gone for good
			w.fire("Notify", FAR, "far")
			w.fire("Notify", "Past quests", "good")
			t.expect((hear(w, 10))).toEqual({ "Quest done", "Past quests", FAR })
			clean(w)
		end)
	end)

	t.describe("Many rare auras", function()
		t.it("show three cards at once at most, on the screen, and the others after them", function()
			for _, size in SCREENS do
				local w = open(size)
				w.load("Hud").start()
				local id = auraOf(true)
				for _ = 1, 7 do
					w.fire("MeditateTick", "drop", 1, id)
				end
				local cards, most = {}, 0
				for _ = 1, 120 do
					local now = named(w, "AuraDrop")
					most = math.max(most, #now)
					for _, card in now do
						cards[card] = true
						local box = w.box(card)
						t.expect(box.y >= 0 and box.y + box.h <= size[2]).toBe(true)
					end
					w.advance(0.1)
				end
				local sum = 0
				for _ in cards do
					sum += 1
				end
				t.expect({ most, sum, #named(w, "AuraDrop") }).toEqual({ 3, 7, 0 })
				clean(w)
			end
		end)
	end)
end

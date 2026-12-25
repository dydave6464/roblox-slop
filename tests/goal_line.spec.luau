-- The goal line: where it stands on the screen, to what it gives way, and who says what it shows.
local roblox = require("@lune/roblox")
local Client = require("./helpers/map_client")
local Explore = require("../src/shared/Explore")
local Profile = require("../src/shared/Profile")

-- A profile whose steps of First Flight before `id` are done.
local ORDER = { "fly", "crystal", "mine", "sell", "pickaxe", "place", "collect", "fight" }
local function at(id)
	local p = Profile.new()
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

return function(t)
	t.describe("The goal line on the screen", function()
		-- width and height of the interface, touch, smallest text
		local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 }, { 1920, 1022, false, 18 } }
		local function start(size, profile)
			local flight = { flying = false }
			function flight.isFlying()
				return flight.flying
			end
			local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
				Sounds = { play = function() end },
				FlightController = flight,
			} })
			w.flight = flight
			w.input.KeyboardEnabled = not size[3]
			w.Ui = w.load("Ui")
			w.load("State").start()
			w.goal = w.load("GoalLine")
			w.goal.start()
			w.fire("Profile", profile)
			w.advance(1)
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
		local function label(w)
			return line(w):FindFirstChildOfClass("TextLabel")
		end
		local function said(w)
			return (string.gsub(label(w).Text, "<.->", ""))
		end
		local function clean(w)
			t.expect(table.concat(w.errors, "; ")).toBe("")
			t.expect(table.concat(w.warnings, "; ")).toBe("")
		end

		t.it("names the key or the button by the last input, and by the device before that", function()
			local Type = roblox.Enum.UserInputType
			local function press(w, input)
				w.input.lastType = input
				w.advance(0.5)
				return string.find(said(w), "Tap Fly", 1, true) ~= nil
			end
			local w = start(SCREENS[1], Profile.new())
			t.expect(press(w, Type.None)).toBe(false)
			w = start(SCREENS[4], Profile.new())
			t.expect(press(w, Type.None)).toBe(true)
			t.expect(press(w, Type.Keyboard)).toBe(true) -- it has none: the one on the screen
			-- a simulated phone, and a tablet with a keyboard
			w = start(SCREENS[4], Profile.new())
			w.input.KeyboardEnabled, w.input.MouseEnabled = true, false
			t.expect(press(w, Type.None)).toBe(true)
			t.expect(press(w, Type.MouseMovement)).toBe(true)
			t.expect(press(w, Type.Keyboard)).toBe(false)
			t.expect(press(w, Type.Gyro)).toBe(false) -- says nothing about it
			t.expect(press(w, Type.Touch)).toBe(true)
			-- a laptop with a touch screen
			w = start(SCREENS[2], Profile.new())
			w.input.KeyboardEnabled, w.input.MouseEnabled = true, true
			t.expect(press(w, Type.None)).toBe(false)
			t.expect(press(w, Type.Touch)).toBe(true)
			t.expect(press(w, Type.MouseButton1)).toBe(false)
			clean(w)
		end)
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: every step stands in its box and is shown whole`, function()
				local untracked, sell, buy, full = Profile.new(), at("sell"), at("pickaxe"), at("pickaxe")
				untracked.tracked = nil
				sell.minerals.quartz = 1
				buy.coins = 5000
				full.firstFlight.pickaxe = 1 -- its wing finds no room
				local all = { untracked, sell, buy, full }
				for _, id in ORDER do
					table.insert(all, at(id))
				end
				for _, p in all do
					local w = start(size, p)
					local phone = w.Ui.view().kind == "phone"
					local s, at, box = w.Ui.view().scale, w.Ui.box(if phone then "toasts" else "goal"), w.box(line(w))
					t.expect(math.abs(box.x - at.x * s) <= s and math.abs(box.y - at.y * s) <= s and box.w <= at.w * s + s).toBe(true)
					if size[1] == 640 then -- higher than its box, but still over the buttons at the thumb
						t.expect(box.y + box.h <= w.Ui.box("main").y - 20).toBe(true)
					else
						t.expect(box.h <= at.h * s + s).toBe(true)
					end
					t.expect(label(w).TextSize >= size[4]).toBe(true)
					local room = w.Ui.sizeOf(label(w))
					t.expect(w.Ui.textBounds(said(w), "body", label(w).TextSize, room.X).Y <= room.Y).toBe(true)
					t.expect(line(w).Active).toBe(false)
					clean(w)
				end
			end)
		end

		t.it("makes room for the open sheet of More on a phone, not on a large screen", function()
			for _, size in { SCREENS[1], SCREENS[3], SCREENS[4] } do
				local w = start(size, at("mine"))
				local ids = { "inventory", "store", "meditate", "plot", "rewards", "crew", "trade" }
				for _, id in ids do
					w.Ui.hudButton(id, id, function() end)
				end
				w.advance(0.1)
				local function press(name)
					for _, gui in w.playerGui:GetDescendants() do
						if gui.Name == name then
							gui.Activated:Fire()
							break
						end
					end
					w.advance(0.1)
				end
				t.expect(line(w) ~= nil).toBe(true)
				press("Hud_more")
				t.expect(`{size[1]} {line(w) ~= nil}`).toBe(`{size[1]} {size == SCREENS[1]}`)
				press("Shut") -- beside the sheet
				t.expect(line(w) ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("in flight on a narrow phone leaves the tracker its place and the Up button free, in every step", function()
			for _, tracked in { true, false } do
				for _, id in { "fly", "crystal", "mine", "sell", "sold", "pickaxe", "buy", "place", "collect", "fight" } do
					local p = at(if id == "sold" then "sell" elseif id == "buy" then "pickaxe" else id)
					if id == "sell" then
						p.minerals.quartz = 1
					elseif id == "buy" then
						p.coins = 1e6
					end
					p.tracked = if tracked then "crystal" else nil
					local w = start({ 640, 302, true }, p)
					w.stand(20000, 500, 20000)
					w.load("Tracker").start()
					w.load("Tracker").set(p.tracked)
					w.flight.flying = true
					w.Ui.setState({ flying = true })
					w.advance(2)
					local pill = w.find("Tracker", "Root", "Tracker", "Pill")
					t.expect(pill ~= nil and pill.Visible).toBe(tracked)
					local goal, s = line(w), w.Ui.view().scale
					if not tracked then
						t.expect(goal ~= nil).toBe(true)
					end
					if goal then
						local box = w.box(goal)
						t.expect(box.y + box.h <= w.Ui.box("up").y * s).toBe(true)
						if tracked then
							local own = w.Ui.box("tracker")
							t.expect(box.y >= (own.y + own.h) * s).toBe(true)
						end
					end
					w.flight.flying = false -- landed: it is there again
					w.Ui.setState({ flying = false })
					w.advance(0.5)
					t.expect(line(w) ~= nil).toBe(true)
					clean(w)
				end
			end
		end)

		t.it("celebrates in flight on a narrow phone also with a line too high for the room there, as a step does not", function()
			for _, done in { true, false } do
				local p = at("sell")
				p.tracked = "crystal"
				local w = start({ 640, 302, true }, p)
				w.stand(20000, 500, 20000)
				w.load("Tracker").start()
				w.load("Tracker").set(p.tracked)
				w.flight.flying = true
				w.Ui.setState({ flying = true })
				w.advance(1)
				w.goal.setSource(function()
					return { text = string.rep("Many long words. ", 9), tag = "Goal", color = "green", done = done }
				end)
				w.advance(0.5)
				t.expect(w.load("Toasts").isTooHigh(w.find("Toasts", "Holder", "Goal"))).toBe(true)
				t.expect(line(w) ~= nil).toBe(done)
				clean(w)
			end
		end)

		t.it("celebrates in flight on a narrow phone before the toast, which would cover the Up button", function()
			for _, tracked in { true, false } do
				for _, toastFirst in { true, false } do
					local p = at("sell")
					p.tracked = if tracked then "crystal" else nil
					local w = start({ 640, 302, true }, p)
					w.stand(20000, 500, 20000)
					w.load("Tracker").start()
					w.load("Tracker").set(p.tracked)
					w.flight.flying = true
					w.Ui.setState({ flying = true })
					w.advance(1)
					local function toast()
						w.Ui.notify("You got 5 Energy Crystals", "good")
						w.advance(0.1)
					end
					if toastFirst then
						toast()
					end
					w.goal.setSource(function()
						return { text = "Done!", tag = "Goal", color = "green", done = true }
					end)
					if not toastFirst then
						toast()
					end
					w.advance(0.5)
					local notice = w.find("Toasts", "Holder", "Toast")
					t.expect(line(w) ~= nil).toBe(true)
					t.expect(notice.Visible).toBe(false)
					w.goal.setSource(function()
						return nil
					end)
					w.advance(0.3)
					t.expect(notice.Visible).toBe(true)
					local box = w.box(notice)
					t.expect(box.y + box.h <= w.Ui.box("up").y * w.Ui.view().scale).toBe(true)
					clean(w)
				end
			end
		end)

		t.it("keeps only the last of several toasts through one celebration or two, and none of them over the Up button", function()
			for _, tracked in { true, false } do
				for _, count in { 2, 3 } do
					for _, celebrations in { 1, 2 } do
						local p = at("sell")
						p.tracked = if tracked then "crystal" else nil
						local w = start({ 640, 302, true }, p)
						w.stand(20000, 500, 20000)
						w.load("Tracker").start()
						w.load("Tracker").set(p.tracked)
						w.flight.flying = true
						w.Ui.setState({ flying = true })
						w.advance(1)
						local over, seen = 0, 0 -- seconds
						local function toasts()
							local list = {}
							for _, item in w.find("Toasts", "Holder"):GetChildren() do
								if item.Name == "Toast" then
									table.insert(list, item)
								end
							end
							return list
						end
						local function pass(seconds)
							for _ = 1, math.floor(seconds * 20 + 0.5) do
								w.advance(0.05)
								local up, s, shows = w.Ui.box("up"), w.Ui.view().scale, false
								for _, item in toasts() do
									local box = w.box(item)
									shows = shows or item.Visible
									if item.Visible and box.y + box.h > up.y * s then
										over += 0.05
									end
								end
								seen += if shows then 0.05 else 0
							end
						end
						for round = 1, celebrations do
							w.goal.setSource(function()
								return { text = "Done " .. round, tag = "Goal", color = "green", done = true }
							end)
							for i = 1, count do
								w.Ui.notify("Toast " .. round .. i, "good")
								pass(0.4)
							end
							pass(2) -- as long as a toast lives
							t.expect(#toasts()).toBe(1)
							t.expect(toasts()[1].Visible).toBe(false)
							t.expect(seen).toBe(0)
							w.goal.setSource(function()
								return nil
							end)
							pass(0.1)
							t.expect(#toasts()).toBe(1)
							t.expect(toasts()[1]:FindFirstChildOfClass("TextLabel").Text).toBe("Toast " .. round .. count)
							if round < celebrations then
								seen = 0
							end
						end
						pass(4)
						t.expect(#toasts()).toBe(0)
						t.expect(seen >= 1.9 and seen <= 2.6).toBe(true) -- its whole time, and not more
						t.expect(over).toBe(0)
						clean(w)
					end
				end
			end
		end)

		t.it("hides while a window or a trade request shows, and comes back", function()
			for _, size in { SCREENS[1], SCREENS[3] } do
				local w = start(size, Profile.new())
				local window = w.Ui.window("Any", { title = "Any" })
				window.open()
				w.advance(0.3)
				t.expect(line(w)).toBeNil()
				window.close()
				w.advance(0.3)
				t.expect(line(w) ~= nil).toBe(true)
				w.load("Toasts").setRequest(true)
				w.advance(0.3)
				t.expect(line(w)).toBeNil()
				w.load("Toasts").setRequest(false)
				w.advance(0.3)
				t.expect(line(w) ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("stands beside a toast, and gives way to it only where there is no room", function()
			local w = start(SCREENS[1], Profile.new())
			w.Ui.notify("Something else")
			t.expect(line(w) ~= nil).toBe(true)
			for _, size in { SCREENS[3], SCREENS[4] } do
				w = start(size, Profile.new())
				w.Ui.notify("Something else")
				local both = w.Ui.box("toasts").h >= 80
				t.expect(line(w) ~= nil).toBe(both)
				if both then
					local goal, toast = w.box(line(w)), w.box(w.find("Toasts", "Holder", "Toast"))
					t.expect(toast.y >= goal.y + goal.h).toBe(true)
				end
				w.advance(4)
				t.expect(line(w) ~= nil).toBe(true)
				w.Ui.banner({ color = "red", title = "An event", text = "Something happens." })
				t.expect(line(w)).toBeNil()
				w.advance(8)
				t.expect(line(w) ~= nil).toBe(true)
				clean(w)
			end
		end)

		t.it("moves to its other place on another kind of screen, and leaves the guardian's bar the room", function()
			local w = start(SCREENS[1], Profile.new())
			t.expect(line(w).Parent.Name).toBe("Root")
			w.resize(800, 302)
			w.advance(0.3)
			t.expect(line(w).Parent.Name).toBe("Holder")
			t.expect(w.find("Goal", "Root", "Goal")).toBeNil()
			w.resize(1280, 662)
			w.Ui.setState({ bar = true })
			w.advance(0.3)
			t.expect(line(w)).toBeNil()
			w.Ui.setState({ bar = false })
			w.advance(0.3)
			t.expect(line(w) ~= nil).toBe(true)
			clean(w)
		end)

		t.it("shows in red what to press", function()
			local w = start(SCREENS[1], Profile.new())
			t.expect(string.find(label(w).Text, "^Press <font color=\"rgb%(180,22,44%)\">F</font> to fly") ~= nil).toBe(true)
		end)

		t.it("changes when flying starts and stops, without a new profile", function()
			local w = start(SCREENS[3], Profile.new())
			for _, flying in { true, false, true } do
				w.flight.flying = flying
				w.advance(0.3)
				t.expect(said(w)).toBe(
					if flying then "Follow the arrow to the Crystal Planet" else "Tap Fly and follow the arrow to Crystal Planet"
				)
			end
			clean(w)
		end)

		t.it("follows the profile, and is gone for good after the last step", function()
			local w = start(SCREENS[1], at("fly"))
			w.fire("Profile", at("mine"))
			w.advance(0.3)
			t.expect(said(w)).toBe("Click a crystal and hold to mine: 0 of 5")
			w.fire("Profile", at("over"))
			w.advance(1)
			t.expect(line(w)).toBeNil()
			clean(w)
		end)

		t.it("never shows for a player who is past it", function()
			local w = start(SCREENS[1], at("over"))
			t.expect(line(w)).toBeNil()
			clean(w)
		end)

		t.it("takes text, tag and colour from another source, and goes back to its own", function()
			local w = start(SCREENS[1], at("over"))
			local goal = { text = "Sell 10 crystals", tag = "3/8", color = "green" }
			w.goal.setSource(function()
				return goal
			end)
			t.expect(said(w)).toBe("Sell 10 crystals")
			local tag = false
			for _, gui in line(w):GetDescendants() do
				tag = tag or gui.Text == "3/8"
			end
			t.expect(tag).toBe(true)
			goal = nil
			w.advance(0.3)
			t.expect(line(w)).toBeNil()
			goal = { text = "Go on", tag = "4/8", color = "gold" }
			w.goal.refresh()
			t.expect(said(w)).toBe("Go on")
			w.goal.setSource(nil)
			t.expect(line(w)).toBeNil()
			clean(w)
		end)
	end)
end

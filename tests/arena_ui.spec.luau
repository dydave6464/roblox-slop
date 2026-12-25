-- The Star Arena on the screen: the banner, the line with Join and Leave, the button in a fight, and the signs.
local roblox = require("@lune/roblox")
local Client = require("./helpers/map_client")
local FirstFlight = require("../src/shared/FirstFlight")
local Gather = require("../src/shared/Gather")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")

local NOW = 1_700_000_000 -- 13:20 past an hour: the way in to a leviathan is open for 100 seconds more
-- width and height of the interface, touch, UI size
local SCREENS = {}
for _, s in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
	for _, setting in { 0.9, 1, 1.15 } do
		table.insert(SCREENS, { s[1], s[2], s[3], setting })
	end
end

local function eventOf(kind, startsIn)
	local startsAt = NOW + startsIn
	local seconds = Gather.kinds[kind].seconds
	return { kind = kind, id = `{kind}_{startsAt}`, opensAt = startsAt - 180, startsAt = startsAt, endsAt = startsAt + seconds, joinUntil = startsAt + seconds - 20 }
end

-- Somebody who has done the first `steps` steps of First Flight; all of them unless given.
local function player(steps)
	local p = Profile.new()
	p.firstFlight.fly = 0
	for i, step in FirstFlight.view(p) do
		if steps == nil or i <= steps then
			p.firstFlight[step.id] = true
		end
	end
	return p
end

-- options: running = the event of this server; profile; flight: with the real First Flight on the screen
local function start(size, options)
	options = options or {}
	local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
		Sounds = { play = function() end },
		FlightController = { isFlying = function()
			return false
		end },
		BossFx = { stateOf = function()
			return nil
		end },
	} })
	local began = w.now
	function w.clock()
		return NOW + w.now - began
	end
	getfenv(w.load("UiKit").text).workspace.GetServerTimeNow = w.clock
	w.answer = function(name)
		if name == "GetArenaEvent" then
			return options.running
		end
		if options.slow then
			w.task.wait(options.slow)
		end
		return true
	end
	local env = getfenv(w.load("UiKit").text)
	w.task = env.task
	w.Ui = w.load("Ui")
	if size[4] and size[4] ~= 1 then
		w.load("UiScreen").setUiSize(size[4])
	end
	w.load("State").start()
	w.load("GoalLine").start()
	w.events = {}
	local setEvent = w.Ui.setEvent
	w.Ui.setEvent = function(id, event)
		w.events[id] = event
		setEvent(id, event)
	end
	if options.flight then
		w.load("FirstFlightUi").start()
		local pad = Layout.planets.crystal.pad.pos
		w.stand(pad.x, pad.y + 3, pad.z)
	end
	w.fire("Profile", options.profile or player())
	w.arena = w.load("ArenaUi")
	env.task.spawn(w.arena.start)
	w.advance(0.5)
	function w.line()
		for _, gui in { w.find("Toasts", "Holder", "Goal") or false, w.find("Goal", "Root", "Goal") or false } do
			if gui and gui.Visible then
				return gui
			end
		end
		return nil
	end
	function w.part(name)
		local line = w.line()
		return line and line:FindFirstChild(name)
	end
	function w.asked(name)
		local n = 0
		for _, call in w.invoked do
			n += if call[1] == name then 1 else 0
		end
		return n
	end
	-- after the banner, whose place the line takes on a phone
	function w.settled()
		w.advance(9)
		return w
	end
	return w
end

return function(t)
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	local function banner(w)
		return w.find("Toasts", "Holder", "Banner")
	end
	local function press(gui)
		gui.Activated:Fire()
	end

	t.describe("ArenaUi", function()
		t.it("says it once when the way opens, and Join in the banner goes there", function()
			local w = start(SCREENS[2])
			t.expect(banner(w)).toBeNil()
			w.fire("ArenaEvent", eventOf("leviathan", 180))
			w.advance(1)
			t.expect(banner(w) ~= nil).toBe(true)
			local join
			for _, d in banner(w):GetDescendants() do
				join = if d.Name == "Action" then d else join
			end
			press(join)
			w.advance(1)
			t.expect(w.asked("ArenaJoin")).toBe(1)
			w.advance(20)
			t.expect(banner(w)).toBeNil()
			w.fire("ArenaEvent", eventOf("leviathan", 180)) -- the same once more
			w.advance(1)
			t.expect(banner(w)).toBeNil()
			clean(w)
		end)

		t.it("tells whoever comes to the server later, and nobody without an event", function()
			local w = start(SCREENS[2], { running = eventOf("star_heart", 100) })
			w.advance(1)
			t.expect(banner(w) ~= nil).toBe(true)
			w = start(SCREENS[2])
			w.settled()
			t.expect(w.part("Button")).toBeNil()
			t.expect(w.asked("ArenaJoin")).toBe(0)
			clean(w)
		end)

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}, size {size[4]}: Join and Leave stand whole in the line`, function()
				for _, kind in Gather.order do
					for _, startsIn in { 150, -30 } do
						for _, there in { false, true } do
							local w = start(size, { running = eventOf(kind, startsIn) })
							w.player:SetAttribute("InArena", there or nil)
							w.settled()
							local line, button = w.line(), w.part("Button")
							t.expect(button.Text).toBe(if there then "Leave" else "Join")
							local s = w.Ui.view().scale
							local l, b = w.box(line), w.box(button)
							t.expect(b.x >= l.x - 1 and b.x + b.w <= l.x + l.w + 1 and b.y >= l.y - 1).toBe(true)
							t.expect(b.w >= 44 * s and b.h >= 44 * s).toBe(true)
							local clock = w.part("Clock")
							local c = w.box(clock)
							t.expect(c.x + c.w <= b.x + 1).toBe(true)
							t.expect(string.match(clock.Text, "^%d+:%d%d$") ~= nil).toBe(true)
							local label
							for _, child in line:GetChildren() do
								if child.ClassName == "TextLabel" and child ~= clock then
									label = child
								end
							end
							local at = w.box(label)
							t.expect(at.x >= l.x and at.x + at.w <= c.x + 1).toBe(true)
							local room = w.Ui.sizeOf(label)
							local text = string.gsub(label.Text, "<.->", "")
							t.expect(label.TextSize >= 16).toBe(true)
							t.expect(w.Ui.textBounds(text, "body", label.TextSize, room.X).Y <= room.Y + 1).toBe(true)
							press(button)
							w.advance(0.5)
							t.expect(w.asked("ArenaJoin")).toBe(if there then 0 else 1)
							t.expect(w.asked("ArenaLeave")).toBe(if there then 1 else 0)
							clean(w)
						end
					end
				end
			end)
		end

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}, size {size[4]}: what the crystal says has room, and changes without a new button`, function()
				local w = start(size, { running = eventOf("star_heart", -30) })
				local said = "Star Heart 100% - Together x12"
				w.arena.tell("star_heart", said, function()
					return said
				end)
				w.player:SetAttribute("InArena", true)
				w.settled()
				local button, label = w.part("Button"), nil
				for _, child in w.line():GetChildren() do
					label = if child.ClassName == "TextLabel" and child.Name ~= "Clock" then child else label
				end
				t.expect(label.Text).toBe(said)
				local room = w.Ui.sizeOf(label)
				t.expect(w.Ui.textBounds(said, "body", label.TextSize, room.X).Y <= room.Y + 1).toBe(true)
				said = "Star Heart 64%"
				w.advance(0.5)
				t.expect(label.Text).toBe(said)
				t.expect(w.part("Button")).toBe(button)
				clean(w)
			end)
		end

		t.it("counts down without drawing the button anew, so no tap is lost", function()
			local w = start(SCREENS[2], { running = eventOf("star_heart", 150) }).settled()
			local button, text = w.part("Button"), w.part("Clock").Text
			w.advance(5)
			t.expect(w.part("Button")).toBe(button)
			t.expect(w.part("Clock").Text ~= text).toBe(true)
		end)

		t.it("asks once while it is under way, and shows no line then", function()
			local w = start(SCREENS[2], { running = eventOf("star_heart", 150), slow = 3 }).settled()
			local button = w.part("Button")
			press(button)
			press(button)
			w.advance(1)
			t.expect(w.asked("ArenaJoin")).toBe(1)
			t.expect(w.part("Button")).toBeNil()
			w.advance(4)
			t.expect(w.part("Button") ~= nil).toBe(true)
			clean(w)
		end)

		t.it("takes Join away near the end, and leaves Leave when the event is over", function()
			local w = start(SCREENS[2], { running = eventOf("star_heart", -200) }).settled()
			t.expect(w.part("Button").Text).toBe("Join")
			w.advance(15)
			t.expect(w.part("Button")).toBeNil()
			w.player:SetAttribute("InArena", true)
			w.fire("ArenaEvent", nil)
			w.advance(1)
			t.expect(w.part("Button").Text).toBe("Leave")
			t.expect(w.part("Clock")).toBeNil()
			press(w.part("Button"))
			w.player:SetAttribute("InArena", nil)
			w.advance(1)
			t.expect(w.part("Button")).toBeNil()
			clean(w)
		end)

		t.it("gives way to a window, and goes with the event", function()
			local w = start(SCREENS[2], { running = eventOf("star_heart", 60) }).settled()
			local window = w.Ui.window("Shop", { title = "Shop", w = 500, h = 300 })
			window.open()
			w.advance(1)
			t.expect(w.line()).toBeNil()
			window.close()
			w.advance(1)
			t.expect(w.part("Button").Text).toBe("Join")
			t.expect(w.load("GoalLine").shown()).toBeNil() -- not the line that First Flight may start from
			w.fire("ArenaEvent", nil)
			w.advance(1)
			t.expect(w.line()).toBeNil()
			clean(w)
		end)

		t.it("has the event button beside the map after the banner, which joins too, but not in the arena", function()
			local w = start(SCREENS[2], { running = eventOf("leviathan", 150) }).settled()
			t.expect(w.events.arena.endsAt).toBe(NOW + 150)
			w.advance(150)
			t.expect(w.events.arena.endsAt).toBe(NOW + 150 + 340)
			w.events.arena.onClick()
			w.advance(0.5)
			t.expect(w.asked("ArenaJoin")).toBe(1)
			w.player:SetAttribute("InArena", true)
			w.advance(1)
			t.expect(w.events.arena).toBeNil()
		end)

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}, size {size[4]}: in a fight the arena has a button of its own to leave`, function()
				local w = start(size, { running = eventOf("leviathan", -30) }).settled()
				local function button()
					local gui = w.find("HudButtons", "Root", "Hud_leave")
					return if gui and gui.Visible then gui else nil
				end
				t.expect(button()).toBeNil()
				w.Ui.setState({ fight = true, slots = 3 })
				w.advance(1)
				t.expect(button()).toBeNil() -- a fight on a planet
				w.player:SetAttribute("InArena", true)
				w.advance(1)
				t.expect(button() ~= nil).toBe(true)
				t.expect(w.line()).toBeNil()
				press(button())
				w.advance(0.5)
				t.expect(w.asked("ArenaLeave")).toBe(1)
				clean(w)
			end)
		end
	end)

	t.describe("First Flight and the arena", function()
		local function textOf(w)
			local out = {}
			for _, d in if w.line() then w.line():GetDescendants() else {} do
				if d.ClassName == "TextLabel" or d.ClassName == "TextButton" then
					table.insert(out, (string.gsub(d.Text, "<.->", "")))
				end
			end
			return table.concat(out, " | ")
		end
		local function has(text, part)
			return string.find(text, part, 1, true) ~= nil
		end

		for _, size in { SCREENS[2], SCREENS[5], SCREENS[8], SCREENS[12] } do
			t.it(`{size[1]}x{size[2]}: a beginner keeps the line, its arrow and its green second, and has Join beside the map`, function()
				local w = start(size, { flight = true, profile = player(3), running = eventOf("star_heart", 150) })
				local led = {}
				local tracker = w.load("Tracker")
				local guide = tracker.guide
				tracker.guide = function(to)
					table.insert(led, to or false)
					guide(to)
				end
				w.settled()
				t.expect(w.part("Button")).toBeNil()
				t.expect(has(textOf(w), "Join")).toBe(false)
				t.expect(#led > 3).toBe(true) -- it goes on looking where to lead
				t.expect(w.events.arena ~= nil and w.events.arena.text == nil).toBe(true)
				w.fire("Profile", player(4))
				w.advance(0.4)
				t.expect(w.line():GetAttribute("Done") == true or has(textOf(w), "done!")).toBe(true)
				w.advance(2)
				t.expect(has(textOf(w), "done!")).toBe(false)
				w.events.arena.onClick()
				w.advance(0.5)
				t.expect(w.asked("ArenaJoin")).toBe(1)
				clean(w)
			end)

			t.it(`{size[1]}x{size[2]}: a beginner in the arena has Leave beside the map, also when the event is over`, function()
				local w = start(size, { flight = true, profile = player(3), running = eventOf("star_heart", -30) })
				w.player:SetAttribute("InArena", true)
				w.settled()
				t.expect(w.part("Button")).toBeNil()
				t.expect(w.events.arena.text).toBe("Leave")
				local gui = w.find("HudButtons", "Root", "Hud_event")
				t.expect(gui.Visible).toBe(true)
				t.expect(gui.Text).toBe("Leave")
				w.fire("ArenaEvent", nil)
				w.advance(30)
				t.expect(gui.Text).toBe("Leave")
				-- other events do not take turns with it, they wait until the player is out
				local ends, pressed = w.clock() + 300, 0
				for _, id in { "nomad", "storm" } do
					w.Ui.setEvent(id, { art = "blast", color = "blue", endsAt = ends, onClick = function()
						pressed += 1
					end })
				end
				for _ = 1, 40 do
					w.advance(0.5)
					t.expect(gui.Visible and gui.Text).toBe("Leave")
				end
				press(gui)
				w.advance(0.5)
				t.expect(pressed).toBe(0)
				t.expect(w.asked("ArenaLeave")).toBe(1)
				w.player:SetAttribute("InArena", nil)
				w.advance(1.5)
				t.expect(w.events.arena).toBeNil()
				t.expect(gui.Visible and gui.Text ~= "Leave").toBe(true)
				w.Ui.setEvent("nomad", nil)
				w.Ui.setEvent("storm", nil)
				clean(w)
			end)
		end

		t.it("comes into the line when the last step is done, after its green second", function()
			local w = start(SCREENS[2], { flight = true, profile = player(7), running = eventOf("star_heart", 150) }).settled()
			t.expect(w.part("Button")).toBeNil()
			w.fire("Profile", player())
			w.advance(0.4)
			t.expect(has(textOf(w), "done!")).toBe(true)
			w.advance(2)
			t.expect(w.part("Button").Text).toBe("Join")
			w.player:SetAttribute("InArena", true)
			w.advance(1.5)
			t.expect(w.part("Button").Text).toBe("Leave")
			t.expect(w.events.arena).toBeNil()
			clean(w)
		end)
	end)

	t.describe("ArenaSigns", function()
		local function signs(w, big)
			local part = w.newInstance("Part", "ArenaSign")
			part.Size = roblox.Vector3.new(11, 5.2, 0.3)
			part:SetAttribute("Big", big)
			w.collection:AddTag(part, "ArenaSign")
			local module = w.load("ArenaSigns")
			getfenv(module.start).task.spawn(module.start)
			w.advance(1.5)
			return part:FindFirstChild("ArenaSign"), module
		end
		local function time(gui, kind)
			for _, d in gui:GetDescendants() do
				if d.Name == "Time" and d:FindFirstAncestorOfClass("Frame") then
					local node = d
					while node and node.Name ~= kind do
						node = node.Parent
					end
					if node then
						return d.Text
					end
				end
			end
			return nil
		end

		t.it("writes hours, minutes and seconds", function()
			local w = start(SCREENS[2])
			local _, module = signs(w, false)
			for text, seconds in { ["23:10"] = 1390, ["1:03:10"] = 3790, ["0:05"] = 4.2, ["0:00"] = -3 } do
				t.expect(module.clock(seconds)).toBe(text)
			end
		end)

		t.it("counts both events down beside the spawn pad and says when one is on", function()
			local w = start(SCREENS[2])
			local gui = signs(w, false)
			local left = Gather.next(NOW, "leviathan").startsAt - NOW
			t.expect(time(gui, "leviathan")).toBe("in " .. w.load("ArenaSigns").clock(left - 1))
			t.expect(string.match(time(gui, "star_heart"), "^in %d") ~= nil).toBe(true)
			w.fire("ArenaEvent", eventOf("leviathan", 1))
			w.advance(3)
			t.expect(time(gui, "leviathan")).toBe("Now!")
			w.fire("ArenaEvent", nil)
			w.advance(1.2)
			t.expect(string.match(time(gui, "leviathan"), "^in %d") ~= nil).toBe(true)
			clean(w)
		end)

		t.it("says the same on the back of the board, in one go", function()
			local w = start(SCREENS[2])
			local front = signs(w, false)
			local back = front.Parent:FindFirstChild("ArenaSignBack")
			t.expect(front.Face).toBe(roblox.Enum.NormalId.Front)
			t.expect(back.Face).toBe(roblox.Enum.NormalId.Back)
			t.expect(front.MaxDistance >= 230 and back.MaxDistance == front.MaxDistance).toBe(true) -- from the deck's other end
			for _ = 1, 3 do
				for _, kind in { "leviathan", "star_heart" } do
					t.expect(time(back, kind) ~= nil and time(back, kind) == time(front, kind)).toBe(true)
				end
				w.advance(1)
			end
			w.fire("ArenaEvent", eventOf("leviathan", -1))
			w.advance(1.2)
			t.expect(time(back, "leviathan")).toBe("Now!")
			t.expect(signs(start(SCREENS[2]), true).Parent:FindFirstChild("ArenaSignBack")).toBeNil() -- a billboard has no back
			clean(w)
		end)

		t.it("takes the large one away during an event", function()
			local w = start(SCREENS[2])
			local gui = signs(w, true)
			t.expect(gui.Enabled ~= false).toBe(true)
			w.fire("ArenaEvent", eventOf("star_heart", 5))
			w.advance(1.2)
			t.expect(gui.Enabled ~= false).toBe(true)
			w.advance(4)
			t.expect(gui.Enabled).toBe(false)
			w.fire("ArenaEvent", nil)
			w.advance(1.2)
			t.expect(gui.Enabled).toBe(true)
			clean(w)
		end)
	end)
end

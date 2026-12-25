-- The Crew window, the invitation, the prompt and what CrewView knows, on every kind of screen.
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local CrewRules = require("../src/shared/CrewRules")
local Days = require("../src/shared/Days")
local Profile = require("../src/shared/Profile")

local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }
local MINIMUM = { mouse = 18, tablet = 18, phone = 16 }

local function start(size, options)
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	for name, value in options or {} do
		w[name] = value
	end
	w.player.DisplayName = "Me"
	w.Ui = w.load("Ui")
	w.load("State").start()
	w.View = w.load("CrewView")
	w.View.start()
	w.Crew = w.load("CrewUi")
	w.profile = Profile.new()
	w.profile.crew.paid = -1 -- the clock here begins on day 0
	w.addPlayer(2, "Mia", 100, 500, 0)
	w.addPlayer(3, "TwentyLettersLongNam", 0, 500, 90)
	w.addPlayer(4, "Bo", 3000, 500, 0)
	w.Crew.start()
	w.fire("Profile", w.profile)
	function w.crew(count, shares, ...)
		local members = {}
		for slot, id in { ... } do
			local name = if id == 1 then "Me" else nil
			for _, other in w.others do
				if other.UserId == id then
					name = other.DisplayName
					other:SetAttribute("Crew", 7)
				end
			end
			table.insert(members, { userId = id, name = name or "?", slot = slot })
		end
		w.player:SetAttribute("Crew", 7)
		w.fire("CrewState", { members = members, day = Days.day(1000 + w.now), count = count, shares = shares })
	end
	-- the last button with this name on the open page, nil when there is none
	function w.buttons(name)
		local out = {}
		for _, gui in w.find("Window_Crew", "Root", "Window", "Body"):GetDescendants() do
			if gui.ClassName == "TextButton" and gui.Name == name then
				table.insert(out, gui)
			end
		end
		return out
	end
	function w.words()
		local out = {}
		for _, gui in w.find("Window_Crew", "Root", "Window", "Body"):GetDescendants() do
			if gui.ClassName == "TextLabel" then
				table.insert(out, gui.Text)
			end
		end
		return table.concat(out, "\n")
	end
	function w.asked(name)
		local out = {}
		for _, call in w.invoked do
			if call[1] == name then
				table.insert(out, call)
			end
		end
		return out
	end
	return w
end

return function(t)
	local function fine(w)
		t.expect(w.errors).toEqual({})
		t.expect(w.warnings).toEqual({})
	end
	-- every text is large enough, and everything stands inside the body and apart from what it does not belong to
	local function tidy(w)
		local body = w.find("Window_Crew", "Root", "Window", "Body")
		local view = w.Ui.view()
		local room = w.box(body)
		for _, gui in body:GetDescendants() do
			if gui.ClassName == "TextLabel" and gui.Text ~= "" then
				if gui.TextSize < MINIMUM[view.kind] then
					error(`"{gui.Text}" is only {gui.TextSize} high`, 0)
				end
			end
		end
		local boxes = {}
		for _, gui in body:GetChildren() do
			if gui.ClassName ~= "ScrollingFrame" and gui.Size and gui.Name ~= "Shadow" and gui.Name ~= "Icon" and gui.ClassName ~= "UICorner" then
				table.insert(boxes, { name = gui.Name, box = w.box(gui) })
			end
		end
		for i, a in boxes do
			if a.box.x < room.x - 1 or a.box.y < room.y - 1 or a.box.x + a.box.w > room.x + room.w + 1 or a.box.y + a.box.h > room.y + room.h + 1 then
				error(`{a.name} hangs out of the window`, 0)
			end
			for j = i + 1, #boxes do
				local b = boxes[j]
				if a.box.x < b.box.x + b.box.w - 1 and b.box.x < a.box.x + a.box.w - 1 and a.box.y < b.box.y + b.box.h - 1 and b.box.y < a.box.y + a.box.h - 1 then
					error(`{a.name} lies over {b.name}`, 0)
				end
			end
		end
		for _, gui in body:GetDescendants() do
			if gui.ClassName == "TextButton" then
				local box = w.box(gui)
				t.expect(math.min(box.w, box.h) >= 47.9 * view.scale).toBe(true)
			end
		end
	end

	t.describe("The Crew window", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: shows the way to a crew, the crew and the invitations, all readable`, function()
				for _, setting in if size[1] >= 1000 then { 0.9, 1, 1.15 } else { 1 } do
					local w = start(size)
					w.Ui.setUiSize(setting, true)
					w.Crew.toggle()
					tidy(w)
					t.expect(string.find(w.words(), "Make a crew!") ~= nil).toBe(true)
					w.crew(120, { ["1"] = 14, ["2"] = 106 }, 1, 2)
					w.fire("CrewSpots", { { userId = 2, x = 5000, y = 500, z = 0, place = "crystal", health = 1 } })
					w.advance(1)
					tidy(w)
					t.expect(#w.buttons("Go")).toBe(1)
					w.crew(120, { ["1"] = 14, ["2"] = 106 }, 1, 2, 3, 4)
					w.advance(1)
					tidy(w)
					t.expect(#w.buttons("Go")).toBe(3)
					t.expect(#w.buttons("Invite")).toBe(0)
					w.fire("CrewState", nil)
					w.fire("CrewInvites", { got = { { id = 5, userId = 3, name = "TwentyLettersLongNam", left = 25 } }, sent = { 2 } })
					w.Crew.toggle()
					w.Crew.toggle()
					tidy(w)
					t.expect(#w.buttons("Join")).toBe(1)
					t.expect(#w.buttons("Ask")).toBe(2)
					fine(w)
				end
			end)
		end

		t.it("brings to a crewmate whose planet is unlocked, and counts the seconds until the next time", function()
			local w = start(SCREENS[1])
			w.Crew.toggle()
			w.crew(0, {}, 1, 2, 3, 4)
			w.fire("CrewSpots", {
				{ userId = 2, x = 5000, y = 500, z = 0, place = "crystal", health = 1 },
				{ userId = 3, x = 0, y = 500, z = 9000, place = "volcanic", health = 1, fight = true },
			})
			w.advance(1)
			local words = w.words()
			t.expect(string.find(words, "Crystal Planet") ~= nil).toBe(true)
			t.expect(string.find(words, "Fights! Volcanic Planet (locked)", 1, true) ~= nil).toBe(true)
			t.expect(string.find(words, "Coming back...", 1, true) ~= nil).toBe(true)
			local buttons = w.buttons("Go")
			buttons[2].Activated:Fire() -- locked
			t.expect(#w.asked("CrewGo")).toBe(0)
			buttons[1].Activated:Fire()
			t.expect(w.asked("CrewGo")).toEqual({ { "CrewGo", 2 } })
			t.expect(w.Ui.anyOpen()).toBe(false)
			w.advance(1)
			w.Crew.toggle()
			t.expect(string.match(w.buttons("Go")[1].Text, "^5%d s$") ~= nil).toBe(true)
			w.advance(1)
			w.buttons("Go")[1].Activated:Fire()
			t.expect(#w.asked("CrewGo")).toBe(1)
			fine(w)
		end)

		t.it("points to the mark of a crewmate who is at the same place already", function()
			local w = start(SCREENS[1])
			w.Crew.toggle()
			w.crew(0, {}, 1, 2)
			w.fire("CrewSpots", { { userId = 2, x = 5000, y = 500, z = 0, place = "crystal", health = 1 } })
			w.advance(1)
			w.answer = function()
				return nil, "here"
			end
			w.buttons("Go")[1].Activated:Fire()
			w.advance(0.2)
			t.expect(w.Ui.anyOpen()).toBe(false) -- the marks do not show behind a window
			local said = {}
			for _, gui in w.find("Toasts"):GetDescendants() do
				if gui.ClassName == "TextLabel" then
					table.insert(said, gui.Text)
				end
			end
			t.expect(table.concat(said, " ")).toBe("You are at the same place. Follow the arrow to them!")
			fine(w)
		end)

		t.it("says how much more the player gets from mining now", function()
			for _, size in SCREENS do
				local w = start(size)
				w.Crew.toggle()
				w.crew(0, {}, 1, 2)
				t.expect(string.find(w.words(), "from mining", 1, true)).toBeNil()
				w.profile.live = { crew = 0.05 }
				w.fire("Profile", w.profile)
				t.expect(string.find(w.words(), "You: +5 % from mining", 1, true) ~= nil).toBe(true)
				tidy(w)
				fine(w)
			end
		end)

		t.it("says what is still to do for the job, and that it is paid", function()
			local w = start(SCREENS[1])
			local job = CrewRules.job(Days.day(1000 + w.now))
			w.Crew.toggle()
			w.crew(0, {}, 1, 2)
			t.expect(string.find(w.words(), `Your part: 0 / {CrewRules.share(job)}`, 1, true) ~= nil).toBe(true)
			t.expect(string.find(w.words(), job.text, 1, true) ~= nil).toBe(true)
			w.crew(job.goal + 5, { ["1"] = job.goal }, 1, 2)
			t.expect(string.find(w.words(), `{job.goal} / {job.goal}`, 1, true) ~= nil).toBe(true)
			t.expect(string.find(w.words(), "Your part is done!", 1, true) ~= nil).toBe(true)
			w.profile.crew.paid = Days.day(1000 + w.now)
			w.fire("Profile", w.profile)
			t.expect(string.find(w.words(), "You have today's reward!", 1, true) ~= nil).toBe(true)
			fine(w)
		end)

		t.it("asks who can be asked, and switches the invitations off", function()
			local w = start(SCREENS[3])
			w.others[2]:SetAttribute("Crew", 9)
			w.answer = function(name, id)
				if name == "CrewInvite" and id == 4 then
					return nil, "quiet"
				end
				return true
			end
			w.Crew.toggle()
			w.buttons("Invite")[1].Activated:Fire()
			local function says(want)
				return string.find(w.words(), want, 1, true) ~= nil
			end
			t.expect({ says("Can join you"), says("In another crew"), says("Takes no invitations") }).toEqual({ true, true, false })
			w.buttons("Ask")[1].Activated:Fire()
			w.advance(1)
			t.expect(w.asked("CrewInvite")).toEqual({ { "CrewInvite", 4 } })
			t.expect(says("Takes no invitations")).toBe(true) -- the server has said it
			for _, button in w.buttons("Ask") do
				button.Activated:Fire()
				w.advance(1)
			end
			t.expect(w.asked("CrewInvite")).toEqual({ { "CrewInvite", 4 }, { "CrewInvite", 2 } })
			w.advance(61)
			t.expect(says("Takes no invitations")).toBe(false)
			w.buttons("Switch")[1].Activated:Fire()
			t.expect(w.asked("CrewQuiet")).toEqual({ { "CrewQuiet", true } })
			w.profile.crew.off = true
			w.fire("Profile", w.profile)
			t.expect(w.buttons("Switch")[1].Text).toBe("Off")
			local other = w.others[1]
			w.removePlayer(other)
			w.advance(0.1)
			t.expect(#w.buttons("Ask")).toBe(2)
			fine(w)
		end)

		t.it("says why when the server refuses", function()
			local w = start(SCREENS[1])
			w.answer = function()
				return nil, "quiet"
			end
			local said = {}
			w.Ui.notify = function(text, kind)
				table.insert(said, { text, kind })
			end
			w.prompts.PromptTriggered:Fire({ Name = "CrewPrompt", Parent = w.others[1].Character:FindFirstChild("HumanoidRootPart") }, w.player)
			w.advance(1)
			t.expect(said).toEqual({ { w.View.WHY.quiet, "bad" } })
			-- every reason of the server has its words
			local source = require("@lune/fs").readFile("src/server/Crews.luau")
			for reason in string.gmatch(source, 'return nil, "(%l+)"') do
				t.expect(w.View.WHY[reason] ~= nil or reason == "wait").toBe(true)
			end
		end)
	end)

	t.describe("An invitation", function()
		t.it("shows one banner with Join, a dot at the button, and ends by itself", function()
			local w = start(SCREENS[1])
			local banners = {}
			w.Ui.banner = function(props)
				table.insert(banners, props)
			end
			local got = { got = { { id = 5, userId = 2, name = "Mia", left = 30 } }, sent = {} }
			w.fire("CrewInvites", got)
			w.fire("CrewInvites", got)
			t.expect(#banners).toBe(1)
			t.expect(banners[1].text).toBe("Mia asks you to join.")
			t.expect(math.abs(banners[1].endsAt - (1000 + w.now + 30)) < 0.1).toBe(true)
			t.expect(#w.View.invitations()).toBe(1)
			banners[1].onAction()
			t.expect(w.asked("CrewAnswer")).toEqual({ { "CrewAnswer", 5, true } })
			w.advance(31)
			t.expect(#w.View.invitations()).toBe(0)
			fine(w)
		end)
		t.it("takes its banner along when it closes, shown or still waiting", function()
			local w = start(SCREENS[1])
			local function banner()
				for _, gui in w.playerGui:GetDescendants() do
					if gui.Name == "Words" and gui.Text and string.find(gui.Text, "asks you to join") then
						return gui.Text
					end
				end
				return nil
			end
			local function got(...)
				local list = {}
				for _, id in { ... } do
					table.insert(list, { id = id, userId = id, name = "Asker" .. id, left = 30 })
				end
				w.fire("CrewInvites", { got = list, sent = {} })
			end
			got(2)
			w.advance(1)
			t.expect(banner()).toBe("Asker2 asks you to join.")
			got()
			w.advance(1)
			t.expect(banner()).toBeNil()
			w.Ui.window("Test", { title = "Test" }).open()
			got(3)
			w.advance(1)
			got(4)
			w.Ui.closeAll()
			w.advance(1)
			t.expect(banner()).toBe("Asker4 asks you to join.")
			fine(w)
		end)
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: the banner says who asks`, function()
				local w = start(size)
				w.fire("CrewInvites", { got = { { id = 5, userId = 3, name = "TwentyLettersLongNam", left = 30 } }, sent = {} })
				w.advance(1)
				local words
				for _, gui in w.playerGui:GetDescendants() do
					if gui.Name == "Words" and gui.Text and string.find(gui.Text, "TwentyLetters") then
						words = gui
					end
				end
				t.expect(words.TextSize >= MINIMUM[w.Ui.view().kind]).toBe(true)
				local room, need = w.Ui.sizeOf(words), w.Ui.textBounds(words.Text, "body", words.TextSize, w.Ui.sizeOf(words).X)
				t.expect(need.Y <= room.Y + 1).toBe(true)
				fine(w)
			end)
		end
	end)

	t.describe("Blocked players", function()
		t.it("are told to the server as far as they are here, and their invitations do not show", function()
			local signals = {}
			local w = Client.new({ width = 1280, height = 662 })
			w.core = function(name)
				if name == "GetBlockedUserIds" then
					return { 2, 999 }
				end
				signals[name] = signals[name] or w.newInstance("BindableEvent", name)
				return signals[name]
			end
			w.addPlayer(2, "Mia", 0, 500, 0)
			w.addPlayer(3, "Bo", 0, 500, 0)
			local View = w.load("CrewView")
			View.start()
			w.advance(2)
			t.expect(w.posted).toEqual({ { "CrewBlocked", { 2 } } })
			w.fire("CrewInvites", { got = { { id = 1, userId = 2, name = "Mia", left = 30 }, { id = 2, userId = 3, name = "Bo", left = 30 } }, sent = {} })
			t.expect(#View.invitations()).toBe(1)
			t.expect(View.cannotAsk(w.others[1])).toBe("quiet")
			signals.PlayerUnblockedEvent.Event:Fire(w.others[1])
			signals.PlayerBlockedEvent.Event:Fire(w.others[2])
			w.advance(2)
			t.expect(w.posted[2]).toEqual({ "CrewBlocked", { 3 } })
			w.addPlayer(999, "Old", 0, 500, 0)
			w.advance(2)
			t.expect(w.posted[3]).toEqual({ "CrewBlocked", { 3, 999 } })
			t.expect(w.errors).toEqual({})
		end)
	end)

	t.describe("The prompt at another player", function()
		t.it("is there only while asking makes sense", function()
			local w = start(SCREENS[1])
			local function on(player)
				return player.Character:FindFirstChild("HumanoidRootPart"):FindFirstChild("CrewPrompt").Enabled
			end
			local mia, long, bo = table.unpack(w.others)
			t.expect(on(mia) and on(long) and on(bo)).toBe(true)
			mia:SetAttribute("Crew", 9)
			t.expect(on(mia)).toBe(false)
			w.fire("CrewInvites", { got = {}, sent = { 3 } })
			t.expect(on(long)).toBe(false)
			w.crew(0, {}, 1, 4)
			t.expect(on(bo)).toBe(false)
			t.expect(w.player.Character:FindFirstChild("HumanoidRootPart"):FindFirstChild("CrewPrompt")).toBeNil()
			fine(w)
		end)
	end)

	t.describe("CrewView", function()
		t.it("takes the place of a loaded body before what the server said", function()
			local w = start(SCREENS[1])
			w.crew(0, {}, 1, 2)
			t.expect(w.View.spot(2)).toBeNil()
			w.fire("CrewSpots", { { userId = 2, x = 1, y = 2, z = 3, place = "?", health = 0.5 } })
			t.expect(w.View.spot(2).at).toEqual(roblox.Vector3.new(100, 500, 0))
			t.expect(w.View.spot(2).health).toBe(0.5)
			t.expect(w.View.placeName("?")).toBe("A hidden place")
			w.others[1].Character = nil
			t.expect(w.View.spot(2).at).toEqual(roblox.Vector3.new(1, 2, 3))
			w.advance(7)
			t.expect(w.View.spot(2)).toBeNil()
		end)
	end)
end

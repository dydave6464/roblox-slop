-- Trade: the request, the window, and that nobody can change an offer unseen.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Profile = require("../src/shared/Profile")

-- name, width, height under the top bar, touch, UI size
local SCREENS = {
	{ "1280x720", 1280, 662, false },
	{ "1024x768 touch", 1024, 710, true },
	{ "800x360 touch", 800, 302, true },
	{ "640x360 touch", 640, 302, true },
	{ "900x560", 900, 502, false },
	{ "1000x700 touch", 1000, 642, true },
	{ "1920x1080", 1920, 1022, false },
	{ "1280x720 at 115 %", 1280, 662, false, 1.15 },
}
local PHONE, DESKTOP = SCREENS[4], SCREENS[1]
local LONG = "ALongPlayerName12345"

-- the longest words there are, and all that can stand in a cell
local MINE = {
	{ kind = "wing", id = "m1", wingType = "mechanical", mutation = "corrupted", stars = 3 },
	{ kind = "wing", id = "m2", wingType = "ancient_shard", mutation = "celestial", stars = 2 },
	{ kind = "wing", id = "m3", wingType = "ancient_magma", mutation = "charged", stars = 0 },
	{ kind = "wing", id = "m4", wingType = "crystal_wings", mutation = "shiny", stars = 1 },
	{ kind = "aura", id = "a1", auraType = "solar_aura" },
	{ kind = "aura", id = "a2", auraType = "galaxy_aura" },
}
local THEIRS = {
	{ kind = "wing", id = "t1", wingType = "phoenix", mutation = "corrupted", stars = 3 },
	{ kind = "wing", id = "t2", wingType = "diamond", mutation = "normal", stars = 0 },
	{ kind = "wing", id = "t3", wingType = "ancient_magma", mutation = "corrupted", stars = 3 },
	{ kind = "wing", id = "t4", wingType = "inferno", mutation = "normal", stars = 1 },
	{ kind = "wing", id = "t5", wingType = "starter", mutation = "shiny", stars = 0 },
	{ kind = "aura", id = "u1", auraType = "venom_aura" },
}
local WORDS = {
	Mine = { { "Mechanical", "Corrupted" }, { "Anc", "Celestial" }, { "Anc", "Charged" }, { "Crystal", "Shiny" }, { "Solar Aura" }, { "Galaxy Aura" } },
	Theirs = { { "Phoenix", "Corrupted" }, { "Diamond" }, { "Anc", "Corrupted" }, { "Inferno" }, { "Starter", "Shiny" }, { "Venom Aura" } },
}

local function owner()
	local profile = Profile.new()
	profile.unlocked.volcanic = true -- all these wings count in full (else see wing_limit_ui)
	for _, item in MINE do
		if item.kind == "wing" then
			table.insert(profile.wings, { id = item.id, wingType = item.wingType, mutation = item.mutation, stars = item.stars })
		else
			table.insert(profile.auras, { id = item.id, auraType = item.auraType })
		end
	end
	table.insert(profile.wings, { id = "neb", wingType = "nebula", mutation = "normal", stars = 0 })
	return profile
end

local function start(screen)
	local sounds = {}
	local w = Client.new({ width = screen[2], height = screen[3], touch = screen[4], stubs = {
		Sounds = { play = function(name)
			table.insert(sounds, name)
		end },
	} })
	w.sounds = sounds
	w.load("Ui").setUiSize(screen[5] or 1)
	w.load("State").start()
	w.load("TradeUi").start()
	w.fire("Profile", owner())
	return w
end

local function snap(changes)
	local s = {
		phase = "open", partnerName = LONG, partnerUserId = 7, incoming = true, mine = {}, theirs = {}, revision = 4,
		myReady = false, theirReady = false, myConfirmed = false, theirConfirmed = false,
	}
	for key, value in changes or {} do
		s[key] = value
	end
	return s
end

-- endsIn: the seconds that a request or the countdown has left
local function tell(w, changes)
	local s = snap(changes)
	local at = if s.endsIn then 1000 + w.now + s.endsIn else nil
	s.requestEndsAt = if s.phase == "requested" then at else nil
	s.countdownEndsAt = if s.phase == "countdown" then at else nil
	w.fire("TradeState", s)
end

local function under(gui, name)
	for _, child in gui:GetDescendants() do
		if child.Name == name then
			return child
		end
	end
	return nil
end

local function frame(w)
	return w.find("Window_Trade", "Root", "Window")
end
local function part(w, ...)
	local node = frame(w):FindFirstChild("Body")
	for _, name in { ... } do
		node = node and under(node, name)
	end
	return node
end
local function band(w)
	return part(w, "BandText").Text
end
-- the lower colour of the band's plate, as in UiTheme
local function bandIs(w, color)
	local UiTheme = require("../src/shared/UiTheme")
	local c = part(w, "Band"):FindFirstChild("Lip").BackgroundColor3
	local want = (UiTheme.plates :: any)[color].lip
	return math.abs(c.R * 255 - want[1]) < 1 and math.abs(c.G * 255 - want[2]) < 1 and math.abs(c.B * 255 - want[3]) < 1
end
local function live(button)
	return button:GetAttribute("UiEnabled")
end
local function press(w, name)
	part(w, name).Activated:Fire()
end
local function posted(w)
	local list = {}
	for _, one in w.posted do
		if one[1] == "Trade" then
			local words = {}
			for i = 2, #one do
				table.insert(words, tostring(one[i]))
			end
			table.insert(list, table.concat(words, " "))
		end
	end
	table.clear(w.posted)
	return table.concat(list, "; ")
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local function inside(box, room, slack)
	return box.x >= room.x - slack and box.y >= room.y - slack and box.x + box.w <= room.x + room.w + slack and box.y + box.h <= room.y + room.h + slack
end

-- Whatever is seen in `root` can be read and touched and stays in `room`.
local function check(t, w, root, room)
	local Ui = w.load("Ui")
	local view = Ui.view()
	local least = if view.kind == "phone" then 16 else 18
	local wrong = {}
	local function seen(gui)
		while gui and gui ~= root do
			if gui.Visible == false then
				return false
			end
			gui = gui.Parent
		end
		return true
	end
	for _, gui in root:GetDescendants() do
		if gui.ClassName == "TextLabel" and gui.Text ~= "" and seen(gui) then
			local size = Ui.sizeOf(gui)
			local font = if gui:FindFirstChildOfClass("UIPadding") then "display" else "body"
			local need = Ui.textBounds(gui.Text, font, gui.TextSize, if gui.TextWrapped then size.X else nil)
			if gui.TextSize < least then
				table.insert(wrong, `"{gui.Text}" is {gui.TextSize} high`)
			elseif gui.Name ~= "Partner" and (need.X > size.X + 1 or need.Y > size.Y + 1) then -- a name may be cut off
				table.insert(wrong, `"{gui.Text}" needs {need.X}x{need.Y}, has {size.X}x{size.Y}`)
			end
			local face = gui.Parent
			while face ~= root and face.Name ~= "Face" and face.Name ~= "Cover" do
				face = face.Parent
			end
			if not inside(w.box(gui), w.box(face), 1.5) then
				table.insert(wrong, `"{gui.Text}" goes over the edge of its plate`)
			end
		elseif gui.ClassName == "TextButton" and gui.Active ~= false and seen(gui) then
			local size = Ui.sizeOf(gui)
			if size.X < 47.9 or size.Y < 47.9 then
				table.insert(wrong, `{gui.Name} is {size.X}x{size.Y}`)
			end
			if not gui:FindFirstAncestorOfClass("ScrollingFrame") and gui.Name ~= "Close" and not inside(w.box(gui), room, 0.5) then
				table.insert(wrong, `{gui.Name} is outside`)
			end
		end
	end
	t.expect(table.concat(wrong, "; ")).toBe("")
	clean(t, w)
end

return function(t)
	Catalog.constants.aurasTradeable = true -- as they may be again; how it is without: at the end
	t.describe("Trade request", function()
		for _, screen in SCREENS do
			for _, flying in { false, true } do
				t.it(`{screen[1]}{if flying then ", flying" else ""}: in its place, with buttons to hit`, function()
					local w = start(screen)
					local Ui = w.load("Ui")
					Ui.setState({ flying = flying, bar = flying })
					for _, incoming in { true, false } do
						tell(w, { phase = "requested", incoming = incoming, endsIn = 30 })
						w.heartbeat:Fire(0.1)
						local toast = w.find("TradeRequest", "Root", "Toast")
						local at, s, box = Ui.box("request"), Ui.view().scale, w.box(toast)
						t.expect(math.abs(box.x - at.x * s) < 1 and math.abs(box.w - at.w * s) < 1 and math.abs(box.h - at.h * s) < 1).toBe(true)
						for _, name in if incoming then { "Accept", "No" } else { "Cancel" } do
							t.expect(under(toast, name) ~= nil).toBe(true)
						end
						t.expect(under(toast, "Accept") ~= nil).toBe(incoming)
						local line, button = w.box(under(toast, "About")), w.box(under(toast, if incoming then "Accept" else "Cancel"))
						t.expect(line.y + line.h <= button.y).toBe(true)
						t.expect(button.y + button.h <= w.box(under(toast, "Time")).y).toBe(true)
						check(t, w, toast, box)
					end
				end)
			end
		end
		t.it("answers, runs out and goes", function()
			local w = start(DESKTOP)
			local root = w.find("TradeRequest", "Root")
			t.expect(root.Visible).toBe(false) -- the goal line looks at it
			tell(w, { phase = "requested", endsIn = 30 })
			t.expect(root.Visible).toBe(true)
			t.expect(under(root, "Partner").Text).toBe(LONG)
			w.advance(15)
			w.heartbeat:Fire(0.1)
			t.expect(under(under(root, "Time"), "Fill").Size.X.Scale).toBeCloseTo(0.5)
			under(root, "Accept").Activated:Fire()
			under(root, "No").Activated:Fire()
			t.expect(posted(w)).toBe("answer true; answer false")
			tell(w, { phase = "requested", incoming = false, endsIn = 30 })
			under(root, "Cancel").Activated:Fire()
			t.expect(posted(w)).toBe("cancel")
			tell(w, { phase = "cancelled", reason = "No." })
			t.expect(root.Visible).toBe(false)
			t.expect(posted(w)).toBe("")
			clean(t, w)
		end)
	end)

	t.describe("Trade window", function()
		local STATES = {
			empty = {},
			full = { mine = MINE, theirs = THEIRS },
			countdown = { phase = "countdown", mine = MINE, theirs = THEIRS, myReady = true, theirReady = true, endsIn = 5 },
			confirm = { phase = "confirm", mine = MINE, theirs = THEIRS, myReady = true, theirReady = true, theirConfirmed = true },
			waiting = { phase = "confirm", mine = MINE, theirs = {}, myReady = true, theirReady = true, myConfirmed = true },
		}
		for _, screen in SCREENS do
			for name, state in STATES do
				t.it(`{screen[1]}, {name}: nothing is cut off, too small or outside`, function()
					local w = start(screen)
					tell(w, state)
					t.expect(w.find("Window_Trade").Enabled).toBe(true)
					check(t, w, frame(w), w.box(frame(w)))
				end)
			end
			t.it(`{screen[1]}: name, picture, change, stars and Coins of all 12 things`, function()
				local w = start(screen)
				tell(w, STATES.full)
				for side, words in WORDS do
					local before = {}
					for i, texts in words do
						local cell = part(w, side, "Cell" .. i)
						local box = w.box(cell)
						t.expect(string.find(under(cell, "ItemName").Text, texts[1], 1, true)).toBe(1)
						local mutation = under(cell, "Mutation")
						t.expect(if mutation then mutation.Text else nil).toBe(texts[2])
						t.expect(string.sub(under(cell, "Coins").Text, 1, 1)).toBe("x")
						local item = (if side == "Mine" then MINE else THEIRS)[i]
						local stars = 0
						for _, gui in cell:GetDescendants() do
							stars += if gui.Name == "Star" then 1 else 0
						end
						local count = under(cell, "Stars") -- on a phone one star and how many
						if count then
							t.expect(stars).toBe(1)
							stars = tonumber(count.Text)
							local left, right = w.box(count), w.box(under(cell, "Coins"))
							t.expect(left.x + left.w <= right.x + right.w - w.load("Ui").textBounds(under(cell, "Coins").Text, "body", 16).X * w.load("Ui").view().scale).toBe(true)
						end
						t.expect(stars).toBe(item.stars or 0)
						local picture = under(cell, "Picture")
						t.expect(under(picture, if item.kind == "wing" then "Model" else "Icon") ~= nil).toBe(true)
						local at = w.box(picture)
						t.expect(at.h >= 26 * w.load("Ui").view().scale and inside(at, box, 0.5)).toBe(true)
						t.expect(at.y + at.h <= w.box(under(cell, "ItemName")).y + 3).toBe(true)
						t.expect(inside(box, w.box(part(w, side)), 0.5)).toBe(true)
						for _, other in before do
							t.expect(box.x >= other.x + other.w or box.y >= other.y + other.h).toBe(true)
						end
						table.insert(before, box)
					end
				end
				clean(t, w)
			end)
		end
		t.it("says that a friend's wings raise no rewards: in a line of its own, on a phone when there is something to get", function()
			local text = "A friend's wings don't raise chests and rewards."
			local w = start(DESKTOP)
			tell(w, {})
			t.expect(part(w, "Lent").Text).toBe(text)
			w = start(PHONE)
			tell(w, {})
			t.expect(band(w)).toBe("Choose")
			tell(w, { theirs = { THEIRS[2] } })
			t.expect(band(w)).toBe(text)
			check(t, w, frame(w), w.box(frame(w)))
		end)
		t.it("draws itself again for another kind of screen", function()
			local w = start(DESKTOP)
			tell(w, STATES.full)
			w.resize(640, 302)
			check(t, w, frame(w), w.box(frame(w)))
			t.expect(posted(w)).toBe("") -- and does not end the trade
		end)
		t.it("gives and takes back with a tap; theirs do nothing", function()
			local w = start(DESKTOP)
			tell(w, { mine = { MINE[1] }, theirs = { THEIRS[1] } })
			local list = part(w, "Yours", "Grid")
			local function tile(word)
				for _, one in list:GetDescendants() do
					if one.Name == "Item" and under(one, "ItemName").Text == word then
						return one
					end
				end
			end
			t.expect(under(tile("Mechanical"), "Cover") ~= nil).toBe(true)
			t.expect(under(tile("Crystal"), "Cover")).toBeNil()
			tile("Crystal").Activated:Fire()
			tile("Mechanical").Activated:Fire()
			t.expect(posted(w)).toBe("offer wing m4 true; offer wing m1 false")
			t.expect(under(tile("Nebula"), "Reason").Text).toBe("No trade")
			t.expect(under(tile("Starter"), "Reason").Text).toBe("Equipped")
			t.expect(tile("Nebula").Active).toBe(false)
			press(w, "Mine")
			part(w, "Mine", "Cell1").Activated:Fire()
			t.expect(posted(w)).toBe("offer wing m1 false")
			t.expect(part(w, "Theirs", "Cell1").Active).toBe(false)
			part(w, "Theirs", "Cell1").Activated:Fire()
			t.expect(posted(w)).toBe("")
			clean(t, w)
		end)
		t.it("cancels when the player closes it, not when the server ended it", function()
			local w = start(DESKTOP)
			tell(w, { theirs = THEIRS })
			under(frame(w), "Close").Activated:Fire()
			t.expect(posted(w)).toBe("cancel")
			tell(w, { phase = "cancelled", reason = "You cancelled the trade." })
			tell(w, {})
			t.expect(w.find("Window_Trade").Enabled).toBe(true)
			tell(w, { phase = "done", reason = "Trade complete." })
			t.expect(w.find("Window_Trade").Enabled).toBe(false)
			t.expect(posted(w)).toBe("")
			t.expect(table.find(w.sounds, "purchase_success") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("stays closed when a state was still on its way", function()
			local w = start(DESKTOP)
			tell(w, { theirs = THEIRS })
			under(frame(w), "Close").Activated:Fire()
			local Ui = w.load("Ui")
			local other = Ui.window("Other", { title = "Other" })
			other.open()
			tell(w, { theirs = {} })
			tell(w, { phase = "countdown", theirs = THEIRS, myReady = true, theirReady = true, endsIn = 5 })
			t.expect(w.find("Window_Trade").Enabled).toBe(false)
			t.expect(other.isOpen()).toBe(true)
			t.expect(posted(w)).toBe("cancel")
			tell(w, { phase = "cancelled", reason = "You cancelled the trade." })
			t.expect(other.isOpen()).toBe(true)
			tell(w, { phase = "requested" })
			tell(w, {})
			t.expect(w.find("Window_Trade").Enabled).toBe(true)
			-- also when the end of the last trade never came
			under(frame(w), "Close").Activated:Fire()
			tell(w, { phase = "requested" })
			tell(w, {})
			t.expect(w.find("Window_Trade").Enabled).toBe(true)
			clean(t, w)
		end)
	end)

	t.describe("From Ready to Confirm", function()
		for _, screen in { DESKTOP, PHONE } do
			t.it(screen[1], function()
				local w = start(screen)
				tell(w)
				t.expect(band(w)).toBe("Choose")
				t.expect(live(part(w, "Main"))).toBe(false)
				press(w, "Main")
				t.expect(posted(w)).toBe("")
				local offers = { mine = { MINE[1] }, theirs = { THEIRS[1] } }
				tell(w, offers)
				press(w, "Main")
				press(w, "Main") -- waits for the answer
				t.expect(posted(w)).toBe("ready true 4")
				offers.myReady = true
				tell(w, offers)
				t.expect(band(w)).toBe("You are ready. Waiting")
				t.expect(live(part(w, "Main"))).toBe(false)
				press(w, "Back")
				t.expect(posted(w)).toBe("ready false")
				w.advance(1.1)
				offers.theirReady, offers.phase, offers.endsIn = true, "countdown", 5
				tell(w, offers)
				t.expect(band(w)).toBe("Both ready: check again")
				t.expect(part(w, "Main").Text).toBe("Wait 5")
				press(w, "Main")
				w.advance(3.5)
				w.heartbeat:Fire(0.1)
				t.expect(part(w, "Main").Text).toBe("Wait 2")
				t.expect(posted(w)).toBe("")
				offers.phase = "confirm"
				tell(w, offers)
				t.expect(part(w, "Main").Text).toBe("Confirm")
				press(w, "Main")
				press(w, "Main")
				t.expect(posted(w)).toBe("confirm 4")
				offers.myConfirmed = true
				tell(w, offers)
				t.expect(band(w)).toBe("Waiting for their yes")
				t.expect(live(part(w, "Main"))).toBe(false)
				offers.phase = "saving"
				tell(w, offers)
				t.expect(live(part(w, "Main")) or live(part(w, "Back"))).toBe(false)
				clean(t, w)
			end)
		end
		t.it("can be pressed again when the server did not answer", function()
			local w = start(DESKTOP)
			tell(w, { theirs = { THEIRS[1] } })
			press(w, "Main")
			w.advance(1.1)
			press(w, "Main")
			t.expect(posted(w)).toBe("ready true 4; ready true 4")
		end)
	end)

	t.describe("A changed offer", function()
		local better, worse = THEIRS[1], table.clone(THEIRS[1])
		worse.mutation, worse.stars = "normal", 0
		local fewer, plain = table.clone(better), table.clone(better)
		fewer.stars, plain.mutation = 2, "normal"
		local alike = table.clone(worse)
		alike.id = "t9"
		local aura = { kind = "aura", id = "u9", auraType = THEIRS[6].auraType }
		-- what was, what comes, the cell that is framed, what came between the two
		local CASES = {
			{ "taken away after my Ready", { theirs = { better, THEIRS[2] }, myReady = true }, { theirs = { THEIRS[2] } } },
			{ "swapped in one step", { theirs = { better }, myReady = true }, { theirs = { THEIRS[5] } }, 1 },
			{ "the same id, but worth less", { theirs = { THEIRS[2], better }, myReady = true }, { theirs = { THEIRS[2], worse } }, 2 },
			{ "the same id, one star less", { theirs = { better }, myReady = true }, { theirs = { fewer } }, 1 },
			{ "the same id, another mutation", { theirs = { better }, myReady = true }, { theirs = { plain } }, 1 },
			{ "a worse one put beside it first, then the good one taken away", { theirs = { better } }, { theirs = { alike } }, 1, { theirs = { better, alike } } },
			{ "a worse one that lay beside it before my Ready is left", { theirs = { alike, THEIRS[2], better }, myReady = true }, { theirs = { alike, THEIRS[2] } }, 1 },
			{ "the same with auras", { theirs = { THEIRS[2], aura, THEIRS[6] }, myReady = true }, { theirs = { THEIRS[2], aura } }, 2 },
			{ "one of three swapped before I was ever ready", { theirs = { better, THEIRS[2], THEIRS[3] }, theirReady = true }, { theirs = { better, THEIRS[2], THEIRS[5] } }, 3 },
			{ "one more after their Ready, before I was ever ready", { theirs = { better, THEIRS[2] }, theirReady = true }, { theirs = { better, THEIRS[2], THEIRS[5] } }, 3 },
			{ "in the countdown", { phase = "countdown", theirs = { better }, myReady = true, theirReady = true, endsIn = 5 }, { theirs = {} } },
			{ "while confirming, after my yes", { phase = "confirm", theirs = { better }, myReady = true, theirReady = true, myConfirmed = true }, { theirs = { worse } }, 1 },
			{ "together with a new countdown", { theirs = { better }, theirReady = true }, { phase = "countdown", theirs = { worse }, myReady = true, theirReady = true, endsIn = 5 }, 1 },
			{ "together with Confirm", { phase = "countdown", theirs = { better }, myReady = true, theirReady = true, endsIn = 5 }, { phase = "confirm", theirs = { worse }, myReady = true, theirReady = true }, 1 },
			{ "taken away before anybody is ready", { theirs = { better, THEIRS[2] } }, { theirs = { THEIRS[2] } } },
			{ "something added after my Ready", { theirs = { better }, myReady = true }, { theirs = { better, THEIRS[2] } }, 2 },
		}
		for _, screen in { DESKTOP, PHONE } do
			for _, case in CASES do
				t.it(`{screen[1]}: {case[1]}: red for a second, and nothing can be pressed`, function()
					local w = start(screen)
					case[2].mine, case[3].mine = { MINE[1] }, { MINE[1] }
					tell(w) -- a trade begins with nothing, then things come one after the other
					for n = 1, #case[2].theirs do
						tell(w, { mine = { MINE[1] }, theirs = table.move(case[2].theirs, 1, n, 1, {}) })
					end
					t.expect(band(w)).toBe(if screen == PHONE then "A friend's wings don't raise chests and rewards." else "Choose")
					if case[2].myReady then
						press(w, "Main")
						t.expect(posted(w)).toBe("ready true 4")
					end
					tell(w, case[2])
					if case[5] then
						case[5].mine = { MINE[1] }
						tell(w, case[5])
						t.expect(part(w, "Theirs", "New")).toBeNil() -- no alarm yet
					end
					t.expect(bandIs(w, "red")).toBe(false)
					w.advance(0.2)
					tell(w, case[3])
					t.expect(band(w)).toBe("They changed the offer!")
					t.expect(bandIs(w, "red")).toBe(true)
					t.expect(live(part(w, "Main"))).toBe(false)
					press(w, "Main")
					t.expect(posted(w)).toBe("")
					t.expect(part(w, "Offers").Visible).toBe(true)
					for i = 1, 6 do
						local cell = part(w, "Theirs", "Cell" .. i)
						local mark = under(cell, "New")
						t.expect(mark ~= nil).toBe(i == case[4])
						if mark then -- lies over no text of the cell
							for _, gui in mark:GetDescendants() do
								if gui:IsA("GuiObject") then
									local a = w.box(gui)
									for _, name in { "Coins", "ItemName", "Mutation" } do
										local text = under(cell, name)
										if text then
											local b = w.box(text)
											local wide = w.load("Ui").textBounds(text.Text, "body", text.TextSize).X * w.load("Ui").view().scale
											local left = if name == "Coins" then b.x + b.w - wide else b.x + (b.w - wide) / 2
											t.expect(a.x >= left + wide or a.x + a.w <= left or a.y >= b.y + b.h or a.y + a.h <= b.y).toBe(true)
										end
									end
								end
							end
							t.expect(mark.BackgroundTransparency).toBe(1)
						end
					end
					check(t, w, frame(w), w.box(frame(w)))
					w.advance(0.9)
					t.expect(bandIs(w, "red")).toBe(true)
					w.advance(0.2)
					t.expect(string.find(band(w), "They changed it", 1, true) ~= nil or #case[3].theirs == 0).toBe(true)
					clean(t, w)
				end)
			end
		end
		t.it("takes both Ready marks off, and the marks stay until Ready is pressed again", function()
			local w = start(DESKTOP)
			tell(w, { mine = { MINE[1] }, theirs = { better }, myReady = true, theirReady = true, phase = "countdown", endsIn = 5 })
			t.expect(under(part(w, "Mine", "Head"), "Tag") ~= nil and under(part(w, "Theirs", "Head"), "Tag") ~= nil).toBe(true)
			tell(w, { mine = { MINE[1] }, theirs = { worse } })
			t.expect(under(part(w, "Mine", "Head"), "Tag")).toBeNil()
			t.expect(under(part(w, "Theirs", "Head"), "Tag")).toBeNil()
			w.advance(5)
			t.expect(band(w)).toBe("They changed it: look again!")
			t.expect(part(w, "Theirs", "Cell1", "New") ~= nil).toBe(true)
			-- they swap on, now that nobody is ready
			tell(w, { mine = { MINE[1] }, theirs = { worse, THEIRS[5] } })
			t.expect(bandIs(w, "red")).toBe(true)
			w.advance(1.1)
			press(w, "Main")
			t.expect(posted(w)).toBe("ready true 4")
			t.expect(part(w, "Theirs", "Cell1", "New")).toBeNil()
			tell(w, { mine = { MINE[1] }, theirs = { worse, THEIRS[5] }, myReady = true })
			t.expect(band(w)).toBe("You are ready. Waiting")
			clean(t, w)
		end)
		t.it("frames what came since my last Ready, also when I had taken that back, and no more", function()
			local w = start(DESKTOP)
			local function framed()
				local out = {}
				for i = 1, 6 do
					if under(part(w, "Theirs", "Cell" .. i), "New") then
						table.insert(out, i)
					end
				end
				return out
			end
			tell(w)
			tell(w, { theirs = { better, THEIRS[2] } })
			press(w, "Main")
			tell(w, { theirs = { better, THEIRS[2] }, myReady = true })
			press(w, "Back")
			tell(w, { theirs = { better, THEIRS[2] } })
			tell(w, { theirs = { better, THEIRS[2], THEIRS[5] } })
			t.expect(framed()).toEqual({}) -- nobody is ready: no alarm
			tell(w, { theirs = { THEIRS[2], THEIRS[5] } })
			t.expect(framed()).toEqual({ 2 })
			tell(w, { theirs = { THEIRS[2], THEIRS[5], THEIRS[4] } }) -- on it goes: the first frame stays
			t.expect(framed()).toEqual({ 2, 3 })
			w.advance(1.1)
			press(w, "Main")
			tell(w, { theirs = { THEIRS[2], THEIRS[5], THEIRS[4] }, myReady = true })
			t.expect(framed()).toEqual({})
			tell(w, { theirs = { THEIRS[2], THEIRS[5] } }) -- all of these I had accepted
			t.expect(framed()).toEqual({})
			t.expect(bandIs(w, "red")).toBe(true)
			clean(t, w)
		end)
		t.it("that crosses my Ready on its way is seen as well", function()
			local w = start(DESKTOP)
			tell(w, { theirs = { better }, revision = 7 })
			press(w, "Main")
			t.expect(posted(w)).toBe("ready true 7")
			tell(w, { theirs = { worse }, revision = 8 }) -- the server refuses it with the new state
			t.expect(bandIs(w, "red")).toBe(true)
			press(w, "Main")
			t.expect(posted(w)).toBe("")
			w.advance(1.1)
			press(w, "Main")
			t.expect(posted(w)).toBe("ready true 8")
			tell(w, { theirs = { better }, revision = 9 })
			tell(w, { theirs = { better }, revision = 9, myReady = true, theirReady = true, phase = "countdown", endsIn = 5 })
			t.expect(bandIs(w, "red")).toBe(true)
			w.advance(1.1)
			t.expect(band(w)).toBe("They changed it: look again!")
			t.expect(part(w, "Theirs", "Cell1", "New") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("that is changed back before I see it frees the button, and is said", function()
			local w = start(DESKTOP)
			tell(w, { theirs = { better }, revision = 7 })
			press(w, "Main")
			tell(w, { theirs = { better }, revision = 9 })
			t.expect(live(part(w, "Main"))).toBe(true)
			tell(w, { theirs = { better }, revision = 9, myReady = true })
			tell(w, { theirs = { better }, revision = 11 })
			t.expect(band(w)).toBe("The offer changed!")
			t.expect(bandIs(w, "red")).toBe(true)
			clean(t, w)
		end)
		t.it("of my own takes Ready back too; adding things before that is no alarm", function()
			local w = start(DESKTOP)
			tell(w)
			tell(w, { mine = { MINE[1] } })
			tell(w, { mine = { MINE[1] }, theirs = { better } })
			tell(w, { mine = {}, theirs = { better } })
			t.expect(band(w)).toBe("Choose")
			tell(w, { theirs = { better }, theirReady = true })
			t.expect(band(w)).toBe("They are ready. Are you?")
			tell(w, { mine = { MINE[1] }, theirs = { better } })
			t.expect(band(w)).toBe("You changed the offer!")
			t.expect(bandIs(w, "red")).toBe(true)
			w.advance(1.1)
			t.expect(band(w)).toBe("Choose")
			clean(t, w)
		end)
		t.it("nor does my Ready go off without a word", function()
			local w = start(DESKTOP)
			tell(w, { theirs = { better }, myReady = true, theirReady = true, phase = "confirm" })
			tell(w, { theirs = { better } })
			t.expect(band(w)).toBe("They are not ready!")
			t.expect(bandIs(w, "red")).toBe(true)
			w.advance(1.1)
			tell(w, { theirs = { better }, myReady = true })
			press(w, "Back")
			tell(w, { theirs = { better } })
			t.expect(band(w)).toBe("Choose")
		end)
		t.it("before Confirm: that is for the offers shown then", function()
			local w = start(DESKTOP)
			local s = { phase = "confirm", theirs = { better }, myReady = true, theirReady = true, revision = 11 }
			tell(w, s)
			press(w, "Main")
			t.expect(posted(w)).toBe("confirm 11")
		end)
		t.it("says that one gets nothing back", function()
			local w = start(DESKTOP)
			tell(w, { mine = MINE, phase = "confirm", myReady = true, theirReady = true })
			t.expect(band(w)).toBe("You get nothing back!")
			t.expect(bandIs(w, "red")).toBe(true)
		end)
		t.it("keeps the offers in sight on a phone, also when Back turns into Add under the finger", function()
			local w = start(PHONE)
			tell(w, { theirs = { better }, myReady = true })
			tell(w, { theirs = { worse } })
			press(w, "Back")
			part(w, "Mine", "Cell1").Activated:Fire()
			t.expect(part(w, "Offers").Visible).toBe(true)
			t.expect(part(w, "Yours").Visible).toBe(false)
			t.expect(posted(w)).toBe("")
			w.advance(1.1)
			press(w, "Back")
			t.expect(part(w, "Yours").Visible).toBe(true)
			clean(t, w)
		end)
		t.it("does not carry over into the next trade", function()
			local w = start(DESKTOP)
			tell(w, { theirs = { better }, myReady = true })
			tell(w, { theirs = {} })
			tell(w, { phase = "cancelled" })
			tell(w, { phase = "requested" })
			tell(w, { theirs = { worse } })
			t.expect(band(w)).toBe("Choose")
			t.expect(part(w, "Theirs", "Cell1", "New")).toBeNil()
		end)
	end)

	t.describe("Your things on a phone", function()
		t.it("lie over the offers, never under a live Ready, and give way to a change", function()
			local w = start(PHONE)
			tell(w, { theirs = { THEIRS[1] } })
			t.expect(part(w, "Yours").Visible).toBe(false)
			press(w, "Back")
			t.expect(part(w, "Yours").Visible).toBe(true)
			t.expect(part(w, "Offers").Visible).toBe(false)
			t.expect(part(w, "Main").Text).toBe("Done")
			check(t, w, frame(w), w.box(frame(w)))
			t.expect(posted(w)).toBe("")
			press(w, "Main")
			press(w, "Main") -- a double tap is no Ready
			t.expect(part(w, "Offers").Visible).toBe(true)
			t.expect(posted(w)).toBe("")
			w.advance(0.5)
			t.expect(live(part(w, "Main"))).toBe(true)
			part(w, "Mine", "Cell1").Activated:Fire() -- an empty place
			t.expect(part(w, "Yours").Visible).toBe(true)
			tell(w, { theirs = {} })
			t.expect(part(w, "Offers").Visible).toBe(true)
			t.expect(part(w, "Yours").Visible).toBe(false)
			t.expect(live(part(w, "Main"))).toBe(false)
			w.advance(1.1)
			tell(w, { phase = "confirm", mine = { MINE[1] }, theirs = { THEIRS[1] }, myReady = true, theirReady = true })
			part(w, "Mine", "Cell2").Activated:Fire() -- not while both look at the offers
			t.expect(part(w, "Yours").Visible).toBe(false)
			clean(t, w)
		end)
	end)

	Catalog.constants.aurasTradeable = false
	t.describe("Auras that can't be traded", function()
		local STAY = "Auras can't be traded"
		local function names(w)
			local list = {}
			for _, one in part(w, "Yours", "Grid"):GetDescendants() do
				if one.Name == "Item" then
					table.insert(list, under(one, "ItemName").Text)
				end
			end
			return list
		end
		for _, screen in SCREENS do
			t.it(`{screen[1]}: are not in the list, which says so`, function()
				local w = start(screen)
				tell(w, {})
				local phone = w.load("Ui").view().kind == "phone"
				if phone then
					t.expect(band(w)).toBe("Choose")
					press(w, "Back")
					t.expect(band(w)).toBe(STAY)
				else
					t.expect(part(w, "AurasStay").Text).toBe(STAY)
					local line, list = w.box(part(w, "AurasStay")), w.box(part(w, "Yours", "Grid"))
					t.expect(line.y + line.h <= list.y + 0.5).toBe(true)
				end
				local list = names(w)
				t.expect(#list > 0).toBe(true)
				for _, name in list do
					t.expect(string.find(name, "Aura", 1, true)).toBeNil()
				end
				check(t, w, frame(w), w.box(frame(w)))
			end)
		end
		t.it("are not spoken of to who has none", function()
			for _, screen in { PHONE, DESKTOP } do
				local w = start(screen)
				local profile = owner()
				profile.auras = {}
				w.fire("Profile", profile)
				tell(w, {})
				t.expect(part(w, "AurasStay")).toBeNil()
				if screen == PHONE then
					press(w, "Back")
					t.expect(band(w)).toBe("Choose")
				end
				clean(t, w)
			end
		end)
	end)
end

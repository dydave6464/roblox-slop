-- The window of the ascension gate, the moment itself, and the look of the badge over a name.
local Ascension = require("../src/shared/Ascension")
local Bonus = require("../src/shared/Bonus")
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
	{ "1280x720 at 90 %", 1280, 662, false, 0.9 },
	{ "1024x768 touch at 90 %", 1024, 710, true, 0.9 },
}
local DESKTOP, PHONE = SCREENS[1], SCREENS[4]
local LAST = Ascension.planet()
local BOSS = Catalog.planets[LAST].boss
local LONG = "Coins, also the ones that were bought"

-- the rules, with a longer name for the Coins: the window finds them by their id
local RULES = table.clone(Ascension)
function RULES.lists(profile)
	local lists = Ascension.lists(profile)
	for _, one in lists.goes do
		if one.id == "coins" then
			one.name = LONG
		end
	end
	return lists
end

-- Somebody with everything that a list can name, who may ascend.
local function rich(done)
	local p = Profile.new()
	p.ascension = done or 0
	p.coins, p.earned = Ascension.price(p.ascension) * 1.5, 5e33
	p.pile.coins = 4.2e28
	p.minerals, p.energy = { quartz = 120 }, { small = 7 }
	p.pickaxe = Catalog.pickaxeOrder[#Catalog.pickaxeOrder]
	p.upgrades = { backpack = 9, blast = 8 }
	for id in Catalog.planets do
		p.unlocked[id] = true
	end
	p.defeatedSince[BOSS] = 2
	p.wings = { { id = "w1", wingType = "diamond", mutation = "normal", stars = 1 } }
	p.auras = { { id = "a1", auraType = "solar_aura" } }
	p.quests.progress = { d_ring = 1 }
	p.auraPoints, p.fragments, p.materials = 340, { ancient_shard = 4 }, { titan_ember = 2 }
	return p
end

local function start(screen, profile, rules)
	local sounds, notes = {}, {}
	local w = Client.new({ width = screen[2], height = screen[3], touch = screen[4], stubs = {
		Sounds = { play = function(name)
			table.insert(sounds, name)
		end },
	} })
	local shared = w.remoteFolder.Parent:FindFirstChild("Shared")
	for name, module in { Ascension = rules or RULES, Bonus = Bonus } do
		w.newInstance("ModuleScript", name, shared).props.module = module
	end
	w.sounds, w.notes = sounds, notes
	local Ui = w.load("Ui")
	Ui.setUiSize(screen[5] or 1)
	Ui.notify = function(text)
		table.insert(notes, text)
	end
	function w.answer(_name, count)
		return { ascension = count }
	end
	w.load("State").start()
	w.load("AscensionUi").start()
	w.fire("Profile", profile or rich())
	return w
end

local function under(gui, name)
	for _, child in gui and gui:GetDescendants() or {} do
		if child.Name == name then
			return child
		end
	end
	return nil
end
local function frame(w)
	return w.find("Window_Ascension", "Root", "Window")
end
local function part(w, ...)
	local node = frame(w)
	for _, name in { ... } do
		node = under(node, name)
	end
	return node
end
local function isOpen(w)
	local gui = w.find("Window_Ascension")
	return gui ~= nil and gui.Enabled
end
local function words(gui)
	local out = {}
	for _, child in gui and gui:GetDescendants() or {} do
		if child.ClassName == "TextLabel" and child.Text ~= "" then
			table.insert(out, child.Text)
		end
	end
	return table.concat(out, " | ")
end
local function has(t, text, wanted)
	t.expect(if string.find(text, wanted, 1, true) then wanted else `no "{wanted}" in: {text}`).toBe(wanted)
end
local function live(button)
	return button:GetAttribute("UiEnabled")
end
local function press(w, name)
	part(w, name).Activated:Fire()
end
local function later(w, seconds)
	w.advance(seconds)
	w.heartbeat:Fire(seconds)
end
local function open(w)
	w.prompt("AscensionGate")
end
-- to the second question, with its button ready
local function ask(w)
	open(w)
	press(w, "Ascend")
	later(w, 2.1)
end
local function moment(w)
	local root = w.find("Ascended", "Root")
	return root and root:FindFirstChild("Moment")
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local function inside(box, room, slack)
	return box.x >= room.x - slack and box.y >= room.y - slack and box.x + box.w <= room.x + room.w + slack and box.y + box.h <= room.y + room.h + slack
end

-- Whatever is seen in `root` can be read and touched and stays in `room`; what scrolls stays in it sideways.
local function check(t, w, root, room)
	local Ui = w.load("Ui")
	local least = if Ui.view().kind == "phone" then 16 else 18
	local wrong = {}
	for _, gui in root:GetDescendants() do
		local list = gui:FindFirstAncestorOfClass("ScrollingFrame")
		if gui.ClassName == "TextLabel" and gui.Text ~= "" then
			local size = Ui.sizeOf(gui)
			local font = if gui:FindFirstChildOfClass("UIPadding") then "display" else "body"
			local text = string.gsub(gui.Text, "\u{B7}", ".") -- one sign of two bytes, which the fake counts
			local need = Ui.textBounds(text, font, gui.TextSize, if gui.TextWrapped then size.X else nil)
			if gui.TextSize < least then
				table.insert(wrong, `"{gui.Text}" is {gui.TextSize} high`)
			elseif need.X > size.X + 1 or need.Y > size.Y + 1 then
				table.insert(wrong, `"{gui.Text}" needs {need.X}x{need.Y}, has {size.X}x{size.Y}`)
			end
			local face = gui.Parent
			while face ~= root and face.Name ~= "Face" do
				face = face.Parent
			end
			if not list and not inside(w.box(gui), w.box(face), 1.5) then
				table.insert(wrong, `"{gui.Text}" goes over the edge of its plate`)
			end
		elseif gui.ClassName == "TextButton" then
			local size = Ui.sizeOf(gui)
			if size.X < 47.9 or size.Y < 47.9 then
				table.insert(wrong, `{gui.Name} is {size.X}x{size.Y}`)
			end
			if gui.Name ~= "Close" and not inside(w.box(gui), room, 0.5) then
				table.insert(wrong, `{gui.Name} is outside`)
			end
		end
		if list and gui.ClassName ~= "UIListLayout" and w.box(gui).w > 0 then
			local mine, its = w.box(gui), w.box(list)
			if mine.x < its.x - 0.5 or mine.x + mine.w > its.x + its.w + 0.5 then
				table.insert(wrong, `{gui.Name} "{gui.Text}" is wider than its list`)
			end
			local canvas = list.CanvasSize.Y.Offset * Ui.view().scale
			if mine.y + mine.h > its.y + math.max(canvas, its.h) + 0.5 then
				table.insert(wrong, `{gui.Name} "{gui.Text}" lies below the end of its list`)
			end
		end
	end
	t.expect(table.concat(wrong, "; ")).toBe("")
	clean(t, w)
end

-- None of the parts of `parent` with these names lies on another one.
local function apart(t, w, names)
	local boxes = {}
	for _, name in names do
		local gui = part(w, name)
		if gui then
			table.insert(boxes, { name = name, box = w.box(gui) })
		end
	end
	t.expect(#boxes >= 3).toBe(true)
	for i, a in boxes do
		for k = i + 1, #boxes do
			local p, q = a.box, boxes[k].box
			local over = math.min(p.x + p.w, q.x + q.w) - math.max(p.x, q.x) > 0.5 and math.min(p.y + p.h, q.y + q.h) - math.max(p.y, q.y) > 0.5
			t.expect(if over then `{a.name} on {boxes[k].name}` else "apart").toBe("apart")
		end
	end
end

return function(t)
	t.describe("Ascension window", function()
		for _, screen in SCREENS do
			for name, make in {
				poor = function()
					return Profile.new()
				end,
				["nearly there"] = function()
					local p = rich(4)
					p.coins /= 3
					p.defeatedSince = {}
					return p
				end,
				ready = rich,
				["ready for the fifth"] = function()
					return rich(4)
				end,
				["far on"] = function()
					return rich(118)
				end,
			} do
				t.it(`{screen[1]}, {name}: nothing is cut off, too small or outside`, function()
					local w = start(screen, make())
					open(w)
					t.expect(isOpen(w)).toBe(true)
					local room = w.box(part(w, "Body"))
					check(t, w, frame(w), room)
					apart(t, w, { "Lose", "Keep", "Get", "Need_planet", "Need_guardian", "Need_coins", "Ascend", "Hint" })
					local button = part(w, "Ascend")
					if button and live(button) then
						press(w, "Ascend")
						t.expect(part(w, "Yes") ~= nil).toBe(true)
						check(t, w, frame(w), room)
						apart(t, w, { "Title2", "Bought", "LoseAll", "GetAll", "Yes", "GoBack" })
						later(w, 2.1)
						check(t, w, frame(w), room)
					end
				end)
			end
			t.it(`{screen[1]}: the moment stays on the screen`, function()
				local w = start(screen, rich(4))
				function w.answer()
					return { ascension = 5, trail = "halo" }
				end
				ask(w)
				press(w, "Yes")
				local holder = moment(w)
				local size = w.size
				for _, gui in holder:GetDescendants() do
					if gui.ClassName == "TextLabel" then
						t.expect(if inside(w.box(gui), { x = 0, y = -58, w = size.X, h = size.Y + 58 }, 0.5) then "" else gui.Text).toBe("")
					end
				end
				check(t, w, holder, w.box(holder))
			end)
		end

		t.it("says all that the rules say: what goes, stays and comes", function()
			for _, screen in { DESKTOP, PHONE } do
				for _, done in { 0, 4 } do
					local profile = rich(done)
					local w = start(screen, profile)
					open(w)
					local lists = RULES.lists(profile)
					for column, list in { Lose = lists.goes, Keep = lists.stays, Get = lists.comes } do
						local said = words(part(w, column))
						for _, one in list do
							has(t, said, one.name)
							has(t, said, one.text)
						end
					end
					has(t, words(part(w, "Get")), tostring(done + 1))
				end
			end
		end)
		t.it("makes the bought Coins stand out, first in view and again in the question", function()
			for _, screen in SCREENS do
				local w = start(screen)
				open(w)
				local list, line = part(w, "Lose", "List"), part(w, "Lose", "Bought")
				has(t, words(line), LONG)
				t.expect(inside(w.box(line), w.box(list), 0.5)).toBe(true) -- without scrolling
				press(w, "Ascend")
				has(t, words(part(w, "Bought")), LONG)
				has(t, words(part(w, "Bought")), "7.5No")
			end
		end)
		t.it("shows without scrolling that the planets go", function()
			for _, screen in SCREENS do
				local w = start(screen, nil, Ascension) -- with the names as they are
				open(w)
				local list, seen = part(w, "Lose", "List"), false
				for _, gui in list:GetDescendants() do
					seen = seen or (gui.ClassName == "TextLabel" and gui.Text == "Planets, to unlock again" and inside(w.box(gui), w.box(list), 0.5))
				end
				t.expect(if seen then "seen" else screen[1]).toBe("seen")
			end
		end)
		t.it("shows the lasting Coins without scrolling", function()
			for _, screen in SCREENS do
				local w = start(screen)
				open(w)
				local list = part(w, "Get", "List")
				local seen = false
				for _, gui in list:GetDescendants() do
					seen = seen or (gui.ClassName == "TextLabel" and string.find(gui.Text, "+50 %", 1, true) ~= nil and inside(w.box(gui), w.box(list), 0.5))
				end
				t.expect(seen).toBe(true)
			end
		end)
		t.it("says what happens to things bought for Robux", function()
			local name = Ascension.lists(rich()).goes[1].name -- the rules as they are
			t.expect(name).toBe("Coins, also bought ones")
			local w = start(DESKTOP)
			open(w)
			has(t, words(part(w, "Keep")), "Passes and Nebula Wings")
			t.expect(string.find(words(frame(w)), "Everything", 1, true)).toBeNil()
		end)
		t.it("names the loss, the gain and that nothing brings it back in the question", function()
			local profile = rich()
			local w = start(PHONE, profile)
			open(w)
			press(w, "Ascend")
			local lists = RULES.lists(profile)
			for _, one in lists.goes do
				has(t, words(part(w, "Body")), one.name)
			end
			for _, one in lists.comes do
				has(t, words(part(w, "GetAll")), one.name)
				has(t, words(part(w, "GetAll")), one.text)
			end
			has(t, words(part(w, "Body")), "undo")
		end)
		t.it("ticks what is done and shows how far the rest is", function()
			for _, screen in { DESKTOP, PHONE } do
				local profile = rich()
				profile.coins = Ascension.price(0) / 4
				local w = start(screen, profile)
				open(w)
				for _, need in RULES.needs(profile).list do
					local chip = part(w, "Need_" .. need.id)
					has(t, words(chip), need.text)
					t.expect(under(chip, "Done") ~= nil).toBe(need.done)
				end
				t.expect(under(part(w, "Need_coins"), "Fill").Size.X.Scale).toBeCloseTo(0.25)
				has(t, words(frame(w)), "2 of 3")
				local button = part(w, "Ascend")
				t.expect(button == nil or not live(button)).toBe(true)
				if button then
					press(w, "Ascend")
				end
				t.expect(part(w, "Yes")).toBeNil()
				t.expect(#w.invoked).toBe(0)
				-- the last thing arrives while the window is open
				w.fire("Profile", rich())
				t.expect(live(part(w, "Ascend"))).toBe(true)
			end
		end)
		t.it("asks a second time; the button waits two seconds and is at another place", function()
			for _, screen in { DESKTOP, PHONE } do
				local w = start(screen)
				open(w)
				local first = w.box(part(w, "Ascend"))
				press(w, "Ascend")
				t.expect(#w.invoked).toBe(0)
				local yes = w.box(part(w, "Yes"))
				t.expect(yes.x + yes.w <= first.x or yes.x >= first.x + first.w).toBe(true)
				press(w, "Yes")
				later(w, 1.8)
				press(w, "Yes")
				t.expect(live(part(w, "Yes"))).toBe(false)
				t.expect(#w.invoked).toBe(0)
				later(w, 0.3)
				t.expect(live(part(w, "Yes"))).toBe(true)
				press(w, "Yes")
				t.expect(w.invoked).toEqual({ { "Ascend", 1 } })
				clean(t, w)
			end
		end)
		t.it("goes back, but not with the second half of a double tap", function()
			local w = start(DESKTOP)
			open(w)
			press(w, "Ascend")
			press(w, "GoBack")
			t.expect(part(w, "Yes") ~= nil).toBe(true)
			later(w, 1)
			press(w, "GoBack")
			t.expect(part(w, "Yes")).toBeNil()
			t.expect(live(part(w, "Ascend"))).toBe(true)
			-- and the wait begins again
			press(w, "Ascend")
			later(w, 1.5)
			press(w, "Yes")
			t.expect(#w.invoked).toBe(0)
		end)
		t.it("sends once, however often it is pressed and whatever comes meanwhile", function()
			local w = start(DESKTOP)
			function w.answer(_name, count)
				w.wait(1)
				return { ascension = count }
			end
			ask(w)
			local yes = part(w, "Yes")
			for _ = 1, 3 do
				w.spawn(function()
					yes.Activated:Fire()
				end)
			end
			later(w, 0.2)
			w.fire("Profile", rich(1)) -- the new profile is here before the answer
			has(t, words(part(w, "Body")), "Ascend to 1?") -- not already the next one
			for _, name in { "Yes", "GoBack" } do
				w.spawn(function()
					press(w, name)
				end)
			end
			w.load("Ui").closeAll()
			open(w) -- closed and opened again: nothing new until the answer
			later(w, 0.2)
			t.expect(#w.invoked).toBe(1)
			t.expect(isOpen(w)).toBe(false)
			later(w, 1)
			t.expect(moment(w) ~= nil).toBe(true)
			t.expect(#w.invoked).toBe(1)
			clean(t, w)
		end)
		t.it("keeps the question and its wait when only an amount changes", function()
			local w = start(DESKTOP)
			open(w)
			press(w, "Ascend")
			later(w, 1.5)
			local more = rich()
			more.coins *= 2
			w.fire("Profile", more)
			has(t, words(part(w, "Bought")), "15No")
			later(w, 0.6)
			press(w, "Yes")
			t.expect(#w.invoked).toBe(1)
		end)
		t.it("falls back to the lists when something is missing again, or another one happened", function()
			for _, new in { Profile.new(), rich(1) } do
				local w = start(DESKTOP)
				ask(w)
				w.fire("Profile", new)
				t.expect(part(w, "Yes")).toBeNil()
				t.expect(part(w, "Lose") ~= nil).toBe(true)
				t.expect(#w.invoked).toBe(0)
			end
		end)
		t.it("keeps the place in a list when an amount changes", function()
			local roblox = require("@lune/roblox")
			local w = start(PHONE)
			open(w)
			part(w, "Keep", "List").CanvasPosition = roblox.Vector2.new(0, 40)
			local more = rich()
			more.auraPoints = 900
			w.fire("Profile", more)
			has(t, words(part(w, "Keep")), "900")
			t.expect(part(w, "Keep", "List").CanvasPosition.Y).toBe(40)
		end)
		t.it("says why the server refused, and can be tried again", function()
			local said = {}
			for _, reason in { "too_far", "travelling", "trading", "fighting", "rolling", "buying", "count", "planet", "guardian", "coins", "no_profile", "bad_request", "cooldown", "something new" } do
				local w = start(DESKTOP)
				function w.answer()
					return nil, reason
				end
				ask(w)
				press(w, "Yes")
				t.expect(#w.notes).toBe(1)
				t.expect(string.find(w.notes[1], "_") == nil and #w.notes[1] > 10).toBe(true)
				said[reason] = w.notes[1]
				t.expect(moment(w)).toBeNil()
				t.expect(part(w, "Yes")).toBeNil()
				later(w, 1)
				ask(w)
				press(w, "Yes")
				t.expect(#w.invoked).toBe(2)
				clean(t, w)
			end
			t.expect(said.buying).toBe("Finish your purchase first.")
			t.expect(said.too_far ~= said.trading and said.trading ~= said.fighting).toBe(true)
		end)
		t.it("survives a call that breaks", function()
			local w = start(DESKTOP)
			function w.answer()
				error("lost")
			end
			ask(w)
			press(w, "Yes")
			t.expect(#w.notes).toBe(1)
			t.expect(live(part(w, "Ascend"))).toBe(true)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("closes when the player walks away, and begins at the lists again", function()
			local w = start(DESKTOP)
			ask(w)
			w.stand(20, 500, 0)
			later(w, 0.1)
			t.expect(isOpen(w)).toBe(true)
			w.stand(31, 500, 0)
			later(w, 0.1)
			t.expect(isOpen(w)).toBe(false)
			open(w)
			t.expect(isOpen(w)).toBe(true)
			t.expect(part(w, "Yes")).toBeNil()
		end)
		t.it("opens only for the own prompt of the gate, and with a profile", function()
			local w = start(DESKTOP)
			w.prompt("WingShop")
			t.expect(isOpen(w)).toBe(false)
			local gate = w.newInstance("Model")
			w.collection:AddTag(gate, "AscensionGate")
			w.prompts.PromptTriggered:Fire(w.newInstance("ProximityPrompt", "Prompt", w.newInstance("Part", "Heart", gate)), {})
			t.expect(isOpen(w)).toBe(false)
			w.prompts.PromptTriggered:Fire(gate.children[1].children[1], w.player)
			t.expect(isOpen(w)).toBe(true)
			clean(t, w)
		end)
		t.it("stays right when the screen changes", function()
			local w = start(DESKTOP)
			open(w)
			press(w, "Ascend")
			w.resize(640, 302)
			t.expect(part(w, "Yes") ~= nil).toBe(true)
			check(t, w, frame(w), w.box(part(w, "Body")))
			later(w, 2.1)
			t.expect(live(part(w, "Yes"))).toBe(true)
		end)
	end)

	t.describe("The moment of an ascension", function()
		local function ascend(still, given, done)
			local w = start(DESKTOP, rich(done or 0))
			w.guiService.ReducedMotionEnabled = still
			function w.answer()
				return given or { ascension = 1, cube = 7, trail = "comet" }
			end
			ask(w)
			table.clear(w.sounds)
			press(w, "Yes")
			return w
		end
		t.it("shows the new number, the Coins for good and what was given, with a sound", function()
			local w = ascend(false)
			t.expect(isOpen(w)).toBe(false)
			local said = words(moment(w))
			has(t, said, "Ascension 1")
			has(t, said, "+50 %")
			has(t, said, "Comet")
			has(t, said, "cube")
			t.expect(string.find(said, "now +0", 1, true)).toBeNil() -- that was before
			t.expect(table.find(w.sounds, "discovery") ~= nil).toBe(true)
			clean(t, w)
			local plain = words(moment(ascend(false, { ascension = 2 }, 1)))
			has(t, plain, "+100 %")
			t.expect(string.find(plain, "Comet", 1, true)).toBeNil()
		end)
		t.it("is short and leaves nothing", function()
			local w = ascend(false)
			later(w, 2.5)
			t.expect(moment(w) ~= nil).toBe(true)
			later(w, 2)
			t.expect(moment(w)).toBeNil()
			clean(t, w)
		end)
		t.it("does not catch taps", function()
			local w = ascend(false)
			for _, gui in moment(w):GetDescendants() do
				t.expect(gui.ClassName ~= "TextButton" and gui.Active ~= true).toBe(true)
			end
		end)
		t.it("moves, and stands still with Reduced Motion", function()
			for _, still in { false, true } do
				local w = ascend(still)
				local rays = under(moment(w), "Beams")
				local before = rays.Rotation
				w.advance(0.6)
				w.rendered:Fire(0.1)
				w.rendered:Fire(0.1)
				t.expect(rays.Rotation == before).toBe(still)
				t.expect(under(moment(w), "Flash") == nil).toBe(still)
				later(w, 4)
				t.expect(moment(w)).toBeNil()
				clean(t, w)
			end
		end)
		t.it("never lies over a fight", function()
			local w = ascend(false)
			w.player.Character:SetAttribute("Fighting", LAST)
			w.advance(0.2)
			t.expect(moment(w)).toBeNil()
			clean(t, w)

			w = start(DESKTOP)
			ask(w)
			w.player.Character:SetAttribute("Fighting", LAST)
			press(w, "Yes")
			t.expect(moment(w)).toBeNil()
			t.expect(#w.notes).toBe(1)
		end)
	end)

	t.describe("AscensionBadge look", function()
		t.it("is a gold disc with the number, wider for a long one", function()
			local w = start(DESKTOP)
			local head = w.newInstance("Part", "Head", w.player.Character)
			w.player:SetAttribute("Ascension", 3)
			w.spawn(w.load("AscensionBadge").start)
			local gui = head:FindFirstChild("AscensionBadge")
			local disc = under(gui, "Disc")
			t.expect(words(gui)).toBe("3")
			t.expect(gui.Size.X.Offset).toBe(gui.Size.Y.Offset)
			t.expect(disc ~= nil).toBe(true)
			local small = gui.Size.X.Offset
			w.player:SetAttribute("Ascension", 1234)
			w.advance(1)
			gui = head:FindFirstChild("AscensionBadge")
			t.expect(words(gui)).toBe("1234")
			t.expect(gui.Size.X.Offset > small).toBe(true)
			t.expect(#head:GetChildren()).toBe(1)
			w.player:SetAttribute("Ascension", nil)
			w.advance(1)
			t.expect(#head:GetChildren()).toBe(0)
			clean(t, w)
		end)
	end)
end

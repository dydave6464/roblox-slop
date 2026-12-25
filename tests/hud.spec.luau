-- The counters, the menu, the buttons round the thumb, the event button and the red dots (src/client/Hud.luau and
-- HudButtons.luau), on a fake client.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

-- width and height of the interface, touch, smallest text
local SCREENS = {
	{ 1280, 662, false, 18 },
	{ 1920, 1022, false, 18 },
	{ 1024, 710, true, 18 },
	{ 800, 302, true, 16 },
	{ 640, 302, true, 16 },
}
local MENU = { "store", "meditate", "inventory", "plot" } -- in the order they may arrive

return function(t)
	local function open(size, extra)
		local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
		w.Ui = w.load("Ui")
		w.pressed = {}
		w.buttons = {}
		local ids = table.clone(MENU)
		for _, id in { "fly", "cruise", "map", "sound", table.unpack(extra or {}) } do
			table.insert(ids, id)
		end
		if size[3] then
			table.insert(ids, "flyUp")
			table.insert(ids, "flyDown")
		end
		for _, id in ids do
			w.buttons[id] = w.Ui.hudButton(id, string.upper(string.sub(id, 1, 1)) .. string.sub(id, 2, 8), function()
				table.insert(w.pressed, id)
			end)
		end
		return w
	end
	local function withHud(options)
		local w = Client.new(options)
		w.load("State").start()
		w.hud = w.load("Hud")
		w.hud.start()
		w.profile = Profile.new()
		w.fire("Profile", w.profile)
		w.advance(0.1)
		return w
	end
	local function clean(w)
		t.expect(table.concat(w.errors, "; ")).toBe("")
		t.expect(table.concat(w.warnings, "; ")).toBe("")
	end
	-- whether all of it shows
	local function seen(gui)
		local node = gui
		while node and node.ClassName ~= "PlayerGui" do
			if node.ClassName == "ScreenGui" then
				if node.Enabled == false then
					return false
				end
			elseif node.Visible == false then
				return false
			end
			node = node.Parent
		end
		return node ~= nil
	end
	local function same(w, gui, id)
		local box, at, s = w.box(gui), w.Ui.box(id), w.Ui.view().scale
		t.expect(at ~= nil).toBe(true)
		for _, pair in { { box.x, at.x }, { box.y, at.y }, { box.w, at.w }, { box.h, at.h } } do
			t.expect(math.abs(pair[1] - pair[2] * s) <= s / 2).toBe(true) -- a UDim2 takes whole pixels
		end
	end
	local function texts(w, root, least)
		for _, gui in root:GetDescendants() do
			if gui.ClassName == "TextLabel" and gui.Text ~= "" and seen(gui) then
				t.expect(if gui.TextSize >= least then least else `{gui.Text}: {gui.TextSize}`).toBe(least)
			end
		end
	end
	local function find(root, name)
		for _, gui in root:GetDescendants() do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	local function label(root, text)
		for _, gui in root:GetDescendants() do
			if gui.ClassName == "TextLabel" and gui.Text == text and seen(gui) then
				return gui
			end
		end
		return nil
	end

	t.describe("The numbers of the counters", function()
		-- also the smallest and the narrowest of the screens in ui_layout.spec, without the top bar
		for _, size in { SCREENS[1], SCREENS[2], SCREENS[3], SCREENS[4], SCREENS[5], { 900, 502, false }, { 700, 342, false }, { 740, 302, true }, { 667, 317, true }, { 568, 262, true } } do
			t.it(`{size[1]}x{size[2]}: are shown whole and large enough, however long`, function()
				for _, setting in { 0.9, 1, 1.15 } do
					local w = withHud({ width = size[1], height = size[2], touch = size[3] })
					w.load("Ui").setUiSize(setting)
					w.guiService.ReducedMotionEnabled = true -- they do not count up to it
					for _, state in { {}, { bar = true }, { fight = true } } do
						w.load("Ui").setState({ bar = state.bar == true, fight = state.fight == true })
						for _, n in { 999, 1.23e15, 88.8e33, 1.23e45, 88.8e45, 888e63 } do
							w.profile.coins, w.profile.auraPoints = n, n
							w.fire("Profile", w.profile)
							t.expect(label(w.find("Hud"), Format.short(n)) ~= nil).toBe(true)
							for _, id in { "coins", "aura", "pack" } do
								local holder = find(w.find("Hud"), id)
								if id == "pack" and w.load("Ui").box(id) then -- never so full, but it has the room
									find(holder, "Text").Text = Format.short(n)
								end
								t.expect(table.concat(cutText(w, holder), "; ")).toBe("")
							end
							texts(w, w.find("Hud"), if w.load("Ui").view().kind == "phone" then 16 else 18)
						end
					end
					clean(w)
				end
			end)
		end
	end)

	t.describe("The buttons over the world", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: stand in their boxes, large enough to hit and to read`, function()
				local w = open(size)
				local phone = w.Ui.view().kind == "phone"
				for _, flying in { false, true } do
					w.Ui.setState({ flying = flying })
					same(w, w.buttons.fly, "main")
					same(w, w.buttons.map, "map")
					same(w, w.buttons.sound, "sound")
					same(w, w.buttons.inventory, "menu1")
					same(w, w.buttons.plot, "menu2")
					same(w, w.buttons.store, "menu3")
					same(w, w.buttons.meditate, if phone then "upper" else "menu4")
					t.expect(seen(w.buttons.cruise)).toBe(flying)
					if flying then
						same(w, w.buttons.cruise, "cruise")
						if size[3] then
							same(w, w.buttons.flyUp, "up")
							same(w, w.buttons.flyDown, "down")
						end
					end
					for _, button in w.buttons do
						if seen(button) then
							local box = w.box(button)
							t.expect(math.min(box.w, box.h) / w.Ui.view().scale >= 48).toBe(true)
						end
					end
				end
				texts(w, w.playerGui, size[4])
				clean(w)
			end)
		end

		t.it("are drawn again for another kind of screen, and work the same", function()
			local w = open(SCREENS[1])
			w.resize(800, 302)
			t.expect(w.Ui.view().kind).toBe("phone")
			same(w, w.buttons.fly, "main")
			same(w, w.buttons.meditate, "upper")
			w.buttons.fly.Activated:Fire()
			t.expect(table.concat(w.pressed, " ")).toBe("fly")
			clean(w)
		end)

		t.it("show their key only to a player with a keyboard", function()
			t.expect(open(SCREENS[1]).buttons.fly:FindFirstChild("Key") ~= nil).toBe(true)
			t.expect(open(SCREENS[3]).buttons.fly:FindFirstChild("Key")).toBeNil()
			t.expect(open(SCREENS[4]).buttons.fly:FindFirstChild("Key")).toBeNil()
		end)

		t.it("say Land in flight, and follow Text, Off and On", function()
			local w = open(SCREENS[1])
			w.buttons.fly.Text = "Land"
			t.expect(label(w.buttons.fly, "Land") ~= nil).toBe(true)
			w.buttons.meditate.Text = "+12/min"
			t.expect(label(w.buttons.meditate, "+12/min") ~= nil).toBe(true)
			w.buttons.fly:SetAttribute("Off", true)
			w.buttons.fly.Activated:Fire()
			t.expect(#w.pressed).toBe(0)
			w.buttons.fly:SetAttribute("Off", false)
			w.buttons.fly.Activated:Fire()
			t.expect(#w.pressed).toBe(1)
			t.expect(find(w.buttons.cruise, "Ring")).toBeNil()
			w.buttons.cruise:SetAttribute("On", true)
			t.expect(find(w.buttons.cruise, "Ring").Visible).toBe(true)
			w.buttons.cruise:SetAttribute("On", false)
			t.expect(find(w.buttons.cruise, "Ring").Visible).toBe(false)
			clean(w)
		end)

		t.it("leave the menu to the others when one hides, and go in a fight", function()
			local w = open(SCREENS[1])
			w.buttons.plot.Visible = false
			same(w, w.buttons.store, "menu2")
			w.buttons.plot.Visible = true
			same(w, w.buttons.store, "menu3")
			w.Ui.setState({ fight = true, slots = 3 })
			for id, button in w.buttons do
				t.expect(if seen(button) then id else "").toBe("")
			end
			w.buttons.cruise.Visible = false
			w.Ui.setState({ fight = false })
			for id, button in w.buttons do
				t.expect(seen(button)).toBe(id ~= "cruise")
			end
			clean(w)
		end)

		t.it("answer the same button for the same id, and press it for others", function()
			local w = open(SCREENS[1])
			t.expect(w.Ui.hudButton("store", "Store", function() end)).toBe(w.buttons.store)
			t.expect(w.Ui.hudButton("wings", "Wings", function() end)).toBe(w.buttons.inventory)
			w.load("HudButtons").press("store")
			t.expect(table.concat(w.pressed, " ")).toBe("store")
		end)
	end)

	t.describe("The menu of a phone", function()
		t.it("has its pictures below the counters", function()
			for _, size in { SCREENS[4], SCREENS[5], { 667, 317, true }, { 568, 262, true } } do
				local w = open(size, { "rewards" })
				local s = w.Ui.view().scale
				local coins = w.Ui.box("coins")
				local under = coins.y + coins.h + 4 -- their outline
				for _, name in { "Hud_inventory", "Hud_store", "Hud_more" } do
					for _, gui in find(w.playerGui, name):GetDescendants() do
						if gui:IsA("GuiObject") and seen(gui) and w.box(gui).y < under * s then
							error(`{size[1]}: {name} {gui.Name} at {w.box(gui).y / s}, the counters end at {under}`, 0)
						end
					end
				end
				clean(w)
			end
		end)
	end)

	t.describe("More", function()
		t.it("comes when there are more buttons than room, and leaves the important ones outside", function()
			for i, want in { { 1, 5 }, { 3, 4 }, { 4, 3 } } do
				local size = SCREENS[want[1]]
				local w = open(size, { "rewards" })
				local phone = i == 3
				local more = find(w.playerGui, "Hud_more")
				if i == 1 then
					t.expect(more).toBeNil()
					same(w, w.buttons.rewards, "menu5")
				else
					same(w, more, "menu" .. want[2])
					same(w, w.buttons.inventory, "menu1")
					same(w, w.buttons.store, "menu2")
					same(w, w.buttons.meditate, if phone then "upper" else "menu3")
					t.expect(seen(w.buttons.plot) or seen(w.buttons.rewards)).toBe(false)
					more.Activated:Fire()
					for _, id in { "plot", "rewards" } do
						local box = w.box(w.buttons[id])
						t.expect(seen(w.buttons[id])).toBe(true)
						t.expect(box.w / w.Ui.view().scale).toBeCloseTo(100, 1e-6)
						t.expect(box.x >= 0 and box.x + box.w <= size[1] and box.y >= 0 and box.y + box.h <= size[2]).toBe(true)
					end
					texts(w, find(w.playerGui, "Sheet"), size[4])
					t.expect(w.Ui.isMoreOpen()).toBe(true)
					t.expect(find(w.playerGui, "Shut").Modal).toBe(true) -- the mouse is free, also in first person
					w.buttons.plot.Activated:Fire()
					t.expect(w.Ui.isMoreOpen()).toBe(false)
					t.expect(find(w.playerGui, "Shut").Modal).toBe(false)
					t.expect(table.concat(w.pressed, " ")).toBe("plot")
					t.expect(seen(w.buttons.plot)).toBe(false) -- the sheet closes
					more.Activated:Fire()
					find(w.playerGui, "Shut").Activated:Fire()
					t.expect(seen(w.buttons.plot)).toBe(false)
				end
				clean(w)
			end
		end)
		t.it("goes again when a button leaves, and in a fight", function()
			local w = open(SCREENS[4], { "rewards" })
			local more = find(w.playerGui, "Hud_more")
			more.Activated:Fire()
			w.Ui.setState({ fight = true })
			t.expect(seen(more) or seen(w.buttons.plot)).toBe(false)
			w.Ui.setState({ fight = false })
			t.expect(seen(more)).toBe(true)
			t.expect(seen(w.buttons.plot)).toBe(false)
			w.buttons.rewards.Visible = false
			t.expect(seen(more)).toBe(false)
			same(w, w.buttons.plot, "menu2")
			clean(w)
		end)
	end)

	t.describe("The button that the goal line speaks of", function()
		local function glowing(w)
			local on = {}
			for _, gui in w.playerGui:GetDescendants() do
				if gui.Name == "Glow" and gui.ClassName == "Frame" and seen(gui) then
					table.insert(on, gui.Parent.Name)
				end
			end
			return table.concat(on, " ")
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: stands outside of More and glows, and goes back afterwards`, function()
				local w = open(size, { "rewards", "book", "boards" })
				local kind = w.Ui.view().kind
				local before = {}
				for id, button in w.buttons do
					before[id] = w.box(button)
				end
				w.Ui.pointAt("plot", true)
				t.expect(seen(w.buttons.plot)).toBe(true)
				same(w, w.buttons.plot, "menu2")
				same(w, w.buttons.inventory, "menu1")
				t.expect(glowing(w)).toBe("Hud_plot")
				if kind ~= "mouse" then
					local more = find(w.playerGui, "Hud_more")
					same(w, more, if kind == "phone" then "menu3" else "menu4")
					more.Activated:Fire()
					for _, id in { "store", "rewards" } do -- whatever gave its place is still there
						t.expect(seen(w.buttons[id])).toBe(true)
					end
					find(w.playerGui, "Shut").Activated:Fire()
				end
				w.buttons.plot.Activated:Fire()
				t.expect(table.concat(w.pressed, " ")).toBe("plot")
				w.Ui.pointAt("fly", true)
				t.expect(glowing(w)).toBe("Hud_fly")
				w.Ui.pointAt(nil)
				t.expect(glowing(w)).toBe("")
				for id, button in w.buttons do
					t.expect(w.box(button)).toEqual(before[id])
				end
				clean(w)
			end)
		end
		t.it("makes More glow for one that stays in there, and that one while the sheet is open", function()
			local w = open(SCREENS[5], { "rewards" })
			w.Ui.pointAt("rewards")
			t.expect(seen(w.buttons.rewards)).toBe(false)
			t.expect(glowing(w)).toBe("Hud_more")
			find(w.playerGui, "Hud_more").Activated:Fire()
			t.expect(glowing(w)).toBe("Hud_rewards")
			find(w.playerGui, "Shut").Activated:Fire()
			t.expect(glowing(w)).toBe("Hud_more")
			w.Ui.setState({ fight = true })
			t.expect(glowing(w)).toBe("")
			w.Ui.setState({ fight = false })
			t.expect(glowing(w)).toBe("Hud_more")
			clean(w)
		end)
		t.it("waits for a button that is made later", function()
			local w = open(SCREENS[1])
			w.Ui.pointAt("late")
			t.expect(glowing(w)).toBe("")
			w.Ui.hudButton("late", "Late", function() end)
			t.expect(glowing(w)).toBe("Hud_late")
			clean(w)
		end)
	end)

	t.describe("The red dot", function()
		t.it("shows while any source is on, also on More", function()
			local w = open(SCREENS[4], { "rewards" })
			local more = find(w.playerGui, "Hud_more")
			w.Ui.setDot("rewards", "daily", true)
			w.Ui.setDot("rewards", "quests", true)
			t.expect(w.buttons.rewards:FindFirstChild("Badge") ~= nil).toBe(true)
			t.expect(more:FindFirstChild("Badge") ~= nil).toBe(true)
			w.Ui.setDot("rewards", "daily", false)
			t.expect(more:FindFirstChild("Badge") ~= nil).toBe(true)
			w.Ui.setDot("rewards", "quests", false)
			t.expect(w.buttons.rewards:FindFirstChild("Badge")).toBeNil()
			t.expect(more:FindFirstChild("Badge")).toBeNil()
		end)
		t.it("waits for a button that is made later, and knows Wings by both names", function()
			local w = open(SCREENS[1])
			w.Ui.setDot("late", "any", true)
			t.expect(w.Ui.hudButton("late", "Late", function() end):FindFirstChild("Badge") ~= nil).toBe(true)
			w.Ui.setDot("wings", "book", true)
			t.expect(w.buttons.inventory:FindFirstChild("Badge") ~= nil).toBe(true)
		end)
	end)

	t.describe("The event button", function()
		local function event(w, seconds, name)
			return { art = "star", color = "purple", endsAt = 1000 + w.now + seconds, onClick = function()
				table.insert(w.pressed, name)
			end }
		end
		t.it("shows the time left, takes turns, and goes with the last event", function()
			for _, size in SCREENS do
				local w = open(size)
				w.Ui.setEvent("nomad", event(w, 60, "nomad"))
				local button = find(w.playerGui, "Hud_event")
				same(w, button, "event")
				t.expect(label(button, "1:00") ~= nil).toBe(true)
				w.advance(10)
				t.expect(label(button, "50 s") ~= nil).toBe(true)
				w.Ui.setEvent("storm", event(w, 20, "storm"))
				local heard = {}
				for _ = 1, 4 do
					w.advance(4)
					button.Activated:Fire()
				end
				for i, name in w.pressed do
					heard[name] = true
					t.expect(name ~= w.pressed[i - 1]).toBe(true)
				end
				t.expect(heard.nomad and heard.storm).toBe(true)
				w.advance(8) -- the storm is over
				table.clear(w.pressed)
				for _ = 1, 2 do
					button.Activated:Fire()
					w.advance(4)
				end
				t.expect(table.concat(w.pressed, " ")).toBe("nomad nomad")
				w.advance(40)
				t.expect(seen(button)).toBe(false)
				w.Ui.setEvent("nomad", event(w, 60, "nomad"))
				t.expect(seen(button)).toBe(true)
				w.Ui.setEvent("nomad", nil)
				t.expect(seen(button)).toBe(false)
				w.advance(1)
				clean(w)
			end
		end)
	end)

	t.describe("The counters", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: stand in their boxes, also in a fight`, function()
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				w.profile.coins, w.profile.auraPoints = 1.25e6, 340
				w.fire("Profile", w.profile)
				w.advance(1)
				w.rendered:Fire(1)
				local Ui = w.load("Ui")
				w.Ui = Ui
				for _, id in { "coins", "aura", "pack" } do
					same(w, w.find("Hud", "Root", id), id)
				end
				t.expect(label(w.find("Hud", "Root", "coins"), "1.25M") ~= nil).toBe(true)
				t.expect(label(w.find("Hud", "Root", "aura"), "340") ~= nil).toBe(true)
				t.expect(label(w.find("Hud", "Root", "pack"), "0/" .. Rules.backpackCapacity(w.profile)) ~= nil).toBe(true)
				t.expect(find(w.find("Hud"), "Plus") ~= nil).toBe(Ui.view().kind ~= "phone")
				texts(w, w.find("Hud"), size[4])
				Ui.setState({ fight = true })
				same(w, w.find("Hud", "Root", "coins"), "coins")
				t.expect(label(w.find("Hud", "Root", "coins"), "1.25M") ~= nil).toBe(true)
				t.expect(find(w.find("Hud"), "Plus")).toBeNil()
				t.expect(w.find("Hud", "Root", "pack").Visible).toBe(false)
				Ui.setState({ fight = false })
				t.expect(label(w.find("Hud", "Root", "aura"), "340") ~= nil).toBe(true)
				clean(w)
			end)
		end

		t.it("count up and end at the right number, also when more comes in between", function()
			local w = withHud({ width = 1280, height = 662 })
			local function coins(n)
				w.profile.coins = n
				w.fire("Profile", w.profile)
			end
			local function shown()
				for _, gui in w.find("Hud", "Root", "coins"):GetDescendants() do
					if gui.ClassName == "TextLabel" and gui.Text ~= "+" then
						return gui.Text
					end
				end
				return nil
			end
			local function frames(seconds)
				for _ = 1, seconds * 60 do
					w.advance(1 / 60)
					w.rendered:Fire(1 / 60)
				end
			end
			coins(100)
			frames(1)
			t.expect(shown()).toBe("100")
			coins(200)
			frames(0.1)
			t.expect(tonumber(shown()) > 100 and tonumber(shown()) < 200).toBe(true)
			coins(300)
			frames(1)
			t.expect(shown()).toBe("300")
			coins(900)
			frames(0.1)
			coins(50) -- spent meanwhile
			frames(1)
			t.expect(shown()).toBe("50")
			coins(700)
			frames(0.1)
			w.resize(800, 302) -- drawn again on the way
			t.expect(shown()).toBe("700")
			clean(w)
		end)

		t.it("write the backpack whole, or only its count where that does not fit", function()
			for _, size in SCREENS do
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				for level in Catalog.backpack.levels do -- three figures on both sides
					w.profile.upgrades.backpack = level
					if Rules.backpackCapacity(w.profile) >= 300 then
						break
					end
				end
				local all = Rules.backpackCapacity(w.profile)
				for _, count in { 1, all - 1 } do
					w.profile.minerals = { quartz = count }
					w.fire("Profile", w.profile)
					w.advance(1)
					local text
					for _, gui in w.find("Hud", "Root", "pack"):GetDescendants() do
						if gui.ClassName == "TextLabel" then
							text = gui
						end
					end
					local whole = Format.short(count) .. "/" .. Format.short(all)
					t.expect(text.Text == whole or text.Text == Format.short(count)).toBe(true)
					if size[1] > 800 then
						t.expect(text.Text).toBe(whole)
					end
					local Ui = w.load("Ui")
					t.expect(Ui.textBounds(text.Text, "display", text.TextSize).X <= Ui.sizeOf(text).X).toBe(true)
					t.expect(text.TextSize >= size[4]).toBe(true)
				end
				clean(w)
			end
		end)

		t.it("say when the backpack is full", function()
			local w = withHud({ width = 1280, height = 662 })
			w.profile.minerals.quartz = Rules.backpackCapacity(w.profile)
			w.fire("Profile", w.profile)
			w.advance(5)
			t.expect(label(w.find("Hud", "Root", "pack"), "Full") ~= nil).toBe(true)
			w.profile.minerals = {}
			w.fire("Profile", w.profile)
			t.expect(label(w.find("Hud", "Root", "pack"), "Full")).toBeNil()
			clean(w)
		end)

		t.it("open the Store with the +", function()
			local w = withHud({ width = 1280, height = 662 })
			local pressed = 0
			w.load("Ui").hudButton("store", "Store", function()
				pressed += 1
			end)
			find(w.find("Hud"), "Plus").Activated:Fire()
			t.expect(pressed).toBe(1)
		end)

		t.it("rise with a +N beside the counter and over the player, and nothing stays", function()
			for _, size in { SCREENS[1], SCREENS[4] } do
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				w.profile.coins += 1500
				w.fire("Profile", w.profile)
				t.expect(find(w.find("Hud"), "Gain") ~= nil).toBe(not size[3])
				t.expect(label(w.find("CoinGain"), "+1.5K") ~= nil).toBe(true)
				w.advance(2)
				t.expect(find(w.find("Hud"), "Gain")).toBeNil()
				t.expect(w.find("CoinGain")).toBeNil()
				clean(w)
			end
		end)
	end)

	t.describe("The planet card", function()
		t.it("shows energy and fragments near a planet only", function()
			for _, size in SCREENS do
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				w.Ui = w.load("Ui")
				w.profile.energy.crystal, w.profile.fragments.crystal = 6, 3
				w.fire("Profile", w.profile)
				local card = w.find("Hud", "Root", "planet")
				t.expect(#card:GetChildren()).toBe(0)
				local pad = Layout.planets.crystal.pad.pos
				w.stand(pad.x, pad.y, pad.z)
				w.advance(1)
				same(w, card, "planet")
				local phone = w.Ui.view().kind == "phone" -- the bar beside the number shows how full it is
				t.expect(label(card, if phone then "Energy 6" else "Energy 6/" .. Catalog.constants.energyToSummon) ~= nil).toBe(true)
				t.expect(label(card, if phone then "Blueprint 3" else "Blueprint 3/" .. Catalog.constants.fragmentsPerCraft) ~= nil).toBe(true)
				t.expect(label(card, "Crystal Planet") ~= nil).toBe(w.Ui.view().kind ~= "phone")
				texts(w, card, size[4])
				t.expect(table.concat(cutText(w, card), "; ")).toBe("")
				local pose = Layout.station.pad.pos
				w.stand(pose.x, pose.y, pose.z)
				w.advance(1)
				t.expect(#card:GetChildren()).toBe(0)
				clean(w)
			end
		end)
	end)

	t.describe("The planet card on a wide planet", function()
		t.it("shows from edge to edge, whichever planet it is", function()
			local w = withHud({ width = SCREENS[1][1], height = SCREENS[1][2], touch = SCREENS[1][3] })
			local card = w.find("Hud", "Root", "planet")
			for id, P in Layout.planets do
				for _, out in { P.landRadius - 10, 900, -900, 10 - P.landRadius } do
					w.stand(P.center.x + out, 520, P.center.z)
					w.advance(1)
					t.expect(label(card, Catalog.planets[id].name) ~= nil).toBe(true)
				end
				w.stand(P.center.x + P.landRadius + 200, 520, P.center.z)
				w.advance(1)
				t.expect(#card:GetChildren()).toBe(0)
			end
			local moon = Layout.places.hollow_moon.center
			w.stand(moon.x, moon.y, moon.z)
			w.advance(1)
			t.expect(#card:GetChildren()).toBe(0)
			clean(w)
		end)
	end)

	t.describe("The pay for the time away", function()
		t.it("opens a window with the amount, and Collect closes it", function()
			for _, size in SCREENS do
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				w.fire("AwayPay", 5000, 90)
				w.advance(0.5)
				local window = w.find("Window_AwayPay")
				t.expect(window.Enabled).toBe(true)
				t.expect(label(window, "+5K") ~= nil).toBe(true)
				t.expect(label(window, "You were away for 1 h 30 min.") ~= nil).toBe(true)
				texts(w, window, size[4])
				local body, collect = w.box(find(window, "Body")), w.box(find(window, "Collect"))
				t.expect(collect.y >= body.y and collect.y + collect.h <= body.y + body.h).toBe(true)
				t.expect(collect.h / w.load("Ui").view().scale >= 48).toBe(true)
				find(window, "Collect").Activated:Fire()
				t.expect(window.Enabled).toBe(false)
				w.fire("AwayPay", 7000, Catalog.constants.offlineCapMinutes)
				t.expect(label(window, "+7K") ~= nil).toBe(true)
				t.expect(label(window, "Paid for 8 h 0 min (the most that counts).") ~= nil).toBe(true)
				clean(w)
			end
		end)
	end)

	t.describe("Hud and its Map button", function()
		local function pressM(w)
			w.input.InputBegan:Fire({ KeyCode = roblox.Enum.KeyCode.M }, false)
		end
		t.it("keeps the counters when the map cannot be loaded", function()
			for _, name in { "StarMap", "Tracker" } do
				local w = withHud({ broken = { [name] = true } })
				t.expect(label(w.find("Hud", "Root", "coins"), "0") ~= nil).toBe(true)
				t.expect(find(w.playerGui, "Hud_map")).toBeNil()
				t.expect(#w.errors).toBe(0)
				t.expect(#w.warnings).toBe(1)
			end
		end)
		t.it("does nothing in a fight, by key and by button, but closes a map that is open", function()
			for _, size in { { 1280, 662, false }, { 640, 302, true } } do
				local w = withHud({ width = size[1], height = size[2], touch = size[3] })
				local Ui, StarMap = w.load("Ui"), w.load("StarMap")
				local button = find(w.playerGui, "Hud_map")
				Ui.setState({ fight = true, slots = 3 })
				pressM(w)
				t.expect(StarMap.isOpen()).toBe(false)
				button.Activated:Fire()
				t.expect(StarMap.isOpen()).toBe(false)
				Ui.setState({ fight = false, slots = false })
				pressM(w)
				t.expect(StarMap.isOpen()).toBe(true)
				Ui.setState({ fight = true, slots = 3 }) -- it was open when the fight began
				pressM(w)
				t.expect(StarMap.isOpen()).toBe(false)
			end
		end)
		t.it("opens and closes with M, but not over another window", function()
			local w = withHud({})
			local Ui = w.load("Ui")
			local StarMap = w.load("StarMap")
			pressM(w)
			t.expect(StarMap.isOpen()).toBe(true)
			pressM(w)
			t.expect(StarMap.isOpen()).toBe(false)
			local trade, closed = Ui.window("Trade", { title = "Trade" }), false
			trade.onClose(function()
				closed = true
			end)
			trade.open()
			pressM(w)
			t.expect(closed).toBe(false)
			t.expect(StarMap.isOpen()).toBe(false)
		end)
	end)
end

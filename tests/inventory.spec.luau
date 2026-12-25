-- "My Wings": the tiles, the pane beside them, sort and filter, and equipping while the server's answer is on its way.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")
local UiTheme = require("../src/shared/UiTheme")
local roblox = require("@lune/roblox")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

-- options: size { width, height, touch }, wings (types; w2, w3, ...), profile (changes it)
local function open(options)
	options = options or {}
	local size = options.size or SIZES[1]
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	w.load("State").start()
	w.load("Inventory").start()
	local p = Profile.new()
	for i, wingType in options.wings or { "shard", "mechanical", "fire" } do
		table.insert(p.wings, { id = "w" .. i + 1, wingType = wingType, mutation = "normal", stars = 0 })
	end
	p.auras = { { id = "a5", auraType = "ember_aura" }, { id = "a6", auraType = "frost_aura" } }
	p.nextItemId, p.equippedAura = 7, "a5"
	if options.profile then
		options.profile(p)
	end
	w.fire("Profile", p)
	w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
	w.advance(0.1)

	function w.all()
		return w.find("Window_Wings"):GetDescendants()
	end
	function w.button(name)
		for _, gui in w.all() do
			if gui.ClassName == "TextButton" and gui.Name == name then
				return gui
			end
		end
		return nil
	end
	function w.press(name)
		local button = w.button(name) or error("no button " .. name)
		button.Activated:Fire()
		w.advance(0.02)
	end
	-- tiles that are seen, in the order of the grid; each is { gui, order }
	function w.cells()
		local out = {}
		for _, gui in w.all() do
			if gui.Name == "Canvas" then
				for _, cell in gui:GetChildren() do
					if cell.Visible then
						table.insert(out, cell)
					end
				end
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	-- a click on the nth tile
	function w.pick(n)
		w.cells()[n]:FindFirstChild("Tile").Activated:Fire()
		w.advance(0.02)
	end
	function w.name()
		for _, gui in w.all() do
			if gui.Name == "Pane" then
				for _, part in gui:GetDescendants() do
					if part.Name == "Name" and part.ClassName == "TextLabel" then
						return part.Text -- the first one is the title
					end
				end
			end
		end
		return nil
	end
	function w.ids()
		local out = {}
		for _, call in w.invoked do
			table.insert(out, call[1] .. " " .. (call[2] or "none"))
		end
		return out
	end
	function w.toasts()
		local n = 0
		local holder = w.find("Toasts", "Holder")
		for _, toast in if holder then holder:GetChildren() else {} do
			n += if toast.Name == "Toast" then 1 else 0
		end
		return n
	end
	function w.change()
		w.fire("Profile", w.profile)
		w.advance(0.02)
	end
	w.profile = p
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

-- a wing's place in the default order (best first): fire, shard, mechanical, starter
local FIRE, SHARD, MECHANICAL, STARTER = 1, 2, 3, 4

-- the slot buttons: green, off or plain
local function slots(w)
	local green, out = UiTheme.plates.green.lip, {}
	for slot = 2, 3 do
		local button = w.button("Slot" .. slot)
		local lip = under(button, "Lip").BackgroundColor3
		local on = math.round(lip.G * 255) == green[2] and math.round(lip.R * 255) == green[1]
		table.insert(out, button.Text .. (if not button:GetAttribute("UiEnabled") then " off" elseif on then " chosen" else ""))
	end
	return out
end

-- every text of the window
local function texts(w)
	local seen = {}
	for _, gui in w.all() do
		if gui.ClassName == "TextLabel" and gui.Text ~= "" then
			seen[gui.Text] = (seen[gui.Text] or 0) + 1
		end
	end
	return seen
end

return function(t)
	t.describe("My Wings", function()
		t.it("shows the worn wing at first: name, numbers, gun, a tick on its tile", function()
			local w = open()
			t.expect(w.name()).toBe("Starter Wings")
			local seen = texts(w)
			for _, text in { "Speed", "60", "Power", "10", "Coins", "x1", "Common", "Blade Rifle", "4/60" } do
				t.expect(seen[text] ~= nil).toBe(true)
			end
			t.expect(w.button("Equip").Text).toBe("Equipped")
			t.expect(w.button("Equip"):GetAttribute("UiEnabled")).toBe(false)
			t.expect(under(w.cells()[STARTER], "Tick").Visible).toBe(true)
			t.expect(under(w.cells()[STARTER], "Ring").Visible).toBe(true)
			t.expect(under(w.cells()[FIRE], "Tick")).toBeNil()
			clean(t, w)
		end)
		t.it("shows mutation and stars on the tile and beside it", function()
			local w = open({ profile = function(p)
				p.wings[4].mutation, p.wings[4].stars = "corrupted", 3
			end })
			local tag = under(w.cells()[FIRE], "Tag")
			t.expect(under(tag, "Text").Text).toBe("Corrupted")
			local stars = 0
			for _, gui in w.cells()[FIRE]:GetDescendants() do
				stars += if gui.Name == "Star" then 1 else 0
			end
			t.expect(stars).toBe(3)
			w.pick(FIRE)
			t.expect(w.name()).toBe("Fire Wings")
			t.expect(texts(w).Corrupted).toBe(2)
			clean(t, w)
		end)
		t.it("sorts by rarity, by age, by speed", function()
			local w = open()
			local function order()
				local out = {}
				for i = 1, 4 do
					w.pick(i)
					table.insert(out, (string.gsub(w.name(), " Wings", "")))
				end
				return table.concat(out, " ")
			end
			t.expect(order()).toBe("Fire Shard Mechanical Starter")
			w.press("Sort")
			t.expect(order()).toBe("Fire Mechanical Shard Starter")
			w.press("Sort")
			t.expect(order()).toBe("Fire Mechanical Shard Starter")
			w.press("Sort")
			t.expect(order()).toBe("Fire Shard Mechanical Starter")
		end)
		t.it("shows one rarity, only of those there are, and all again when the last of it leaves", function()
			local w = open()
			w.press("Show")
			t.expect(#w.cells()).toBe(3)
			w.press("Show")
			t.expect(#w.cells()).toBe(1)
			t.expect(w.name()).toBe("Starter Wings") -- the pane keeps what was chosen
			table.remove(w.profile.wings, 4)
			w.change()
			t.expect(#w.cells()).toBe(3)
			w.press("Show")
			w.press("Show")
			t.expect(#w.cells()).toBe(3)
			clean(t, w)
		end)
		t.it("does not draw the tiles and the pane again for other Coins", function()
			local w = open()
			local tile, name = under(w.cells()[1], "Tile"), w.find("Window_Wings")
			local pane = under(name, "Pane")
			w.profile.coins = 5e6
			w.change()
			t.expect(under(w.cells()[1], "Tile") == tile).toBe(true)
			t.expect(under(name, "Pane") == pane).toBe(true)
		end)
		t.it("holds 120 wings: few tiles, and the last one can be equipped", function()
			for _, size in SIZES do
				local many = {}
				for i = 1, 119 do
					many[i] = if i % 2 == 0 then "fire" else "shard"
				end
				local w = open({ size = size, wings = many, profile = function(p)
					p.passes.storage = true
				end })
				t.expect(texts(w)["120/120"]).toBe(1)
				local grid = under(w.find("Window_Wings"), "Grid")
				t.expect(#under(grid, "Canvas"):GetChildren() <= 24).toBe(true)
				local canvas = grid.AbsoluteCanvasSize.Y - grid.AbsoluteSize.Y
				grid.CanvasPosition = require("@lune/roblox").Vector2.new(0, canvas)
				w.advance(0.1)
				local cells = w.cells()
				t.expect(#cells <= 24 and cells[#cells].LayoutOrder == 120).toBe(true)
				w.pick(#cells) -- the starter wing: worn
				t.expect(w.name()).toBe("Starter Wings")
				w.pick(#cells - 1)
				w.press("Equip")
				w.advance(0.1)
				t.expect(w.ids()).toEqual({ "Equip w98" })
				clean(t, w)
			end
		end)
		t.it("has four columns of tiles of 100 beside a pane of 310 on a phone of 800x360", function()
			for _, page in { "wings", "auras" } do
				local w = open({ size = SIZES[4], wings = { "fire", "fire", "fire", "fire", "fire" }, profile = function(p)
					for i = 1, 6 do
						table.insert(p.auras, { id = "b" .. i, auraType = "storm_aura" })
					end
				end })
				w.press("Tab_" .. page)
				local s = w.load("Ui").view().scale
				local cells, pane = w.cells(), w.box(under(w.find("Window_Wings"), "PaneArea"))
				t.expect(pane.w / s).toBeCloseTo(310, 0.01)
				local first = w.box(cells[1])
				t.expect(first.w / s).toBeCloseTo(100, 0.01)
				for i = 1, 4 do
					local at = w.box(cells[i])
					t.expect(at.y).toBe(first.y)
					t.expect((at.x - first.x) / s).toBeCloseTo((i - 1) * 106, 0.01)
				end
				local fifth, fourth = w.box(cells[5]), w.box(cells[4])
				t.expect(fifth.x).toBe(first.x)
				t.expect((fifth.y - first.y) / s).toBeCloseTo(116, 0.01) -- room for the ring above a tag
				t.expect(fourth.x + fourth.w + (12 + 8) * s <= pane.x + 0.01).toBe(true) -- ring and scroll bar
			end
		end)
		t.it("goes back to the worn wing when the chosen one leaves", function()
			local w = open()
			w.pick(FIRE)
			table.remove(w.profile.wings, 4)
			w.change()
			t.expect(w.name()).toBe("Starter Wings")
			t.expect(#w.cells()).toBe(3)
			clean(t, w)
		end)
		t.it("keeps every part inside, large enough to touch and to read, on all screens", function()
			for _, size in SIZES do
				for _, page in { "wings", "auras" } do
					local all = {}
					for id in Catalog.wings do
						table.insert(all, id)
					end
					table.sort(all)
					local w = open({ size = size, wings = all, profile = function(p)
						for i, wing in p.wings do
							wing.mutation, wing.stars = Catalog.mutationOrder[i % 5 + 1], i % 4
						end
						p.wings[4].id, p.equippedWing = "w90", "w90"
					end })
					w.press("Tab_" .. page)
					local touch, least = size[3], if size[1] < 900 then 16 else 18
					local frame = w.box(w.find("Window_Wings", "Root", "Window"))
					local body = w.box(w.find("Window_Wings", "Root", "Window", "Body"))
					for _, gui in w.all() do
						if gui.ClassName == "TextLabel" and gui.Text ~= "" then
							t.expect(gui.TextSize >= least).toBe(true)
						end
						if gui.ClassName == "TextButton" then
							local at = w.box(gui)
							if touch and gui.Name ~= "Tile" then
								t.expect(at.w >= 47.9 and at.h >= 47.9).toBe(true)
							end
							if gui.Name == "Sort" or gui.Name == "Show" then
								t.expect(at.x >= frame.x and at.x + at.w <= frame.x + frame.w).toBe(true)
							elseif gui.Name == "Equip" or string.find(gui.Name, "^Slot") then
								t.expect(at.x >= body.x and at.x + at.w <= body.x + body.w and at.y >= body.y and at.y + at.h <= body.y + body.h).toBe(true)
							end
						end
					end
					for n = 1, #w.cells() do -- each wing in the pane
						w.pick(n)
						t.expect(cutText(w, w.find("Window_Wings"))).toEqual({})
					end
					-- picture, numbers and buttons of the pane one below the other
					local pane = under(w.find("Window_Wings"), "Pane")
					local equip = w.box(under(pane, "Equip"))
					for _, gui in pane:GetDescendants() do
						if gui.Name == "Stat" or gui.Name == "Ground" then
							local at = w.box(gui)
							t.expect(at.h >= if gui.Name ~= "Ground" then 24 elseif size[2] == 542 then 85 else 100).toBe(true)
							t.expect(at.y + at.h <= equip.y).toBe(true)
						end
					end
					-- the tools stand between tabs and count
					if page == "wings" then
						local sort = w.box(w.button("Sort"))
						for _, name in if size[1] < 900 then { "Tab_wings", "Tab_auras" } else { "Title" } do
							local left = w.box(under(w.find("Window_Wings"), name))
							t.expect(left.x + left.w <= sort.x).toBe(true)
						end
						local show, count = w.box(w.button("Show")), w.box(under(w.find("Window_Wings"), "Count"))
						t.expect(sort.x + sort.w <= show.x and show.x + show.w <= count.x).toBe(true)
					end
					clean(t, w)
				end
			end
		end)
	end)

	t.describe("Weapon slots", function()
		t.it("show the gun of the wing and which wings are in the slots", function()
			local w = open()
			t.expect(slots(w)).toEqual({ "2 off", "3 off" })
			local shown = {}
			for i, cell in w.cells() do
				local corner = under(cell, "Corner")
				shown[i] = if corner then corner:GetAttribute("Shows") else "-"
			end
			t.expect(shown).toEqual({ "2", "-", "3", "-" }) -- they filled themselves, strongest first
			w.pick(MECHANICAL)
			t.expect(texts(w)["Plate Gatling"]).toBe(1)
		end)
		t.it("have their number clear of the ring round a chosen tile before it on a phone", function()
			local w = open({ size = { 640, 302, true } })
			local tile, corner = w.box(under(w.cells()[1], "Tile")), nil
			for _, cell in w.cells() do
				local at, mark = w.box(under(cell, "Tile")), under(cell, "Corner")
				if mark and at.x > tile.x then
					corner = w.box(mark)
					t.expect(corner.x >= at.x).toBe(true)
				end
			end
			t.expect(corner ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("take the wing, and give the slot back with another press", function()
			local w = open()
			w.pick(FIRE)
			t.expect(slots(w)).toEqual({ "2", "3" })
			w.press("Slot3")
			t.expect(w.invoked).toEqual({ { "SetGunSlot", 3, "w4" } })
			w.profile.gunSlots["3"] = "w4"
			w.change()
			t.expect(slots(w)).toEqual({ "2", "3 chosen" })
			t.expect(under(w.cells()[FIRE], "Corner"):GetAttribute("Shows")).toBe("3")
			w.press("Slot3")
			t.expect(w.invoked[2]).toEqual({ "SetGunSlot", 3 })
			clean(t, w)
		end)
		t.it("tell why a wing did not go into one", function()
			local w = open()
			w.answer = function()
				return nil, "not_owned"
			end
			w.pick(FIRE)
			w.press("Slot2")
			t.expect(w.toasts()).toBe(1)
		end)
	end)

	t.describe("Auras", function()
		t.it("show the worn one with what it gives, and take it off", function()
			local w = open()
			w.press("Tab_auras")
			t.expect(w.name()).toBe("Ember Aura")
			t.expect(texts(w)["x1.25"]).toBe(2) -- the aura alone, and with the starter wings
			t.expect(texts(w)["2/30"]).toBe(1)
			t.expect(w.button("Equip").Text).toBe("Take off")
			w.press("Equip")
			t.expect(w.ids()).toEqual({ "EquipAura none" })
			w.profile.equippedAura = nil
			w.change()
			t.expect(w.button("Equip").Text).toBe("Equip")
			clean(t, w)
		end)
		t.it("say where to get the first one", function()
			local w = open({ profile = function(p)
				p.auras, p.equippedAura = {}, nil
			end })
			w.press("Tab_auras")
			local note = under(under(w.find("Window_Wings"), "Nothing"), "Text")
			t.expect(string.find(note.Text, "Aura Zone") ~= nil).toBe(true)
			w.profile.auras = { { id = "a9", auraType = "storm_aura" } }
			w.change()
			t.expect(under(w.find("Window_Wings"), "Nothing")).toBeNil()
			t.expect(w.name()).toBe("Storm Aura")
			clean(t, w)
		end)
	end)

	t.describe("Selling", function()
		local Storage = require("../src/shared/Storage")
		local function sum(profile, id)
			return require("../src/shared/Format").short(Storage.value(profile, require("../src/shared/Rules").findWing(profile, id)))
		end
		-- the server of these tests: the real rules
		local function sells(w)
			w.answer = function(name, id)
				if name == "SellWing" then
					local sold, reason = Storage.sell(w.profile, id)
					w.fire("Profile", w.profile)
					return sold, reason
				elseif name == "SellSpare" then
					local sold, reason = Storage.sellSpare(w.profile, id)
					w.fire("Profile", w.profile)
					return sold, reason
				elseif name == "TurnAura" then
					local turned, reason = Storage.turnAura(w.profile, id)
					w.fire("Profile", w.profile)
					return turned, reason
				end
				return true
			end
			return w
		end
		-- a Phoenix is worn, which pays more than all others: a plain wing that is there twice goes with one tap
		local SHARDS = { "shard", "shard", "shard", "shard", "shard", "fire", "phoenix" }
		local function wearsPhoenix(p)
			p.reached, p.equippedWing = 5, "w8"
			p.nextItemId = 60
		end
		local PHOENIX, FLAME, SHARD1 = 1, 2, 3 -- best first

		t.it("sells a common wing with one tap, says what it gives, and goes on with the next", function()
			local w = sells(open({ wings = SHARDS, profile = wearsPhoenix }))
			w.pick(SHARD1)
			w.press("SellMode")
			t.expect(texts(w)[sum(w.profile, "w2")]).toBe(1)
			t.expect(w.button("Equip")).toBeNil()
			w.press("Sell")
			t.expect(w.ids()).toEqual({ "SellWing w2" })
			t.expect(#w.profile.wings).toBe(7)
			t.expect(w.toasts()).toBe(1)
			t.expect(w.name()).toBe("Shard Wings")
			w.advance(0.5)
			w.press("Sell")
			t.expect(w.ids()[2]).toBe("SellWing w3") -- the one that took its place
			w.press("Back")
			t.expect(w.button("Equip") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("asks once more before a rare one; a double tap is one tap, and the question ends", function()
			local w = sells(open({ wings = SHARDS, profile = wearsPhoenix }))
			w.pick(FLAME)
			w.press("SellMode")
			w.press("Sell")
			w.press("Sell")
			t.expect(w.button("Sell").Text).toBe("Sure?")
			t.expect(texts(w)["Sell Fire Wings?"]).toBe(1)
			t.expect(w.ids()).toEqual({})
			w.advance(4.5)
			t.expect(w.button("Sell").Text).toBe("Sell")
			w.press("Sell")
			w.pick(SHARD1) -- another wing: the question was about the first one
			w.pick(FLAME)
			t.expect(w.button("Sell").Text).toBe("Sell")
			w.press("Sell")
			w.advance(0.5)
			w.press("Sell")
			t.expect(w.ids()).toEqual({ "SellWing w7" })
			clean(t, w)
		end)
		t.it("sells the spare ones after a second tap and keeps three", function()
			local w = sells(open({ wings = SHARDS, profile = wearsPhoenix }))
			w.pick(SHARD1)
			w.press("SellMode")
			t.expect(w.button("SellSpare").Text).toBe("Sell 2 spare")
			w.press("SellSpare")
			t.expect(w.ids()).toEqual({})
			t.expect(texts(w)["Sell 2 Shard Wings? 3 stay."]).toBe(1)
			w.advance(0.5)
			w.press("SellSpare")
			t.expect(w.ids()).toEqual({ "SellSpare shard" })
			w.advance(0.5)
			t.expect(#w.profile.wings).toBe(6)
			t.expect(w.button("SellSpare").Visible).toBe(false)
			clean(t, w)
		end)
		t.it("asks before a Comet, which is common too, and before the wing of a weapon slot", function()
			local w = sells(open({ wings = { "comet", "comet", "shard", "shard", "phoenix" }, profile = function(p)
				p.reached, p.equippedWing, p.gunSlots["3"] = 5, "w6", "w5"
			end }))
			w.press("SellMode")
			for n = 1, #w.cells() do
				w.pick(n)
				local name = w.name()
				if name == "Comet Wings" or name == "Starter Wings" then
					w.press("Sell")
					t.expect(w.button("Sell").Text).toBe("Sure?")
				end
			end
			t.expect(w.ids()).toEqual({})
			for _, own in w.profile.wings do
				t.expect(Storage.asks(w.profile, own)).toBe(own.id ~= "w4") -- the other Shard Wings lie in the slot
			end
			clean(t, w)
		end)
		t.it("sells one wing for a double tap, however the answer and the profile come", function()
			-- the answer after 0.05 s, the changed profile with it or `late` seconds after it
			for _, late in { 0, 1 } do
				local w = open({ wings = SHARDS, profile = wearsPhoenix })
				w.answer = function(_, id)
					w.wait(0.05)
					local sold, reason = Storage.sell(w.profile, id)
					w.spawn(function()
						w.wait(late)
						w.fire("Profile", w.profile)
					end)
					return sold, reason
				end
				-- the server's profile is its own: the client sees only what was sent
				w.fire("Profile", Profile.reconcile(Profile.toSave(w.profile)))
				w.pick(SHARD1)
				w.press("SellMode")
				w.press("Sell")
				w.advance(0.2)
				w.press("Sell")
				w.advance(0.1)
				t.expect(w.ids()).toEqual({ "SellWing w2" })
				w.advance(0.3)
				if late > 0 then -- it is still in the profile
					w.press("Sell")
					t.expect(w.ids()).toEqual({ "SellWing w2" })
					w.advance(1)
				end
				w.press("Sell")
				t.expect(w.ids()).toEqual({ "SellWing w2", "SellWing w3" })
				clean(t, w)
			end
		end)
		t.it("can sell again after a refusal and after an error", function()
			local w = open({ wings = SHARDS, profile = wearsPhoenix })
			w.answer = function()
				w.wait(0.05)
				if #w.invoked > 1 then
					error("lost")
				end
				return nil, "offered"
			end
			w.pick(SHARD1)
			w.press("SellMode")
			for n = 1, 3 do
				w.press("Sell")
				t.expect(#w.invoked).toBe(n)
				w.advance(0.1)
				t.expect(w.button("Sell"):GetAttribute("UiEnabled")).toBe(true)
			end
		end)
		t.it("keeps the list where it is while waiting wings come in", function()
			local many = {}
			for i = 1, 58 do
				many[i] = "shard"
			end
			table.insert(many, "phoenix")
			local w = open({ wings = many, profile = function(p)
				p.reached, p.equippedWing, p.nextItemId = 5, "w60", 61
				p.waiting = {}
				for i = 1, 2 do
					p.waiting[i] = { wingType = "shard", mutation = "normal", stars = 0 }
				end
			end })
			w.answer = function(_, id)
				local sold = Storage.sell(w.profile, id)
				Storage.deliver(w.profile)
				w.fire("Profile", w.profile)
				return sold
			end
			local function grid()
				return under(w.find("Window_Wings"), "Grid")
			end
			local first = grid()
			first.CanvasPosition = roblox.Vector2.new(0, 600)
			w.advance(0.05)
			w.press("SellMode")
			local cells = w.cells()
			w.pick(#cells // 2)
			w.press("Sell")
			w.advance(0.5)
			t.expect(#w.invoked).toBe(1)
			t.expect(texts(w)["1 wing waits: make room"]).toBe(1)
			t.expect(grid() == first).toBe(true)
			t.expect(first.CanvasPosition.Y).toBe(600)
			w.press("Sell")
			w.advance(0.5)
			t.expect(#w.invoked).toBe(2)
			t.expect(under(w.find("Window_Wings"), "Waiting")).toBeNil()
			t.expect(grid().CanvasPosition.Y).toBe(600)
			clean(t, w)
		end)
		t.it("goes on with the next one of before, not with a wing that just came in", function()
			local w = open({ wings = SHARDS, profile = wearsPhoenix })
			w.answer = function(_, id)
				local sold = Storage.sell(w.profile, id)
				table.insert(w.profile.wings, { id = "w20", wingType = "shard", mutation = "normal", stars = 0 }) -- stands between w2 and w3
				w.fire("Profile", w.profile)
				return sold
			end
			w.pick(SHARD1)
			w.press("SellMode")
			w.press("Sell")
			w.advance(0.5)
			w.press("Sell")
			t.expect(w.ids()).toEqual({ "SellWing w2", "SellWing w3" })
			clean(t, w)
		end)
		t.it("says why a wing stays: worn, special; and that one from a trade gives nothing", function()
			local w = open({ wings = { "shard", "fire", "nebula", "ember" }, profile = function(p)
				p.wings[3].traded = true
			end })
			w.press("SellMode") -- the worn one
			t.expect(texts(w)["You wear this one."]).toBe(1)
			t.expect(w.button("Sell"):GetAttribute("UiEnabled")).toBe(false)
			local seen = {}
			for n = 1, #w.cells() do
				w.pick(n)
				seen[w.name()] = under(w.find("Window_Wings"), "Hint").Text .. (if w.button("Sell"):GetAttribute("UiEnabled") then " sells" else "")
			end
			t.expect(seen["Nebula Wings"]).toBe("This one is special: it stays.")
			t.expect(seen["Fire Wings"]).toBe("From a trade: it gives no Coins. sells")
			t.expect(seen["Ember Wings"]).toBe(" sells")
			clean(t, w)
		end)
		t.it("tells a refusal, and forgets the mode with the window", function()
			local w = open({ wings = SHARDS, profile = wearsPhoenix })
			w.answer = function()
				return nil, "offered"
			end
			w.pick(SHARD1)
			w.press("SellMode")
			w.press("Sell")
			local note = under(w.find("Toasts", "Holder"), "Toast")
			local told = false
			for _, part in note:GetDescendants() do
				told = told or (part.ClassName == "TextLabel" and part.Text == "This one is in a trade.")
			end
			t.expect(told).toBe(true)
			w.press("Tab_auras")
			w.press("Tab_wings")
			t.expect(w.button("Equip") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("shows how many won wings wait, and takes the line away when they came in", function()
			local w = open({ profile = function(p)
				p.waiting = { { wingType = "shard", mutation = "normal", stars = 0 }, { wingType = "fire", mutation = "normal", stars = 0 } }
			end })
			t.expect(texts(w)["2 wings wait: make room"]).toBe(1)
			w.profile.waiting = {}
			w.change()
			t.expect(under(w.find("Window_Wings"), "Waiting")).toBeNil()
			t.expect(#w.cells() > 3).toBe(true)
			t.expect(w.name()).toBe("Starter Wings")
			clean(t, w)
		end)
		t.it("turns an aura into its points after a second tap, not the worn one", function()
			local w = sells(open())
			w.press("Tab_auras")
			t.expect(w.button("Turn").Visible).toBe(false)
			t.expect(texts(w)["You wear this one."]).toBe(1)
			w.pick(1)
			t.expect(w.name()).toBe("Frost Aura")
			t.expect(texts(w)[tostring(Storage.auraPoints(w.profile.auras[2]))]).toBe(1)
			w.press("Turn")
			t.expect(w.ids()).toEqual({})
			w.advance(0.5)
			w.press("Turn")
			t.expect(w.ids()).toEqual({ "TurnAura a6" })
			t.expect(#w.profile.auras).toBe(1)
			t.expect(w.profile.auraPoints > 0).toBe(true)
			clean(t, w)
		end)
		t.it("does not take off the worn aura by a double tap on \"Sure?\", where that button comes next on a phone", function()
			local w = sells(open({ size = { 640, 302, true } }))
			w.press("Tab_auras")
			w.pick(1)
			w.press("Turn")
			w.advance(0.5)
			t.expect(w.button("Turn").Text).toBe("Sure?")
			local tap = w.box(w.button("Turn"))
			w.press("Turn")
			t.expect(w.button("Equip").Text).toBe("Take off") -- the worn one is shown now
			local at, x, y = w.box(w.button("Equip")), tap.x + tap.w / 2, tap.y + tap.h / 2
			t.expect(x > at.x and x < at.x + at.w and y > at.y and y < at.y + at.h).toBe(true) -- under the same finger
			w.advance(0.2)
			w.press("Equip")
			t.expect(w.ids()).toEqual({ "TurnAura a6" })
			w.advance(0.5)
			w.press("Equip")
			t.expect(w.ids()).toEqual({ "TurnAura a6", "EquipAura none" })
			clean(t, w)
		end)
		t.it("fits on all screens, at 90 and 115 %", function()
			for _, size in SIZES do
				for _, setting in { 0.9, 1.15 } do
					local w = open({ size = size, wings = { "shard", "shard", "shard", "shard", "shard", "ancient_shard", "nebula", "void", "advanced_mechanical", "advanced_mechanical", "advanced_mechanical", "advanced_mechanical", "advanced_mechanical" }, profile = function(p)
						p.waiting = { { wingType = "shard", mutation = "normal", stars = 0 } }
						p.wings[2].mutation, p.wings[9].mutation, p.wings[9].stars = "corrupted", "celestial", 3
						p.auras[2].auraType = "venom_aura" -- 300 points, the most
						table.insert(p.auras, { id = "a7", auraType = "whisper_aura" })
						p.wings[7].traded, p.wings[10].mutation = true, "corrupted"
					end })
					w.load("Ui").setUiSize(setting, true)
					w.advance(0.1)
					local function look()
						local root = w.find("Window_Wings")
						t.expect(table.concat(cutText(w, root), "; ")).toBe("")
						local body = w.box(w.find("Window_Wings", "Root", "Window", "Body"))
						local boxes = {}
						for _, name in { "SellMode", "Sell", "SellSpare", "Back", "Equip", "Turn", "Slot2", "Slot3", "Trails" } do
							local button = w.button(name)
							if button and button.Visible then
								local at = w.box(button)
								local where = `{name} {size[1]}x{size[2]} at {setting}`
								-- a tablet at 90 % had smaller slot buttons before
								local least = if string.find(name, "^Slot") then 47.9 * math.min(setting, 1) else 47.9
								if size[3] and (at.w < least or at.h < least) then
									error(where .. ` is too small to touch: {at.w}x{at.h}`, 0)
								end
								if name ~= "SellMode" or not size[3] or size[1] > 900 then
									if at.x < body.x or at.x + at.w > body.x + body.w or at.y < body.y or at.y + at.h > body.y + body.h then
										error(where .. " is outside", 0)
									end
								end
								for _, other in boxes do
									if at.x + 0.1 < other.x + other.w and other.x + 0.1 < at.x + at.w and at.y + 0.1 < other.y + other.h and other.y + 0.1 < at.y + at.h then
										error(where .. " lies over " .. other.name, 0)
									end
								end
								at.name = name
								table.insert(boxes, at)
							end
						end
					end
					local sort, title = w.box(w.button("Sort")), under(w.find("Window_Wings"), "Title")
					if title and size[1] > 900 then
						local at = w.box(title)
						if at.x + at.w > sort.x then
							error(`Sort covers the title on {size[1]}x{size[2]} at {setting}: {at.x + at.w} over {sort.x}`, 0)
						end
					end
					for n = 1, #w.cells() do -- "Sell" covers neither the name nor a tag
						w.pick(n)
						local sell = w.box(w.button("SellMode"))
						for _, gui in under(w.find("Window_Wings"), "Pane"):GetDescendants() do
							if gui.Name == "Tag" or gui.Name == "Name" then
								local at = w.box(gui)
								if gui.ClassName == "TextLabel" then -- its words, in the middle of the box
									local wide = w.load("UiScreen").textBounds(gui.Text, "display", gui.TextSize).X * at.w / w.load("UiScreen").sizeOf(gui).X
									at = { x = at.x + (at.w - wide) / 2, y = at.y, w = wide, h = at.h }
								end
								if sell.x + 1 < at.x + at.w and at.x + 1 < sell.x + sell.w and sell.y + 1 < at.y + at.h and at.y + 1 < sell.y + sell.h then
									error(`Sell covers {gui.Name} of {w.name()} on {size[1]}x{size[2]} at {setting}`, 0)
								end
							end
						end
					end
					look()
					w.press("SellMode")
					for n = 1, #w.cells() do
						w.pick(n)
						look()
						if w.button("SellSpare").Visible then
							w.press("SellSpare")
							look()
						end
						if w.button("Sell"):GetAttribute("UiEnabled") then -- all of these ask first
							w.press("Sell")
							t.expect(w.button("Sell").Text).toBe("Sure?")
							look()
						end
					end
					w.press("Tab_auras")
					look() -- the worn one, with the reason why it stays
					w.pick(2) -- the Whisper Aura, below the better Venom Aura
					look()
					t.expect(texts(w)["This one is special: it stays."]).toBe(1)
					w.pick(1)
					look()
					local shows = under(w.button("Turn"), "Words") -- the words of a price button go when there is no room
					t.expect(shows ~= nil and shows.Text).toBe(if w.load("Ui").view().kind == "phone" then "Turn in" else "Turn into")
					w.press("Turn")
					look()
					clean(t, w)
				end
			end
		end)
	end)

	t.describe("Another page", function()
		t.it("stands beside the two, as the book will", function()
			local w = open()
			w.load("Ui").addPage("Wings", { id = "book", title = "Book", art = "star", order = 3, show = function() end, hide = function() end })
			w.press("Tab_book")
			t.expect(#w.find("Window_Wings", "Root", "Window", "Head"):GetChildren()).toBe(0)
			w.change() -- does not draw into it
			w.press("Tab_wings")
			t.expect(w.name()).toBe("Starter Wings")
			clean(t, w)
		end)
	end)

	t.describe("Equipping during the wait", function()
		t.it("sends the newest wing click afterwards, and leaves out those in between", function()
			local w = open()
			w.answer = function()
				w.wait(0.5)
				return true
			end
			for _, n in { SHARD, MECHANICAL, FIRE } do
				w.pick(n)
				w.press("Equip")
			end
			w.press("Equip") -- the same wish once more
			t.expect(w.ids()).toEqual({ "Equip w2" })
			w.advance(2)
			t.expect(w.ids()).toEqual({ "Equip w2", "Equip w4" })
			t.expect(table.concat(w.errors, "; ")).toBe("")
		end)
		t.it("sends the newest aura click, also when it takes the aura off", function()
			local w = open()
			w.answer = function()
				w.wait(0.5)
				return true
			end
			w.press("Tab_auras")
			w.pick(1) -- Frost
			w.press("Equip")
			w.pick(2) -- Ember, worn
			w.press("Equip")
			w.advance(2)
			t.expect(w.ids()).toEqual({ "EquipAura a6", "EquipAura none" })
		end)
		t.it("tells only the last refusal, and works again after it", function()
			local w = open()
			w.answer = function()
				w.wait(0.5)
				return nil, "not_owned"
			end
			w.pick(SHARD)
			w.press("Equip")
			w.pick(FIRE)
			w.press("Equip")
			w.advance(1.2)
			t.expect(#w.ids()).toBe(2)
			t.expect(w.toasts()).toBe(1)
			w.press("Equip")
			w.advance(1)
			t.expect(#w.ids()).toBe(3)
		end)
	end)
end

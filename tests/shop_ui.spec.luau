-- The windows of the station's shops, the Merchant and the planet gate, on a fake client.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Format = require("../src/shared/Format")
local Monetization = require("../src/shared/Monetization")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local cutText = require("./helpers/cut_text")
local roblox = require("@lune/roblox")

local SCREENS = {
	{ "1280x720", 1280, 662, false },
	{ "1024x768 touch", 1024, 710, true },
	{ "800x360 touch", 800, 302, true },
	{ "640x360 touch", 640, 302, true },
	{ "900x560", 900, 502, false },
	{ "1000x700 touch", 1000, 642, true },
	{ "1280x720 at 115 %", 1280, 662, false, 1.15 },
}
local SHOPS = {
	{ "WingShop", "Window_WingShop" }, { "PickaxeShop", "Window_PickaxeShop" }, { "UpgradeShop", "Window_UpgradeShop" },
	{ "Merchant", "Window_Merchant" }, { "PlanetGate", "Window_PlanetGate", { PlanetId = "volcanic" } }, { "AuraShop", "Window_AuraShop" },
}

local BEST = Catalog.pickaxeOrder[#Catalog.pickaxeOrder]

local function open(tag, attributes, profile, screen)
	screen = screen or SCREENS[1]
	local w = Client.new({ width = screen[2], height = screen[3], touch = screen[4] })
	w.load("Ui").setUiSize(screen[5] or 1)
	w.load("State").start()
	w.load("ShopUi").start()
	w.profile = profile
	w.fire("Profile", profile)
	w.prompt(tag, attributes)
	w.advance(0.1)
	return w
end

local function under(gui, name)
	for _, child in gui:GetDescendants() do
		if child.Name == name then
			return child
		end
	end
	return nil
end

local function find(gui, text)
	for _, child in gui:GetDescendants() do
		if child.ClassName == "TextLabel" and string.find(child.Text, text, 1, true) then
			return child
		end
	end
	return nil
end

local function body(w, name)
	return w.find(name, "Root", "Window", "Body")
end

-- The button of what is sold as `id`.
local function buyOf(w, window, id)
	return under(under(body(w, window), "Card_" .. id), "Buy")
end

local function toast(w)
	return w.find("Toasts", "Holder", "Toast"):FindFirstChildOfClass("TextLabel").Text
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

-- Everything in the window can be read, touched and seen: text large enough and not cut off, touch targets,
-- buttons and grounds within the window; what scrolls may be further to the side or down, not cut in the other way.
local function check(t, w, name)
	local Ui = w.load("Ui")
	local kind = Ui.view().kind
	local least = if kind == "phone" then 16 else 18
	local frame = w.find(name, "Root", "Window")
	local s = Ui.view().scale
	local window = w.box(frame)
	local wrong = {}
	for _, gui in frame:GetDescendants() do
		if gui.ClassName == "TextLabel" and gui.Text ~= "" then
			local size = Ui.sizeOf(gui)
			local font = if gui:FindFirstChildOfClass("UIPadding") then "display" else "body"
			local need = Ui.textBounds(gui.Text, font, gui.TextSize, if gui.TextWrapped then size.X else nil)
			if gui.TextSize < least then
				table.insert(wrong, `"{gui.Text}" is {gui.TextSize} high`)
			elseif need.X > size.X + 1 or (gui.TextWrapped and need.Y > size.Y + 1) then
				table.insert(wrong, `"{gui.Text}" needs {need.X}x{need.Y}, has {size.X}x{size.Y}`)
			end
			local face = gui.Parent
			while face ~= frame and face.Name ~= "Face" do
				face = face.Parent
			end
			local box, room = w.box(gui), w.box(face)
			local scroll = if face == frame then gui:FindFirstAncestorOfClass("ScrollingFrame") else nil
			if scroll then -- it stands beside its tile: on the canvas, that is
				room = w.box(scroll)
				room.h = math.max(room.h, scroll.CanvasSize.Y.Offset * s)
			end
			if box.x < room.x - 1 or box.x + box.w > room.x + room.w + 1 or box.y < room.y - 1 or box.y + box.h > room.y + room.h + 1 then
				table.insert(wrong, `"{gui.Text}" goes over the edge of its plate`)
			end
		elseif gui.ClassName == "TextButton" and gui.Active ~= false then
			local size, box = Ui.sizeOf(gui), w.box(gui)
			if size.X < 47.9 or size.Y < 47.9 then
				table.insert(wrong, `{gui.Name} is {size.X}x{size.Y}`)
			end
			local scroll = gui:FindFirstAncestorOfClass("ScrollingFrame")
			local over = 40 * s -- the title plate and the X hang over the edge
			if scroll then
				local at = w.box(scroll)
				if scroll.CanvasPosition then
					box.x, box.y = box.x + scroll.CanvasPosition.X, box.y + scroll.CanvasPosition.Y
				end
				local across = scroll.CanvasSize.X.Offset > 0
				local down = scroll.CanvasSize.Y.Offset > 0
				local right = if across then at.x + scroll.CanvasSize.X.Offset * s else at.x + at.w
				local bottom = if down then at.y + scroll.CanvasSize.Y.Offset * s else at.y + at.h
				if box.x < at.x - 0.1 or box.x + box.w > right + 0.1 or box.y < at.y - 0.1 or box.y + box.h > bottom + 0.1 then
					table.insert(wrong, `{gui.Name} is outside its list`)
				end
			elseif box.x < window.x - over or box.x + box.w > window.x + window.w + over or box.y < window.y - over or box.y + box.h > window.y + window.h + 0.1 then
				table.insert(wrong, `{gui.Name} is outside the window`)
			end
		end
	end
	t.expect(table.concat(wrong, "; ")).toBe("")
	clean(t, w)
end

local function rich()
	local profile = Profile.new()
	profile.coins, profile.auraPoints = 160e12, 340
	profile.pickaxe = "iron"
	profile.upgrades.backpack = 2
	profile.minerals = { quartz = 32, amethyst = 14, glowing_crystal = 3, basalt = 120, obsidian = 45, lava_mineral = 8 }
	profile.auras = { { id = "a1", auraType = "ember_aura" }, { id = "a2", auraType = "solar_aura" } }
	return profile
end

return function(t)
	t.describe("Shop windows", function()
		for _, screen in SCREENS do
			for _, shop in SHOPS do
				for _, state in { "poor", "rich" } do
					t.it(`{shop[1]}, {state}, {screen[1]}: nothing is cut off, too small or outside`, function()
						local w = open(shop[1], shop[3], if state == "rich" then rich() else Profile.new(), screen)
						t.expect(w.find(shop[2]).Enabled).toBe(true)
						check(t, w, shop[2])
					end)
				end
			end
		end
		t.it("closes at 30 studs, and only then", function()
			local w = open("WingShop", nil, rich())
			w.stand(0, 500, 29)
			w.heartbeat:Fire(0.1)
			t.expect(w.find("Window_WingShop").Enabled).toBe(true)
			w.stand(0, 500, 31)
			w.heartbeat:Fire(0.1)
			t.expect(w.find("Window_WingShop").Enabled).toBe(false)
			clean(t, w)
		end)
		t.it("opens before the profile is there and fills itself then", function()
			local w = Client.new({ width = 1280, height = 662 })
			w.load("State").start()
			w.load("ShopUi").start()
			w.prompt("WingShop")
			t.expect(under(body(w, "Window_WingShop"), "Card_fire")).toBeNil()
			w.fire("Profile", rich())
			t.expect(under(body(w, "Window_WingShop"), "Card_fire") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("draws itself again for another kind of screen", function()
			local w = open("WingShop", nil, rich())
			w.resize(800, 302)
			check(t, w, "Window_WingShop")
		end)
	end)

	t.describe("The picture of a card", function()
		t.it("ends above the tag", function()
			for _, screen in SCREENS do
				local w = open("WingShop", nil, rich(), screen)
				for _, id in { "starter", "fire", "nebula" } do
					local card = under(body(w, "Window_WingShop"), "Card_" .. id)
					if card then
						local model, tag = w.box(under(card, "Model")), w.box(under(card, "Tag"))
						t.expect(model.y + model.h <= tag.y + 6 * w.load("Ui").view().scale).toBe(true)
					end
				end
			end
		end)
	end)

	t.describe("Wing shop", function()
		t.it("shows the price, or what is missing and how far one is", function()
			local profile = Profile.new()
			profile.coins = 5e6
			local w = open("WingShop", nil, profile)
			t.expect(under(buyOf(w, "Window_WingShop", "mechanical"), "Price").Text).toBe("25K")
			local fire = buyOf(w, "Window_WingShop", "fire")
			t.expect(under(fire, "Need").Text).toBe("Need 15M")
			t.expect(under(fire, "Fill").Size.X.Scale).toBeCloseTo(0.25)
			fire.Activated:Fire()
			t.expect(#w.invoked).toBe(0)
			profile.coins = 20e6
			w.fire("Profile", profile)
			t.expect(fire.Parent ~= nil).toBe(true) -- the same button: nothing was drawn again
			t.expect(under(fire, "Price").Text).toBe("20M")
			clean(t, w)
		end)
		t.it("buys once, waits for the answer and says it", function()
			local w = open("WingShop", nil, rich())
			function w.answer()
				w.wait(1)
				return true
			end
			local fire = buyOf(w, "Window_WingShop", "fire")
			fire.Activated:Fire()
			fire.Activated:Fire()
			buyOf(w, "Window_WingShop", "mechanical").Activated:Fire()
			t.expect(w.invoked).toEqual({ { "Buy", "wing", "fire" } })
			t.expect(find(fire, "...") ~= nil).toBe(true)
			w.fire("Profile", w.profile) -- comes before the answer
			t.expect(find(fire, "...") ~= nil).toBe(true)
			w.advance(1.1)
			t.expect(toast(w)).toBe("Bought Fire Wings")
			t.expect(find(fire, "...") ~= nil).toBe(true) -- until the profile shows it
			w.fire("Profile", w.profile)
			t.expect(under(fire, "Price").Text).toBe("20M")
			clean(t, w)
		end)
		t.it("says why the server refused", function()
			local w = open("WingShop", nil, rich())
			function w.answer()
				return nil, "inventory_full"
			end
			buyOf(w, "Window_WingShop", "fire").Activated:Fire()
			w.advance(0.1)
			t.expect(toast(w)).toBe("Your wing storage is full.")
		end)
		t.it("tells the chances behind the question mark, and that there are none for some accounts", function()
			for _, screen in SCREENS do
				local w = open("WingShop", nil, rich(), screen)
				local help = under(w.find("Window_WingShop"), "Help")
				help.Activated:Fire()
				t.expect(find(body(w, "Window_WingShop"), "always Normal") ~= nil).toBe(true)
				w.player:SetAttribute("PaidRandomRestricted", false)
				local shown = body(w, "Window_WingShop")
				t.expect(find(shown, "always Normal")).toBeNil()
				for _, text in { "Normal", "80%", "Shiny", "12%", "Charged", "5%", "Celestial", "2.5%", "Corrupted", "0.5%" } do
					t.expect(find(shown, text) ~= nil).toBe(true)
				end
				check(t, w, "Window_WingShop")
				local button = w.box(under(shown, "Back"))
				for _, gui in shown:GetChildren() do
					if gui.Name == "Chance" then
						t.expect(w.box(gui).y + w.box(gui).h < button.y).toBe(true)
					end
				end
				under(shown, "Back").Activated:Fire()
				t.expect(under(shown, "Card_fire") ~= nil).toBe(true)
			end
		end)
	end)

	t.describe("The Nebula Wings in the wing shop", function()
		local function with(id, price, f)
			local pass = Monetization.passes.nebula
			local old = pass.id
			pass.id = id
			local ok, message = pcall(function()
				local w = Client.new({ width = 1280, height = 662 })
				w.price = price or w.price
				w.load("State").start()
				w.load("ShopUi").start()
				w.fire("Profile", Profile.new())
				w.prompt("WingShop")
				f(w, buyOf(w, "Window_WingShop", "nebula"))
				clean(t, w)
			end)
			pass.id = old
			if not ok then
				error(message, 0)
			end
		end
		t.it("glow, and come soon while they have no id", function()
			with(0, nil, function(w, button)
				t.expect(find(button, "Coming soon") ~= nil).toBe(true)
				button.Activated:Fire()
				t.expect(#w.posted).toBe(0)
				local card = under(body(w, "Window_WingShop"), "Card_nebula")
				t.expect(under(card, "Glow") ~= nil and under(card, "Crown") ~= nil).toBe(true)
				t.expect(under(under(body(w, "Window_WingShop"), "Card_void"), "Glow")).toBeNil()
				-- the crown is beside the word, not over it
				local word = find(card, "Exclusive")
				local tag, crown = w.box(word), w.box(under(card, "Crown"))
				local wide = w.load("Ui").textBounds("Exclusive", "display", word.TextSize).X
				t.expect(crown.x + crown.w <= tag.x + (tag.w - wide) / 2 + 1).toBe(true)
			end)
		end)
		t.it("say that they grow, with the numbers they have at the player's highest planet", function()
			with(0, nil, function(w)
				local function card()
					return under(body(w, "Window_WingShop"), "Card_nebula")
				end
				t.expect(find(card(), "Grows with each new planet") ~= nil).toBe(true)
				t.expect(find(card(), "x50") ~= nil).toBe(true)
				local profile = Profile.new()
				profile.unlocked.volcanic = true
				w.fire("Profile", profile)
				t.expect(find(card(), "x300") ~= nil).toBe(true)
			end)
		end)
		t.it("cost what Roblox says, and are owned after that", function()
			with(5, function()
				return { PriceInRobux = 1299, IsForSale = true }
			end, function(w, button)
				t.expect(under(button, "Price").Text).toBe("1,299")
				button.Activated:Fire()
				t.expect(w.posted).toEqual({ { "StoreBuy", "pass", "nebula" } })
				local profile = Profile.new()
				profile.passes.nebula = true
				w.fire("Profile", profile)
				t.expect(find(button, "Owned") ~= nil).toBe(true)
				button.Activated:Fire()
				t.expect(#w.posted).toBe(1)
			end)
		end)
	end)

	t.describe("Pickaxe shop", function()
		t.it("shows which one is in use, the next one and what has to be bought first", function()
			local w = open("PickaxeShop", nil, rich())
			local shown = body(w, "Window_PickaxeShop")
			t.expect(find(buyOf(w, "Window_PickaxeShop", "rusty"), "Owned") ~= nil).toBe(true)
			t.expect(find(under(shown, "Card_iron"), "Using") ~= nil).toBe(true)
			t.expect(under(buyOf(w, "Window_PickaxeShop", "steel"), "Price").Text).toBe("250K")
			t.expect(find(under(shown, "Card_plasma"), "Buy Steel Pickaxe first") ~= nil).toBe(true)
			buyOf(w, "Window_PickaxeShop", "plasma").Activated:Fire()
			t.expect(#w.invoked).toBe(0)
			buyOf(w, "Window_PickaxeShop", "steel").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked).toEqual({ { "Buy", "pickaxe", "steel" } })
		end)
		t.it("starts at the one in use, also when Roblox cuts the first try off", function()
			for _, screen in SCREENS do
				for _, id in { "rusty", "iron", "star_forge", BEST } do
					local profile = rich()
					profile.pickaxe = id
					local w = open("PickaxeShop", nil, profile, screen)
					local goods = under(body(w, "Window_PickaxeShop"), "Goods")
					local card, pad = under(goods, "Card_" .. id), if w.load("Ui").view().kind == "phone" then 14 else 22
					local function check()
						local box, room = w.box(card), w.box(goods)
						if id == BEST then -- the end of the row
							t.expect(box.x >= room.x and box.x + box.w <= room.x + room.w).toBe(true)
						else
							t.expect(box.x - room.x).toBeCloseTo(pad * w.load("Ui").view().scale, 1)
						end
					end
					check()
					local signal = goods:GetPropertyChangedSignal("AbsoluteCanvasSize")
					goods.CanvasPosition = roblox.Vector2.new(0, 0)
					signal:Fire()
					check()
					w.advance(1)
					goods.CanvasPosition = roblox.Vector2.new(7, 0) -- the player scrolls
					signal:Fire()
					t.expect(goods.CanvasPosition.X).toBe(7)
				end
			end
		end)
		t.it("has every name whole on its card", function()
			for _, screen in SCREENS do
				for _, id in { "rusty", "star_forge", "frost_cutter", "acid_drill", "nova_hammer" } do
					local profile = rich()
					profile.pickaxe = id
					local w = open("PickaxeShop", nil, profile, screen)
					for _, card in under(body(w, "Window_PickaxeShop"), "Goods"):GetChildren() do
						if string.match(card.Name, "^Card_") then
							t.expect(table.concat(cutText(w, under(card, "Face")), "; ")).toBe("")
							local name, screen = under(card, "Name"), w.load("UiScreen") -- drawn a little wider than measured
							t.expect(screen.textBounds(name.Text, "display", name.TextSize).X / screen.sizeOf(name).X <= 0.97).toBe(true)
						end
					end
				end
			end
		end)
		t.it("shows only those round the one in use, never all of them", function()
			local function cards(id)
				local profile = rich()
				profile.pickaxe = id
				local list = {}
				for _, card in under(body(open("PickaxeShop", nil, profile, SCREENS[4]), "Window_PickaxeShop"), "Goods"):GetChildren() do
					local name = string.match(card.Name, "^Card_(.+)")
					if name then
						table.insert(list, name)
					end
				end
				return list
			end
			t.expect(cards("rusty")).toEqual({ "rusty", "iron", "steel", "plasma", "magma_drill", "star_forge" })
			t.expect(cards("star_forge")).toEqual({ "magma_drill", "star_forge", "obsidian_forge", "lava_forge", "frost_cutter", "blizzard_cutter", "glacier_cutter" })
			t.expect(cards(BEST)).toEqual({ Catalog.pickaxeOrder[#Catalog.pickaxeOrder - 1], BEST })
		end)
		t.it("keeps its place in the list after a purchase", function()
			local w = open("PickaxeShop", nil, rich())
			local goods = under(body(w, "Window_PickaxeShop"), "Goods")
			local at = goods.CanvasPosition
			w.profile.pickaxe = "steel"
			w.fire("Profile", w.profile)
			local after = under(body(w, "Window_PickaxeShop"), "Goods")
			t.expect(after == goods and after.CanvasPosition == at).toBe(true)
			t.expect(find(under(after, "Card_steel"), "Using") ~= nil).toBe(true)
			clean(t, w)
		end)
	end)

	t.describe("Upgrade shop", function()
		t.it("shows from what to what, with the slots of the pass, and the end", function()
			local profile = rich()
			profile.passes.backpack = true
			profile.upgrades.blast = #Catalog.blast.levels
			local w = open("UpgradeShop", nil, profile)
			local shown = body(w, "Window_UpgradeShop")
			local pack = under(shown, "Card_backpack")
			t.expect(under(pack, "From").Text).toBe("180")
			t.expect(under(pack, "To").Text).toBe("260")
			t.expect(under(under(shown, "Card_blast"), "From").Text).toBe(`+{math.floor(Catalog.blast.levels[#Catalog.blast.levels].bonus * 100 + 0.5)}%`)
			t.expect(under(under(shown, "Card_blast"), "To")).toBeNil()
			t.expect(find(buyOf(w, "Window_UpgradeShop", "blast"), "Max") ~= nil).toBe(true)
			buyOf(w, "Window_UpgradeShop", "backpack").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked).toEqual({ { "Buy", "upgrade", "backpack" } })
			clean(t, w)
		end)
	end)

	t.describe("Upgrades that follow each other", function()
		for _, screen in SCREENS do
			for _, levels in { { 0, 0 }, { 3, 1 }, { 4, 2 }, { #Catalog.backpack.levels - 1, #Catalog.blast.levels - 1 }, { #Catalog.backpack.levels, #Catalog.blast.levels } } do
				t.it(`backpack {levels[1]}, blast {levels[2]}, {screen[1]}: the bar stays on its card`, function()
					local profile = rich()
					profile.passes.backpack = true
					profile.upgrades.backpack, profile.upgrades.blast = levels[1], levels[2]
					local w = open("UpgradeShop", nil, profile, screen)
					check(t, w, "Window_UpgradeShop")
					for _, id in { "backpack", "blast" } do
						local card = under(body(w, "Window_UpgradeShop"), "Card_" .. id)
						local room, bar = w.box(card), under(card, "Level")
						local box = w.box(bar)
						t.expect(box.x + box.w <= room.x + room.w - 4).toBe(true)
						t.expect(find(bar, `Level {profile.upgrades[id]} of {#Catalog[id].levels}`) ~= nil).toBe(true)
					end
				end)
			end
		end
		t.it("cannot be bought at the old price before the new one shows", function()
			local w = open("UpgradeShop", nil, rich())
			local function press()
				buyOf(w, "Window_UpgradeShop", "backpack").Activated:Fire()
			end
			press()
			w.advance(0.05)
			press()
			t.expect(#w.invoked).toBe(1)
			w.profile.upgrades.backpack = 3
			w.fire("Profile", w.profile)
			t.expect(under(buyOf(w, "Window_UpgradeShop", "backpack"), "Price").Text).toBe("10B")
			press()
			t.expect(#w.invoked).toBe(2)
			w.advance(1.1) -- no profile comes: not for ever
			press()
			t.expect(#w.invoked).toBe(3)
			clean(t, w)
		end)
	end)

	t.describe("Aura shop", function()
		t.it("sells for points and says where the others are", function()
			local w = open("AuraShop", nil, rich())
			local shown = body(w, "Window_AuraShop")
			t.expect(under(buyOf(w, "Window_AuraShop", "storm_aura"), "Need").Text).toBe("340/600")
			t.expect(find(under(shown, "Card_solar_aura"), "You found it!") ~= nil).toBe(true)
			t.expect(find(under(shown, "Card_void_aura"), "Meditate in the Aura Zone") ~= nil).toBe(true)
			t.expect(find(under(shown, "Card_whisper_aura"), "Hidden") ~= nil).toBe(true)
			t.expect(find(shown, "Whisper Nebula")).toBeNil() -- not told before it is found
			t.expect(under(under(shown, "Card_void_aura"), "Buy")).toBeNil()
			buyOf(w, "Window_AuraShop", "frost_aura").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked).toEqual({ { "BuyAura", "frost_aura" } })
			under(w.find("Window_AuraShop"), "Help").Activated:Fire()
			t.expect(find(body(w, "Window_AuraShop"), "0.02%") ~= nil).toBe(true)
			clean(t, w)
		end)
	end)

	t.describe("Merchant", function()
		t.it("says what to do with an empty backpack", function()
			local w = open("Merchant", nil, Profile.new())
			local shown = body(w, "Window_Merchant")
			t.expect(under(shown, "Empty").Text).toBe("Mine crystals first")
			t.expect(under(shown, "Sell")).toBeNil()
		end)
		t.it("shows what one gets, sells it all and is empty then", function()
			local profile = Profile.new()
			profile.minerals = { quartz = 32, amethyst = 2 }
			local w = open("Merchant", nil, profile)
			local shown = body(w, "Window_Merchant")
			t.expect(under(shown, "Amount").Text).toBe("6.2K")
			t.expect(under(under(shown, "Mineral_quartz"), "Words").Text).toBe("x32")
			function w.answer()
				return 6200
			end
			under(shown, "Sell").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked).toEqual({ { "SellAll" } })
			t.expect(toast(w)).toBe("Sold for 6.2K Coins")
			profile.minerals = {}
			w.fire("Profile", profile)
			t.expect(under(shown, "Empty") ~= nil).toBe(true)
			t.expect(under(shown, "Total") or under(shown, "Goods")).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("Merchant with a crew", function()
		for _, size in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{size[1]}x{size[2]}: shows what the crew adds, apart from the rest, and says it after the sale`, function()
				local profile = Profile.new()
				profile.minerals = { quartz = 20 }
				profile.crewNote = 200
				local w = open("Merchant", nil, profile, { "", size[1], size[2], size[3] })
				local shown = body(w, "Window_Merchant")
				t.expect(under(shown, "Amount").Text).toBe("2.2K")
				local crew = under(shown, "Crew")
				t.expect(find(crew, "+200") ~= nil).toBe(true)
				local line, bonus, sell = w.box(crew), w.box(under(shown, "Stat")), w.box(under(shown, "Sell"))
				t.expect(bonus.y + bonus.h <= line.y + 0.1 and line.y + line.h <= sell.y + 0.1).toBe(true)
				local got = w.box(under(shown, "Amount"))
				t.expect(got.y + got.h <= bonus.y + 0.1).toBe(true)
				function w.answer()
					return 2222, 202
				end
				under(shown, "Sell").Activated:Fire()
				w.advance(0.1)
				t.expect(toast(w)).toBe("Sold for 2.22K Coins, +202 from your crew")
				clean(t, w)
			end)
			t.it(`{size[1]}x{size[2]}: has room for every number the crew can add`, function()
				for power = 0, 14 do
					local profile = Profile.new()
					for planet in Catalog.planets do
						profile.unlocked[planet] = true
					end
					profile.minerals = { quartz = 20 }
					local real = Rules.crewNote
					Rules.crewNote = function() -- also what no backpack can hold yet
						return 1.234 * 10 ^ power
					end
					local fine, why = pcall(function()
						local w = open("Merchant", nil, profile, { "", size[1], size[2], size[3] })
						check(t, w, "Window_Merchant")
						t.expect(find(under(body(w, "Window_Merchant"), "Crew"), "Crew bonus") ~= nil).toBe(true)
						function w.answer()
							return 1.234 * 10 ^ power, 1.234 * 10 ^ power
						end
						under(body(w, "Window_Merchant"), "Sell").Activated:Fire()
						w.advance(0.1)
						local label = w.find("Toasts", "Holder", "Toast"):FindFirstChildOfClass("TextLabel")
						t.expect(string.find(label.Text, "from your crew", 1, true) ~= nil).toBe(true)
						local Ui = w.load("Ui")
						local room = Ui.sizeOf(label)
						local need = Ui.textBounds(label.Text, "body", label.TextSize, if label.TextWrapped then room.X else nil)
						t.expect(need.X <= room.X + 1 and need.Y <= room.Y + 1).toBe(true)
						clean(t, w)
					end)
					Rules.crewNote = real
					if not fine then
						error(why, 0)
					end
				end
			end)
		end
	end)

	t.describe("Locks at the Merchant", function()
		local function merchant(minerals, screen)
			local profile = Profile.new()
			profile.minerals = minerals
			local w = open("Merchant", nil, profile, screen)
			return w, body(w, "Window_Merchant"), profile
		end
		local function says(shown, id)
			return { under(shown, "Lock_" .. id).Text, under(shown, "Worth_" .. id).Text }
		end
		t.it("says of each mineral what is sold and what stays, on a phone too", function()
			for _, screen in SCREENS do
				local w, shown, profile = merchant({ quartz = 32, amethyst = 2, glowing_crystal = 25, lava_mineral = 8 }, screen)
				profile.locks.amethyst = true
				w.fire("Profile", profile)
				t.expect(says(shown, "quartz")).toEqual({ "Keep", "Sells for 3.2K" })
				t.expect(says(shown, "amethyst")).toEqual({ "Don't keep", "Kept" })
				t.expect(says(shown, "glowing_crystal")).toEqual({ "Keep all", "20 of 25 kept" })
				t.expect(says(shown, "lava_mineral")).toEqual({ "Keep all", "Kept" })
				t.expect(under(shown, "Amount").Text).toBe("153K")
				t.expect(table.concat(cutText(w, shown), "; ")).toBe("")
				clean(t, w)
			end
		end)
		t.it("goes round Keep all, Don't keep, Keep 20 for what an evolution needs", function()
			local w, shown, profile = merchant({ quartz = 32, glowing_crystal = 26 })
			local server = { locks = {} } -- a table of its own, as on a server
			function w.answer(_, id, to) -- as Merchant.lock does it
				return Rules.setLock(server, id, to)
			end
			for n, step in { { true, "Don't keep", "3.2K" }, { false, "Keep 20", "783K" }, { "auto", "Keep all", "183K" }, { true, "Don't keep", "3.2K" } } do
				local before = under(shown, "Amount").Text
				under(shown, "Lock_glowing_crystal").Activated:Fire()
				under(shown, "Lock_glowing_crystal").Activated:Fire() -- before the answer: counts as one
				under(shown, "Sell").Activated:Fire() -- nothing is sold before it is settled
				w.advance(0.1)
				under(shown, "Lock_glowing_crystal").Activated:Fire() -- the answer is there, its profile is not
				w.advance(0.1)
				t.expect(#w.invoked).toBe(n)
				t.expect(w.invoked[n]).toEqual({ "LockMineral", "glowing_crystal", step[1] })
				t.expect(under(shown, "Amount").Text).toBe(before) -- the server decides
				profile = table.clone(profile)
				profile.locks = table.clone(server.locks)
				w.fire("Profile", profile)
				t.expect(under(shown, "Lock_glowing_crystal").Text).toBe(step[2])
				local told = w.find("Toasts", "Holder", "Toast")
				t.expect(if told then toast(w) else nil).toBe(if step[1] == "auto" then "Keeps 20 to evolve wings" else nil)
				w.advance(8) -- the notice goes
				t.expect(under(shown, "Amount").Text).toBe(step[3])
			end
			clean(t, w)
		end)
		t.it("goes to and fro between Keep and Don't keep for the others", function()
			local w, shown, profile = merchant({ quartz = 32 })
			function w.answer(_, id, to)
				return Rules.setLock(profile, id, to)
			end
			for n, step in { { true, "Don't keep" }, { false, "Keep" }, { true, "Don't keep" } } do
				under(shown, "Lock_quartz").Activated:Fire()
				w.advance(0.1)
				w.fire("Profile", profile)
				t.expect(w.invoked[n]).toEqual({ "LockMineral", "quartz", step[1] })
				t.expect(under(shown, "Lock_quartz").Text).toBe(step[2])
			end
			clean(t, w)
		end)
		t.it("says why the server refused, and lets one try again", function()
			local w, shown = merchant({ quartz = 32 })
			function w.answer()
				return nil, "no_profile"
			end
			under(shown, "Lock_quartz").Activated:Fire()
			w.advance(0.1)
			t.expect(toast(w)).toBe("Your data is still loading. Try again in a moment.")
			under(shown, "Lock_quartz").Activated:Fire()
			w.advance(0.1)
			t.expect(#w.invoked).toBe(2)
			clean(t, w)
		end)
		t.it("sells nothing when all is kept", function()
			local w, shown = merchant({ glowing_crystal = 3 })
			t.expect(under(shown, "Sell").Text).toBe("All kept")
			under(shown, "Sell").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked).toEqual({})
			clean(t, w)
		end)
		for _, screen in SCREENS do
			t.it(`{screen[1]}: two whole rows, or a second one that is clearly cut; the last can be scrolled free`, function()
				local w, shown = merchant({ quartz = 32, amethyst = 14, glowing_crystal = 26, basalt = 120, obsidian = 45, lava_mineral = 8 }, screen)
				local list = w.box(under(shown, "Goods"))
				local scale = w.load("Ui").view().scale
				local last, tile = w.box(under(shown, "Lock_lava_mineral")), w.box(under(shown, "Mineral_lava_mineral"))
				local seen, canvas = list.y + list.h, list.y + under(shown, "Goods").CanvasSize.Y.Offset * scale
				t.expect(last.y + last.h <= canvas).toBe(true)
				if w.load("Ui").view().kind == "phone" then
					t.expect(tile.y + 0.5 * tile.h < seen and seen < tile.y + 0.95 * tile.h).toBe(true)
				else
					t.expect(last.y + last.h <= seen).toBe(true)
					t.expect(canvas <= seen).toBe(true) -- nothing to scroll
				end
			end)
		end
		for _, screen in SCREENS do
			t.it(`{screen[1]}: with one, and with all fifteen, nothing is cut off, too small or outside`, function()
				local all = {}
				for id in Catalog.minerals do
					all[id] = 999
				end
				for _, minerals in { { quartz = 1 }, { mutated_energy_stone = 40 }, all } do
					check(t, (merchant(minerals, screen)), "Window_Merchant")
				end
			end)
		end
	end)

	t.describe("Volcanic gate at the station", function()
		local NOTE = "Fly there once to open the portal: 3 min south-west"
		local COST = Catalog.planets.volcanic.unlockCost
		local function gate(reached, coins)
			local profile = Profile.new()
			profile.coins = coins or COST * 1.2
			profile.places.volcanic = reached or nil
			local w = open("PlanetGate", { PlanetId = "volcanic" }, profile)
			return w, body(w, "Window_PlanetGate")
		end
		t.it("still sells a planet not yet reached, and says before and after that one has to fly there", function()
			local w, shown = gate()
			t.expect(find(shown, NOTE) ~= nil).toBe(true)
			under(shown, "Unlock").Activated:Fire()
			w.advance(0.1)
			t.expect(w.invoked[1]).toEqual({ "Buy", "planet", "volcanic" })
			t.expect(toast(w)).toBe("Volcanic Planet unlocked. " .. NOTE .. ".")
			w.profile.unlocked.volcanic = true
			w.fire("Profile", w.profile)
			t.expect(find(shown, NOTE) ~= nil).toBe(true)
			t.expect(find(under(shown, "Unlock"), "Unlocked") ~= nil).toBe(true)
			w.profile.places.volcanic = true
			w.fire("Profile", w.profile)
			t.expect(find(shown, "Fly there")).toBeNil()
			clean(t, w)
		end)
		t.it("says nothing about it to somebody who has been there", function()
			local w, shown = gate(true)
			t.expect(find(shown, "Fly there")).toBeNil()
			under(shown, "Unlock").Activated:Fire()
			w.advance(0.1)
			t.expect(toast(w)).toBe("Volcanic Planet unlocked")
		end)
		t.it("says how many Coins are missing", function()
			local w, shown = gate(true, COST / 4)
			local button = under(shown, "Unlock")
			t.expect(under(button, "Need").Text).toBe("Need " .. Format.short(COST * 3 / 4))
			t.expect(under(button, "Fill").Size.X.Scale).toBeCloseTo(0.25)
			button.Activated:Fire()
			t.expect(#w.invoked).toBe(0)
		end)
		t.it("shows the gate one stands at, also after another one", function()
			local w = gate()
			w.prompt("PlanetGate", { PlanetId = "crystal" })
			t.expect(find(body(w, "Window_PlanetGate"), "Crystal Planet") ~= nil).toBe(true)
			clean(t, w)
		end)
	end)
end

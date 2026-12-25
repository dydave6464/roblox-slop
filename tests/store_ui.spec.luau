-- The Robux store on a fake client: what its buttons say, what can be bought, and "Best value".
local Client = require("./helpers/map_client")
local Monetization = require("../src/shared/Monetization")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local PASSES = { "nebula", "coins2x", "backpack", "meditation2x", "storage", "cubes" }
local PACKS = { "small", "medium", "large" }
local COINS = { small = 10e3, medium = 72e3, large = 432e3 }
local ROBUX = { small = 50, medium = 200, large = 2000 }

local function under(gui, name)
	for _, child in gui:GetDescendants() do
		if child.Name == name then
			return child
		end
	end
	return nil
end

local function says(gui, text)
	for _, child in gui:GetDescendants() do
		if child.ClassName == "TextLabel" and child.Text == text then
			return true
		end
	end
	return false
end

-- options: ids (key -> id, for all others 0), price(key), answer(name), profile, width, height, touch
local function store(options, f)
	local old, keys = {}, {}
	for _, list in { Monetization.passes, Monetization.packs } do
		for key, product in list do
			old[product] = product.id
			product.id = options.ids and options.ids[key] or 0
			keys[product.id] = key
		end
	end
	local ok, message = pcall(function()
		local played = {}
		local w = Client.new({
			width = options.width or 1280, height = options.height or 662, touch = options.touch,
			stubs = { Sounds = { play = function(name) table.insert(played, name) end } },
		})
		w.played = played
		if options.price then
			function w.price(id)
				return options.price(keys[id], w)
			end
		end
		function w.answer(name)
			if options.answer then
				return options.answer(name, w)
			end
			local packs, passes = {}, {}
			for _, key in PACKS do
				packs[key] = { coins = COINS[key], available = true }
			end
			for _, key in PASSES do
				passes[key] = { owned = false, available = true }
			end
			return { packs = packs, passes = passes }
		end
		w.load("State").start()
		w.load("StoreUi").start()
		w.profile = options.profile or Profile.new()
		w.fire("Profile", w.profile)
		w.load("StoreUi").open()
		w.body = w.find("Window_Store", "Root", "Window", "Body")
		function w.buy(name)
			return under(under(w.body, name), "Buy")
		end
		f(w)
		if #w.errors + #w.warnings > 0 then
			error(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; "), 0)
		end
	end)
	for product, id in old do
		product.id = id
	end
	if not ok then
		error(message, 0)
	end
end

local ALL = { nebula = 1, coins2x = 2, backpack = 3, meditation2x = 4, storage = 5, cubes = 6, small = 7, medium = 8, large = 9 }
local function sells(key)
	return { PriceInRobux = ROBUX[key] or 799, IsForSale = true }
end

return function(t)
	t.describe("The price buttons of the store", function()
		t.it("say Coming soon while there is no id, and sell nothing", function()
			store({}, function(w)
				for _, key in PASSES do
					t.expect(says(w.buy("pass_" .. key), "Coming soon")).toBe(true)
					w.buy("pass_" .. key).Activated:Fire()
				end
				for _, key in PACKS do
					t.expect(says(w.buy("pack_" .. key), "Coming soon")).toBe(true)
					w.buy("pack_" .. key).Activated:Fire()
				end
				t.expect(#w.posted).toBe(0)
			end)
		end)
		t.it("wait for the price, then show it and sell", function()
			store({ ids = ALL, price = function(key, w)
				w.wait(1)
				return sells(key)
			end }, function(w)
				local button = w.buy("pass_nebula")
				t.expect(says(button, "...")).toBe(true)
				button.Activated:Fire()
				t.expect(#w.posted).toBe(0)
				w.advance(1.1)
				t.expect(under(button, "Price").Text).toBe("799")
				t.expect(under(w.buy("pack_large"), "Price").Text).toBe("2,000")
				button.Activated:Fire()
				w.buy("pack_small").Activated:Fire()
				t.expect(w.posted).toEqual({ { "StoreBuy", "pass", "nebula" }, { "StoreBuy", "pack", "small", 10e3 } })
			end)
		end)
		t.it("say so when Roblox does not answer or it is off sale, and ask again later", function()
			local good = false
			store({ ids = ALL, price = function(key)
				if key == "coins2x" then
					return { PriceInRobux = 50, IsForSale = good }
				elseif not good then
					error("no answer")
				end
				return sells(key)
			end }, function(w)
				t.expect(says(w.buy("pass_cubes"), "Not for sale now")).toBe(true)
				t.expect(says(w.buy("pass_coins2x"), "Not for sale now")).toBe(true)
				t.expect(says(w.buy("pack_small"), "Not for sale now")).toBe(true)
				w.buy("pass_coins2x").Activated:Fire()
				w.buy("pass_cubes").Activated:Fire()
				w.buy("pack_small").Activated:Fire()
				t.expect(#w.posted).toBe(0)
				good = true
				local window = w.load("Ui").window("Store")
				window.close()
				w.advance(31)
				window.open()
				t.expect(under(w.buy("pass_cubes"), "Price").Text).toBe("799")
			end)
		end)
		t.it("say Owned for a pass one has, bought just now too, with one sound", function()
			local profile = Profile.new()
			profile.passes.cubes = true
			store({ ids = ALL, price = sells, profile = profile }, function(w)
				t.expect(says(w.buy("pass_cubes"), "Owned")).toBe(true)
				w.buy("pass_cubes").Activated:Fire()
				t.expect(#w.posted).toBe(0)
				w.buy("pass_nebula").Activated:Fire()
				local after = Profile.new()
				after.passes.cubes, after.passes.nebula = true, true
				w.fire("Profile", after)
				t.expect(says(w.buy("pass_nebula"), "Owned")).toBe(true)
				local count = 0
				for _, name in w.played do
					count += if name == "purchase_success" then 1 else 0
				end
				t.expect(count).toBe(1)
			end)
		end)
	end)

	t.describe("The Coins of a pack", function()
		-- a server whose amounts can change
		local function selling(f, wait)
			local coins = { small = 10400, medium = 72e3, large = 432e3 }
			store({ ids = ALL, price = sells, answer = function(_, w)
				local packs = {}
				for key, amount in coins do
					packs[key] = { coins = amount, available = true }
				end
				if wait then
					w.wait(wait)
				end
				return { packs = packs, passes = {} }
			end }, function(w)
				f(w, coins)
			end)
		end
		local function news(w)
			local words = {}
			for _, gui in w.playerGui:GetDescendants() do
				if gui.ClassName == "TextLabel" and gui:FindFirstAncestorOfClass("ScreenGui").Name == "Toasts" and gui.Text ~= "" then
					table.insert(words, gui.Text)
				end
			end
			return table.concat(words, "; ")
		end
		t.it("go to the server exactly, as shown and not as they may be by now", function()
			selling(function(w, coins)
				coins.small = 5000
				t.expect(says(under(w.body, "pack_small"), "+10.4K")).toBe(true)
				w.buy("pack_small").Activated:Fire()
				t.expect(w.posted).toEqual({ { "StoreBuy", "pack", "small", 10400 } })
			end)
		end)
		t.it("are waited for: nothing is sold without a number", function()
			selling(function(w)
				w.advance(0.5)
				t.expect(says(under(w.body, "pack_small"), "...")).toBe(true)
				w.buy("pack_small").Activated:Fire()
				t.expect(#w.posted).toBe(0)
				w.buy("pass_nebula").Activated:Fire() -- a pass has no number
				t.expect(#w.posted).toBe(1)
				w.advance(1)
				w.buy("pack_small").Activated:Fire()
				t.expect(w.posted[2]).toEqual({ "StoreBuy", "pack", "small", 10400 })
			end, 1)
		end)
		t.it("follow the server's quote, which says why no prompt has opened", function()
			selling(function(w)
				w.fire("StoreQuote", "small", 12000)
				t.expect(says(under(w.body, "pack_small"), "+12K")).toBe(true)
				t.expect(news(w)).toBe("")
				w.fire("StoreQuote", "small", 5000, "changed")
				t.expect(says(under(w.body, "pack_small"), "+5K")).toBe(true)
				t.expect(news(w)).toBe("This pack gives 5K Coins now. Press Buy again to get it.")
				w.buy("pack_small").Activated:Fire()
				t.expect(w.posted).toEqual({ { "StoreBuy", "pack", "small", 5000 } })
			end)
			selling(function(w)
				w.fire("StoreQuote", "large", 432e3, "waiting")
				t.expect(news(w)).toBe("Your last purchases are still on their way. Try again later.")
				w.fire("StoreQuote", "huge", 1) -- a pack of a later version
			end)
		end)
		t.it("are asked for again when a quote comes while an older answer is on its way", function()
			selling(function(w, coins)
				w.advance(1.1)
				w.fire("Profile", w.profile) -- asks; the server has made its answer already
				coins.small = 5000
				w.advance(0.5)
				w.fire("StoreQuote", "small", 5000, "changed")
				w.advance(2)
				t.expect(says(under(w.body, "pack_small"), "+5K")).toBe(true)
			end, 1)
		end)
	end)

	t.describe("The store", function()
		t.it("waits for its turn when it asks too early", function()
			local early = false
			store({ ids = ALL, price = sells, answer = function(_, w)
				if early then
					return nil, "cooldown"
				end
				return w.usual
			end }, function(w)
				local packs, passes = {}, {}
				for _, key in PACKS do
					packs[key] = { coins = COINS[key], available = true }
				end
				for _, key in PASSES do
					passes[key] = { owned = false, available = true }
				end
				w.usual = { packs = packs, passes = passes }
				local Remotes = w.load("Remotes")
				local ask = Remotes.ask
				function Remotes.ask(name, ...) -- as the real one
					while true do
						local result, reason = ask(name, ...)
						if result ~= nil or reason ~= "cooldown" then
							return result, reason
						end
						w.wait(0.25)
					end
				end
				early = true
				w.fire("Profile", w.profile)
				w.advance(0.3)
				early = false
				w.advance(0.3)
				t.expect(says(under(w.body, "pack_medium"), "+72K")).toBe(true)
			end)
		end)
		t.it("shows the Coins of a pack, and Best value on the one with most for a Robux", function()
			store({ ids = ALL, price = sells }, function(w)
				t.expect(says(under(w.body, "pack_medium"), "+72K")).toBe(true)
				t.expect(says(under(w.body, "pack_medium"), "Best value")).toBe(true) -- 360 for one; 200 and 216
				t.expect(says(under(w.body, "pack_small"), "Best value")).toBe(false)
				t.expect(says(under(w.body, "pack_large"), "Best value")).toBe(false)
			end)
		end)
		t.it("says on each pack how many minutes of this player's mining it is, and that later planets give more", function()
			for _, screen in { { 1280, 662 }, { 640, 302, true } } do
				local profile = Profile.new()
				profile.pickaxe = "steel"
				local coins = {}
				for _, key in PACKS do
					coins[key] = Rules.coinPackAmount(profile, key)
				end
				store({ ids = ALL, price = sells, profile = profile, width = screen[1], height = screen[2], touch = screen[3], answer = function()
					local packs = {}
					for key, amount in coins do
						packs[key] = { coins = amount, available = true }
					end
					return { packs = packs, passes = {} }
				end }, function(w)
					for key, minutes in { small = 12, medium = 72, large = 432 } do
						t.expect(says(under(w.body, "pack_" .. key), `= {minutes} minutes of your normal mining`)).toBe(true)
					end
					t.expect(says(w.body, "A pack is worth minutes of your normal mining, so it gives more Coins on later planets.")).toBe(true)
					w.fire("StoreQuote", "small", coins.small / 12)
					t.expect(says(under(w.body, "pack_small"), "= 1 minute of your normal mining")).toBe(true)
				end)
			end
		end)
		t.it("names no best one while a price is missing", function()
			store({ ids = ALL, price = function(key)
				if key == "large" then
					error("no answer")
				end
				return sells(key)
			end }, function(w)
				t.expect(says(w.body, "Best value")).toBe(false)
			end)
			store({ ids = { small = 7, medium = 8 }, price = sells }, function(w)
				t.expect(says(w.body, "Best value")).toBe(false)
			end)
		end)
		t.it("has rainbow, glow and crown on passes and on nothing else", function()
			store({}, function(w)
				for _, key in PASSES do
					local card = under(w.body, "pass_" .. key)
					t.expect(under(card, "Glow") ~= nil and under(card, "Crown") ~= nil).toBe(true)
				end
				for _, key in PACKS do
					local card = under(w.body, "pack_" .. key)
					t.expect(under(card, "Glow") or under(card, "Crown") or under(card, "Sparkle")).toBeNil()
				end
			end)
		end)
		t.it("stands still with Reduced Motion", function()
			store({}, function(w)
				local light = under(under(w.body, "pass_nebula"), "Halo")
				local function moves()
					w.advance(0.6)
					local before = light.ImageTransparency
					w.rendered:Fire(0.2)
					w.rendered:Fire(0.2)
					return light.ImageTransparency ~= before
				end
				t.expect(moves()).toBe(true)
				w.guiService.ReducedMotionEnabled = true
				t.expect(moves()).toBe(false)
				t.expect(light.ImageTransparency).toBe(0.2)
			end)
		end)
		t.it("says that it is not available when the server does not answer, and comes back", function()
			local down = true
			store({ answer = function()
				if down then
					error("down")
				end
				return { packs = { small = { coins = 5e3 } }, passes = {} }
			end }, function(w)
				t.expect(says(w.body, "The store is not available right now.")).toBe(true)
				t.expect(under(w.body, "Goods").Visible).toBe(false)
				down = false
				w.fire("Profile", w.profile)
				t.expect(says(w.body, "The store is not available right now.")).toBe(false)
				t.expect(under(w.body, "Goods").Visible).toBe(true)
				t.expect(says(under(w.body, "pack_small"), "+5K")).toBe(true)
			end)
		end)
		t.it("keeps its cards and its place when a new profile arrives", function()
			store({}, function(w)
				local goods, card = under(w.body, "Goods"), under(w.body, "pass_cubes")
				w.fire("Profile", w.profile)
				t.expect(under(w.body, "Goods") == goods and under(w.body, "pass_cubes") == card).toBe(true)
			end)
		end)
		for _, screen in { { 1280, 662 }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			for _, ids in { {}, ALL } do
				t.it(`{screen[1]}x{screen[2]}, {if ids == ALL then "with prices" else "coming soon"}: nothing is cut off or too small, and no cards touch`, function()
					store({ ids = ids, price = sells, width = screen[1], height = screen[2], touch = screen[3] }, function(w)
						local Ui = w.load("Ui")
						local least = if Ui.view().kind == "phone" then 16 else 18
						local wrong = {}
						for _, gui in w.find("Window_Store"):GetDescendants() do
							local size = if gui.ClassName == "TextLabel" or gui.ClassName == "TextButton" then Ui.sizeOf(gui) else nil
							if gui.ClassName == "TextLabel" and gui.Text ~= "" and gui.Name ~= "Robux" then -- a sign of three bytes
								local font = if gui:FindFirstChildOfClass("UIPadding") then "display" else "body"
								local need = Ui.textBounds(gui.Text, font, gui.TextSize, if gui.TextWrapped then size.X else nil)
								if gui.TextSize < least or need.X > size.X + 1 or (gui.TextWrapped and need.Y > size.Y + 1) then
									table.insert(wrong, `"{gui.Text}" {gui.TextSize}: needs {need.X}x{need.Y}, has {size.X}x{size.Y}`)
								end
							elseif gui.ClassName == "TextButton" and (size.X < 47.9 or size.Y < 47.9) then
								table.insert(wrong, `{gui.Name} is {size.X}x{size.Y}`)
							end
						end
						local goods = under(w.body, "Goods")
						local s = Ui.view().scale
						local area = w.box(goods)
						local right = area.x + math.max(area.w, goods.CanvasSize.X.Offset * s)
						local bottom = area.y + math.max(area.h, goods.CanvasSize.Y.Offset * s)
						local boxes = {}
						for _, card in goods:GetChildren() do
							if string.find(card.Name, "^pa[cs][ks]_") then
								local box, button = w.box(card), w.box(under(card, "Buy"))
								box.h = math.max(box.h, button.y + button.h - box.y)
								if box.x < area.x or box.y < area.y or box.x + box.w > right or box.y + box.h > bottom then
									table.insert(wrong, card.Name .. " is outside")
								end
								for name, other in boxes do
									if box.x < other.x + other.w and other.x < box.x + box.w and box.y < other.y + other.h and other.y < box.y + box.h then
										table.insert(wrong, card.Name .. " touches " .. name)
									end
								end
								boxes[card.Name] = box
							end
						end
						t.expect(table.concat(wrong, "; ")).toBe("")
					end)
				end)
			end
		end
	end)
end

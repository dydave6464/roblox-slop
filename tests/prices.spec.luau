-- Prices: the four answers a button for Robux has to draw.
local Client = require("./helpers/map_client")
local Monetization = require("../src/shared/Monetization")

return function(t)
	local passKey = next(Monetization.passes)
	local packKey = next(Monetization.packs)

	-- runs f while the products have these ids; the table is shared by all specs
	local function withIds(id, f)
		local pass, pack = Monetization.passes[passKey], Monetization.packs[packKey]
		local a, b = pass.id, pack.id
		pass.id, pack.id = id, id
		local ok, message = pcall(f)
		pass.id, pack.id = a, b
		if not ok then
			error(message, 0)
		end
	end

	t.describe("Prices", function()
		t.it("says soon for what has no id and never asks", function()
			withIds(0, function()
				local world = Client.new({})
				local asked = 0
				function world.price()
					asked += 1
				end
				local Prices = world.load("Prices")
				t.expect((Prices.get("pass", passKey))).toBe("soon")
				t.expect((Prices.get("pack", packKey))).toBe("soon")
				t.expect((Prices.get("pack", "nothing"))).toBe("soon")
				t.expect(asked).toBe(0)
			end)
		end)
		t.it("asks once, then knows the price and tells", function()
			withIds(77, function()
				local world = Client.new({})
				local asked, told = 0, 0
				function world.price(id)
					asked += 1
					world.wait(1)
					return { PriceInRobux = id + 22, IsForSale = true }
				end
				local Prices = world.load("Prices")
				local stop = Prices.onChange(function()
					told += 1
				end)
				t.expect((Prices.get("pass", passKey))).toBe("asking")
				t.expect((Prices.get("pass", passKey))).toBe("asking")
				world.advance(1.1)
				local state, robux = Prices.get("pass", passKey)
				t.expect(state).toBe("price")
				t.expect(robux).toBe(99)
				t.expect(asked).toBe(1)
				t.expect(told).toBe(1)
				stop()
				Prices.get("pack", packKey)
				world.advance(1.1)
				t.expect(told).toBe(1)
			end)
		end)
		t.it("asks again half a minute after no answer", function()
			withIds(77, function()
				local world = Client.new({})
				local asked = 0
				function world.price()
					asked += 1
					error("busy")
				end
				local Prices = world.load("Prices")
				Prices.get("pack", packKey)
				t.expect((Prices.get("pack", packKey))).toBe("none")
				t.expect(asked).toBe(1)
				world.advance(31)
				Prices.get("pack", packKey)
				t.expect(asked).toBe(2)
			end)
		end)
		t.it("has no price for what is off sale", function()
			withIds(77, function()
				local world = Client.new({})
				function world.price()
					return { PriceInRobux = 50, IsForSale = false }
				end
				local Prices = world.load("Prices")
				Prices.get("pass", passKey)
				t.expect((Prices.get("pass", passKey))).toBe("none")
				-- of a developer product Roblox says so although it can be bought
				Prices.get("pack", packKey)
				t.expect((Prices.get("pack", packKey))).toBe("price")
			end)
		end)
	end)
end

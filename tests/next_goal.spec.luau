-- The next goal after First Flight: which thing it names (src/shared/NextGoal.luau), and that the server saves the switch.
local Ascension = require("../src/shared/Ascension")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local NextGoal = require("../src/shared/NextGoal")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

-- A player with an aura, who cannot buy anything.
local function player(coins)
	local p = Profile.new()
	Rules.addAura(p, "ember_aura")
	Explore.discover(p, "crystal")
	p.coins = coins or 0
	return p
end

-- The same player on the way to a planet, with nothing left that the shops could sell for it.
local function equipped(coins)
	local p = player(coins)
	p.pickaxe = Catalog.pickaxeOrder[#Catalog.pickaxeOrder]
	p.upgrades = { backpack = #Catalog.backpack.levels, blast = #Catalog.blast.levels }
	p.equippedWing = Rules.addWing(p, "phoenix", 0).id
	return p
end

local function on(p, ...)
	for _, id in { ... } do
		p.unlocked[id] = true
		Explore.discover(p, id)
	end
	return p
end

return function(t)
	local function says(p, text)
		local now = NextGoal.next(p)
		t.expect(if now then now.text else nil).toBe(text)
	end

	t.describe("The next goal", function()
		t.it("is the way to the next planet, with progress, when nothing else is there to do", function()
			says(equipped(1200), "Volcanic Planet: 1.2K of 11B Coins")
			says(on(equipped(0), "volcanic"), "Frozen Planet: 0 of 10Qa Coins")
		end)
		t.it("is the nearest thing that helps on the way there, not the planet far behind it", function()
			-- 31.4B Coins on Volcanic, where the Star Forge costs 5T and Frozen 10Qa
			local p = on(player(31.4e9), "volcanic")
			p.pickaxe, p.upgrades = "magma_drill", { backpack = 5, blast = 3 }
			p.equippedWing = Rules.addWing(p, "fire", 0).id
			says(p, "Star Forge: 31.4B of 5T Coins")
			-- after an ascension
			p = player(0)
			p.ascension = 1
			says(p, "Bigger backpack: 0 of 2K Coins")
			p.upgrades.backpack = 2
			says(p, "Iron Pickaxe: 0 of 5K Coins")
		end)
		t.it("stays the planet when that is the nearest, or when what is before it only makes the way longer", function()
			local p = player(9e9)
			p.pickaxe, p.upgrades = "plasma", { backpack = 4, blast = 3 } -- next: 20B, 10B and 100B
			p.equippedWing = Rules.addWing(p, "fire", 0).id
			says(p, "Volcanic Planet: 9B of 11B Coins")
		end)
		t.it("never names wings that are no better than the best there are, or that find no room", function()
			for _, coins in { 0, 1e6, 1e10, 1e15, 1e17 } do
				local p = on(player(coins), "volcanic", "frozen")
				p.pickaxe, p.upgrades = Catalog.pickaxeOrder[#Catalog.pickaxeOrder], { backpack = #Catalog.backpack.levels, blast = #Catalog.blast.levels }
				Rules.addWing(p, "phoenix", 0) -- not even worn
				t.expect(NextGoal.purchase(p)).toBeNil()
			end
			local p = player(0)
			p.pickaxe, p.upgrades = "steel", { backpack = 3, blast = 2 }
			t.expect(NextGoal.purchase(p).kind).toBe("wing")
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "starter", 0)
			end
			t.expect(NextGoal.purchase(p).kind == "wing").toBe(false)
		end)
		t.it("is bought when its Coins are there, also beside other things that they could buy", function()
			local p, bought = player(0), 0
			while bought < 40 do
				local saved = NextGoal.purchase(p)
				if not saved then
					break
				end
				p.coins = saved.price - 1
				t.expect(NextGoal.purchase(p).name).toBe(saved.name)
				p.coins = saved.price
				says(p, saved.buy)
				bought += 1
				if saved.kind == "pickaxe" then
					t.expect((Rules.buyPickaxe(p, saved.id))).toBeTruthy()
				elseif saved.kind == "wing" then
					p.coins -= saved.price
					p.equippedWing = Rules.addWing(p, saved.id, 0).id
				else
					t.expect((Rules.buyUpgrade(p, saved.kind))).toBeTruthy()
				end
			end
			t.expect(bought >= 8 and bought < 40).toBe(true) -- all that there is before Volcanic
		end)
		t.it("never goes back to an earlier text while the Coins only grow and nothing is bought", function()
			local planets = {}
			for i, planetId in Catalog.planetOrder do
				table.insert(planets, planetId)
				local before = Catalog.planets[planetId].unlockCost or 0
				local target = if Catalog.planetOrder[i + 1] then Catalog.planets[Catalog.planetOrder[i + 1]].unlockCost else Ascension.price(0)
				for order, pickaxeId in Catalog.pickaxeOrder do
					local price = Catalog.pickaxes[pickaxeId].price or 0
					if price > target or price < before / 10 then
						continue -- not on this planet
					end
					for _, behind in { 0, 2 } do -- upgrades that they have not bought yet
						for _, wingType in { "starter", "phoenix" } do
							local p = on(player(target / 1e7), table.unpack(planets))
							p.pickaxe, p.equippedWing = pickaxeId, Rules.addWing(p, wingType, 0).id
							p.upgrades = {
								backpack = math.clamp(math.round(order / 21 * #Catalog.backpack.levels) - behind, 1, #Catalog.backpack.levels),
								blast = math.clamp(math.round(order / 21 * #Catalog.blast.levels) - behind, 1, #Catalog.blast.levels),
							}
							local seen, last = {}, nil
							while p.coins < target * 1.05 do
								local now = NextGoal.next(p)
								local text = now.longest or now.text
								if text ~= last and seen[text] then
									error(`{planetId}, {pickaxeId}, {behind} behind, {wingType}: back to "{text}" at {p.coins}`, 0)
								end
								seen[text], last = true, text
								p.coins *= 1.01
							end
						end
					end
				end
			end
		end)
		t.it("never names wings exactly as good as the best there are", function()
			local planets = {}
			for _, planetId in Catalog.planetOrder do
				table.insert(planets, planetId)
				for id, wing in Catalog.wings do
					if wing.source == "shop" then
						for _, pickaxeId in Catalog.pickaxeOrder do
							for _, coins in { 0, 1e9, 1e16 } do
								local p = on(player(coins), table.unpack(planets))
								p.pickaxe, p.equippedWing = pickaxeId, Rules.addWing(p, id, 0).id
								p.upgrades = { backpack = #Catalog.backpack.levels, blast = #Catalog.blast.levels }
								local named = NextGoal.purchase(p)
								t.expect(named ~= nil and named.id == id).toBe(false)
							end
						end
					end
				end
			end
		end)
		t.it("does not change because a friend comes or the weather does", function()
			local p = on(player(31.4e9), "volcanic")
			p.pickaxe, p.upgrades = "magma_drill", { backpack = 5, blast = 3 }
			local before = NextGoal.next(p).text
			p.live = { friends = 0.5, group = 0.1, weather = 1 }
			says(p, before)
		end)
		t.it("stays the same line while the Coins change, and is never longer than it says", function()
			local seen = {}
			for _, coins in { 0, 7, 999, 1234, 1999 } do
				for _, p in { player(coins), equipped(coins) } do
					local now = NextGoal.next(p)
					seen[now.longest] = true
					t.expect(#now.text <= #now.longest).toBe(true)
				end
			end
			t.expect(seen).toEqual({ ["Bigger backpack: 88.8Qa of 2K Coins"] = true, ["Volcanic Planet: 88.8Qa of 11B Coins"] = true })
		end)
		t.it("is a purchase that the Coins are there for: planet, backpack, pickaxe, blast", function()
			local p = player(Catalog.planets.volcanic.unlockCost)
			p.equippedWing = Rules.addWing(p, "phoenix", 0).id
			Explore.discover(p, "volcanic")
			says(p, "Unlock the Volcanic Planet on the Star Map")
			p.coins -= 1
			says(p, "Buy a bigger backpack in the Upgrade Shop") -- the cheapest first
			while Rules.buyUpgrade(p, "backpack") do
			end
			says(p, "Buy the Iron Pickaxe in the Pickaxe Shop")
			while Rules.buyPickaxe(p, Catalog.pickaxeOrder[Catalog.pickaxes[p.pickaxe].order + 1]) do
			end
			says(p, "Buy a stronger Wing Blast in the Upgrade Shop")
			while Rules.buyUpgrade(p, "blast") do
			end
			t.expect(string.find(NextGoal.next(p).text, "^Volcanic Planet: ") ~= nil).toBe(true)
		end)
		t.it("is the flight to a planet that can be paid and was never reached, for the map does not sell it before", function()
			local p = player(Catalog.planets.volcanic.unlockCost)
			t.expect({ Explore.unlockFromMap(p, "volcanic") }).toEqual({ false, "not_discovered" })
			says(p, "Fly to the Volcanic Planet: " .. Explore.wayTo("volcanic"))
			Explore.discover(p, "volcanic")
			says(p, "Unlock the Volcanic Planet on the Star Map")
			t.expect((Explore.unlockFromMap(p, "volcanic"))).toBe(true)
			t.expect(string.find(NextGoal.next(p).text, "Volcanic")).toBeNil()
		end)
		t.it("is the flight to a planet that was paid at its gate, as long as the portal says so", function()
			local p = player(Catalog.planets.volcanic.unlockCost + 5e3)
			t.expect((Rules.unlockPlanet(p, "volcanic"))).toBe(true)
			t.expect(Explore.portalState(p, "volcanic")).toBe("unknown")
			says(p, "Fly to the Volcanic Planet: " .. Explore.wayTo("volcanic")) -- before the pickaxe that it could buy
			Explore.discover(p, "volcanic")
			says(p, "Buy a bigger backpack in the Upgrade Shop") -- 5K of Coins: enough for that or for the pickaxe
		end)
		t.it("sends nobody back to planets below the highest one they fly to, and nobody away from the ascension", function()
			-- a save from before the portals: all planets are open, none was reached
			local p = player(0)
			p.places = {}
			for id in Catalog.planets do
				p.unlocked[id] = true
			end
			local last = Ascension.planet()
			local flight = `Fly to the {Catalog.planets[last].name}: {Explore.wayTo(last)}`
			says(p, flight)
			p.coins = Ascension.price(0)
			says(p, flight)
			p.defeatedSince[Catalog.planets[last].boss] = 1
			says(p, "You can ascend: go to the Ascension Gate")
			-- Volcanic was skipped
			p = player(0)
			p.unlocked.volcanic, p.unlocked.frozen = true, true
			Explore.discover(p, "frozen")
			says(p, "Bigger backpack: 0 of 2K Coins")
			p.coins = 2e3
			says(p, "Buy a bigger backpack in the Upgrade Shop")
			-- one that was only looked at, not paid, is not where they are
			p = player(0)
			Explore.discover(p, "toxic")
			p.unlocked.volcanic = true
			says(p, "Fly to the Volcanic Planet: " .. Explore.wayTo("volcanic"))
			-- a new player
			says(player(0), "Bigger backpack: 0 of 2K Coins")
		end)
		t.it("offers the Wing Lab only for a wing that beats the worn one or the weakest on the plot", function()
			local p = on(equipped(), "volcanic")
			local worn = Rules.addWing(p, "phoenix", 0)
			p.equippedWing = worn.id
			for _ = 1, 3 do
				Rules.addWing(p, "ember", 0)
			end
			Rules.addWing(p, "fire", 0)
			p.materials.titan_ember, p.minerals.lava_mineral = 3, 10
			t.expect(string.find(NextGoal.next(p).text, "^Frozen Planet: ") ~= nil).toBe(true)
			p.plot["1"] = Rules.addWing(p, "inferno", 0).id -- x100: neither Ember x60 nor Solar x18
			t.expect(string.find(NextGoal.next(p).text, "^Frozen Planet: ") ~= nil).toBe(true)
			local weak = Rules.addWing(p, "mechanical", 0) -- x2: both beat it, Ember by more
			p.plot["2"] = weak.id
			says(p, "Combine 3 Ember Wings in the Wing Lab")
			p.plot["2"] = nil
			p.equippedWing = p.wings[1].id
			says(p, "Combine 3 Ember Wings in the Wing Lab")
		end)
		t.it("is three wings to combine, but not those on the plot, of others, or with all stars", function()
			local p = player()
			for _ = 1, 3 do
				Rules.addWing(p, "ember", 0)
			end
			says(p, "Combine 3 Ember Wings in the Wing Lab")
			local wing = p.wings[4]
			p.plot["1"] = wing.id
			t.expect(string.find(NextGoal.next(p).text, "Combine")).toBeNil()
			p.plot = {}
			wing.traded = true
			t.expect(string.find(NextGoal.next(p).text, "Combine")).toBeNil()
			wing.traded = nil
			for i = 2, 4 do
				p.wings[i].stars = Catalog.constants.maxStars
			end
			t.expect(string.find(NextGoal.next(p).text, "Combine")).toBeNil()
		end)
		t.it("is a wing to evolve, as soon as all of it is there", function()
			local p = player()
			local wing = Rules.addWing(p, "fire", 0)
			p.materials.titan_ember = 3
			t.expect(string.find(NextGoal.next(p).text, "Evolve")).toBeNil()
			p.minerals.lava_mineral = 10
			says(p, "Evolve your Fire Wings in the Wing Lab")
			t.expect((Rules.evolve(p, wing.id))).toBeTruthy()
			t.expect(string.find(NextGoal.next(p).text, "Evolve")).toBeNil()
		end)
		t.it("is a first aura for who has none", function()
			local p = Profile.new()
			Explore.discover(p, "crystal")
			says(p, "Meditate in the Aura Zone for your first aura")
			p.auraPoints = 50
			says(p, "Buy your first aura in the Aura Shop")
			t.expect((Rules.buyAura(p, "ember_aura"))).toBeTruthy()
			t.expect(string.find(NextGoal.next(p).text, "aura")).toBeNil()
		end)
		t.it("is the ascension after the last planet: the guardian, the Coins, the gate", function()
			local p = player()
			for id in Catalog.planets do
				p.unlocked[id] = true
				Explore.discover(p, id)
			end
			p.pickaxe = Catalog.pickaxeOrder[#Catalog.pickaxeOrder]
			p.upgrades = { backpack = #Catalog.backpack.levels, blast = #Catalog.blast.levels }
			p.equippedWing = Rules.addWing(p, "phoenix", 0).id
			local boss = Catalog.planets[Ascension.planet()].boss
			says(p, `Defeat the {Catalog.bosses[boss].name} to ascend`)
			p.defeatedSince[boss] = 1
			p.coins = 1.25e30
			says(p, "Ascension: 1.25No of 5No Coins")
			p.coins = Ascension.price(0)
			says(p, "You can ascend: go to the Ascension Gate")
		end)
	end)

	t.describe("The switch of the next goal", function()
		t.it("is on at first, lasts, and takes nothing that is no switch", function()
			t.expect(Profile.new().goalOff).toBe(false)
			local p = Profile.new()
			p.goalOff = true
			t.expect(Profile.reconcile(Profile.toSave(p), 1000).goalOff).toBe(true)
			t.expect(Profile.reconcile({ version = 1, goalOff = "yes" }, 1000).goalOff).toBe(false)
		end)
		t.it("is saved by the server", function()
			local w = Fakes.new()
			w.Data.start()
			local handlers = {}
			w.load("src/server/GoalSwitch.luau", { Remotes = { handle = function(name, f)
				handlers[name] = f
			end } }, {}).start()
			local one = w.join(1)
			w.settle()
			t.expect(handlers.GoalOff(one, true)).toBe(true)
			t.expect(w.Data.get(one).goalOff).toBe(true)
			w.advance(1)
			t.expect(select(2, handlers.GoalOff(one, "x"))).toBe("bad_request")
			t.expect(w.Data.get(one).goalOff).toBe(true)
		end)
	end)
end

-- First Flight: its steps and pay, and who is past them.
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local FirstFlight = require("../src/shared/FirstFlight")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Storage = require("../src/shared/Storage")

-- A profile whose steps before `id` are done.
local ORDER = { "fly", "crystal", "mine", "sell", "pickaxe", "place", "collect", "fight" }
local function at(id)
	local p = Profile.new()
	for _, step in ORDER do
		if step == id then
			break
		end
		p.firstFlight[step] = true
	end
	if id ~= "fly" and id ~= "crystal" then
		Explore.discover(p, "crystal")
	end
	return p
end

local function hear(p, ...)
	local counted = FirstFlight.record(p, ...)
	return counted, FirstFlight.pay(p)
end

return function(t)
	t.describe("First Flight steps", function()
		t.it("are paid at once, each only once", function()
			local p = Profile.new()
			local HEARD = {
				{ "fly" },
				{ "visit", { placeId = "crystal", kind = "planet", first = true } },
				{ "mine" },
				{ "sell" },
				{ "pickaxe" },
				{ "display" },
				{ "collect" },
				{ "damage" },
			}
			for i, report in HEARD do
				t.expect(FirstFlight.step(p)).toBe(ORDER[i])
				local before = p.coins
				local _, paid = hear(p, report[1], 5, report[2])
				t.expect(#paid).toBe(1)
				t.expect(paid[1].id).toBe(ORDER[i])
				if ORDER[i] == "pickaxe" then
					t.expect(paid[1].given.wing.wingType).toBe("mechanical")
					t.expect(paid[1].given.wing.mutation).toBe("shiny")
				else
					t.expect(p.coins - before).toBe(paid[1].given.coins)
					t.expect(p.coins > before).toBe(true)
				end
				local counted, again = hear(p, report[1], 5, report[2])
				t.expect(counted).toBe(false)
				t.expect(#again).toBe(0)
			end
			t.expect(FirstFlight.isOver(p)).toBe(true)
			t.expect(FirstFlight.text(p, true)).toBeNil()
			p = Profile.reconcile(Profile.toSave(p), 1000)
			t.expect(FirstFlight.isOver(p)).toBe(true)
			t.expect(#FirstFlight.pay(p)).toBe(0)
		end)
		t.it("may come in any order, and arriving counts as flying", function()
			local p = Profile.new()
			hear(p, "pickaxe", 1, { pickaxe = "iron" })
			t.expect(FirstFlight.step(p)).toBe("fly")
			local _, paid = hear(p, "visit", 1, { placeId = "crystal" })
			t.expect(#paid).toBe(2)
			t.expect(FirstFlight.step(p)).toBe("mine")
			t.expect((hear(p, "visit", 1, { placeId = "volcanic" }))).toBe(false)
			t.expect((hear(p, "visit", 1))).toBe(false)
			t.expect((hear(p, "chest", 1))).toBe(false)
		end)
		t.it("count minerals over a break", function()
			local p = at("mine")
			local _, paid = hear(p, "mine", 2)
			t.expect(#paid).toBe(0)
			t.expect(FirstFlight.text(p, true)).toBe("Tap a crystal and hold to mine: 2 of 5")
			p = Profile.reconcile(Profile.toSave(p), 1000)
			t.expect(FirstFlight.tickPast(p)).toBe(false)
			_, paid = hear(p, "mine", 40)
			t.expect(#paid).toBe(1)
		end)
		t.it("keep the wings of step 5 until there is room, also after leaving", function()
			local p = at("pickaxe")
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "shard", 0)
			end
			local counted, paid = hear(p, "pickaxe", 1)
			t.expect(counted).toBe(true)
			t.expect(#paid).toBe(0)
			t.expect(FirstFlight.step(p)).toBe("pickaxe")
			t.expect(FirstFlight.text(p, true)).toBe("Your wing storage is full: make room for new wings")
			p = Profile.reconcile(Profile.toSave(p), 1000)
			FirstFlight.tickPast(p)
			t.expect(#FirstFlight.pay(p)).toBe(0)
			table.remove(p.wings)
			t.expect(FirstFlight.pay(p)[1].given.wing.wingType).toBe("mechanical")
			t.expect(#FirstFlight.pay(p)).toBe(0)
			t.expect(FirstFlight.step(p)).toBe("place")
		end)
		t.it("the wings of step 5 come after those that wait, and the line asks for room until then", function()
			local p = at("pickaxe")
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "shard", 0)
			end
			for _ = 1, 2 do
				Storage.win(p, "crystal_wings", 0)
			end
			hear(p, "pickaxe", 1)
			for left = 1, 0, -1 do
				Storage.sell(p, p.wings[2].id)
				t.expect(#Storage.deliver(p)).toBe(1)
				t.expect(#p.waiting).toBe(left)
				t.expect(#FirstFlight.pay(p)).toBe(0)
				t.expect(FirstFlight.next(p, true).text).toBe("Your wing storage is full: make room for new wings")
				t.expect(FirstFlight.next(p, true).button).toBe("inventory") -- wings are sold there
			end
			Storage.sell(p, p.wings[2].id)
			t.expect(#Storage.deliver(p)).toBe(0)
			local paid = FirstFlight.pay(p)[1]
			t.expect(paid.given.wing.wingType).toBe("mechanical")
			t.expect(FirstFlight.step(p)).toBe("place")
		end)
		t.it("bring half the energy of a first guardian with the plot's Coins", function()
			local p = at("collect")
			p.unlocked.volcanic = true
			local _, paid = hear(p, "collect", 3)
			t.expect(paid[1].given.energy).toBe(5)
			t.expect(p.energy).toEqual({ crystal = 5 })
		end)
		t.it("do not pay for the Iron Pickaxe before anything was mined, even with a chest on the way", function()
			local p = Profile.new()
			hear(p, "visit", 1, { placeId = "crystal" })
			local chest = 2 * Rewards.perMinute(p) -- what the economy gives a Drift Chest
			t.expect(p.coins + chest < Catalog.pickaxes.iron.price).toBe(true)
		end)
		t.it("count an Energy Crystal like any other crystal", function()
			local p = at("mine")
			hear(p, "mine", 2)
			hear(p, "energy", 1, { planetId = "crystal" })
			t.expect(p.firstFlight.mine).toBe(3)
			local _, paid = hear(p, "energy", 5, { planetId = "crystal" })
			t.expect(paid[1].id).toBe("mine")
		end)
		t.it("put the new wings on when they pay more than the worn ones", function()
			local p = at("pickaxe")
			local before = Rules.coinMultiplier(p)
			local _, paid = hear(p, "pickaxe", 1)
			t.expect(paid[1].worn).toBe(true)
			t.expect(p.equippedWing).toBe(paid[1].given.wing.id)
			t.expect(Rules.coinMultiplier(p) > before).toBe(true)

			p = at("pickaxe")
			local better = Rules.addWing(p, "nebula", 0)
			p.equippedWing = better.id
			_, paid = hear(p, "pickaxe", 1)
			t.expect(paid[1].worn).toBe(false)
			t.expect(p.equippedWing).toBe(better.id)
			t.expect(hear(p, "display", 1)).toBe(true) -- a step without wings changes nothing
			t.expect(p.equippedWing).toBe(better.id)
		end)
		t.it("see somebody fly off, not walk or fall", function()
			local centre = Layout.station.center
			for _, case in {
				{ 0, 503, false },
				{ 100, 510, false },
				{ 0, 560, true },
				{ 260, 500, true },
				{ 260, 400, false },
				{ 0, 450, false },
			} do
				t.expect(FirstFlight.hasTakenOff({ x = centre.x + case[1], y = case[2], z = centre.z })).toBe(case[3])
			end
		end)
	end)

	t.describe("First Flight texts", function()
		t.it("tell how to fly, by what the player has and does", function()
			local p = Profile.new()
			t.expect(FirstFlight.text(p, false)).toBe("Press F to fly and follow the arrow to Crystal Planet")
			t.expect(FirstFlight.text(p, true)).toBe("Tap Fly and follow the arrow to Crystal Planet")
			t.expect(FirstFlight.text(p, true, true)).toBe("Follow the arrow to the Crystal Planet")
			p.tracked = nil -- then the arrow is First Flight's
			t.expect(FirstFlight.text(p, false)).toBe("Press F to fly and follow the arrow to Crystal Planet")
		end)
		t.it("send one who tracks something else to the map first, on foot and in flight", function()
			local p = Profile.new()
			for _, case in { { "toxic", false }, { "toxic", nil }, { nil, false } } do -- the last one: a friend
				p.tracked = case[1]
				for _, flying in { false, true } do
					t.expect(FirstFlight.next(p, true, flying, { leads = case[2] })).toEqual({ text = "Track Crystal Planet on the map", button = "map" })
				end
			end
			p.tracked = "crystal"
			t.expect(FirstFlight.next(p, true, false, { leads = false }).button).toBe("fly")
		end)
		t.it("follow the player's Coins and backpack", function()
			local p = at("sell")
			t.expect(FirstFlight.text(p, true)).toBe("Mine crystals and sell them to the Merchant")
			p.minerals.quartz = 3
			t.expect(FirstFlight.text(p, true)).toBe("Sell your crystals to the Merchant on Crystal Planet")
			p = at("pickaxe")
			t.expect(FirstFlight.text(p, true)).toBe("Mine and sell for the Iron Pickaxe: 5K Coins")
			p.coins = 5000
			t.expect(FirstFlight.text(p, true)).toBe("Buy the Iron Pickaxe at the station's Pickaxe Shop")
		end)
		t.it("name the planet and lead there when the player is somewhere else, as after joining again", function()
			local CENTER = Layout.places.crystal.center
			for _, place in { "space", "volcanic" } do
				local p = at("mine")
				p.firstFlight.mine = 2
				local now = FirstFlight.next(p, true, false, { place = place })
				t.expect(now.text).toBe("Go to Crystal Planet and mine: 2 of 5")
				t.expect(now.arrow.pos).toEqual(CENTER)
				now = FirstFlight.next(at("sell"), true, false, { place = place })
				t.expect(now.text).toBe("Mine crystals to sell on Crystal Planet")
				t.expect(now.arrow.pos).toEqual(CENTER)
				now = FirstFlight.next(at("pickaxe"), true, false, { place = place })
				t.expect(now.text).toBe("Go to Crystal Planet and mine for 5K Coins")
				t.expect(now.arrow.pos).toEqual(CENTER)
				p = at("sell")
				p.minerals.quartz = 3
				now = FirstFlight.next(p, true, false, { place = place })
				t.expect(now.text).toBe("Sell your crystals on Crystal Planet")
				t.expect(now.arrow.pos).toEqual(Layout.planets.crystal.merchant.pos)
			end
			-- on the planet the line speaks of crystals only where they are; from further out the arrow leads there
			local field = Layout.planets.crystal.field.center
			local function there(p, out)
				return FirstFlight.next(p, true, false, { place = "crystal", at = { x = field.x + out, y = field.y + 3, z = field.z } })
			end
			t.expect(there(at("mine"), 150)).toEqual({ text = "Tap a crystal and hold to mine: 0 of 5" })
			local energy = at("sell")
			energy.energy.crystal = 5
			local fight = at("fight")
			fight.energy.crystal = 5
			for text, p in {
				["Fly to the crystals and mine: 0 of 5"] = at("mine"),
				["Fly to the crystals, then mine and sell"] = at("sell"),
				["Fly to the crystals and mine for 5K Coins"] = at("pickaxe"),
				["Fly to the Energy Crystals: 5 of 10"] = fight,
			} do
				for _, out in { 185, 400, 1490 } do
					local now = there(p, out)
					t.expect(now.text).toBe(text)
					t.expect(now.arrow.pos).toEqual(field)
					t.expect(now.arrow.near).toBe(160)
				end
				t.expect(there(p, 100).arrow).toBeNil()
			end
			t.expect(there(energy, 100).text).toBe("Mine crystals to sell, not Energy Crystals")
			t.expect(there(energy, 1000).text).toBe("Fly to the crystals, then mine and sell")
		end)
		t.it("does not flicker at the border: away beyond 180 studs, there within 160", function()
			local field, arena = Layout.planets.crystal.field.center, Layout.planets.crystal.arena
			local fight = at("fight")
			for _, case in {
				{ at("mine"), field, { [159] = { false, false }, [161] = { true, false }, [179] = { true, false }, [181] = { true, true } } },
				{ fight, field, { [159] = { false, false }, [161] = { true, false }, [181] = { true, true } } },
				{ fight, arena.center, { [arena.radius - 11] = { false, false }, [arena.radius - 9] = { true, false }, [arena.radius + 1] = { true, true } }, { state = "active" } },
			} do
				for out, wanted in case[3] do
					for i, before in { true, false } do
						local spot = { x = case[2].x + out, y = case[2].y, z = case[2].z }
						local now = FirstFlight.next(case[1], true, true, { place = "crystal", at = spot, far = before, device = case[4] })
						t.expect({ out, before, now.far == true }).toEqual({ out, before, wanted[i] })
					end
				end
			end
		end)
		t.it("lead to the nearest mineral that breaks soon, and send nobody away who stands at one", function()
			local center = Layout.places.crystal.center
			local spot = { x = center.x + 1200, y = 503, z = center.z }
			local function near(out)
				return { pos = { x = spot.x + out, y = 503, z = spot.z }, name = "Quartz", near = 30 }
			end
			local none = { ore = 900, energy = 900 }
			local function says(p, ore, reach, far)
				return FirstFlight.next(p, true, true, { place = "crystal", at = spot, ore = ore, reach = reach or none, far = far })
			end
			local lines = {
				{ at("mine"), "Tap a crystal and hold to mine: 0 of 5", "Fly to the crystals and mine: 0 of 5" },
				{ at("sell"), "Mine crystals and sell them to the Merchant", "Fly to the crystals, then mine and sell" },
				{ at("pickaxe"), "Mine and sell for the Iron Pickaxe: 5K Coins", "Fly to the crystals and mine for 5K Coins" },
			}
			for _, one in lines do
				local p, mine, fly = one[1], one[2], one[3]
				local close, distant = near(100), near(300)
				t.expect(says(p, close).text).toBe(mine) -- before their eyes
				t.expect(says(p, close).arrow).toBe(close)
				t.expect(says(p, distant).text).toBe(fly)
				t.expect(says(p, distant).arrow).toBe(distant)
				t.expect(says(p, near(1400)).arrow.name).toBe("Crystals") -- the field is nearer
				-- at a hard one: the line stays, the arrow leads to an easy one
				t.expect(says(p, distant, { ore = 5, energy = 900 }).text).toBe(mine)
				t.expect(says(p, distant, { ore = 5, energy = 900 }).arrow).toBe(distant)
				t.expect(says(p, nil, { ore = 5, energy = 900 }, true).text).toBe(mine)
				t.expect(says(p, nil, { ore = 5, energy = 900 }, true).arrow.name).toBe("Crystals")
				-- a step back is not away yet
				t.expect(says(p, nil, { ore = 19, energy = 900 }, false).text).toBe(mine)
				t.expect(says(p, nil, { ore = 19, energy = 900 }, true).text).toBe(fly)
				t.expect(says(p, nil, { ore = 21, energy = 900 }, false).text).toBe(fly)
			end
			local crystals = { ore = 900, energy = 5 } -- an Energy Crystal counts as mined, but nobody buys it
			t.expect(says(lines[1][1], nil, crystals).text).toBe(lines[1][2])
			t.expect(says(lines[2][1], nil, crystals).text).toBe(lines[2][3])
			local fight = at("fight")
			t.expect(says(fight, near(5), crystals).text).toBe("Mine Energy Crystals: 0 of 10")
			t.expect(says(fight, near(5), { ore = 5, energy = 900 }).text).toBe("Fly to the Energy Crystals: 0 of 10")
			local energy = { pos = { x = spot.x + 90, y = 503, z = spot.z }, name = "Energy Crystal", near = 30 }
			local now = FirstFlight.next(fight, true, true, { place = "crystal", at = spot, energy = energy, reach = none })
			t.expect(now).toEqual({ text = "Mine Energy Crystals: 0 of 10", arrow = energy })
		end)
		t.it("lead to the Merchant and the shop", function()
			local p = at("sell")
			p.minerals.quartz = 3
			local now = FirstFlight.next(p, true, false, { place = "crystal" })
			t.expect(now.text).toBe("Sell your crystals to the Merchant")
			t.expect(now.arrow.name).toBe("Merchant")
			t.expect(now.arrow.near <= 12).toBe(true)
			p = at("pickaxe")
			p.coins = 5000
			for place, text in { space = "Buy the Iron Pickaxe at the station", station = "Buy the Iron Pickaxe at the Pickaxe Shop" } do
				now = FirstFlight.next(p, true, false, { place = place })
				t.expect(now.text).toBe(text)
				t.expect(now.arrow.pos).toEqual(Layout.station.shops.pickaxe.pos)
			end
			-- what is in the backpack is worth the rest of the price, or fills it
			p.coins = 4990
			t.expect(FirstFlight.text(p, true, false, { place = "crystal" })).toBe("Mine and sell for the Iron Pickaxe: 5K Coins")
			p.minerals.quartz = 5
			t.expect(FirstFlight.text(p, true, false, { place = "crystal" })).toBe("Sell your crystals to the Merchant")
			p.coins, p.minerals.quartz = 0, Rules.backpackCapacity(p)
			t.expect(FirstFlight.text(p, true, false, { place = "crystal" })).toBe("Sell your crystals to the Merchant")
		end)
		t.it("name the portal where one stands open, after the very first flight", function()
			local gate
			for _, one in Layout.station.gates do
				gate = if one.planetId == "crystal" then one.pos else gate
			end
			local function from(place, p, device)
				local now = FirstFlight.next(p, true, false, { place = place, device = device })
				return { now.text, now.arrow.name, now.arrow.pos }
			end
			local function gated(text)
				return { text, "Crystal Portal", gate }
			end
			local p = at("mine")
			p.firstFlight.mine = 2
			t.expect(from("station", p)).toEqual(gated("Use the Crystal portal and mine: 2 of 5"))
			p = at("sell")
			t.expect(from("station", p)).toEqual(gated("Use the Crystal portal and mine to sell"))
			p.minerals.quartz = 3
			t.expect(from("station", p)).toEqual(gated("Use the Crystal portal and sell crystals"))
			p = at("pickaxe")
			t.expect(from("station", p)).toEqual(gated("Use the Crystal portal and mine for 5K Coins"))
			p.coins = 5000
			for _, id in { "crystal", "volcanic" } do
				t.expect(from(id, p)).toEqual({ "Use the station portal for the Iron Pickaxe", "Station Portal", Layout.returnPortal(id).pos })
			end
			p = at("fight")
			p.energy.crystal = 5
			t.expect(from("station", p, { state = "idle", progress = 1 })).toEqual(gated("Use the Crystal portal for Energy: 6 of 10"))
			t.expect(from("station", p, { state = "active" })).toEqual(gated("Use the Crystal portal and fight the guardian"))
			t.expect(from("station", p, { state = "warning" })).toEqual(gated("A guardian is coming! Use the Crystal portal"))
			p.energy.crystal = 10
			t.expect(from("station", p, { state = "idle" })).toEqual(gated("Use the Crystal portal to call a guardian"))
			-- the first way is a flight, and so is every one to a planet that was never reached
			for _, id in { "fly", "crystal" } do
				t.expect(from("station", at(id))[1]).toBe("Tap Fly and follow the arrow to Crystal Planet")
			end
			p = at("mine")
			p.places = {}
			t.expect(from("station", p)[1]).toBe("Go to Crystal Planet and mine: 0 of 5")
		end)
		t.it("do not send somebody with nothing but Energy Crystals to the Merchant", function()
			local p = at("sell")
			p.energy.crystal = 5
			t.expect(FirstFlight.text(p, true, false, { place = "crystal" })).toBe("Mine crystals to sell, not Energy Crystals")
		end)
		t.it("do not send somebody to the Merchant with minerals that are locked", function()
			for _, step in { "sell", "pickaxe" } do
				local more = if step == "sell" then "Mine crystals and sell them to the Merchant" else "Mine and sell for the Iron Pickaxe: 5K Coins"
				local sells = "Sell your crystals to the Merchant"
				local function says(p)
					return FirstFlight.text(p, true, false, { place = "crystal" })
				end
				local p = at(step)
				p.coins = 4990
				p.minerals.quartz = 5
				t.expect(says(p)).toBe(sells)
				Rules.setLock(p, "quartz", true)
				t.expect(says(p)).toBe(more)
				p.minerals.amethyst = 1 -- this one is for sale
				t.expect(says(p)).toBe(sells)
				-- what the evolutions take is kept without the player's doing
				p = at(step)
				p.coins = 4990
				p.minerals.glowing_crystal = 20
				t.expect(Rules.lockedCount(p)).toBe(20)
				t.expect(says(p)).toBe(more)
				p.minerals.glowing_crystal = 26
				t.expect(Rules.lockedCount(p)).toBe(20)
				t.expect(says(p)).toBe(sells)
			end
		end)
		t.it("point at the button they name, until the player is at the plot", function()
			local p = at("fly")
			t.expect(FirstFlight.next(p, true, false).button).toBe("fly")
			t.expect(FirstFlight.next(p, true, true).button).toBeNil()
			p = at("place")
			t.expect(FirstFlight.next(p, true, false, { plot = false }).button).toBe("plot")
			t.expect(FirstFlight.next(p, true, false, { plot = true })).toEqual({ text = "Tap Open plot and put a wing in a cube" })
			t.expect(FirstFlight.text(p, false, false, { plot = true })).toBe("Press E to open your plot and put a wing in a cube")
			p = at("collect")
			p.plot["1"] = "w1"
			t.expect(FirstFlight.next(p, true, false, { plot = false })).toEqual({ text = "Tap Plot and step on the plate to collect Coins", button = "plot" })
			t.expect(FirstFlight.next(p, true, false, { plot = true })).toEqual({ text = "Step on the plate at your plot to collect Coins" })
			p.plot = {} -- taken away again: nothing would come
			t.expect(FirstFlight.text(p, true, false, { plot = true })).toBe("Tap Open plot and put a wing in a cube")
		end)
		t.it("say how the guardian is called, with what is in the device", function()
			local p = at("fight")
			local function said(place, device)
				local now = FirstFlight.next(p, true, false, { place = place, device = device })
				return now.text, now.arrow and now.arrow.name
			end
			p.energy.crystal = 5
			t.expect({ said("crystal") }).toEqual({ "Mine Energy Crystals: 5 of 10" })
			t.expect({ said("crystal", { state = "idle", progress = 3 }) }).toEqual({ "Mine Energy Crystals: 8 of 10" })
			t.expect({ said("space", { state = "idle", progress = 0 }) }).toEqual({ "Mine Energy on Crystal Planet: 5 of 10", "Crystal Planet" })
			for energy, progress in { [10] = 0, [6] = 4 } do
				p.energy.crystal = energy
				t.expect({ said("crystal", { state = "idle", progress = progress }) }).toEqual({ "Put crystals into the Summoning Device", "Summoning Device" })
				t.expect({ said("space", { state = "idle", progress = progress }) }).toEqual({ "Go to Crystal Planet's Summoning Device", "Summoning Device" })
			end
			p.energy.crystal = 10
			t.expect({ said("crystal", { state = "cooldown", progress = 0 }) }).toEqual({ "Wait: the device must charge up again", "Summoning Device" })
			p.energy.crystal = 0 -- also the fight of somebody else
			t.expect({ said("crystal", { state = "warning", progress = 10 }) }).toEqual({ "A guardian is coming to Crystal Planet!", "Guardian" })
			t.expect({ said("crystal", { state = "active", progress = 10 }) }).toEqual({ "Shoot the guardian: every hit counts!", "Guardian" })
			t.expect({ said("space", { state = "active", progress = 10 }) }).toEqual({ "Fight the guardian on Crystal Planet", "Guardian" })
			local arena = Layout.planets.crystal.arena -- nobody can shoot from outside it
			for out, text in { [arena.radius - 5] = "Shoot the guardian: every hit counts!", [arena.radius + 5] = "Go to the arena and fight the guardian", [1400] = "Go to the arena and fight the guardian" } do
				local now = FirstFlight.next(p, true, false, { place = "crystal", at = { x = arena.center.x - out, y = arena.center.y, z = arena.center.z }, device = { state = "active" } })
				t.expect(now.text).toBe(text)
				t.expect(now.arrow.name).toBe("Guardian")
			end
		end)
		t.it("fit in two lines beside the arrow on the narrowest phone", function()
			local seen = {}
			for _, id in ORDER do
				for _, place in { "station", "space", "crystal", "volcanic" } do
					for _, coins in { 0, 5000 } do
						for _, pack in { 0, 3 } do
							for energy, device in { [0] = { state = "idle" }, [5] = { state = "idle", progress = 1 }, [10] = { state = "cooldown" }, [12] = { state = "idle" }, [1] = { state = "warning" }, [2] = { state = "active" } } do
								local p = at(id)
								p.coins, p.energy.crystal = coins, energy
								p.minerals.quartz = if pack > 0 then pack else nil
								local middle = Layout.planets.crystal.regions[1].middle
								local node = { pos = middle, name = "Quartz", near = 30 }
								for _, here in { {}, { at = middle }, { at = middle, ore = node, energy = node } } :: { any } do
									here.place, here.leads, here.device = place, true, device
									local now = FirstFlight.next(p, true, true, here)
									if now.arrow then
										seen[now.text] = true
									end
								end
							end
						end
					end
				end
			end
			local count = 0
			for text in seen do
				local lines, line = 1, 0
				count += 1
				for word in string.gmatch(text, "%S+") do
					if line > 0 and line + 1 + #word > 22 then
						lines, line = lines + 1, 0
					end
					line += #word + (if line > 0 then 1 else 0)
				end
				t.expect(if lines <= 2 then "fits" else text).toBe("fits")
			end
			t.expect(count > 10).toBe(true)
		end)
		t.it("give a window all steps with their pay", function()
			local p = at("sell")
			local view = FirstFlight.view(p)
			t.expect(#view).toBe(8)
			t.expect(view[3].done and view[3].progress == 5).toBe(true)
			t.expect(view[4].done).toBe(false)
			t.expect(view[5].reward).toBe("Shiny Mechanical Wings")
			t.expect(view[8].reward).toBe(Rewards.text(Rewards.preview(p, { minutes = 2 })))
		end)
	end)

	t.describe("First Flight for players from before", function()
		local PAST = {
			["a better pickaxe"] = function(p)
				p.pickaxe = "steel"
			end,
			["a bigger backpack"] = function(p)
				p.upgrades.backpack = 1
			end,
			["a stronger blast"] = function(p)
				p.upgrades.blast = 1
			end,
			["the second planet"] = function(p)
				p.unlocked[Catalog.planetOrder[2]] = true
			end,
			["the last planet"] = function(p)
				p.unlocked[Catalog.planetOrder[#Catalog.planetOrder]] = true
			end,
			["a guardian's material, also a spent one"] = function(p)
				p.materials.golem_core = 0
			end,
			["minerals in the backpack"] = function(p)
				p.minerals.quartz = 1
			end,
			["energy, also spent"] = function(p)
				p.energy.crystal = 0
			end,
			["a second wing"] = function(p)
				Rules.addWing(p, "shard", 0)
			end,
			["a wing that was traded away"] = function(p)
				Rules.addWing(p, "shard", 0)
				table.remove(p.wings)
			end,
		}
		for name, change in PAST do
			t.it(`ticks the first four steps without pay with {name}`, function()
				local p = Profile.new()
				p.firstFlight = nil
				change(p)
				p = Profile.reconcile(p, 1000)
				t.expect(FirstFlight.tickPast(p)).toBe(true)
				for i = 1, 4 do
					t.expect(p.firstFlight[ORDER[i]]).toBe(true)
				end
				t.expect(p.firstFlight.pickaxe == true).toBe(p.pickaxe ~= "rusty")
				t.expect(p.firstFlight.fight == true).toBe(next(p.materials) ~= nil)
				t.expect(#FirstFlight.pay(p)).toBe(0)
				t.expect(p.coins).toBe(0)
				t.expect(FirstFlight.tickPast(p)).toBe(false)
			end)
		end
		t.it("ticks nothing for somebody who only meditated or bought Coins or a pass", function()
			local p = Profile.new()
			p.coins, p.auraPoints = 1e6, 50
			table.insert(p.auras, { id = "a2", auraType = "ember_aura" })
			table.insert(p.wings, { id = "w3", wingType = "nebula", mutation = "normal", stars = 0 })
			p.nextItemId, p.passes.nebulaGranted = 4, true
			t.expect(FirstFlight.tickPast(p)).toBe(true) -- remembers that it looked
			t.expect(p.firstFlight).toEqual({ fly = 0 })
			t.expect(FirstFlight.step(p)).toBe("fly")
		end)
		t.it("looks once: gifts to a new player before the first step do not make them an old one", function()
			local p = Profile.new()
			FirstFlight.tickPast(p)
			Rewards.give(p, { energy = 5, wing = { wingType = "shard", mutation = "shiny" } })
			p = Profile.reconcile(Profile.toSave(p), 1000)
			t.expect(FirstFlight.tickPast(p)).toBe(false)
			t.expect(FirstFlight.doneCount(p)).toBe(0)
			t.expect(#FirstFlight.pay(p)).toBe(0)
			local _, paid = hear(p, "fly", 1)
			t.expect(#paid).toBe(1)
		end)
	end)
end

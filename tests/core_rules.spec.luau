-- The rules of the station's Core: what a mineral is worth to it, how much it takes, what it pays, who helped most.
local Catalog = require("../src/shared/Catalog")
local CoreRules = require("../src/shared/CoreRules")
local Economy = require("../src/shared/Economy")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local NOW = 1_700_000_000

local function player(planet, pickaxe, backpack, minerals)
	local p = Profile.new()
	for _, id in Catalog.planetOrder do
		p.unlocked[id] = true
		if id == planet then
			break
		end
	end
	p.pickaxe, p.upgrades.backpack = pickaxe, backpack
	p.minerals = minerals
	return p
end
local function newcomer(minerals)
	return player("crystal", "rusty", 0, minerals or {})
end
local function rich(minerals)
	return player("celestial", "nova_hammer", 7, minerals or {})
end

return function(t)
	t.describe("CoreRules", function()
		t.it("counts by the giver's own mining, whatever multiplies their Coins", function()
			local p = newcomer()
			local minutes = CoreRules.minutesOf(p, "quartz")
			t.expect(minutes).toBeCloseTo(100 / Economy.minedPerMinute("crystal", "rusty", 20), 1e-9)
			p.passes.coins2x, p.ascension = true, 3
			p.wings = { { id = "w1", wingType = "seraph", mutation = "corrupted", stars = 3 } }
			p.equippedWing = "w1"
			t.expect(CoreRules.minutesOf(p, "quartz")).toBeCloseTo(minutes, 1e-9)
			t.expect(CoreRules.minutesOf(rich(), "quartz") < 1e-9).toBe(true)
		end)

		t.it("lets every stage fill it in about the same time", function()
			-- a minute of mining only what it takes, by the numbers of Economy
			for _, stage in {
				{ "crystal", "rusty", 0 }, { "crystal", "iron", 1 }, { "volcanic", "plasma", 3 }, { "frozen", "star_forge", 4 }, { "toxic", "frost_cutter", 5 },
				{ "celestial", "nova_hammer", 6 }, { "celestial", "nova_hammer", 7 },
			} do
				local p = player(stage[1], stage[2], stage[3], {})
				local best = 0
				for tier, hop in { common = 1.6, uncommon = 2.6 } do
					local id = Catalog.planets[stage[1]].minerals[tier]
					local mineral, pickaxe = Catalog.minerals[id], Catalog.pickaxes[stage[2]]
					local each = (math.ceil(mineral.health / pickaxe.power) * Catalog.constants.mineCooldown + hop) / 0.65
					local mined = math.min(60 / each, Economy.NODES[tier] * 0.75 * 60 / (mineral.respawn + each))
					best = math.max(best, mined * pickaxe.yield * CoreRules.minutesOf(p, id))
				end
				local whole = CoreRules.need(1) / best
				t.expect(if whole >= 8 and whole <= 30 then "fine" else `{stage[1]} {stage[2]}: {whole} minutes`).toBe("fine")
			end
		end)

		t.it("takes common and uncommon minerals, nothing else", function()
			local p = newcomer({ quartz = 5, amethyst = 2, glowing_crystal = 3, basalt = 1, nonsense = 9 })
			t.expect(CoreRules.givable(p)).toEqual({ "quartz", "amethyst", "basalt" })
			for _, bad in { "glowing_crystal", "nonsense", "", 7, {}, 0 / 0 } do
				t.expect(CoreRules.spare(p, bad)).toBe(0)
				t.expect({ CoreRules.plan(CoreRules.new(), p, 1, 1, NOW, bad :: any) }).toEqual({ nil, "nothing" })
			end
		end)

		t.it("never takes what the Merchant keeps", function()
			local p = newcomer({ quartz = 5, amethyst = 2 })
			local before = Rules.kept
			Rules.kept = function(_, id)
				return if id == "quartz" then 4 elseif id == "amethyst" then 2 else 0
			end
			local ok, err = pcall(function()
				t.expect(CoreRules.givable(p)).toEqual({ "quartz" })
				t.expect(CoreRules.give(CoreRules.new(), p, 1, "A", 1, NOW).count).toBe(1)
				t.expect(p.minerals).toEqual({ quartz = 4, amethyst = 2 })
			end)
			Rules.kept = before
			assert(ok, err)
		end)

		t.it("leaves locked minerals in the backpack, also those of an evolution", function()
			local p = newcomer({ quartz = 5, amethyst = 2 })
			t.expect(Rules.setLock(p, "quartz", true)).toBe(true)
			t.expect(CoreRules.givable(p)).toEqual({ "amethyst" })
			t.expect({ CoreRules.give(CoreRules.new(), p, 1, "A", 1, NOW, "quartz") }).toEqual({ nil, "nothing" })
			t.expect(CoreRules.give(CoreRules.new(), p, 1, "A", 1, NOW).count).toBe(2)
			t.expect(p.minerals).toEqual({ quartz = 5 })
			for id, mineral in Catalog.minerals do
				local needs = Rules.evolveNeeds(id)
				if needs and CoreRules.TIERS[mineral.tier] then
					local q = newcomer({ [id] = needs + 3 })
					q.locks[id] = "auto"
					t.expect(CoreRules.spare(q, id)).toBe(3)
				end
			end
		end)

		t.it("leaves what crewmates have added for the next sale", function()
			local p = newcomer({ quartz = 10 })
			Rules.noteCrew(p, "quartz", 10, 0.1)
			local note = p.crewNote
			t.expect(note > 0).toBe(true)
			t.expect(CoreRules.give(CoreRules.new(), p, 1, "A", 1, NOW).count).toBe(10)
			t.expect(p.crewNote).toBe(note)
			p.minerals.quartz = 1
			local coins, crew = Rules.sellAll(p)
			t.expect(crew).toBe(math.floor(note * Rules.coinMultiplier(p)))
			t.expect(coins > crew).toBe(true)
			t.expect(p.crewNote).toBe(0)
		end)

		t.it("pays half of what the Merchant pays, and takes the minerals", function()
			local p, sold = newcomer({ quartz = 7, amethyst = 1, glowing_crystal = 2 }), newcomer({ quartz = 7, amethyst = 1 })
			p.passes.coins2x, sold.passes.coins2x = true, true
			local core = CoreRules.new()
			local given = CoreRules.give(core, p, 1, "A", 1, NOW)
			t.expect(given.count).toBe(8)
			t.expect(given.coins).toBe(math.floor(Rules.sellAll(sold) / 2))
			t.expect(p.coins).toBe(given.coins)
			t.expect(p.minerals).toEqual({ glowing_crystal = 2 })
			t.expect(core.filled > 0 and core.filled < 1).toBe(true)
			t.expect({ CoreRules.give(core, p, 1, "A", 1, NOW) }).toEqual({ nil, "nothing" })
		end)

		t.it("takes only as many as it needs, the cheapest first, and nothing when it is full", function()
			local p = newcomer({ quartz = 100, amethyst = 100 })
			local core = CoreRules.new()
			core.filled = 0.9
			local given = CoreRules.give(core, p, 1, "A", 1, NOW)
			t.expect(core.filled).toBe(1)
			t.expect(given.list[1].mineralId).toBe("quartz")
			-- not one too many
			local last = given.list[#given.list]
			t.expect(given.part - CoreRules.minutesOf(p, last.mineralId) / CoreRules.need(1) < 0.1).toBe(true)
			local before = table.clone(p.minerals)
			local coins = p.coins
			t.expect({ CoreRules.give(core, p, 1, "A", 1, NOW) }).toEqual({ nil, "full" })
			t.expect({ CoreRules.give(core, p, 2, "B", 5, NOW, "amethyst") }).toEqual({ nil, "full" })
			t.expect(p.minerals).toEqual(before)
			t.expect(p.coins).toBe(coins)
		end)

		t.it("takes at most half from one player while others help too, also in many small gifts", function()
			local core, p, other = CoreRules.new(), newcomer({ quartz = 1e6 }), newcomer({ quartz = 1 })
			CoreRules.give(core, other, 2, "B", 2, NOW)
			other.minerals.quartz = 1e6
			for _ = 1, 40 do
				p.minerals = { quartz = 20 }
				CoreRules.give(core, p, 1, "A", 2, NOW)
			end
			p.minerals.quartz = 1e6
			CoreRules.give(core, p, 1, "A", 2, NOW)
			t.expect({ CoreRules.give(core, p, 1, "A", 2, NOW) }).toEqual({ nil, "half" })
			t.expect(core.filled).toBeCloseTo(0.5, 0.01)
			CoreRules.give(core, other, 2, "B", 2, NOW)
			t.expect(core.filled).toBe(1)
		end)

		t.it("takes all of it from one who is alone, and what was given alone does not count as their half", function()
			local core, p = CoreRules.new(), newcomer({ quartz = 1e6 })
			CoreRules.give(core, p, 1, "A", 1, NOW)
			t.expect(core.filled).toBe(1)
			local next = CoreRules.new()
			p.minerals = { quartz = 130 }
			CoreRules.give(next, p, 1, "A", 1, NOW)
			t.expect(next.filled > 0.6).toBe(true)
			p.minerals = { quartz = 1e6 }
			CoreRules.give(next, p, 1, "A", 2, NOW) -- somebody came
			t.expect(next.filled).toBe(1)
		end)

		t.it("sets no limit for one whose company is idle", function()
			local core, p = CoreRules.new(), newcomer({ quartz = 1e6 })
			t.expect(CoreRules.limited(core, 1, 2, NOW)).toBe(false)
			CoreRules.give(core, p, 1, "A", 2, NOW)
			t.expect(core.filled).toBe(1)
		end)

		t.it("lifts the limit 5 minutes after the other's last gift, and sets it again with the next", function()
			local core, p = CoreRules.new(), newcomer({ quartz = 1e6 })
			local function other(at)
				t.expect(CoreRules.give(core, newcomer({ quartz = 1 }), 2, "B", 2, at).count).toBe(1)
			end
			other(NOW)
			CoreRules.give(core, p, 1, "A", 2, NOW + 10)
			t.expect({ CoreRules.plan(core, p, 1, 2, NOW + 299) }).toEqual({ nil, "half" })
			t.expect(CoreRules.plan(core, p, 1, 2, NOW + 300).count > 0).toBe(true)
			t.expect(CoreRules.plan(core, p, 1, 1, NOW + 10).count > 0).toBe(true) -- the other has left
			other(NOW + 320)
			t.expect({ CoreRules.plan(core, p, 1, 2, NOW + 321) }).toEqual({ nil, "half" })
			CoreRules.give(core, p, 1, "A", 2, NOW + 620)
			t.expect(core.filled).toBe(1)
			-- a gift to this one says nothing about the next
			CoreRules.called(core, NOW + 621)
			t.expect(CoreRules.limited(core, 1, 2, NOW + 621)).toBe(false)
		end)

		t.it("limits each of twelve while any other helps, and nobody when only one does", function()
			local core = CoreRules.new()
			for i = 1, 12 do
				CoreRules.give(core, newcomer({ quartz = 1 }), i, "P" .. i, 12, NOW + i)
			end
			for i = 1, 12 do
				t.expect(CoreRules.limited(core, i, 12, NOW + 300)).toBe(true)
			end
			-- only the last gift is still fresh: its giver goes on without a limit, the others have one
			t.expect(CoreRules.limited(core, 12, 12, NOW + 311)).toBe(false)
			t.expect(CoreRules.limited(core, 1, 12, NOW + 311)).toBe(true)
			t.expect(CoreRules.limited(core, 1, 12, NOW + 312)).toBe(false)
		end)

		t.it("needs more with more players, and what is in it stays when they come and go", function()
			t.expect(CoreRules.need(12)).toBe(12 * CoreRules.need(1))
			t.expect(CoreRules.need(0)).toBe(CoreRules.need(1))
			local core = CoreRules.new()
			local a = CoreRules.give(core, newcomer({ quartz = 20 }), 1, "A", 1, NOW)
			local b = CoreRules.give(core, newcomer({ quartz = 20 }), 2, "B", 12, NOW)
			t.expect(b.part * 12).toBeCloseTo(a.part, 1e-9)
			t.expect(core.filled).toBeCloseTo(a.part + b.part, 1e-9)
		end)

		t.it("is filled by one rich and eleven new players, each part like the others'", function()
			local core, rounds = CoreRules.new(), 0
			local all = {}
			for i = 1, 12 do
				all[i] = if i == 1 then rich() else newcomer()
			end
			local parts = {}
			while core.filled < 1 and rounds < 200 do
				rounds += 1
				for i, p in all do
					-- half a minute of their mining, as minerals of their own planet
					local id = if i == 1 then "star_glass" else "quartz"
					p.minerals = { [id] = math.max(math.floor(0.5 / CoreRules.minutesOf(p, id)), 1) }
					local given = CoreRules.give(core, p, i, "P" .. i, 12, NOW)
					parts[i] = (parts[i] or 0) + (if given then given.part else 0)
				end
			end
			t.expect(core.filled).toBe(1)
			t.expect(rounds >= 18 and rounds <= 24).toBe(true)
			t.expect(parts[1] / parts[2]).toBeCloseTo(1, 0.2)
		end)

		t.it("lists today's three best, also with the same name and after they left, and begins anew each day", function()
			local core = CoreRules.new()
			for i, count in { 5, 20, 10, 1 } do
				CoreRules.give(core, newcomer({ quartz = count }), i, if i < 3 then "Sam" else "P" .. i, 12, NOW)
			end
			local best = CoreRules.best(core)
			t.expect(#best).toBe(3)
			t.expect({ best[1].name, best[2].name, best[3].name }).toEqual({ "Sam", "P3", "Sam" })
			t.expect(best[1].power).toBe(math.floor(20 * CoreRules.minutesOf(newcomer(), "quartz") * CoreRules.POWER + 0.5))
			CoreRules.called(core, NOW)
			t.expect(core.filled).toBe(0)
			t.expect(#CoreRules.best(core)).toBe(3) -- of the day, not of one Core
			t.expect(CoreRules.newDay(core, NOW + 60)).toBe(false)
			t.expect(CoreRules.newDay(core, NOW + 86400)).toBe(true)
			t.expect(CoreRules.best(core)).toEqual({})
		end)

		t.it("rests an hour after a call", function()
			local core = CoreRules.new()
			t.expect(CoreRules.readyAt(core, NOW)).toBe(NOW)
			CoreRules.called(core, NOW)
			t.expect(CoreRules.readyAt(core, NOW + 1000)).toBe(NOW + 3600)
			t.expect(CoreRules.readyAt(core, NOW + 5000)).toBe(NOW + 5000)
		end)

		t.it("says 100 % only when it is full, and shows the first bit", function()
			t.expect(CoreRules.percent(0)).toBe("0 %")
			t.expect(CoreRules.percent(1e-7)).toBe("1 %")
			t.expect(CoreRules.percent(0.29)).toBe("29 %")
			t.expect(CoreRules.percent(0.9999)).toBe("99 %")
			t.expect(CoreRules.percent(1)).toBe("100 %")
		end)

		t.it("holds with the numbers of the last planet", function()
			local p = rich({ star_glass = 2560 })
			p.wings = { { id = "w1", wingType = "seraph", mutation = "corrupted", stars = 3 } }
			p.equippedWing, p.ascension = "w1", 50
			local core = CoreRules.new()
			local given = CoreRules.give(core, p, 1, "A", 12, NOW)
			t.expect(given.count).toBe(2560)
			t.expect(given.coins > 0 and given.coins < math.huge).toBe(true)
			t.expect(core.filled > 0.02 and core.filled < 0.2).toBe(true)
		end)
	end)
end

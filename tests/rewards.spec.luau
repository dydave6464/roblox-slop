-- Rewards: all or nothing, and what the texts say.
local Catalog = require("../src/shared/Catalog")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local ALL = {
	minutes = 2,
	coins = 7,
	auraPoints = 30,
	energy = 5,
	fragments = 1,
	materials = { golem_core = 2 },
	wing = { wingType = "mechanical", mutation = "shiny" },
	trail = "stardust",
}

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

return function(t)
	t.describe("Rewards.give", function()
		t.it("gives everything once and says what", function()
			local p = Profile.new()
			p.coins, p.earned, p.fragments.crystal = 100, 100, 3
			local given = Rewards.give(p, ALL)
			local coins = math.floor(2 * Rewards.perMinute(Profile.new()) + 7)
			t.expect(given.coins).toBe(coins)
			t.expect(p.coins).toBe(100 + coins)
			t.expect(p.earned).toBe(100 + coins)
			t.expect(p.auraPoints).toBe(30)
			t.expect(p.energy).toEqual({ crystal = 5 })
			t.expect(p.fragments).toEqual({ crystal = 4 })
			t.expect(p.materials).toEqual({ golem_core = 2 })
			t.expect(p.trails).toEqual({ stardust = true })
			t.expect(p.trail).toBe("stardust")
			t.expect(#p.wings).toBe(2)
			t.expect(p.wings[2] == given.wing).toBe(true)
			t.expect(given.wing).toEqual({ id = "w2", wingType = "mechanical", mutation = "shiny", stars = 0 })
		end)
		t.it("changes nothing while the storage is full, and works after room was made", function()
			local p = Profile.new()
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "shard", 0)
			end
			local before = copy(p)
			local given, reason = Rewards.give(p, ALL)
			t.expect(given).toBeNil()
			t.expect(reason).toBe("inventory_full")
			t.expect(p).toEqual(before)
			t.expect(Rewards.give(p, { coins = 5 }).coins).toBe(5) -- no wing, no need for room
			table.remove(p.wings)
			t.expect(Rewards.give(p, ALL).wing.mutation).toBe("shiny")
		end)
		t.it("follows the stage, or the planet that is named", function()
			local p = Profile.new()
			p.unlocked.volcanic = true
			Rewards.give(p, { energy = 5, fragments = 1 })
			Rewards.give(p, { fragments = 2, planetId = "crystal" })
			t.expect(p.energy).toEqual({ volcanic = 5 })
			t.expect(p.fragments).toEqual({ volcanic = 1, crystal = 2 })
		end)
		t.it("does not count who is here now", function()
			local p = Profile.new()
			local alone = Rewards.perMinute(p)
			p.live = { friends = 0.3, weather = 0.25 }
			t.expect(Rewards.perMinute(p)).toBe(alone)
		end)
		t.it("refuses a reward that is written wrongly before it changes anything", function()
			for _, bad in {
				{ coins = 0 / 0 },
				{ coins = math.huge },
				{ auraPoints = -1 },
				{ coins = 5, materials = { nothing = 1 } },
				{ coins = 5, wing = { wingType = "nothing", mutation = "shiny" } },
				{ coins = 5, wing = { wingType = "fire" } },
				{ coins = 5, energy = 1, planetId = "moon" },
				{ coins = 5, trail = "" },
			} do
				local p = Profile.new()
				t.expect(function()
					Rewards.give(p, bad)
				end).toThrow()
				t.expect(p).toEqual(Profile.new())
			end
		end)
		t.it("keeps its head with endless riches", function()
			local p = Profile.new()
			p.coins = 1.7e308
			t.expect(Rewards.give(p, { coins = 1.7e308, auraPoints = 3 }).coins).toBe(0)
			t.expect(p.coins).toBe(1.7e308)
			t.expect(p.auraPoints).toBe(3)
		end)
	end)

	t.describe("Rewards.guardianWing", function()
		t.it("draws only common and rare wings of the stage, always mutated", function()
			for planetId, planet in Catalog.planets do
				local p = Profile.new()
				p.unlocked[planetId] = true
				local seen = {}
				for i = 0, 99 do
					for j = 0, 9 do
						local wing = Rewards.guardianWing(p, i / 100, j / 10)
						seen[wing.wingType] = (seen[wing.wingType] or 0) + 1
						t.expect(wing.mutation ~= "normal" and Catalog.mutations[wing.mutation] ~= nil).toBe(true)
					end
				end
				local drops = Catalog.bosses[planet.boss].drops
				t.expect(seen).toEqual({ [drops[1].wing] = 700, [drops[2].wing] = 300 })
			end
		end)
	end)

	t.describe("Rewards.guardianWing of a named planet", function()
		t.it("is that planet's, whatever the player has unlocked; an unknown one is the highest", function()
			local p = Profile.new()
			local titan = Catalog.bosses.lava_titan.drops[1].wing
			t.expect(Rewards.guardianWing(p, 0, 0, "volcanic").wingType).toBe(titan)
			t.expect(string.find(Rewards.guardianText(p, "volcanic"), Catalog.wings[titan].name, 1, true) ~= nil).toBe(true)
			for _, unknown in { "nowhere", "" } do
				t.expect(Rewards.guardianWing(p, 0, 0, unknown)).toEqual(Rewards.guardianWing(p, 0, 0))
				t.expect(Rewards.guardianText(p, unknown)).toBe(Rewards.guardianText(p))
			end
		end)
	end)

	t.describe("Rewards.text", function()
		t.it("names everything in easy words", function()
			local p = Profile.new()
			t.expect(Rewards.text(Rewards.preview(p, {
				coins = 8000,
				auraPoints = 1,
				energy = 5,
				fragments = 2,
				materials = { golem_core = 1 },
				wing = { wingType = "mechanical", mutation = "shiny" },
				trail = "stardust",
			}))).toBe(
				"8K Coins, 1 Aura point, 5 Energy Crystals (Crystal), 2 Crystal blueprint fragments, 1 Golem Core, Shiny Mechanical Wings, a new wing trail"
			)
			t.expect(p).toEqual(Profile.new())
			t.expect(Rewards.wingName({ wingType = "starter", mutation = "normal" })).toBe("Starter Wings")
		end)
	end)
end

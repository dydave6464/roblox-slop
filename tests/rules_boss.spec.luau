local Economy = require("../src/shared/Economy")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

return function(t)
	t.describe("rollBossDrop", function()
		t.it("uses the boundaries in order", function()
			t.expect(Rules.rollBossDrop("crystal_golem", 0)).toBe("diamond")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.004)).toBe("diamond")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.005)).toBe("geode")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.0499)).toBe("geode")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.05)).toBe("crystal_wings")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.1999)).toBe("crystal_wings")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.2)).toBe("shard")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.5499)).toBe("shard")
			t.expect(Rules.rollBossDrop("crystal_golem", 0.55)).toBeNil()
			t.expect(Rules.rollBossDrop("crystal_golem", 0.999)).toBeNil()
		end)
		t.it("works for the Titan and rejects unknown bosses", function()
			t.expect(Rules.rollBossDrop("lava_titan", 0.001)).toBe("phoenix")
			t.expect(Rules.rollBossDrop("lava_titan", 0.3)).toBe("ember")
			t.expect(Rules.rollBossDrop("nope", 0.1)).toBeNil()
		end)
	end)

	t.describe("bossHealth", function()
		t.it("scales with contributors", function()
			t.expect(Rules.bossHealth("crystal_golem", 1)).toBe(3000)
			t.expect(Rules.bossHealth("crystal_golem", 2)).toBe(4500)
			t.expect(Rules.bossHealth("crystal_golem", 3)).toBe(6000)
			t.expect(Rules.bossHealth("lava_titan", 1)).toBe(16000)
		end)
		t.it("treats fewer than one contributor as one", function()
			t.expect(Rules.bossHealth("crystal_golem", 0)).toBe(3000)
		end)
	end)

	t.describe("blastDamage", function()
		t.it("is wing power with no upgrade", function()
			local p = Profile.new()
			t.expect(Rules.blastDamage(p)).toBe(10)
		end)
		t.it("applies the blast upgrade, mutation and stars", function()
			local p = Profile.new()
			p.upgrades.blast = 2
			t.expect(Rules.blastDamage(p)).toBeCloseTo(14.5)
			p.wings[1].stars = 1
			local expected = Rules.wingStats(p.wings[1]).power * 1.45
			t.expect(Rules.blastDamage(p)).toBeCloseTo(expected)
		end)
	end)

	t.describe("splitRewards", function()
		t.it("gives everybody the share of their damage, and says how many players' health that was", function()
			t.expect(Rules.splitRewards({ a = 1125, b = 375 }, 1000)).toEqual({
				a = { share = 0.75, players = 2, eligible = true },
				b = { share = 0.25, players = 2, eligible = true },
			})
			t.expect(Rules.splitRewards({ a = 999, b = 1 }, 1000).a.players).toBe(1)
			t.expect(Rules.splitRewards({ a = 1000, b = 250 }, 1000).a.players).toBe(1.5) -- the second came halfway
		end)
		t.it("marks those below 5 percent, not those at it", function()
			t.expect(Rules.splitRewards({ a = 96, b = 4 }, 100).b.eligible).toBe(false)
			t.expect(Rules.splitRewards({ a = 96, b = 4 }, 100).a.eligible).toBe(true)
			t.expect(Rules.splitRewards({ a = 95, b = 5 }, 100).b.eligible).toBe(true)
		end)
		t.it("is empty with no damage and skips zero or negative entries", function()
			t.expect(next(Rules.splitRewards({}, 10))).toBeNil()
			t.expect(next(Rules.splitRewards({ a = 0 }, 10))).toBeNil()
			t.expect(Rules.splitRewards({ a = 10, b = 0, c = -5 }, 10)).toEqual({ a = { share = 1, players = 1, eligible = true } })
		end)
	end)

	t.describe("guardianCoins", function()
		local function at(planets, pickaxe)
			local p = Profile.new()
			for _, id in planets do
				p.unlocked[id] = true
			end
			p.pickaxe = pickaxe
			return p
		end
		t.it("are 8 minutes of the player's own mining, by share", function()
			local p = at({}, "steel")
			local all = Rules.guardianCoins(p, "crystal_golem", 1, 1)
			t.expect(all).toBe(math.floor(8 * Economy.activePerMinute(p)))
			t.expect(Rules.guardianCoins(p, "crystal_golem", 0.25, 1)).toBeCloseTo(all / 4, 1)
			t.expect(Rules.guardianCoins(at({}, "plasma"), "crystal_golem", 1, 1) > 4 * all).toBe(true)
		end)
		t.it("pay the same damage the same, however many fight", function()
			local p = at({}, "steel")
			local alone = Rules.guardianCoins(p, "crystal_golem", 1, 1)
			for players = 1, 12 do
				local share = Rules.bossHealth("crystal_golem", 1) / Rules.bossHealth("crystal_golem", players)
				t.expect(Rules.guardianCoins(p, "crystal_golem", share, players) / alone).toBeCloseTo(1, 1e-5)
			end
		end)
		t.it("pay nobody more than 1.5 times that, whoever helps", function()
			local p = at({}, "steel")
			local alone = Rules.guardianCoins(p, "crystal_golem", 1, 1)
			-- the pay of the first in `damage`, in parts of the pay for a fight alone
			local function part(damage)
				local reward = Rules.splitRewards(damage, 3000)[1]
				local coins = Rules.grantBossRewards(at({}, "steel"), "crystal_golem", reward, 0.999, 0).coins
				return coins / alone
			end
			t.expect(part({ 3000 })).toBe(1)
			t.expect(part({ 1875, 1875, 1875, 1875 })).toBeCloseTo(2.5 / 4, 1e-4)
			t.expect(part({ 2999, 1 })).toBeCloseTo(1, 1e-3) -- a passer-by raises nobody's pay
			t.expect(part({ 4400, 100 })).toBeCloseTo(4400 / 3000, 1e-4)
			local helped = { 19489 }
			for i = 2, 12 do
				helped[i] = 1
			end
			t.expect(part(helped)).toBeCloseTo(1.5, 1e-4)
			helped[1], helped[2] = helped[2], helped[1]
			t.expect(part(helped) < 0.001).toBe(true) -- a helper with one shot
		end)
		t.it("leave out live bonuses, and planets after the guardian's", function()
			local p = at({ "volcanic" }, "plasma")
			local titan = Rules.guardianCoins(p, "lava_titan", 1, 1)
			t.expect(titan).toBe(math.floor(8 * Economy.activePerMinute(p)))
			t.expect(Rules.guardianCoins(p, "crystal_golem", 1, 1)).toBe(Rules.guardianCoins(at({}, "plasma"), "crystal_golem", 1, 1))
			p.live.friends = 0.3
			t.expect(Rules.guardianCoins(p, "lava_titan", 1, 1)).toBe(titan)
		end)
	end)

	t.describe("grantBossRewards", function()
		t.it("gives coins only when ineligible", function()
			local p = Profile.new()
			local res = Rules.grantBossRewards(p, "crystal_golem", { share = 0.04, players = 2, eligible = false }, 0, 0)
			t.expect(res.coins).toBe(Rules.guardianCoins(Profile.new(), "crystal_golem", 0.04, 2))
			t.expect(res.material).toBeNil()
			t.expect(res.wing).toBeNil()
			t.expect(p.coins).toBe(res.coins)
			t.expect(p.coins > 0).toBe(true)
			t.expect(p.materials.golem_core).toBeNil()
			t.expect(#p.wings).toBe(1)
		end)
		t.it("gives a material and a wing when eligible", function()
			local p = Profile.new()
			local res = Rules.grantBossRewards(p, "crystal_golem", { share = 1, players = 1, eligible = true }, 0.01, 0.999)
			t.expect(res.material).toBe("golem_core")
			t.expect(p.materials.golem_core).toBe(1)
			t.expect(res.wing.wingType).toBe("geode")
			t.expect(res.wing.mutation).toBe("corrupted")
			t.expect(#p.wings).toBe(2)
			t.expect(p.coins).toBe(res.coins)
		end)
		t.it("gives a material but no wing on a miss", function()
			local p = Profile.new()
			local res = Rules.grantBossRewards(p, "crystal_golem", { share = 1, players = 1, eligible = true }, 0.9, 0)
			t.expect(res.material).toBe("golem_core")
			t.expect(res.wing).toBeNil()
			t.expect(#p.wings).toBe(1)
		end)
		t.it("keeps the wing waiting when the wing storage is full", function()
			local p = Profile.new()
			for i = 2, 60 do
				table.insert(p.wings, { id = "x" .. i, wingType = "starter", mutation = "normal", stars = 0 })
			end
			local res = Rules.grantBossRewards(p, "crystal_golem", { share = 1, players = 1, eligible = true }, 0.01, 0)
			t.expect(res.wing.wingType).toBe("geode")
			t.expect(res.waits).toBe(true)
			t.expect(p.waiting).toEqual({ { wingType = "geode", mutation = "normal", stars = 0 } })
			t.expect(res.material).toBe("golem_core")
			t.expect(#p.wings).toBe(60)
			t.expect(p.coins > 0).toBe(true)
		end)
	end)

	t.describe("energy", function()
		t.it("adds energy", function()
			local p = Profile.new()
			Rules.addEnergy(p, "crystal", 4)
			Rules.addEnergy(p, "crystal", 3)
			t.expect(p.energy.crystal).toBe(7)
		end)
		t.it("deposits up to what is needed", function()
			local p = Profile.new()
			Rules.addEnergy(p, "crystal", 7)
			t.expect(Rules.depositEnergy(p, "crystal", 4)).toBe(4)
			t.expect(p.energy.crystal).toBe(3)
			t.expect(Rules.depositEnergy(p, "crystal", 10)).toBe(3)
			t.expect(p.energy.crystal).toBe(0)
			t.expect(Rules.depositEnergy(p, "crystal", 5)).toBe(0)
			t.expect(Rules.depositEnergy(p, "volcanic", 5)).toBe(0)
		end)
	end)

	t.describe("hardening", function()
		t.it("out-of-range rolls give no drop", function()
			for _, bad in { -0.1, 1, 2, 0 / 0, math.huge, true, "0.1" } do
				t.expect(Rules.rollBossDrop("crystal_golem", bad)).toBeNil()
			end
			t.expect(Rules.rollBossDrop("crystal_golem", nil)).toBeNil()
		end)
		t.it("blastDamage with a mutation and blast level 1, written out", function()
			local p = Profile.new()
			p.wings[1] = { id = "w1", wingType = "fire", mutation = "charged", stars = 0 }
			p.upgrades.blast = 1
			-- 24 * 1.06 * 1.25
			t.expect(math.abs(Rules.blastDamage(p) - 31.8) < 1e-9).toBe(true)
		end)
		t.it("grantBossRewards with an unknown boss changes nothing", function()
			local p = Profile.new()
			local ok, reason = Rules.grantBossRewards(p, "nope", { share = 1, players = 1, eligible = true }, 0.01, 0)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("unknown")
			t.expect(p).toEqual(Profile.new())
		end)
		t.it("energy ignores unknown planets and bad amounts", function()
			local p = Profile.new()
			Rules.addEnergy(p, "bogus", 5)
			Rules.addEnergy(p, {}, 5)
			t.expect(Rules.depositEnergy(p, "bogus", 5)).toBe(0)
			t.expect(Rules.depositEnergy(p, {}, 5)).toBe(0)
			t.expect(p).toEqual(Profile.new())
			Rules.addEnergy(p, "crystal", 0 / 0)
			Rules.addEnergy(p, "crystal", -3)
			Rules.addEnergy(p, "crystal", 2.7)
			t.expect(p.energy.crystal).toBe(2)
			t.expect(Rules.depositEnergy(p, "crystal", 0 / 0)).toBe(0)
			t.expect(Rules.depositEnergy(p, "crystal", -1)).toBe(0)
			t.expect(Rules.depositEnergy(p, "crystal", 1.9)).toBe(1)
			t.expect(p.energy.crystal).toBe(1)
		end)
	end)

	t.describe("round 2", function()
		t.it("grantBossRewards rejects bad rewards and changes nothing", function()
			local bad = {
				{ share = -1, players = 1, eligible = true },
				{ share = 1.1, players = 1, eligible = true },
				{ share = 0 / 0, players = 1, eligible = true },
				{ share = "1", players = 1, eligible = true },
				{ share = 1, players = 0, eligible = true },
				{ share = 1, players = 0 / 0, eligible = true },
				{ share = 1, players = math.huge, eligible = true },
				{ share = 1, players = 1, eligible = "yes" },
				{ share = 1, players = 1 },
				{ share = 1, eligible = true },
				{ players = 1, eligible = true },
			}
			for _, reward in bad do
				local p = Profile.new()
				local ok, reason = Rules.grantBossRewards(p, "crystal_golem", reward, 0.01, 0)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_reward")
				t.expect(p).toEqual(Profile.new())
			end
			local p = Profile.new()
			local ok, reason = Rules.grantBossRewards(p, "crystal_golem", nil, 0.01, 0)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("bad_reward")
			t.expect(p).toEqual(Profile.new())
		end)
	end)
end

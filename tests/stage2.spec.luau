local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Monetization = require("../src/shared/Monetization")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local function give(p, wingType, mutation, stars)
	local w = { id = "w" .. p.nextItemId, wingType = wingType, mutation = mutation or "normal", stars = stars or 0 }
	p.nextItemId += 1
	table.insert(p.wings, w)
	return w
end

local function snapshot(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = snapshot(x)
	end
	return out
end

local BAD_NUMBERS = { 0 / 0, math.huge, -math.huge, -1, "5", true }

return function(t)
	t.describe("Monetization", function()
		t.it("lists the coin packs and passes with id 0", function()
			t.expect(Monetization.packs.small.minutes).toBe(120)
			t.expect(Monetization.packs.medium.min).toBe(1e5)
			t.expect(Monetization.packs.large.minutes).toBe(4320)
			t.expect(Monetization.passes.nebula.name).toBe("Nebula Wings")
			for _, pack in Monetization.packs do
				t.expect(pack.id).toBe(0)
			end
			for _, pass in Monetization.passes do
				t.expect(pass.id).toBe(0)
			end
		end)
	end)

	t.describe("findAura", function()
		t.it("finds an aura and its index", function()
			local p = Profile.new()
			Rules.addAura(p, "ember_aura")
			local b = Rules.addAura(p, "frost_aura")
			local found, index = Rules.findAura(p, b.id)
			t.expect(found).toBe(b)
			t.expect(index).toBe(2)
		end)
		t.it("returns nil for unknown or non-string ids", function()
			local p = Profile.new()
			Rules.addAura(p, "ember_aura")
			t.expect(Rules.findAura(p, "a99")).toBeNil()
			t.expect(Rules.findAura(p, nil)).toBeNil()
			t.expect(Rules.findAura(p, 2)).toBeNil()
		end)
	end)

	t.describe("coinMultiplier with an aura id", function()
		t.it("uses the owned aura's type", function()
			local p = Profile.new()
			local a = Rules.addAura(p, "void_aura")
			p.equippedAura = a.id
			t.expect(Rules.coinMultiplier(p)).toBe(5)
		end)
		t.it("counts an id that matches no owned aura as x1", function()
			local p = Profile.new()
			p.equippedAura = "a42"
			t.expect(Rules.coinMultiplier(p)).toBe(1)
		end)
	end)

	t.describe("meditationRate", function()
		t.it("is 10 % of mining, at every stage", function()
			local p = Profile.new()
			t.expect(Rules.meditationRate(p)).toBeCloseTo(0.1 * Economy.activePerMinute(p), 1e-9)
			local before = Rules.meditationRate(p)
			p.unlocked.volcanic = true
			p.pickaxe = "plasma"
			t.expect(Rules.meditationRate(p) / Economy.activePerMinute(p)).toBeCloseTo(0.1, 1e-9)
			t.expect(Rules.meditationRate(p) > 1000 * before).toBe(true)
		end)
		t.it("stacks wing, aura and both passes", function()
			local p = Profile.new()
			local plain = Rules.meditationRate(p)
			local w = give(p, "fire") -- x6
			p.equippedWing = w.id
			p.equippedAura = Rules.addAura(p, "frost_aura").id -- x1.5
			p.passes.coins2x = true -- x2
			p.passes.meditation2x = true -- x2
			t.expect(Rules.meditationRate(p) / plain).toBeCloseTo(6 * 1.5 * 2 * 2, 1e-9)
		end)
		t.it("doubles with the meditation pass alone", function()
			local p = Profile.new()
			local plain = Rules.meditationRate(p)
			p.passes.meditation2x = true
			t.expect(Rules.meditationRate(p)).toBe(2 * plain)
		end)
	end)

	t.describe("meditateCoins", function()
		t.it("adds the floored rate", function()
			local p = Profile.new()
			p.equippedWing = give(p, "fire", "shiny").id
			local rate = math.floor(Rules.meditationRate(p))
			t.expect(Rules.meditateCoins(p)).toBe(rate)
			t.expect(p.coins).toBe(rate)
			p.passes.coins2x = true
			local double = math.floor(Rules.meditationRate(p))
			Rules.meditateCoins(p)
			t.expect(p.coins).toBe(rate + double)
		end)
	end)

	t.describe("auraPointTick", function()
		t.it("adds 1 point, or 2 with the pass", function()
			local p = Profile.new()
			t.expect(Rules.auraPointTick(p)).toBe(1)
			t.expect(p.auraPoints).toBe(1)
			p.passes.meditation2x = true
			t.expect(Rules.auraPointTick(p)).toBe(2)
			t.expect(p.auraPoints).toBe(3)
		end)
	end)

	t.describe("rollAura", function()
		t.it("hits the tiers at their boundaries", function()
			t.expect(Rules.rollAura(0, 0)).toBe("ember_aura")
			t.expect(Rules.rollAura(0.0399, 0)).toBe("ember_aura")
			t.expect(Rules.rollAura(0.04, 0)).toBe("storm_aura")
			t.expect(Rules.rollAura(0.0499, 0)).toBe("storm_aura")
			t.expect(Rules.rollAura(0.05, 0)).toBe("solar_aura")
			t.expect(Rules.rollAura(0.0519, 0)).toBe("solar_aura")
			t.expect(Rules.rollAura(0.052, 0)).toBe("galaxy_aura")
			t.expect(Rules.rollAura(0.05219, 0)).toBe("galaxy_aura")
			t.expect(Rules.rollAura(0.0522, 0)).toBeNil()
			t.expect(Rules.rollAura(0.999, 0)).toBeNil()
		end)
		t.it("picks inside the tier alphabetically", function()
			t.expect(Rules.rollAura(0, 0)).toBe("ember_aura")
			t.expect(Rules.rollAura(0, 0.4999)).toBe("ember_aura")
			t.expect(Rules.rollAura(0, 0.5)).toBe("frost_aura")
			t.expect(Rules.rollAura(0, 0.9999)).toBe("frost_aura")
			t.expect(Rules.rollAura(0.045, 0)).toBe("storm_aura")
			t.expect(Rules.rollAura(0.045, 0.5)).toBe("venom_aura")
			t.expect(Rules.rollAura(0.051, 0)).toBe("solar_aura")
			t.expect(Rules.rollAura(0.051, 0.5)).toBe("void_aura")
			t.expect(Rules.rollAura(0.0521, 0.9999)).toBe("galaxy_aura")
		end)
		t.it("gives nil for rolls outside [0, 1) or not finite", function()
			for _, bad in { -0.1, 1, 1.5, 0 / 0, math.huge, -math.huge, "0.5", true } do
				t.expect(Rules.rollAura(bad, 0)).toBeNil()
				t.expect(Rules.rollAura(0, bad)).toBeNil()
			end
			t.expect(Rules.rollAura(nil, 0)).toBeNil()
			t.expect(Rules.rollAura(0, nil)).toBeNil()
		end)
	end)

	t.describe("addAura", function()
		t.it("adds an aura with the next shared id", function()
			local p = Profile.new()
			local a = Rules.addAura(p, "storm_aura")
			t.expect(a.id).toBe("a2")
			t.expect(a.auraType).toBe("storm_aura")
			t.expect(p.nextItemId).toBe(3)
			t.expect(#p.auras).toBe(1)
			t.expect(Rules.addAura(p, "ember_aura").id).toBe("a3")
		end)
		t.it("refuses unknown types", function()
			local p = Profile.new()
			for _, bad in { "bogus", 5, true } do
				local a, reason = Rules.addAura(p, bad)
				t.expect(a).toBeNil()
				t.expect(reason).toBe("unknown")
			end
			t.expect(#p.auras).toBe(0)
			t.expect(p.nextItemId).toBe(2)
		end)
		t.it("refuses past the aura limit", function()
			local p = Profile.new()
			for _ = 1, Catalog.constants.auraLimit do
				t.expect(Rules.addAura(p, "ember_aura")).toBeTruthy()
			end
			local before = snapshot(p)
			local a, reason = Rules.addAura(p, "ember_aura")
			t.expect(a).toBeNil()
			t.expect(reason).toBe("full")
			t.expect(p).toEqual(before)
		end)
	end)

	t.describe("buyAura", function()
		t.it("spends Aura points", function()
			local p = Profile.new()
			p.auraPoints = 200
			local a = Rules.buyAura(p, "frost_aura")
			t.expect(a.auraType).toBe("frost_aura")
			t.expect(p.auraPoints).toBe(50)
			t.expect(#p.auras).toBe(1)
		end)
		t.it("buys at exactly the price", function()
			local p = Profile.new()
			p.auraPoints = 50
			t.expect(Rules.buyAura(p, "ember_aura")).toBeTruthy()
			t.expect(p.auraPoints).toBe(0)
		end)
		t.it("refuses each way and changes nothing", function()
			local p = Profile.new()
			p.auraPoints = 49
			local cases = {
				{ "bogus", "unknown" },
				{ 7, "unknown" },
				{ "solar_aura", "not_for_sale" },
				{ "galaxy_aura", "not_for_sale" },
				{ "ember_aura", "poor" },
			}
			for _, c in cases do
				local before = snapshot(p)
				local a, reason = Rules.buyAura(p, c[1])
				t.expect(a).toBeNil()
				t.expect(reason).toBe(c[2])
				t.expect(p).toEqual(before)
			end
			p.auraPoints = 1e6
			for _ = 1, Catalog.constants.auraLimit do
				Rules.addAura(p, "ember_aura")
			end
			local before = snapshot(p)
			local a, reason = Rules.buyAura(p, "ember_aura")
			t.expect(a).toBeNil()
			t.expect(reason).toBe("full")
			t.expect(p).toEqual(before)
		end)
	end)

	t.describe("equipAura", function()
		t.it("equips an owned aura and unequips with nil", function()
			local p = Profile.new()
			local a = Rules.addAura(p, "ember_aura")
			t.expect(Rules.equipAura(p, a.id)).toBe(true)
			t.expect(p.equippedAura).toBe(a.id)
			t.expect(Rules.equipAura(p, nil)).toBe(true)
			t.expect(p.equippedAura).toBeNil()
		end)
		t.it("refuses what is not owned", function()
			local p = Profile.new()
			local a = Rules.addAura(p, "ember_aura")
			Rules.equipAura(p, a.id)
			for _, bad in { "a99", "ember_aura", 3, true } do
				local ok, reason = Rules.equipAura(p, bad)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("not_owned")
				t.expect(p.equippedAura).toBe(a.id)
			end
		end)
	end)

	t.describe("markLeft / offlinePay", function()
		local function leftAt(rate)
			local p = Profile.new()
			p.leftAt = 1000
			p.leftRate = rate or 1000
			return p
		end
		t.it("markLeft records the time and the current rate", function()
			local p = Profile.new()
			p.equippedAura = Rules.addAura(p, "ember_aura").id
			t.expect(Rules.markLeft(p, 5000)).toBe(true)
			t.expect(p.leftAt).toBe(5000)
			t.expect(p.leftRate).toBe(Rules.meditationRate(p))
		end)
		t.it("markLeft refuses a bad time and changes nothing", function()
			local p = Profile.new()
			for _, bad in BAD_NUMBERS do
				local before = snapshot(p)
				local ok, reason = Rules.markLeft(p, bad)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_time")
				t.expect(p).toEqual(before)
			end
		end)
		t.it("pays nothing at 0 seconds and 59 seconds, and clears leftAt", function()
			for _, secs in { 0, 59 } do
				local p = leftAt()
				t.expect(Rules.offlinePay(p, 1000 + secs)).toBeNil()
				t.expect(p.leftAt).toBe(0)
				t.expect(p.coins).toBe(0)
			end
		end)
		t.it("pays 25% of the saved rate per whole minute", function()
			local p = leftAt(1000)
			local r = Rules.offlinePay(p, 1060)
			t.expect(r.minutes).toBe(1)
			t.expect(r.coins).toBe(250)
			t.expect(p.coins).toBe(250)
			t.expect(p.leftAt).toBe(0)
		end)
		t.it("floors partial minutes and the coin amount", function()
			local p = leftAt(7)
			local r = Rules.offlinePay(p, 1000 + 150)
			t.expect(r.minutes).toBe(2)
			t.expect(r.coins).toBe(3) -- floor(0.25 * 7 * 2) = 3
		end)
		t.it("caps at 8 hours", function()
			local eight = leftAt(1000)
			local r8 = Rules.offlinePay(eight, 1000 + 8 * 3600)
			t.expect(r8.minutes).toBe(480)
			t.expect(r8.coins).toBe(120000)
			local nine = leftAt(1000)
			local r9 = Rules.offlinePay(nine, 1000 + 9 * 3600)
			t.expect(r9.minutes).toBe(480)
			t.expect(r9.coins).toBe(120000)
		end)
		t.it("pays once: a second call pays nothing", function()
			local p = leftAt(1000)
			t.expect(Rules.offlinePay(p, 1600)).toBeTruthy()
			local coins = p.coins
			t.expect(Rules.offlinePay(p, 5000)).toBeNil()
			t.expect(p.coins).toBe(coins)
		end)
		t.it("pays nothing when leftAt is 0 or not valid", function()
			local p = Profile.new()
			p.leftRate = 1000
			t.expect(Rules.offlinePay(p, 99999)).toBeNil()
			p.leftAt = -5
			t.expect(Rules.offlinePay(p, 99999)).toBeNil()
			t.expect(p.coins).toBe(0)
		end)
		t.it("pays nothing, and clears leftAt, when the amount is not finite", function()
			local p = Profile.reconcile({ leftAt = 1000, leftRate = 1.7e308 })
			t.expect(Rules.offlinePay(p, 1000 + 480 * 60)).toBeNil()
			t.expect(p.coins).toBe(0)
			t.expect(p.leftAt).toBe(0)
			local q = leftAt(1000)
			q.coins = 1.7e308
			q.leftRate = 1e308 -- pays 2.5e307, but the sum overflows
			t.expect(Rules.offlinePay(q, 1060)).toBeNil()
			t.expect(q.coins).toBe(1.7e308)
			t.expect(q.leftAt).toBe(0)
		end)
		t.it("pays nothing for a zero amount", function()
			local p = leftAt(0)
			t.expect(Rules.offlinePay(p, 100000)).toBeNil()
			t.expect(p.coins).toBe(0)
			t.expect(p.leftAt).toBe(0)
		end)
		t.it("pays nothing when the clock went backwards", function()
			local p = leftAt(1000)
			t.expect(Rules.offlinePay(p, 500)).toBeNil()
			t.expect(p.coins).toBe(0)
			t.expect(p.leftAt).toBe(0)
		end)
		t.it("refuses a bad now and changes nothing", function()
			for _, bad in { 0 / 0, math.huge, -math.huge, "x", true } do
				local p = leftAt(1000)
				local before = snapshot(p)
				t.expect(Rules.offlinePay(p, bad)).toBeNil()
				t.expect(p).toEqual(before)
			end
		end)
		t.it("survives a corrupt leftRate", function()
			for _, bad in { 0 / 0, math.huge, -3, "x" } do
				local p = leftAt(bad)
				t.expect(Rules.offlinePay(p, 2000)).toBeNil()
				t.expect(p.coins).toBe(0)
			end
		end)
	end)

	t.describe("plots", function()
		t.it("has 6 cubes, or 12 with the pass", function()
			local p = Profile.new()
			t.expect(Rules.plotCubes(p)).toBe(6)
			p.passes.cubes = true
			t.expect(Rules.plotCubes(p)).toBe(12)
		end)
		t.it("places a wing under the string key", function()
			local p = Profile.new()
			t.expect(Rules.placeWing(p, 3, "w1")).toBe(true)
			t.expect(p.plot).toEqual({ ["3"] = "w1" })
			t.expect(Rules.isDisplayed(p, "w1")).toBe(true)
		end)
		t.it("moves a wing that is already in another cube", function()
			local p = Profile.new()
			Rules.placeWing(p, 3, "w1")
			Rules.placeWing(p, 5, "w1")
			t.expect(p.plot).toEqual({ ["5"] = "w1" })
		end)
		t.it("replaces the wing in a cube", function()
			local p = Profile.new()
			local w = give(p, "fire")
			Rules.placeWing(p, 1, "w1")
			Rules.placeWing(p, 1, w.id)
			t.expect(p.plot).toEqual({ ["1"] = w.id })
			t.expect(Rules.isDisplayed(p, "w1")).toBe(false)
		end)
		t.it("allows cubes 7 to 12 only with the pass", function()
			local p = Profile.new()
			local ok, reason = Rules.placeWing(p, 7, "w1")
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("bad_cube")
			p.passes.cubes = true
			t.expect(Rules.placeWing(p, 12, "w1")).toBe(true)
			local ok2, reason2 = Rules.placeWing(p, 13, "w1")
			t.expect(ok2).toBeNil()
			t.expect(reason2).toBe("bad_cube")
		end)
		t.it("refuses bad cubes and unowned wings and changes nothing", function()
			local p = Profile.new()
			Rules.placeWing(p, 1, "w1")
			for _, bad in { 0, -1, 2.5, 7, 0 / 0, math.huge, -math.huge, "2", true } do
				local before = snapshot(p)
				local ok, reason = Rules.placeWing(p, bad, "w1")
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_cube")
				t.expect(p).toEqual(before)
			end
			for _, bad in { "w99", 1, true } do
				local before = snapshot(p)
				local ok, reason = Rules.placeWing(p, 2, bad)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("not_owned")
				t.expect(p).toEqual(before)
			end
		end)
		t.it("clears a cube", function()
			local p = Profile.new()
			Rules.placeWing(p, 2, "w1")
			t.expect(Rules.clearCube(p, 2)).toBe(true)
			t.expect(p.plot).toEqual({})
			t.expect(Rules.clearCube(p, 2)).toBe(true)
		end)
		t.it("clearCube frees a cube above the current cube count", function()
			local p = Profile.new()
			p.passes.cubes = true
			local w = give(p, "fire")
			Rules.placeWing(p, 8, w.id)
			p.passes.cubes = false
			t.expect(Rules.clearCube(p, 8)).toBe(true)
			t.expect(p.plot).toEqual({})
			t.expect(Rules.isDisplayed(p, w.id)).toBe(false)
			local ok, reason = Rules.clearCube(p, 13)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("bad_cube")
		end)
		t.it("clearCube refuses bad cubes", function()
			local p = Profile.new()
			Rules.placeWing(p, 2, "w1")
			for _, bad in { 0, 13, 1.5, 0 / 0, "2", nil } do
				local ok, reason = Rules.clearCube(p, bad)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_cube")
			end
			t.expect(p.plot).toEqual({ ["2"] = "w1" })
		end)
		t.it("combine and evolve refuse displayed wings, so a removed wing is never in the plot", function()
			local p = Profile.new()
			local a, b, c = give(p, "fire"), give(p, "fire"), give(p, "fire")
			Rules.placeWing(p, 1, a.id)
			local ok, reason = Rules.combine(p, { a.id, b.id, c.id }, b.id)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("displayed")
			local ev = give(p, "mechanical")
			p.materials.golem_core = 3
			p.coins = 1e6
			Rules.placeWing(p, 2, ev.id)
			local ok2, reason2 = Rules.evolve(p, ev.id)
			t.expect(ok2).toBeNil()
			t.expect(reason2).toBe("displayed")
		end)
	end)

	t.describe("coinPackAmount", function()
		t.it("takes the larger of the minimum and minutes x rate", function()
			-- a new player gets what the packs always gave: 200 Coins a minute, though mining now sets the rate
			local p = Profile.new()
			t.expect(Rules.coinPackAmount(p, "small")).toBe(24000) -- 120 x 200 beats 1e4
			t.expect(Rules.coinPackAmount(p, "medium")).toBe(144000) -- beats 1e5
			t.expect(Rules.coinPackAmount(p, "large")).toBe(1e6) -- 4320 x 200 = 864,000 < 1e6
		end)
		t.it("scales with the rate", function()
			local p = Profile.new()
			p.unlocked.volcanic = true -- with the first pickaxe at least the old 10,000,000 a minute
			t.expect(Rules.coinPackAmount(p, "small")).toBe(120 * 10e6)
			t.expect(Rules.coinPackAmount(p, "large")).toBe(4320 * 10e6)
			p.pickaxe = "plasma"
			t.expect(Rules.coinPackAmount(p, "small")).toBe(math.floor(120 * Rules.meditationRate(p)))
		end)
		t.it("returns nil for unknown packs", function()
			local p = Profile.new()
			for _, bad in { "huge", 5, true } do
				t.expect(Rules.coinPackAmount(p, bad)).toBeNil()
			end
			t.expect(Rules.coinPackAmount(p, nil)).toBeNil()
		end)
	end)

	t.describe("applyReceipt", function()
		t.it("adds the coins and records the receipt", function()
			local p = Profile.new()
			local coins = Rules.applyReceipt(p, "r1", "small", 1000)
			t.expect(coins).toBe(24000)
			t.expect(p.coins).toBe(24000)
			t.expect(p.receipts.r1).toBe(1000)
		end)
		t.it("refuses the same purchase twice", function()
			local p = Profile.new()
			Rules.applyReceipt(p, "r1", "small", 1000)
			local before = snapshot(p)
			local coins, reason = Rules.applyReceipt(p, "r1", "small", 2000)
			t.expect(coins).toBeNil()
			t.expect(reason).toBe("duplicate")
			t.expect(p).toEqual(before)
		end)
		t.it("refuses unknown packs and bad arguments and changes nothing", function()
			local p = Profile.new()
			local cases = {
				{ "r1", "huge", 1 },
				{ "r1", nil, 1 },
				{ 5, "small", 1 },
				{ "", "small", 1 },
				{ "r1", "small", 0 / 0 },
				{ "r1", "small", math.huge },
				{ "r1", "small", "x" },
			}
			for _, c in cases do
				local before = snapshot(p)
				local coins, reason = Rules.applyReceipt(p, c[1], c[2], c[3])
				t.expect(coins).toBeNil()
				t.expect(reason).toBe("unknown")
				t.expect(p).toEqual(before)
			end
		end)
		t.it("keeps 100 receipts and drops the oldest on the 101st", function()
			local p = Profile.new()
			for i = 1, 100 do
				Rules.applyReceipt(p, "r" .. i, "small", 1000 + i)
			end
			t.expect(p.receipts.r1).toBe(1001)
			Rules.applyReceipt(p, "r101", "small", 2000)
			local n = 0
			for _ in p.receipts do
				n += 1
			end
			t.expect(n).toBe(100)
			t.expect(p.receipts.r1).toBeNil()
			t.expect(p.receipts.r2).toBe(1002)
			t.expect(p.receipts.r101).toBe(2000)
		end)
		t.it("drops the smaller key first when receipts share a time", function()
			local p = Profile.new()
			for i = 1, 100 do
				Rules.applyReceipt(p, string.format("r%03d", i), "small", 1000)
			end
			Rules.applyReceipt(p, "new", "small", 1000)
			t.expect(p.receipts.r001).toBeNil()
			t.expect(p.receipts.r002).toBe(1000)
		end)
		t.it("never drops the receipt it just recorded", function()
			local p = Profile.new()
			for i = 1, 100 do
				Rules.applyReceipt(p, "r" .. i, "small", 1000 + i)
			end
			Rules.applyReceipt(p, "early", "small", 5)
			t.expect(p.receipts.early).toBe(5)
			t.expect(p.receipts.r1).toBeNil()
		end)
	end)

	t.describe("setPass", function()
		t.it("sets a known pass and reports a change", function()
			local p = Profile.new()
			t.expect(Rules.setPass(p, "coins2x", true)).toBe(true)
			t.expect(p.passes.coins2x).toBe(true)
			t.expect(Rules.setPass(p, "coins2x", true)).toBe(false)
			t.expect(Rules.setPass(p, "coins2x", false)).toBe(true)
			t.expect(p.passes.coins2x).toBe(false)
			t.expect(Rules.setPass(p, "backpack", false)).toBe(false)
		end)
		t.it("refuses unknown keys and non-boolean values", function()
			local p = Profile.new()
			t.expect(Rules.setPass(p, "bogus", true)).toBe(false)
			t.expect(Rules.setPass(p, "nebulaGranted", true)).toBe(false)
			t.expect(Rules.setPass(p, 5, true)).toBe(false)
			t.expect(Rules.setPass(p, "cubes", "yes")).toBe(false)
			t.expect(Rules.setPass(p, "cubes", nil)).toBe(false)
			t.expect(p.passes).toEqual({})
		end)
	end)

	t.describe("grantNebula", function()
		t.it("does nothing without the pass", function()
			local p = Profile.new()
			t.expect(Rules.grantNebula(p)).toBeNil()
			t.expect(#p.wings).toBe(1)
			t.expect(p.passes.nebulaGranted).toBeNil()
		end)
		t.it("grants one normal Nebula wing once", function()
			local p = Profile.new()
			p.passes.nebula = true
			local w = Rules.grantNebula(p)
			t.expect(w.wingType).toBe("nebula")
			t.expect(w.mutation).toBe("normal")
			t.expect(w.stars).toBe(0)
			t.expect(w.id).toBe("w2")
			t.expect(p.nextItemId).toBe(3)
			t.expect(p.passes.nebulaGranted).toBe(true)
			t.expect(Rules.grantNebula(p)).toBeNil()
			t.expect(#p.wings).toBe(2)
		end)
		t.it("grants it as strong as the legendary wing of the highest planet, and it grows with the next one", function()
			local p = Profile.new()
			p.passes.nebula = true
			p.unlocked.volcanic = true
			local w = Rules.grantNebula(p)
			t.expect(Rules.wingStats(w).coinMult).toBe(Catalog.wings.magma.coinMult)
			p.coins = Catalog.planets.frozen.unlockCost
			t.expect(Rules.unlockPlanet(p, "frozen")).toBe(true)
			t.expect(Rules.wingStats(w).coinMult).toBe(Catalog.wings.glacier.coinMult)
		end)
		t.it("grants above the wing limit", function()
			local p = Profile.new()
			for _ = 1, Catalog.constants.wingLimit do
				give(p, "fire")
			end
			p.passes.nebula = true
			t.expect(#p.wings > Rules.wingLimit(p)).toBe(true)
			t.expect(Rules.grantNebula(p)).toBeTruthy()
			t.expect(Rules.addWing(p, "fire", 0)).toBeNil()
		end)
	end)
end

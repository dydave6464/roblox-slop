local Catalog = require("../src/shared/Catalog")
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

local function wing(id)
	return { kind = "wing", id = id }
end

local function aura(id)
	return { kind = "aura", id = id }
end

return function(t)
	Catalog.constants.aurasTradeable = true -- as they may be again; how it is without: at the end
	t.describe("tradable", function()
		t.it("accepts an unequipped, undisplayed wing and aura", function()
			local p = Profile.new()
			local w = give(p, "fire")
			local a = Rules.addAura(p, "ember_aura")
			t.expect(Rules.tradable(p, "wing", w.id)).toBe(true)
			t.expect(Rules.tradable(p, "aura", a.id)).toBe(true)
		end)
		t.it("refuses with each reason", function()
			local p = Profile.new()
			local shown = give(p, "fire")
			Rules.placeWing(p, 1, shown.id)
			local nebula = give(p, "nebula")
			local a = Rules.addAura(p, "ember_aura")
			Rules.equipAura(p, a.id)
			local cases = {
				{ "gem", "w1", "bad_item" },
				{ "wing", 5, "bad_item" },
				{ nil, "w1", "bad_item" },
				{ "wing", "w99", "not_owned" },
				{ "aura", "a99", "not_owned" },
				{ "wing", "w1", "equipped" },
				{ "aura", a.id, "equipped" },
				{ "wing", shown.id, "displayed" },
				{ "wing", nebula.id, "exclusive" },
			}
			for _, c in cases do
				local ok, reason = Rules.tradable(p, c[1], c[2])
				t.expect(ok).toBeNil()
				t.expect(reason).toBe(c[3])
			end
		end)
		t.it("an aura id is not a wing id", function()
			local p = Profile.new()
			local a = Rules.addAura(p, "ember_aura")
			local ok, reason = Rules.tradable(p, "wing", a.id)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("not_owned")
		end)
	end)

	t.describe("validateTrade", function()
		local function pair()
			local a, b = Profile.new(), Profile.new()
			return a, b
		end
		t.it("accepts a trade of wings and auras both ways", function()
			local a, b = pair()
			local wa = give(a, "fire")
			local ab = Rules.addAura(b, "frost_aura")
			t.expect(Rules.validateTrade(a, b, { wing(wa.id) }, { aura(ab.id) })).toBe(true)
		end)
		t.it("accepts one empty side", function()
			local a, b = pair()
			local wa = give(a, "fire")
			t.expect(Rules.validateTrade(a, b, { wing(wa.id) }, {})).toBe(true)
		end)
		t.it("refuses two empty offers with empty", function()
			local a, b = pair()
			local ok, reason = Rules.validateTrade(a, b, {}, {})
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("empty")
		end)
		t.it("refuses bad offers and names the side", function()
			local a, b = pair()
			local wa, wb = give(a, "fire"), give(b, "fire")
			local seven = {}
			for i = 1, 7 do
				seven[i] = wing("w" .. (10 + i))
			end
			local cases = {
				{ { wing(wa.id), wing(wa.id) }, { wing(wb.id) }, "a" },
				{ { wing(wa.id) }, { wing(wb.id), wing(wb.id) }, "b" },
				{ seven, { wing(wb.id) }, "a" },
				{ { wing(wa.id) }, seven, "b" },
				{ "w2", {}, "a" },
				{ {}, 5, "b" },
				{ { wa.id }, {}, "a" },
				{ { { kind = "wing" } }, {}, "a" },
				{ { { kind = 1, id = "w2" } }, {}, "a" },
				{ { x = wing(wa.id) }, {}, "a" },
				{ { [2] = wing(wa.id) }, {}, "a" },
			}
			for _, c in cases do
				local ok, reason, side = Rules.validateTrade(a, b, c[1], c[2])
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_offer")
				t.expect(side).toBe(c[3])
			end
		end)
		t.it("accepts exactly six items", function()
			local a, b = pair()
			local offer = {}
			for i = 1, Catalog.constants.tradeMaxItems do
				offer[i] = wing(give(a, "fire").id)
			end
			t.expect(Rules.validateTrade(a, b, offer, {})).toBe(true)
		end)
		t.it("passes the tradable reason with the owning side", function()
			local a, b = pair()
			local wb = give(b, "fire")
			local okA, rA, sA = Rules.validateTrade(a, b, { wing("w1") }, { wing(wb.id) })
			t.expect(okA).toBeNil()
			t.expect(rA).toBe("equipped")
			t.expect(sA).toBe("a")
			local wa = give(a, "fire")
			local okB, rB, sB = Rules.validateTrade(a, b, { wing(wa.id) }, { wing("w1") })
			t.expect(okB).toBeNil()
			t.expect(rB).toBe("equipped")
			t.expect(sB).toBe("b")
			local okC, rC, sC = Rules.validateTrade(a, b, { wing("w77") }, {})
			t.expect(rC).toBe("not_owned")
			t.expect(sC).toBe("a")
			local nebula = give(b, "nebula")
			local _, rD, sD = Rules.validateTrade(a, b, { wing(wa.id) }, { wing(nebula.id) })
			t.expect(rD).toBe("exclusive")
			t.expect(sD).toBe("b")
			t.expect(okC).toBeNil()
		end)
		t.it("refuses when the receiver would exceed the wing limit", function()
			local a, b = pair()
			for _ = 1, Catalog.constants.wingLimit - 2 do
				give(b, "fire")
			end
			local bw = give(b, "mechanical")
			t.expect(#b.wings).toBe(Catalog.constants.wingLimit)
			local w1, w2 = give(a, "fire"), give(a, "fire")
			-- b is at the limit; receiving 2 for 1 grows it past it
			local ok, reason, side = Rules.validateTrade(a, b, { wing(w1.id), wing(w2.id) }, { wing(bw.id) })
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("wings_full")
			t.expect(side).toBe("b")
			-- a swap of equal size is fine even at the limit
			t.expect(Rules.validateTrade(a, b, { wing(w1.id) }, { wing(bw.id) })).toBe(true)
		end)
		t.it("a pass raises the wing limit for the receiver", function()
			local a, b = pair()
			for _ = 1, Catalog.constants.wingLimit do
				give(b, "fire")
			end
			local w1 = give(a, "fire")
			local ok, reason, side = Rules.validateTrade(a, b, { wing(w1.id) }, {})
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("wings_full")
			t.expect(side).toBe("b")
			b.passes.storage = true
			t.expect(Rules.validateTrade(a, b, { wing(w1.id) }, {})).toBe(true)
		end)
		t.it("refuses when the receiver would exceed the aura limit", function()
			local a, b = pair()
			for _ = 1, Catalog.constants.auraLimit do
				Rules.addAura(a, "ember_aura")
			end
			local x = Rules.addAura(b, "frost_aura")
			Rules.addAura(b, "frost_aura")
			local ok, reason, side = Rules.validateTrade(a, b, { aura(a.auras[1].id) }, {})
			t.expect(ok).toBe(true)
			local ok2, reason2, side2 = Rules.validateTrade(b, a, { aura(x.id) }, {})
			t.expect(ok2).toBeNil()
			t.expect(reason2).toBe("auras_full")
			t.expect(side2).toBe("b")
			t.expect(reason).toBeNil()
			t.expect(side).toBeNil()
		end)
		t.it("accepts a trade that lands exactly on the aura limit", function()
			local a, b = pair()
			for _ = 1, Catalog.constants.auraLimit - 1 do
				Rules.addAura(b, "ember_aura")
			end
			local x = Rules.addAura(a, "frost_aura")
			t.expect(#b.auras).toBe(Catalog.constants.auraLimit - 1)
			t.expect(Rules.validateTrade(a, b, { aura(x.id) }, {})).toBe(true)
			Rules.swapTrade(a, b, { aura(x.id) }, {})
			t.expect(#b.auras).toBe(Catalog.constants.auraLimit)
		end)
		t.it("accepts a trade that lands exactly on the wing limit", function()
			local a, b = pair()
			for _ = 1, Catalog.constants.wingLimit - 2 do
				give(b, "fire")
			end
			local w = give(a, "fire")
			t.expect(#b.wings).toBe(Catalog.constants.wingLimit - 1)
			t.expect(Rules.validateTrade(a, b, { wing(w.id) }, {})).toBe(true)
			Rules.swapTrade(a, b, { wing(w.id) }, {})
			t.expect(#b.wings).toBe(Catalog.constants.wingLimit)
		end)
		t.describe("a profile above a limit", function()
			local function over()
				local a = Profile.new()
				for _ = 1, Catalog.constants.wingLimit - 1 do
					give(a, "fire")
				end
				a.passes.nebula = true
				Rules.grantNebula(a)
				t.expect(#a.wings).toBe(Catalog.constants.wingLimit + 1)
				return a, Profile.new()
			end
			t.it("can trade auras for auras", function()
				local a, b = over()
				local x, y = Rules.addAura(a, "ember_aura"), Rules.addAura(b, "frost_aura")
				t.expect(Rules.validateTrade(a, b, { aura(x.id) }, { aura(y.id) })).toBe(true)
			end)
			t.it("can give an aura away and receive one", function()
				local a, b = over()
				local x, y = Rules.addAura(a, "ember_aura"), Rules.addAura(b, "frost_aura")
				t.expect(Rules.validateTrade(a, b, { aura(x.id) }, {})).toBe(true)
				t.expect(Rules.validateTrade(a, b, {}, { aura(y.id) })).toBe(true)
			end)
			t.it("can swap wings one for one", function()
				local a, b = over()
				local x, y = give(a, "mechanical"), give(b, "fire")
				t.expect(Rules.validateTrade(a, b, { wing(x.id) }, { wing(y.id) })).toBe(true)
			end)
			t.it("can give wings away", function()
				local a, b = over()
				local x = give(a, "mechanical")
				t.expect(Rules.validateTrade(a, b, { wing(x.id) }, {})).toBe(true)
			end)
			t.it("cannot receive a net wing", function()
				local a, b = over()
				local y = give(b, "fire")
				local ok, reason, side = Rules.validateTrade(a, b, {}, { wing(y.id) })
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("wings_full")
				t.expect(side).toBe("a")
			end)
		end)
		t.it("refuses a missing or shared profile", function()
			local a = Profile.new()
			for _, c in { { nil, a }, { a, nil }, { a, a }, { 5, a } } do
				local ok, reason = Rules.validateTrade(c[1], c[2], { wing("w1") }, {})
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_profile")
			end
		end)
		t.it("never changes either profile", function()
			local a, b = pair()
			local wa = give(a, "fire")
			local wb = give(b, "void")
			local sa, sb = snapshot(a), snapshot(b)
			Rules.validateTrade(a, b, { wing(wa.id) }, { wing(wb.id) })
			Rules.validateTrade(a, b, { wing("w1") }, { wing(wb.id) })
			t.expect(a).toEqual(sa)
			t.expect(b).toEqual(sb)
		end)
	end)

	t.describe("swapTrade is atomic", function()
		for _, broken in { "a", "b" } do
			t.it("changes neither profile when building side " .. broken .. " fails", function()
				local a, b = Profile.new(), Profile.new()
				local wa, wb = give(a, "fire"), give(b, "shard")
				local aa = Rules.addAura(a, "ember_aura")
				local p = if broken == "a" then a else b
				p.nextItemId = nil
				local beforeA, beforeB = snapshot(a), snapshot(b)
				t.expect(pcall(Rules.swapTrade, a, b, { wing(wa.id), aura(aa.id) }, { wing(wb.id) })).toBe(false)
				t.expect(a).toEqual(beforeA)
				t.expect(b).toEqual(beforeB)
			end)
		end
	end)

	t.describe("swapTrade", function()
		t.it("moves wings and auras both ways with new ids and kept stats", function()
			local a, b = Profile.new(), Profile.new()
			local wa = give(a, "fire", "shiny", 2) -- w2
			local wb = give(b, "void", "corrupted", 3) -- w2
			local aa = Rules.addAura(a, "ember_aura") -- a3
			local ab = Rules.addAura(b, "storm_aura") -- a3
			give(b, "mechanical") -- b: w4, counter 5
			a.nextItemId = 10
			local ok = Rules.swapTrade(a, b, { wing(wa.id), aura(aa.id) }, { wing(wb.id), aura(ab.id) })
			t.expect(ok).toBe(true)
			-- a gets ids from a's counter (10, 11), b from b's (5, 6)
			local gotWing = a.wings[#a.wings]
			t.expect(gotWing.id).toBe("w10")
			t.expect(gotWing.wingType).toBe("void")
			t.expect(gotWing.mutation).toBe("corrupted")
			t.expect(gotWing.stars).toBe(3)
			t.expect(a.auras[1].id).toBe("a11")
			t.expect(a.auras[1].auraType).toBe("storm_aura")
			t.expect(a.nextItemId).toBe(12)
			local fire = b.wings[#b.wings]
			t.expect(fire.wingType).toBe("fire")
			t.expect(fire.id).toBe("w5")
			t.expect(fire.mutation).toBe("shiny")
			t.expect(fire.stars).toBe(2)
			t.expect(b.auras[1].id).toBe("a6")
			t.expect(b.auras[1].auraType).toBe("ember_aura")
			t.expect(b.nextItemId).toBe(7)
			t.expect(Rules.findWing(a, wa.id)).toBeNil()
			t.expect(Rules.findWing(b, wb.id)).toBeNil()
			t.expect(#a.wings).toBe(2)
			t.expect(#b.wings).toBe(3)
			t.expect(#a.auras).toBe(1)
			t.expect(#b.auras).toBe(1)
		end)
		t.it("moves one way only", function()
			local a, b = Profile.new(), Profile.new()
			local wa = give(a, "fire")
			t.expect(Rules.swapTrade(a, b, { wing(wa.id) }, {})).toBe(true)
			t.expect(#a.wings).toBe(1)
			t.expect(#b.wings).toBe(2)
			t.expect(b.wings[2].id).toBe("w2")
			t.expect(b.wings[2].wingType).toBe("fire")
			t.expect(b.nextItemId).toBe(3)
		end)
		t.it("keeps equipped, plot and ids consistent", function()
			local a, b = Profile.new(), Profile.new()
			local wa = give(a, "fire")
			Rules.swapTrade(a, b, { wing(wa.id) }, {})
			t.expect(a.equippedWing).toBe("w1")
			t.expect(Rules.findWing(a, a.equippedWing)).toBeTruthy()
			t.expect(Rules.isDisplayed(a, wa.id)).toBe(false)
			t.expect(Profile.reconcile(snapshot(a))).toEqual(a)
			t.expect(Profile.reconcile(snapshot(b))).toEqual(b)
		end)
		t.it("refuses every way and leaves both profiles untouched", function()
			local a, b = Profile.new(), Profile.new()
			local wa, wb = give(a, "fire"), give(b, "fire")
			Rules.placeWing(a, 1, wa.id)
			local na = give(a, "nebula")
			local aEq = Rules.addAura(a, "ember_aura")
			Rules.equipAura(a, aEq.id)
			local cases = {
				{ { wing(wa.id) }, { wing(wb.id) }, "displayed" },
				{ { wing("w1") }, { wing(wb.id) }, "equipped" },
				{ { aura(aEq.id) }, {}, "equipped" },
				{ { wing(na.id) }, {}, "exclusive" },
				{ { wing("w99") }, {}, "not_owned" },
				{ { wing(na.id), wing(na.id) }, {}, "bad_offer" },
				{ {}, {}, "empty" },
				{ { { kind = "gem", id = "x" } }, {}, "bad_item" },
			}
			for _, c in cases do
				local sa, sb = snapshot(a), snapshot(b)
				local ok, reason = Rules.swapTrade(a, b, c[1], c[2])
				t.expect(ok).toBeNil()
				t.expect(reason).toBe(c[3])
				t.expect(a).toEqual(sa)
				t.expect(b).toEqual(sb)
			end
		end)
		t.it("leaves both profiles untouched when a limit blocks it", function()
			local a, b = Profile.new(), Profile.new()
			for _ = 1, Catalog.constants.wingLimit do
				give(b, "fire")
			end
			local w = give(a, "fire")
			local sa, sb = snapshot(a), snapshot(b)
			local ok, reason, side = Rules.swapTrade(a, b, { wing(w.id) }, {})
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("wings_full")
			t.expect(side).toBe("b")
			t.expect(a).toEqual(sa)
			t.expect(b).toEqual(sb)
		end)
		t.it("marks what comes from another player, until its first owner has it back as it was", function()
			-- profiles 1 to 3; passes the last wing of one to another
			local ps = { Profile.new(), Profile.new(), Profile.new() }
			local function pass(from: number, to: number)
				local list = ps[from].wings
				t.expect(Rules.swapTrade(ps[from], ps[to], { wing(list[#list].id) }, {}, from, to)).toBe(true)
				local got = ps[to].wings[#ps[to].wings]
				return { got.traded or false, got.owner or 0 }
			end
			give(ps[1], "fire").stars = 1
			local book = table.clone(ps[1].book)
			t.expect(pass(1, 2)).toEqual({ true, 1 })
			t.expect(pass(2, 3)).toEqual({ true, 1 }) -- through several hands
			t.expect(pass(3, 2)).toEqual({ true, 1 })
			ps[2] = Profile.reconcile(Profile.toSave(ps[2]))
			t.expect(pass(2, 1)).toEqual({ false, 0 })
			t.expect(ps[1].book).toEqual(book)
			-- changed on the way: with one more star, or evolved
			t.expect(pass(1, 2)).toEqual({ true, 1 })
			for _ = 1, 2 do
				give(ps[2], "fire").stars = 1
			end
			local ids = {}
			for i = 2, 4 do
				ids[i - 1] = ps[2].wings[i].id
			end
			t.expect(Rules.combine(ps[2], ids, ids[1]).owner).toBeNil()
			t.expect(pass(2, 1)).toEqual({ true, 0 })
			t.expect(pass(1, 2)).toEqual({ true, 0 })
			local own = give(ps[1], "fire")
			t.expect(pass(1, 2)).toEqual({ true, 1 })
			ps[2].materials.titan_ember, ps[2].minerals.lava_mineral = 3, 10
			t.expect(Rules.evolve(ps[2], ps[2].wings[#ps[2].wings].id).wingType).toBe("solar")
			t.expect(pass(2, 1)).toEqual({ true, 0 })
			t.expect(own.traded).toBeNil()
			-- from before the owner was kept
			give(ps[1], "fire").traded = true
			t.expect(pass(1, 2)).toEqual({ true, 0 })
			t.expect(pass(2, 1)).toEqual({ true, 0 })
		end)
		t.it("the received items stay tradable and ids never repeat", function()
			local a, b = Profile.new(), Profile.new()
			local wa = give(a, "fire")
			Rules.swapTrade(a, b, { wing(wa.id) }, {})
			local back = b.wings[2]
			t.expect(Rules.swapTrade(b, a, { wing(back.id) }, {})).toBe(true)
			local seen = {}
			for _, w in a.wings do
				t.expect(seen[w.id]).toBeNil()
				seen[w.id] = true
			end
		end)
	end)

	Catalog.constants.aurasTradeable = false
	t.describe("Auras that can't be traded", function()
		t.it("are refused alone and beside wings, on either side, and wings go on", function()
			local a, b = Profile.new(), Profile.new()
			local mine, x = give(a, "fire"), Rules.addAura(a, "ember_aura")
			t.expect({ Rules.tradable(a, "aura", x.id) }).toEqual({ nil, "auras_stay" })
			t.expect({ Rules.validateTrade(a, b, { aura(x.id) }, {}) }).toEqual({ nil, "auras_stay", "a" })
			t.expect({ Rules.validateTrade(b, a, {}, { wing(mine.id), aura(x.id) }) }).toEqual({ nil, "auras_stay", "b" })
			t.expect({ Rules.swapTrade(a, b, { aura(x.id) }, {}) }).toEqual({ nil, "auras_stay", "a" })
			t.expect({ #a.auras, #b.auras }).toEqual({ 1, 0 })
			t.expect(Rules.swapTrade(a, b, { wing(mine.id) }, {})).toBe(true)
		end)
		t.it("stay and work when they came by a trade before", function()
			local p = Profile.new()
			local x = Rules.addAura(p, "ember_aura")
			x.traded, x.owner = true, 7
			p = Profile.reconcile(Profile.toSave(p), 1_700_000_000)
			t.expect(p.auras).toEqual({ { id = x.id, auraType = "ember_aura", traded = true, owner = 7 } })
			local without = Rules.coinMultiplier(p)
			t.expect(Rules.equipAura(p, x.id)).toBe(true)
			t.expect(Rules.coinMultiplier(p)).toBeCloseTo(without * Catalog.auras.ember_aura.coinMult)
		end)
	end)
end

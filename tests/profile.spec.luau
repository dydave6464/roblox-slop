local Catalog = require("../src/shared/Catalog")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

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
	t.describe("Profile.new", function()
		t.it("builds the default profile", function()
			local p = Profile.new()
			t.expect(p.version).toBe(2)
			t.expect(p.coins).toBe(0)
			t.expect(p.nextItemId).toBe(2)
			t.expect(p.equippedWing).toBe("w1")
			t.expect(p.wings).toEqual({ { id = "w1", wingType = "starter", mutation = "normal", stars = 0 } })
			t.expect(p.pickaxe).toBe("rusty")
			t.expect(p.upgrades).toEqual({ backpack = 0, blast = 0 })
			t.expect(p.unlocked).toEqual({ crystal = true })
			t.expect(p.equippedAura).toBeNil()
		end)
		t.it("returns independent tables", function()
			local a, b = Profile.new(), Profile.new()
			a.minerals.quartz = 3
			t.expect(b.minerals.quartz).toBeNil()
		end)
	end)

	-- a loaded profile has its first wing in the book
	local function fresh()
		local p = Profile.new()
		p.book["starter:normal"] = true
		return p
	end

	t.describe("Profile.reconcile", function()
		t.it("fills an empty table", function()
			t.expect(Profile.reconcile({})).toEqual(fresh())
		end)
		t.it("handles non-table input", function()
			t.expect(Profile.reconcile(nil)).toEqual(fresh())
		end)
		t.it("keeps existing data", function()
			local p = Profile.reconcile({ coins = 500, pickaxe = "iron" })
			t.expect(p.coins).toBe(500)
			t.expect(p.pickaxe).toBe("iron")
			t.expect(p.upgrades).toEqual({ backpack = 0, blast = 0 })
		end)
		t.it("drops wings of unknown type and repoints equipped", function()
			local p = Profile.reconcile({
				wings = {
					{ id = "w1", wingType = "bogus", mutation = "normal", stars = 0 },
					{ id = "w2", wingType = "fire", mutation = "shiny", stars = 1 },
				},
				equippedWing = "w1",
				nextItemId = 3,
			})
			t.expect(#p.wings).toBe(1)
			t.expect(p.wings[1].id).toBe("w2")
			t.expect(p.equippedWing).toBe("w2")
		end)
		t.it("restores the starter wing when none remain", function()
			local p = Profile.reconcile({ wings = { { id = "w9", wingType = "bogus", mutation = "normal", stars = 0 } } })
			t.expect(#p.wings).toBe(1)
			t.expect(p.wings[1].wingType).toBe("starter")
			t.expect(p.equippedWing).toBe(p.wings[1].id)
		end)
		t.it("restores starter with a fresh id when nextItemId is stale", function()
			local p = Profile.reconcile({ wings = {}, nextItemId = 5 })
			t.expect(p.wings[1].id).toBe("w5")
			t.expect(p.nextItemId).toBe(6)
			t.expect(p.equippedWing).toBe("w5")
		end)
	end)

	t.describe("Upgrade levels of a save from before those in between", function()
		-- what each level gave then
		local CAPACITY = { [0] = 20, 40, 80, 160, 320, 640, 1280, 2560 }
		local BONUS = { [0] = 0, 0.25, 0.5, 0.75, 1, 1.25 }
		t.it("are worth as much as before, or more", function()
			for _, version in { 1, false } :: { any } do
				for level, capacity in CAPACITY do
					local p = Profile.reconcile({ version = version or nil, upgrades = { backpack = level, blast = math.min(level, #BONUS) } })
					t.expect(Rules.backpackCapacity(p)).toBe(capacity)
					local now = Catalog.blast.levels[p.upgrades.blast]
					t.expect((if now then now.bonus else 0) >= BONUS[math.min(level, #BONUS)]).toBe(true)
				end
			end
		end)
		t.it("are counted anew once only, and those of today never", function()
			local first = Profile.reconcile({ version = 1, upgrades = { backpack = 5, blast = 2 }, pickaxe = "star_forge" })
			t.expect({ first.version, first.upgrades, first.pickaxe }).toEqual({ 2, { backpack = 6, blast = 3 }, "star_forge" } :: any)
			t.expect(Profile.reconcile(Profile.toSave(first)).upgrades).toEqual({ backpack = 6, blast = 3 })
			for level = 0, #Catalog.backpack.levels do
				t.expect(Profile.reconcile({ version = 2, upgrades = { backpack = level, blast = 0 } }).upgrades.backpack).toBe(level)
			end
		end)
	end)

	t.describe("Profile.reconcile repair", function()
		local function wing(id, wingType, stars)
			return { id = id, wingType = wingType or "starter", mutation = "normal", stars = stars or 0 }
		end
		local function unique(p)
			local seen = {}
			for _, w in p.wings do
				if seen[w.id] then
					return false
				end
				seen[w.id] = true
			end
			return true
		end

		t.it("raises nextItemId above existing wing ids", function()
			local p = Profile.reconcile({
				wings = { wing("w1"), wing("w2", "void", 3) },
				equippedWing = "w1",
				coins = 1e6,
			})
			t.expect(p.nextItemId).toBe(3)
			local Rules = require("../src/shared/Rules")
			p.coins = 1e30
			local w = Rules.buyWing(p, "void", 0)
			t.expect(w.id).toBe("w3")
			t.expect(unique(p)).toBe(true)
		end)
		t.it("repairs a NaN nextItemId", function()
			local p = Profile.reconcile({ nextItemId = 0 / 0 })
			t.expect(p.nextItemId).toBe(2)
		end)
		t.it("gives duplicate and missing ids fresh ones", function()
			local p = Profile.reconcile({
				wings = { wing("w1"), wing("w1", "fire"), { wingType = "fire", mutation = "normal", stars = 0 }, wing(5, "fire") },
				equippedWing = "w1",
			})
			t.expect(#p.wings).toBe(4)
			t.expect(unique(p)).toBe(true)
			for _, w in p.wings do
				t.expect(type(w.id)).toBe("string")
			end
			t.expect(p.wings[1].id).toBe("w1")
			t.expect(p.equippedWing).toBe("w1")
			t.expect(p.nextItemId > 4).toBe(true)
		end)
		t.it("repairs aura ids", function()
			local p = Profile.reconcile({
				auras = { { id = "a1", auraType = "ember_aura" }, { id = "a1", auraType = "frost_aura" }, { auraType = "storm_aura" } },
			})
			t.expect(#p.auras).toBe(3)
			t.expect(p.auras[1].id).toBe("a1")
			t.expect(p.auras[2].id ~= "a1").toBe(true)
			t.expect(p.auras[3].id ~= p.auras[2].id).toBe(true)
			t.expect(p.nextItemId).toBe(4)
		end)
		t.it("makes coins and aura points finite and non-negative", function()
			for _, bad in { 0 / 0, math.huge, -5e9, -math.huge } do
				local p = Profile.reconcile({ coins = bad, auraPoints = bad })
				t.expect(p.coins).toBe(0)
				t.expect(p.auraPoints).toBe(0)
			end
		end)
		t.it("cleans stored counts and drops unknown keys", function()
			local p = Profile.reconcile({
				minerals = { quartz = 3.7, bogus = 5, amethyst = 0 / 0, basalt = -2 },
				energy = { crystal = math.huge, mars = 1 },
				fragments = { volcanic = 2, quartz = 1 },
				materials = { golem_core = -1, junk = 4, titan_ember = 2 },
			})
			t.expect(p.minerals).toEqual({ quartz = 3, amethyst = 0, basalt = 0 })
			t.expect(p.energy).toEqual({ crystal = 0 })
			t.expect(p.fragments).toEqual({ volcanic = 2 })
			t.expect(p.materials).toEqual({ golem_core = 0, titan_ember = 2 })
		end)
		t.it("clamps stars to whole numbers within range", function()
			local p = Profile.reconcile({
				wings = { wing("w1", "starter", 1e9), wing("w2", "fire", -1), wing("w3", "fire", 2.5), wing("w4", "fire", 0 / 0) },
			})
			t.expect(p.wings[1].stars).toBe(3)
			t.expect(p.wings[2].stars).toBe(0)
			t.expect(p.wings[3].stars).toBe(2)
			t.expect(p.wings[4].stars).toBe(0)
		end)
		t.it("resets a broken pickaxe and clamps upgrades", function()
			local p = Profile.reconcile({ pickaxe = 5, upgrades = { backpack = 99, blast = -3 } })
			t.expect(p.pickaxe).toBe("rusty")
			t.expect(p.upgrades).toEqual({ backpack = #Catalog.backpack.levels, blast = 0 })
			local q = Profile.reconcile({ upgrades = { backpack = 0 / 0, blast = 1.9 } })
			t.expect(q.upgrades).toEqual({ backpack = 0, blast = 1 })
		end)
		t.it("keeps only known unlocked planets and always crystal", function()
			local p = Profile.reconcile({ unlocked = { volcanic = true, mars = true } })
			t.expect(p.unlocked).toEqual({ crystal = true, volcanic = true })
			t.expect(Profile.reconcile({ unlocked = {} }).unlocked).toEqual({ crystal = true })
		end)
		t.it("drops auras of unknown types and clears an equipped one", function()
			local p = Profile.reconcile({
				auras = { { id = "a2", auraType = "frost_aura" }, { id = "a3", auraType = "gone_aura" }, { id = "a4" } },
				equippedAura = "a3",
			})
			t.expect(p.auras).toEqual({ { id = "a2", auraType = "frost_aura" } })
			t.expect(p.equippedAura).toBeNil()
			local q = Profile.reconcile({ auras = { { id = "a2", auraType = "frost_aura" } }, equippedAura = "a2" })
			t.expect(q.equippedAura).toBe("a2")
		end)
		t.it("repairs chest times that are not finite", function()
			local p = Profile.reconcile({ chests = { a = 0 / 0, b = 100 } })
			t.expect(p.chests).toEqual({ a = 0, b = 100 })
		end)
		t.it("takes chest times ahead of the clock back to now, so that no chest stays shut", function()
			local p = Profile.reconcile({ chests = { a = 5000, b = 1000, c = 999, d = math.huge } }, 1000)
			t.expect(p.chests).toEqual({ a = 1000, b = 1000, c = 999, d = 0 })
			local before = os.time()
			t.expect(Profile.reconcile({ chests = { a = before + 1e6 } }).chests.a <= os.time()).toBe(true)
		end)
		t.it("a repaired profile no longer lets NaN coins buy things", function()
			local Rules = require("../src/shared/Rules")
			local p = Profile.reconcile({ coins = 0 / 0 })
			local ok, reason = Rules.buyWing(p, "void", 0)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("not_enough")
		end)
	end)

	t.describe("Profile.reconcile round 2", function()
		local Rules = require("../src/shared/Rules")
		local function three(p)
			local seen = {}
			for _, w in p.wings do
				seen[w.id] = true
			end
			p.coins = 1e30
			for i = 1, 5 do
				local w = Rules.addWing(p, "starter", 0)
				t.expect(w ~= nil).toBe(true)
				t.expect(seen[w.id]).toBeNil()
				seen[w.id] = true
			end
		end
		local function fire()
			return { wingType = "fire", mutation = "normal", stars = 0 }
		end

		t.it("returns and stays unique for a huge saved counter", function()
			local cases = {
				{ nextItemId = 2 ^ 53, wings = { fire(), fire() } },
				{ nextItemId = 2 ^ 53 - 1, wings = { fire(), fire(), fire() } },
				{ nextItemId = 2 ^ 53 },
				{ nextItemId = 1e300 },
				{ nextItemId = math.huge },
				{ nextItemId = 2.9 },
				{ wings = { { id = "w4503599627370500", wingType = "starter", mutation = "normal", stars = 0 } } },
				{ wings = { { id = "w9007199254740993", wingType = "starter" }, { wingType = "fire" }, { wingType = "fire" } } },
				{ wings = { { id = "w" .. string.rep("9", 400), wingType = "starter" }, { wingType = "fire" } } },
				{ nextItemId = 2 ^ 52, wings = { { wingType = "fire" } } },
			}
			for _, c in cases do
				local p = Profile.reconcile(c)
				t.expect(p.nextItemId <= 2 ^ 52 + 10).toBe(true)
				local ids = {}
				for _, w in p.wings do
					t.expect(ids[w.id]).toBeNil()
					ids[w.id] = true
				end
				three(p)
			end
		end)
		t.it("renames wings whose id suffix is above the cap", function()
			local over = Profile.reconcile({ wings = { { id = "w4503599627370500", wingType = "starter" } } })
			t.expect(over.wings[1].id ~= "w4503599627370500").toBe(true)
			local huge = Profile.reconcile({ wings = { { id = "w9007199254740993", wingType = "starter" }, { wingType = "fire" } } })
			t.expect(huge.wings[1].id ~= "w9007199254740993").toBe(true)
			local long = Profile.reconcile({ wings = { { id = "w" .. string.rep("9", 400), wingType = "starter" } } })
			t.expect(long.wings[1].id ~= "w" .. string.rep("9", 400)).toBe(true)
			t.expect(long.nextItemId <= 10).toBe(true)
		end)
		t.it("repairs a 2.9 counter to a whole number", function()
			t.expect(Profile.reconcile({ nextItemId = 2.9 }).nextItemId).toBe(2)
		end)
		t.it("keeps a chest slot at zero for a bad time so the first reward is not re-armed", function()
			for _, bad in { 0 / 0, -5, math.huge } do
				local p = Profile.reconcile({ chests = { a = bad } })
				t.expect(p.chests.a).toBe(0)
				local r = Rules.openChest(p, "a", "crystal", 1000)
				t.expect(r.first).toBe(false)
				t.expect(r.coins > 0).toBe(true)
			end
		end)
		t.it("an aura id raises nextItemId", function()
			local p = Profile.reconcile({ auras = { { id = "a50", auraType = "ember_aura" } } })
			t.expect(p.nextItemId).toBe(51)
		end)
		t.it("renumbers at the cap and keeps equipped, displayed and ids stable", function()
			local p = Profile.reconcile({ nextItemId = 2 ^ 52, wings = { { wingType = "fire" } } })
			local a = Rules.addWing(p, "fire", 0)
			local b = Rules.addWing(p, "void", 0)
			local c = Rules.addWing(p, "mechanical", 0)
			p.equippedWing = c.id
			p.plot = { ["1"] = c.id, ["2"] = b.id }
			table.remove(p.wings, 3) -- drops b
			local q = Profile.reconcile(p)
			t.expect(q.equippedWing).toBe(c.id)
			t.expect(Rules.findWing(q, q.equippedWing).wingType).toBe("mechanical")
			t.expect(q.plot["1"]).toBe(q.equippedWing)
			t.expect(q.wings[1].wingType).toBe("fire")
			t.expect(#q.wings).toBe(3)
			local snapshot = copy(q)
			t.expect(Profile.reconcile(q)).toEqual(snapshot)
			Rules.addWing(q, "fire", 0)
			snapshot = copy(q)
			t.expect(Profile.reconcile(q)).toEqual(snapshot)
			t.expect(a ~= nil).toBe(true)
		end)
		t.it("renumbers wings and auras from 2 with one counter", function()
			local p = Profile.reconcile({
				nextItemId = 2 ^ 52,
				wings = { { id = "w9", wingType = "fire" }, { id = "w4503599627370000", wingType = "void" } },
				equippedWing = "w4503599627370000",
				auras = { { id = "a7", auraType = "ember_aura" } },
				equippedAura = "a7",
				plot = { ["1"] = "w9", ["2"] = "gone" },
			})
			t.expect(p.wings[1].id).toBe("w2")
			t.expect(p.wings[2].id).toBe("w3")
			t.expect(p.auras[1].id).toBe("a4")
			t.expect(p.equippedWing).toBe("w3")
			t.expect(p.equippedAura).toBe("a4")
			t.expect(p.plot).toEqual({ ["1"] = "w2" })
			t.expect(p.nextItemId).toBe(5)
		end)
		t.it("keeps a counter at the headroom margin and renumbers one past it", function()
			local keep = Profile.reconcile({ nextItemId = 2 ^ 52 - 1e6 })
			t.expect(keep.nextItemId).toBe(2 ^ 52 - 1e6)
			t.expect(keep.wings[1].id).toBe("w1")
			local over = Profile.reconcile({ nextItemId = 2 ^ 52 - 1e6 + 1 })
			t.expect(over.nextItemId).toBe(3)
			t.expect(over.wings[1].id).toBe("w2")
			t.expect(over.equippedWing).toBe("w2")
		end)
		t.it("clears an equipped aura that is not an owned aura id", function()
			local base = { auras = { { id = "a5", auraType = "ember_aura" } } }
			base.equippedAura = "a5"
			t.expect(Profile.reconcile(copy(base)).equippedAura).toBe("a5")
			for _, bad in { "a6", "ember_aura", 5, true, {} } do
				local c = copy(base)
				c.equippedAura = bad
				t.expect(Profile.reconcile(c).equippedAura).toBeNil()
			end
			t.expect(Profile.reconcile({ equippedAura = "a1" }).equippedAura).toBeNil()
		end)
		t.it("does not point a stale equipped aura at a renumbered aura", function()
			local p = Profile.reconcile({
				nextItemId = 2 ^ 52,
				auras = { { id = "a2", auraType = "ember_aura" } },
				equippedAura = "a3", -- stale: no such aura, but "a3" is the renumbered id
			})
			t.expect(p.auras[1].id).toBe("a3")
			t.expect(p.equippedAura).toBeNil()
			local q = Profile.reconcile({
				nextItemId = 2 ^ 52,
				auras = { { id = "a2", auraType = "ember_aura" } },
				equippedAura = 3,
			})
			t.expect(q.equippedAura).toBeNil()
		end)
		t.it("drops stale and duplicate plot entries on a normal profile", function()
			local p = Profile.reconcile({
				wings = { { id = "w1", wingType = "starter" }, { id = "w2", wingType = "fire" } },
				nextItemId = 3,
				plot = { ["1"] = "w2", ["2"] = "w9", ["3"] = "w1", ["4"] = "w1" },
			})
			t.expect(p.plot).toEqual({ ["1"] = "w2", ["3"] = "w1" })
		end)
		t.it("keeps only cubes 1 to 12 and converts number keys", function()
			local p = Profile.reconcile({
				wings = { { id = "w1", wingType = "starter" }, { id = "w2", wingType = "fire" }, { id = "w3", wingType = "void" } },
				nextItemId = 4,
				plot = { [1] = "w1", ["12"] = "w2", ["13"] = "w3", ["0"] = "w3", ["1.0"] = "w3", slot1 = "w3", [2.5] = "w3" },
			})
			t.expect(p.plot).toEqual({ ["1"] = "w1", ["12"] = "w2" })
		end)
		t.it("lets the string key win over a number key for the same cube", function()
			for _ = 1, 20 do
				local p = Profile.reconcile({
					wings = { { id = "w1", wingType = "starter" }, { id = "w2", wingType = "fire" } },
					nextItemId = 3,
					plot = { [1] = "w2", ["1"] = "w1" },
				})
				t.expect(p.plot).toEqual({ ["1"] = "w1" })
			end
		end)
		t.it("a stale equipped aura cannot adopt a freshly repaired id", function()
			local p = Profile.reconcile({
				nextItemId = 6,
				auras = { { id = "a5", auraType = "ember_aura" }, { auraType = "galaxy_aura" } },
				equippedAura = "a6",
			})
			t.expect(p.auras[2].id).toBe("a6")
			t.expect(p.equippedAura).toBeNil()
			local q = Profile.reconcile({
				nextItemId = 6,
				auras = { { id = "a5", auraType = "ember_aura" }, { auraType = "galaxy_aura" } },
				equippedAura = "a5",
			})
			t.expect(q.equippedAura).toBe("a5")
		end)
		t.it("a stale plot or equipped wing cannot adopt a freshly repaired id", function()
			local p = Profile.reconcile({
				nextItemId = 6,
				wings = { { id = "w5", wingType = "starter" }, { wingType = "fire" } },
				equippedWing = "w6",
				plot = { ["1"] = "w6", ["2"] = "w5" },
			})
			t.expect(p.wings[2].id).toBe("w6")
			t.expect(p.plot).toEqual({ ["2"] = "w5" })
			t.expect(p.equippedWing).toBe("w5")
		end)
		t.it("drops non-string plot values", function()
			local p = Profile.reconcile({ plot = { ["1"] = 5, ["2"] = true, ["3"] = {} } })
			t.expect(p.plot).toEqual({})
		end)
		t.it("starts without chosen weapon slots, also in an old save", function()
			t.expect(Profile.new().gunSlots).toEqual({})
			t.expect(Profile.reconcile({ version = 1, coins = 5 }).gunSlots).toEqual({})
		end)
		t.it("keeps chosen weapon slots of owned wings and repairs broken ones", function()
			local function slots(saved)
				return Profile.reconcile({
					wings = { { id = "w1", wingType = "starter" }, { id = "w2", wingType = "fire" }, { id = "w3", wingType = "void" } },
					nextItemId = 4,
					equippedWing = "w1",
					gunSlots = saved,
				}).gunSlots
			end
			t.expect(slots({ ["2"] = "w3", ["3"] = "w2" })).toEqual({ ["2"] = "w3", ["3"] = "w2" })
			t.expect(slots({ ["2"] = "gone", ["3"] = "w2" })).toEqual({ ["3"] = "w2" })
			t.expect(slots({ ["2"] = "w2", ["3"] = "w2" })).toEqual({ ["2"] = "w2" })
			t.expect(slots({ ["2"] = 0 / 0, ["3"] = {} })).toEqual({})
			t.expect(slots({ ["1"] = "w2", ["4"] = "w3", [2] = "w2", other = "w3" })).toEqual({})
			for _, bad in { 5, "w2", true } do
				t.expect(slots(bad)).toEqual({})
			end
			-- worn at the moment: the choice waits until another wing is worn
			t.expect(slots({ ["2"] = "w1" })).toEqual({ ["2"] = "w1" })
		end)
		t.it("renumbers the weapon slots with the wings", function()
			local saved = {
				nextItemId = 2 ^ 52,
				wings = { { id = "w9", wingType = "fire" }, { id = "w4503599627370000", wingType = "void" } },
				equippedWing = "w9",
				gunSlots = { ["2"] = "w4503599627370000", ["3"] = "w2" }, -- "w2" is stale, and a new id
			}
			local p = Profile.reconcile(saved)
			t.expect(p.wings[2].id).toBe("w3")
			t.expect(p.gunSlots).toEqual({ ["2"] = "w3" })
			t.expect(Profile.reconcile(copy(p))).toEqual(p)
		end)
		t.it("a stale weapon slot cannot adopt a freshly repaired id", function()
			local p = Profile.reconcile({
				nextItemId = 5,
				wings = { { id = "w1", wingType = "starter" }, { wingType = "fire" } },
				gunSlots = { ["2"] = "w5" },
			})
			t.expect(p.wings[2].id).toBe("w5")
			t.expect(p.gunSlots).toEqual({})
		end)
		t.it("keeps receipts with string keys and finite number values", function()
			local p = Profile.reconcile({ receipts = { a = 5, b = "x", c = 0 / 0, d = math.huge, [1] = 3 } })
			t.expect(p.receipts).toEqual({ a = 5 })
		end)
		t.it("keeps only known boolean passes", function()
			local p = Profile.reconcile({
				passes = { coins2x = true, backpack = false, storage = 1, meditation2x = "yes", cubes = true, nebula = true, nebulaGranted = true, bogus = true },
			})
			t.expect(p.passes).toEqual({ coins2x = true, backpack = false, cubes = true, nebula = true, nebulaGranted = true })
		end)
		t.it("keeps the first owner of a traded thing, and nothing that is no user id", function()
			for owner, kept in { [5] = 5, [-1] = -1, [1.5] = false, [math.huge] = false, ["5"] = false } :: { [any]: any } do
				local p = Profile.reconcile({ wings = { { id = "w1", wingType = "fire", traded = true, owner = owner } }, auras = { { id = "a2", auraType = "ember_aura", traded = true, owner = owner } } })
				t.expect({ p.wings[1].owner or false, p.auras[1].owner or false, p.wings[1].traded }).toEqual({ kept, kept, true })
			end
			t.expect(Profile.reconcile({ wings = { { id = "w1", wingType = "fire", owner = 5 } } }).wings[1].owner).toBeNil()
		end)
		t.it("repairs leftAt and leftRate to finite, non-negative numbers", function()
			for _, bad in { 0 / 0, -5, math.huge, -math.huge, "x" } do
				local p = Profile.reconcile({ leftAt = bad, leftRate = bad })
				t.expect(p.leftAt).toBe(0)
				t.expect(p.leftRate).toBe(0)
			end
			local p = Profile.reconcile({ leftAt = 1700000000, leftRate = 12.5 })
			t.expect(p.leftAt).toBe(1700000000)
			t.expect(p.leftRate).toBe(12.5)
		end)
		t.it("replaces stage 2 fields of the wrong type", function()
			local p = Profile.reconcile({ plot = 5, receipts = "x", passes = 7 })
			t.expect(p.plot).toEqual({})
			t.expect(p.receipts).toEqual({})
			t.expect(p.passes).toEqual({})
		end)
		t.it("never renumbers a normal profile", function()
			local p = Profile.new()
			Rules.addWing(p, "fire", 0)
			p.equippedWing = "w2"
			p.plot = { ["1"] = "w2" }
			p.nextItemId = 700
			local q = Profile.reconcile(p)
			t.expect(q.wings[2].id).toBe("w2")
			t.expect(q.plot["1"]).toBe("w2")
			t.expect(q.nextItemId).toBe(700)
		end)
		t.it("is idempotent for every corrupt input", function()
			local function inputs()
				return {
					{ nextItemId = 2 ^ 53, wings = { { wingType = "fire" }, { wingType = "fire" } } },
					{ nextItemId = 2 ^ 53 - 1, wings = { { wingType = "fire" }, { wingType = "fire" }, { wingType = "fire" } } },
					{ nextItemId = 2 ^ 53 },
					{ nextItemId = 1e300 },
					{ nextItemId = math.huge },
					{ nextItemId = 2.9 },
					{ nextItemId = 0 / 0 },
					{ nextItemId = 2 ^ 52, wings = { { wingType = "fire" } } },
					{ wings = { { id = "w4503599627370500", wingType = "starter" } } },
					{ wings = { { id = "w9007199254740993", wingType = "starter" }, { wingType = "fire" } } },
					{ wings = { { id = "w" .. string.rep("9", 400), wingType = "starter" } } },
					{ wings = { { id = "w1", wingType = "starter" }, { id = "w1", wingType = "fire" } }, equippedWing = "w1" },
					{ auras = { { id = "a1", auraType = "ember_aura" }, { id = "a1", auraType = "frost_aura" }, { auraType = "storm_aura" } } },
					{ auras = { { id = "a50", auraType = "ember_aura" } } },
					{ coins = 0 / 0, auraPoints = -1, pickaxe = "bogus", upgrades = { backpack = 99, blast = -1 } },
					{ minerals = { quartz = 3.7, bogus = 1 }, energy = { mars = 1 }, unlocked = { crystal = false } },
					{ chests = { a = 0 / 0, b = -4 } },
					{ wings = { { id = "w1", wingType = "fire", stars = 1e9 } } },
					{},
				}
			end
			for i, input in inputs() do
				local once = Profile.reconcile(input)
				local twice = Profile.reconcile(Profile.reconcile(inputs()[i]))
				t.expect(twice).toEqual(once)
			end
		end)
		t.it("repairs unlocked crystal = false", function()
			t.expect(Profile.reconcile({ unlocked = { crystal = false } }).unlocked.crystal).toBe(true)
		end)
		t.it("keeps fractional coins", function()
			t.expect(Profile.reconcile({ coins = 12.5 }).coins).toBe(12.5)
		end)
	end)

	t.describe("Profile exploration fields", function()
		local Explore = require("../src/shared/Explore")
		t.it("starts empty", function()
			local p = Profile.new()
			t.expect(p.places).toEqual({})
			t.expect(p.mapRewards).toEqual({})
			t.expect(p.placeRewards).toEqual({})
			t.expect(p.timers).toEqual({})
			t.expect(p.trail).toBeNil()
			t.expect(p.nomadVisits).toEqual({})
		end)
		t.it("leads a new player to Crystal, and nobody who has a save", function()
			t.expect(Profile.new().tracked).toBe("crystal")
			t.expect(Profile.reconcile(nil, 1000).tracked).toBe("crystal")
			t.expect(Profile.reconcile({ version = 1, coins = 5 }, 1000).tracked).toBeNil()
			-- one who has stopped the arrow
			local p = Profile.reconcile(nil, 1000)
			p.tracked = nil
			t.expect(Profile.reconcile(p, 1000).tracked).toBeNil()
		end)
		t.it("marks a save from before the portals changed, once", function()
			t.expect(Profile.new().portalNews).toBeNil()
			t.expect(Profile.reconcile(nil, 1000).portalNews).toBeNil()
			local p = Profile.reconcile({ version = 1, unlocked = { volcanic = true } }, 1000)
			t.expect(p.portalNews).toBe(true)
			t.expect(Profile.reconcile(p, 1000).portalNews).toBe(true) -- left before it was shown
			p.portalNews = nil
			t.expect(Profile.reconcile(p, 1000).portalNews).toBeNil()
			p.portalNews = "x"
			t.expect(Profile.reconcile(p, 1000).portalNews).toBeNil()
		end)
		t.it("remembers that the line of the first fight was shown", function()
			t.expect(Profile.reconcile({ version = 1 }, 1000).gunsTold).toBeNil()
			t.expect(Profile.reconcile({ version = 1, gunsTold = true }, 1000).gunsTold).toBe(true)
			t.expect(Profile.reconcile({ version = 1, gunsTold = 5 }, 1000).gunsTold).toBeNil()
		end)
		t.it("counts a planet as discovered in an old save with one of its spots", function()
			local p = Profile.reconcile({ version = 1, coins = 7, discovered = { crystal_cave = true } })
			t.expect(Explore.isDiscovered(p, "crystal")).toBe(true)
			t.expect(Explore.isDiscovered(p, "volcanic")).toBe(false)
			t.expect(p.coins).toBe(7)
		end)
		t.it("keeps good values", function()
			local saved = {
				places = { crystal = true, long_silence = true },
				mapRewards = { ["4"] = true, ["12"] = true },
				placeRewards = { whisper_aura = true },
				tracked = "volcanic_lab",
				timers = { wreck1 = 900, vault = 1000 },
				trail = "stardust",
				nomadVisits = { "job:3", "job:4" },
			}
			local p = Profile.reconcile(copy(saved), 1000)
			for key, value in saved do
				t.expect(p[key]).toEqual(value)
			end
		end)
		t.it("loads broken values as empty", function()
			local empty = fresh()
			empty.tracked = nil -- only somebody without a save gets the arrow
			for _, bad in { 5, "x", true, 0 / 0 } do
				local p = Profile.reconcile({ places = bad, mapRewards = bad, placeRewards = bad, tracked = if bad == "x" then 5 else bad, timers = bad, trail = if bad == "x" then 5 else bad, nomadVisits = bad }, 1000)
				t.expect(p).toEqual(empty)
			end
			local p = Profile.reconcile({
				places = { bogus = 1, frozen = "true", crystal = "yes", [3] = true, [""] = true, [string.rep("x", 41)] = true },
				mapRewards = { ["5"] = false, ["4"] = 1, [8] = true, [""] = true, [string.rep("1", 41)] = true },
				tracked = string.rep("x", 41),
				timers = { bogus = -5, [""] = 5, [string.rep("x", 41)] = 5, bogus2 = math.huge, vault = 0 / 0, wreck1 = "soon", wreck2 = -4, [1] = 5 },
				trail = string.rep("x", 41),
			}, 1000)
			t.expect(p).toEqual(empty)
		end)
		t.it("keeps places and map rewards of a newer version, so none is given twice", function()
			local saved = {
				places = { crystal = true, stopped_station = true, comet_field = true, [string.rep("x", 40)] = true },
				mapRewards = { ["4"] = true, ["28"] = true },
			}
			local p = Profile.reconcile(copy(saved), 1000)
			t.expect(p.places).toEqual(saved.places)
			t.expect(p.mapRewards).toEqual(saved.mapRewards)
			-- they count for nothing here
			t.expect(Explore.isDiscovered(p, "stopped_station")).toBe(false)
			t.expect({ Explore.mapCount(p) }).toEqual({ 1, 24 })
		end)
		t.it("keeps at most 64 unknown keys and every known one", function()
			local places, mapRewards = { volcanic = true, long_silence = true }, { ["12"] = true }
			for i = 1, 200 do
				places["a" .. i], mapRewards["a" .. i] = true, true
			end
			local p = Profile.reconcile({ places = places, mapRewards = mapRewards }, 1000)
			local function count(tbl)
				local n = 0
				for _ in tbl do
					n += 1
				end
				return n
			end
			t.expect(count(p.places)).toBe(66)
			t.expect(count(p.mapRewards)).toBe(65)
			t.expect(p.places.volcanic and p.places.long_silence and p.mapRewards["12"]).toBe(true)
			local again = Profile.reconcile(copy(p), 1000)
			t.expect(again.places).toEqual(p.places)
		end)
		t.it("keeps the last five well-formed Nomad visits", function()
			local long = string.rep("x", 101)
			local p = Profile.reconcile({ nomadVisits = { "a", 5, "b", "", "c", "b", long, "d", "e", "f" } }, 1000)
			t.expect(p.nomadVisits).toEqual({ "c", "b", "d", "e", "f" })
			t.expect(Profile.reconcile({ nomadVisits = { x = "a" } }, 1000).nomadVisits).toEqual({})
		end)
		t.it("cleans times in the future without giving the first search again", function()
			local p = Profile.reconcile({ timers = { wreck1 = 1e9, vault = 1001 } }, 1000)
			t.expect(p.timers).toEqual({ wreck1 = 0, vault = 1001 })
		end)
		t.it("keeps a trail and timers of a newer version", function()
			local p = Profile.reconcile({ trail = "rainbow", timers = { wreck4 = 900, comet = 1e9, vault = 5 } }, 1000)
			t.expect(p.trail).toBe("rainbow")
			t.expect(p.timers).toEqual({ wreck4 = 900, comet = 0, vault = 5 })
			t.expect(Profile.reconcile({ trail = "" }, 1000).trail).toBeNil()
			local many = { wreck1 = 1, vault = 2 }
			for i = 1, 200 do
				many["a" .. i] = i
			end
			local kept, n = Profile.reconcile({ timers = many }, 1000).timers, 0
			for key, at in kept do
				t.expect(at).toBe(many[key])
				n += 1
			end
			t.expect(n).toBe(66)
			t.expect({ kept.wreck1, kept.vault }).toEqual({ 1, 2 })
		end)
		t.it("gives back a marked wing and aura that an older server dropped", function()
			local function count(items, key, value)
				local n = 0
				for _, item in items do
					n += if item[key] == value then 1 else 0
				end
				return n
			end
			local p = Profile.reconcile({
				mapRewards = { ["12"] = true },
				placeRewards = { whisper_aura = true },
				wings = { { id = "w1", wingType = "starter", mutation = "normal", stars = 0 } },
				-- both were equipped when they were dropped
				equippedWing = "w5",
				equippedAura = "a6",
				plot = { ["1"] = "w5" },
				nextItemId = 5,
			}, 1000)
			t.expect(p.wings[2]).toEqual({ id = "w5", wingType = "pathfinder", mutation = "normal", stars = 0 })
			t.expect(p.auras).toEqual({ { id = "a6", auraType = "whisper_aura" } })
			t.expect(p.nextItemId).toBe(7)
			-- an old reference does not pick up the new item, even with the same id
			t.expect(p.equippedWing).toBe("w1")
			t.expect(p.equippedAura).toBeNil()
			t.expect(p.plot).toEqual({})
			-- no second one on the next load, and an equipped one stays equipped
			p.equippedWing, p.equippedAura = "w5", "a6"
			local again = Profile.reconcile(copy(p), 1000)
			t.expect(again).toEqual(p)

			local unmarked = Profile.reconcile({ mapRewards = { ["8"] = true } }, 1000)
			t.expect(#unmarked.wings).toBe(1)
			t.expect(unmarked.auras).toEqual({})
		end)
		t.it("gives them back into full storages, with safe ids", function()
			local wings, auras = {}, {}
			for i = 1, 120 do
				wings[i] = { id = "w" .. i, wingType = "starter", mutation = "normal", stars = 0 }
			end
			for i = 1, 30 do
				auras[i] = { id = "a" .. 200 + i, auraType = "ember_aura" }
			end
			for _, nextItemId in { 300, 2 ^ 52 } do
				local p = Profile.reconcile({
					mapRewards = { ["12"] = true },
					placeRewards = { whisper_aura = true },
					wings = copy(wings),
					auras = copy(auras),
					equippedWing = "w120",
					equippedAura = "a230",
					nextItemId = nextItemId,
				}, 1000)
				t.expect(#p.wings).toBe(121)
				t.expect(#p.auras).toBe(31)
				t.expect(p.equippedWing).toBe(p.wings[120].id)
				t.expect(p.equippedAura).toBe(p.auras[30].id)
				t.expect(p.nextItemId < 1000).toBe(true)
				local ids = {}
				for _, list in { p.wings, p.auras } do
					for _, item in list do
						t.expect(ids[item.id]).toBeNil()
						ids[item.id] = true
					end
				end
			end
		end)
		t.it("keeps the new wing and aura", function()
			local p = Profile.reconcile({
				wings = { { id = "w1", wingType = "pathfinder", mutation = "normal", stars = 0 } },
				auras = { { id = "a2", auraType = "whisper_aura" } },
				equippedAura = "a2",
			})
			t.expect(p.wings[1].wingType).toBe("pathfinder")
			t.expect(p.equippedAura).toBe("a2")
		end)
	end)
end


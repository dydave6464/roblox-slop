-- What a save holds that this version does not know (src/shared/Aside.luau, Profile.reconcile): a player who has been
-- on a newer version visits a server that still runs an older one, and loses nothing by it.
local Ascension = require("../src/shared/Ascension")
local Aside = require("../src/shared/Aside")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Recycler = require("../src/shared/Recycler")
local Rules = require("../src/shared/Rules")
local Storage = require("../src/shared/Storage")

local NOW = 1_700_000_000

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

-- Runs fn with changes in the catalogue: { { table, key, value or nil } }.
local function with(changes, fn, ...)
	local before = {}
	for i, change in changes do
		before[i] = { change[1], change[2], change[1][change[2]] }
		change[1][change[2]] = change[3]
	end
	local result = table.pack(pcall(fn, ...))
	for i = #before, 1, -1 do
		before[i][1][before[i][2]] = before[i][3]
	end
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

-- The next version: more of everything.
local NEW = {}
do
	for i = 1, 8 do
		table.insert(NEW, { Catalog.wings, "nova" .. i, Catalog.wings.fire })
	end
	table.insert(NEW, { Catalog.mutations, "prismatic", Catalog.mutations.shiny })
	table.insert(NEW, { Catalog.auras, "nova_aura", Catalog.auras.ember_aura })
	table.insert(NEW, { Catalog.minerals, "novaite", Catalog.minerals.quartz })
	table.insert(NEW, { Catalog.planets, "nova", Catalog.planets.crystal })
	table.insert(NEW, { Catalog.materials, "nova_core", Catalog.materials.golem_core })
	local best = table.clone(Catalog.pickaxes.plasma)
	best.order = 99
	table.insert(NEW, { Catalog.pickaxes, "nova", best })
	for i = 1, 2 do
		table.insert(NEW, { Catalog.backpack.levels, #Catalog.backpack.levels + i, Catalog.backpack.levels[1] })
	end
	table.insert(NEW, { Catalog.constants, "maxStars", 5 })
	table.insert(NEW, { Catalog.constants, "plotCount", 15 })
	table.insert(NEW, { Profile.passKeys, #Profile.passKeys + 1, "novaGranted" })
	table.insert(NEW, { Layout.places, "nova", Layout.places.crystal })
end
local LEVELS = #Catalog.backpack.levels
local BEST, SECOND = Catalog.pickaxeOrder[#Catalog.pickaxeOrder], Catalog.pickaxeOrder[#Catalog.pickaxeOrder - 1]

-- This version without much of what it has.
local OLD = {}
for _, id in { "pathfinder", "fortune", "ember" } do
	table.insert(OLD, { Catalog.wings, id, nil })
end
table.insert(OLD, { Catalog.auras, "whisper_aura", nil })
table.insert(OLD, { Catalog.planets, "celestial", nil })
table.insert(OLD, { Catalog.minerals, "basalt", nil })
table.insert(OLD, { Catalog.materials, "titan_ember", nil })
table.insert(OLD, { Catalog.pickaxes, BEST, nil })

-- What the next load of this profile gives, by way of the store.
local function load(saved, version)
	return with(version, Profile.reconcile, copy(Profile.toSave(saved)), NOW)
end

local function wing(id, wingType, mutation, stars)
	return { id = id, wingType = wingType, mutation = mutation or "normal", stars = stars or 0 }
end

-- Somebody who has much of the next version.
local function rich()
	return load({
		version = Profile.new().version, coins = 500, ascension = 1, places = {},
		wings = { wing("w1", "starter"), wing("w2", "nova1"), wing("w3", "fire", "prismatic", 2), wing("w4", "fire"), wing("w5", "fire", "shiny", 5), wing("w6", "nova2", "shiny") },
		waiting = { { wingType = "nova3", mutation = "normal", stars = 0 }, { wingType = "ember", mutation = "shiny", stars = 0 }, { wingType = "nova3", mutation = "normal", stars = 0 } },
		auras = { { id = "a7", auraType = "nova_aura", traded = true, owner = 5 }, { id = "a8", auraType = "frost_aura" } },
		equippedWing = "w2", equippedAura = "a7", nextItemId = 20,
		plot = { ["1"] = "w3", ["2"] = "w4", ["14"] = "w1" }, gunSlots = { ["2"] = "w5", ["3"] = "w4"},
		minerals = { quartz = 4, novaite = 7 }, energy = { crystal = 1, nova = 3 }, fragments = { nova = 2 }, materials = { nova_core = 5, golem_core = 1 },
		unlocked = { crystal = true, volcanic = true, nova = true }, pickaxe = "nova", upgrades = { backpack = LEVELS + 2, blast = 1 },
		passes = { coins2x = true, novaGranted = true }, tracked = "nova", book = { ["nova1:normal"] = true },
	}, NEW)
end

-- Every name of the next version that the game could see here.
local function seen(profile): { string }
	local out = {}
	for _, w in profile.wings do
		if not Catalog.wings[w.wingType] or not Catalog.mutations[w.mutation] or w.stars > Catalog.constants.maxStars then
			table.insert(out, w.id)
		end
	end
	for _, w in profile.waiting do
		if not Catalog.wings[w.wingType] then
			table.insert(out, w.wingType)
		end
	end
	for _, a in profile.auras do
		if not Catalog.auras[a.auraType] then
			table.insert(out, a.id)
		end
	end
	for _, pair in { { "minerals", "minerals" }, { "energy", "planets" }, { "fragments", "planets" }, { "materials", "materials" }, { "unlocked", "planets" } } do
		for id in profile[pair[1]] do
			if not Catalog[pair[2]][id] then
				table.insert(out, id)
			end
		end
	end
	for _, field in { "plot", "gunSlots" } do
		for _, id in profile[field] do
			if not Rules.findWing(profile, id) then
				table.insert(out, id)
			end
		end
	end
	if not Rules.findWing(profile, profile.equippedWing) or (profile.equippedAura and not Rules.findAura(profile, profile.equippedAura)) then
		table.insert(out, "worn")
	end
	if not Catalog.pickaxes[profile.pickaxe] or profile.upgrades.backpack > #Catalog.backpack.levels then
		table.insert(out, "tools")
	end
	return out
end

return function(t)
	t.describe("Things of a newer version", function()
		t.it("come back as they were after a visit to an older one", function()
			local first = rich()
			t.expect(first.aside).toBeNil()
			t.expect({ first.pickaxe, first.equippedWing, first.wings[5].stars, first.plot["14"] }).toEqual({ "nova", "w2", 5, "w1" })
			local here = load(first, {})
			t.expect(load(here, NEW)).toEqual(first)
			for _ = 1, 3 do
				here = load(here, {})
			end
			t.expect(load(here, NEW)).toEqual(first)
			-- and by way of a version that is older still
			t.expect(load(load(load(here, OLD), {}), NEW)).toEqual(first)
			t.expect(load(load(here, OLD), NEW)).toEqual(first)
		end)
		t.it("are not seen meanwhile, and a known wing is worn", function()
			local p = load(rich(), {})
			t.expect(seen(p)).toEqual({})
			t.expect({ #p.wings, #p.waiting, #p.auras, Rules.backpackCount(p) }).toEqual({ 2, 1, 1, 4 })
			t.expect({ p.equippedWing, p.pickaxe, p.upgrades.backpack }).toEqual({ "w1", BEST, LEVELS })
			t.expect(p.equippedAura).toBeNil()
			t.expect({ p.plot, p.gunSlots }).toEqual({ { ["2"] = "w4" }, { ["3"] = "w4" } })
			t.expect(p.passes).toEqual({ coins2x = true })
			for _, id in { "w2", "w3", "w5", "w6" } do
				t.expect({ Rules.equipWing(p, id) }).toEqual({ nil, "not_owned" } :: any)
				t.expect({ Rules.tradable(p, "wing", id) }).toEqual({ nil, "not_owned" } :: any)
				t.expect({ Storage.sell(p, id) }).toEqual({ nil, "not_owned" } :: any)
				t.expect({ Rules.placeWing(p, 3, id) }).toEqual({ nil, "not_owned" } :: any)
				t.expect(Recycler.check(p, { id })).toBeNil()
			end
		end)
		t.it("may be a weapon slot more", function()
			local p = load({ version = 1, places = {}, wings = { wing("w1", "starter"), wing("w2", "fire") }, gunSlots = { ["4"] = "w2" } }, {})
			t.expect({ p.gunSlots, load(p, {}).aside.gunSlots }).toEqual({ {}, { ["4"] = "w2" } } :: any)
			p.gunSlots["2"] = "w2"
			t.expect(load(p, {}).aside).toBeNil() -- each wing is in one slot only
		end)
		t.it("are nothing for the saves of today: there is no such field", function()
			local p = Profile.reconcile(nil, NOW)
			t.expect(p.aside).toBeNil()
			t.expect(load(p, {}).aside).toBeNil()
		end)
		t.it("are not sent to the client", function()
			local w = Fakes.new()
			w.Data.start()
			w.seed(1, Profile.toSave(rich()))
			local player = w.join(1)
			w.settle()
			t.expect(w.Data.get(player).aside ~= nil).toBe(true)
			t.expect(#w.sent > 0).toBe(true)
			for _, sent in w.sent do
				t.expect(sent.profile.aside).toBeNil()
			end
			w.leave(player)
			w.advance(10)
			t.expect(with(NEW, Profile.reconcile, copy(w.record(1).profile), NOW).equippedWing).toBe("w2")
		end)
	end)

	t.describe("After changes on the older version", function()
		t.it("the worn wing is worn again, and places taken meanwhile stay taken", function()
			local p = load(rich(), {})
			local own = Rules.addWing(p, "void", 0)
			p.plot["1"], p.gunSlots["2"] = own.id, own.id
			Rules.equipWing(p, "w4")
			p = load(p, {})
			t.expect(p.equippedWing).toBe("w4") -- until then the player's choice
			p = load(p, NEW)
			t.expect({ p.equippedWing, p.plot["1"], p.gunSlots["2"], p.plot["14"] }).toEqual({ "w2", own.id, own.id, "w1" })
			local ids = {}
			for _, w in p.wings do
				t.expect(ids[w.id]).toBeNil()
				ids[w.id] = true
			end
			t.expect(#p.wings).toBe(7)
		end)
		t.it("won wings that no longer find room among those that wait stay aside until they do", function()
			local p = load(rich(), {})
			for i = 1, 9 do
				table.insert(p.waiting, { wingType = "fire", mutation = "normal", stars = 0 })
			end
			p = load(p, NEW)
			t.expect({ #p.waiting, #p.aside.waiting }).toEqual({ 10, 2 })
			t.expect(p.waiting[1].wingType).toBe("nova3") -- the oldest is still the first
			table.clear(p.waiting)
			p = load(p, NEW)
			t.expect({ #p.waiting, p.aside }).toEqual({ 2, nil })
		end)
		t.it("a wing lent because all others are unknown goes again", function()
			local first = load({ version = 1, places = {}, wings = { wing("w3", "nova1"), wing("w4", "nova2") }, equippedWing = "w4", nextItemId = 5 }, NEW)
			local p = load(load(first, {}), {})
			t.expect(#p.wings).toBe(1)
			t.expect(p.wings[1].wingType).toBe("starter")
			t.expect(p.equippedWing).toBe(p.wings[1].id)
			p.plot = { ["1"] = p.wings[1].id }
			local again = load(p, NEW)
			t.expect({ again.wings, again.equippedWing, again.plot }).toEqual({ first.wings, "w4", {} })
			-- one that was made better is the player's
			p.wings[1].stars = 1
			t.expect(#load(p, NEW).wings).toBe(3)
		end)
		t.it("gifts that only the newer version knows are not given a second time", function()
			local first = load({ version = 1, places = {}, mapRewards = { ["12"] = true }, placeRewards = { whisper_aura = true }, recycler = { fortune = true } }, {})
			t.expect({ #first.wings, #first.auras }).toEqual({ 3, 1 })
			t.expect(load(load(first, OLD), {})).toEqual(first)
		end)
	end)

	t.describe("An unknown pickaxe", function()
		t.it("leaves the best known one in the hand, so that none is paid for again", function()
			for name, version in { [BEST] = {}, [SECOND] = OLD } :: { [string]: any } do
				local p = load(rich(), version)
				t.expect(p.pickaxe).toBe(name)
				p.coins = 1e40
				with(version, function()
					for id in Catalog.pickaxes do
						t.expect(Rules.buyPickaxe(p, id)).toBeNil()
					end
				end)
				t.expect({ p.coins, load(p, version).pickaxe, load(p, NEW).pickaxe }).toEqual({ 1e40, name, "nova" } :: any)
			end
		end)
		t.it("comes back as itself, not as the better one that an older version lent for it", function()
			-- that version: without the pickaxes in between
			local before = {}
			for id, def in Catalog.pickaxes do
				if def.model then
					table.insert(before, { Catalog.pickaxes, id, nil })
				end
			end
			for id, def in Catalog.pickaxes do
				local p = load({ version = 2, places = {}, pickaxe = id }, {})
				local there = load(p, before)
				t.expect(there.pickaxe).toBe(if def.model then "nova_hammer" else id)
				t.expect(load(there, {}).pickaxe).toBe(id)
				t.expect(load(load(there, before), {})).toEqual(p)
			end
		end)
		t.it("comes back beside Coins that were bought, which stay out of the earned ones, and the settings", function()
			local save = { version = 2, places = {}, coins = 500, earned = 20, soundMode = "musicOff", goalOff = true }
			save.pickaxe, save.aside = "nova_hammer", { ascension = 0, pickaxes = { mutant_drill = true } }
			local p = load(save, {})
			t.expect({ p.pickaxe, p.aside }).toEqual({ "mutant_drill" } :: any)
			for _ = 1, 2 do
				t.expect({ p.coins, p.earned, p.soundMode, p.goalOff }).toEqual({ 500, 20, "musicOff", true } :: any)
				p = load(p, {})
			end
			save.earned = nil -- from before it was counted
			t.expect({ load(save, {}).earned, load(save, {}).pickaxe }).toEqual({ 500, "mutant_drill" } :: any)
		end)
		t.it("goes with an ascension, and so does the one in its place", function()
			local p = load(rich(), {})
			local last = Ascension.planet()
			p.coins, p.unlocked[last], p.defeatedSince = 1e40, true, { [Catalog.planets[last].boss] = 1 }
			t.expect(Ascension.ascend(p, 2, NOW) ~= nil).toBe(true)
			t.expect({ p.pickaxe, load(p, {}).pickaxe, load(load(p, {}), NEW).pickaxe }).toEqual({ "rusty", "rusty", "rusty" })
		end)
		t.it("is none when the value is broken", function()
			for _, bad in { 5, true, {}, "", string.rep("x", 41) } :: { any } do
				t.expect(load({ version = 1, places = {}, pickaxe = bad }, {}).pickaxe).toBe("rusty")
			end
		end)
	end)

	t.describe("An ascension on the older version", function()
		local TAKEN = { "minerals", "energy", "unlocked", "upgrades", "pickaxe" }
		local function check(p)
			p = load(p, NEW)
			t.expect({ p.minerals.novaite, p.energy.nova, p.unlocked.nova }).toEqual({})
			t.expect({ p.pickaxe, p.upgrades.backpack }).toEqual({ "rusty", 0 })
			t.expect({ p.fragments.nova, p.materials.nova_core, #p.wings, #p.auras, p.equippedWing, p.passes.novaGranted }).toEqual({ 2, 5, 6, 2, "w2", true } :: any)
			t.expect(p.aside).toBeNil()
		end
		t.it("takes of what is aside what it takes of all else, and leaves the wings", function()
			for _, field in TAKEN do
				t.expect(Ascension.fields[field]).toBe("taken")
			end
			local p = load(rich(), {})
			local last = Ascension.planet()
			p.coins, p.unlocked[last], p.defeatedSince = 1e40, true, { [Catalog.planets[last].boss] = 1 }
			t.expect(Ascension.ascend(p, 2, NOW) ~= nil).toBe(true)
			check(p)
			check(load(p, {}))
		end)
		t.it("also where the server knows nothing of it and only keeps the field", function()
			local p = copy(load(rich(), {}))
			local fresh = Profile.new()
			for _, field in TAKEN do
				p[field] = fresh[field]
			end
			p.ascension += 1
			check(p)
		end)
	end)

	t.describe("In any order", function()
		t.it("nothing is doubled or lost by loading, trading, selling, recycling and ascending", function()
			for seed = 1, 60 do
				local random = seed * 7919
				local function roll(n: number): number
					random = (random * 48271) % 2147483647
					return random % n + 1
				end
				-- two players with four of the eight new wings each; where each one must be, and what else they own
				local players, home, stock = {}, {}, {}
				for k = 1, 2 do
					local wings = { wing("w1", "starter") }
					for i = 1, 4 do
						local name = "nova" .. (k - 1) * 4 + i
						table.insert(wings, wing("w" .. i + 1, name))
						home[name] = k
					end
					for i = 1, 4 do
						table.insert(wings, wing("w" .. i + 5, "shard"))
					end
					stock[k] = { novaite = roll(50), nova_core = roll(9), done = 0 }
					players[k] = load({
						version = 1, places = {}, wings = wings, nextItemId = 10, minerals = { novaite = stock[k].novaite }, materials = { nova_core = stock[k].nova_core },
						equippedWing = "w" .. roll(5), plot = { ["3"] = "w" .. 1 + roll(4) },
					}, NEW)
				end
				local version = NEW
				local function free(p): string?
					for _ = 1, 6 do
						local one = p.wings[roll(#p.wings)]
						if Rules.tradable(p, "wing", one.id) then
							return one.id
						end
					end
					return nil
				end
				for _ = 1, 40 do
					local k, what = roll(2), roll(9)
					local p = players[k]
					if what <= 3 then -- everybody to another server
						version = ({ NEW, {}, OLD })[roll(3)]
						for i, each in players do
							players[i] = load(each, version)
						end
					else
						with(version, function()
							if what == 4 then
								local a, b = free(players[1]), free(players[2])
								local offerA, offerB = if a then { { kind = "wing", id = a } } else {}, if b then { { kind = "wing", id = b } } else {}
								local names = { a and Rules.findWing(players[1], a).wingType or "", b and Rules.findWing(players[2], b).wingType or "" }
								if Rules.swapTrade(players[1], players[2], offerA, offerB, 11, 12) then
									for i, name in names do
										home[name] = if home[name] then 3 - i else nil
									end
								end
							elseif what == 5 then
								local id = free(p)
								local own = id and Rules.findWing(p, id)
								if own and not home[own.wingType] then
									Storage.sell(p, id)
								end
							elseif what == 6 then
								Recycler.put(p, Recycler.spare(p))
							elseif what == 7 then
								Rules.equipWing(p, p.wings[roll(#p.wings)].id)
								Rules.placeWing(p, roll(6), p.wings[roll(#p.wings)].id)
							elseif what == 8 then
								Storage.win(p, "shard", 0)
							elseif version ~= OLD then
								local last = Ascension.planet()
								p.coins, p.unlocked[last], p.defeatedSince = 1e40, true, { [Catalog.planets[last].boss] = 1 }
								t.expect(Ascension.ascend(p, p.ascension + 1, NOW) ~= nil).toBe(true)
								stock[k].novaite = nil
							end
						end)
					end
					with(version, function()
						for _, each in players do
							t.expect(seen(each)).toEqual({})
						end
					end)
				end
				local where = {}
				for i, p in players do
					p = load(p, NEW)
					t.expect(p.aside).toBeNil()
					t.expect({ p.minerals.novaite, p.materials.nova_core }).toEqual({ stock[i].novaite, stock[i].nova_core })
					local ids = {}
					for _, w in p.wings do
						t.expect(ids[w.id]).toBeNil()
						ids[w.id] = true
						if home[w.wingType] then
							t.expect(where[w.wingType]).toBeNil()
							where[w.wingType] = i
						end
					end
				end
				t.expect(where).toEqual(home)
			end
		end)
	end)

	t.describe("A damaged save", function()
		local function size(v): number
			if type(v) ~= "table" then
				return if type(v) == "string" then #v + 2 else 8
			end
			local n = 2
			for k, x in v do
				n += size(k) + size(x)
			end
			return n
		end
		t.it("loses what is merely broken", function()
			local long = string.rep("x", 41)
			local p = load({
				version = 1, places = {},
				minerals = { novaite = 0 / 0, b = "5", c = -1, d = math.huge, [long] = 5, [3] = 5, [""] = 1 },
				unlocked = { nova = 1 }, passes = { nova = "yes" }, pickaxe = 0 / 0, upgrades = { backpack = 1e9, blast = 0 / 0 },
				wings = { wing("w1", "starter"), wing("w2", long), wing("w3", 5), 7, { id = "w4", wingType = "nova1", mutation = 0 / 0, stars = 0 / 0 } },
				auras = { { id = "a9" }, { id = "a10", auraType = 0 / 0 } }, tracked = long,
			}, {})
			t.expect(p.aside).toEqual({ ascension = 0, wings = { { at = 2, item = { id = "w4", wingType = "nova1" } } } })
			p = load(p, NEW)
			t.expect(p.wings[2]).toEqual({ id = "w4", wingType = "nova1", mutation = "normal", stars = 0 })
			t.expect({ p.upgrades.backpack, p.pickaxe }).toEqual({ LEVELS, "rusty" } :: any)
		end)
		t.it("may have anything in place of the field", function()
			local good = load(Profile.reconcile(nil, NOW), {})
			for _, bad in { 5, "x", true, {}, { 1, 2 }, { wings = 5, minerals = "x", plot = true, ascension = 0 } } :: { any } do
				local p = copy(good)
				p.aside = bad
				t.expect(load(p, {})).toEqual(good)
			end
			for _, bad in { 0 / 0, "x", {}, -1, true } :: { any } do
				local p = copy(good)
				p.aside = { ascension = 0, equippedWing = bad, equippedAura = bad, standIn = bad, plot = { ["1"] = bad }, gunSlots = { ["2"] = bad }, minerals = { quartz = bad }, upgrades = { backpack = bad }, wings = { bad, { at = bad }, { at = bad, item = bad } }, auras = { { item = { auraType = 5, id = bad } } } }
				t.expect(load(p, NEW)).toEqual(good)
			end
		end)
		t.it("cannot grow without end, and stays the same with each load", function()
			local wings, auras, waiting, ids = { wing("w1", "starter") }, {}, {}, {}
			for i = 1, 3000 do
				wings[i + 1] = { id = "w" .. i + 1, wingType = "x" .. i, mutation = "normal", stars = 0, note = string.rep("y", 60) }
				auras[i] = { id = "a" .. i, auraType = "x" .. i }
				waiting[i] = { wingType = "x" .. i }
				ids["x" .. i] = 1
			end
			local huge = {}
			for i = 1, 1000 do
				huge["k" .. i] = { i }
			end
			wings[2] = { id = "w2", wingType = "x", more = huge } -- no wing is as large as this
			local flags = {}
			for id in ids do
				flags[id] = true
			end
			local p = load({ version = 1, places = {}, wings = wings, auras = auras, waiting = waiting, minerals = ids, energy = ids, fragments = ids, materials = ids, unlocked = flags, passes = flags, plot = ids, pickaxe = "x1" }, {})
			t.expect({ #p.wings, #p.aside.wings, #p.aside.auras, #p.aside.waiting }).toEqual({ 1, Aside.LISTS.wings, Aside.LISTS.auras, Aside.LISTS.waiting })
			t.expect(p.aside.wings[1].item.wingType).toBe("x2")
			t.expect(size(p.aside) < 150_000).toBe(true)
			local again = load(p, {})
			t.expect(again).toEqual(p)
			t.expect(Bonus.lasting(again).live).toBeNil()
		end)
	end)
end

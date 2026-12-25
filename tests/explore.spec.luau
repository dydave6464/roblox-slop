local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local reserved = require("./helpers/reserved")

local PLACES = { "crystal", "volcanic", "frozen", "toxic", "celestial", "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence" }
local SPOTS = { "crystal_cave", "crystal_lab", "crystal_deposit", "volcanic_cave", "volcanic_lab", "volcanic_deposit", "frozen_cave", "frozen_lab", "frozen_deposit", "toxic_cave", "toxic_lab", "toxic_deposit", "celestial_cave", "celestial_lab", "celestial_deposit" }

local function flat(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

local function findAll(profile, amount)
	local left = amount
	for _, id in PLACES do
		if left > 0 and Explore.discover(profile, id) then
			left -= 1
		end
	end
	for _, id in SPOTS do
		if left > 0 then
			profile.discovered[id] = true
			left -= 1
		end
	end
end

local function wingCount(profile, wingType)
	local n = 0
	for _, w in profile.wings do
		if w.wingType == wingType then
			n += 1
		end
	end
	return n
end

return function(t)
	t.describe("Explore discovery and portals", function()
		t.it("discovers a place once", function()
			local p = Profile.new()
			t.expect(Explore.isDiscovered(p, "hollow_moon")).toBe(false)
			t.expect(Explore.discover(p, "hollow_moon")).toBe(true)
			t.expect(Explore.discover(p, "hollow_moon")).toBe(false)
			t.expect(Explore.isDiscovered(p, "hollow_moon")).toBe(true)
		end)
		t.it("refuses places that are not there", function()
			local p = Profile.new()
			for _, id in { "stopped_station", "rifts_edge", "station", "bogus", "" } do
				t.expect(Explore.discover(p, id)).toBe(false)
			end
			t.expect(Explore.discover(p, nil)).toBe(false)
			t.expect(p.places).toEqual({})
		end)
		t.it("counts a planet as discovered when one of its hidden spots was found", function()
			local p = Profile.new()
			p.discovered.volcanic_lab = true
			t.expect(Explore.isDiscovered(p, "volcanic")).toBe(true)
			t.expect(Explore.isDiscovered(p, "crystal")).toBe(false)
			t.expect(Explore.discover(p, "volcanic")).toBe(false)
		end)
		t.it("counts a planet as reached 200 studs off its edge, a priced one outside its barrier", function()
			local c, v = Layout.places.crystal.center, Layout.places.volcanic.center
			local edge = Layout.places.crystal.radius
			t.expect(Explore.reachedPlanet({ x = c.x - edge - 199, y = c.y, z = c.z })).toBe("crystal")
			t.expect(Explore.reachedPlanet({ x = c.x - edge - 201, y = c.y, z = c.z })).toBeNil()
			t.expect(Explore.reachedPlanet({ x = v.x, y = v.y, z = v.z + Layout.places.volcanic.radius + 229 })).toBe("volcanic")
			t.expect(Explore.reachedPlanet({ x = v.x, y = v.y + Layout.places.volcanic.radius + 231, z = v.z })).toBeNil()
			local nan = 0 / 0
			t.expect(Explore.reachedPlanet({ x = nan, y = nan, z = nan })).toBeNil()
		end)
		t.it("never reaches a planet that is only reserved", function()
			for _, id in { "stopped_station", "rifts_edge" } do
				t.expect(Explore.reachedPlanet(Layout.places[id].center)).toBeNil()
				t.expect(Explore.discover(Profile.new(), id)).toBe(false)
			end
		end)
		t.it("says the way and the price at a closed portal", function()
			local p = Profile.new()
			t.expect(Explore.portalRefusal(p, "crystal")).toBe("Fly there first: Crystal Planet, 1 min east")
			t.expect(Explore.portalRefusal(p, "volcanic")).toBe("Volcanic Planet: 11B Coins to unlock")
			reserved("celestial", function()
				t.expect(Explore.portalRefusal(p, "celestial")).toBe("Celestial Planet: coming soon")
			end)
			t.expect(Explore.portalRefusal(p, "celestial")).toBe("Celestial Planet: 110Sp Coins to unlock")
			t.expect(Explore.portalRefusal(p, "bogus")).toBe("Coming soon")
			p.unlocked.volcanic = true
			t.expect(Explore.portalRefusal(p, "volcanic")).toBe("Fly there first: Volcanic Planet, 3 min south-west")
			Explore.discover(p, "crystal")
			t.expect(Explore.portalRefusal(p, "crystal")).toBeNil()
			t.expect(Explore.wayTo("frozen")).toBe("3 min 30 s north-west")
			t.expect(Explore.wayTo("toxic")).toBe("4 min north")
			t.expect(Explore.portalSign("volcanic", "locked")).toBe("11B Coins")
			t.expect(Explore.portalSign("volcanic", "locked", true)).toBe("11B Coins")
			t.expect(Explore.portalSign("volcanic", "locked", false)).toBe("11B Coins\nthen fly 3 min south-west") -- two lines of a sign
			t.expect(Explore.portalSign("volcanic", "unknown")).toBe("Fly there first: 3 min south-west")
		end)
		t.it("tells an old player which of their portals are shut, and the way", function()
			local p = Profile.reconcile({ version = 1, unlocked = { crystal = true, volcanic = true } }, 1000)
			local text = Explore.portalNews(p)
			t.expect(string.find(text, "Crystal Planet: 1 min east\nVolcanic Planet: 3 min south-west", 1, true) ~= nil).toBe(true)
			Explore.discover(p, "crystal")
			text = Explore.portalNews(p)
			t.expect(string.find(text, "Crystal", 1, true)).toBeNil()
			t.expect(string.find(text, "Volcanic Planet: 3 min south-west", 1, true) ~= nil).toBe(true)
			Explore.discover(p, "volcanic")
			t.expect(Explore.portalNews(p)).toBeNil()
		end)
		t.it("opens a portal only for a visited and unlocked planet", function()
			local p = Profile.new()
			t.expect(Explore.portalState(p, "crystal")).toBe("unknown")
			t.expect(Explore.portalState(p, "volcanic")).toBe("locked")
			t.expect(Explore.portalState(p, "stopped_station")).toBe("soon")
			t.expect(Explore.portalState(p, "bogus")).toBe("soon")
			Explore.discover(p, "crystal")
			t.expect(Explore.portalState(p, "crystal")).toBe("open")
			Explore.discover(p, "volcanic")
			t.expect(Explore.portalState(p, "volcanic")).toBe("locked")
			p.unlocked.volcanic = true
			t.expect(Explore.portalState(p, "volcanic")).toBe("open")
			p.places.volcanic = nil
			t.expect(Explore.portalState(p, "volcanic")).toBe("unknown")
		end)
		t.it("unlocks from the map only after arriving", function()
			local p = Profile.new()
			p.coins = Catalog.planets.volcanic.unlockCost + 1e9
			t.expect({ Explore.unlockFromMap(p, "volcanic") }).toEqual({ false, "not_discovered" })
			t.expect(p.coins).toBe(Catalog.planets.volcanic.unlockCost + 1e9)
			Explore.discover(p, "volcanic")
			t.expect(Explore.unlockFromMap(p, "volcanic")).toBe(true)
			t.expect(p.coins).toBe(1e9)
			t.expect(p.unlocked.volcanic).toBe(true)
			t.expect({ Explore.unlockFromMap(p, "volcanic") }).toEqual({ false, "already" })
			t.expect({ Explore.unlockFromMap(p, "stopped_station") }).toEqual({ false, "unknown" })
			local poor = Profile.new()
			Explore.discover(poor, "volcanic")
			t.expect({ Explore.unlockFromMap(poor, "volcanic") }).toEqual({ false, "not_enough" })
		end)
	end)

	t.describe("Explore star map", function()
		t.it("has 24 entries", function()
			local entries = Explore.mapEntries(Profile.new())
			t.expect(#entries).toBe(24)
			local kinds, ids = { planet = 0, spot = 0, hidden = 0 }, {}
			for _, e in entries do
				kinds[e.kind] += 1
				ids[e.id] = true
				t.expect(e.found).toBe(false)
				t.expect(#e.name > 0).toBe(true)
				if e.kind ~= "hidden" then
					t.expect(Catalog.planets[e.planetId]).toBeTruthy()
				else
					t.expect(e.planetId).toBeNil()
				end
			end
			t.expect(kinds).toEqual({ planet = 5, spot = 15, hidden = 4 })
			for _, id in SPOTS do
				t.expect(ids[id]).toBe(true)
			end
		end)
		t.it("counts what was found", function()
			local p = Profile.new()
			t.expect({ Explore.mapCount(p) }).toEqual({ 0, 24 })
			Explore.discover(p, "crystal")
			p.discovered.crystal_cave = true
			Explore.discover(p, "long_silence")
			t.expect({ Explore.mapCount(p) }).toEqual({ 3, 24 })
		end)
		t.it("pays Coins at 4, once", function()
			local p = Profile.new()
			findAll(p, 3)
			t.expect({ Explore.claimMapReward(p, 4) }).toEqual({ nil, "not_yet" })
			t.expect(p.mapRewards).toEqual({})
			findAll(p, 4)
			local pay = math.floor(30 * Economy.activePerMinute(p))
			local reward = Explore.claimMapReward(p, 4)
			t.expect(reward).toEqual({ coins = pay }) -- 30 minutes of mining
			t.expect(p.coins).toBe(pay)
			t.expect({ Explore.claimMapReward(p, 4) }).toEqual({ nil, "claimed" })
			t.expect(p.coins).toBe(pay)

			local rich = Profile.new()
			findAll(rich, 4)
			rich.unlocked.volcanic = true
			local more = math.floor(30 * Economy.activePerMinute(rich))
			t.expect(more > pay).toBe(true)
			t.expect(Explore.claimMapReward(rich, 4)).toEqual({ coins = more })
			t.expect(rich.coins).toBe(more)

			local doubled = Profile.new()
			findAll(doubled, 4)
			doubled.passes.coins2x = true
			t.expect(Explore.claimMapReward(doubled, 4)).toEqual({ coins = math.floor(30 * Economy.activePerMinute(doubled)) })
		end)
		t.it("gives the Stardust trail at 8, once", function()
			local p = Profile.new()
			findAll(p, 8)
			t.expect(Explore.claimMapReward(p, 8)).toEqual({ trail = "stardust" })
			t.expect(p.trail).toBe("stardust")
			t.expect({ Explore.claimMapReward(p, 8) }).toEqual({ nil, "claimed" })
		end)
		t.it("gives one Pathfinder Wing at 12, also when the storage is full", function()
			local p = Profile.new()
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "starter", 0)
			end
			findAll(p, 12)
			local before = #p.wings
			local reward = Explore.claimMapReward(p, 12)
			t.expect(reward.wing.wingType).toBe("pathfinder")
			t.expect(reward.wing.mutation).toBe("normal")
			t.expect(#p.wings).toBe(before + 1)
			t.expect({ Explore.claimMapReward(p, 12) }).toEqual({ nil, "claimed" })
			t.expect(wingCount(p, "pathfinder")).toBe(1)
		end)
		t.it("gives the Aurora trail at 16, once, and keeps the Stardust trail", function()
			local p = Profile.new()
			findAll(p, 15)
			Explore.claimMapReward(p, 8)
			t.expect({ Explore.claimMapReward(p, 16) }).toEqual({ nil, "not_yet" })
			findAll(p, 16)
			t.expect(Explore.claimMapReward(p, 16)).toEqual({ trail = "aurora" })
			t.expect(p.trail).toBe("aurora")
			t.expect(p.trails).toEqual({ stardust = true, aurora = true })
			t.expect({ Explore.claimMapReward(p, 16) }).toEqual({ nil, "claimed" })
			-- a server from before the list of owned trails drops it; the mark brings it back
			p.trails = nil
			t.expect(Profile.reconcile(p, 1000).trails).toEqual({ stardust = true, aurora = true })
		end)
		t.it("gives the Spore trail at 20, once", function()
			local p = Profile.new()
			findAll(p, 19)
			t.expect({ Explore.claimMapReward(p, 20) }).toEqual({ nil, "not_yet" })
			findAll(p, 20)
			t.expect(Explore.claimMapReward(p, 20)).toEqual({ trail = "spores" })
			t.expect(p.trail).toBe("spores")
			t.expect({ Explore.claimMapReward(p, 20) }).toEqual({ nil, "claimed" })
			p.trails = nil
			t.expect(Profile.reconcile(p, 1000).trails).toEqual({ spores = true })
		end)
		t.it("gives the Starfall trail at 24, once", function()
			local p = Profile.new()
			findAll(p, 23)
			t.expect({ Explore.claimMapReward(p, 24) }).toEqual({ nil, "not_yet" })
			findAll(p, 24)
			t.expect(Explore.claimMapReward(p, 24)).toEqual({ trail = "starfall" })
			t.expect(p.trail).toBe("starfall")
			t.expect({ Explore.claimMapReward(p, 24) }).toEqual({ nil, "claimed" })
			p.trails = nil
			t.expect(Profile.reconcile(p, 1000).trails).toEqual({ starfall = true })
		end)
		t.it("refuses other steps", function()
			local p = Profile.new()
			findAll(p, 24)
			for _, step in { 0, 5, 28, 0 / 0, math.huge } do
				t.expect({ Explore.claimMapReward(p, step) }).toEqual({ nil, "bad_step" })
			end
			t.expect({ Explore.claimMapReward(p, "4") }).toEqual({ nil, "bad_step" })
			t.expect({ Explore.claimMapReward(p, nil) }).toEqual({ nil, "bad_step" })
		end)
	end)

	t.describe("Explore Whisper Aura", function()
		local function whispers(p)
			local n = 0
			for _, a in p.auras do
				n += if a.auraType == "whisper_aura" then 1 else 0
			end
			return n
		end
		t.it("comes once per profile", function()
			local p = Profile.new()
			t.expect(Explore.claimWhisperAura(p)).toBe(true)
			t.expect(p.auras).toEqual({ { id = "a2", auraType = "whisper_aura" } })
			t.expect(p.nextItemId).toBe(3)
			t.expect(Rules.equipAura(p, "a2")).toBe(true)
			local before = Profile.reconcile(p, 1000)
			t.expect(Explore.claimWhisperAura(before)).toBe(false)
			t.expect(whispers(before)).toBe(1)
			-- lost all the same: loading gives it back, a second claim does not
			before.auras = {}
			t.expect(Explore.claimWhisperAura(before)).toBe(false)
			local loaded = Profile.reconcile(before, 1000)
			t.expect(whispers(loaded)).toBe(1)
			t.expect(Explore.claimWhisperAura(loaded)).toBe(false)
			t.expect(whispers(loaded)).toBe(1)
		end)
		t.it("comes also when the aura storage is full", function()
			local p = Profile.new()
			while Rules.addAura(p, "ember_aura") do
			end
			local full = #p.auras
			t.expect(full).toBe(Catalog.constants.auraLimit)
			t.expect(Explore.claimWhisperAura(p)).toBe(true)
			t.expect(#p.auras).toBe(full + 1)
			local loaded = Profile.reconcile(p, 1000)
			t.expect(#loaded.auras).toBe(full + 1)
			t.expect(whispers(loaded)).toBe(1)
			t.expect(Explore.claimWhisperAura(loaded)).toBe(false)
		end)
	end)

	t.describe("Explore finds", function()
		t.it("follows the highest unlocked planet", function()
			local p = Profile.new()
			t.expect(Explore.highestPlanet(p)).toBe("crystal")
			-- 2 minutes of mining: a good part of the first pickaxe, but not all of it
			local now = 1_700_000_000
			local first = Explore.openDriftChest(p, now)
			t.expect(first).toBe(math.floor(2 * Economy.activePerMinute(p)))
			t.expect(first < Catalog.pickaxes.iron.price).toBe(true)
			p.unlocked.volcanic = true
			t.expect(Explore.highestPlanet(p)).toBe("volcanic")
			local volcanic = Explore.openDriftChest(p, now)
			t.expect(volcanic).toBe(math.floor(2 * Economy.activePerMinute(p)))
			t.expect(volcanic > first).toBe(true)
			p.passes.coins2x = true
			t.expect(Explore.openDriftChest(p, now) / volcanic).toBeCloseTo(2, 1e-3)
		end)
		t.it("pays the bonus for the first five Drift Chests of a day", function()
			local DAY = 86400
			local now = 20_000 * DAY + 100
			local p = Profile.new()
			local minute = Economy.activePerMinute(p)
			local function open(at)
				local coins, bonus = Explore.openDriftChest(p, at)
				return { coins, bonus }
			end
			local full, small = math.floor(2 * minute), math.floor(0.2 * minute)
			for nth = 1, 3 do
				t.expect(open(now)).toEqual({ full, nth })
			end
			-- also on another server, and after an ascension, which does not touch the count
			p = Profile.reconcile(Profile.toSave(p), now)
			t.expect(open(now)).toEqual({ full, 4 })
			t.expect(open(now)).toEqual({ full, 5 })
			for _ = 1, 3 do
				t.expect(open(now)).toEqual({ small })
			end
			t.expect(open(20_001 * DAY - 1)).toEqual({ small })
			t.expect(open(20_001 * DAY)).toEqual({ full, 1 })
			-- a clock that runs back is not a new day
			t.expect(open(now)).toEqual({ full, 2 })
			t.expect(p.drift).toEqual({ day = 20_001, count = 2 })
			t.expect(p.coins).toBe(7 * full + 4 * small)
			t.expect(p.earned).toBe(p.coins)
		end)
		t.it("repairs a broken count of Drift Chests", function()
			local now = 1_700_000_000
			local today = now // 86400
			local function load(drift)
				return Profile.reconcile({ drift = drift }, now).drift
			end
			t.expect(load(nil)).toEqual({ day = 0, count = 0 })
			t.expect(load("x")).toEqual({ day = 0, count = 0 })
			t.expect(load({ day = today, count = 0 / 0 })).toEqual({ day = today, count = 0 })
			t.expect(load({ day = today + 1, count = 5 })).toEqual({ day = today + 1, count = 5 }) -- a clock ahead
			t.expect(load({ day = today + 99, count = 5 })).toEqual({ day = today, count = 5 })
		end)
		t.it("points at the nearest undiscovered place", function()
			local p = Profile.new()
			local here = Layout.station.spawn
			t.expect(Explore.nearestUnknown(p, here)).toBe("hollow_moon")
			Explore.discover(p, "hollow_moon")
			t.expect(Explore.nearestUnknown(p, here)).toBe("crystal")
			t.expect(Explore.nearestUnknown(p, Layout.places.volcanic.center)).toBe("volcanic")
			findAll(p, 24)
			t.expect(Explore.nearestUnknown(p, here)).toBeNil()
			t.expect(Explore.nearestUnknown(Profile.new(), { x = 0 / 0, y = 0, z = 0 })).toBeNil()
		end)
	end)

	t.describe("Explore timers", function()
		t.it("is ready until started, then after the wait", function()
			local p = Profile.new()
			t.expect(Explore.timerReady(p, "vault", 1000, 1800)).toBe(true)
			Explore.startTimer(p, "vault", 1000)
			t.expect(Explore.timerReady(p, "vault", 2799, 1800)).toBe(false)
			t.expect(Explore.timerReady(p, "vault", 2800, 1800)).toBe(true)
		end)
		t.it("does not lock forever when the clock jumps back", function()
			local p = Profile.new()
			Explore.startTimer(p, "vault", 1e9)
			t.expect(Explore.timerReady(p, "vault", 1000, 1800)).toBe(true)
			-- a second or two between servers is not a jump
			t.expect(Explore.timerReady(p, "vault", 1e9 - 2, 1800)).toBe(false)
		end)
		t.it("keeps only known timers and finite times", function()
			local p = Profile.new()
			Explore.startTimer(p, "bogus", 1000)
			Explore.startTimer(p, "vault", 0 / 0)
			Explore.startTimer(p, "wreck1", math.huge)
			t.expect(p.timers).toEqual({})
			t.expect(Explore.timerReady(p, "vault", 0 / 0, 1800)).toBe(false)
		end)
		t.it("gives a fragment on a wreck's first search, then 10% every 600 s", function()
			local p = Profile.new()
			t.expect(Explore.searchWreck(p, 1, 1000, 0.99)).toBe("fragment")
			t.expect(p.fragments.crystal).toBe(1)
			t.expect(Explore.searchWreck(p, 1, 1599, 0)).toBe("wait")
			t.expect(Explore.searchWreck(p, 1, 1600, 0.1)).toBe("nothing")
			t.expect(Explore.searchWreck(p, 1, 1700, 0)).toBe("wait")
			t.expect(Explore.searchWreck(p, 1, 2200, 0.0999)).toBe("fragment")
			t.expect(p.fragments.crystal).toBe(2)
			p.unlocked.volcanic = true
			t.expect(Explore.searchWreck(p, 2, 2200, 0.99)).toBe("fragment")
			t.expect(p.fragments.volcanic).toBe(1)
		end)
		t.it("ignores a wreck that does not exist", function()
			local p = Profile.new()
			for _, wreck in { 0, 4, 1.5, 0 / 0 } do
				t.expect(Explore.searchWreck(p, wreck, 1000, 0)).toBe("wait")
			end
			t.expect(Explore.searchWreck(p, "1", 1000, 0)).toBe("wait")
			t.expect(Explore.searchWreck(p, 1, 0 / 0, 0)).toBe("wait")
			t.expect(p.timers).toEqual({})
			t.expect(p.fragments).toEqual({})
		end)
		t.it("opens the vault once every 1800 s", function()
			local p = Profile.new()
			local pay = math.floor(15 * Economy.activePerMinute(p))
			local reward = Explore.openVault(p, 1000)
			t.expect(reward.material).toBe("golem_core")
			t.expect(reward.coins).toBe(pay) -- 15 minutes of mining
			t.expect(p.coins).toBe(pay)
			t.expect(p.materials.golem_core).toBe(1)
			t.expect({ Explore.openVault(p, 2799) }).toEqual({ nil, "wait" })
			t.expect(p.materials.golem_core).toBe(1)
			t.expect(Explore.openVault(p, 2800)).toBeTruthy()
			p.unlocked.volcanic = true
			t.expect(p.coins).toBe(2 * pay)
			local volcanic = math.floor(15 * Economy.activePerMinute(p))
			t.expect(volcanic > pay).toBe(true)
			t.expect(Explore.openVault(p, 9000)).toEqual({ coins = volcanic, material = "titan_ember" })
			t.expect(p.coins).toBe(volcanic + 2 * pay)
			p.passes.coins2x = true
			t.expect(Explore.openVault(p, 20000).coins).toBe(math.floor(15 * Economy.activePerMinute(p)))
		end)
	end)

	t.describe("Explore Nomad", function()
		local function offerOfKind(kind, currency)
			for seed = 1, 500 do
				local offer = Explore.nomadStock(seed)
				if offer.kind == kind and (currency == nil or offer.currency == currency) then
					return offer
				end
			end
			error("no offer of kind " .. kind)
		end
		t.it("offers one item for Coins or Aura points, never Robux", function()
			for seed = 1, 500 do
				local offer = Explore.nomadStock(seed)
				t.expect(Explore.nomadStock(seed)).toEqual(offer)
				t.expect(offer.price > 0 and offer.price < math.huge).toBe(true)
				t.expect(offer.currency == "coins" or offer.currency == "aura").toBe(true)
				t.expect(#offer.id > 0 and #offer.name > 0).toBe(true)
				if offer.kind == "wing" then
					local source = Catalog.wings[offer.wingType].source
					t.expect(source == "shop" or source == "boss").toBe(true)
				elseif offer.kind == "material" then
					t.expect(Catalog.materials[offer.materialId]).toBeTruthy()
				else
					t.expect(offer.kind).toBe("fragment")
					t.expect(Catalog.planets[offer.planetId]).toBeTruthy()
				end
			end
			t.expect(Explore.nomadStock(0 / 0).price > 0).toBe(true)
		end)
		t.it("shows all sixteen goods in 150 visits in a row, each about as often", function()
			for _, first in { 0, 1000, 500000 } do
				local seen, kinds = {}, 0
				for seed = first, first + 149 do
					local id = Explore.nomadStock(seed).id
					kinds += if seen[id] then 0 else 1
					seen[id] = true
				end
				t.expect(kinds).toBe(16)
			end
			local counts = {}
			for seed = 0, 15999 do
				local id = Explore.nomadStock(seed).id
				counts[id] = (counts[id] or 0) + 1
			end
			for _, n in counts do
				t.expect(math.abs(n - 1000) < 150).toBe(true)
			end
		end)
		-- Everything the Nomad sells: price, purse, and what one purchase adds.
		local PRICES = {
			crystal_fragment = { 10e6, "coins", "fragments", "crystal" },
			volcanic_fragment = { 50e9, "coins", "fragments", "volcanic" },
			golem_core = { 300, "aura", "materials", "golem_core" },
			titan_ember = { 900, "aura", "materials", "titan_ember" },
			crystal_wings = { 150e6, "coins", "wings", "crystal_wings" },
			fire = { 800, "aura", "wings", "fire" },
			inferno = { 500e9, "coins", "wings", "inferno" },
			frozen_fragment = { 30e15, "coins", "fragments", "frozen" },
			frozen_heart = { 1800, "aura", "materials", "frozen_heart" },
			frozen = { 300e15, "coins", "wings", "frozen" },
			toxic_fragment = { 2e21, "coins", "fragments", "toxic" },
			hydra_fang = { 2700, "aura", "materials", "hydra_fang" },
			venom = { 20e21, "coins", "wings", "venom" },
			celestial_fragment = { 60e24, "coins", "fragments", "celestial" },
			wardens_light = { 3600, "aura", "materials", "wardens_light" },
			starlight = { 600e24, "coins", "wings", "starlight" },
		}
		t.it("sells exactly the goods of the price list, one of each, at its price", function()
			local offers, n = {}, 0
			for seed = 0, 200 do
				local offer = Explore.nomadStock(seed)
				n += if offers[offer.id] then 0 else 1
				offers[offer.id] = offer
			end
			t.expect(n).toBe(16)
			for id, want in PRICES do
				local price, currency, bag, what = table.unpack(want)
				local offer = offers[id]
				t.expect({ offer.price, offer.currency }).toEqual({ price, currency })
				local purse = if currency == "coins" then "coins" else "auraPoints"

				local short = Profile.new()
				short[purse] = price * 0.999 -- one less is the same number above 2^53
				t.expect({ Explore.nomadBuy(short, offer, "v", 0) }).toEqual({ false, "not_enough" })

				local p = Profile.new()
				p[purse] = price
				t.expect(Explore.nomadBuy(p, offer, "v", 0)).toBe(true)
				local expected = Profile.new()
				expected.nomadVisits = { "v" }
				if bag == "wings" then
					expected.wings[2] = { id = "w2", wingType = what, mutation = "shiny", stars = 0, bought = true }
					expected.nextItemId = 3
				else
					expected[bag][what] = 1
				end
				t.expect(p).toEqual(expected)
			end
		end)
		t.it("remembers the last five visits, so going back to a server sells nothing more", function()
			local offer = offerOfKind("material")
			local p = Profile.new()
			p.coins, p.auraPoints = 1e30, 1e6
			for i = 1, 5 do
				t.expect(Explore.nomadBuy(p, offer, "v" .. i, 0)).toBe(true)
			end
			local points = p.auraPoints
			for i = 1, 5 do
				t.expect({ Explore.nomadBuy(p, offer, "v" .. i, 0) }).toEqual({ false, "already" })
			end
			t.expect(p.auraPoints).toBe(points)
			t.expect(Explore.nomadBuy(p, offer, "v6", 0)).toBe(true)
			t.expect(p.nomadVisits).toEqual({ "v2", "v3", "v4", "v5", "v6" })
			-- an id that would not survive saving is refused
			t.expect({ Explore.nomadBuy(p, offer, string.rep("x", 101), 0) }).toEqual({ false, "unknown" })
		end)
		for _, kind in { "fragment", "material", "wing" } do
			t.it(`sells a {kind} once per visit`, function()
				local offer = offerOfKind(kind)
				local p = Profile.new()
				t.expect({ Explore.nomadBuy(p, offer, "v1", 0.5) }).toEqual({ false, "not_enough" })
				t.expect(p).toEqual(Profile.new())
				p.coins, p.auraPoints = 1e30, 1e6
				local coins, points = p.coins, p.auraPoints
				t.expect(Explore.nomadBuy(p, offer, "v1", 0.5)).toBe(true)
				if offer.currency == "coins" then
					t.expect(p.coins).toBe(coins - offer.price)
					t.expect(p.auraPoints).toBe(points)
				else
					t.expect(p.auraPoints).toBe(points - offer.price)
					t.expect(p.coins).toBe(coins)
				end
				if kind == "wing" then
					t.expect(p.wings[2].wingType).toBe(offer.wingType)
					t.expect(p.wings[2].mutation ~= "normal").toBe(true)
				elseif kind == "material" then
					t.expect(p.materials[offer.materialId]).toBe(1)
				else
					t.expect(p.fragments[offer.planetId]).toBe(1)
				end
				t.expect({ Explore.nomadBuy(p, offer, "v1", 0.5) }).toEqual({ false, "already" })
				t.expect(Explore.nomadBuy(p, offer, "v2", 0.5)).toBe(true)
			end)
		end
		t.it("always mutates the wing", function()
			local offer = offerOfKind("wing")
			local seen = {}
			for _, roll in { 0, 0.6, 0.85, 0.98, 0.999999 } do
				local p = Profile.new()
				p.coins, p.auraPoints = 1e30, 1e6
				Explore.nomadBuy(p, offer, "v", roll)
				seen[p.wings[2].mutation] = true
			end
			t.expect(seen.normal).toBeNil()
			t.expect(seen.shiny and seen.corrupted).toBe(true)
		end)
		t.it("trusts only its own price list", function()
			local offer = table.clone(offerOfKind("material"))
			local p = Profile.new()
			p.coins, p.auraPoints = 1e30, 1e6
			offer.price = -1e9
			t.expect(Explore.nomadBuy(p, offer, "v", 0.5)).toBe(true)
			t.expect(p.auraPoints <= 1e6 and p.coins <= 1e30).toBe(true)
			t.expect({ Explore.nomadBuy(p, { id = "bogus", price = 0 }, "w", 0.5) }).toEqual({ false, "unknown" })
			t.expect({ Explore.nomadBuy(p, nil, "w", 0.5) }).toEqual({ false, "unknown" })
			t.expect({ Explore.nomadBuy(p, offer, "", 0.5) }).toEqual({ false, "unknown" })
		end)
		t.it("does not sell a wing into a full storage", function()
			local offer = offerOfKind("wing")
			local p = Profile.new()
			p.coins, p.auraPoints = 1e30, 1e6
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "starter", 0)
			end
			t.expect({ Explore.nomadBuy(p, offer, "v", 0.5) }).toEqual({ false, "inventory_full" })
			t.expect(p.coins).toBe(1e30)
			t.expect(p.auraPoints).toBe(1e6)
			t.expect(p.nomadVisits).toEqual({})
		end)
	end)

	t.describe("Explore events", function()
		for _, seed in { 0, 1, 12345, 987654321 } do
			t.it(`runs one at a time for 24 hours (seed {seed})`, function()
				local clock, last = 0, 0
				local starts = { meteor = {}, nomad = {} }
				while true do
					local event = Explore.nextEvent(clock, seed)
					if event.startsAt > 86400 then
						break
					end
					t.expect(event.startsAt >= last).toBe(true)
					t.expect(event.endsAt - event.startsAt).toBe(if event.kind == "meteor" then 180 else 300)
					-- the same event while it runs
					t.expect(Explore.nextEvent((event.startsAt + event.endsAt) / 2, seed)).toEqual(event)
					table.insert(starts[event.kind], event.startsAt)
					if event.kind == "meteor" then
						t.expect(Layout.planets[event.planetId]).toBeTruthy()
					else
						t.expect(flat(event.pos, Layout.station.center) <= 90 * 60).toBe(true)
						t.expect(flat(event.pos, Layout.station.center) >= 600).toBe(true)
						t.expect(event.pos.y >= 350 and event.pos.y <= 1100).toBe(true)
						for _, place in Layout.places do
							t.expect(flat(event.pos, place.center) >= place.radius + 300).toBe(true)
						end
					end
					last, clock = event.endsAt, event.endsAt
				end
				for kind, every in { meteor = 1200, nomad = 1800 } do
					local list = starts[kind]
					t.expect(math.abs(#list - 86400 / every) <= 1).toBe(true)
					for i = 2, #list do
						t.expect(math.abs(list[i] - list[i - 1] - every) <= 90).toBe(true)
					end
				end
			end)
		end
		t.it("keeps the Nomad within reach when distances shrink", function()
			local function farthest(scale)
				local before = Layout.SPACE_SCALE
				Layout.SPACE_SCALE = scale
				local ok, result = pcall(function()
					local far, clock = 0, 0
					while clock < 86400 * 5 do
						local event = Explore.nextEvent(clock, 7)
						if event.kind == "nomad" then
							far = math.max(far, flat(event.pos, Layout.station.center))
						end
						clock = event.endsAt
					end
					return far
				end)
				Layout.SPACE_SCALE = before
				assert(ok, result)
				return result
			end
			for _, scale in { 0.5, 1, 2 } do
				local far = farthest(scale)
				t.expect(far <= 5400 * scale and far > 5400 * scale * 0.9).toBe(true)
			end
		end)
		t.it("survives a broken clock", function()
			for _, clock in { math.huge, 1e20 } do
				t.expect(Explore.nextEvent(clock, 1)).toEqual(Explore.nextEvent(0, 1))
			end
			t.expect(Explore.nextEvent(0 / 0, 1)).toEqual(Explore.nextEvent(0, 1))
			t.expect(Explore.nextEvent(-50, 1)).toEqual(Explore.nextEvent(0, 1))
		end)
	end)

	t.describe("Explore rewards stay out of everything else", function()
		t.it("never rolls, sells, drops or crafts the Whisper Aura or the Pathfinder Wings", function()
			for i = 0, 999 do
				for j = 0, 9 do
					t.expect(Rules.rollAura(i / 1000 * 0.0523, j / 10) ~= "whisper_aura").toBe(true)
				end
			end
			for seed = 0, 200 do
				local p = Profile.new()
				local got = Rules.openChest(p, "crystal_cave", "crystal", 1000, 0, seed / 201)
				t.expect(got.aura.auraType ~= "whisper_aura").toBe(true)
			end
			t.expect(Catalog.auras.whisper_aura.price).toBeNil()
			t.expect(Catalog.wings.pathfinder.price).toBeNil()
			for _, boss in Catalog.bosses do
				for _, drop in boss.drops do
					t.expect(drop.wing ~= "pathfinder").toBe(true)
				end
			end
			for _, planet in Catalog.planets do
				t.expect(planet.ancientWing ~= "pathfinder").toBe(true)
			end
			for base, evo in Catalog.evolutions do
				t.expect(base ~= "pathfinder" and evo.to ~= "pathfinder").toBe(true)
			end
		end)
		t.it("cannot be traded", function()
			local p = Profile.new()
			local wing = Rules.addWing(p, "pathfinder", 0.999)
			t.expect(wing.mutation).toBe("normal")
			local aura = Rules.addAura(p, "whisper_aura")
			t.expect({ Rules.tradable(p, "wing", wing.id) }).toEqual({ nil, "exclusive" })
			t.expect({ Rules.tradable(p, "aura", aura.id) }).toEqual({ nil, "auras_stay" })
			Catalog.constants.aurasTradeable = true
			local ok, reason = Rules.tradable(p, "aura", aura.id)
			Catalog.constants.aurasTradeable = false
			t.expect({ ok, reason }).toEqual({ nil, "exclusive" })
		end)
	end)
end

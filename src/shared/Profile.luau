-- Player profile shape and repair. Pure data, no Roblox services.
local Aside = require("./Aside")
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local CrewRules = require("./CrewRules")
local Days = require("./Days")
local GatherPaid = require("./GatherPaid")
local Layout = require("./Layout")
local Purchases = require("./Purchases")
local Spins = require("./Spins")
local WingLimit = require("./WingLimit")

local Profile = {}

function Profile.new()
	return {
		version = 2, -- goes up when what is saved gets another meaning, see NOW_LEVEL
		coins = 0,
		auraPoints = 0,
		minerals = {},
		energy = {},
		fragments = {},
		materials = {},
		wings = { { id = "w1", wingType = "starter", mutation = "normal", stars = 0 } },
		waiting = {}, -- won wings without an id that found no room, the oldest first (Storage)
		nextItemId = 2,
		equippedWing = "w1",
		auras = {},
		equippedAura = nil,
		pickaxe = "rusty",
		upgrades = { backpack = 0, blast = 0 },
		unlocked = { crystal = true },
		reached = 1, -- the order of the highest planet ever unlocked (WingLimit); an ascension keeps it
		discovered = {},
		places = {},
		regions = {}, -- the found ones round the heartlands of the planets, by RegionRules
		mapRewards = {},
		placeRewards = {}, -- gifts a place gives once, by name
		tracked = "crystal", -- a map id or nil: a new player is led to the first planet
		-- trail ("stardust") is absent until set; portalNews (true) only until an old player was told;
		-- gunsTold (true) once the line of the first fight was shown; debugged (true) once Debug changed the
		-- profile: it stays off the leaderboards; aside: what only a newer version knows (Aside)
		timers = {},
		nomadVisits = {},
		chests = {},
		drift = { day = 0, count = 0 }, -- Drift Chests with the daily bonus, on that day (Days.day)
		plot = {},
		gunSlots = {}, -- wing ids chosen for the weapon slots "2" and "3"
		leftAt = 0,
		leftRate = 0,
		receipts = {},
		purchases = { open = {}, bought = {} }, -- Coin packs without a receipt yet, see Purchases
		passes = {},
		pile = { coins = 0, at = 0 }, -- Coins lying on the plot, and when they were last settled; at 0: never
		firstFlight = {}, -- by step: true when done, or a number while it is counted
		daily = { day = 0, step = 0 }, -- the day (Days.day) of the last claim, and the step taken then (1 to 7)
		-- by quest id, of that day and week; pay: the Coins of a finished one; wingFrom: absent until the
		-- week's three are done, then the planet of their wing
		quests = { day = 0, week = 0, progress = {}, claimed = {}, pay = {} },
		book = {}, -- the collection, by Bonus.bookKey; loading a profile without one fills it from the wings
		bookSteps = {}, -- gifts taken, by the number of entries
		earned = 0, -- Coins ever gained
		defeated = {}, -- how often, by guardian
		defeatedSince = {}, -- the same since the last ascension
		ascension = 0,
		codes = {}, -- used ones
		spins = 0, -- for the Star Recycler, from events (Spins)
		crew = { paid = 0, off = false }, -- the day whose crew job was paid; whether to take no invitations (CrewRules)
		crewNote = 0, -- what mining beside crewmates adds to the next sale, before multipliers (Rules.noteCrew)
		-- the Star Recycler: Stardust in it, spins out of Stardust on that day (Days.day), spins since the start or the
		-- Fortune Wings; fortune (true) once they were won
		recycler = { dust = 0, day = 0, used = 0, dry = 0 },
		gathered = {}, -- the events of the Star Arena that have paid (GatherPaid)
		trails = {}, -- owned ones, by name; `trail` is the one shown
		locks = {}, -- by mineral: true, false or "auto" (Rules.lockOf)
		uiSize = 1, -- how large the player wants the interface (Profile.cleanUiSize)
		soundMode = "all", -- what they want to hear (Profile.cleanSoundMode)
		goalOff = false, -- the player does not want to see the next goal (NextGoal)
		live = {}, -- bonuses of here and now (Bonus.live); never saved and never loaded
	}
end

-- What goes into the store.
function Profile.toSave(profile)
	return Bonus.lasting(profile)
end

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

-- Fill keys missing from `target` using `defaults`, recursing into plain
-- tables that exist in both with the same kind of value.
local function fill(target, defaults)
	for k, d in defaults do
		local cur = target[k]
		if cur == nil or type(cur) ~= type(d) then
			target[k] = deepCopy(d)
		elseif type(d) == "table" and next(d) ~= nil then
			fill(cur, d)
		end
	end
end

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- 0.9 to 1.15 in steps of 0.01, or nil for what is no number.
function Profile.cleanUiSize(n): number?
	return if isFinite(n) then math.round(math.clamp(n, 0.9, 1.15) * 100) / 100 else nil
end

-- "all", "musicOff" or "allOff", or nil for anything else.
function Profile.cleanSoundMode(mode): string?
	return if mode == "all" or mode == "musicOff" or mode == "allOff" then mode else nil
end

local function cleanAmount(n)
	if isFinite(n) and n > 0 then
		return n
	end
	return 0
end

local function cleanCount(n)
	return math.floor(cleanAmount(n))
end

-- A count of something unknown, or nil for what is none.
local function countOf(n)
	return if isFinite(n) and n >= 0 then math.floor(n) else nil
end

-- Keep only entries whose key is a known id and whose count is a whole number >= 0. `back`: counts that were put
-- aside. The second answer: those to put aside.
local function cleanCounts(tbl, known, back)
	for k, v in back do
		if countOf(v) then
			tbl[k] = cleanCount(tbl[k]) + countOf(v)
		end
	end
	local out = {}
	for k, v in tbl do
		if type(k) == "string" and known[k] ~= nil then
			out[k] = cleanCount(v)
		end
	end
	return out, Aside.unknown(tbl, function(k)
		return known[k] ~= nil
	end, countOf)
end

local function clampLevel(n, maxLevel)
	if not isFinite(n) then
		return 0
	end
	return math.clamp(math.floor(n), 0, maxLevel)
end

-- Keep string keys with finite number values.
local function cleanReceipts(tbl)
	local out = {}
	for k, v in tbl do
		if type(k) == "string" and isFinite(v) then
			out[k] = v
		end
	end
	return out
end

local PASS_KEYS = { "coins2x", "backpack", "storage", "meditation2x", "cubes", "nebula", "nebulaGranted" }
Profile.passKeys = PASS_KEYS

-- `back` and the second answer as in cleanCounts: a newer version's mark that a thing was given must not be lost.
local function cleanPasses(tbl, back)
	for key, v in back do
		if tbl[key] == nil then
			tbl[key] = v
		end
	end
	local out = {}
	for _, key in PASS_KEYS do
		if type(tbl[key]) == "boolean" then
			out[key] = tbl[key]
		end
	end
	return out, Aside.unknown(tbl, function(key)
		return table.find(PASS_KEYS, key) ~= nil
	end, function(v)
		return if type(v) == "boolean" then v else nil
	end)
end

-- The pickaxe to use, and the unknown ones: the best known one of the saved one and those put aside. While one is
-- unknown it is the best of this version: they are sold in their order only, so that one is paid for, and with a
-- lesser one the player would buy them all again for nothing. So when one that was put aside is known here, the saved one
-- is only what an older version lent for it, which has nothing better to sell: it does not count.
local function cleanPickaxe(saved, back)
	local owned, lent = table.clone(back), false
	for id in back do
		lent = lent or Catalog.pickaxes[id] ~= nil
	end
	if type(saved) == "string" and not lent then
		owned[saved] = true
	end
	local unknown = Aside.unknown(owned, function(id)
		return Catalog.pickaxes[id] ~= nil
	end, function()
		return true
	end)
	local best = "rusty"
	for id, def in Catalog.pickaxes do
		if (unknown or owned[id]) and def.order > Catalog.pickaxes[best].order then
			best = id
		end
	end
	return best, unknown
end

-- Levels above the highest of this version are put aside, up to this number: what is above is broken.
local LEVELS_AHEAD = 100

-- Before version 2 there were no levels in between: which level of today each of those was.
local NOW_LEVEL = { backpack = { 1, 2, 3, 4, 6, 9, 12 }, blast = { 1, 3, 5, 7, 10 } }

-- saved: the version that wrote them, or nil
local function countAnew(upgrades, saved)
	if isFinite(saved) and saved >= 2 then
		return
	end
	for kind, now in NOW_LEVEL do
		local level = cleanCount(upgrades[kind])
		upgrades[kind] = if level > #now then now[#now] + level - #now else now[level] or 0
	end
end

local function cleanUpgrades(upgrades, back)
	local ahead = {}
	for kind, most in { backpack = #Catalog.backpack.levels, blast = #Catalog.blast.levels } do
		local level = upgrades[kind]
		if isFinite(back[kind]) and not (level > back[kind]) then
			level = back[kind]
		end
		upgrades[kind] = clampLevel(level, most)
		if isFinite(level) and math.floor(level) > most and level <= LEVELS_AHEAD then
			ahead[kind] = math.floor(level)
		end
	end
	return if next(ahead) ~= nil then ahead else nil
end

local WAITING_KEPT = 10 -- as Storage.WAITING, which needs the rules

-- Came from a trade, and the user id of its first owner, see Rules. Without an id (an older trade) it stays marked.
local function cleanMark(item)
	item.traded = if item.traded == true then true else nil
	local owner = item.owner
	item.owner = if item.traded and isFinite(owner) and owner == math.floor(owner) then owner else nil
end

local STARS_AHEAD = 20 -- a wing may have so many in a newer version; more are broken

local function knownWing(w): boolean
	return Catalog.wings[w.wingType] ~= nil
		and (not Aside.isName(w.mutation) or Catalog.mutations[w.mutation] ~= nil)
		and not (isFinite(w.stars) and w.stars > Catalog.constants.maxStars and w.stars <= STARS_AHEAD)
end

local function knownAura(a): boolean
	return Catalog.auras[a.auraType] ~= nil
end

-- All that may be a wing or an aura, also of a type (under `key`), a mutation or stars that this version does not
-- know: those are taken out later (Aside.split). The rest is broken.
local function cleanItems(list, key: string, known: (any) -> boolean)
	local kept = {}
	for _, item in list do
		if type(item) == "table" then
			if not known(item) then
				item = if Aside.isName(item[key]) then Aside.item(item) else nil
			elseif key == "wingType" then
				if Catalog.mutations[item.mutation] == nil then
					item.mutation = "normal"
				end
				item.stars = clampLevel(item.stars, Catalog.constants.maxStars)
			end
			if item then
				cleanMark(item)
				table.insert(kept, item)
			end
		end
	end
	return kept
end

local KNOWN_SLOTS = 3 -- the weapon slots are "2" and "3"
local MOST_CUBES, MOST_SLOTS = 100, 9 -- also in a newer version

-- Keep cubes "1" to MOST_CUBES whose value is an owned wing id, one cube per
-- wing (the lowest cube wins). A whole-number key converts to its string.
local function cleanPlot(tbl, wingIds)
	local byCube = {}
	for k, id in tbl do
		local n
		if type(k) == "string" then
			n = tonumber(k)
			if n ~= nil and tostring(n) ~= k then
				n = nil
			end
		elseif type(k) == "number" then
			n = k
		end
		if n ~= nil and n == math.floor(n) and n >= 1 and n <= MOST_CUBES then
			-- a string key beats a number key for the same cube
			if byCube[n] == nil or type(k) == "string" then
				byCube[n] = id
			end
		end
	end
	local out, used = {}, {}
	for n = 1, MOST_CUBES do
		local id = byCube[n]
		if type(id) == "string" and wingIds[id] and not used[id] then
			out[tostring(n)] = id
			used[id] = true
		end
	end
	return out
end

-- Keep slots "2" to MOST_SLOTS whose value is an owned wing id, each wing once (the lowest slot wins).
local function cleanGunSlots(tbl, wingIds)
	local out, used = {}, {}
	for n = 2, MOST_SLOTS do
		local id = tbl[tostring(n)]
		if type(id) == "string" and wingIds[id] and not used[id] then
			out[tostring(n)] = id
			used[id] = true
		end
	end
	return out
end

-- Puts the places back that are still free; what the player has put there since stays.
local function returnPlaces(tbl, back)
	for place, id in back do
		if tbl[place] == nil then
			tbl[place] = id
		end
	end
end

-- The places up to number `most` with a wing of `ids`, and the others.
local function splitPlaces(tbl, ids, most: number)
	local out, others = {}, {}
	for place, id in tbl do
		(if ids[id] and tonumber(place) <= most then out else others)[place] = id
	end
	return out, if next(others) ~= nil then others else nil
end

-- A place of this game, not a reserved one.
local function knownPlace(id)
	return type(id) == "string" and Layout.places[id] ~= nil and not Layout.places[id].soon
end

-- What the arrow leads to, and what it would lead to in a newer version.
local function cleanTracked(id)
	if knownPlace(id) or table.find(Layout.spotIds, id) then
		return id, nil
	end
	return nil, if Aside.isName(id) then id else nil
end

local UNKNOWN_KEYS = Aside.IDS
-- these may hold many keys: the book of a newer version, and codes, which only the server knows
local MANY_KEYS = 1000

local shortName = Aside.isName

-- The entries whose value is `good`. A key this version does not know may come from a newer one:
-- dropping it would allow a second claim later, so up to `most` (UNKNOWN_KEYS) short ones stay.
local function cleanKeyed(tbl, known, good, most: number?)
	local out, unknown = {}, {}
	for k, v in tbl do
		if good(v) then
			if known(k) then
				out[k] = v
			elseif shortName(k) then
				table.insert(unknown, k)
			end
		end
	end
	table.sort(unknown)
	for i = 1, math.min(#unknown, most or UNKNOWN_KEYS) do
		out[unknown[i]] = tbl[unknown[i]]
	end
	return out
end

local function cleanFlags(tbl, known, most: number?)
	return cleanKeyed(tbl, known, function(v)
		return v == true
	end, most)
end

-- The latest Nomad visits, newest last, each once.
local function cleanVisits(tbl)
	local out = {}
	for i = #tbl, 1, -1 do
		local id = tbl[i]
		local ok = type(id) == "string" and id ~= "" and #id <= Catalog.nomadVisitIdLength
		if ok and not table.find(out, id) and #out < Catalog.nomadVisitsKept then
			table.insert(out, 1, id)
		end
	end
	return out
end

local MAP_STEPS = { ["4"] = true, ["8"] = true, ["12"] = true, ["16"] = true, ["20"] = true, ["24"] = true }

local function cleanExploration(p, now)
	p.places = cleanFlags(p.places, knownPlace)
	p.regions = cleanFlags(p.regions, shortName) -- one of a newer version stays
	p.mapRewards = cleanFlags(p.mapRewards, function(k)
		return MAP_STEPS[k] == true
	end)
	p.placeRewards = cleanFlags(p.placeRewards, function(k)
		return k == "whisper_aura"
	end)
	-- a trail of a newer version stays; what draws trails skips those it does not know
	if not shortName(p.trail) then
		p.trail = nil
	end
	p.nomadVisits = cleanVisits(p.nomadVisits)
	p.timers = cleanKeyed(p.timers, function(k)
		return Catalog.timerKeys[k] == true
	end, function(at)
		return isFinite(at) and at >= 0
	end)
	for key, at in p.timers do
		-- A time ahead of the clock is dropped to 0, long ago: nothing stays locked, and
		-- a wreck that was searched does not count as new again.
		if at > now + Catalog.clockSlack then
			p.timers[key] = 0
		end
	end
end

local function noneKnown()
	return false
end

-- Counts by names that only other modules know.
local function cleanTally(tbl, whole: boolean)
	local out = cleanKeyed(tbl, noneKnown, function(v)
		return isFinite(v) and v >= 0
	end)
	if whole then
		for k, v in out do
			out[k] = math.floor(v)
		end
	end
	return out
end

-- Daily rewards, quests, plot income, book and ascension; the wings are clean already.
local function cleanGrowth(p, now, hadBook: boolean)
	p.pile.coins = cleanAmount(p.pile.coins)
	p.pile.at = math.min(cleanAmount(p.pile.at), now) -- a time ahead of the clock starts again
	p.firstFlight = cleanKeyed(p.firstFlight, noneKnown, function(v)
		return v == true or (isFinite(v) and v >= 0)
	end)
	-- One day or week ahead is another server's clock around midnight and must not allow a second
	-- claim; further ahead is broken and would lock the player out.
	local today, week = Days.day(now), Days.week(now)
	local function period(n, current)
		n = cleanCount(n)
		return if n > current + 1 then current else n
	end
	p.daily.day = period(p.daily.day, today)
	p.daily.step = clampLevel(p.daily.step, 7)
	p.quests.day = period(p.quests.day, today)
	p.drift.day = period(p.drift.day, today)
	p.drift.count = cleanCount(p.drift.count)
	p.crew = CrewRules.clean(p.crew, today)
	p.recycler.dust = cleanCount(p.recycler.dust)
	p.recycler.day = period(p.recycler.day, today)
	p.recycler.used = cleanCount(p.recycler.used)
	p.recycler.dry = cleanCount(p.recycler.dry)
	p.recycler.fortune = if p.recycler.fortune == true then true else nil
	for _, wing in p.wings do
		wing.bought = if wing.bought == true then true else nil
	end
	WingLimit.grow(p)
	p.quests.week = period(p.quests.week, week)
	p.quests.progress = cleanTally(p.quests.progress, false)
	p.quests.claimed = cleanFlags(p.quests.claimed, noneKnown)
	p.quests.pay = cleanTally(p.quests.pay, true)
	local from = p.quests.wingFrom
	if type(from) ~= "string" or from == "" or #from > 30 then -- with "o_wing:" a key of `progress`
		p.quests.wingFrom = nil
	end
	p.book = cleanFlags(p.book, noneKnown, MANY_KEYS)
	if not hadBook then
		for _, wing in p.wings do
			p.book[Bonus.bookKey(wing.wingType, wing.mutation)] = true
		end
	end
	p.bookSteps = cleanFlags(p.bookSteps, noneKnown)
	p.defeated = cleanTally(p.defeated, true)
	p.defeatedSince = cleanTally(p.defeatedSince, true)
	p.codes = cleanFlags(p.codes, noneKnown, MANY_KEYS)
	p.trails = cleanFlags(p.trails, noneKnown)
	if p.trail then
		p.trails[p.trail] = true
	end
	if p.mapRewards["8"] then
		p.trails.stardust = true
	end
	if p.mapRewards["16"] then
		p.trails.aurora = true
	end
	if p.mapRewards["20"] then
		p.trails.spores = true
	end
	if p.mapRewards["24"] then
		p.trails.starfall = true
	end
	p.live = {}
end

-- Counters and numeric id suffixes stay at or below this, where doubles are exact.
local ID_CAP = 2 ^ 52

-- Numeric suffix of ids shaped like prefix .. digits; nil for other ids.
local function suffixOf(id)
	local digits = string.match(id, "^[wa](%d+)$")
	if digits == nil then
		return nil
	end
	return tonumber(digits) or math.huge
end

-- Valid ids are strings whose numeric suffix (if any) is within the cap.
local function idOk(id)
	if type(id) ~= "string" then
		return false
	end
	local n = suffixOf(id)
	return n == nil or n <= ID_CAP
end

local function maxSuffix(id)
	if idOk(id) then
		return suffixOf(id) or 0
	end
	return 0
end

-- Give every item a unique string id; items with a missing or repeated id get a fresh one.
local function repairIds(items, prefix, state)
	local seen = {}
	local kept = {}
	for _, item in items do
		if idOk(item.id) and not seen[item.id] then
			seen[item.id] = true
			kept[item.id] = true
		else
			local id
			repeat
				id = prefix .. state.next
				state.next += 1
			until not seen[id]
			item.id = id
			seen[id] = true
		end
	end
	return kept
end

-- Past this counter value, ids issued later could leave the safe range, so the
-- items are renumbered from 2 upward. `wings` and `auras`: more ids of theirs to renumber, by any name.
local ID_HEADROOM = ID_CAP - 1e6

local function renumber(p, wings, auras)
	local map = {}
	local n = 2
	for _, w in p.wings do
		local new = "w" .. n
		n += 1
		map[w.id] = new
		w.id = new
	end
	local auraMap = {}
	for _, a in p.auras do
		local new = "a" .. n
		n += 1
		auraMap[a.id] = new
		a.id = new
	end
	p.nextItemId = n
	-- the ids were already checked to be owned ones, so the maps have them
	for name, id in wings do
		wings[name] = map[id]
	end
	for name, id in auras do
		auras[name] = auraMap[id]
	end
	for _, field in { "plot", "gunSlots" } do
		local new = {}
		for slot, id in p[field] do
			if map[id] ~= nil then
				new[slot] = map[id]
			end
		end
		p[field] = new
	end
end

local function hasItem(items, key, value)
	for _, item in items do
		if item[key] == value then
			return true
		end
	end
	return false
end

local function idsOf(items)
	local ids = {}
	for _, item in items do
		ids[item.id] = true
	end
	return ids
end

-- Of `worn` = { before, since } the first one that is in `ids`, and the one that waits for a newer version.
local function wear(worn, ids)
	local now = if ids[worn.before] then worn.before elseif ids[worn.since] then worn.since else nil
	if worn.before ~= nil then
		return now, if now == worn.before then nil else worn.before
	end
	return now, if now == nil then worn.since else nil
end

-- A server from before these three existed drops them on load, but the mark stays. Neither can be
-- sold or traded, so a marked one that is missing was lost that way. Full storages do not matter,
-- as when they were first given.
local function restoreGifts(p)
	if p.mapRewards["12"] and Catalog.wings.pathfinder and not hasItem(p.wings, "wingType", "pathfinder") then
		table.insert(p.wings, { id = "w" .. p.nextItemId, wingType = "pathfinder", mutation = "normal", stars = 0 })
		p.nextItemId += 1
	end
	if p.recycler.fortune == true and Catalog.wings.fortune and not hasItem(p.wings, "wingType", "fortune") then
		table.insert(p.wings, { id = "w" .. p.nextItemId, wingType = "fortune", mutation = "normal", stars = 0 })
		p.nextItemId += 1
	end
	if p.placeRewards.whisper_aura and Catalog.auras.whisper_aura and not hasItem(p.auras, "auraType", "whisper_aura") then
		table.insert(p.auras, { id = "a" .. p.nextItemId, auraType = "whisper_aura" })
		p.nextItemId += 1
	end
end

function Profile.reconcile(data, now: number?)
	local p = if type(data) == "table" then data else {}
	local defaults = Profile.new()
	if next(p) ~= nil then
		defaults.tracked = nil -- a saved player without one has none, or has stopped it
	end
	-- A save from before the space update has no places. An older server does not know portalNews; it
	-- keeps the field as it is, like every top level key it does not know.
	p.portalNews = if p.portalNews == true or (p.version ~= nil and p.places == nil) then true else nil
	p.gunsTold = if p.gunsTold == true then true else nil
	p.debugged = if p.debugged == true then true else nil
	local hadWings = type(p.wings) == "table"
	-- wings are handled separately below
	local savedWings = if hadWings then p.wings else nil
	p.wings = nil
	local savedEquipped = p.equippedWing
	p.equippedWing = nil
	local was = if type(p.aside) == "table" then p.aside else {} -- what was put aside, see Aside
	p.aside = nil
	local hadBook = type(p.book) == "table"
	if not isFinite(p.earned) or p.earned < 0 then -- from before it was counted; else it may be less than the Coins,
		p.earned = cleanAmount(p.coins) -- those of a pack are not earned
	end
	local savedVersion = p.version
	fill(p, defaults)

	p.uiSize = Profile.cleanUiSize(p.uiSize) or 1
	p.soundMode = Profile.cleanSoundMode(p.soundMode) or "all"
	p.coins = cleanAmount(p.coins)
	p.auraPoints = cleanAmount(p.auraPoints)
	p.ascension = cleanCount(p.ascension)
	-- what is put aside this time; what was so before goes back into the profile first
	local aside: any = {}
	local function back(key: string)
		return if type(was[key]) == "table" then was[key] else {}
	end
	-- the kinds that an ascension takes (Ascension.fields): after one, also on a server that knew nothing of `aside`,
	-- they are gone like those that were in sight
	local function backInLife(key: string)
		return if was.ascension == p.ascension then back(key) else {}
	end
	p.minerals, aside.minerals = cleanCounts(p.minerals, Catalog.minerals, backInLife("minerals"))
	p.locks = cleanKeyed(p.locks, function(id)
		return Catalog.minerals[id] ~= nil
	end, function(v)
		return type(v) == "boolean" or v == "auto"
	end)
	p.energy, aside.energy = cleanCounts(p.energy, Catalog.planets, backInLife("energy"))
	p.fragments, aside.fragments = cleanCounts(p.fragments, Catalog.planets, back("fragments"))
	p.materials, aside.materials = cleanCounts(p.materials, Catalog.materials, back("materials"))
	p.pickaxe, aside.pickaxes = cleanPickaxe(p.pickaxe, backInLife("pickaxes"))
	countAnew(p.upgrades, savedVersion)
	p.version = math.max(cleanCount(savedVersion), defaults.version)
	aside.upgrades = cleanUpgrades(p.upgrades, backInLife("upgrades"))
	local unlocked = { crystal = true }
	for id, v in backInLife("unlocked") do
		p.unlocked[id] = p.unlocked[id] or v
	end
	for id, v in p.unlocked do
		if type(id) == "string" and Catalog.planets[id] ~= nil and v then
			unlocked[id] = true
		end
	end
	aside.unlocked = Aside.unknown(p.unlocked, function(id)
		return Catalog.planets[id] ~= nil
	end, function(v)
		return if v == true then true else nil
	end)
	p.unlocked = unlocked
	p.reached = WingLimit.reached(p) -- a save from before it was kept: from the planets it has
	p.receipts = cleanReceipts(p.receipts)
	p.spins = Spins.clean(p.spins)
	p.crewNote = cleanAmount(p.crewNote)
	p.gathered = GatherPaid.clean(p.gathered)
	p.purchases = Purchases.clean(p.purchases)
	p.tracked, aside.tracked = cleanTracked(p.tracked or was.tracked)
	cleanExploration(p, now or os.time())
	p.passes, aside.passes = cleanPasses(p.passes, back("passes"))
	p.leftAt = cleanAmount(p.leftAt)
	p.leftRate = cleanAmount(p.leftRate)
	for spot, last in p.chests do
		if type(spot) ~= "string" then
			p.chests[spot] = nil
		elseif not isFinite(last) or last < 0 then
			p.chests[spot] = 0
		else
			p.chests[spot] = math.min(last, now or os.time()) -- one ahead of the clock would hold the chest shut
		end
	end

	-- until the end the lists hold everything, also what this version does not know: so ids, places and all that is
	-- repaired are the same whatever version loads the save
	local returned
	p.wings, returned = Aside.merge(savedWings or defaults.wings, back("wings"), knownWing)
	p.wings = cleanItems(p.wings, "wingType", knownWing)
	p.waiting = cleanItems(Aside.merge(p.waiting, back("waiting"), knownWing), "wingType", knownWing)
	p.auras = cleanItems(Aside.merge(p.auras, back("auras"), knownAura), "auraType", knownAura)
	local free = WAITING_KEPT
	p.waiting, aside.waiting = Aside.split(p.waiting, function(w)
		free -= if knownWing(w) then 1 else 0
		return knownWing(w) and free >= 0 -- one that finds no room now waits there for the next load
	end, Aside.LISTS.waiting)
	for i, w in p.waiting do
		p.waiting[i] = { wingType = w.wingType, mutation = w.mutation, stars = w.stars }
	end

	-- the first wing, lent while no other was known: it goes when one comes back, if nothing was made of it
	local lent, anyKnown = nil, false
	for i, w in p.wings do
		if w.id ~= nil and w.id == was.standIn and w.wingType == "starter" and w.mutation == "normal" and w.stars == 0 then
			lent = i
		end
		anyKnown = anyKnown or knownWing(w)
	end
	if lent and returned then
		table.remove(p.wings, lent)
	end
	local standIn = if lent and not returned then p.wings[lent] else nil
	if not anyKnown then
		local first = { wingType = "starter", mutation = "normal", stars = 0 }
		standIn = if #p.wings > 0 then first else nil
		table.insert(p.wings, first)
	end

	-- nextItemId must be above every existing numeric id suffix.
	local highest = 1
	for _, w in p.wings do
		highest = math.max(highest, maxSuffix(w.id))
	end
	for _, a in p.auras do
		highest = math.max(highest, maxSuffix(a.id))
	end
	local nextId = 2
	if isFinite(p.nextItemId) and p.nextItemId == math.floor(p.nextItemId) and p.nextItemId <= ID_CAP then
		nextId = math.max(nextId, p.nextItemId)
	end
	local state = { next = math.max(nextId, highest + 1) }

	-- Only ids the items already had count as references; an id handed out by
	-- repairIds must not be adopted by a stale reference.
	local keptWings = repairIds(p.wings, "w", state)
	local keptAuras = repairIds(p.auras, "a", state)
	p.nextItemId = state.next

	-- Ids are final here; check references before renumbering maps them. `before`: what was worn before a version that
	-- did not know it, and is worn again now; `since`: what the player has chosen instead.
	local function owned(kept, id)
		return if type(id) == "string" and kept[id] then id else nil
	end
	local wornWing = { before = owned(keptWings, was.equippedWing), since = owned(keptWings, savedEquipped) }
	local wornAura = { before = owned(keptAuras, was.equippedAura), since = owned(keptAuras, p.equippedAura) }
	p.equippedAura = nil
	returnPlaces(p.plot, back("plot"))
	returnPlaces(p.gunSlots, back("gunSlots"))
	p.plot = cleanPlot(p.plot, keptWings)
	p.gunSlots = cleanGunSlots(p.gunSlots, keptWings)

	-- after the references above, so that an old one cannot pick up a restored item
	restoreGifts(p)
	if p.nextItemId > ID_HEADROOM then
		renumber(p, wornWing, wornAura)
	end

	-- now what this version does not know goes aside
	p.wings, aside.wings = Aside.split(p.wings, knownWing, Aside.LISTS.wings)
	p.auras, aside.auras = Aside.split(p.auras, knownAura, Aside.LISTS.auras)
	local wingIds, auraIds = idsOf(p.wings), idsOf(p.auras)
	p.plot, aside.plot = splitPlaces(p.plot, wingIds, Catalog.constants.plotCount)
	p.gunSlots, aside.gunSlots = splitPlaces(p.gunSlots, wingIds, KNOWN_SLOTS)
	p.equippedWing, aside.equippedWing = wear(wornWing, wingIds)
	p.equippedWing = p.equippedWing or p.wings[1].id
	p.equippedAura, aside.equippedAura = wear(wornAura, auraIds)
	aside.standIn = if aside.wings and standIn then standIn.id else nil
	if next(aside) ~= nil then
		aside.ascension = p.ascension
		p.aside = aside
	end
	cleanGrowth(p, now or os.time(), hadBook)
	return p
end

return Profile

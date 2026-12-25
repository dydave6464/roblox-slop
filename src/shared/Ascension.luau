-- Ascension (rebirth): what it needs, what it takes, keeps and gives. Pure Luau: src/server/Ascension
-- asks these rules, the window shows `needs` and `lists`.
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Format = require("./Format")
local Layout = require("./Layout")
local Profile = require("./Profile")
local Quests = require("./Quests")
local Rules = require("./Rules")

local Ascension = {}

local PRICE, FACTOR = 5e30, 2 -- of the first, and each next one times as much (tools/economy.luau)
local TRAILS = { [1] = { id = "comet", name = "Comet" }, [5] = { id = "halo", name = "Halo" } } -- drawn in client WingVisuals
Ascension.trails = TRAILS -- by the number of the ascension

-- What happens to every field of a profile. "taken": as for a new player. "changed": see `ascend`. A field
-- that is not here stays as it is; tests/ascension.spec.luau asks for a decision about each new one.
Ascension.fields = {
	coins = "taken",
	minerals = "taken",
	crewNote = "taken", -- it belongs to them
	energy = "taken",
	pickaxe = "taken",
	upgrades = "taken",
	unlocked = "taken",
	defeatedSince = "taken",
	leftAt = "taken", -- both 0 while somebody plays; pay for a time before must not wait here
	leftRate = "taken",

	ascension = "changed",
	pile = "changed",
	quests = "changed",
	trail = "changed",
	trails = "changed",

	version = "kept",
	auraPoints = "kept",
	fragments = "kept",
	materials = "kept",
	wings = "kept",
	waiting = "kept", -- won wings that found no room (Storage)
	nextItemId = "kept",
	equippedWing = "kept",
	auras = "kept",
	equippedAura = "kept",
	discovered = "kept",
	places = "kept", -- the portals stay open: the way back is short once a planet is paid again
	regions = "kept",
	mapRewards = "kept",
	placeRewards = "kept",
	tracked = "kept",
	portalNews = "kept",
	gunsTold = "kept",
	debugged = "kept",
	timers = "kept",
	nomadVisits = "kept",
	chests = "kept", -- the first opening stays the first
	uiSize = "kept",
	soundMode = "kept",
	goalOff = "kept",
	locks = "kept", -- which minerals the player does not sell; the minerals themselves are taken
	plot = "kept",
	gunSlots = "kept",
	receipts = "kept",
	purchases = "kept", -- paid with real money
	passes = "kept",
	firstFlight = "kept",
	daily = "kept",
	book = "kept",
	bookSteps = "kept",
	earned = "kept",
	defeated = "kept",
	reached = "kept", -- both of the growth-economy branch: the highest planet ever, and today's Drift Chests
	drift = "kept",
	codes = "kept",
	spins = "kept",
	crew = "kept", -- the day of the last crew job, and "no invitations"
	recycler = "kept",
	gathered = "kept", -- or an event would pay twice
	tradePending = "kept", -- a trade that is being saved, and those that the other side may still ask about (server Data)
	tradesDone = "kept",
	-- what a newer version knows (Aside): as with the rest, minerals, energy, pickaxes, upgrades and planets go, all
	-- others stay. Profile.reconcile sees to it, by the number of ascensions.
	aside = "kept",
	live = "kept",
}

-- Coins for the ascension that follows `done` earlier ones.
function Ascension.price(done: number): number
	return PRICE * FACTOR ^ done
end

-- The highest planet of this version. With a new one the need moves there; nobody loses what they have.
function Ascension.planet(): string
	local last = Catalog.planetOrder[1]
	for _, id in Catalog.planetOrder do
		if Layout.planets[id] then
			last = id
		end
	end
	return last
end

-- For the window: { ready, count = the ascension this would be, list = { { id, done, text, have?, need? } } },
-- id = "planet", "guardian", "coins".
function Ascension.needs(profile)
	local planetId = Ascension.planet()
	local planet = Catalog.planets[planetId]
	local boss = Catalog.bosses[planet.boss]
	local price = Ascension.price(profile.ascension)
	local again = if profile.ascension > 0 then " once more" else ""
	local list = {
		{ id = "planet", done = profile.unlocked[planetId] == true, text = `Unlock the {planet.name}` },
		{ id = "guardian", done = (profile.defeatedSince[planet.boss] or 0) >= 1, text = `Defeat the {boss.name}{again}` },
		{ id = "coins", done = profile.coins >= price, text = `Pay {Format.short(price)} Coins`, have = profile.coins, need = price },
	}
	local ready = true
	for _, need in list do
		ready = ready and need.done
	end
	return { ready = ready, count = profile.ascension + 1, list = list }
end

local function sum(counts): number
	local total = 0
	for _, n in counts do
		total += n
	end
	return total
end

local function size(set): number
	local n = 0
	for _ in set do
		n += 1
	end
	return n
end

local function percent(fraction: number): string
	return `+{math.floor(fraction * 100 + 0.5)} %`
end

-- For the window, with the present amounts: { goes, stays, comes }, each a list of { id, name, text }. What
-- the player has none of is left out.
function Ascension.lists(profile)
	local goes, stays, comes = {}, {}, {}
	local function add(list, id: string, name: string, amount: number | string)
		if type(amount) == "string" then
			table.insert(list, { id = id, name = name, text = amount })
		elseif amount >= 1 then
			table.insert(list, { id = id, name = name, text = Format.short(amount) })
		end
	end

	add(goes, "coins", "Coins, also bought ones", profile.coins) -- who has paid real money must read it
	local planets = {}
	for _, id in Catalog.planetOrder do
		if profile.unlocked[id] and Catalog.planets[id].unlockCost > 0 then
			table.insert(planets, Catalog.planets[id].name)
		end
	end
	if #planets > 0 then
		add(goes, "planets", "Planets, to unlock again", table.concat(planets, ", "))
	end
	add(goes, "pile", "Coins on your plot", profile.pile.coins)
	add(goes, "minerals", "Minerals", sum(profile.minerals))
	add(goes, "energy", "Energy Crystals", sum(profile.energy))
	if profile.pickaxe ~= Catalog.pickaxeOrder[1] then
		add(goes, "pickaxe", "Pickaxe", Catalog.pickaxes[profile.pickaxe].name)
	end
	for _, upgrade in { { "backpack", "Backpack level" }, { "blast", "Blast level" } } do
		add(goes, upgrade[1], upgrade[2], profile.upgrades[upgrade[1]])
	end
	if next(profile.quests.progress) ~= nil then -- see Quests.redraw
		add(goes, "quests", "Some quests", "new ones, fewer Coins")
	end

	add(stays, "wings", "Wings", #profile.wings + #(profile.waiting or {}))
	add(stays, "plot", "Wings on your plot", size(profile.plot))
	add(stays, "auras", "Auras", #profile.auras)
	add(stays, "auraPoints", "Aura points", profile.auraPoints)
	add(stays, "fragments", "Blueprint fragments", sum(profile.fragments))
	add(stays, "materials", "Guardian materials", sum(profile.materials))
	add(stays, "book", "Collection entries", (Bonus.bookCount(profile)))
	add(stays, "trails", "Wing trails", size(profile.trails))
	add(stays, "map", "Places on the star map", size(profile.places) + size(profile.discovered))
	add(stays, "daily", "Daily rewards", "your day stays")
	add(stays, "store", "Passes and Nebula Wings", "all")

	local after = table.clone(profile)
	after.ascension += 1
	add(comes, "badge", "Badge over your name", tostring(after.ascension))
	add(comes, "bonus", "Coins for good", `{percent(Bonus.ascension(after))} (now {percent(Bonus.ascension(profile))})`)
	local cubes = Rules.plotCubes(after)
	if cubes > Rules.plotCubes(profile) then
		add(comes, "cube", "One more cube on your plot", tostring(cubes))
	end
	local trail = TRAILS[after.ascension]
	if trail and not profile.trails[trail.id] then
		add(comes, "trail", "A new wing trail", trail.name)
	end
	return { goes = goes, stays = stays, comes = comes }
end

-- One step without waiting: all of it happens or nothing. `count` is the ascension the player means to
-- reach, so that asking twice never ascends twice. Returns { ascension, cube?, trail? }, or nil and
-- "count", "planet", "guardian" or "coins".
function Ascension.ascend(profile, count: number, now: number): (any, string?)
	local needs = Ascension.needs(profile)
	if count ~= needs.count then
		return nil, "count"
	end
	for _, need in needs.list do
		if not need.done then
			return nil, need.id
		end
	end
	local cubes = Rules.plotCubes(profile)
	local fresh = Profile.new()
	for field, what in Ascension.fields do
		if what == "taken" then
			profile[field] = fresh[field]
		end
	end
	-- the pile goes with all that the wings have earned until now, settled or not; the server's PlotIncome
	-- sees the new ascension and drops the incomes it had kept
	profile.pile = { coins = 0, at = math.max(profile.pile.at, now) }
	profile.ascension = count
	local given: any = { ascension = count }
	if Rules.plotCubes(profile) > cubes then
		given.cube = Rules.plotCubes(profile)
	end
	local trail = TRAILS[count]
	if trail and not profile.trails[trail.id] then
		given.trail = trail.id
		profile.trails[trail.id] = true
		profile.trail = profile.trail or trail.id -- like the book's: another one stays on
	end
	Quests.redraw(profile, now)
	return given
end

return Ascension

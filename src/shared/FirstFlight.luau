-- "First Flight": the eight steps of a new player, each paid at once, and the line that tells what to do
-- next. profile.firstFlight[step] is true when the step is done, or a number: how far it is counted. At
-- its goal but still a number, it waits to be paid (a wing found no room). Pure Luau.
local Catalog = require("./Catalog")
local Explore = require("./Explore")
local Format = require("./Format")
local Layout = require("./Layout")
local Rewards = require("./Rewards")
local Rules = require("./Rules")

local FirstFlight = {}

local FIRST_PLANET = Catalog.planetOrder[1]
local planet = Catalog.planets[FIRST_PLANET]
local PICKAXE = Catalog.pickaxes[Catalog.pickaxeOrder[2]]

-- id (saved, so it stays: "crystal" is the arrival at the first planet); goal; name for toasts and windows; reward as in Rewards. The first four and the chest on the way (2
-- minutes) come close to the price of the Iron Pickaxe, but do not reach it before something was mined.
-- The energy is half of what calls a guardian, so that the first fight does not take long to come.
local STEPS = {
	{ id = "fly", goal = 1, name = "Fly off", reward = { minutes = 0.25 } },
	{ id = "crystal", goal = 1, name = `Reach the {planet.name}`, reward = { minutes = 0.25 } },
	{ id = "mine", goal = 5, name = "Mine 5 crystals", reward = { minutes = 1 } },
	{ id = "sell", goal = 1, name = "Sell your minerals", reward = { minutes = 1 } },
	{ id = "pickaxe", goal = 1, name = `Buy the {PICKAXE.name}`, reward = { wing = { wingType = "mechanical", mutation = "shiny" } } },
	{ id = "place", goal = 1, name = "Put a wing in your plot", reward = { minutes = 0.5 } },
	{ id = "collect", goal = 1, name = "Collect from your plot", reward = { minutes = 0.5, energy = 5, planetId = FIRST_PLANET } },
	{ id = "fight", goal = 1, name = "Join a fight with a guardian", reward = { minutes = 2 } },
}
FirstFlight.COUNT = #STEPS

local BY_ID = {}
for index, step in STEPS do
	BY_ID[step.id] = { index = index, step = step }
end

---------------------------------------------------------------- progress
local function isDone(profile, step): boolean
	return profile.firstFlight[step.id] == true
end

-- Reached, but the reward found no room.
local function isWaiting(profile, step): boolean
	local n = profile.firstFlight[step.id]
	return type(n) == "number" and n >= step.goal
end

function FirstFlight.doneCount(profile): number
	local n = 0
	for _, step in STEPS do
		n += if isDone(profile, step) then 1 else 0
	end
	return n
end

function FirstFlight.isOver(profile): boolean
	return FirstFlight.doneCount(profile) == #STEPS
end

-- New wings that pay more than the worn ones are put on: a new player does not know yet that one has to.
local function wear(profile, wing): boolean
	local own = wing and Rules.findWing(profile, wing.id) -- not there while it waits for room
	local worn = Rules.findWing(profile, profile.equippedWing)
	if not own or (worn and Rules.wingCoins(profile, own) <= Rules.wingCoins(profile, worn)) then
		return false
	end
	return Rules.equipWing(profile, own.id) == true
end

-- Pays every step that has reached its goal. Returns a list of { id, name, given, worn }; worn: its wings are on now.
function FirstFlight.pay(profile)
	local paid = {}
	for _, step in STEPS do
		if isWaiting(profile, step) then
			local given = Rewards.give(profile, step.reward)
			if given then
				profile.firstFlight[step.id] = true
				table.insert(paid, { id = step.id, name = step.name, given = given, worn = wear(profile, given.wing) })
			end
		end
	end
	return paid
end

local function count(profile, id: string, n: number): boolean
	local step = BY_ID[id].step
	if isDone(profile, step) or isWaiting(profile, step) then
		return false
	end
	profile.firstFlight[id] = math.min((profile.firstFlight[id] or 0) + n, step.goal)
	return true
end

local HEARD = {
	mine = "mine",
	energy = "mine", -- an Energy Crystal is a crystal as well
	sell = "sell",
	pickaxe = "pickaxe",
	display = "place",
	collect = "collect",
	damage = "fight",
	defeat = "fight",
}

-- A report of Progress, or "fly" (the player has taken off). Returns whether something was counted;
-- `pay` comes after it.
function FirstFlight.record(profile, kind: string, amount: number, detail: any): boolean
	if kind == "fly" then
		return count(profile, "fly", 1)
	elseif kind == "visit" then
		if not (detail and detail.placeId == FIRST_PLANET) then
			return false
		end
		local flew = count(profile, "fly", 1) -- nobody gets there the first time without
		return count(profile, "crystal", 1) or flew
	end
	local id = HEARD[kind]
	return id ~= nil and count(profile, id, if id == "mine" then amount else 1)
end

-- Is somebody at `position` (x, y, z) flying off: beyond the station's rim, or high above it? Below the
-- deck they are only falling.
local ABOVE = 40
local BELOW = 15
function FirstFlight.hasTakenOff(position): boolean
	local height = position.y - Layout.station.deckTopY
	return height >= ABOVE or (height >= -BELOW and Layout.placeNear(position, 0) ~= "station")
end

---------------------------------------------------------------- players from before
-- Signs that stay for good, also when the Coins are spent and the items are gone. Every wing and aura
-- takes a number, and only auras (from meditating) and the Nebula Wings come without playing on.
local function hasPlayed(profile): boolean
	for planetId, open in profile.unlocked do
		if open and planetId ~= FIRST_PLANET then
			return true
		end
	end
	local given = #profile.auras + (if profile.passes.nebulaGranted then 1 else 0)
	return profile.pickaxe ~= Catalog.pickaxeOrder[1]
		or profile.upgrades.backpack > 0
		or profile.upgrades.blast > 0
		or next(profile.materials) ~= nil
		or next(profile.minerals) ~= nil
		or next(profile.energy) ~= nil
		or profile.nextItemId - 2 > given
end

-- Ticks, without pay, the steps that a player from before First Flight is past. Only for a profile
-- without any step: later ones are counted and paid. It looks only once: when nothing is past, `fly` is
-- set to 0, so that a gift before the first step does not make a new player an old one the next time.
-- Returns whether the profile changed.
function FirstFlight.tickPast(profile): boolean
	local done = profile.firstFlight
	if next(done) ~= nil then
		return false
	end
	local played = hasPlayed(profile)
	local past = {
		fly = played or next(profile.places) ~= nil or next(profile.discovered) ~= nil,
		crystal = played or Explore.isDiscovered(profile, FIRST_PLANET),
		mine = played,
		sell = played,
		pickaxe = profile.pickaxe ~= Catalog.pickaxeOrder[1],
		place = next(profile.plot) ~= nil,
		fight = next(profile.materials) ~= nil or next(profile.defeated) ~= nil or profile.gunsTold == true,
	}
	for id, is in past do
		if is then
			done[id] = true
		end
	end
	if next(done) == nil then
		done.fly = 0
	end
	return true
end

---------------------------------------------------------------- the line
-- The first step that is not done, or nil.
function FirstFlight.step(profile): string?
	for _, step in STEPS do
		if not isDone(profile, step) then
			return step.id
		end
	end
	return nil
end

-- What the player has to do next, from what the client sees. here (all of it may be missing, then the player is
-- where the step is done):
--   place   where they are: "station", a place id, or "space"
--   at      the same as a position { x, y, z }: the planet is wide, and its crystals and the arena may be far off
--   ore, energy  the nearest mineral, and Energy Crystal, that their pickaxe breaks soon: { pos, name, near }, of those the
--           client has loaded
--   reach   studs to the nearest of each, a hard or a mined out one too: { ore, energy }
--   far     Next.far of the last time, so that the line does not flicker at the border
--   plot    they stand on their own plot
--   leads   the arrow leads where First Flight says (they track nothing else on the map)
--   device  the first planet's Summoning Device: { state, progress = the Energy Crystals in it }
-- Answers { text, arrow, button, far }. far: it sends them on to somewhere on the planet. arrow: { pos, name, near } or nil; it is gone within `near` studs (nil: as far as
-- for a place of the map). button: the button of the screen that the text names. Two lines on a phone: at most 27
-- characters each, and 22 for what is said beside the arrow (the narrowest phone, in flight).
export type Arrow = { pos: { x: number, y: number, z: number }, name: string, near: number? }
export type Here = {
	place: string?, at: { x: number, y: number, z: number }?, ore: Arrow?, energy: Arrow?, reach: { ore: number, energy: number }?, far: boolean?,
	plot: boolean?, leads: boolean?, device: { state: string?, progress: number?, endsAt: number? }?,
}
export type Next = { text: string, arrow: Arrow?, button: string?, far: boolean?, endsAt: number? } -- endsAt: when a wait is over, by the server's clock

local NEAR = 10 -- every prompt can be used from there
local FIELD = 160 -- from the middle of the field its crystals are before one's eyes: also from the landing pad and the Merchant
local FIELD_GAP = 20 -- so much further out they are far again
local REACH, REACH_GAP = Catalog.constants.mineRange, 8 -- whoever is that near to a mineral stands at it
local ARENA_GAP = 10 -- so far inside its edge one is there; outside it nobody can shoot
local where = Layout.planets[FIRST_PLANET]
local TO_PLANET: Arrow = { pos = Layout.places[FIRST_PLANET].center, name = planet.name }
local TO_CRYSTALS: Arrow = { pos = where.field.center, name = "Crystals", near = FIELD }
local TO_MERCHANT: Arrow = { pos = where.merchant.pos, name = "Merchant", near = NEAR }
local TO_DEVICE: Arrow = { pos = where.device.pos, name = "Summoning Device", near = NEAR }
local TO_ARENA: Arrow = { pos = where.arena.center, name = "Guardian", near = where.arena.radius }
local TO_SHOP: Arrow = { pos = Layout.station.shops.pickaxe.pos, name = "Pickaxe Shop", near = NEAR }
-- Once somebody has flown to the planet, its portal at the station is open, and the one home always is.
local SHORT = string.match(planet.name, "^(.-) Planet$") or planet.name
local GATE = `Use the {SHORT} portal`
local TO_HOME: { [string]: Arrow } = {} -- by the planet it stands on
for id in Layout.planets do
	TO_HOME[id] = { pos = Layout.returnPortal(id).pos, name = "Station Portal", near = NEAR }
end
local TO_GATE: Arrow
for _, gate in Layout.station.gates do
	if gate.planetId == FIRST_PLANET then
		TO_GATE = { pos = gate.pos, name = SHORT .. " Portal", near = NEAR }
	end
end

-- Studs from the player to what the arrow leads to; 0 while nobody knows.
local function studsTo(here: Here, arrow: Arrow): number
	local at, to = here.at, arrow.pos
	return if at then math.sqrt((at.x - to.x) ^ 2 + (at.y - to.y) ^ 2 + (at.z - to.z) ^ 2) else 0
end

-- Whether the player, on the planet, is too far from the crystals to see them, and the arrow: to the nearest that breaks
-- soon, or to the field while none is loaded that is nearer.
local function toCrystals(here: Here, own: Arrow?, reach: number): (boolean, Arrow?)
	local field = studsTo(here, TO_CRYSTALS)
	local arrow = if own and studsTo(here, own) <= math.max(field, FIELD) then own else TO_CRYSTALS
	local far = studsTo(here, arrow) > (if here.far then FIELD else FIELD + FIELD_GAP) and reach > (if here.far then REACH else REACH + REACH_GAP)
	return far, if arrow == own or field > FIELD then arrow else nil
end

local function flyThere(touch: boolean, flying: boolean?, leads: boolean): Next
	if not leads then -- the arrow they see goes somewhere else
		return { text = `Track {planet.name} on the map`, button = "map" }
	elseif flying then
		return { text = `Follow the arrow to the {planet.name}`, arrow = TO_PLANET }
	end
	return { text = `{if touch then "Tap Fly" else "Press F to fly"} and follow the arrow to {planet.name}`, arrow = TO_PLANET, button = "fly" }
end

-- The minerals in the backpack are to be sold: with a full one, or when they bring what is missing. Locked ones stay.
local function shouldSell(profile, missing: number): boolean
	local worth = 0
	for id, n in profile.minerals do
		local mineral = Catalog.minerals[id]
		worth += if mineral then mineral.value * (n - Rules.kept(profile, id)) else 0
	end
	return worth > 0 and (Rules.backpackCount(profile) >= Rules.backpackCapacity(profile) or worth * Rules.coinMultiplier(profile) >= missing)
end

-- Whether the portal at the station takes them to the first planet: only the very first way there is a flight.
local function byGate(profile, place: string?): boolean
	return place == "station" and Explore.portalState(profile, FIRST_PLANET) == "open"
end

-- To the first planet, from somewhere else. there: what the line says after the name of the portal; text, arrow: what it
-- says and where it leads when no portal goes there.
local function goThere(profile, place: string?, there: string, text: string, arrow: Arrow): Next
	if byGate(profile, place) then
		return { text = `{GATE} {there}`, arrow = TO_GATE }
	end
	return { text = text, arrow = arrow }
end

local function sell(profile, place: string?): Next
	local text = `Sell your crystals to the Merchant on {planet.name}`
	if place then
		text = if place == FIRST_PLANET then "Sell your crystals to the Merchant" else `Sell your crystals on {planet.name}`
	end
	return goThere(profile, place, "and sell crystals", text, TO_MERCHANT)
end

local function buy(place: string?): Next
	if place and TO_HOME[place] then
		return { text = `Use the station portal for the {PICKAXE.name}`, arrow = TO_HOME[place] }
	end
	local text = `Buy the {PICKAXE.name} at the station's Pickaxe Shop`
	if place then
		text = `Buy the {PICKAXE.name} at the {if place == "station" then "Pickaxe Shop" else "station"}`
	end
	return { text = text, arrow = TO_SHOP }
end

local function fight(profile, away: boolean, here: Here): Next
	local device: any = here.device or {}
	if device.state == "active" then
		local text = "Shoot the guardian: every hit counts!"
		if away then
			return goThere(profile, here.place, "and fight the guardian", `Fight the guardian on {planet.name}`, TO_ARENA)
		elseif studsTo(here, TO_ARENA) > where.arena.radius - (if here.far then ARENA_GAP else 0) then
			return { text = "Go to the arena and fight the guardian", arrow = TO_ARENA, far = true }
		end
		return { text = text, arrow = TO_ARENA }
	elseif device.state == "warning" then
		if byGate(profile, here.place) then
			return { text = `A guardian is coming! {GATE}`, arrow = TO_GATE }
		end
		return { text = `A guardian is coming to {planet.name}!`, arrow = TO_ARENA }
	end
	local need = Catalog.constants.energyToSummon
	local got = (profile.energy[FIRST_PLANET] or 0) + (device.progress or 0)
	if got < need then
		local count = `{math.floor(got)} of {need}`
		if away then
			return goThere(profile, here.place, `for Energy: {count}`, `Mine Energy on {planet.name}: {count}`, TO_PLANET)
		end
		local far, arrow = toCrystals(here, here.energy, if here.reach then here.reach.energy else math.huge)
		if far then
			return { text = `Fly to the Energy Crystals: {count}`, arrow = arrow, far = true }
		end
		return { text = `Mine Energy Crystals: {count}`, arrow = arrow }
	elseif away then
		return goThere(profile, here.place, "to call a guardian", `Go to {planet.name}'s Summoning Device`, TO_DEVICE)
	elseif device.state == "cooldown" then
		return { text = "Wait: the device must charge up again", arrow = TO_DEVICE, endsAt = device.endsAt }
	end
	return { text = "Put crystals into the Summoning Device", arrow = TO_DEVICE }
end

-- touch: the player has buttons on the screen, no keyboard. flying: they have taken off already.
function FirstFlight.next(profile, touch: boolean, flying: boolean?, here: Here?): Next?
	local id = FirstFlight.step(profile)
	local seen: Here = here or {}
	local away = seen.place ~= nil and seen.place ~= FIRST_PLANET
	local reach = seen.reach or { ore = math.huge, energy = math.huge }
	-- an Energy Crystal counts for the step "mine" only
	local far, arrow = toCrystals(seen, seen.ore, if id == "mine" then math.min(reach.ore, reach.energy) else reach.ore)
	if id == nil then
		return nil
	elseif isWaiting(profile, BY_ID[id].step) then
		return { text = "Your wing storage is full: make room for new wings", button = "inventory" }
	elseif id == "fly" or id == "crystal" then
		local leads = profile.tracked == FIRST_PLANET or (if seen.leads == nil then profile.tracked == nil else seen.leads)
		return flyThere(touch, flying, leads)
	elseif id == "mine" then
		local count = `{profile.firstFlight.mine or 0} of {BY_ID.mine.step.goal}`
		if away then
			return goThere(profile, seen.place, `and mine: {count}`, `Go to {planet.name} and mine: {count}`, TO_PLANET)
		elseif far then
			return { text = `Fly to the crystals and mine: {count}`, arrow = arrow, far = true }
		end
		return { text = `{if touch then "Tap" else "Click"} a crystal and hold to mine: {count}`, arrow = arrow }
	elseif id == "sell" then
		if Rules.backpackCount(profile) > Rules.lockedCount(profile) then
			return sell(profile, seen.place)
		elseif away then
			return goThere(profile, seen.place, "and mine to sell", `Mine crystals to sell on {planet.name}`, TO_PLANET)
		elseif far then
			return { text = "Fly to the crystals, then mine and sell", arrow = arrow, far = true }
		elseif (profile.energy[FIRST_PLANET] or 0) > 0 then -- they count for the step before, but nobody buys them
			return { text = "Mine crystals to sell, not Energy Crystals", arrow = arrow }
		end
		return { text = "Mine crystals and sell them to the Merchant", arrow = arrow }
	elseif id == "pickaxe" then
		local missing = PICKAXE.price - profile.coins
		if missing <= 0 then
			return buy(seen.place)
		elseif shouldSell(profile, missing) then
			return sell(profile, seen.place)
		elseif away then
			local price = Format.short(PICKAXE.price)
			return goThere(profile, seen.place, `and mine for {price} Coins`, `Go to {planet.name} and mine for {price} Coins`, TO_PLANET)
		elseif far then
			return { text = `Fly to the crystals and mine for {Format.short(PICKAXE.price)} Coins`, arrow = arrow, far = true }
		end
		return { text = `Mine and sell for the {PICKAXE.name}: {Format.short(PICKAXE.price)} Coins`, arrow = arrow }
	elseif id == "place" or (id == "collect" and next(profile.plot) == nil) then -- an empty plot earns nothing
		if not seen.plot then
			return { text = `{if touch then "Tap" else "Click"} Plot and put a wing in one of your cubes`, button = "plot" }
		end
		return { text = if touch then "Tap Open plot and put a wing in a cube" else "Press E to open your plot and put a wing in a cube" }
	elseif id == "collect" then
		if not seen.plot then
			return { text = `{if touch then "Tap" else "Click"} Plot and step on the plate to collect Coins`, button = "plot" }
		end
		return { text = "Step on the plate at your plot to collect Coins" }
	end
	return fight(profile, away, seen)
end

function FirstFlight.text(profile, touch: boolean, flying: boolean?, here: Here?): string?
	local now = FirstFlight.next(profile, touch, flying, here)
	return if now then now.text else nil
end

-- For a window: { id, name, done, progress, goal, reward (text), given (as Rewards.preview) } of each step.
function FirstFlight.view(profile)
	local out = {}
	for index, step in STEPS do
		local n = profile.firstFlight[step.id]
		local given = Rewards.preview(profile, step.reward)
		out[index] = {
			id = step.id,
			name = step.name,
			done = isDone(profile, step),
			progress = if n == true then step.goal else n or 0,
			goal = step.goal,
			reward = Rewards.text(given),
			given = given,
		}
	end
	return out
end

return FirstFlight

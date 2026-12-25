-- Rules of the Meteor Shower and the Nomad that need no Roblox services: when an event starts, where
-- meteors may land and whom they hit, where the Nomad's ship stops, and what its window says.
local Catalog = require("./Catalog")
local Explore = require("./Explore")
local Format = require("./Format")
local Layout = require("./Layout")
local Rules = require("./Rules")

local EventRules = {}

EventRules.IMPACTS = 15
EventRules.WARNING = 1.5 -- seconds a landing point is shown before the meteor hits
EventRules.DAMAGE = 20
EventRules.RADIUS = 8 -- studs from the landing point that are hurt, exactly the circle shown
EventRules.NODE_SECONDS = 120 -- how long the minerals stay after the shower
EventRules.SHIP_REACH = 85 -- studs from the ship's centre to its farthest tip
EventRules.TRADE_RANGE = 25 -- from the Nomad's counter

local MIN_LEFT = 30 -- a server that starts later than this in an event leaves it out
local ID_ROOM = 20 -- characters of a visit id kept for the start time

local HIT_HEIGHT = 12 -- a jump does not save anybody, flying over does
local HIT_DEPTH = 6
local PAD_SAFE = 4 -- beyond the landing pad's edge

---------------------------------------------------------------- which event
-- A whole number below 1,000,003 from the server's id.
function EventRules.seed(serverId: string): number
	local seed = 7
	for i = 1, #serverId do
		seed = (seed * 31 + string.byte(serverId, i)) % 1000003
	end
	return seed
end

function EventRules.visitId(serverId: string, startsAt: number): string
	local server = if serverId == "" then "studio" else serverId
	return string.sub(server, 1, Catalog.nomadVisitIdLength - ID_ROOM) .. "_" .. string.format("%d", startsAt)
end

-- lastStart: when the event before it was due, so that a stopped event does not start again.
function EventRules.due(event, now: number, lastStart: number?): boolean
	return event.startsAt <= now and event.endsAt - now >= MIN_LEFT and event.startsAt ~= lastStart
end

-- The next "meteor" or "nomad" of the timetable; nil for any other kind.
function EventRules.nextOfKind(kind, now: number, seed: number)
	local at = now
	for _ = 1, 10 do
		local event = Explore.nextEvent(at, seed)
		if event.kind == kind then
			return event
		end
		at = event.endsAt
	end
	return nil
end

-- The planet of the timetable if it is open and somebody here can go there, else the first one.
-- unlocked(planetId): has anybody in the server unlocked it?
function EventRules.meteorPlanet(planned: string, unlocked: (string) -> boolean): string
	if Layout.planets[planned] and unlocked(planned) then
		return planned
	end
	return Catalog.planetOrder[1]
end

---------------------------------------------------------------- impacts
-- When the meteors hit, evenly over the event.
function EventRules.impactTimes(startsAt: number, endsAt: number): { number }
	local times = {}
	local step = (endsAt - startsAt) / (EventRules.IMPACTS + 1)
	for i = 1, EventRules.IMPACTS do
		times[i] = startsAt + i * step
	end
	return times
end

local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Kept between a landing point and the middle of each thing. The arena always stays free, not only
-- while a guardian is out: a mineral left there would stop blasts in the next fight.
local EDGE_CLEAR = 16 -- a shower falls on the flat heartland, where everybody can reach it: no hill hides a circle
local NODE_CLEAR = 13
local IMPACT_CLEAR = 16
local SPOT_CLEAR = 34
local PORTAL_CLEAR = 18

local function isFree(planetId: string, at, taken): boolean
	local P = Layout.planets[planetId]
	if
		flat(at, P.pad.pos) < P.pad.radius + EventRules.RADIUS + PAD_SAFE + 2
		or flat(at, Layout.returnPortal(planetId).pos) < PORTAL_CLEAR
		or flat(at, P.merchant.pos) < 24
		or flat(at, P.device.pos) < 24
		or flat(at, P.arena.center) < P.arena.radius + EventRules.RADIUS + 6
		or flat(at, P.landmark.pos) < P.landmark.radius + 10
	then
		return false
	end
	for _, spot in P.spots do
		if flat(at, spot.center) < SPOT_CLEAR then
			return false
		end
	end
	for _, nodes in P.nodes do
		for _, node in nodes do
			if flat(at, node) < NODE_CLEAR then
				return false
			end
		end
	end
	for _, other in taken do
		if flat(at, other) < IMPACT_CLEAR then
			return false
		end
	end
	return true
end

-- The next landing point on the ground, or nil. taken: the earlier ones. rand() gives [0, 1).
-- blocked(point), optional: something the layout does not know stands there.
function EventRules.pickImpact(planetId: string, taken, rand: () -> number, blocked: ((any) -> boolean)?)
	local P = Layout.planets[planetId]
	if not P then
		return nil
	end
	for _ = 1, 400 do
		local angle = rand() * math.pi * 2
		local distance = math.sqrt(rand()) * (P.heartRadius - EDGE_CLEAR)
		local at = {
			x = P.center.x + math.cos(angle) * distance,
			z = P.center.z + math.sin(angle) * distance,
		} :: any
		at.y = Layout.groundHeight(planetId, at.x, at.z)
		if isFree(planetId, at, taken) and not (blocked and blocked(at)) then
			return at
		end
	end
	return nil
end

-- Is somebody at `position` (the middle of the character) hurt by a meteor landing at `point`?
function EventRules.hits(planetId: string, point, position): boolean
	local pad = Layout.planets[planetId].pad
	if flat(position, pad.pos) <= pad.radius + PAD_SAFE then
		return false
	end
	local height = position.y - point.y
	return flat(position, point) <= EventRules.RADIUS and height <= HIT_HEIGHT and height >= -HIT_DEPTH
end

---------------------------------------------------------------- the Nomad
local FLOAT_MARGIN = 400 -- beyond a place's edge, where players float instead of falling
local STATION_CLEAR = 900

-- The timetable's stop, moved around the station (so not further away) until even somebody standing
-- on the ship's tip is in open space, and floats when the ship leaves.
function EventRules.shipPlace(pos)
	local centre = Layout.station.center
	local margin = FLOAT_MARGIN + EventRules.SHIP_REACH
	local distance = math.max(flat(pos, centre), STATION_CLEAR)
	local angle = math.atan2(pos.z - centre.z, pos.x - centre.x)
	local at = { x = pos.x, y = pos.y, z = pos.z }
	for i = 1, 360 do
		if Layout.placeNear(at, margin) == nil then
			break
		end
		local a = angle + i * math.pi / 180
		at = { x = centre.x + math.cos(a) * distance, y = pos.y, z = centre.z + math.sin(a) * distance }
	end
	return at
end

local REASONS = {
	gone = "The Nomad has left.",
	too_far = "Move closer to the Nomad.",
	no_profile = "Your data is still loading. Try again in a moment.",
	already = "You already traded on this visit.",
	inventory_full = "Your wing storage is full.",
	not_enough = "You cannot pay that.",
	unknown = "That is not for sale.",
}

function EventRules.reasonText(reason): string
	return REASONS[reason] or "Something went wrong. Try again."
end

local function mutationText(fixed: boolean): string
	local names = {}
	local total = 100 - Catalog.mutations.normal.chance
	for _, id in Catalog.mutationOrder do
		local mutation = Catalog.mutations[id]
		if id ~= "normal" then
			if fixed then
				return "Always " .. mutation.name .. "."
			end
			table.insert(names, string.format("%s %g%%", mutation.name, mutation.chance / total * 100))
		end
	end
	return "Always mutated: " .. table.concat(names, ", ") .. "."
end

--[[ What the window shows for an offer of Explore.nomadStock: what (one or two lines about it), canBuy,
bought, problem (why not, nil when it can be bought). fixed: the mutation is not random for this player
(Policy.randomRestricted). Only an explanation; the server decides. ]]
function EventRules.offerView(profile, offer, visitId: string, fixed: boolean)
	local view = { what = "", canBuy = false, bought = false, problem = nil :: string? }
	if offer.kind == "wing" then
		view.what = mutationText(fixed)
	elseif offer.kind == "material" then
		view.what = "A guardian's material, used to evolve wings in the Wing Lab."
	else
		local wing = Catalog.wings[Catalog.planets[offer.planetId].ancientWing]
		-- the crafted wing's mutation is a roll too; the Craft tab gives all the odds
		local normal = Catalog.mutations.normal
		local luck = if fixed then ", always " .. normal.name .. "." else string.format(" (%g%% mutated).", 100 - normal.chance)
		view.what = string.format("%d craft the %s in the Wing Lab%s", Catalog.constants.fragmentsPerCraft, wing.name, luck)
	end
	if not profile then
		view.problem = REASONS.no_profile
		return view
	end
	local coins = offer.currency == "coins"
	local purse = if coins then profile.coins else profile.auraPoints
	if table.find(profile.nomadVisits, visitId) then
		view.bought = true
		view.problem = REASONS.already
	elseif not (purse >= offer.price) then
		view.problem = string.format("You need %s more %s.", Format.missing(offer.price - purse), if coins then "Coins" else "Aura points")
	elseif offer.kind == "wing" and #profile.wings >= Rules.wingLimit(profile) then
		view.problem = REASONS.inventory_full
	else
		view.canBuy = true
	end
	return view
end

-- Whether a notice of the server only says that an event has begun (the texts of src/server/Events.luau): the
-- banner says that already.
function EventRules.isNotice(text: string): boolean
	return string.find(text, "^Meteor Shower on the ") ~= nil or string.find(text, "^The Nomad is here%.") ~= nil
end

return EventRules

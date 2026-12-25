--[[ Plays the first ten minutes of a new player who follows the goal line, with the real rules, rewards
and layout, and prints when each good thing happens.

	lune run tools/first_minutes.luau

Left out: other players, luck (fragments, chests on the planet), quests and the daily reward. ]]
local Catalog = require("../src/shared/Catalog")
local FirstFlight = require("../src/shared/FirstFlight")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Space = require("../src/shared/Space")

-- Assumptions, as in tools/economy.luau where it has them.
local LOOK = 25 -- seconds a new player looks around first
local PACE = 0.65 -- the part of the time used well on the ground
local WALK = 16
local REACH = 8 -- studs from a mineral at which one mines
local COUNTER = 4 -- a window and a button
local PORTAL = 5
local CHEST_STOP = 8 -- to slow down, open and go on
local CHEST_MINUTES = 2 -- what the economy gives a Drift Chest, in minutes of mining
local LAND = 6
local PLOT = 20 -- to press Plot, arrive and choose a wing
local PILE = 30 -- seconds until a first few Coins lie on the plot
local HIT = 0.4 -- shots that hit
local FIGHT_WAY = 25 -- to the arena, and the guardian's warning
local END = 600

local p = Profile.new()
local clock = 0
local FIRST = Catalog.planetOrder[1]
local planet = Layout.planets[FIRST]
local boss = Catalog.bosses[Catalog.planets[FIRST].boss]

local function note(text: string)
	print(string.format("%2d:%02d  %-62s %8s Coins", clock // 60, clock % 60, text, Format.short(p.coins)))
end
local function spend(seconds: number)
	clock += seconds / PACE
end
local function hear(kind: string, amount: number, detail: any)
	FirstFlight.record(p, kind, amount, detail)
	for _, step in FirstFlight.pay(p) do
		note(`STEP {FirstFlight.doneCount(p)}/8 {step.name}: +{Rewards.text(step.given)}`)
	end
end
local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

---------------------------------------------------------------- the way
clock += LOOK
local flight = {}
local pad = planet.pad.pos
for cx = 0, 3 do
	for cz = -1, 0 do
		for _, find in Space.finds(cx, cz) do
			-- what a player beside the way sees and turns to
			if math.sqrt(find.pos.z ^ 2 + (find.pos.y - 500) ^ 2) <= 130 then
				table.insert(flight, { x = find.pos.x, kind = find.kind })
			end
		end
	end
end
table.insert(flight, { x = Layout.station.plotRing.radius + 55, kind = "off" })
table.insert(flight, { x = Layout.places[FIRST].center.x - Layout.places[FIRST].radius - 200, kind = "arrive" })
table.sort(flight, function(a, b)
	return a.x < b.x
end)
local x = 0
local function flyTo(goal: number)
	clock += (goal - x) / Rules.wingStats(p.wings[1]).speed
	x = goal
end
local offAt = clock
for _, event in flight do
	flyTo(event.x)
	if event.kind == "off" then
		hear("fly", 1)
	elseif event.kind == "slipstream_ring" then
		note(`Slipstream Ring, {math.floor(clock - offAt)} s after the start`)
		x += 4 * Rules.wingStats(p.wings[1]).speed -- twice as fast for 4 seconds
	elseif event.kind == "drift_chest" then
		local seconds = math.floor(clock - offAt)
		clock += CHEST_STOP
		Rules.earn(p, math.floor(CHEST_MINUTES * Rewards.perMinute(p)))
		note(`Drift Chest, {seconds} s after the start`)
	elseif event.kind == "arrive" then
		hear("visit", 1, { placeId = FIRST })
	end
end
flyTo(pad.x)
clock += LAND

---------------------------------------------------------------- the planet
local at = pad
local taken = {} -- node -> when it is back
local function walkTo(to, reach: number)
	spend(math.max(flat(at, to) - reach, 0) / WALK)
	at = to
end
local function mineOne(tier: string)
	local mineral = Catalog.minerals[Catalog.planets[FIRST].minerals[tier]]
	local best, bestWay
	for _, node in planet.nodes[tier] do
		local way = flat(at, node)
		if (taken[node] or 0) <= clock and (best == nil or way < bestWay) then
			best, bestWay = node, way
		end
	end
	walkTo(best, REACH)
	spend(math.ceil(mineral.health / Catalog.pickaxes[p.pickaxe].power) * Catalog.constants.mineCooldown)
	taken[best] = clock + mineral.respawn
	local result = Rules.collectNode(p, Catalog.planets[FIRST].minerals[tier], nil, false)
	hear("mine", if result then result.gained else 0)
end
local function sell()
	walkTo(planet.merchant.pos, 6)
	spend(COUNTER)
	local coins = Rules.sellAll(p)
	note(`Sold for {Format.short(coins)}`)
	hear("sell", coins)
end

for _ = 1, 5 do
	mineOne("common")
end
sell()
while p.coins < Catalog.pickaxes.iron.price do
	for _ = 1, 10 do
		mineOne("common")
	end
	sell()
end

---------------------------------------------------------------- the station
local function toStation()
	walkTo(Layout.returnPortal(FIRST).pos, 3)
	clock += PORTAL
end
toStation()
spend(95 / WALK + COUNTER)
assert(Rules.buyPickaxe(p, "iron"))
note("Bought the Iron Pickaxe")
hear("pickaxe", 1, { pickaxe = "iron" })
assert(p.equippedWing == p.wings[#p.wings].id) -- First Flight puts them on
spend(PLOT)
Rules.placeWing(p, 1, "w1")
hear("display", 1)
clock += PILE
hear("collect", 1)

---------------------------------------------------------------- a guardian: ten Energy Crystals (step 7 gives some), then the fight
spend(110 / WALK)
clock += PORTAL
at = pad
local energyHits = math.ceil(Catalog.planets[FIRST].energyNodeHealth / Catalog.pickaxes[p.pickaxe].power)
local got = math.min(p.energy[FIRST] or 0, Catalog.constants.energyToSummon)
while got < Catalog.constants.energyToSummon do
	for _, node in planet.nodes.energy do
		if got < Catalog.constants.energyToSummon and (taken[node] or 0) <= clock then
			walkTo(node, REACH)
			spend(energyHits * Catalog.constants.mineCooldown)
			taken[node] = clock + Catalog.constants.energyRespawn
			got += 1
		end
	end
	spend(1)
end
walkTo(planet.device.pos, 6)
note(`Calls the {boss.name}`)
clock += FIGHT_WAY
hear("damage", 1)
local perSecond = Rules.blastDamage(p) / 0.35 * HIT -- about the same for every gun, see GunRules
clock += boss.health / perSecond
Rules.grantBossRewards(p, Catalog.planets[FIRST].boss, Rules.splitRewards({ boss.health }, boss.health)[1], 0.99, 0)
note(`Guardian defeated alone{if clock > END then " (after the ten minutes)" else ""}`)

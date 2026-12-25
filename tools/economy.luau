--[[ Plays whole players against the real rules (src/shared) and the real layout, to see how long each step
takes and what a minute of mining pays.

	lune run tools/economy.luau             the report: the players, and M at every stage
	lune run tools/economy.luau <player> <seed>   one player's diary (casual, normal, keen)
	lune run tools/economy.luau steps <player> <seeds>   the time between the planets, and how much luck does
	lune run tools/economy.luau spans <player> <seeds>   how long there is nothing new to buy on each planet, and when what is bought
	lune run tools/economy.luau goals <player> <seed> [ascensions]   what the goal line says, from when to when (default: with the start of
	                                        the second round)
	lune run tools/economy.luau tricks <seeds>   the same for players who look for a short cut
	lune run tools/economy.luau features <players> [casual,normal,keen] [rows]   who uses one thing of the game or all of them
	                                        beside one who only mines, flies and fights; ten players at a time in processes of their own
	lune run tools/economy.luau sets <n>    the numbers of `check` for n sets of 41 players each
	lune run tools/economy.luau outlands <player> <seeds>   how the outlands change the time each step takes
	lune run tools/economy.luau finds       what the finds of open space pay a player who only flies from one to the next
	lune run tools/economy.luau goal <players>   what tests/economy_goal.spec.luau looks at: the normal player with everything beside
	                                        the one with nothing of it, as JSON
	lune run tools/economy.luau check       the numbers tests/economy.spec.luau looks at, as JSON
]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local Catalog = require("../src/shared/Catalog")
local Ascension = require("../src/shared/Ascension")
local Bonus = require("../src/shared/Bonus")
local CoreRules = require("../src/shared/CoreRules")
local CrewRules = require("../src/shared/CrewRules")
local Days = require("../src/shared/Days")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local FlightRules = require("../src/shared/FlightRules")
local Format = require("../src/shared/Format")
local Gather = require("../src/shared/Gather")
local GatherPaid = require("../src/shared/GatherPaid")
local Layout = require("../src/shared/Layout")
local LeviathanRules = require("../src/shared/LeviathanRules")
local NextGoal = require("../src/shared/NextGoal")
local Profile = require("../src/shared/Profile")
local Recycler = require("../src/shared/Recycler")
local RegionRules = require("../src/shared/RegionRules")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Spins = require("../src/shared/Spins")
local Space = require("../src/shared/Space")
local StarHeartRules = require("../src/shared/StarHeartRules")
local Social = require("../src/shared/Social")
local Storage = require("../src/shared/Storage")

local C = Catalog.constants

---------------------------------------------------------------- assumptions
-- Everything that is not a rule of the game stands here, with its reason.
local A = {
	WALK = 16, -- studs/s, the engine's normal WalkSpeed, which only a guardian fight changes
	TAKE_OFF = 2, -- seconds to start and stop flying on a planet, so short ways are walked
	STAND = 8, -- studs from a mineral's middle where a player stops; mineRange (12) counts from its side
	FIRST_LOOK = 25, -- seconds a new player looks around before flying off
	LAND = 6, -- seconds to slow down and touch the pad after a flight between places
	PORTAL = 5, -- seconds to walk into a portal and arrive
	CHEST_STOP = 6, -- seconds to slow down at a Drift Chest, open it and be on the way again
	BUY_MORE = 1, -- seconds for each further wing of the same kind
	COMBINE = 3, -- seconds to join three wings in the laboratory
	SPIN = 4, -- seconds for a turn of the Star Recycler's wheel
	SPIN_TRIP = 30, -- minutes between two ways to the Star Recycler for nothing else
	SELL_WING = 1, -- seconds to sell one more wing in My Wings
	COUNTER = 4, -- seconds for a window and a button: merchant, shop, laboratory
	STATION_WALK = 95, -- studs from the arrival to a shop and on to the gate (shops at 62, gates at 94)
	OTHERS = 0.25, -- somebody else took this part of the minerals: a server has 12 players on some planets
	GUN_RHYTHM = 0.35, -- every gun does the wing's blast power in this many seconds (GunRules.guns)
	FIGHT_EXTRA = 25, -- seconds around a fight: walk to device and arena, the guardian's warning, the loot
	FIGHT_LONGEST = 480, -- seconds; a player leaves a guardian that would take longer alone
	CHESTS = 60, -- seconds for the three chests of the hidden spots, once a session
	REGION_STOP = 12, -- seconds in a region found the first time: to come down to its chest and open it; and the way there
	ROUND = 600, -- seconds between two rounds over the chests, for somebody who does that all the time
	EVOLVE_MINUTES = 20, -- an evolution may cost this many minutes of mining
	LEVEL_MINUTES = 20, -- a backpack or blast level of so many minutes is bought as soon as it can be: it earns little or
	-- nothing, but one feels it
	DAILY_AFTER = 10, -- minutes of play before a new player's first daily reward and quest: ten minutes
	-- of M would buy the first pickaxe three times
	WEEK = 7,
	-- What a whole server and a crew do together (features):
	JOIN_EARLY = 45, -- seconds before the start at which a player presses "Join": the banner stands for three minutes
	LEAST_THERE = 30, -- seconds that must be left of it for one who was busy when it began: that is enough for the whole reward
	AFTER_EVENT = 15, -- seconds to look at the reward, press "Leave" and be back where one was
	HEART_PLAYERS = 4, -- good players at the Star Heart: a third of a full server
	CORE_PLAYERS = 6, -- on the server; the others fill their part of the Core at the pace that CoreRules counts with
	CORE_WALK = 95, -- studs from the arrival to the Core and on to the gate, as to a shop
	CORE_LEAST = 0.3, -- of the backpack must be what the Core takes, or the way is not worth it
	CREW_MEET = 30, -- seconds a session to find a crew and get to it
	CREW_BESIDE = 2, -- crewmates within 150 studs, of three at most
	CREW_TIME = 0.6, -- so much of the mining is done beside them; the rest of it they fly, sell or fight elsewhere
	PLACES_AFTER = 60, -- minutes of play after which an explorer flies to the four hidden places
	PLACE_STOP = { hollow_moon = 60, wingfall_graveyard = 90, whisper_nebula = 120, long_silence = 210 }, -- seconds there: three wrecks,
	-- the way through the whispers, three power cells to carry
}
-- pace: the part of the time used well (the rest is looking, chatting, turning); hit: shots that hit;
-- fightEvery: minutes of play between guardians; spotsAfter: minutes until the hidden spots are known;
-- daily, weekly: quests done, of 3; sessions: a day's play in so many pieces.
local PLAYERS = {
	casual = { minutes = 20, sessions = 1, pace = 0.5, hit = 0.4, fightEvery = 25, spotsAfter = 60, daily = 1.5, weekly = 1 },
	normal = { minutes = 60, sessions = 1, pace = 0.65, hit = 0.55, fightEvery = 15, spotsAfter = 25, daily = 3, weekly = 2 },
	keen = { minutes = 180, sessions = 3, pace = 0.85, hit = 0.7, fightEvery = 8, spotsAfter = 12, daily = 3, weekly = 3 },
}
-- The rewards of the growth design, in minutes of M (sections 3 and 4) and Aura points.
local DAILY_COINS = { 10, 0, 0, 20, 0, 30, 0 }
local QUEST_MINUTES, WEEKLY_MINUTES, QUEST_POINTS = 8, 45, 30
-- A flight to a new planet passes one Drift Chest. Looking for more is a player of its own (`tricks`):
-- five a day pay 10 minutes of M for some two minutes of flight, all others less than mining.
-- Left out, all of them small or luck: rings, the pay of First Flight, the vault,
-- wrecks, the Nomad, meteors, the map's gifts, set bonus and weather, friends, trades, meditation at the
-- keyboard, passes.

---------------------------------------------------------------- finds of space
-- All finds of a kind within 40 cells of the station, far more than one session opens.
local found = {}
local function findsOfSpace(kind)
	if not found[kind] then
		local list = {}
		for cx = -40, 40 do
			for cz = -40, 40 do
				for _, find in Space.finds(cx, cz) do
					if find.kind == kind then
						table.insert(list, find)
					end
				end
			end
		end
		found[kind] = list
	end
	return found[kind]
end

---------------------------------------------------------------- a player
local PLANET_IDS = Catalog.planetOrder

local function distance(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Seconds in which A.HEART_PLAYERS of this pace break the Star Heart.
local heartTimes = {}
local function heartSeconds(pace: number): number
	if not heartTimes[pace] then
		local heart, now, each = StarHeartRules.new(0, 240), 0, StarHeartRules.GOOD / StarHeartRules.HITS * PLAYERS.normal.pace / pace
		repeat
			now += each / A.HEART_PLAYERS
			local _, broken = StarHeartRules.hit(heart, math.floor(now / each * A.HEART_PLAYERS + 0.5) % A.HEART_PLAYERS, now)
		until broken
		heartTimes[pace] = now
	end
	return heartTimes[pace]
end

-- options: seed; growth (default true): with the rewards of the growth design; mineOnly: no guardians,
-- chests, shops; ascensions: how many to play for (default 1); hours: of play, then it ends; chests: "daily"
-- (first the five Drift Chests with the bonus, every day) or "only" (never mines); lent: a wing worn from
-- the start, lentFor: for so many minutes; noSets: buys one shop wing of a kind, not several to combine;
-- recycler: { exchange = no wheel }: spins with all it has from events, and puts every spare wing in;
-- leviathan, heart: comes to each of them that begins while it plays; core: fills its part of the station's Core, "free": lets
-- the others do it and only comes to the Star Heart;
-- crew: plays in one, true or { beside, time, job }; friends: on the server; places = flies to the hidden places after so
-- many minutes; wholeMap: and at once to the edge of every planet too;
-- fragments: mines what is quickest in the hidden spots, regions and wilds, where fragments are found twice as often;
-- who: other habits than those of the kind of player;
-- careless: never touches a lock at the Merchant;
-- goals: writes down what the goal line says, in self.goals; obeys: buys what it says, and nothing else, and evolves when it says so;
-- outlands: "none" = never goes into the regions and the wilds round the heartland;
-- rounds: opens the chests again as soon as they are full.
local function newPlayer(kind, options)
	local who = table.clone(PLAYERS[kind])
	for key, value in options.who or {} do
		who[key] = value
	end
	-- Luck in [0, 1), a row of its own for each thing: so the tenth guardian drops the same for all who play with this
	-- seed, whatever else they do, and two ways to play can be compared with far fewer players.
	local rows = {}
	local function luck(name: string): () -> number
		if not rows[name] then
			local number = 7
			for i = 1, #name do
				number = (number * 31 + string.byte(name, i)) % 1000003
			end
			rows[name] = Space.generator(options.seed or 1, number)
		end
		return rows[name]
	end
	local othersLuck, fragmentLuck, chestLuck = luck("others"), luck("fragment"), luck("chest")
	local growth = options.growth ~= false
	local p: any = Profile.new()
	-- This player evolves on the way to the Merchant as soon as it can, and sells the rest: so nothing is kept.
	-- A careless one never touches a lock: "Sell all" keeps for it what the evolutions need.
	for id in Catalog.minerals do
		p.locks[id] = if options.careless then nil else false
	end
	local self = { profile = p, events = {}, seconds = 0, mined = 0, fights = {}, most = 0, combined = 0, chests = 0 }
	local clock = 1e9 -- the time of day outside, in seconds
	local planetId, at = nil, nil -- nil: at the station
	local nodes = {} -- planetId -> the nodes of that planet
	local been = {}
	local lastFight, sold, spotsOpen = -math.huge, false, false
	local crew = if options.crew == true then { beside = A.CREW_BESIDE, time = A.CREW_TIME, job = true } else options.crew
	local crewWork: (string) -> ()
	local opened, spaceAt = {}, nil -- the Drift Chests of this session, and where in space the player is
	if options.lent then
		local wing = table.clone(options.lent)
		wing.id, wing.traded = "lent", true
		table.insert(p.wings, wing)
		p.equippedWing = wing.id
	end
	if options.nebula then
		p.passes.nebula = true
		p.equippedWing = Rules.grantNebula(p).id
	end
	if options.friends then
		p.live.friends = Social.friendBonus(options.friends)
	end

	-- wings kept through an ascension, for `stock`: put aside, not joined
	p.passes.storage = options.pass
	for n = 1, options.stocked or 0 do
		table.insert(p.wings, { id = "stock" .. n, wingType = options.stock, mutation = "normal", stars = 0 })
	end

	-- bought: for Coins, in a shop
	local function note(what, bought: boolean?)
		table.insert(self.events, { what = what, minutes = self.seconds / 60, day = clock / 86400 - 1e9 / 86400, bought = bought })
	end

	-- a player's own seconds; flights between places and fights pass at their own pace
	local function spend(seconds, sure)
		local real = if sure then seconds else seconds / who.pace
		self.seconds += real
		clock += real
	end

	local function M()
		return Economy.activePerMinute(p)
	end
	-- both are worked out again after `changed`: before every swing would take too long
	local currentGoal, multiplier = nil, nil
	self.goals = {} -- { text, from = minutes }
	local function changed()
		currentGoal, multiplier = nil, nil
		if options.goals then
			local seen = p
			if #p.auras == 0 then -- nobody meditates here, and the line would wait for that
				seen = table.clone(p)
				seen.auras = { { id = "seen", auraType = "ember_aura" } }
			end
			local now = NextGoal.next(seen)
			local text, last = if now then now.longest or now.text else "-", self.goals[#self.goals]
			if last and last.from == self.seconds / 60 then -- nobody has read that one
				table.remove(self.goals)
				last = self.goals[#self.goals]
			end
			if not last or last.text ~= text then
				table.insert(self.goals, { text = text, from = self.seconds / 60 })
			end
		end
	end

	local function earn(coins)
		Rules.earn(p, coins)
		changed()
		self.most = math.max(self.most, p.coins)
	end

	local function wingSpeed()
		return Rules.wingStats(Rules.findWing(p, p.equippedWing)).speed
	end
	local function way(to)
		local d = math.max(distance(at, to) - A.STAND, 0)
		return math.min(d / A.WALK, A.TAKE_OFF + d / wingSpeed())
	end

	-- What each has given, for the report: { count, minutes = Coins in minutes of M, seconds = the time it took }.
	local paid = {}
	self.paid = paid
	-- Runs `act`, and notes what it brought and how long it took under a name.
	local function noted(name: string, act: () -> ())
		local one = paid[name] or { count = 0, minutes = 0, seconds = 0 }
		paid[name] = one
		local minute, coins, seconds = Economy.rewardPerMinute(p), p.earned or 0, self.seconds
		act()
		one.count += 1
		one.minutes += ((p.earned or 0) - coins) / minute
		one.seconds += self.seconds - seconds
		changed()
	end

	------------------------------------------------------------ wings
	local function coinMult(wing)
		return Rules.wingCoins(p, wing)
	end
	local function byMult()
		local list = table.clone(p.wings)
		table.sort(list, function(a, b)
			local x, y = coinMult(a), coinMult(b)
			return if x ~= y then x > y else a.id < b.id
		end)
		return list
	end

	-- wears the best wing, joins three of a kind and shows the best six
	local function tidyWings()
		p.plot = {}
		local again = true
		while again do
			again = #Storage.deliver(p) > 0 -- won ones that found no room
			local groups = {}
			for _, wing in byMult() do
				local key = wing.wingType .. wing.stars .. if string.find(wing.id, "^stock") then wing.id else ""
				groups[key] = groups[key] or {}
				table.insert(groups[key], wing.id)
				if #groups[key] == 3 and wing.stars < C.maxStars then
					Rules.combine(p, groups[key], groups[key][1])
					self.combined += 1
					again = true
					break
				end
			end
		end
		local list = byMult()
		p.equippedWing = list[1].id
		for cube = 1, math.min(Rules.plotCubes(p), #list) do
			Rules.placeWing(p, cube, list[cube].id)
		end
		for _, wing in p.wings do
			p.book[Bonus.bookKey(wing.wingType, wing.mutation)] = true
		end
		changed()
	end

	-- What can be sold: the stock, and with `sells` every wing but the best six.
	local function forSale()
		local list, sum = {}, 0
		for _, wing in p.wings do
			local stock = string.find(wing.id, "^stock") ~= nil
			if ((stock and options.sellsStock) or (options.sells and not stock)) and not Storage.problem(p, wing) then
				table.insert(list, wing.id)
				sum += Storage.value(p, wing)
			end
		end
		return list, sum
	end
	local function sellWings(enough)
		for _, id in forSale() do
			if p.coins >= enough then
				break
			end
			self.wingsSold = (self.wingsSold or 0) + 1
			self.wingCoins = (self.wingCoins or 0) + assert(Storage.sell(p, id)).coins / M()
			spend(A.SELL_WING)
		end
		changed()
	end

	-- the evolution that gives a better wing than the worn one and could be paid now
	local function evolution()
		local sorted = byMult() -- the goal line also speaks of one that is better than the weakest on the plot
		local best, most = nil, coinMult(sorted[if options.obeys then math.min(Rules.plotCubes(p), #sorted) else 1])
		for _, wing in p.wings do
			local evo = Catalog.evolutions[wing.wingType]
			local after = if evo then coinMult({ wingType = evo.to, mutation = wing.mutation, stars = wing.stars }) else 0
			if evo and after > most and evo.coins <= math.min(p.coins, A.EVOLVE_MINUTES * M()) then
				local ok = true
				for id, n in evo.materials do
					ok = ok and (p.materials[id] or 0) >= n
				end
				for id, n in evo.minerals do
					ok = ok and (p.minerals[id] or 0) >= n
				end
				if ok then
					best, most = wing, after
				end
			end
		end
		return best
	end

	local function atLab()
		local wing = evolution()
		while wing do
			p.plot = {}
			assert(Rules.evolve(p, wing.id))
			spend(A.COUNTER)
			note(Catalog.wings[wing.wingType].name)
			tidyWings()
			wing = evolution()
		end
		for _, id in PLANET_IDS do
			while (p.fragments[id] or 0) >= C.fragmentsPerCraft and Rules.craft(p, id, luck("craft")()) do
				spend(A.COUNTER)
				tidyWings()
			end
		end
	end

	------------------------------------------------------------ the Star Recycler
	local wheel = { spins = 0, dust = 0, minutes = 0, wings = 0, fortune = nil :: number? }
	self.wheel = wheel
	local wheelRoll, visited = luck("wheel"), 0
	-- everything it takes: all wings that are neither shown, worn, a weapon nor the last of their kind
	local function useRecycler()
		visited = self.seconds
		local ids, left = {}, {}
		for _, wing in p.wings do
			left[wing.wingType] = (left[wing.wingType] or 0) + 1
		end
		local known = Recycler.wings(p)
		for _, wing in p.wings do
			if not known[wing.id].problem and left[wing.wingType] > 1 then
				left[wing.wingType] -= 1
				table.insert(ids, wing.id)
			end
		end
		if #ids > 0 then
			wheel.dust += assert(Recycler.put(p, ids)).dust
			wheel.wings += #ids
			spend(A.COUNTER + #ids * A.BUY_MORE)
		end
		while true do
			local before = M()
			local done
			if options.recycler.exchange then
				done = Recycler.swap(p, clock)
			else
				done = Recycler.spin(p, clock, wheelRoll(), wheelRoll(), wheelRoll())
			end
			if not done then
				break
			end
			spend(A.SPIN, true)
			wheel.spins += 1
			wheel.minutes += (done.given.coins or 0) / before
			if done.prize == "fortune" and done.given.wing then
				wheel.fortune = self.seconds / 60
				note("Fortune Wings")
			end
			if done.given.wing then
				tidyWings()
			end
			changed()
		end
	end

	------------------------------------------------------------ what to save for
	local LAST_GUARDIAN = Catalog.planets[PLANET_IDS[#PLANET_IDS]].boss
	local function mayAscend()
		return (p.defeatedSince[LAST_GUARDIAN] or 0) > 0
	end
	local function milestone()
		for _, id in PLANET_IDS do
			if not p.unlocked[id] then
				return { kind = "planet", id = id, price = Catalog.planets[id].unlockCost }
			end
		end
		return { kind = "ascension", price = Ascension.price(p.ascension) }
	end

	-- the best mutation bonus to be expected among so many new wings
	local function bestMutation(count)
		local sum, before, share = 0, 0, 0
		for _, id in Catalog.mutationOrder do
			share += Catalog.mutations[id].chance / 100
			local upTo = math.min(share, 1) ^ count
			sum += (upTo - before) * Catalog.mutations[id].coinMult
			before = upTo
		end
		return sum
	end

	-- The purchase that pays itself back first, if it brings the next planet nearer; else that planet.
	local function newGoal()
		local target = milestone()
		if options.obeys then
			return NextGoal.purchase(p) or target
		end
		local now = M()
		for _, kind in if p.pickaxe == "rusty" then {} else { "backpack", "blast" } do
			local level = (Catalog :: any)[kind].levels[p.upgrades[kind] + 1]
			if level and level.price <= A.LEVEL_MINUTES * now then
				return { kind = kind, id = kind, price = level.price }
			end
		end
		local best, bestTime = target, math.huge
		local function try(purchase, later)
			if later <= now then
				return
			end
			local price = purchase.price
			local payback = price / now + price / (later - now)
			if price / now + target.price / later < target.price / now and payback < bestTime then
				best, bestTime = purchase, payback
			end
		end
		local nextPickaxe = Catalog.pickaxeOrder[Catalog.pickaxes[p.pickaxe].order + 1]
		if nextPickaxe then
			local before = p.pickaxe
			p.pickaxe = nextPickaxe
			local later = M()
			p.pickaxe = before
			try({ kind = "pickaxe", id = nextPickaxe, price = Catalog.pickaxes[nextPickaxe].price }, later)
		end
		local level = Catalog.backpack.levels[p.upgrades.backpack + 1]
		if level then
			p.upgrades.backpack += 1
			local later = M()
			p.upgrades.backpack -= 1
			try({ kind = "backpack", id = "backpack", price = level.price }, later)
		end
		local worn = coinMult(Rules.findWing(p, p.equippedWing))
		for id, def in Catalog.wings do
			if def.source ~= "shop" then
				continue
			end
			-- one, or as many as give a wing with stars together with those of the kind that are there
			for stars = 0, if options.noSets then 0 else C.maxStars do
				local count, mutation = 3 ^ stars, 1
				for _, wing in p.wings do
					if wing.wingType == id then
						count -= if wing.stars < stars then 3 ^ wing.stars else count
						mutation = math.max(mutation, Catalog.mutations[wing.mutation].coinMult)
					end
				end
				if count >= 1 then
					-- one is bought for what it is sure to be; of several the best mutation stays
					mutation = math.max(mutation, if count > 1 then bestMutation(count) else 1)
					local bought = coinMult({ wingType = id, mutation = "normal", stars = stars }) * mutation
					try({ kind = "wing", id = id, price = count * def.price, count = count }, now * bought / worn)
				end
			end
		end
		return best
	end

	local function goal()
		currentGoal = currentGoal or newGoal()
		return currentGoal
	end

	------------------------------------------------------------ moving between places
	local function field()
		local list = nodes[planetId]
		if list then
			return list
		end
		list = {}
		-- a planet that is not built yet has the usual island, so Crystal's stands in for it
		local island = Layout.planets[planetId] or Layout.planets.crystal
		local planet = Catalog.planets[planetId]
		local function add(kind, pos, hidden)
			local id = planet.minerals[kind] or planet[kind]
			local mineral = Catalog.minerals[id]
			table.insert(list, {
				x = pos.x, z = pos.z, hidden = hidden, energy = kind == "energy", readyAt = 0,
				mineral = id,
				value = if mineral then mineral.value else 0,
				most = if mineral then mineral.health else planet.energyNodeHealth,
				respawn = if mineral then mineral.respawn else C.energyRespawn,
			})
		end
		for kind, places in island.nodes do
			for _, pos in places do
				add(kind, pos, false)
			end
		end
		for _, spot in island.spots do
			for _, node in spot.nodes do
				add(node.tier, node.pos, true)
			end
		end
		for _, region in if options.outlands == "none" then {} else island.regions do
			for tier, places in region.nodes do
				for _, pos in places do
					add(tier, pos, true)
				end
			end
		end
		for _, sight in if options.outlands == "none" or not island.wilds then {} else island.wilds.sights do
			for tier, places in sight.nodes do
				for _, pos in places do
					add(tier, pos, true)
				end
			end
		end
		local merchant = island.merchant.pos
		for _, node in list do
			-- a sale takes about 12 seconds of the way there and back; from the outlands one flies further
			node.sale = 12 + 2 * math.max(distance(node, merchant) - 200, 0) / C.speedCap
		end
		nodes[planetId] = list
		return list
	end
	local function island()
		return Layout.planets[planetId] or Layout.planets.crystal
	end

	-- Round the regions of the planet, for those who know the hidden spots: each pays when it is found, and its
	-- chest once.
	local function regionTour()
		if options.mineOnly or options.outlands == "none" or options.chests == "only" or not spotsOpen then
			return
		end
		-- once round, from the pad and back to it
		local from, studs, new = island().pad.pos, 0, 0
		for _, region in island().regions do
			if not RegionRules.isFound(p, region) then
				new += 1
				studs += distance(from, region.spot.chest)
				from = region.spot.chest
				assert(RegionRules.discover(p, region))
				assert(Rules.openChest(p, region.key, planetId, clock, chestLuck(), chestLuck()))
				changed()
			end
		end
		if new > 0 then
			studs += distance(from, island().pad.pos)
			spend(studs / wingSpeed() + new * A.REGION_STOP, true)
		end
	end

	local lastRound = 0
	local function chestRound()
		for _, spotId in { "cave", "lab", "deposit" } do
			p.discovered[planetId .. "_" .. spotId] = true
			Rules.openChest(p, planetId .. "_" .. spotId, planetId, clock, chestLuck(), chestLuck())
		end
		changed()
		spend(A.CHESTS, true)
		lastRound = self.seconds
	end

	local function goTo(id)
		if planetId == id then
			return
		end
		if been[id] then
			spend(A.PORTAL)
		else
			-- the first time there is no portal yet: cruise, which a wide planet pulls
			spend(FlightRules.tripSeconds(id, wingSpeed()) + A.LAND, true)
			been[id], p.places[id] = true, true
			if growth then
				Explore.openDriftChest(p, clock)
				changed()
			end
			note("reaches " .. Catalog.planets[id].name)
		end
		planetId = id
		at = island().pad.pos -- of the planet arrived at, so only after it is known
		regionTour()
	end
	local STATION = Layout.station.center
	local function goHome()
		if spaceAt then
			spend(distance(spaceAt, STATION) / wingSpeed(), true)
			spaceAt = nil
		end
		if planetId then
			spend(way({ x = island().pad.pos.x, z = island().pad.pos.z - 24 }))
			spend(A.PORTAL)
			planetId, at = nil, nil
		end
	end
	local function bestPlanet()
		local best, most = "crystal", 0
		for _, id in PLANET_IDS do
			if p.unlocked[id] then
				local rate = Economy.minedPerMinute(id, p.pickaxe, Rules.backpackCapacity(p))
				if rate > most then
					best, most = id, rate
				end
			end
		end
		return best
	end

	-- To the nearest Drift Chest that is not opened yet, as a server knows it for one session.
	local function openChest()
		noted("drift chest", function()
			if planetId then
				goHome()
			end
			local from, chest = spaceAt or STATION, nil
			local studs = math.huge
			for _, find in findsOfSpace("drift_chest") do
				local d = distance(from, find.pos)
				if d < studs and not opened[find.id] then
					chest, studs = find, d
				end
			end
			opened[chest.id] = true
			spend(studs / wingSpeed() + A.CHEST_STOP, true)
			spaceAt = chest.pos
			Explore.openDriftChest(p, clock)
		end)
		self.chests += 1
		if crew then
			crewWork("chest")
		end
	end

	------------------------------------------------------------ shops
	local function ascend()
		p.coins, p.minerals, p.energy, p.pickaxe = 0, {}, {}, "rusty"
		p.upgrades = { backpack = 0, blast = 0 }
		p.unlocked = { crystal = true }
		p.defeatedSince = {}
		p.ascension += 1
		note("ascends " .. p.ascension)
	end

	-- To the station and back to work, buying everything that can be paid.
	local function shopping()
		goHome()
		spend(A.STATION_WALK / A.WALK)
		if options.sells then
			sellWings(math.huge)
		end
		while true do
			local g = goal()
			if g.kind == "planet" and options.sellsStock and p.coins < g.price then
				sellWings(g.price)
			end
			if p.coins < g.price or (g.kind == "ascension" and not mayAscend()) then
				break
			end
			spend(A.COUNTER)
			if g.kind == "pickaxe" then
				assert(Rules.buyPickaxe(p, g.id))
				note(Catalog.pickaxes[g.id].name, true)
			elseif g.kind == "backpack" then
				assert(Rules.buyUpgrade(p, "backpack"))
				note("Backpack " .. Rules.backpackCapacity(p), true)
			elseif g.kind == "blast" then
				assert(Rules.buyUpgrade(p, "blast"))
				note("Blast " .. p.upgrades.blast, true)
			elseif g.kind == "wing" then
				local combined = self.combined
				for n = 1, g.count or 1 do
					if #p.wings >= Rules.wingLimit(p) then
						tidyWings()
					end
					assert(Rules.buyWing(p, g.id, luck("shop " .. g.id)()))
					spend(if n > 1 then A.BUY_MORE else 0)
				end
				tidyWings()
				spend((self.combined - combined) * A.COMBINE)
				note(Catalog.wings[g.id].name .. (if (g.count or 1) > 1 then " x" .. g.count else ""), true)
			elseif g.kind == "planet" then
				assert(Rules.unlockPlanet(p, g.id))
				note("buys " .. Catalog.planets[g.id].name, true)
			else
				ascend()
				if p.ascension >= (options.ascensions or 1) then
					self.done = true
					return
				end
			end
			changed()
		end
		atLab()
		if options.recycler then
			useRecycler()
			atLab() -- its fragments
		end
		if options.chests ~= "only" then
			goTo(bestPlanet())
		end
	end

	local function goalReached(coins)
		local g = goal()
		if g.kind == "planet" and options.sellsStock and coins < g.price then
			local _, sum = forSale() -- for the next planet
			coins += sum
		end
		return coins >= g.price and (g.kind ~= "ascension" or mayAscend())
	end

	-- What the laboratory would do now with what the player has.
	local function labWork(): boolean
		if evolution() then
			return true
		end
		for _, n in p.fragments do
			if n >= C.fragmentsPerCraft then
				return true
			end
		end
		return false
	end

	local function packWorth()
		local worth = 0
		for id, n in p.minerals do
			worth += Catalog.minerals[id].value * (n - Rules.kept(p, id))
		end
		multiplier = multiplier or Rules.coinMultiplier(p)
		return worth * multiplier
	end

	self.packWorth = packWorth

	local function sell()
		if not options.mineOnly and labWork() then
			shopping() -- the laboratory takes the minerals out of the backpack
			if self.done then
				return
			end
		end
		spend(way(island().merchant.pos))
		at = island().merchant.pos
		spend(A.COUNTER)
		self.mined += Rules.sellAll(p)
		changed()
		sold = true
		if not options.mineOnly and goalReached(p.coins) then
			shopping()
		end
	end

	------------------------------------------------------------ mining and guardians
	-- The node that pays most for the time it takes; a new player takes the nearest until the first sale.
	local function pick(energy)
		local power = Catalog.pickaxes[p.pickaxe].power
		local yield = Catalog.pickaxes[p.pickaxe].yield
		local capacity = Rules.backpackCapacity(p)
		local free = capacity - Rules.backpackCount(p)
		local best, bestScore, bestTime = nil, -1, 0
		local speed = wingSpeed()
		for _, node in field() do
			if node.energy == energy and (spotsOpen or not node.hidden) then
				local d = math.max(math.sqrt((node.x - at.x) ^ 2 + (node.z - at.z) ^ 2) - A.STAND, 0)
				local go = math.min(d / A.WALK, A.TAKE_OFF + d / speed)
				-- waiting for a mineral to come back is part of its price
				local seconds = math.max(go, (node.readyAt - self.seconds) * who.pace)
					+ math.ceil(node.most / power) * C.mineCooldown
				local score
				if energy or not sold then
					score = 1 / seconds
				elseif options.fragments then
					score = if node.hidden then 1 / seconds else 0
				else
					local gained = math.min(yield, free)
					-- the way to the merchant, shared by what fits
					score = gained * node.value / (seconds + gained / capacity * node.sale)
				end
				if score > bestScore then
					best, bestScore, bestTime = node, score, seconds
				end
			end
		end
		return best, bestTime
	end

	local function mine(energy)
		local node, seconds = pick(energy)
		spend(seconds)
		at = node
		-- somebody else had it in between: that costs the time until it is back once more
		local respawn = node.respawn
		while othersLuck() < A.OTHERS do
			respawn += node.respawn
		end
		node.readyAt = self.seconds + respawn
		if energy then
			Rules.addEnergy(p, planetId, 1)
		else
			local taken = assert(Rules.collectNode(p, node.mineral, fragmentLuck(), node.hidden))
			if crew then
				Rules.noteCrew(p, node.mineral, taken.gained, CrewRules.bonus(crew.beside) * crew.time)
				crewWork("mine")
			end
		end
	end

	local function fightSeconds()
		local power = 0
		for _, wing in Rules.gunSlots(p) do
			power = math.max(power, Rules.gunDamage(p, wing))
		end
		return Rules.bossHealth(Catalog.planets[planetId].boss, 1) / (power / A.GUN_RHYTHM * who.hit)
	end

	local function fight()
		local bossId = Catalog.planets[planetId].boss
		Rules.depositEnergy(p, planetId, C.energyToSummon)
		spend(A.FIGHT_EXTRA)
		local seconds = fightSeconds()
		spend(seconds, true)
		table.insert(self.fights, { bossId = bossId, seconds = seconds })
		local health = Catalog.bosses[bossId].health
		local rewards = Rules.splitRewards({ [1] = health }, health)
		local drops = luck("drop " .. bossId)
		local result = Rules.grantBossRewards(p, bossId, rewards[1], drops(), drops())
		changed()
		self.fromGuardians = (self.fromGuardians or 0) + result.coins
		if result.wing then
			local def = Catalog.wings[result.wing.wingType]
			if def.rarity ~= "common" then
				note("drop: " .. def.name .. " (" .. result.wing.mutation .. ")")
			end
			tidyWings()
		end
		lastFight = self.seconds
		at = island().arena.center
		if crew then
			crewWork("defeat")
		end
	end

	-- are there Drift Chests with the daily bonus left, and a first pickaxe already?
	local function chestsLeft()
		return p.pickaxe ~= "rusty" and (p.drift.day < Days.day(clock) or p.drift.count < Explore.DRIFT_BONUSES)
	end

	-- the lender wants it back after `lentFor` minutes
	local function giveBack()
		local index = nil
		for i, wing in p.wings do
			if wing.id == "lent" then
				index = i
			end
		end
		if index then
			table.remove(p.wings, index)
			tidyWings()
		end
	end

	------------------------------------------------------------ events, the Core, the crew, the hidden places
	-- The day outside goes on by whole days, so that everybody would play at the same hour. For what goes by the clock each
	-- session begins at another time of two hours.
	local shift, extra = 0, nil :: Gather.Event?
	local core: CoreRules.Core, coreAt = CoreRules.new(), 0
	local function serverNow(): number
		return clock + shift
	end

	-- Seconds that an event lasts: the Leviathan is shot down, by as many as there are, each doing their own part.
	local function lasts(kind: string): number
		if kind ~= "leviathan" then
			return heartSeconds(who.pace)
		end
		local damage = 100 * who.hit
		return LeviathanRules.HEALTH * math.min(1, damage * LeviathanRules.WINDOW / LeviathanRules.FULL) / damage
	end

	local function attend(event: Gather.Event)
		noted(event.kind, function()
			spend(event.startsAt + lasts(event.kind) - serverNow(), true)
			if event.kind == "leviathan" then
				local rolls = luck("leviathan")
				local given = LeviathanRules.pay(p, LeviathanRules.reward(p, true, rolls(), rolls(), rolls()))
				Spins.give(p, LeviathanRules.SPINS, "leviathan")
				if given.wing then
					tidyWings()
				end
			else
				for _ in StarHeartRules.STAGES do
					StarHeartRules.payPiece(p)
				end
				StarHeartRules.pay(p, luck("heart")() < 1 / A.HEART_PLAYERS)
				Spins.give(p, StarHeartRules.reward.spins, "star_heart")
			end
			spend(A.AFTER_EVENT, true)
		end)
	end

	-- The event to go to now, or nil.
	local function eventNow(): Gather.Event?
		local now = serverNow()
		local function fits(event): boolean
			return now >= event.startsAt - A.JOIN_EARLY and now <= event.startsAt + lasts(event.kind) - A.LEAST_THERE and GatherPaid.take(p, event.id)
		end
		if extra then
			if fits(extra) then
				local event = extra
				extra = nil
				return event
			end
			extra = if now >= (extra :: Gather.Event).endsAt then nil else extra
		end
		for kind, wanted in { leviathan = options.leviathan, star_heart = options.heart } do
			local coming = wanted and Gather.next(now - lasts(kind), kind)
			if coming and fits(coming) then
				return coming
			end
		end
		return nil
	end

	local PART = 1 / A.CORE_PLAYERS -- of the Core is what each gives
	local function coreRuns()
		local now = serverNow()
		core.filled = math.min(core.filled + (now - coreAt) / 60 / CoreRules.MINUTES * (1 - (if options.core == "free" then 0 else PART)), 1)
		coreAt = now
		if core.filled >= 1 and not extra and CoreRules.readyAt(core, now) <= now and Gather.extraAt(now) <= now then
			extra = Gather.extra("star_heart", now)
			CoreRules.called(core, now)
		end
	end
	-- With a full backpack to the station instead of the merchant. False if it is not worth it.
	local function toCore(): boolean
		local count = 0
		for _, id in CoreRules.givable(p) do
			count += CoreRules.spare(p, id)
		end
		if core.filled >= 1 or (core.shared[1] or 0) >= PART or not sold or count < A.CORE_LEAST * Rules.backpackCapacity(p) then
			return false
		end
		noted("core", function()
			local id = planetId
			goHome()
			spend(A.CORE_WALK / A.WALK + A.COUNTER)
			assert(CoreRules.give(core, p, 1, "", A.CORE_PLAYERS, serverNow()))
			goTo(id)
		end)
		return true
	end

	-- The crew's job of the day: what the others do is as much as this player does.
	local job, jobDay, jobCount = nil, -1, 0
	function crewWork(kind: string)
		if not crew.job then
			return
		end
		local today = Days.day(clock)
		if jobDay ~= today then
			job, jobDay, jobCount = CrewRules.job(today), today, 0
		end
		if kind == job.kind then
			jobCount += 1
			if jobCount * (1 + crew.beside) >= job.goal and p.crew.paid < today then
				p.crew.paid = today
				noted("crew job", function()
					Rewards.give(p, CrewRules.REWARD)
					Spins.give(p, 1, "crew")
				end)
			end
		end
	end

	-- Once round the four hidden places, with the finds that are there once.
	local toured = false
	local function tourPlaces()
		toured = true
		if planetId then
			goHome()
		end
		noted("places", function()
			local from = STATION
			local left = { "hollow_moon", "wingfall_graveyard", "long_silence", "whisper_nebula" }
			if options.wholeMap then
				table.move(PLANET_IDS, 2, #PLANET_IDS, 5, left)
			end
			while #left > 0 do -- always to the nearest one
				table.sort(left, function(a, b)
					return distance(from, Layout.places[a].center) > distance(from, Layout.places[b].center)
				end)
				local id = table.remove(left) :: string
				local center = Layout.places[id].center
				spend(distance(from, center) / wingSpeed() + (A.PLACE_STOP[id] or 0), true)
				from = center
				Explore.discover(p, id)
			end
			spend(distance(from, STATION) / wingSpeed() + A.LAND, true)
			for wreck = 1, 3 do
				Explore.searchWreck(p, wreck, clock, 1)
			end
			Explore.openVault(p, clock)
			Explore.claimWhisperAura(p)
			p.equippedAura = p.auras[#p.auras].id
		end)
		note("hidden places")
	end
	local function claimMap()
		for _, step in { 4, 12 } do
			if not p.mapRewards[tostring(step)] and Explore.mapCount(p) >= step then
				noted("map", function()
					Explore.claimMapReward(p, step)
					tidyWings()
				end)
			end
		end
	end

	local function work()
		if options.leviathan or options.heart or options.core then
			if options.heart then
				coreRuns() -- it calls Star Hearts for those who come to them
			end
			local event = eventNow()
			if event then
				attend(event)
				return
			end
		end
		if options.places and not toured and self.seconds >= options.places * 60 then
			tourPlaces()
			return
		end
		if options.places then
			claimMap()
		end
		if crew and crew.job and jobDay == Days.day(clock) and job.kind == "chest" and p.crew.paid < jobDay and p.pickaxe ~= "rusty" then
			openChest()
			return
		end
		if goalReached(p.coins) and not options.mineOnly then
			shopping()
			return
		end
		if options.recycler then
			local count, dust = Recycler.spins(p, clock)
			if count + dust > 0 and self.seconds - visited >= A.SPIN_TRIP * 60 then
				shopping()
				return
			end
		end
		if options.chests == "only" or (options.chests == "daily" and chestsLeft()) then
			openChest()
			return
		end
		if spaceAt then
			goHome()
			goTo(bestPlanet())
		end
		local due = not options.mineOnly and sold and self.seconds - lastFight >= who.fightEvery * 60
		if due and self.seconds > 8 * 60 and fightSeconds() <= A.FIGHT_LONGEST then
			if (p.energy[planetId] or 0) >= C.energyToSummon then
				fight()
			else
				mine(true)
			end
			return
		end
		local count = Rules.backpackCount(p)
		if options.core == true and count >= Rules.backpackCapacity(p) and not goalReached(p.coins + packWorth()) and toCore() then
			return
		end
		if count >= Rules.backpackCapacity(p) or (count > 0 and not options.mineOnly and goalReached(p.coins + packWorth())) then
			sell()
		else
			mine(false)
		end
	end

	------------------------------------------------------------ days
	local day = 0
	local function reward(minutes)
		earn(minutes * Economy.rewardPerMinute(p))
		self.given = (self.given or 0) + minutes
	end

	local function plotRate()
		local rate = 0
		for _, id in p.plot do
			rate += Economy.CUBE_SHARE * Economy.basePerMinute(p) * coinMult(Rules.findWing(p, id))
		end
		return rate
	end

	-- the ladder of the day, and the fragment for all three daily quests
	local function daily()
		local step = (day - 1) % 7 + 1
		reward(DAILY_COINS[step])
		local stage = bestPlanet()
		if step == 2 then
			p.auraPoints += 60
		elseif step == 3 then
			Rules.addEnergy(p, stage, 5)
		elseif step == 5 then
			p.fragments[stage] = (p.fragments[stage] or 0) + 1
		elseif step == 7 then
			local wing = Rewards.guardianWing(p, luck("ladder")(), luck("ladder")(), stage)
			Storage.win(p, wing.wingType, 0, wing.mutation)
			tidyWings()
		end
		if who.daily >= 3 then
			p.fragments[stage] = (p.fragments[stage] or 0) + 1
		end
	end

	local function startOfSession(away)
		if away > 0 and growth then
			Rules.offlinePay(p, clock)
			changed()
			earn(plotRate() * math.min(away / 60, Economy.PILE_MINUTES))
			spend(15)
		elseif away > 0 then
			Rules.offlinePay(p, clock)
		end
		if not options.mineOnly and options.chests ~= "only" and spotsOpen then
			goTo(bestPlanet())
			chestRound()
			regionTour()
		end
	end

	local function aurasFor(points)
		p.auraPoints += points
		local best = 1
		local worn = Rules.findAura(p, p.equippedAura)
		if worn then
			best = Catalog.auras[worn.auraType].coinMult
		end
		for _, id in { "venom_aura", "storm_aura", "frost_aura", "ember_aura" } do
			local def = Catalog.auras[id]
			if def.coinMult > best and p.auraPoints >= def.price then
				local aura = Rules.buyAura(p, id)
				p.equippedAura = aura.id
				changed()
				note(def.name)
				break
			end
		end
	end

	function self.run()
		local limit = (options.hours or 80) * 3600
		local session = who.minutes * 60 / who.sessions
		spend(A.FIRST_LOOK, true)
		local lastEnd = nil
		while not self.done and self.seconds < limit do
			day += 1
			for piece = 1, who.sessions do
				local away = if lastEnd then clock - lastEnd else 0
				opened, extra = {}, nil
				shift = math.floor(luck("hour")() * 7200)
				if options.heart or options.core then
					-- somewhere in its round: the others have filled it in its first MINUTES, then it waits for its hour
					local since = luck("core")() * CoreRules.REST
					core, coreAt = CoreRules.new(), serverNow()
					core.filled, core.calledAt = math.min(since / 60 / CoreRules.MINUTES, 1), serverNow() - since
				end
				if crew and crew.job then
					spend(A.CREW_MEET, true)
					crewWork("")
				end
				startOfSession(away)
				local ends = self.seconds + session
				local quests = if growth then 3 else 0
				local ladder = growth and piece == 1
				while self.seconds < ends and not self.done and self.seconds < limit do
					if not planetId and not spaceAt and options.chests ~= "only" then
						goTo(bestPlanet())
					end
					if options.lentFor and self.seconds >= options.lentFor * 60 then
						giveBack()
					end
					if not spotsOpen and self.seconds >= who.spotsAfter * 60 then
						spotsOpen = true
						if planetId then
							regionTour()
						end
					end
					if options.rounds and spotsOpen and planetId and self.seconds - lastRound >= A.ROUND then
						chestRound()
					end
					work()
					if ladder and self.seconds >= A.DAILY_AFTER * 60 then
						ladder = false
						daily()
					end
					-- the quests of the day end a third, two thirds and all the way through its play; what the last thing took
					-- longer than the session does not cost them
					while quests > 0 and piece == who.sessions and self.seconds > math.max(ends - session * quests / 3 * 0.9, A.DAILY_AFTER * 60) do
						quests -= 1
						reward(who.daily / 3 * QUEST_MINUTES)
						aurasFor(who.daily / 3 * QUEST_POINTS)
						if quests == 0 then
							reward(who.weekly * WEEKLY_MINUTES / A.WEEK)
						end
					end
				end
				Rules.markLeft(p, clock)
				lastEnd = clock
				clock += (86400 - who.minutes * 60) / who.sessions
				planetId, at, spaceAt = nil, nil, nil
				if self.done then
					break
				end
			end
		end
		self.days = day
		return self
	end

	return self
end

-- When something first happened, in minutes of play; nil if it did not.
local function when(player, what)
	for _, event in player.events do
		if event.what == what then
			return event.minutes
		end
	end
	return nil
end

---------------------------------------------------------------- M at a stage
-- Coins a minute of an hour (or more) of nothing but mining and selling, no multiplier.
local function measure(planetId, pickaxeId, level, hours)
	local player = newPlayer("normal", { mineOnly = true, growth = false, hours = hours, seed = 3 })
	local p = player.profile
	for _, id in PLANET_IDS do
		p.unlocked[id] = Catalog.planets[id].order <= Catalog.planets[planetId].order or nil
	end
	p.pickaxe = pickaxeId
	p.upgrades.backpack = level
	player.run()
	-- a big backpack may not have been full once: what is in it counts too
	return (player.mined + player.packWorth()) / (player.seconds / 60)
end

-- planet, pickaxe, backpack level, a wing usual there; the first on each planet: what one arrives with
local STAGES = {
	{ "crystal", "rusty", 0, "starter" },
	{ "crystal", "iron", 1, "starter" },
	{ "crystal", "steel", 2, "mechanical" },
	{ "crystal", "plasma", 3, "crystal_wings" },
	{ "volcanic", "plasma", 3, "crystal_wings" },
	{ "volcanic", "magma_drill", 4, "inferno" },
	{ "volcanic", "star_forge", 4, "hellfire" },
	{ "volcanic", "obsidian_forge", 5, "hellfire" },
	{ "volcanic", "lava_forge", 5, "hellfire" },
	{ "frozen", "lava_forge", 5, "hellfire" },
	{ "frozen", "frost_cutter", 6, "absolute_zero" },
	{ "frozen", "blizzard_cutter", 7, "absolute_zero" },
	{ "frozen", "glacier_cutter", 7, "absolute_zero" },
	{ "frozen", "aurora_cutter", 8, "absolute_zero" },
	{ "toxic", "aurora_cutter", 8, "absolute_zero" },
	{ "toxic", "acid_drill", 9, "pandemic" },
	{ "toxic", "slime_drill", 9, "pandemic" },
	{ "toxic", "venom_drill", 10, "pandemic" },
	{ "toxic", "plague_drill", 10, "pandemic" },
	{ "toxic", "mutant_drill", 11, "pandemic" },
	{ "celestial", "mutant_drill", 11, "pandemic" },
	{ "celestial", "nova_hammer", 12, "supernova" },
	{ "celestial", "comet_hammer", 13, "supernova" },
	{ "celestial", "eclipse_hammer", 13, "supernova" },
	{ "celestial", "supernova_hammer", 14, "supernova" },
}

---------------------------------------------------------------- report
local function hours(minutes)
	return if minutes then string.format("%.1f h", minutes / 60) else "-"
end

local function median(list)
	table.sort(list)
	return list[math.ceil(#list / 2)]
end

local SEEDS = 15
-- The median time of a step over several players; those who never got there count as longest.
local function medianWhen(players, what)
	local list = {}
	for _, player in players do
		table.insert(list, when(player, what) or math.huge)
	end
	local m = median(list)
	return if m < math.huge then m else nil
end

local function many(kind, options, seeds, first)
	local players = {}
	for seed = first or 1, (first or 1) + (seeds or SEEDS) - 1 do
		local own = table.clone(options)
		own.seed = seed * 101
		table.insert(players, newPlayer(kind, own).run())
	end
	return players
end

local function planetTimes(players)
	local times = {}
	for i = 2, #PLANET_IDS do
		times[i - 1] = medianWhen(players, "buys " .. Catalog.planets[PLANET_IDS[i]].name)
	end
	return times
end

-- The worn wing's power and the blast level a normal player has on arrival and later on each planet.
local GUARDIAN_POWER = {
	crystal = { { "mechanical", 0 }, { "crystal_wings", 2 } },
	volcanic = { { "crystal_wings", 3 }, { "inferno", 4 } },
	frozen = { { "hellfire", 4 }, { "frozen", 6 } },
	toxic = { { "absolute_zero", 6 }, { "venom", 8 } },
	celestial = { { "pandemic", 9 }, { "starlight", 11 } },
}

-- Seconds in which so many such players shoot the guardian down; at: an entry of GUARDIAN_POWER.
local function shooting(bossId: string, at: { any }, players: number): number
	local bonus = if at[2] > 0 then Catalog.blast.levels[at[2]].bonus else 0
	return Rules.bossHealth(bossId, players) / (players * Catalog.wings[at[1]].power * (1 + bonus) / A.GUN_RHYTHM * PLAYERS.normal.hit)
end

local function guardians()
	print("\nGuardians: seconds of shooting for a normal player on arrival and later; four such players")
	for _, planetId in PLANET_IDS do
		local bossId = Catalog.planets[planetId].boss
		local line = {}
		for _, at in GUARDIAN_POWER[planetId] do
			table.insert(line, string.format("%s, blast %d: %d s, four %d s", at[1], at[2], shooting(bossId, at, 1), shooting(bossId, at, 4)))
		end
		print(string.format("%-15s health %d, for four %d   %s", bossId, Rules.bossHealth(bossId, 1), Rules.bossHealth(bossId, 4), table.concat(line, ";  ")))
	end
end

-- How many times M one purchase gives: every pickaxe and backpack level within its planet's stage, and
-- every planet at the pickaxe one arrives with.
local function jumps()
	local list = {}
	local function capacity(level)
		return if level > 0 then Catalog.backpack.levels[level].capacity else Catalog.backpack.base
	end
	for i = 2, #STAGES do
		local a, b = STAGES[i - 1], STAGES[i]
		local before = Economy.minedPerMinute(a[1], a[2], capacity(a[3]))
		if a[1] ~= b[1] then
			table.insert(list, { kind = "planet", id = b[1], times = Economy.minedPerMinute(b[1], a[2], capacity(a[3])) / before })
		else
			table.insert(list, { kind = "pickaxe", id = b[2], times = Economy.minedPerMinute(a[1], b[2], capacity(a[3])) / before })
			if b[3] > a[3] then
				table.insert(list, { kind = "backpack", id = tostring(b[3]), times = Economy.minedPerMinute(a[1], a[2], capacity(b[3])) / before })
			end
		end
	end
	return list
end

-- For each step from the first planet on (to the ascension at last): the most minutes of play between two purchases for
-- Coins, the planets themselves among them. `each`: called with every purchase in between and the minutes since the step began.
local function spansOf(player, each: ((number, string, number) -> ())?): { number }
	local steps, step, began, last, most = {}, 1, 0, 0, 0
	for _, event in player.events do
		local ends = string.find(event.what, "^buys ") ~= nil or event.what == "ascends 1"
		if not (event.bought or ends) then
			continue
		end
		most = math.max(most, event.minutes - last)
		last = event.minutes
		if ends then
			steps[step] = most
			step, began, most = step + 1, event.minutes, 0
		elseif each then
			each(step, event.what, event.minutes - began)
		end
	end
	return steps
end

local function meanSpans(players): { number }
	local sums = {}
	for _, player in players do
		for step, minutes in spansOf(player) do
			sums[step] = (sums[step] or 0) + minutes / #players
		end
	end
	return sums
end

local function spans(kind, seeds)
	local players = many(kind, { hours = 120 }, seeds)
	local longest, bought = meanSpans(players), {}
	for _, player in players do
		spansOf(player, function(step, what, minutes)
			bought[step] = bought[step] or {}
			local one = bought[step][what] or { count = 0, minutes = 0 }
			bought[step][what] = one
			one.count += 1
			one.minutes += minutes
		end)
	end
	for step, planetId in PLANET_IDS do
		print(string.format("%-10s %3.0f min at most without a purchase (the mean of %d players)", planetId, longest[step], #players))
		local list = {}
		for what, one in bought[step] or {} do
			if one.count >= #players / 5 then -- not the odd sets of wings
				table.insert(list, { what = what, share = one.count / #players, minutes = one.minutes / one.count })
			end
		end
		table.sort(list, function(a, b)
			return a.minutes < b.minutes
		end)
		for _, one in list do
			print(string.format("    %5.0f min  %-22s %3.0f %% of them", one.minutes, one.what, one.share * 100))
		end
	end
end

local function report()
	for _, growth in { true, false } do
		print(if growth then "\nWith the rewards of the growth design" else "\nMining, guardians and chests alone")
		for _, kind in { "casual", "normal", "keen" } do
			local players = many(kind, { growth = growth, hours = 120 }, SEEDS)
			local line = { string.format("%-7s Iron %.1f min", kind, medianWhen(players, "Iron Pickaxe") or 0 / 0) }
			local before = 0
			for i, t in planetTimes(players) do
				table.insert(line, string.format("%s %s (+%s)", PLANET_IDS[i + 1], hours(t), hours(t and t - before)))
				before = t or before
			end
			local t = medianWhen(players, "ascends 1")
			table.insert(line, string.format("ascension %s (+%s)", hours(t), hours(t and t - before)))
			print(table.concat(line, "  "))
		end
	end
	print("\nM without wing, Coins a minute: simulated, Economy")
	for _, stage in STAGES do
		local simulated = measure(stage[1], stage[2], stage[3], 4)
		local capacity = if stage[3] > 0 then Catalog.backpack.levels[stage[3]].capacity else Catalog.backpack.base
		local model = Economy.minedPerMinute(stage[1], stage[2], capacity)
		local worn = model * Catalog.wings[stage[4]].coinMult
		print(string.format("%-10s %-12s pack %-5d %-8s %-8s %.2f   with %s %s", stage[1], stage[2], capacity,
			Format.short(simulated), Format.short(model), model / simulated, stage[4], Format.short(worn)))
	end
	print("\nTimes M by one purchase")
	for _, jump in jumps() do
		print(string.format("%-9s %-12s %.1f", jump.kind, jump.id, jump.times))
	end
	guardians()
end

-- An hour from one find of a kind to the nearest next one: how many. `load`: so many fill the backpack,
-- then the way leads over the merchant of the first planet.
local function tour(kind, speed, stop, respawn, load)
	local at, seconds, count = Layout.station.center, 0, 0
	local merchant = Layout.planets.crystal.merchant.pos
	local readyAt = {}
	while true do
		local best, arrives = nil, math.huge
		for _, find in findsOfSpace(kind) do
			local t = math.max(seconds + distance(at, find.pos) / speed, readyAt[find.id] or 0)
			if t < arrives then
				best, arrives = find, t
			end
		end
		seconds = arrives + stop
		if seconds > 3600 then
			return count
		end
		count += 1
		at, readyAt[best.id] = best.pos, seconds + respawn
		if load and count % load == 0 then
			seconds += distance(at, merchant) / speed + A.COUNTER
			at = merchant
		end
	end
end

-- What a minute of such a tour pays, in minutes of M. After the daily bonus, without a wing's speed limit.
local TOUR_SPEEDS = { 60, 80, 100, C.speedCap }
local function chestTours()
	local list = {}
	for _, speed in TOUR_SPEEDS do
		local count = tour("drift_chest", speed, A.CHEST_STOP, math.huge)
		local p = Profile.new()
		p.pickaxe = "nova_hammer" -- a large M, so that whole Coins do not matter
		p.drift = { day = 1, count = Explore.DRIFT_BONUSES }
		local each = Explore.openDriftChest(p, 86400) / Economy.activePerMinute(p)
		table.insert(list, { speed = speed, count = count, perMinute = count * each / 60 })
	end
	return list
end

-- The first pickaxe (minutes), then hours for each planet and the ascension, each from the step before.
local CHECKED = 41 -- players
local function measured(first)
	local players = many("normal", { hours = 60 }, CHECKED, first)
	local result = { firstPickaxe = medianWhen(players, "Iron Pickaxe"), planets = {} }
	local before = "Iron Pickaxe"
	-- the mean: over 41 players the median of a step jumps by a quarter from one set of seeds to the next
	local function lasted(what)
		local sum = 0
		for _, player in players do
			local from, to = when(player, before), when(player, what)
			sum += if from and to then (to - from) / 60 else 1e9
		end
		before = what
		return sum / #players
	end
	for i = 2, #PLANET_IDS do
		result.planets[i - 1] = lasted("buys " .. Catalog.planets[PLANET_IDS[i]].name)
	end
	result.ascension = lasted("ascends 1")
	result.spans = meanSpans(players)
	return result
end

-- What `check` measures, for several sets of players: how near each number comes to its limits by luck.
local function sets(n)
	local rows, order = {}, {}
	local function add(name, value)
		if not rows[name] then
			rows[name] = {}
			table.insert(order, name)
		end
		table.insert(rows[name], value)
	end
	for set = 0, n - 1 do
		local result = measured(1 + set * CHECKED)
		for i, h in result.planets do
			add(PLANET_IDS[i + 1] .. " h", h)
			if i > 1 then
				add(PLANET_IDS[i + 1] .. " / " .. PLANET_IDS[i], h / result.planets[i - 1])
			end
		end
		add("ascension h", result.ascension)
	end
	for _, name in order do
		local list, sum = rows[name], 0
		table.sort(list)
		for _, v in list do
			sum += v
		end
		print(string.format("%-20s mean %5.2f   %.2f to %.2f", name, sum / #list, list[1], list[#list]))
	end
end

local function check()
	local result: any = measured()
	result.stages, result.jumps = {}, jumps()
	for _, stage in STAGES do
		local capacity = if stage[3] > 0 then Catalog.backpack.levels[stage[3]].capacity else Catalog.backpack.base
		table.insert(result.stages, {
			name = stage[1] .. " " .. stage[2],
			simulated = measure(stage[1], stage[2], stage[3], 4),
			model = Economy.minedPerMinute(stage[1], stage[2], capacity),
		})
	end
	result.tours = chestTours()
	result.guardians = {}
	for planetId, at in GUARDIAN_POWER do
		result.guardians[planetId] = shooting(Catalog.planets[planetId].boss, at[1], 1)
	end
	print(serde.encode("json", result))
end

local function diary(kind, seed, growth, ascensions)
	local player = newPlayer(kind, { seed = seed, hours = 300, growth = growth, ascensions = ascensions }).run()
	for _, event in player.events do
		print(string.format("%8.1f min  day %-3d %s", event.minutes, math.floor(event.day) + 1, event.what))
	end
	local sums = {}
	for _, f in player.fights do
		local s = sums[f.bossId] or { n = 0, seconds = 0 }
		sums[f.bossId] = s
		s.n += 1
		s.seconds += f.seconds
	end
	for id, s in sums do
		print(id, s.n .. " fights", math.floor(s.seconds / s.n) .. " s")
	end
	print("mined " .. Format.short(player.mined), "guardians " .. Format.short(player.fromGuardians or 0), "most Coins " .. Format.short(player.most))
end

-- What the goal line says to one player: { text, from, to } in minutes of play.
local function goalsOf(kind, seed, rounds, hours)
	local player = newPlayer(kind, { seed = seed, hours = hours, ascensions = rounds, careless = true, goals = true, obeys = true }).run()
	for i, goal in player.goals do
		goal.to = if player.goals[i + 1] then player.goals[i + 1].from else player.seconds / 60
	end
	return player.goals, player
end

local function goals(kind, seed, rounds)
	for _, goal in goalsOf(kind, seed, rounds or 2, 60) do
		print(string.format("%8.1f min  for %6.1f  %s", goal.from, goal.to - goal.from, (string.gsub(goal.text, "^(.-): 88.8Qa of", "%1:"))))
	end
end

-- The first ascension step by step: hours each took a normal player, with the lucky and the unlucky fifth.
local function steps(kind, seeds)
	local players = many(kind, { hours = 120 }, seeds)
	local names = { "Iron Pickaxe" }
	for i = 2, #PLANET_IDS do
		table.insert(names, "buys " .. Catalog.planets[PLANET_IDS[i]].name)
	end
	table.insert(names, "ascends 1")
	local last = nil
	for _, name in names do
		local list = {}
		for _, player in players do
			local t, before = when(player, name), if last then when(player, last) else 0
			table.insert(list, if t and before then (t - before) / 60 else math.huge)
		end
		table.sort(list)
		print(string.format("%-24s %6.2f h   (%.2f to %.2f)", name, median(list), list[math.ceil(#list / 5)], list[math.ceil(#list * 4 / 5)]))
		if name ~= "Iron Pickaxe" then
			last = name
		end
	end
end

-- The mean hours of each step without the outlands and with them; first for
-- somebody who mines, then for one who opens the chests again whenever they are full.
local function outlands(kind, seeds)
	local names = { "Iron Pickaxe" }
	for i = 2, #PLANET_IDS do
		table.insert(names, "buys " .. Catalog.planets[PLANET_IDS[i]].name)
	end
	table.insert(names, "ascends 1")
	local plain = {}
	for _, which in { "none", "now" } do
		for _, rounds in { false, true } do
			local players = many(kind, { hours = 120, outlands = which, rounds = rounds }, seeds)
			local means, line, most = {}, {}, 0
			for n, name in names do
				local sum = 0
				for _, player in players do
					sum += (when(player, name) or math.huge) / 60 / #players
				end
				means[n] = sum
				local change = if plain[rounds] then (sum / plain[rounds][n] - 1) * 100 else 0
				most = math.max(most, math.abs(change))
				line[n] = string.format("%s %.2f h (%+.1f %%)", string.gsub(string.gsub(name, "buys ", ""), " Planet", ""), sum, change)
			end
			plain[rounds] = plain[rounds] or means
			print(string.format("%-4s %-7s", which, if rounds then "rounds" else "") .. table.concat(line, "  ") .. string.format("  most %.1f %%", most))
		end
	end
end

-- Players who look for a short cut, beside the normal one: hours of play until each step.
local EVERYTHING = { chests = "daily", leviathan = true, heart = true, core = true, crew = true, recycler = {} }
local function everything(more)
	local options: any = table.clone(EVERYTHING)
	for key, value in more do
		options[key] = value
	end
	return options
end
local TRICKS = {
	{ "normal", {} },
	{ "buys no wings to combine", { noSets = true } },
	{ "the day's 5 Drift Chests first", { chests = "daily" } },
	{ "only Drift Chests, never mines", { chests = "only" } },
	{ "lent Phoenix", { lent = { wingType = "phoenix", mutation = "normal", stars = 0 } } },
	{ "lent Supernova", { lent = { wingType = "supernova", mutation = "normal", stars = 0 } } },
	{ "lent Supernova, Corrupted, 3 stars", { lent = { wingType = "supernova", mutation = "corrupted", stars = 3 } } },
	{ "the same, only on day one", { lent = { wingType = "supernova", mutation = "corrupted", stars = 3 }, lentFor = 60 } },
	{ "lent Galaxy, Corrupted, 3 stars", { lent = { wingType = "galaxy", mutation = "corrupted", stars = 3 } } },
	{ "never touches a lock", { careless = true } },
	{ "bought the Nebula Wings at the start", { nebula = true } },
	{ "lent Void, Corrupted, 3 stars", { lent = { wingType = "void", mutation = "corrupted", stars = 3 } } },
	{ "sells every wing but the best six", { sells = true } },
	{ "mines for fragments in the wilds", { fragments = true } },
	{ "round the chests every ten minutes", { rounds = true } },
	{ "three idle crewmates always beside", { crew = { beside = 3, time = 1 } } },
	{ "every Star Heart, fills no Core", { heart = true, core = "free" } },
	{ "Whisper Nebula at 10 minutes", { places = 10 } },
	{ "the whole map at 30 minutes", { places = 30, wholeMap = true } },
	{ "three visits of 7 minutes a day", { who = { minutes = 21, sessions = 3 } } },
	{ "everything", everything({}) },
	{ "everything, idle crew, free Core", everything({ crew = { beside = 3, time = 1, job = true }, core = "free" }) },
	{ "everything, wheel by exchange", everything({ recycler = { exchange = true } }) },
	{ "everything, places, hidden spots only", everything({ fragments = true, places = A.PLACES_AFTER }) },
	-- wings that were kept through an ascension
	{ "6 Voids", { stock = "void", stocked = 6 } },
	{ "45 Voids, sells them for planets", { stock = "void", stocked = 45, sellsStock = true } },
	{ "6 Supernovas", { stock = "supernova", stocked = 6 } },
	{ "45 Supernovas, sells them", { stock = "supernova", stocked = 45, sellsStock = true } },
	{ "6 Ember", { stock = "ember", stocked = 6 } },
	{ "45 Ember, sells them", { stock = "ember", stocked = 45, sellsStock = true } },
	-- with the storage pass: 120 wings
	{ "pass, 6 Voids", { stock = "void", stocked = 6, pass = true } },
	{ "pass, 105 Voids, sells them", { stock = "void", stocked = 105, sellsStock = true, pass = true } },
	{ "pass, 6 Supernovas", { stock = "supernova", stocked = 6, pass = true } },
	{ "pass, 105 Supernovas, sells them", { stock = "supernova", stocked = 105, sellsStock = true, pass = true } },
	{ "pass, 6 Ember", { stock = "ember", stocked = 6, pass = true } },
	{ "pass, 105 Ember, sells them", { stock = "ember", stocked = 105, sellsStock = true, pass = true } },
}
local function tricks(seeds, only)
	for i, trick in TRICKS do
		if only and i ~= only then
			continue
		end
		local options = table.clone(trick[2])
		options.hours = 60
		local players = many("normal", options, seeds)
		local line = { string.format("%-36s Iron %4.1f min", trick[1], medianWhen(players, "Iron Pickaxe") or 0 / 0) }
		for n, t in planetTimes(players) do
			table.insert(line, PLANET_IDS[n + 1] .. " " .. (if t then string.format("%.2f h", t / 60) else "-"))
		end
		table.insert(line, "ascension " .. hours(medianWhen(players, "ascends 1")))
		local days = 0
		for _, player in players do
			days += player.days / #players
		end
		table.insert(line, string.format("%.0f days", days))
		print(table.concat(line, "  "))
	end
end

---------------------------------------------------------------- the features beside the core of the game
-- "core" is who the prices are made for: mines, flies, fights, shops, evolves, and takes what comes to anybody who does that
-- (the day's reward and quests, the plot). Each other row is the same player with one thing more, or with all of them.
local CORE = { outlands = "none" }
local FEATURES = {
	{ id = "core" },
	{ id = "lands", { outlands = "built" } },
	{ id = "chests", { chests = "daily" } },
	{ id = "leviathan", { leviathan = true } },
	{ id = "heart", { heart = true } },
	{ id = "station", { heart = true, core = true } },
	{ id = "crew", { crew = true } },
	{ id = "recycler", { recycler = {} } },
	{ id = "events", { leviathan = true, heart = true, core = true, recycler = {} } },
	{ id = "places", { places = A.PLACES_AFTER } },
	{ id = "all", { outlands = "built", chests = "daily", leviathan = true, heart = true, core = true, crew = true, recycler = {} } },
	{ id = "all_places", { outlands = "built", chests = "daily", leviathan = true, heart = true, core = true, crew = true, recycler = {}, places = A.PLACES_AFTER } },
	{ id = "friends", { friends = 2 } },
}
local STEPS = {}
for n = 2, #PLANET_IDS do
	table.insert(STEPS, { name = PLANET_IDS[n], what = "buys " .. Catalog.planets[PLANET_IDS[n]].name })
end
table.insert(STEPS, { name = "ascension", what = "ascends 1" })

local function optionsOf(id: string)
	for _, row in FEATURES do
		if row.id == id then
			local options = table.clone(CORE)
			for key, value in row[1] or {} do
				options[key] = value
			end
			options.hours = 90
			return options
		end
	end
	error("no such row: " .. id)
end

-- Players of one row, as JSON: { { times = minutes of play to each step, days, paid, wheel } }.
local function played(kind, id, first, count)
	local list = {}
	for _, player in many(kind, optionsOf(id), count, first) do
		local times = {}
		for n, step in STEPS do
			times[n] = when(player, step.what) or player.seconds / 60
		end
		table.insert(list, { times = times, days = player.days, hours = player.seconds / 3600, paid = player.paid, wheel = player.wheel })
	end
	return list
end

-- The same, played in processes of their own, two at a time and with little weight: { [kind .. id] = players }. While the
-- file named in ECONOMY_PAUSE is there, no new one starts.
local AT_ONCE, EACH = 2, 10
local function playAll(kinds, ids, count)
	local jobs, out, running = {}, {}, 0
	for _, kind in kinds do
		for _, id in ids do
			out[kind .. id] = {}
			for first = 1, count, EACH do
				table.insert(jobs, { kind = kind, id = id, first = first, count = math.min(EACH, count - first + 1) })
			end
		end
	end
	local at, failed = 1, nil
	for _ = 1, AT_ONCE do
		running += 1
		task.spawn(function()
			while jobs[at] and not failed do
				while process.env.ECONOMY_PAUSE and fs.isFile(process.env.ECONOMY_PAUSE) do
					task.wait(5)
				end
				local job = jobs[at]
				if not job then
					break
				end
				at += 1
				local run = process.exec("nice", {
					"-n", "10", "lune", "run", "tools/economy.luau", "played", job.kind, job.id, tostring(job.first), tostring(job.count),
				})
				if not run.ok then
					failed = run.stderr
					break
				end
				for i, player in serde.decode("json", run.stdout) do
					out[job.kind .. job.id][job.first + i - 1] = player
				end
			end
			running -= 1
		end)
	end
	while running > 0 do
		task.wait(0.1)
	end
	if failed then
		error(failed, 0)
	end
	return out
end

-- How much sooner (below 0) `players` get to step n than `others` with the same luck: { mean of all / mean of all - 1, and one
-- standard error of it }.
local function sooner(players, others, n)
	local a, b = 0, 0
	for i, player in players do
		a += player.times[n]
		b += others[i].times[n]
	end
	local ratio, spread = a / b, 0
	for i, player in players do
		spread += (player.times[n] - ratio * others[i].times[n]) ^ 2
	end
	return ratio - 1, math.sqrt(spread / math.max(#players - 1, 1) / #players) / (b / #players)
end

local function features(count, kinds, ids)
	local all = playAll(kinds, ids, count)
	for _, kind in kinds do
		local core = all[kind .. "core"]
		print(`\n{kind}, {count} players each: hours of play to each step; how much sooner than "core", with one standard error`)
		for _, id in ids do
			local players = all[kind .. id]
			local line, days = { string.format("%-10s", id) }, 0
			for n, step in STEPS do
				local sum = 0
				for _, player in players do
					sum += player.times[n] / 60 / count
				end
				if id == "core" then
					table.insert(line, string.format("%s %6.2f h        ", string.sub(step.name, 1, 5), sum))
				else
					local change, chance = sooner(players, core, n)
					table.insert(line, string.format("%6.2f %+5.1f %%±%.1f  ", sum, change * 100, chance * 100))
				end
			end
			for _, player in players do
				days += player.days / count
			end
			table.insert(line, string.format("%.0f days", days))
			print(table.concat(line, " "))
			-- what each thing paid: how often an hour of play, for how long, and how much
			local names, hoursPlayed, fortune, spins = {}, 0, 0, 0
			for _, player in players do
				hoursPlayed += player.hours
				spins += player.wheel.spins
				fortune += if player.wheel.fortune then 1 else 0
				for name, one in player.paid do
					names[name] = names[name] or { count = 0, minutes = 0, seconds = 0 }
					for key, value in one do
						names[name][key] += value
					end
				end
			end
			local parts = {}
			for name, one in names do
				table.insert(parts, string.format("%s %.2f/h, %.1f M in %.1f min", name, one.count / hoursPlayed, one.minutes / one.count, one.seconds / 60 / one.count))
			end
			table.sort(parts)
			if spins > 0 then
				table.insert(parts, string.format("%.2f spins/h, Fortune %d %%", spins / hoursPlayed, fortune / count * 100))
			end
			if #parts > 0 then
				print("             " .. table.concat(parts, "; "))
			end
		end
	end
end

-- { steps = { { name, hours, sooner } }, paid = { [name] = minutes of M for a minute of its time } }, in this process.
local function goalCheck(count)
	local core, all = played("normal", "core", 1, count), played("normal", "all", 1, count)
	local result = { steps = {}, paid = {} }
	for n, step in STEPS do
		local sum = 0
		for _, player in core do
			sum += player.times[n] / 60 / count
		end
		result.steps[n] = { name = step.name, hours = sum, sooner = -(sooner(all, core, n)) }
	end
	for _, name in { "leviathan", "star_heart" } do
		local minutes, seconds = 0, 0
		for _, player in all do
			minutes += player.paid[name].minutes
			seconds += player.paid[name].seconds
		end
		result.paid[name] = minutes / (seconds / 60)
	end
	print(serde.encode("json", result))
end

local function finds()
	print("Drift Chests after the daily bonus: an hour from one to the nearest next, in M a minute")
	for _, t in chestTours() do
		print(string.format("%3d studs/s: %3d chests, %.2f M", t.speed, t.count, t.perMinute))
	end
	print("\nStar Ore the same way, back after 300 s, sold on Crystal, with the usual wing of the stage")
	for _, stage in STAGES do
		local pickaxe, mineral = Catalog.pickaxes[stage[2]], Catalog.minerals[Catalog.planets[stage[1]].minerals.uncommon]
		local capacity = if stage[3] > 0 then Catalog.backpack.levels[stage[3]].capacity else Catalog.backpack.base
		local count = tour("star_ore", Catalog.wings[stage[4]].speed,
			2 + math.ceil(mineral.health / pickaxe.power) * C.mineCooldown, 300, capacity // pickaxe.yield)
		print(string.format("%-10s %-12s %3d ores, %.2f M", stage[1], stage[2], count,
			count * pickaxe.yield * mineral.value / 60 / Economy.minedPerMinute(stage[1], stage[2], capacity)))
	end
	local p, ship = Profile.new(), Layout.places.long_silence
	p.pickaxe = "nova_hammer"
	local worth = Explore.openVault(p, 1e9).coins / Economy.activePerMinute(p)
	local wait = 60
	while not Explore.openVault(p, 1e9 + wait) do
		wait += 60
	end
	print(string.format("\nVault: %.0f M every %d minutes, %.2f M a minute for somebody who waits there; %.1f minutes of flight each way",
		worth, wait / 60, worth / (wait / 60), distance(ship.center, Layout.station.center) / 90 / 60))
end

local mode = process.args[1]
if mode == nil then
	report()
elseif mode == "check" then
	check()
elseif mode == "steps" then
	steps(process.args[2] or "normal", tonumber(process.args[3]) or 25)
elseif mode == "spans" then
	spans(process.args[2] or "normal", tonumber(process.args[3]) or CHECKED)
elseif mode == "sets" then
	sets(tonumber(process.args[2]) or 9)
elseif mode == "tricks" then
	tricks(tonumber(process.args[2]) or 15, tonumber(process.args[3]))
elseif mode == "outlands" then
	outlands(process.args[2] or "normal", tonumber(process.args[3]) or 41)
elseif mode == "features" then
	local ids = {}
	for _, row in FEATURES do
		table.insert(ids, row.id)
	end
	local chosen = process.args[4] and string.split(process.args[4], ",")
	if chosen and chosen[1] ~= "core" then
		table.insert(chosen, 1, "core")
	end
	features(tonumber(process.args[2]) or 40, string.split(process.args[3] or "casual,normal,keen", ","), chosen or ids)
elseif mode == "goal" then
	goalCheck(tonumber(process.args[2]) or 40)
elseif mode == "played" then
	print(serde.encode("json", played(process.args[2], process.args[3], tonumber(process.args[4]) or 1, tonumber(process.args[5]) or 1)))
elseif mode == "finds" then
	finds()
elseif mode == "goals" then
	goals(process.args[2] or "normal", tonumber(process.args[3]) or 1, tonumber(process.args[4]))
elseif PLAYERS[mode] then
	diary(mode, tonumber(process.args[2]) or 1, process.args[3] ~= "alone", tonumber(process.args[4]))
else
	error("unknown: " .. mode)
end

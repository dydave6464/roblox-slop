-- Daily and weekly quests: which ones a player has, their progress and their pay. Pure Luau.
-- profile.quests = { day, week, progress = { [id] = number }, claimed = { [id] = true },
-- pay = { [id] = Coins of a finished one }, wingFrom = the planet of this week's wing or nil }. An id is the period's prefix and the name of the quest:
-- "d_ring". The quests of the day are those with a number in `progress`: they are drawn once and stay
-- until the reset, also when the player reaches a new stage.
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Days = require("./Days")
local Economy = require("./Economy")
local Explore = require("./Explore")
local Format = require("./Format")
local Rewards = require("./Rewards")
local Space = require("./Space")

local Quests = {}

local COUNT = 3 -- of each period
-- In `progress`: weekly wings that found no room before the reset, as "o_wing:" and the planet whose
-- guardian they are of. "o_wing" alone, from before that was kept: of the highest planet when claimed.
local OWED = "o_wing"

local PERIODS = {
	{ name = "daily", field = "day", prefix = "d_", all = "d_all", salt = 1, pay = { minutes = 8, auraPoints = 30 } },
	{ name = "weekly", field = "week", prefix = "w_", all = "w_all", salt = 2, pay = { minutes = 45 } },
}

---------------------------------------------------------------- the list
local function pickaxeOrder(profile): number
	return Catalog.pickaxes[profile.pickaxe].order
end

local function hasFought(profile): boolean
	return profile.firstFlight.fight == true or next(profile.defeated) ~= nil or next(profile.materials) ~= nil
end

local function always(): boolean
	return true
end

-- What a sale is measured by: with everything that is worn, lent or not, for the sale is paid by that too.
local function salesPerMinute(profile): number
	return Economy.activePerMinute(Bonus.lasting(profile))
end

local function plural(one: string, many: string)
	return function(goal: number): string
		return if goal == 1 then one else string.format(many, Format.short(goal))
	end
end

--[[ name; kind: of Progress; daily, weekly: how much, without one it is not drawn for that period; group:
the quests of a period come from different ones; fits(profile): can the player do it at this stage;
text(goal). Optional: keeps(profile), whether a drawn one can still be done (else `fits`); count(amount, detail, profile), what one report is worth (else 1); unit(profile),
what 1 of the goal is worth in the numbers the player sees. ]]
local LIST = {}

-- Bigger pickaxes give more at once, so there is one for each: about 40 minerals broken, and 250.
for _, id in Catalog.pickaxeOrder do
	local pickaxe = Catalog.pickaxes[id]
	table.insert(LIST, {
		name = "mine_" .. id,
		kind = "mine",
		group = "mine",
		daily = 40 * pickaxe.yield,
		weekly = 250 * pickaxe.yield,
		fits = function(profile)
			return profile.pickaxe == id
		end,
		keeps = function(profile)
			return pickaxeOrder(profile) >= pickaxe.order
		end,
		count = function(amount)
			return amount
		end,
		text = plural("Mine 1 mineral", "Mine %s minerals"),
	})
end
table.insert(LIST, {
	-- counted in minutes of active mining, so it is as long at every stage
	name = "sell",
	kind = "sell",
	group = "mine",
	daily = 5,
	weekly = 40,
	fits = always,
	count = function(amount, _, profile)
		return amount / salesPerMinute(profile)
	end,
	unit = salesPerMinute,
	text = plural("Sell minerals", "Sell minerals for %s Coins"),
})
table.insert(LIST, {
	name = "chest",
	kind = "chest",
	group = "fly",
	daily = 2,
	weekly = 15,
	fits = always,
	count = function(_, detail)
		return if detail and detail.kind == "drift" then 1 else 0
	end,
	text = plural("Open a Drift Chest in space", "Open %s Drift Chests in space"),
})
table.insert(LIST, {
	name = "ring",
	kind = "ring",
	group = "fly",
	daily = 6,
	weekly = 40,
	fits = always,
	text = plural("Fly through a Slipstream Ring", "Fly through %s Slipstream Rings"),
})
table.insert(LIST, {
	name = "visit",
	kind = "visit",
	group = "fly",
	daily = 3,
	fits = always,
	text = plural("Visit a planet or a hidden place", "Visit places %s times"),
})
table.insert(LIST, {
	name = "defeat",
	kind = "defeat",
	group = "fight",
	daily = 1,
	weekly = 6,
	fits = hasFought,
	text = plural("Defeat a guardian", "Defeat %s guardians"),
})
-- One for each planet: about the health its guardian has against one player.
for _, planetId in Catalog.planetOrder do
	local health = Catalog.bosses[Catalog.planets[planetId].boss].health
	table.insert(LIST, {
		name = "damage_" .. planetId,
		kind = "damage",
		group = "fight",
		daily = health,
		weekly = 6 * health,
		fits = function(profile)
			return hasFought(profile) and Explore.highestPlanet(profile) == planetId
		end,
		keeps = function(profile)
			return profile.unlocked[planetId] == true
		end,
		count = function(amount)
			return amount
		end,
		text = plural("Damage a guardian", "Deal %s damage to guardians"),
	})
end
table.insert(LIST, {
	name = "dodge",
	kind = "dodge",
	group = "fight",
	daily = 5,
	weekly = 30,
	fits = hasFought,
	text = plural("Dodge a guardian's attack", "Dodge %s guardian attacks"),
})
table.insert(LIST, {
	name = "lab",
	kind = "evolve",
	also = "combine",
	group = "lab",
	daily = 1,
	weekly = 4,
	-- by then three Mechanical Wings to combine cost little
	fits = function(profile)
		return pickaxeOrder(profile) >= 3
	end,
	text = plural("Evolve or combine wings", "Evolve or combine wings %s times"),
})
table.insert(LIST, {
	name = "meditate",
	kind = "meditate",
	group = "meditate",
	daily = 10,
	weekly = 60,
	fits = always,
	count = function(amount)
		return amount
	end,
	text = plural("Meditate for a minute", "Meditate for %s minutes"),
})
table.insert(LIST, {
	name = "collect",
	kind = "collect",
	group = "plot",
	daily = 1,
	fits = function(profile)
		return next(profile.plot) ~= nil
	end,
	text = plural("Collect the Coins of your plot", "Collect the Coins of your plot %s times"),
})

local BY_ID = {} -- quest id -> { quest, period, goal }
for _, period in PERIODS do
	for _, quest: any in LIST do
		if quest[period.name] then
			local id = period.prefix .. quest.name
			assert(#id <= 40, "the profile drops longer ids")
			BY_ID[id] = { id = id, quest = quest, period = period, goal = quest[period.name] }
		end
	end
end

---------------------------------------------------------------- drawing
-- The entries of a period the player has now, in the order of the list.
local function current(profile, period)
	local out = {}
	for _, quest in LIST do
		local entry = BY_ID[period.prefix .. quest.name]
		if entry and entry.period == period and profile.quests.progress[entry.id] then
			table.insert(out, entry)
		end
	end
	return out
end

-- Fills the period up to COUNT quests. The same seed and period always draw in the same order.
local function draw(profile, period, seed: number)
	local rand = Space.generator(seed, profile.quests[period.field] * 4 + period.salt)
	local have, groups = current(profile, period), {}
	for _, entry in have do
		groups[entry.quest.group] = true
	end
	local open = {}
	for _, quest: any in LIST do
		local score = rand() -- for each, so that a new stage does not change the others
		local entry = BY_ID[period.prefix .. quest.name]
		if entry and profile.quests.progress[entry.id] == nil and quest.fits(profile) then
			table.insert(open, { entry = entry, score = score })
		end
	end
	table.sort(open, function(a, b)
		return a.score < b.score
	end)
	local left = COUNT - #have
	for _, item in open do
		if left > 0 and not groups[item.entry.quest.group] then
			groups[item.entry.quest.group] = true
			profile.quests.progress[item.entry.id] = 0
			left -= 1
		end
	end
end

---------------------------------------------------------------- pay
local function isDone(profile, entry): boolean
	return profile.quests.progress[entry.id] >= entry.goal
end

-- The reward of a quest: its Coins are those of the stage at which it was finished. Else keeping the claim
-- until a new planet is bought would pay 1,000 times as much.
local function rewardOf(profile, entry)
	local pay, fixed = entry.period.pay, profile.quests.pay[entry.id]
	return if fixed then { coins = fixed, auraPoints = pay.auraPoints } else pay
end

local function coinsNow(profile, period): number
	return Rewards.preview(profile, period.pay).coins or 0
end

local function allDone(profile, period): boolean
	local have = current(profile, period)
	for _, entry in have do
		if not isDone(profile, entry) then
			return false
		end
	end
	return #have >= COUNT
end

local function allClaimed(profile, period): boolean
	local have = current(profile, period)
	for _, entry in have do
		if not profile.quests.claimed[entry.id] then
			return false
		end
	end
	return #have >= COUNT
end

-- What all three of a period pay together.
local function allReward(profile, period, rand)
	if period.name == "daily" then
		return { fragments = 1 }
	end
	return { wing = Rewards.guardianWing(profile, rand(), rand(), profile.quests.wingFrom) }
end

-- The wings that wait for room: how many, and of the next one its id in `progress` and its planet.
local function owedWings(profile): (number, string?, string?)
	local count, nextId, nextPlanet = 0, nil, nil
	local function look(id: string, planetId: string?)
		local n = math.floor(profile.quests.progress[id] or 0)
		if n >= 1 then
			if count == 0 then
				nextId, nextPlanet = id, planetId
			end
			count += n
		end
	end
	for i = #Catalog.planetOrder, 1, -1 do -- the best one first
		look(OWED .. ":" .. Catalog.planetOrder[i], Catalog.planetOrder[i])
	end
	look(OWED)
	return count, nextId, nextPlanet
end

local function periodOfAll(id)
	for _, period in PERIODS do
		if period.all == id then
			return period
		end
	end
	return nil
end

-- rand() gives [0, 1). Returns what was given, or nil, "unknown", "not_done", "claimed" or
-- "inventory_full"; then nothing has changed. Call Quests.refresh first.
function Quests.claim(profile, id, rand: () -> number): (any, string?)
	local quests = profile.quests
	if type(id) ~= "string" then
		return nil, "unknown"
	end
	local reward, owedId
	if id == OWED then
		local _, nextId, planetId = owedWings(profile)
		if not nextId then
			return nil, "not_done"
		end
		owedId = nextId
		reward = { wing = Rewards.guardianWing(profile, rand(), rand(), planetId) }
	else
		local period, entry = periodOfAll(id), BY_ID[id]
		if not period and not (entry and quests.progress[id]) then
			return nil, "unknown"
		elseif quests.claimed[id] then
			return nil, "claimed"
		elseif not (if period then allClaimed(profile, period) else isDone(profile, entry)) then
			return nil, "not_done"
		end
		reward = if period then allReward(profile, period, rand) else rewardOf(profile, entry)
	end
	local given, reason = Rewards.give(profile, reward)
	if not given then
		return nil, reason
	end
	if owedId then
		quests.progress[owedId] = if quests.progress[owedId] >= 2 then quests.progress[owedId] - 1 else nil
	else
		quests.claimed[id] = true
	end
	return given
end

---------------------------------------------------------------- the reset
local function periodAt(period, now: number): number
	return if period.field == "day" then Days.day(now) else Days.week(now)
end

-- Finished quests that nobody claimed are paid when their period ends, so that no reward is lost.
local function payRest(profile, period, rand, paid)
	for _, entry in current(profile, period) do
		if isDone(profile, entry) then
			table.insert(paid, (Quests.claim(profile, entry.id, rand)))
		end
	end
	local given, reason = Quests.claim(profile, period.all, rand)
	if given then
		table.insert(paid, given)
	elseif reason == "inventory_full" then
		local from = profile.quests.wingFrom
		local id = if from then OWED .. ":" .. from else OWED
		profile.quests.progress[id] = (profile.quests.progress[id] or 0) + 1
	end
end

local function clear(tbl, prefix: string)
	for id in tbl do
		if string.sub(id, 1, #prefix) == prefix then
			tbl[id] = nil
		end
	end
end

-- Begins a new day or week if there is one and draws its quests. Call it before `record`, `claim` and
-- now and then. A clock that runs back changes nothing. Returns whether something changed, and what was
-- paid for quests of the old period (a list of what Rewards.give answers).
function Quests.refresh(profile, userId: number, now: number, rand: () -> number): (boolean, { any })
	local changed, paid = false, {}
	for _, period in PERIODS do
		local today = periodAt(period, now)
		if today > profile.quests[period.field] then
			payRest(profile, period, rand, paid)
			clear(profile.quests.progress, period.prefix)
			clear(profile.quests.claimed, period.prefix)
			clear(profile.quests.pay, period.prefix)
			if period.name == "weekly" then
				profile.quests.wingFrom = nil
			end
			profile.quests[period.field] = today
			changed = true
		end
		-- fewer than three: a new period, or a save of a version that had other quests
		if #current(profile, period) < COUNT then
			draw(profile, period, userId)
			changed = true
		end
	end
	return changed, paid
end

-- For a player who has lost something, such as by an ascension: replaces the unfinished quests they can no
-- longer do. Finished ones stay, claimed or not, but pay no more Coins than at the stage of now: what was
-- earned at the last planet would buy the way back. In a period that is over only the pay changes: `refresh`
-- pays and ends it.
-- Returns whether something changed.
function Quests.redraw(profile, now: number): boolean
	local changed = false
	for _, period in PERIODS do
		local entries, coins = current(profile, period), coinsNow(profile, period)
		for _, entry in entries do
			local pay = profile.quests.pay[entry.id]
			if pay and pay > coins then
				profile.quests.pay[entry.id] = coins
				changed = true
			end
		end
		if periodAt(period, now) > profile.quests[period.field] then
			continue
		end
		local lost = false
		for _, entry in entries do
			if not isDone(profile, entry) and not (entry.quest.keeps or entry.quest.fits)(profile) then
				profile.quests.progress[entry.id] = nil
				lost = true
			end
		end
		if lost then
			draw(profile, period, profile.nextItemId) -- any number that is the player's own
			changed = true
		end
	end
	return changed
end

---------------------------------------------------------------- progress
-- A report of Progress. Returns whether something changed, and the texts of the quests it finished.
function Quests.record(profile, kind: string, amount: number, detail: any): (boolean, { string })
	local changed, finished = false, {}
	local progress = profile.quests.progress
	for _, period in PERIODS do
		for _, entry in current(profile, period) do
			local quest = entry.quest
			if (quest.kind == kind or quest.also == kind) and not isDone(profile, entry) then
				local n = if quest.count then quest.count(amount, detail, profile) else 1
				if n > 0 then
					changed = true
					progress[entry.id] = math.min(progress[entry.id] + n, entry.goal)
					if isDone(profile, entry) then
						profile.quests.pay[entry.id] = coinsNow(profile, period)
						if period.name == "weekly" and allDone(profile, period) then
							profile.quests.wingFrom = Explore.highestPlanet(profile)
						end
						table.insert(finished, Quests.text(profile, entry.id))
					end
				end
			end
		end
	end
	return changed, finished
end

---------------------------------------------------------------- texts and view
local function shownGoal(profile, entry): (number, number)
	local unit = if entry.quest.unit then entry.quest.unit(profile) else 1
	return entry.goal * unit, unit
end

function Quests.text(profile, id: string): string
	local entry = BY_ID[id]
	return entry.quest.text((shownGoal(profile, entry)))
end

local ALL_TEXT = {
	daily = function(profile)
		return Rewards.text(Rewards.preview(profile, { fragments = 1 }))
	end,
	weekly = function(profile)
		return Rewards.guardianText(profile, profile.quests.wingFrom)
	end,
}

--[[ For a window: { daily, weekly, owed }. A period: { endsAt, quests = { { id, text, progress, goal,
done, claimed, reward } }, all = { id, done, claimed, reward } }; progress and goal as the player reads
them, reward as text. owed: nil or { id, count, reward }, wings of past weeks that wait for room. ]]
function Quests.view(profile, now: number)
	local out: any = {}
	for _, period in PERIODS do
		local list = {}
		for _, entry in current(profile, period) do
			local goal, unit = shownGoal(profile, entry)
			table.insert(list, {
				id = entry.id,
				text = entry.quest.text(goal),
				progress = math.floor(profile.quests.progress[entry.id] * unit),
				goal = math.floor(goal),
				done = isDone(profile, entry),
				claimed = profile.quests.claimed[entry.id] == true,
				reward = Rewards.text(Rewards.preview(profile, rewardOf(profile, entry))),
			})
		end
		out[period.name] = {
			endsAt = if period.field == "day" then Days.dayEnds(now) else Days.weekEnds(now),
			quests = list,
			all = {
				id = period.all,
				done = allClaimed(profile, period),
				claimed = profile.quests.claimed[period.all] == true,
				reward = ALL_TEXT[period.name](profile),
			},
		}
	end
	local owed, _, planetId = owedWings(profile)
	if owed >= 1 then
		out.owed = { id = OWED, count = owed, reward = Rewards.guardianText(profile, planetId) }
	end
	return out
end

return Quests

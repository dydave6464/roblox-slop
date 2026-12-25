-- Rules of a crew: two to four players of one server who chose each other. Who may be asked, the bonus of mining
-- side by side, and the crew's one job of the day. The server (Crews) keeps the crews, the client draws them
-- (CrewView). Pure Luau; days as Days.day.
local Space = require("./Space")

local CrewRules = {}

CrewRules.MOST = 4
CrewRules.INVITE_SECONDS = 30 -- so long one is open
CrewRules.INVITES, CrewRules.WINDOW = 5, 60 -- at most so many of one player in so many seconds
CrewRules.AGAIN = 60 -- seconds before the same player may be asked again who did not say yes
CrewRules.NEAR = 10 -- studs for the prompt at another player
CrewRules.GO_GAP = 60 -- seconds between two trips to a crewmate

-- Mining side by side: more Coins for each crewmate that near, on the same planet.
CrewRules.EACH, CrewRules.BONUS = 0.05, 0.15
CrewRules.BESIDE, CrewRules.APART = 150, 170 -- studs: from there it begins, and from there it ends

-- The colour of each member, by the place in the crew: gold, pink, green, blue.
CrewRules.COLORS = { { 255, 205, 70 }, { 255, 120, 215 }, { 120, 235, 120 }, { 95, 205, 255 } }

-- Counted for all together. `kind`: as Progress tells it.
local JOBS = {
	{ id = "mine", kind = "mine", goal = 200, text = "Break 200 minerals", art = "mineral_glowing_crystal" },
	{ id = "defeat", kind = "defeat", goal = 2, text = "Defeat 2 guardians", art = "skull" },
	{ id = "chest", kind = "chest", goal = 3, text = "Find 3 Drift Chests", art = "chest" },
}
CrewRules.JOBS = JOBS
CrewRules.REWARD = { minutes = 4 } -- for Rewards.give, and one spin
local SEED = 60411

function CrewRules.job(day: number)
	return JOBS[math.floor(Space.generator(day, SEED)() * #JOBS) + 1]
end

-- What one member has to do of it: a tenth, but not less than one.
function CrewRules.share(job): number
	return math.max(1, math.ceil(job.goal / 10))
end

-- How much of a job's count a Progress message is; 0 for none.
function CrewRules.counts(job, kind: string, detail): number
	if kind ~= job.kind then
		return 0
	elseif kind == "mine" then
		-- by minerals broken, not by what they gave: a good pickaxe takes 50 at once
		return if type(detail) == "table" and detail.mineralId ~= nil then 1 else 0
	elseif kind == "chest" then
		return if type(detail) == "table" and detail.kind == "drift" then 1 else 0
	end
	return 1
end

function CrewRules.bonus(beside: number): number
	return math.min(beside * CrewRules.EACH, CrewRules.BONUS)
end

-- Whether one is beside another for the bonus; `before`: whether they were a moment ago.
function CrewRules.beside(distance: number, before: boolean?): boolean
	return distance <= (if before then CrewRules.APART else CrewRules.BESIDE)
end

-- May one more invitation go out? `times`: when the last ones did; those too long ago are dropped.
function CrewRules.mayInvite(times: { number }, now: number): boolean
	while times[1] and now - times[1] >= CrewRules.WINDOW do
		table.remove(times, 1)
	end
	return #times < CrewRules.INVITES
end

-- What is saved of all this: the day whose job was paid, and whether the player takes no invitations.
function CrewRules.clean(saved, today: number)
	local out = { paid = 0, off = false }
	if type(saved) == "table" then
		local paid = saved.paid
		if type(paid) == "number" and paid > 0 and paid < math.huge then
			paid = math.floor(paid)
			-- one far ahead of the clock would hold the reward back; another server's clock may be a little ahead
			out.paid = if paid > today + 1 then today else paid
		end
		out.off = saved.off == true
	end
	return out
end

return CrewRules

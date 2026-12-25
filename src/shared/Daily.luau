-- The daily reward: a ladder of 7 days. A missed day does not reset it, the ladder waits; after day 7 it
-- begins again. profile.daily = { day = the day of the last claim, step = the ladder day taken then }.
local Days = require("./Days")
local Rewards = require("./Rewards")

local Daily = {}

-- As in Rewards; guardian: a common or rare wing of the stage's guardian with a sure mutation.
local LADDER = {
	{ minutes = 10 },
	{ auraPoints = 60 },
	{ energy = 5 },
	{ minutes = 20 },
	{ fragments = 1 },
	{ minutes = 30 },
	{ guardian = true },
}
Daily.STEPS = #LADDER

-- The ladder day that comes next.
function Daily.next(profile): number
	return profile.daily.step % #LADDER + 1
end

-- Also false while the clock is behind the last claim.
function Daily.canClaim(profile, now: number): boolean
	return Days.day(now) > profile.daily.day
end

-- Whether a window may offer it by itself after joining. A new player first gets as far as the fifth step
-- of First Flight (the pickaxe), so that nothing covers the first steps; asking for it always works.
function Daily.isOffered(profile, now: number): boolean
	return profile.firstFlight.pickaxe ~= nil and Daily.canClaim(profile, now)
end

-- The time from which the next one can be claimed; not after `now` when it can be claimed already.
function Daily.readyAt(profile, now: number): number
	-- a claim on another server may lie a little ahead of this clock
	return if Daily.canClaim(profile, now) then now else (profile.daily.day + 1) * 86400
end

-- rand() gives [0, 1). Returns what was given (Rewards.give), or nil, "claimed" or "inventory_full";
-- then nothing has changed and the same day can be claimed later.
function Daily.claim(profile, now: number, rand: () -> number): (any, string?)
	if not Daily.canClaim(profile, now) then
		return nil, "claimed"
	end
	local step = Daily.next(profile)
	local reward: any = LADDER[step]
	if reward.guardian then
		reward = { wing = Rewards.guardianWing(profile, rand(), rand()) }
	end
	local given, reason = Rewards.give(profile, reward)
	if not given then
		return nil, reason
	end
	profile.daily.day, profile.daily.step = Days.day(now), step
	return given
end

-- The ladder for a window: { step, state = "taken" | "now" | "later", text }. "now" is the one to claim;
-- after a claim nothing is "now" until the next day.
function Daily.view(profile, now: number)
	local ready, nextStep = Daily.canClaim(profile, now), Daily.next(profile)
	-- the round is over: today its 7 days stay taken, tomorrow a new one is shown
	local taken = if ready then nextStep - 1 else profile.daily.step
	local out = {}
	for step, reward: any in LADDER do
		out[step] = {
			step = step,
			state = if step <= taken then "taken" elseif ready and step == nextStep then "now" else "later",
			text = if reward.guardian then Rewards.guardianText(profile) else Rewards.text(Rewards.preview(profile, reward)),
		}
	end
	return out
end

return Daily

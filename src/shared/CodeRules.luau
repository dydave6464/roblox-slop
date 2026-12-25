-- Codes that give a gift. The list itself is only on the server (CodeList), so that nobody can read
-- it out of the game; here is how a code is read and when it counts.
local Rewards = require("./Rewards")

local CodeRules = {}

CodeRules.tries, CodeRules.per = 5, 60 -- tries in so many seconds

local LONGEST = 40 -- what Profile keeps

-- What the player typed as a code, or nil. Case and spaces do not matter.
function CodeRules.read(text): string?
	if type(text) ~= "string" or #text > LONGEST * 2 then
		return nil
	end
	local code = string.upper((string.gsub(text, "%s+", "")))
	return if code ~= "" and #code <= LONGEST then code else nil
end

-- Whether one more try is allowed; `times` holds the latest ones and is kept up to date.
function CodeRules.allow(times: { number }, now: number): boolean
	while times[1] and now - times[1] >= CodeRules.per do
		table.remove(times, 1)
	end
	if #times >= CodeRules.tries then
		return false
	end
	table.insert(times, now)
	return true
end

-- list: [CODE] = { reward, from, to }, times of the clock, either may be missing (`to` is over at that
-- second). Returns what was given, or nil and "unknown", "used", "over" or a reason of Rewards.give.
-- A code that has not begun answers like one that does not exist.
function CodeRules.redeem(profile, list, text, now: number): (any, string?)
	local code = CodeRules.read(text)
	local entry = code and list[code]
	if not entry or (entry.from and now < entry.from) then
		return nil, "unknown"
	elseif profile.codes[code] then
		return nil, "used"
	elseif entry.to and now >= entry.to then
		return nil, "over"
	end
	local given, reason = Rewards.give(profile, entry.reward)
	if not given then
		return nil, reason
	end
	profile.codes[code] = true
	return given
end

return CodeRules

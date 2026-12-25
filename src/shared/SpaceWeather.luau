-- The space weather: every half hour one wing family has its ten minutes. It follows from the clock
-- alone (os.time() of the server), so it is the same on all servers.
local Families = require("./Families")

local SpaceWeather = {}

SpaceWeather.PERIOD = 1800
SpaceWeather.LENGTH = 600 -- the first part of each period
SpaceWeather.WORN_BONUS = 0.25 -- on Coins for wearing a wing of that family (profile.live.weather)

local families = Families.built()

-- `list` in the order of one round: each family once, by a shuffle that follows from the round's number.
local function shuffled(round: number, list: { string }): { string }
	local out = table.clone(list)
	local state = (round * 7919 + 104729) % 2147483646 + 1
	for i = #out, 2, -1 do
		for _ = 1, 3 do -- rounds beside each other begin with states beside each other
			state = state * 48271 % 2147483647
		end
		local j = state % i + 1
		out[i], out[j] = out[j], out[i]
	end
	return out
end

-- The same, but never beginning with the family the round before ended with (from three families on).
function SpaceWeather.round(round: number, list: { string }): { string }
	local out = shuffled(round, list)
	if #out >= 3 and shuffled(round - 1, list)[#out] == out[1] then
		out[1], out[2] = out[2], out[1]
	end
	return out
end

-- The family of the period that runs at `now`, and when that period began.
local function period(now: number): (string, number)
	local number = math.floor(now / SpaceWeather.PERIOD)
	local family = SpaceWeather.round(number // #families, families)[number % #families + 1]
	return family, number * SpaceWeather.PERIOD
end

-- The family whose weather it is and when that ends; nil between two weathers.
function SpaceWeather.at(now: number): (string?, number?)
	local family, from = period(now)
	if now < from + SpaceWeather.LENGTH then
		return family, from + SpaceWeather.LENGTH
	end
	return nil, nil
end

-- The next weather that has not begun yet, and when it begins.
function SpaceWeather.next(now: number): (string, number)
	return period((math.floor(now / SpaceWeather.PERIOD) + 1) * SpaceWeather.PERIOD)
end

-- How many seconds of each family's weather lie between two times: { [family] = seconds }.
function SpaceWeather.between(from: number, to: number): { [string]: number }
	local out = {}
	local at = math.floor(from / SpaceWeather.PERIOD) * SpaceWeather.PERIOD
	while at < to do
		local seconds = math.min(to, at + SpaceWeather.LENGTH) - math.max(from, at)
		if seconds > 0 then
			local family = period(at)
			out[family] = (out[family] or 0) + seconds
		end
		at += SpaceWeather.PERIOD
	end
	return out
end

return SpaceWeather

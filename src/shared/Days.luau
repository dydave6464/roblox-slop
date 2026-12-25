-- Days and weeks of the rewards: a day begins at 00:00 UTC, a week on Monday. Times are os.time() of
-- the server.
local Days = {}

local DAY = 86400
local TO_MONDAY = 3 -- day 0 (1 January 1970) was a Thursday

function Days.day(now: number): number
	return math.floor(now / DAY)
end

function Days.week(now: number): number
	return math.floor((Days.day(now) + TO_MONDAY) / 7)
end

-- The time at which the next day begins.
function Days.dayEnds(now: number): number
	return (Days.day(now) + 1) * DAY
end

function Days.weekEnds(now: number): number
	return ((Days.week(now) + 1) * 7 - TO_MONDAY) * DAY
end

return Days

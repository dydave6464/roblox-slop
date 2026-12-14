-- Which event runs at a moment. It only depends on the time, so every server agrees.
-- An event starts every 10 minutes. All of them come once in a round, then a new round starts.
local EventClock = {}

local function shuffled(config, round)
	local list = table.clone(config.Events.Small)
	Random.new(round):Shuffle(list)
	return list
end

-- The events of a round, in order. round: how many whole rounds since 1970.
function EventClock.order(config, round)
	local list, before = shuffled(config, round), shuffled(config, round - 1)
	-- Changing places 1 and 2 never changes the last one, so the round before is right too
	if list[1] == before[#before] then
		list[1], list[2] = list[2], list[1]
	end
	return list
end

local function inSlot(config, slot)
	local events = config.Events
	local turns = #events.Small
	local id = EventClock.order(config, slot // turns)[slot % turns + 1]
	local starts = slot * events.Every
	return { id = id, starts = starts, ends = starts + events.SmallSeconds }
end

-- Returns the running event (or nil) and the next one
function EventClock.at(config, now)
	local slot = math.floor(now / config.Events.Every)
	local event = inSlot(config, slot)
	return if now < event.ends then event else nil, inSlot(config, slot + 1)
end

return EventClock

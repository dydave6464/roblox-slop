-- Which event runs at a moment. It only depends on the time, so every server agrees.
local EventClock = {}

local HOUR = 3600

local function shuffled(config, hour)
	local list = table.clone(config.Events.Small)
	Random.new(hour):Shuffle(list)
	return list
end

-- The small events of an hour, in order. hour: whole hours since 1970.
function EventClock.order(config, hour)
	local list, before = shuffled(config, hour), shuffled(config, hour - 1)
	-- Changing places 1 and 2 never changes the last one, so the hour before is right too
	if list[1] == before[#before] then
		list[1], list[2] = list[2], list[1]
	end
	return list
end

local function inSlot(config, slot)
	local events = config.Events
	local perHour = HOUR / events.Every
	local starts, place = slot * events.Every, slot % perHour
	if place == 0 then
		return { id = "titan", starts = starts, ends = starts + events.TitanSeconds }
	end
	local id = EventClock.order(config, math.floor(slot / perHour))[place]
	return { id = id, starts = starts, ends = starts + events.SmallSeconds }
end

-- Returns the running event (or nil) and the next one
function EventClock.at(config, now)
	local slot = math.floor(now / config.Events.Every)
	local event = inSlot(config, slot)
	return if now < event.ends then event else nil, inSlot(config, slot + 1)
end

return EventClock

-- The timetable of what a whole server does together in the Star Arena, by the clock (os.time()), so it is
-- the same on every server. Pure Luau. An event: { kind, id, opensAt, startsAt, endsAt }, in seconds; `id`
-- names it for good, for what is paid once.
local Gather = {}

export type Event = { kind: string, id: string, opensAt: number, startsAt: number, endsAt: number }

Gather.WAY_IN = 180 -- seconds before the start at which the way in opens
Gather.LATE = 60 -- a server that has less than this left of them when it starts leaves the event out
Gather.EXTRA_ROOM = 600 -- an event outside the timetable needs this long until the next one starts: then it is over before that one's way in opens
Gather.order = { "leviathan", "star_heart" }
-- every: seconds between two of them, at: seconds after the full hour (of an even one for the crystal, UTC)
Gather.kinds = {
	leviathan = { name = "Rift Leviathan", every = 3600, at = 15 * 60, seconds = 360 },
	star_heart = { name = "Star Heart", every = 7200, at = 45 * 60, seconds = 240 },
}

local LAST_CLOCK = 1e12 -- far beyond it a clock no longer counts single seconds

local function clean(now: any): number
	return if type(now) == "number" and now > 0 and now < LAST_CLOCK then now else 0
end

local function eventOf(kind: string, startsAt: number): Event
	return {
		kind = kind,
		id = string.format("%s_%d", kind, startsAt),
		opensAt = startsAt - Gather.WAY_IN,
		startsAt = startsAt,
		endsAt = startsAt + Gather.kinds[kind].seconds,
	}
end

local function nextOf(kind: string, now: number): Event
	local row = Gather.kinds[kind]
	return eventOf(kind, (math.floor((now - row.at) / row.every) + 1) * row.every + row.at)
end

-- The next one to start (one that is running is over for this), of `kind` or of any.
function Gather.next(now: number, kind: string?): Event
	local clock = clean(now)
	if kind then
		return nextOf(kind, clock)
	end
	local best: Event? = nil
	for _, each in Gather.order do
		local event = nextOf(each, clock)
		if not best or event.startsAt < best.startsAt then
			best = event
		end
	end
	return best :: Event
end

-- The one that is running, or nil: from its start to its end. It never meets the other.
function Gather.at(now: number): Event?
	local clock = clean(now)
	for _, kind in Gather.order do
		local row = Gather.kinds[kind]
		local event = eventOf(kind, math.floor((clock - row.at) / row.every) * row.every + row.at)
		if event.startsAt >= 0 and clock < event.endsAt then
			return event
		end
	end
	return nil
end

-- The one whose way in is open or that is running, or nil.
function Gather.open(now: number): Event?
	local running = Gather.at(now)
	if running then
		return running
	end
	local coming = Gather.next(now)
	return if clean(now) >= coming.opensAt then coming else nil
end

-- When the way in to an event outside the timetable can open, from `now` on: with one of the timetable coming
-- soon, right after that one. One that runs is up to the caller, who knows whether it is still on (Arena).
function Gather.extraAt(now: number): number
	local clock = clean(now)
	local coming = Gather.next(clock)
	return if coming.startsAt - clock < Gather.EXTRA_ROOM then coming.endsAt else clock
end

-- An event outside the timetable whose way in opens now. Its id has only the hour: nobody is paid twice for
-- them by going from server to server.
function Gather.extra(kind: string, now: number): Event
	local event = eventOf(kind, clean(now) + Gather.WAY_IN)
	event.id = string.format("%s_x%d", kind, event.startsAt // 3600)
	return event
end

return Gather

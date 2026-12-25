-- How often a client may ask for one thing. A call that comes too early changes nothing and answers
-- nil, "cooldown"; Remotes.ask on the client then waits for its turn.
local GAP = 0.2 -- seconds: about 5 a second

local Limiter = {}

local lastCall = setmetatable({}, { __mode = "k" }) -- [player] = { [name] = os.clock() }

-- True, and the gap (seconds) begins again; false while the last one still runs.
function Limiter.allow(player, name: string, gap: number): boolean
	local times = lastCall[player]
	if not times then
		times = {}
		lastCall[player] = times
	end
	local now = os.clock()
	if times[name] and now - times[name] < gap then
		return false
	end
	times[name] = now
	return true
end

-- A remote's handler that lets each player through about 5 times a second.
function Limiter.wrap(name: string, callback: (...any) -> ...any)
	return function(player, ...)
		if not Limiter.allow(player, name, GAP) then
			return nil, "cooldown"
		end
		return callback(player, ...)
	end
end

return Limiter

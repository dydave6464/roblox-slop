-- Client side of the remotes helper. Waits for what the server created.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TIMEOUT = 10

local Remotes = {}

local function find(name: string, className: string): Instance
	local folder = ReplicatedStorage:WaitForChild("Remotes", TIMEOUT)
	if not folder then
		error("Remotes folder is missing")
	end
	local remote = folder:WaitForChild(name, TIMEOUT)
	if not remote then
		error("Remote '" .. name .. "' is missing")
	end
	assert(remote.ClassName == className, "Remote " .. name .. " is not a " .. className)
	return remote
end

function Remotes.event(name: string): RemoteEvent
	return find(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.fn(name: string): RemoteFunction
	return find(name, "RemoteFunction") :: RemoteFunction
end

-- The unreliable kind: what it brings may be missing or out of order.
function Remotes.fast(name: string): UnreliableRemoteEvent
	return find(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

local TRIES, PAUSE = 5, 0.25

-- Invokes a remote function that the server limits (Limiter): an early call waits for its turn. A "cooldown" with
-- the seconds left is no such refusal but the answer (a chest that is still empty).
function Remotes.ask(name: string, ...: any): ...any
	local remote = Remotes.fn(name)
	for _ = 2, TRIES do
		local result = table.pack(remote:InvokeServer(...))
		if result[1] ~= nil or result[2] ~= "cooldown" or result[3] ~= nil then
			return table.unpack(result, 1, result.n)
		end
		task.wait(PAUSE)
	end
	return remote:InvokeServer(...)
end

return Remotes

-- Server side of the remotes helper. Creates RemoteEvents/RemoteFunctions on
-- demand under ReplicatedStorage.Remotes. Clients use src/client/Remotes.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

local folder: Folder? = nil

local function getFolder(): Folder
	if folder then
		return folder
	end
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing then
		folder = existing :: Folder
	else
		local f = Instance.new("Folder")
		f.Name = "Remotes"
		f.Parent = ReplicatedStorage
		folder = f
	end
	return folder :: Folder
end

local function getOrCreate(name: string, className: string): Instance
	local parent = getFolder()
	local existing = parent:FindFirstChild(name)
	if existing then
		assert(existing.ClassName == className, "Remote " .. name .. " exists with another type")
		return existing
	end
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = parent
	return remote
end

function Remotes.event(name: string): RemoteEvent
	return getOrCreate(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.fn(name: string): RemoteFunction
	return getOrCreate(name, "RemoteFunction") :: RemoteFunction
end

-- For what may get lost on the way and is sent often, such as other players' shots: at most 900 bytes.
function Remotes.fast(name: string): UnreliableRemoteEvent
	return getOrCreate(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

-- Run callback(player, ...) when a client fires the event. Errors are warned.
function Remotes.on(name: string, callback: (Player, ...any) -> ())
	Remotes.event(name).OnServerEvent:Connect(function(player, ...)
		local ok, err = pcall(callback, player, ...)
		if not ok then
			warn("Remote event " .. name .. " failed: " .. tostring(err))
		end
	end)
end

-- Answer client invocations with callback(player, ...). On error, warns and
-- returns nil, "error" to the client.
function Remotes.handle(name: string, callback: (Player, ...any) -> ...any)
	Remotes.fn(name).OnServerInvoke = function(player, ...)
		local result = table.pack(pcall(callback, player, ...))
		if not result[1] then
			warn("Remote function " .. name .. " failed: " .. tostring(result[2]))
			return nil, "error"
		end
		return table.unpack(result, 2, result.n)
	end
end

return Remotes

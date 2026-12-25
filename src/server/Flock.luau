-- Flying together: finds who flies beside whom in open space (FlockRules), tells the speed check (Flight) how
-- much faster they may fly, and then the clients. It looks only at positions Flight trusts, so a client cannot
-- claim a partner, a speed or a way it does not fly.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Flight = require(script.Parent.Flight)
local Guard = require(script.Parent.Guard)
local Remotes = require(script.Parent.Remotes)
local Travel = require(script.Parent.Travel)
local FlightRules = require(ReplicatedStorage.Shared.FlightRules)
local FlockRules = require(ReplicatedStorage.Shared.FlockRules)

local EVERY = 0.2 -- seconds between two looks
local SHORT, LONG = 0.35, 0.65 -- seconds of the way that tells the velocity
local SHOWN = 3 -- partners a client is told of; more add nothing

local Flock = {}

type Look = { at: Vector3, time: number }
type Flyer = {
	looks: { Look }, -- the way of the last LONG seconds
	moves: number, -- Flight.moves at that time
	character: any,
	seen: { [Player]: number }, -- when they were last beside this one
	told: string, -- the partners the client knows of
}

local flyers: { [Player]: Flyer } = {}
local changed = Remotes.event("Flock") -- FireClient(level, { userId })

-- The velocity in open space, or nil: elsewhere, on the way somewhere else, or not seen for long enough.
local function velocityOf(player: Player, f: Flyer, now: number)
	local at, moves = Flight.position(player), Flight.moves(player)
	if moves ~= f.moves or player.Character ~= f.character then
		f.moves, f.character = moves, player.Character
		table.clear(f.looks)
	end
	if not at or Travel.isMoving(player) or not FlightRules.inOpenSpace(at.X, at.Z) then
		table.clear(f.looks)
		return nil, nil
	end
	table.insert(f.looks, { at = at, time = now })
	while #f.looks > 2 and now - f.looks[1].time > LONG do
		table.remove(f.looks, 1)
	end
	local first = f.looks[1]
	local seconds = now - first.time
	local point = { x = at.X, y = at.Y, z = at.Z }
	if seconds < SHORT then
		return point, nil
	end
	local way = (at - first.at) / seconds
	return point, { x = way.X, y = way.Y, z = way.Z }
end

-- Tells Flight first, so that the client never flies faster than the check allows.
local function apply(player: Player, f: Flyer, now: number)
	local ids = {}
	for other, time in f.seen do
		if now - time > FlockRules.HOLD or not flyers[other] then
			f.seen[other] = nil
		else
			table.insert(ids, other.UserId)
		end
	end
	table.sort(ids)
	local level = FlockRules.bonus(#ids)
	while #ids > SHOWN do
		table.remove(ids)
	end
	local told = table.concat(ids, " ")
	if told ~= f.told then
		f.told = told
		Flight.setFlock(player, level)
		changed:FireClient(player, level, ids)
	end
end

local function look()
	local now = os.clock()
	local ways = {}
	for _, player in Players:GetPlayers() do
		local f = flyers[player]
		if not f then
			f = { looks = {}, moves = -1, character = nil, seen = {}, told = "" }
			flyers[player] = f
		end
		Guard.run("Flock: a look", player, function()
			local at, velocity = velocityOf(player, f, now)
			if at and velocity then
				table.insert(ways, { player = player, at = at, velocity = velocity })
			elseif not at then
				table.clear(f.seen) -- at a place, defeated or brought away: over at once
			end
		end)
	end
	for i, a in ways do
		for j = i + 1, #ways do
			local b = ways[j]
			if FlockRules.together(a.at, a.velocity, b.at, b.velocity) then
				flyers[a.player].seen[b.player], flyers[b.player].seen[a.player] = now, now
			end
		end
	end
	for player, f in flyers do
		Guard.run("Flock: telling", player, apply, player, f, now)
	end
end

function Flock.start()
	Players.PlayerRemoving:Connect(function(player)
		flyers[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(EVERY)
			Guard.run("Flock: the look", nil, look)
		end
	end)
end

return Flock

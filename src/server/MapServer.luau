-- Server side of the star map: the tracked place, planets unlocked from the map, its rewards, and
-- the places a Lost Beacon has pointed at.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Explore = require(ReplicatedStorage.Shared.Explore)
local Layout = require(ReplicatedStorage.Shared.Layout)
local MapView = require(ReplicatedStorage.Shared.MapView)

local MIN_GAP = 0.25 -- seconds between two requests of one kind

local MapServer = {}

local revealed = {} -- [player] = { [place id] = true }, for this session only

-- The profile of a player who may ask now, or nil, reason.
local function prepare(player, name)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if not Limiter.allow(player, name, MIN_GAP) then
		return nil, "cooldown"
	end
	return profile
end

-- placeId nil stops tracking. Returns true, or nil, reason.
function MapServer.track(player, placeId)
	local profile, reason = prepare(player, "TrackPlace")
	if not profile then
		return nil, reason
	end
	if placeId ~= nil and not MapView.canTrack(profile, revealed[player], placeId) then
		return nil, "unknown"
	end
	if profile.tracked ~= placeId then
		profile.tracked = placeId
		Data.changed(player)
	end
	return true
end

function MapServer.unlock(player, planetId)
	local profile, reason = prepare(player, "UnlockFromMap")
	if not profile then
		return nil, reason
	end
	local ok, why = Explore.unlockFromMap(profile, planetId)
	if not ok then
		return nil, why
	end
	Data.changed(player)
	return true
end

-- Returns what was given ({ coins }, { trail } or { wing }), or nil, reason.
function MapServer.claim(player, step)
	local profile, reason = prepare(player, "ClaimMapReward")
	if not profile then
		return nil, reason
	end
	local reward, why = Explore.claimMapReward(profile, step)
	if not reward then
		return nil, why
	end
	Data.changed(player)
	if reward.wing then
		Progress.wing(player, reward.wing, "map")
	end
	return reward
end

-- Shows the direction of a hidden place on this player's map until they leave. False when that is
-- no news: no such place, a planet, or one the player knows or was shown already.
function MapServer.reveal(player, placeId): boolean
	local profile = Data.get(player)
	local place = if type(placeId) == "string" then Layout.places[placeId] else nil
	if not profile or not place or place.soon or place.kind ~= "hidden" or Explore.isDiscovered(profile, placeId) then
		return false
	end
	local set = revealed[player] or {}
	if set[placeId] then
		return false
	end
	set[placeId] = true
	revealed[player] = set
	local list = {}
	for id in set do
		table.insert(list, id)
	end
	table.sort(list)
	Remotes.event("MapReveal"):FireClient(player, list)
	return true
end

-- For the Lost Beacons: reveals the nearest hidden place that is still news and returns its id, or
-- nil when none is left. position: { x, y, z } or a Vector3.
function MapServer.revealNearest(player, position): string?
	local profile = Data.get(player)
	if typeof(position) == "Vector3" then
		position = { x = position.X, y = position.Y, z = position.Z }
	end
	if not profile or type(position) ~= "table" then
		return nil
	end
	local id = MapView.nearestHidden(profile, revealed[player], position)
	return if id and MapServer.reveal(player, id) then id else nil
end

function MapServer.start()
	Remotes.event("MapReveal")
	Remotes.handle("TrackPlace", MapServer.track)
	Remotes.handle("UnlockFromMap", MapServer.unlock)
	Remotes.handle("ClaimMapReward", MapServer.claim)
	Players.PlayerRemoving:Connect(function(player)
		revealed[player] = nil
	end)
end

return MapServer

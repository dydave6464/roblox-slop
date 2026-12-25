-- Server side of the Wing Laboratory: evolve, combine and craft wings.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Policy = require(script.Parent.Policy)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage.Shared.Rules)

local RANGE = 25
local random = Random.new()

local Lab = {}

local function report(player, kind, wing)
	Progress.record(player, kind, 1, { wingType = wing.wingType, mutation = wing.mutation, stars = wing.stars })
	if kind ~= "combine" then -- which only adds a star to a wing the player had
		Progress.wing(player, wing, kind)
	end
end

-- Is the player's root within RANGE of any Lab-tagged instance?
local function nearLab(player)
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not position then
		return false
	end
	for _, inst in CollectionService:GetTagged("Lab") do
		if inst:IsDescendantOf(workspace) and (inst:GetPivot().Position - position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

-- Shared checks. Returns the profile, or nil, reason.
local function prepare(player)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if not nearLab(player) then
		return nil, "too_far"
	end
	return profile
end

-- Returns the wing table, or nil, reason.
function Lab.evolve(player, wingId)
	if type(wingId) ~= "string" then
		return nil, "bad_request"
	end
	local profile, reason = prepare(player)
	if not profile then
		return nil, reason
	end
	local wing, why = Rules.evolve(profile, wingId)
	if not wing then
		return nil, why
	end
	Data.changed(player)
	report(player, "evolve", wing)
	return wing
end

function Lab.combine(player, wingIds, keepId)
	if type(wingIds) ~= "table" or type(keepId) ~= "string" then
		return nil, "bad_request"
	end
	-- exactly three strings in an array
	local count = 0
	for key, id in wingIds do
		if type(key) ~= "number" or type(id) ~= "string" then
			return nil, "bad_request"
		end
		count += 1
	end
	if count ~= 3 or #wingIds ~= 3 then
		return nil, "bad_request"
	end
	local profile, reason = prepare(player)
	if not profile then
		return nil, reason
	end
	local wing, why = Rules.combine(profile, { wingIds[1], wingIds[2], wingIds[3] }, keepId)
	if not wing then
		return nil, why
	end
	Data.changed(player)
	report(player, "combine", wing)
	return wing
end

function Lab.craft(player, planetId)
	if type(planetId) ~= "string" then
		return nil, "bad_request"
	end
	local profile, reason = prepare(player)
	if not profile then
		return nil, reason
	end
	-- Fragments can be bought with Coins and Coins with Robux, so the mutation roll is a paid
	-- random item. A roll of 0 is the plain wing.
	local roll = if Policy.randomRestricted(player) then 0 else random:NextNumber()
	local wing, why = Rules.craft(profile, planetId, roll)
	if not wing then
		return nil, why
	end
	Data.changed(player)
	report(player, "craft", wing)
	return wing
end

function Lab.start()
	Remotes.handle("Evolve", Limiter.wrap("Evolve", Lab.evolve))
	Remotes.handle("Combine", Limiter.wrap("Combine", Lab.combine))
	Remotes.handle("Craft", Limiter.wrap("Craft", Lab.craft))
end

return Lab

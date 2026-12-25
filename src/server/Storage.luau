-- Server side of the storages: brings waiting wings in when there is room, sells wings and turns auras into points.
-- Rules: shared Storage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)
local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Rules = require(ReplicatedStorage.Shared.Storage)

local Storage = {}

-- After any change of a profile, so whatever made the room: a sale, the laboratory, a trade, the pass.
local function deliver(player, profile): boolean
	local came = Rules.deliver(profile)
	if #came == 1 then
		Remotes.event("Notify"):FireClient(player, `There is room again: your {Rewards.wingName(came[1])} came in.`, "good")
	elseif #came > 1 then
		Remotes.event("Notify"):FireClient(player, `There is room again: {#came} waiting wings came in.`, "good")
	end
	return #came > 0
end

local function isOffered(player, kind: string, id): boolean
	-- required here, not at the top: Trade need not be loaded first
	return require(script.Parent.Trade).isOffered(player, kind, id)
end

local function change(player, act)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local result, reason = act(profile)
	if not result then
		return nil, reason
	end
	Data.changed(player)
	return result
end

-- SellWing(wingId): returns { wingType, mutation, coins }, or nil, reason. Nothing is reported to Progress: quests
-- must not count buying and selling.
function Storage.sell(player, wingId)
	return change(player, function(profile)
		if isOffered(player, "wing", wingId) then
			return nil, "offered"
		end
		return Rules.sell(profile, wingId)
	end)
end

-- SellSpare(wingType): returns { wingType, count, coins }, or nil, reason.
function Storage.sellSpare(player, wingType)
	return change(player, function(profile)
		return Rules.sellSpare(profile, wingType, function(wing)
			return isOffered(player, "wing", wing.id)
		end)
	end)
end

-- TurnAura(auraId): returns { auraType, points }, or nil, reason.
function Storage.turnAura(player, auraId)
	return change(player, function(profile)
		if isOffered(player, "aura", auraId) then
			return nil, "offered"
		end
		return Rules.turnAura(profile, auraId)
	end)
end

function Storage.start()
	Remotes.event("Notify")
	Data.onChanged(deliver) -- the profile is sent and saved after the callbacks
	Data.onLoaded(function(player, profile)
		if deliver(player, profile) then
			Data.changed(player)
		end
	end)
	Remotes.handle("SellWing", Limiter.wrap("SellWing", Storage.sell))
	Remotes.handle("SellSpare", Limiter.wrap("SellSpare", Storage.sellSpare))
	Remotes.handle("TurnAura", Limiter.wrap("TurnAura", Storage.turnAura))
end

return Storage

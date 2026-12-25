-- Server side of the merchant: sells what is in the backpack and not locked, and keeps the locks.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage.Shared.Rules)

local RANGE = 25

local Merchant = {}

local function nearTag(player, tag)
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not position then
		return false
	end
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:IsDescendantOf(workspace) and (inst:GetPivot().Position - position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

-- Returns the coins gained (0 when nothing was sold) and how many of them the crew has added, or nil, reason.
function Merchant.sellAll(player)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if not nearTag(player, "Merchant") then
		return nil, "too_far"
	end
	local gained, crew = Rules.sellAll(profile)
	if gained <= 0 then
		return 0
	end
	Data.changed(player)
	Progress.record(player, "sell", gained)
	return gained, crew -- not what the purse grew by: a listener may have paid a reward meanwhile
end

-- Only the player's own order what not to sell: it may be given anywhere.
function Merchant.lock(player, mineralId, locked)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local ok, reason = Rules.setLock(profile, mineralId, locked)
	if not ok then
		return nil, reason
	end
	Data.changed(player)
	return true
end

function Merchant.start()
	Remotes.handle("LockMineral", Limiter.wrap("LockMineral", Merchant.lock))
	Remotes.handle("SellAll", Limiter.wrap("SellAll", Merchant.sellAll))
end

return Merchant

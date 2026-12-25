-- Server side of the shops: buying pickaxes, wings, upgrades and planets, and
-- equipping wings.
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

local Shop = {}

-- Is the player within RANGE of a tagged instance (optionally with PlanetId == planetId)?
local function nearTag(player, tag, planetId)
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not position then
		return false
	end
	for _, inst in CollectionService:GetTagged(tag) do
		if
			inst:IsDescendantOf(workspace)
			and (planetId == nil or inst:GetAttribute("PlanetId") == planetId)
			and (inst:GetPivot().Position - position).Magnitude <= RANGE
		then
			return true
		end
	end
	return false
end

local TAG_FOR_KIND = {
	pickaxe = "PickaxeShop",
	wing = "WingShop",
	upgrade = "UpgradeShop",
	planet = "PlanetGate",
}

-- Returns true (the new wing table for kind "wing"), or nil, reason.
function Shop.buy(player, kind, id)
	if type(kind) ~= "string" or type(id) ~= "string" then
		return nil, "bad_request"
	end
	local tag = TAG_FOR_KIND[kind]
	if not tag then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if not nearTag(player, tag, if kind == "planet" then id else nil) then
		return nil, "too_far"
	end

	local result, reason
	if kind == "pickaxe" then
		result, reason = Rules.buyPickaxe(profile, id)
	elseif kind == "wing" then
		-- Coins can be bought with Robux, so the mutation roll is a paid random
		-- item. A roll of 0 is the plain wing.
		local roll = if Policy.randomRestricted(player) then 0 else random:NextNumber()
		result, reason = Rules.buyWing(profile, id, roll)
	elseif kind == "upgrade" then
		result, reason = Rules.buyUpgrade(profile, id)
	else
		result, reason = Rules.unlockPlanet(profile, id)
	end
	if not result then
		return nil, reason
	end
	Data.changed(player)
	if kind == "pickaxe" then
		Progress.record(player, "pickaxe", 1, { pickaxe = id })
	elseif kind == "wing" then
		Progress.wing(player, result, "shop")
	end
	return result
end

function Shop.equip(player, wingId)
	if type(wingId) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local ok, reason = Rules.equipWing(profile, wingId)
	if not ok then
		return nil, reason
	end
	Data.changed(player)
	return true
end

function Shop.start()
	Remotes.handle("Buy", Limiter.wrap("Buy", Shop.buy))
	Remotes.handle("Equip", Limiter.wrap("Equip", Shop.equip))
end

return Shop

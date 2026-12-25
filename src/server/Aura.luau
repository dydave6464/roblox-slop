-- Server side of auras: the Aura Shop (BuyAura), equipping (EquipAura) and the character
-- attribute AuraType, which every client turns into particles and light around the avatar.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Catalog = require(ReplicatedStorage.Shared.Catalog)

local RANGE = 20 -- studs from the Aura Shop

local Aura = {}

-- Is the player within RANGE of an Aura Shop?
local function nearShop(player: Player): boolean
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not position then
		return false
	end
	for _, inst in CollectionService:GetTagged("AuraShop") do
		if inst:IsDescendantOf(workspace) and (inst:GetPivot().Position - position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

-- Sets (or clears) the AuraType attribute of the player's character from their profile.
local function applyAttribute(player: Player, profile)
	local character = player.Character
	if not character or not profile then
		return
	end
	local owned = Rules.findAura(profile, profile.equippedAura)
	local auraType = if owned and Catalog.auras[owned.auraType] then owned.auraType else nil
	if character:GetAttribute("AuraType") ~= auraType then
		character:SetAttribute("AuraType", auraType)
	end
end

-- BuyAura(auraType) -> aura table | nil, reason
function Aura.buy(player: Player, auraType: any)
	if type(auraType) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if not nearShop(player) then
		return nil, "too_far"
	end
	local aura, reason = Rules.buyAura(profile, auraType)
	if not aura then
		return nil, reason
	end
	Data.changed(player)
	return aura
end

-- EquipAura(auraId?) -> true | nil, reason. nil unequips.
function Aura.equip(player: Player, auraId: any)
	if auraId ~= nil and type(auraId) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local ok, reason = Rules.equipAura(profile, auraId)
	if not ok then
		return nil, reason
	end
	Data.changed(player)
	applyAttribute(player, profile)
	return true
end

local function track(player: Player)
	player.CharacterAdded:Connect(function()
		-- the profile may load after the character; Data.onLoaded covers that case
		local profile = Data.get(player)
		if profile then
			applyAttribute(player, profile)
		end
	end)
end

function Aura.start()
	Remotes.handle("BuyAura", Limiter.wrap("BuyAura", Aura.buy))
	Remotes.handle("EquipAura", Limiter.wrap("EquipAura", Aura.equip))

	Data.onLoaded(function(player, profile)
		applyAttribute(player, profile)
	end)
	Data.onChanged(function(player, profile)
		applyAttribute(player, profile)
	end)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
end

return Aura

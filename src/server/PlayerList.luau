-- The columns of Roblox's player list: Coins and Ascension. Coins are a text, because the list cannot
-- show numbers as large as here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Format = require(ReplicatedStorage.Shared.Format)

local PlayerList = {}

local function value(parent, class: string, name: string)
	local v = parent:FindFirstChild(name)
	if not v then
		v = Instance.new(class)
		v.Name = name
		v.Parent = parent
	end
	return v
end

local function show(player, profile)
	local stats = value(player, "Folder", "leaderstats")
	local coins, ascension = value(stats, "StringValue", "Coins"), value(stats, "IntValue", "Ascension")
	local text = Format.short(profile.coins)
	if coins.Value ~= text then
		coins.Value = text
	end
	if ascension.Value ~= profile.ascension then
		ascension.Value = profile.ascension
	end
end

function PlayerList.start()
	Data.onLoaded(show)
	Data.onChanged(show)
end

return PlayerList

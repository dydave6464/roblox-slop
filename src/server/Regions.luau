-- Finds out who comes into a region of a planet for the first time, pays for it and tells them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Format = require(ReplicatedStorage.Shared.Format)
local Layout = require(ReplicatedStorage.Shared.Layout)
local RegionRules = require(ReplicatedStorage.Shared.RegionRules)

local SCAN_INTERVAL = 0.5

local Regions = {}

local function look(player: Player)
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	local profile = Data.get(player)
	if not position or not profile then
		return
	end
	local region = RegionRules.at({ x = position.X, y = position.Y, z = position.Z })
	local reward = region and RegionRules.discover(profile, region)
	if not region or not reward then
		return
	end
	Data.changed(player)
	local found, all = RegionRules.count(profile, region.planetId)
	Progress.record(player, "region", 1, { planetId = region.planetId, regionId = region.id, found = found, all = all })
	Remotes.event("Discovered"):FireClient(player, { id = region.key, name = region.name, kind = "region" })
	local text = string.format("%s: +%s Coins", region.name, Format.short(reward.coins))
	if reward.fragment then
		text ..= string.format(". All %d regions of the %s: +1 blueprint fragment", all, Layout.places[region.planetId].name)
	end
	Remotes.event("Notify"):FireClient(player, text, "good")
end

function Regions.start()
	Remotes.event("Notify")
	Remotes.event("Discovered")
	task.spawn(function()
		while true do
			task.wait(SCAN_INTERVAL)
			for _, player in Players:GetPlayers() do
				Guard.run("Regions: the scan", player, look, player)
			end
		end
	end)
end

return Regions

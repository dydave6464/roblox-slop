-- First Flight in play: hears what new players do, pays each step at once and says so. Rules: FirstFlight.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local FirstFlight = require(ReplicatedStorage.Shared.FirstFlight)
local Rewards = require(ReplicatedStorage.Shared.Rewards)

local INTERVAL = 1

local FirstFlightServer = {}

local function payAndTell(player, profile, changed: boolean)
	local before = FirstFlight.doneCount(profile)
	local paid = FirstFlight.pay(profile)
	if changed or #paid > 0 then
		Data.changed(player)
	end
	for i, step in paid do
		local what = Rewards.text(step.given)
		what = if step.worn then `{what}, and they are on!` else `{step.name}. +{what}`
		Remotes.event("Notify"):FireClient(player, `First Flight {before + i}/{FirstFlight.COUNT}: {what}`, "good")
		if step.given.wing then
			Progress.wing(player, step.given.wing, "firstflight")
		end
	end
end

local function hear(player, kind, amount, detail)
	local profile = Data.get(player)
	if profile and not FirstFlight.isOver(profile) and FirstFlight.record(profile, kind, amount, detail) then
		payAndTell(player, profile, true)
	end
end

-- Taking off is not reported by anybody, and a step may wait for room in the wing storage.
local function look(player)
	local profile = Data.get(player)
	if not profile or FirstFlight.isOver(profile) then
		return
	end
	local flew = false
	if profile.firstFlight.fly ~= true then
		-- required here, not at the top: Flight need not be loaded first
		local position = require(script.Parent.Flight).position(player)
		flew = position ~= nil
			and FirstFlight.hasTakenOff({ x = position.X, y = position.Y, z = position.Z })
			and FirstFlight.record(profile, "fly", 1)
	end
	payAndTell(player, profile, flew)
end

function FirstFlightServer.start()
	Remotes.event("Notify")
	Data.onLoaded(function(player, profile)
		if FirstFlight.tickPast(profile) then
			Data.changed(player)
		end
	end)
	Progress.on(hear)
	task.spawn(function()
		while true do
			task.wait(INTERVAL)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(look, player)
				if not ok then
					warn("First Flight failed: " .. tostring(err))
				end
			end
		end
	end)
end

return FirstFlightServer

-- Server side of the codes: each once per player, a few tries a minute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CodeList = require(script.Parent.CodeList)
local Data = require(script.Parent.Data)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local CodeRules = require(ReplicatedStorage.Shared.CodeRules)

local Codes = {}

-- [user id] = times of the latest tries. By id, so that joining again does not give new ones.
local tries: { [number]: { number } } = {}

-- RedeemCode(text): returns what was given (Rewards.give), or nil, reason.
function Codes.redeem(player, text)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local times = tries[player.UserId] or {}
	tries[player.UserId] = times
	if not CodeRules.allow(times, os.clock()) then
		return nil, "too_many"
	end
	local given, reason = CodeRules.redeem(profile, CodeList, text, os.time())
	if not given then
		return nil, reason
	end
	Data.changed(player)
	if given.wing then
		Progress.wing(player, given.wing, "code")
	end
	return given
end

function Codes.start()
	Remotes.handle("RedeemCode", Codes.redeem)
	Players.PlayerRemoving:Connect(function(player)
		local times = tries[player.UserId]
		task.delay(CodeRules.per, function()
			if tries[player.UserId] == times and not Players:GetPlayerByUserId(player.UserId) then
				tries[player.UserId] = nil
			end
		end)
	end)
end

return Codes

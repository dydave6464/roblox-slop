-- More Coins for members of the game's Roblox group. Off while Social.groupId is 0.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Social = require(ReplicatedStorage.Shared.Social)

local FIRST_RETRY_SECONDS, MAX_RETRY_SECONDS = 2, 60

local Group = {}

-- Asks until there is an answer or the player is gone. Who joins the group meanwhile has the bonus from
-- the next visit on: Roblox remembers its answer until then.
local function check(player, profile)
	local delay = FIRST_RETRY_SECONDS
	while Data.get(player) == profile do
		local ok, isMember = pcall(function()
			return player:IsInGroupAsync(Social.groupId)
		end)
		if ok then
			if isMember and Data.get(player) == profile then
				profile.live.group = Social.groupBonus
				Data.changed(player)
			end
			return
		end
		task.wait(delay)
		delay = math.min(delay * 2, MAX_RETRY_SECONDS)
	end
end

function Group.start()
	if Social.groupId ~= 0 then
		Data.onLoaded(check)
	end
end

return Group

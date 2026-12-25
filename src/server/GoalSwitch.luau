-- Saves whether the player wants to see the next goal (Settings, "Goal").
local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)

local GoalSwitch = {}

-- GoalOff(off): returns true, or nil, reason.
function GoalSwitch.save(player, off)
	if type(off) ~= "boolean" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if profile.goalOff ~= off then
		profile.goalOff = off
		Data.changed(player)
	end
	return true
end

function GoalSwitch.start()
	Remotes.handle("GoalOff", Limiter.wrap("GoalOff", GoalSwitch.save))
end

return GoalSwitch

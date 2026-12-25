-- Which of the owned wing trails is worn. Flight puts it on the character, WingVisuals draws it.
local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)

local Trails = {}

-- WearTrail(trailId, or false for none): returns true, or nil, reason.
function Trails.wear(player, trailId)
	if trailId ~= false and type(trailId) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if trailId and not profile.trails[trailId] then
		return nil, "not_owned"
	end
	local worn = trailId or nil
	if profile.trail ~= worn then
		profile.trail = worn
		Data.changed(player)
	end
	return true
end

function Trails.start()
	Remotes.handle("WearTrail", Limiter.wrap("WearTrail", Trails.wear))
end

return Trails

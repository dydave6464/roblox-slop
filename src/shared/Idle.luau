-- How robots move while they stand in their place.
local Idle = {}

-- Robots that aren't listed bounce
local STYLES = {
	jellywatt = "hover", prismoth = "hover", novawyrm = "hover", astrolarch = "hover", stingjet = "hover",
	cuckoolegs = "sway", twirlina = "sway", prickleplug = "sway", snailspring = "sway",
	bobbert = "sway", calderox = "sway", glaciostag = "sway", tumbletread = "sway",
}

function Idle.styleOf(robotId)
	return STYLES[robotId] or "bounce"
end

-- Where the robot is after t seconds, compared with its own place. Its feet are the centre.
function Idle.offset(style, t)
	if style == "hover" then
		return CFrame.new(0, 0.7 + 0.6 * math.sin(t * 1.6), 0) * CFrame.Angles(0, 0.2 * math.sin(t * 0.8), 0)
	elseif style == "sway" then
		return CFrame.Angles(0, 0, math.rad(5) * math.sin(t * 2.2))
	elseif style == "fight" then
		local jump = math.abs(math.sin(t * 5))
		return CFrame.new(0, 3 * jump * (1 - jump) * 4, -6 * jump) * CFrame.Angles(-0.3 * jump, 0, 0)
	end
	-- A soft hop with a small turn
	return CFrame.new(0, 0.35 - 0.35 * math.cos(t * 5), 0) * CFrame.Angles(0, 0.08 * math.sin(t * 2.5), 0)
end

return Idle

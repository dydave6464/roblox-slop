-- The aura of rare robots: dragon scales that lie flat on the skin, with a wave of light running over them.
-- Only numbers: RobotLooks shows them. Where they lie: ScaleSpots (robots/build/export_scales.py).
local Scales = {}

Scales.Round = 4 -- seconds from one wave to the next
Scales.Bigger = 1.05 -- than the spots were measured for; more, and they stick out on thin legs

-- color: of the scales. hot: in the middle of the wave, unless the robot is from an event. share: how many it has.
-- A rarity that isn't here has no aura.
Scales.Looks = {
	laser = { color = "ff3d81", hot = "ff9a5c", share = 0.65 },
	fusion = { color = "b56bff", hot = "ff6fe0", share = 0.85 },
	starcore = { color = "ffc93a", hot = "ff7a14", share = 1 },
	galaxy = { color = "2ee6c8", hot = "6a8cff", share = 1 },
	["black-hole"] = { color = "ff8a1f", hot = "ff3b1f", share = 1 },
	infinity = { color = "f4f0ff", hot = "ff8af0", share = 1 },
}

function Scales.count(rarity, all)
	local look = Scales.Looks[rarity]
	return if look then math.ceil(all * look.share) else 0
end

-- along: -0.5 at the tail to 0.5 at the head. up: 0 at the feet to 1 at the top. From 0.25 (calm) to 1
function Scales.light(along, up, t)
	local wave = (t / Scales.Round) % 1 * 1.9 - 0.95
	local away = along + 0.25 * (up - 0.5) - wave
	return 0.25 + 0.75 * math.exp(-away * away * 24)
end

return Scales

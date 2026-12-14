-- The aura of rare robots: a soft edge of light round their whole body, with a calm wave from tail to head.
-- Only numbers: RobotLooks shows it. It lies on the skin, so nothing sticks out of the robot.
local Aura = {}

Aura.Round = 4 -- seconds from one wave to the next
Aura.Above = 0.05 -- studs the edge lies above the skin, so that the two don't flicker

-- color: of the edge. hot: in the middle of the wave, unless the robot is from an event. power: how strong it gets.
-- A rarity that isn't here has no aura.
Aura.Looks = {
	laser = { color = "ff3d81", hot = "ff9a5c", power = 2.6 },
	fusion = { color = "b56bff", hot = "ff6fe0", power = 3.4 },
	starcore = { color = "ffc93a", hot = "ff7a14", power = 4.2 },
	galaxy = { color = "2ee6c8", hot = "6a8cff", power = 4.4 },
	["black-hole"] = { color = "ff8a1f", hot = "ff3b1f", power = 4.6 },
	infinity = { color = "f4f0ff", hot = "ff8af0", power = 4.8 },
}

-- along: -0.5 at the tail to 0.5 at the head. up: 0 at the feet to 1 at the top. From 0.25 (calm) to 1
function Aura.light(along, up, t)
	local wave = (t / Aura.Round) % 1 * 1.9 - 0.95
	local away = along + 0.25 * (up - 0.5) - wave
	return 0.25 + 0.75 * math.exp(-away * away * 24)
end

-- The Transparency of the edge. Below 0 the material ForceField shines stronger and its edge gets wider;
-- at -20 it covers the whole robot.
function Aura.clear(rarity, light)
	return -Aura.Looks[rarity].power * light
end

-- Whether a piece of this size gets an edge, on a robot this long. Teeth and bolts would only cost time.
function Aura.covers(size, length)
	return math.max(size.X, size.Y, size.Z) > length * 0.08
end

return Aura

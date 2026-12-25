-- The one limit for how bright a light of the world may be. Beside a stronger one white clothes burn out to
-- a glowing blot; at this value their folds still show three studs away, also where two lights meet, and the
-- places glow as before, because their glow comes from the Neon itself. Chosen from pictures in Studio.
-- (The guardians have lights of their own: they are far larger than a player, whom these reach only at
-- their feet.)
local WorldLight = {}

WorldLight.MAX = 0.8
-- Where several meet, all of them together: each brightness times (1 - distance / range) squared.
WorldLight.MAX_TOGETHER = 1.3

-- The brightness a light gets when it asks for `wanted`. The builders' numbers may stay above the limit: they
-- say which light is meant to be the stronger one, should the limit ever rise.
function WorldLight.of(wanted: number): number
	return math.min(wanted, WorldLight.MAX)
end

-- For a clone of an imported model, which keeps the lights it was made with: none stays brighter than the
-- limit. Answers the clone.
function WorldLight.limit(model)
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			d.Brightness = WorldLight.of(d.Brightness)
		end
	end
	return model
end

-- The same for a guardian, which has values of its own. All its lights are lowered by the same share, so that
-- the strongest ends at them and the others stay weaker than it.
function WorldLight.limitGuardian(model, brightness: number, range: number)
	local lights, brightest, widest = {}, 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			table.insert(lights, d)
			brightest, widest = math.max(brightest, d.Brightness), math.max(widest, d.Range)
		end
	end
	for _, l in lights do
		l.Brightness *= math.min(1, brightness / math.max(brightest, 1e-3))
		l.Range *= math.min(1, range / math.max(widest, 1e-3))
	end
	return model
end

return WorldLight

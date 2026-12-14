-- How each Power Core glows, moves and sparkles. Only for looks. Change the effects here.
local CoreEffects = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local FAR = 140 -- studs; cores further away lose their light and particles
-- Normal cores have no light and no pillar, so only cores from an event give light (the user's wish).
-- This is only the light and the pillar. For the shining of the core itself see SHINES.
CoreEffects.NormalGlow = false

-- The rarities whose cores may shine (Neon). The earlier ones are plain and never shine.
local SHINES = { laser = true, fusion = true, starcore = true, galaxy = true, ["black-hole"] = true, infinity = true }

-- Whether a core of this rarity may shine. Unknown rarities do not.
function CoreEffects.shines(rarity)
	return SHINES[rarity] == true
end

local CARRIED = 0.35 -- part of the particles that stays while a player carries the core

-- range: how far the light reaches, in studs. turn: turns per second. beam: height in studs.
-- Particles use the colour of the core's glowing part, unless they have their own.
-- at: "body" is all around the core, "top" and "bottom" are single points.
-- "arms" are 3 points beside the core that turn with it, so they leave curved tails.
CoreEffects.Looks = {
	scrap = {
		range = 8, turn = 0.05,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 12, life = { 0.5, 0.9 }, speed = { 6, 10 }, size = { 0.8, 0 }, fall = -18, spread = 60, color = "ff7a1a" },
			{ at = "top", texture = SMOKE, rate = 3, life = { 1.2, 2 }, speed = { 1.5, 2.5 }, size = { 0.6, 2 }, spread = 12, color = "3d3a36", clear = 0.25, dull = true },
		},
	},
	["wind-up"] = {
		range = 10, tick = 12, -- steps in a full turn, one a second
		particles = {
			{ at = "body", texture = SPARKLE, burst = 12, life = { 0.4, 0.7 }, speed = { 3, 6 }, size = { 0.9, 0 }, spread = 180, color = "ffd27a" },
		},
	},
	battery = {
		range = 12, turn = 0.1,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 20, life = { 0.8, 1.3 }, speed = { 2, 3.5 }, size = { 0.9, 0 }, spread = 4, color = "12c95a" },
		},
	},
	turbo = {
		range = 14, turn = 0.9,
		particles = {
			{ at = "bottom", texture = FIRE, rate = 50, life = { 0.2, 0.35 }, speed = { 7, 10 }, size = { 2, 0.3 }, spread = 6, down = true, shine = 1 },
			{ at = "body", texture = SPARKLE, rate = 10, life = { 0.3, 0.5 }, speed = { 8, 11 }, size = { 0.8, 0 }, spread = 4, down = true, color = "dff5ff", streak = true },
		},
	},
	laser = {
		range = 16, turn = 0.2, beam = 14, beamWidth = 0.6,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 14, life = { 0.25, 0.45 }, speed = { 0, 0.5 }, size = { 1.3, 0 }, spread = 180, color = "ffd0e0" },
		},
	},
	fusion = {
		range = 19, turn = 0.25, arcs = 3,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 30, life = { 0.5, 0.7 }, speed = { 2.5, 3.5 }, size = { 0.9, 0.2 }, spread = 0, inward = true },
		},
	},
	starcore = {
		range = 24, turn = 0.08, beam = 160, beamWidth = 2.4, beamFar = true,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 16, life = { 0.8, 1.5 }, speed = { 1.5, 3 }, size = { 0.9, 0 }, spread = 180 },
			{ at = "body", texture = SPARKLE, rate = 5, life = { 0.5, 0.8 }, speed = { 0, 0.5 }, size = { 2, 0 }, spread = 180, color = "fff8dc" },
		},
	},
	galaxy = {
		range = 29, turn = 0.4, beam = 190, beamWidth = 2.8, beamFar = true,
		particles = {
			{ at = "arms", texture = SPARKLE, rate = 22, life = { 0.8, 1.2 }, speed = { 0, 0.2 }, size = { 1, 0.1 }, spread = 180 },
			{ at = "body", texture = SPARKLE, rate = 8, life = { 1, 1.8 }, speed = { 0.5, 1.5 }, size = { 0.7, 0 }, spread = 180, color = "8fa2ff" },
		},
	},
	["black-hole"] = {
		range = 35, turn = 0.55, beam = 220, beamWidth = 3.2, beamFar = true,
		particles = {
			{ at = "body", texture = SPARKLE, rate = 45, life = { 0.5, 0.8 }, speed = { 3, 4.5 }, size = { 1.1, 0.1 }, spread = 0, inward = true },
			{ at = "arms", texture = FIRE, rate = 20, life = { 0.3, 0.5 }, speed = { 0, 0.3 }, size = { 1.1, 0.2 }, spread = 180, shine = 1 },
		},
	},
	infinity = {
		range = 42, turn = 0.12, beam = 260, beamWidth = 3.8, beamFar = true, rainbow = 12, -- seconds for every colour
		particles = {
			{ at = "body", texture = SPARKLE, rate = 24, life = { 1, 1.8 }, speed = { 1.5, 3 }, size = { 1.1, 0 }, spread = 180, rainbow = true },
			{ at = "arms", texture = SPARKLE, rate = 12, life = { 0.8, 1.2 }, speed = { 0, 0.2 }, size = { 1.2, 0 }, spread = 180, rainbow = true },
		},
	},
}

-- Where the core is after t seconds, compared with its own spot
function CoreEffects.motion(rarity, t)
	local look = CoreEffects.Looks[rarity]
	if not look then
		return CFrame.identity
	end
	local turns
	if look.tick then
		local step = math.floor(t)
		local part = math.min((t - step) / 0.25, 1) -- turns for a quarter second, then rests
		turns = (step + part * part * (3 - 2 * part)) / look.tick
	else
		turns = t * look.turn
	end
	return CFrame.new(0, 0.35 - 0.35 * math.cos(t * 1.8), 0) * CFrame.Angles(0, turns * 2 * math.pi, 0)
end

local GLOW = {
	-- A bad light bulb
	scrap = function(t) return 0.72 + 0.14 * math.sin(t * 7) + 0.12 * math.sin(t * 11.3) end,
	-- Bright at each tick
	["wind-up"] = function(t) return 0.6 + 0.35 * (1 - t % 1) ^ 2 end,
	-- Fills up, then starts again
	battery = function(t) return 0.5 + 0.5 * math.sin(math.pi * (t / 2 % 1)) end,
	turbo = function(t) return 0.88 + 0.1 * math.sin(t * 15) end,
	laser = function(t) return 0.75 + 0.25 * math.sin(t * 9) end,
	fusion = function(t) return 0.75 + 0.2 * math.sin(t * 3) end,
	starcore = function(t) return 0.85 + 0.15 * math.sin(t * 1.5) end,
	galaxy = function(t) return 0.85 + 0.15 * math.sin(t * 2) end,
	-- Swallows its own light, then flares up
	["black-hole"] = function(t) return 0.45 + 0.55 * math.abs(math.sin(t * 1.2)) end,
	infinity = function(t) return 0.9 + 0.1 * math.sin(t) end,
}

-- How bright the light is after t seconds, from 0 to 1. Never more than 3 flashes a second.
function CoreEffects.glow(rarity, t)
	return GLOW[rarity](t)
end

-- The colour after t seconds, or nil for cores that always keep the colour of their glowing part
function CoreEffects.color(rarity, t)
	local seconds = CoreEffects.Looks[rarity].rainbow
	return seconds and Color3.fromHSV(t / seconds % 1, 0.65, 1) or nil
end

-- What to show at this distance: part of the particles (0 to 1), the light, and the beam's height
function CoreEffects.view(rarity, distance, carried)
	local look, near = CoreEffects.Looks[rarity], distance < FAR
	return {
		particles = if not near then 0 elseif carried then CARRIED else 1,
		light = near,
		beam = if not carried and (near or look.beamFar) then look.beam or 0 else 0,
	}
end

return CoreEffects

-- How event cores look and move, for each event and tier. Only for looks. Change them here.
-- A tier has everything of the tiers below it, unless it gives its own.
local TraitLooks = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

-- orbit: n shapes turning round the core. Sizes are parts of the core's height.
--   long: how many times longer along the circle, so that many of them make a ring.
--   pulse: seconds in which they fly out and slam back. up: height above the middle.
-- spikes: n points that grow out of the ground and sink back. wave: a ring running over the
-- ground. strike: lightning from the sky. shell: a ball round the core that bursts.
-- every: seconds. beam: pillar height in studs. float: studs above its place.
TraitLooks.Looks = {
	storm = { color = "ffe94a", body = "3a4468", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 10, life = { 0.2, 0.4 }, speed = { 4, 8 }, size = { 0.8, 0 }, spread = 180, color = "bfe3ff", shine = 1 } } },
		{ particles = { { at = "body", texture = SPARKLE, burst = 14, life = { 0.2, 0.4 }, speed = { 8, 13 }, size = { 1, 0 }, spread = 180, color = "ffe94a", shine = 1 } } },
		{ orbit = { n = 5, shape = "Ball", color = "8d99b8", size = 0.5, radius = 0.45, up = 1.1, turn = 0.15 }, beam = 60, arcs = 2 },
		{ orbit = { n = 9, shape = "Ball", color = "59658a", size = 0.6, radius = 0.9, up = 1.1, turn = 0.6 }, float = 5, strike = { every = 4 }, wave = { every = 4, radius = 26 }, beam = 150 },
	} },
	freeze = { color = "b8f6ff", body = "bfe6f7", tiers = {
		{ particles = { { at = "bottom", texture = SMOKE, rate = 5, life = { 1.5, 2.5 }, speed = { 0.5, 1 }, size = { 1.5, 4 }, spread = 80, color = "d8f3ff", clear = 0.6 } } },
		{ particles = { { at = "body", texture = SPARKLE, rate = 8, life = { 0.8, 1.4 }, speed = { 0.5, 1 }, size = { 0.7, 0 }, spread = 180, color = "ffffff", fall = -3 } } },
		{ spikes = { n = 8, radius = 0.8, height = 0.8, every = 5, color = "7fd4ff" }, beam = 60 },
		{ spikes = { n = 13, radius = 0.95, height = 1.05, every = 6, color = "7fd4ff" }, shell = { every = 6, color = "cfefff", clear = 0.45 }, wave = { every = 6, radius = 30 }, float = 4, beam = 150,
			particles = { { at = "body", texture = SPARKLE, rate = 40, life = { 2, 3 }, speed = { 5, 8 }, size = { 0.6, 0.2 }, spread = 180, color = "ffffff" } } },
	} },
	dark = { color = "3dffd2", body = "15121d", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 5, life = { 0.5, 1 }, speed = { 0, 0.5 }, size = { 1, 0 }, spread = 180, color = "3dffd2", shine = 1 } } },
		{ particles = { { at = "arms", texture = SPARKLE, rate = 14, life = { 0.5, 0.8 }, speed = { 0, 0.1 }, size = { 0.9, 0 }, spread = 180, color = "ff3df0", shine = 1 } } },
		{ orbit = { n = 5, shape = "Block", color = "3dffd2", glow = true, size = 0.09, long = 5, radius = 1.2, up = 0, turn = -0.5 }, beam = 60 },
		{ orbit = { n = 22, shape = "Block", color = "ff5a1f", glow = true, size = 0.1, long = 3.4, radius = 1.15, up = 0, turn = 0.9 }, shell = { every = 5, color = "050308", clear = 0 }, wave = { every = 5, radius = 34 }, float = 4, beam = 170,
			particles = { { at = "body", texture = SPARKLE, rate = 40, life = { 0.6, 0.9 }, speed = { 5, 7 }, size = { 1, 0.1 }, spread = 0, inward = true, color = "b06bff" } } },
	} },
	gold = { color = "ffd54a", body = "e0a020", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 5, life = { 0.5, 0.9 }, speed = { 0, 0.4 }, size = { 1.4, 0 }, spread = 180, color = "fff2a6", shine = 1 } } },
		{ particles = { { at = "body", texture = SPARKLE, rate = 12, life = { 0.8, 1.2 }, speed = { 2, 4 }, size = { 0.8, 0 }, spread = 180, color = "ffd54a", fall = -8 } } },
		{ orbit = { n = 6, shape = "Coin", color = "ffc21a", size = 0.28, radius = 1.15, up = 0.1, turn = 0.35 }, beam = 70 },
		{ orbit = { n = 12, shape = "Coin", color = "ffc21a", size = 0.34, radius = 1.4, up = 0.1, turn = 0.6, pulse = 5 }, wave = { every = 2.5, radius = 26 }, float = 5, beam = 180,
			particles = { { at = "bottom", texture = SPARKLE, rate = 45, life = { 1, 1.5 }, speed = { 14, 20 }, size = { 1, 0.3 }, spread = 14, color = "ffd54a", fall = -30 } } },
	} },
	meteor = { color = "ff8a24", body = "3b2b2a", tiers = {
		{ particles = { { at = "top", texture = SMOKE, rate = 6, life = { 1, 2 }, speed = { 2, 4 }, size = { 0.8, 3 }, spread = 15, color = "4a403c", clear = 0.35, dull = true } } },
		{ particles = { { at = "body", texture = FIRE, rate = 16, life = { 0.4, 0.7 }, speed = { 2, 4 }, size = { 1.4, 0.2 }, spread = 30, shine = 1 } } },
		{ orbit = { n = 6, shape = "Rock", color = "4a3734", size = 0.22, radius = 0.95, up = 0.1, turn = 0.3 }, beam = 60,
			particles = { { at = "bottom", texture = FIRE, rate = 10, life = { 0.5, 0.9 }, speed = { 1, 2 }, size = { 1, 0.2 }, spread = 40, down = true, fall = -12, shine = 1 } } },
		{ orbit = { n = 14, shape = "Rock", color = "2e2224", size = 0.3, radius = 1.3, up = 0.1, turn = 0.25, pulse = 4 }, wave = { every = 4, radius = 30 }, float = 5, beam = 170 },
	} },
}

local function split(trait)
	local id, tier = string.match(trait or "", "^(%a+)(%d)$")
	return TraitLooks.Looks[id or ""], tonumber(tier), id
end

local made = {}
function TraitLooks.get(trait)
	if made[trait or ""] then
		return made[trait]
	end
	local event, tier = split(trait)
	if not event or not event.tiers[tier] then
		return nil
	end
	local look = { color = event.color, body = event.body, particles = {} }
	for i = 1, tier do
		for key, value in event.tiers[i] do
			if key == "particles" then
				for _, spec in value do
					table.insert(look.particles, spec)
				end
			else
				look[key] = value
			end
		end
	end
	made[trait] = look
	return look
end

-- A bump from 0 to 1 and back, between two parts of a loop
local function bump(u, from, to)
	return if u > from and u < to then math.sin(math.pi * (u - from) / (to - from)) else 0
end

local MOVE = {
	-- Trembles; from tier 2 it jumps every 2 seconds
	storm = function(t, tier)
		local shake = 0.06 * tier
		local jump = if tier > 1 then bump(t / 2 % 1, 0, 0.25) * 2 else 0
		return CFrame.new(shake * math.sin(t * 41), jump, shake * math.sin(t * 37)) * CFrame.Angles(0, t * 0.5, 0)
	end,
	-- Turns slowly; from tier 2 it stops for a moment and shivers
	freeze = function(t, tier)
		local u = t / 5 % 1
		local turned = if tier > 1 then math.floor(t / 5) + math.min(u / 0.7, 1) else t / 5
		local shiver = if tier > 1 and u > 0.7 then 0.05 * math.sin(t * 50) else 0
		return CFrame.new(shiver, 0, 0) * CFrame.Angles(0, turned * math.pi / 2, 0)
	end,
	-- Quick quarter steps
	dark = function(t, tier)
		local step, u = math.floor(t), t % 1
		local q = if tier > 1 then math.min(u / 0.12, 1) else u
		return CFrame.Angles(0, (step + q) * math.pi / 2, 0)
	end,
	-- Like a tossed coin: spins fast, comes down, bounces twice
	gold = function(t, tier)
		if tier == 1 then
			return CFrame.new(0, 0.3 - 0.3 * math.cos(t * 1.8), 0) * CFrame.Angles(0, t, 0)
		end
		local u = t / 3 % 1
		local high = bump(u, 0, 0.6) * 3 + bump(u, 0.6, 0.8) * 0.9 + bump(u, 0.8, 0.92) * 0.35
		return CFrame.new(0, high, 0) * CFrame.Angles(0, (math.floor(t / 3) + 1 - (1 - u) ^ 2) * 4 * math.pi, 0)
	end,
	-- Rocks heavily from side to side
	meteor = function(t, tier)
		local lean = if tier > 1 then 0.16 else 0.05
		return CFrame.Angles(lean * math.sin(t * 2.2), t * 0.2, lean * math.cos(t * 2.2))
	end,
}

function TraitLooks.motion(trait, t)
	local _, tier, id = split(trait)
	local look = TraitLooks.get(trait)
	if not look then
		return CFrame.identity
	end
	return CFrame.new(0, look.float or 0, 0) * MOVE[id](t, tier)
end

-- How much bigger the core is at this moment
function TraitLooks.scale(trait, t)
	local _, tier, id = split(trait)
	if id == "meteor" and tier > 1 then
		return 1 + 0.07 * (0.5 + 0.5 * math.sin(t * 3)) * (tier - 1)
	end
	return 1
end

function TraitLooks.light(trait, t)
	local _, _, id = split(trait)
	if id == "storm" then
		return 0.75 + 0.25 * bump(t / 2 % 1, 0, 0.3)
	elseif id == "dark" then
		return if t % 1 < 0.15 then 0.1 else 1 -- out for a moment, once a second
	elseif id == "meteor" then
		return 0.8 + 0.2 * math.sin(t * 3)
	end
	return 0.85 + 0.15 * math.sin(t * 1.5)
end

return TraitLooks

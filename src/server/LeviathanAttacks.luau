-- The attacks of the Rift Leviathan, made of the same pieces as those of the other guardians (BossAttacks, where
-- `p`, `targets` and `fight` are explained). It does not walk: its breath and its roar begin under its head at
-- one edge of the arena, its tail falls from the other. For everybody in the arena they are the same, one
-- player or twelve; only the shards are more for a crowd.
--
-- Each answers how many seconds from now the floor is free again. The next attack begins after that, so that two of
-- them never close a way out together. tests/leviathan_attacks.spec.luau looks for the way out, from everywhere.
local Shared = game:GetService("ReplicatedStorage").Shared
local AttackZones = require(Shared.AttackZones)
local LeviathanRig = require(Shared.LeviathanRig)
local BossAttacks = require(script.Parent.BossAttacks)

local LeviathanAttacks = {}

-- A place on the floor as LeviathanRig counts: from its middle, the head at +z. p.far: that way in the world.
local function floorAt(p, x: number, z: number)
	return Vector3.new(p.center.X + p.far.Z * x + p.far.X * z, p.groundY, p.center.Z - p.far.X * x + p.far.Z * z)
end

-- How far somebody is from a place on the floor, across (x) and along (z).
local function offset(p, from, at)
	local way = at - from
	return p.far.Z * way.X - p.far.X * way.Z, p.far.X * way.X + p.far.Z * way.Z
end

local function anyOf(targets, fight)
	return targets[fight.random:NextInteger(1, #targets)]
end

---------------------------------------------------------------- the breath
-- A wall of light that crosses a wedge of the floor from its right to its left, aimed at one of the players.
-- Too high to jump: out of the wedge, or through the light with a roll. `inner` is as near as the edge of the floor.
local BREATH = { angle = 34, inner = 4, reach = 215, warning = 2.5, damage = 40 }
local function breath(p, targets, fight)
	local from = floorAt(p, 0, LeviathanRig.MOUTH)
	local x, z = offset(p, from, anyOf(targets, fight).root.Position)
	local turn = math.atan2(-x, -z) -- to its own left
	local to = floorAt(p, -math.sin(turn) * BREATH.reach, LeviathanRig.MOUTH - math.cos(turn) * BREATH.reach)
	local zone = {
		shape = "fan", from = from, to = to, angle = BREATH.angle, inner = BREATH.inner,
		seconds = LeviathanRig.SWEEP, turn = math.deg(turn), height = AttackZones.TALL, look = "rift",
	}
	local landsAt = BossAttacks.announce(p, fight, "rift_breath", { zone }, BREATH.warning)
	BossAttacks.crossing(p, fight, zone, landsAt, BREATH.damage, zone.seconds, function(at)
		return AttackZones.fanShare(zone, at) * zone.seconds
	end, function(at)
		return AttackZones.inside(zone, at)
	end)
	return BREATH.warning + zone.seconds
end

---------------------------------------------------------------- the tail
-- It falls across the floor through one of the players; below half health a second time, through another.
local SLAM = { width = 26, warning = 2, damage = 45 }

local function lane(p, target)
	local from = floorAt(p, 0, -LeviathanRig.TAIL)
	local x, z = offset(p, from, target.root.Position)
	local most = LeviathanRig.TAIL_TURN
	local turn = math.clamp(math.deg(math.atan2(x, z)), -most, most)
	local reach = LeviathanRig.TAIL_REACH
	local to = floorAt(p, math.sin(math.rad(turn)) * reach, math.cos(math.rad(turn)) * reach - LeviathanRig.TAIL)
	return { shape = "line", from = from, to = to, width = SLAM.width, turn = turn }
end

local function slam(p, targets, fight)
	BossAttacks.shuffle(fight.random, targets)
	-- at those it can reach, if there are any: it does not come as far as under its head
	local reached = {}
	for _, target in targets do
		if AttackZones.inside(lane(p, target), target.root.Position) then
			table.insert(reached, target)
		end
	end
	local aims = if #reached > 0 then reached else targets
	local zones = { lane(p, aims[1]) }
	if p.angry then
		zones[2] = lane(p, aims[2] or aims[1])
		zones[2].after = LeviathanRig.SLAM_GAP
	end
	BossAttacks.strike(p, fight, "tail_slam", zones, AttackZones.TALL, SLAM.damage, { warning = SLAM.warning })
	return SLAM.warning + (zones[#zones].after or 0)
end

---------------------------------------------------------------- the shards
-- One under each player, and more beside them. They never touch: between any two of them is a way for a whole
-- server, and out of each it is no further than its radius.
local SHARDS = { radius = 12, apart = 32, more = 5, angry = 9, warning = 2, damage = 35, spread = 0.5 }

local function shards(p, targets, fight)
	local centers = {}
	local function try(at)
		for _, other in centers do
			if (other - at).Magnitude < SHARDS.apart then
				return
			end
		end
		table.insert(centers, at)
	end
	BossAttacks.shuffle(fight.random, targets)
	for _, e in targets do
		try(Vector3.new(e.root.Position.X, p.groundY, e.root.Position.Z))
	end
	local wanted = #centers + (if p.angry then SHARDS.angry else SHARDS.more)
	for _ = 1, 60 do
		if #centers >= wanted then
			break
		end
		local a = fight.random:NextNumber(0, math.pi * 2)
		local out = math.sqrt(fight.random:NextNumber(0, 1)) * (p.radius - SHARDS.radius)
		try(floorAt(p, math.cos(a) * out, math.sin(a) * out))
	end
	local zones = {}
	for i, center in centers do
		-- one after another, like rain; in the order in which they land (BossAttacks.strike)
		zones[i] = { shape = "circle", center = center, radius = SHARDS.radius, after = (i - 1) / #centers * SHARDS.spread }
	end
	BossAttacks.strike(p, fight, "rift_shards", zones, AttackZones.TALL, SHARDS.damage, { warning = SHARDS.warning })
	return SHARDS.warning + SHARDS.spread
end

---------------------------------------------------------------- the roar
-- A ring that runs from under its head over the whole floor: over it with a jump, or through it with a roll.
local ROAR = { speed = 60, thickness = 10, damage = 40 }
local function roar(p, _targets, fight)
	local mouth = floorAt(p, 0, LeviathanRig.MOUTH)
	local ring = { maxRadius = LeviathanRig.MOUTH + p.radius, speed = ROAR.speed, thickness = ROAR.thickness, look = "rift" }
	local warning = BossAttacks.wave(p, fight, "rift_roar", ring, ROAR.damage, mouth)
	return warning + (ring.maxRadius + ring.thickness) / ring.speed
end

-- kind -> function(p, targets, fight) -> seconds; targets: at least one
LeviathanAttacks.kinds = {
	rift_breath = breath,
	tail_slam = slam,
	rift_shards = shards,
	rift_roar = roar,
}

-- The order in which it goes through them, and from half its health on, when `p.angry` is set. That begins
-- with the roar.
LeviathanAttacks.calm = { "rift_breath", "rift_shards", "tail_slam" }
LeviathanAttacks.angry = { "rift_roar", "tail_slam", "rift_shards", "rift_breath" }
LeviathanAttacks.REST = { calm = 1.2, angry = 0.7 } -- seconds between two of them

return LeviathanAttacks

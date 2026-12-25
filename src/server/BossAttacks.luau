-- The attacks of the guardians: what each one marks on the ground, and whom it hurts when it lands. Which
-- guardian has which stands in Catalog.bosses; its pose in BossRig. Boss runs them and lends the rest:
--   fight.announce(p, kind, zones, landsAt, warning)  shows the zones to everybody, `warning` seconds ahead
--   fight.targets(p)                         the living players in this fight: { player, root, humanoid }
--   fight.living()                           all living players
--   fight.hurt(p, entry, amount)
--   fight.pad(planetId)                      the middle of the planet's landing pad, or nil
--   fight.random                             a Random
-- Every zone says how high it is (AttackZones.LOW, TALL or a number): so high it is drawn, so high it hurts.
-- An attack adds an entry to p.pending: from landsAt on its update(serverNow) runs until it answers true.
local Shared = game:GetService("ReplicatedStorage").Shared
local AttackZones = require(Shared.AttackZones)
local BossRig = require(Shared.BossRig)
local Catalog = require(Shared.Catalog)

local C = Catalog.constants

local PAD_SAFE_RADIUS = 30 -- aimed lanes do not hurt this close to the landing pad

local BossAttacks = {}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function groundPoint(p, v)
	return Vector3.new(v.X, p.groundY, v.Z)
end

-- Is somebody low enough for this zone? Every attack asks this one.
local function reaches(p, zone, position)
	return AttackZones.reaches(zone, position.Y - p.groundY)
end

-- Shows the zones; answers when they land. warning: seconds before that, if not the usual ones. It must
-- leave half a second to see it before a run that leads out from anywhere (tests/positions.spec.luau).
local function announce(p, fight, kind, zones, warning)
	warning = warning or C.telegraphSeconds
	local landsAt = workspace:GetServerTimeNow() + warning
	fight.announce(p, kind, zones, landsAt, warning)
	return landsAt
end

local function shuffle(random, list)
	for i = #list, 2, -1 do
		local j = random:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

-- Zones (AttackZones), each `height` high and landing in its own time; each player is hurt once at most.
-- options: padSafe, warning (seconds).
local function strike(p, fight, kind, zones, height, damage, options)
	for _, zone in zones do
		zone.height = height
	end
	local landsAt = announce(p, fight, kind, zones, options.warning)
	local landed, struck = 0, {} -- zones, in their order; [player] = true
	table.insert(p.pending, {
		landsAt = landsAt,
		update = function(serverNow)
			local first = landed + 1
			while zones[landed + 1] and serverNow - landsAt >= (zones[landed + 1].after or 0) do
				landed += 1
			end
			local pad = options.padSafe and fight.pad(p.planetId)
			for _, e in fight.targets(p) do
				-- the pad is where the defeated come back
				if pad and (flat(e.root.Position) - flat(pad)).Magnitude <= PAD_SAFE_RADIUS then
					continue
				end
				for i = first, landed do
					if not struck[e.player] and AttackZones.inside(zones[i], e.root.Position) and reaches(p, zones[i], e.root.Position) then
						struck[e.player] = true
						fight.hurt(p, e, damage)
					end
				end
			end
			return landed == #zones
		end,
	})
end

-- Lanes from the boss toward up to `count` players; without that many the rest fan out beside the first.
-- They reach everybody in the fight: the boss stays inside the arena, they within 20 studs of it.
local function lanes(p, targets, fight, count, width)
	local from, length = groundPoint(p, p.pos), p.radius * 2 + 20
	shuffle(fight.random, targets)
	local zones, first = {}, nil
	for i = 1, count do
		local e = targets[i]
		local dir = nil
		if e then
			local d = flat(e.root.Position - p.pos)
			if d.Magnitude > 0.1 then
				dir = d.Unit
			end
		end
		if not dir then
			local base = first or Vector3.new(1, 0, 0)
			local angle = (if i % 2 == 0 then 1 else -1) * 0.45 * (i - 1)
			dir = (CFrame.Angles(0, angle, 0) * base)
		end
		first = first or dir
		zones[i] = { shape = "line", from = from, to = from + dir * length, width = width }
	end
	return zones
end

-- `count` circles under the players; more than there are players fall beside them.
local function circlesUnder(p, targets, fight, count, radius)
	shuffle(fight.random, targets)
	local zones = {}
	for i = 1, count do
		local e = targets[(i - 1) % #targets + 1]
		local c = groundPoint(p, e.root.Position)
		if i > #targets then
			local a = fight.random:NextNumber(0, math.pi * 2)
			c += Vector3.new(math.cos(a), 0, math.sin(a)) * fight.random:NextNumber(6, 16)
		end
		zones[i] = { shape = "circle", center = c, radius = radius }
	end
	return zones
end

-- A zone that crosses a place in its own time hurts each player once, when it comes to where they are then,
-- unless they are over it. comes(position): seconds from the landing; hits(position): whether it comes by
-- there at all. lasts: seconds.
local function crossing(p, fight, zone, landsAt, damage, lasts, comes, hits)
	local passed = {} -- [player] = true once it went past (hit or dodged)
	table.insert(p.pending, {
		landsAt = landsAt,
		update = function(serverNow)
			local since = serverNow - landsAt
			local targets = {}
			for _, e in fight.targets(p) do
				targets[e.player] = true
			end
			-- everyone is marked as it goes by, so joining the fight later cannot bring it back
			for _, e in fight.living() do
				if not passed[e.player] and since >= comes(e.root.Position) then
					passed[e.player] = true
					if targets[e.player] and hits(e.root.Position) and reaches(p, zone, e.root.Position) then
						fight.hurt(p, e, damage)
					end
				end
			end
			return since >= lasts
		end,
	})
end

-- A ring that runs outward from the boss (or `from`) and hurts each player once as it passes, unless they jump
-- over it.
local function wave(p, fight, kind, ring, damage, from)
	local center = from or groundPoint(p, p.pos)
	ring.shape, ring.center, ring.radius, ring.height = "ring", center, 0, AttackZones.LOW
	local landsAt = announce(p, fight, kind, { ring })
	crossing(p, fight, ring, landsAt, damage, (ring.maxRadius + ring.thickness) / ring.speed, function(at)
		return (flat(at) - flat(center)).Magnitude / ring.speed
	end, function()
		return true
	end)
	return landsAt - workspace:GetServerTimeNow()
end

-- The guardian stands still until the blow has landed; with a zone it faces along it.
local HOLD = 0.35 -- BossRig.HOLD
local function hold(p, zone, seconds)
	p.heldUntil = workspace:GetServerTimeNow() + (seconds or C.telegraphSeconds) + HOLD
	if zone then
		p.facing = (zone.to - zone.from).Unit
	end
end

---------------------------------------------------------------- the Blight Hydra
-- Where its five heads come down, from its middle, in their order: to its right, to its front.
local BITES = { { 31, 29 }, { 15, 33 }, { -1, 47 }, { -16, 39 }, { -31, 29 } }
local BITE_RADIUS, BITE_GAP = 10, 0.3 -- the gap: BossRig.HYDRA_GAP
local BITE_REACH = 62 -- it bites only when somebody is as near as this

-- Pools never touch, so that there is always ground between them to run on. One under somebody higher than a
-- jump, on a post of the arena, is TALL: it reaches up to them, where neither bites nor venom would.
local POOL = { inner = 8, outer = 14, grows = 2, stays = 4, height = 2 } -- height: one jumps over it, and is hurt when coming down
local POOLS_LEAST, POOLS_MOST = 3, 5
local POOL_APART = 2 * POOL.outer + 6
local POOL_TICK, POOL_DAMAGE = 0.5, 8 -- seconds, for whoever stands in one

local function isHigh(p, e)
	return AttackZones.overJump(e.root.Position.Y - p.groundY)
end

-- The pools' middles, and how many of them, the first ones, are under somebody high up.
local function poolCenters(p, targets, fight)
	local centers, high = {}, 0
	local function try(at)
		for _, other in centers do
			if (other - at).Magnitude < POOL_APART then
				return
			end
		end
		table.insert(centers, at)
	end
	shuffle(fight.random, targets)
	-- those high up first: no pool beside them may take the place of theirs
	for _, wanted in { true, false } do
		for _, e in targets do
			if #centers < POOLS_MOST and isHigh(p, e) == wanted then
				try(groundPoint(p, e.root.Position))
			end
		end
		high = if wanted then #centers else high
	end
	-- a small crowd gets a few more round it, on the floor of the arena
	for _ = 1, 40 do
		if #centers >= POOLS_LEAST then
			break
		end
		local a = fight.random:NextNumber(0, math.pi * 2)
		local at = groundPoint(p, targets[1].root.Position) + Vector3.new(math.cos(a), 0, math.sin(a)) * fight.random:NextNumber(POOL_APART, POOL_APART + 16)
		if (at - groundPoint(p, p.center)).Magnitude <= p.radius - POOL.outer then
			try(at)
		end
	end
	return centers, high
end

local function acidPools(p, targets, fight)
	local zones = {}
	local centers, high = poolCenters(p, targets, fight)
	for i, center in centers do
		zones[i] = table.clone(POOL)
		zones[i].shape, zones[i].center = "pool", center
		if i <= high then
			zones[i].height = AttackZones.TALL
		end
	end
	local landsAt = announce(p, fight, "acid_pools", zones)
	local landed, nextAt = false, {} -- [player] = the time from which a pool hurts them again
	table.insert(p.pending, {
		landsAt = landsAt,
		update = function(serverNow)
			local since = serverNow - landsAt
			for _, e in fight.targets(p) do
				if serverNow >= (nextAt[e.player] or 0) or not landed then
					for _, zone in zones do
						if AttackZones.inside(zone, e.root.Position, since) and reaches(p, zone, e.root.Position) then
							nextAt[e.player] = serverNow + POOL_TICK
							fight.hurt(p, e, if landed then POOL_DAMAGE else 30)
							break
						end
					end
				end
			end
			landed = true
			return since > POOL.grows + POOL.stays
		end,
	})
	hold(p)
end

local function hydraBites(p, targets, fight)
	local nearest, best = nil, BITE_REACH
	for _, e in targets do
		local d = flat(e.root.Position - p.pos).Magnitude
		if d <= best then
			nearest, best = e, d
		end
	end
	if not nearest then
		return -- the pools of before are enough for those far away
	end
	local front = if best > 0.1 then flat(nearest.root.Position - p.pos).Unit else p.facing or Vector3.new(0, 0, -1)
	local right = Vector3.new(-front.Z, 0, front.X)
	local from, zones = groundPoint(p, p.pos), {}
	for i, at in BITES do
		zones[i] = { shape = "circle", center = from + right * at[1] + front * at[2], radius = BITE_RADIUS, after = (i - 1) * BITE_GAP }
	end
	strike(p, fight, "hydra_bites", zones, AttackZones.TALL, 45, {}) -- the heads come down from above
	hold(p, { from = from, to = from + front }, C.telegraphSeconds + zones[#zones].after)
end

-- From its artist's 130 studs the reach is down to 100 and the warning up to 2 s: so a run leads out.
local SWEEP = { angle = 140, inner = 25, reach = 100, seconds = 1.2, warning = 2 } -- seconds: BossRig.HYDRA_SWEEP_TIME
local function venomSweep(p, targets, fight)
	local zone = lanes(p, targets, fight, 1, 0)[1]
	zone.shape, zone.width, zone.height = "fan", nil, AttackZones.LOW
	zone.to = zone.from + (zone.to - zone.from).Unit * SWEEP.reach
	zone.angle, zone.inner, zone.seconds = SWEEP.angle, SWEEP.inner, SWEEP.seconds
	local landsAt = announce(p, fight, "venom_sweep", { zone }, SWEEP.warning)
	crossing(p, fight, zone, landsAt, 40, SWEEP.seconds, function(at)
		return AttackZones.fanShare(zone, at) * SWEEP.seconds
	end, function(at)
		return AttackZones.inside(zone, at)
	end)
	hold(p, zone, SWEEP.warning + SWEEP.seconds)
end

---------------------------------------------------------------- the Star Warden
-- None of its three is cleared by a jump: the swords stand in the ground up to their hilts, the light comes
-- from its chest high above, and the halo is a wheel of more than 30 studs that rolls on its edge.
-- They are the longest of all; `later` gives each the seconds it shows beyond Boss's usual gap, so that the
-- halo is home and the ground free before the next one is marked (tests/positions.spec.luau).
local function later(p, seconds)
	p.nextAttack += seconds
end

-- The place `distance` from it, `angle` degrees from its front to its right.
local function around(p, front, angle, distance)
	local a = math.rad(angle)
	return groundPoint(p, p.pos) + (front * math.cos(a) + Vector3.new(-front.Z, 0, front.X) * math.sin(a)) * distance
end

-- Six lanes of light like the marks of a clock, then six more between them. The first of these goes to one of
-- the players, however far or high up they are: whoever stays where they are is hit once in every round.
local function starClock(p, targets, fight)
	local lane = lanes(p, targets, fight, 1, 12)[1]
	local from, reach, zones = lane.from, (lane.to - lane.from).Magnitude, {}
	local front = (lane.to - from).Unit
	for beat = 0, 1 do
		for i = 0, 5 do
			table.insert(zones, { shape = "line", from = from, to = around(p, front, 30 + 60 * i + 30 * beat, reach), width = 12, after = beat * BossRig.CLOCK_GAP })
		end
	end
	strike(p, fight, "star_clock", zones, AttackZones.TALL, 35, {})
	hold(p, lane, C.telegraphSeconds + BossRig.CLOCK_GAP)
end

-- Its light reaches everything around it but the shadows of its six swords. Each shadow begins behind its
-- blade and has room for a whole server; those before the blades and close to it stand in the light.
local SHADOW, LIGHT_REACH = 28, 110 -- degrees, studs
local function eclipse(p, _targets, fight)
	local from, front, ring = groundPoint(p, p.pos), p.facing, BossRig.ECLIPSE_RING
	local zones = { { shape = "circle", center = from, radius = ring } }
	for i = 0, 5 do
		table.insert(zones, { shape = "cone", from = from, to = around(p, front, 60 * i, LIGHT_REACH), angle = 60 - SHADOW, inner = ring })
	end
	for i = 0, 5 do
		-- drawn a little smaller than it is, and only as far as one has to go
		table.insert(zones, { shape = "cone", from = from, to = around(p, front, 30 + 60 * i, 80), angle = SHADOW - 4, inner = ring + 2, safe = true })
	end
	strike(p, fight, "eclipse", zones, AttackZones.TALL, 45, { warning = BossRig.ECLIPSE_LEAD })
	hold(p, nil, BossRig.ECLIPSE_LEAD + 0.5) -- the swords stand in the ground for a moment more
	later(p, 0.5)
end

-- The halo rolls out along one lane, across, and home along another: each piece hurts when it comes by.
local SAW_PIECE = 18 -- studs
local function haloSaw(p, targets, fight)
	local lane = lanes(p, targets, fight, 1, 0)[1]
	local front = (lane.to - lane.from).Unit
	local path, zones, gone = BossRig.SAW_PATH, {}, 0
	for i = 1, #path - 1 do
		local a, b = around(p, front, path[i][1], path[i][2]), around(p, front, path[i + 1][1], path[i + 1][2])
		local length = (b - a).Magnitude
		local count = math.round(length / SAW_PIECE)
		for k = 0, count - 1 do
			table.insert(zones, {
				shape = "line", from = a:Lerp(b, k / count), to = a:Lerp(b, (k + 1) / count), width = 14,
				after = (gone + length * (k + 0.5) / count) / BossRig.SAW_SPEED,
			})
		end
		gone += length
	end
	strike(p, fight, "halo_saw", zones, AttackZones.TALL, 40, {})
	hold(p, lane, C.telegraphSeconds + gone / BossRig.SAW_SPEED)
	later(p, 1.5)
end

-- kind -> function(p, targets, fight); targets: fight.targets(p), at least one
BossAttacks.kinds = {
	-- stones thrown up by its fists: away, or a jump at the right moment
	ground_slam = function(p, _targets, fight)
		strike(p, fight, "ground_slam", { { shape = "circle", center = groundPoint(p, p.pos), radius = 45 } }, 9, 30, {})
	end,
	-- crystals as high as itself break out of the ground: no jump clears them
	shard_volley = function(p, targets, fight)
		strike(p, fight, "shard_volley", lanes(p, targets, fight, 3, 12), AttackZones.TALL, 20, { padSafe = true })
	end,
	lava_wave = function(p, _targets, fight)
		wave(p, fight, "lava_wave", { maxRadius = 140, speed = 60, thickness = 10 }, 40)
	end,
	-- they fall from above: no jump clears them
	meteor_rain = function(p, targets, fight)
		strike(p, fight, "meteor_rain", circlesUnder(p, targets, fight, 5, 14), AttackZones.TALL, 35, {})
	end,
	-- the ice blade comes down before it, from above: roll sideways, no jump clears it
	glacier_cleave = function(p, targets, fight)
		local zones = lanes(p, targets, fight, 1, 20)
		strike(p, fight, "glacier_cleave", zones, AttackZones.TALL, 45, { padSafe = true })
		hold(p, zones[1])
	end,
	-- ice rises in a ring round it, higher than one jumps: safe close to it, and far out
	winter_ring = function(p, _targets, fight)
		strike(p, fight, "winter_ring", { { shape = "donut", center = groundPoint(p, p.pos), inner = 30, outer = 72 } }, AttackZones.TALL, 35, {})
		hold(p)
	end,
	-- a cone of cold from its mouth, high up, down to the ground: out to the side, or behind it, not over it
	white_breath = function(p, targets, fight)
		local zone = lanes(p, targets, fight, 1, 0)[1]
		zone.shape, zone.width = "cone", nil
		zone.to, zone.angle = zone.from + (zone.to - zone.from).Unit * 105, 60
		strike(p, fight, "white_breath", { zone }, AttackZones.TALL, 40, { padSafe = true, warning = 2 })
		hold(p, zone, 2)
	end,
	-- acid under them that spreads and stays: away, and mind where one runs from then on
	acid_pools = acidPools,
	-- five heads come down one after another, from its right to its left: into the place of the first, or away
	hydra_bites = hydraBites,
	-- a spray that crosses from its right to its left: under its chest, behind it, over it
	-- with a jump, or roll through
	venom_sweep = venomSweep,
	-- the swords stab the ground all round it, twice: between the lanes, or into one that has just been hit
	star_clock = starClock,
	-- the star in its chest breaks out: behind one of the planted swords, or far away
	eclipse = eclipse,
	-- its halo as a rolling saw: beside the lanes, between them, or close to it
	halo_saw = haloSaw,
}

-- What they are made of, for attacks that stand elsewhere (LeviathanAttacks).
BossAttacks.strike, BossAttacks.crossing, BossAttacks.wave = strike, crossing, wave
BossAttacks.announce, BossAttacks.shuffle = announce, shuffle

return BossAttacks

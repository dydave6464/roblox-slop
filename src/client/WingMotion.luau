-- How the wings move: plain functions of time, speed, steps, turning and a seed, ported from
-- tools/blender/wings/motion.py, which also makes the previews (tests compare the numbers). New here is
-- what a preview does not need: which movement a player's own movement calls for, and the memory that lets
-- every bone follow a moment after the shoulder.
--
-- pose(kind, model, bone, moment, now, side) answers what one bone does: shares of the poses in WingModels
-- (settle, fold, beat: above 0 "up", below 0 "down"), then degrees x, y, z and studs along the bone's own axes.
-- Right-hand numbers; for the left wing mirror them: (x, -y, -z) and (-x, y, z).
local WingMotion = {}

local TAU = 2 * math.pi
local sin, cos, floor, exp, pi = math.sin, math.cos, math.floor, math.exp, math.pi

-- What a bone wants to know: the state `delay` seconds ago. idle .. fold are shares 0..1.
export type Moment = {
	t: number, -- that time
	idle: number, walk: number, run: number, fly: number, glide: number, fold: number,
	open: number, -- 1: as wide as the wing is, whatever the pose says; a little more on landing
	steps: number, -- steps made; a whole number: a foot touches the ground
	turn: number, push: number, -- -1 left .. 1 right; 1 speeding up, below 0 stopping
	h: number, v: number, -- height of the wing beat, 1 up .. -1 down, and how fast it changes, -1 .. 1
	before: number, -- h as it was a moment ago: `delay` minus the delay of the parent
	x: number, gesture: string, one: number, -- progress 0..1 of a gesture; one: the side that makes it, 0 both
	amount: number, -- how strong breathing is; 0.5 under ReducedMotion
}

---------------------------------------------------------------- curves
local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 -> 1 -> 0 for x = 0..1, nothing outside
local function bump(x: number): number
	return if x > 0 and x < 1 then sin(pi * x) ^ 2 else 0
end

-- 0 -> 1, quick, 3 to 4 % too far and back: a joint of a machine that locks
local function snap(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 1.9 * x ^ 3 + 0.9 * x ^ 2
end

-- height of the wing in a beat: 1 at a whole phase, -1 after the down stroke, which takes the share `down`
local function beat(phase: number, down: number): number
	local p = phase % 1
	return if p < down then cos(pi * p / down) else -cos(pi * (p - down) / (1 - down))
end

-- 1 at each footfall, 0 between two
local function dip(steps: number): number
	return (0.5 + 0.5 * cos(TAU * steps)) ^ 1.5
end

-- shock absorber: pushed in at once at the footfall, held, back with a click
local function shock(steps: number): number
	local f = steps % 1
	return ease(f / 0.14) - snap((f - 0.3) / 0.25)
end

local function chance(seed: number, k: number): number
	local v = sin(seed * 12.9898 + k * 78.233) * 43758.5453
	return v - floor(v)
end

WingMotion.ease, WingMotion.snap, WingMotion.beat, WingMotion.dip = ease, snap, beat, dip

---------------------------------------------------------------- flight
-- period and share of the down stroke of a beat, bend of the wrist on the up stroke, how far the feathers stay
-- behind, blinds, flutter, step: seconds of one move of a machine (0: smooth)
WingMotion.FLIGHT = {
	bird = { period = 1.2, down = 0.57, wrist = 26, behind = 34, blinds = 16, air = 1.2, step = 0 },
	robot = { period = 0.96, down = 0.5, wrist = 16, behind = 30, blinds = 0, air = 0, step = 0.24 },
	dragon = { period = 1.28, down = 0.6, wrist = 36, behind = 26, blinds = 0, air = 0.8, step = 0 },
	crystal = { period = 1.2, down = 0.55, wrist = 14, behind = 14, blinds = 8, air = 0, step = 0 },
	insect = { period = 0.48, down = 0.5, wrist = 0, behind = 10, blinds = 0, air = 0, step = 0 },
	floating = { period = 1.2, down = 0.55, wrist = 12, behind = 30, blinds = 6, air = 0.6, step = 0 },
	cloth = { period = 1.44, down = 0.57, wrist = 20, behind = 46, blinds = 0, air = 2, step = 0 },
}
local FLIGHT = WingMotion.FLIGHT

-- share of "up" or "down", degrees
local function flight(how, b, m: Moment): (number, number, number, number)
	local h, v = m.h, m.v
	local air = m.fly + m.glide
	if air == 0 and v == 0 then
		return 0, 0, 0, 0
	end
	local kind, link = b.kind, b.link
	local up = if v > 0 then v else 0
	if kind == "arm" then -- forward on the down stroke; elbow and wrist bend on the way up
		if link == 0 then
			return h, -7 * v, 0, 0
		end
		return h, 0, 0, if link == 1 then how.wrist / 3 * up else -how.wrist * up
	elseif kind == "ribbon" then -- streams low as long as the wings beat, so that it never covers them
		local w = TAU * m.t - 0.9 * link
		local s = sin(w)
		return -m.fly * (0.7 - 0.35 * h), 3.5 * cos(w), 5 * s, 3.5 * s
	elseif kind == "engine" then
		return 0, 0, 0, 0
	end
	-- feathers, plates, fingers stay behind
	local soft = 1 - 0.6 * b.stiffness
	local place = b.place
	local z = how.behind * soft * (h - m.before)
	local x, y = 0, 0
	if how.air > 0 then
		local flutter = how.air * (link + 1) * sin(TAU * m.t / 0.45 + 1.9 * link + 10.7 * place) * air
		x, z = flutter / 2, z + flutter
	end
	if how.behind > 20 and how.step == 0 then
		x += 9 * soft * v
	end
	if link == 0 then
		y, z = how.blinds * up, z + 6 * place * up
	end
	return 0, x, y, z
end

---------------------------------------------------------------- styles on the ground
-- Each answers: share of settle, share of fold, degrees x, y, z, studs x, y, z.
local styles = {}

function styles.bird(b, m: Moment, _now, _seed, side: number)
	local kind, link = b.kind, b.link
	local calm, walk, run = m.idle, m.walk, m.run
	local feet = walk + run
	local x, y, z = 0, 0, 0
	local settle = calm + 0.94 * walk + run
	local ruffle, lazy = 0, 0
	if m.x > 0 then
		if m.gesture == "flap" then
			lazy = bump(m.x)
			settle -= calm * 0.42 * lazy
		elseif m.gesture == "stretch" then
			if m.one == 0 or m.one == side then
				settle -= calm * 0.85 * ease(m.x / 0.3) * (1 - ease((m.x - 0.55) / 0.45))
			end
		elseif m.gesture == "ruffle" then
			ruffle = bump(m.x * 1.6 - 0.6 * b.along) * sin(TAU * 4 * m.x)
		end
	end
	if kind == "arm" then
		local wave = if calm > 0 then sin(TAU * m.t / 3.5) * calm else 0
		if link == 0 then
			z = 2 * wave + 9 * lazy
			x = 10 * run
			if feet > 0 then
				z += -5 * (dip(m.steps) * feet - 0.35 * feet) + 1.2 * side * cos(pi * m.steps) * walk
			end
		elseif link == 1 then
			z = wave + 4 * lazy
			if feet > 0 then
				z += 2 * (dip(m.steps) * feet - 0.35 * feet)
			end
		else
			z = 0.8 * wave - 30 * run
			if feet > 0 then
				z -= 3 * (dip(m.steps) * feet - 0.35 * feet)
			end
		end
		y = 2.5 * ruffle
	elseif kind == "ribbon" then
		if calm > 0 then
			local w = TAU * m.t / 3.5 - 0.9 * link
			x, z = 2 * cos(w) * calm, 3 * sin(w) * calm
		end
		if feet > 0 then
			x += 2.5 * cos(TAU * m.steps - 0.8 * link) * walk + 6 * run
			z += 3.5 * sin(pi * m.steps - 0.8 * link) * walk
		end
	else
		if calm > 0 then
			z = 2 * sin(TAU * m.t / 3.5 - 2.2 * b.along - 0.5 * link) * calm
		end
		if feet > 0 then
			local d = dip(m.steps) * feet
			z -= 2.2 * (link + 1) * (d - 0.35 * feet)
			if link == 0 then
				z -= 5 * b.place * d
			end
			x = 2 * d * (link + 1)
			if run > 0 then
				x += (8 + 3 * sin(TAU * m.t / 0.2 + 5 * b.place + link)) * run
			end
		end
		if ruffle ~= 0 then
			z += 5 * ruffle
			y = if link == 0 then 14 * ruffle else 0
		end
	end
	return settle, 0, x, y, z, 0, 0, 0
end

function styles.robot(b, m: Moment, now: number)
	local kind, link = b.kind, b.link
	local settle = m.idle + m.walk + m.run
	if kind == "engine" and string.sub(b.name, 1, 5) == "rotor" then
		return 0, 0, 0, math.deg(TAU * now / 0.6), 0, 0, 0, 0
	elseif b.name == "star" or string.sub(b.name, 1, 4) == "ring" then -- clockwork: it turns (WingRig), it does not shake
		return settle, 0, 0, 0, 0, 0, 0, 0
	elseif kind == "engine" then
		return settle, 0, sin(TAU * m.t / 0.19) * m.idle, 0, 0.7 * sin(TAU * m.t / 0.27) * m.idle, 0, 0, 0
	end
	local seconds = if m.gesture == "check" and m.x > 0 then m.x * 2.4 else nil
	local feet = m.walk + m.run
	local hit = if feet > 0 then shock(m.steps) * feet else 0
	if kind == "arm" then
		if link == 0 then
			return settle, 0, 12 * m.run, 0, -5 * hit - 10 * m.run, 0, 0, 0
		elseif link == 1 then
			return settle, 0, 0, 0, 0.8 * sin(TAU * m.t / 3.2) * m.idle + 4 * hit, 0, 0, 0
		end
		return settle, 0, 0, 0, if seconds then 15 * (snap(seconds / 0.3) - snap((seconds - 1.75) / 0.3)) else 0, 0, 0, 0
	end
	if seconds then -- the blades one after the other
		local k = 0.04 * b.order
		settle -= 0.6 * (snap((seconds - 0.1 - k) / 0.24) - snap((seconds - 1.5 - k) / 0.24))
	end
	return settle - 0.35 * m.run, 0, 0, 0, -1.6 * hit * (link + 1), 0, 0, 0
end

function styles.dragon(b, m: Moment, _now, _seed, side: number)
	local kind, link = b.kind, b.link
	local feet = m.walk + m.run
	local threat, claw = 0, 0
	if m.x > 0 then
		if m.gesture == "threat" then
			threat = ease(m.x / 0.18) * (1 - ease((m.x - 0.42) / 0.58))
		elseif m.gesture == "claws" then
			claw = bump(m.x * 1.3 - 0.1 * link)
		end
	end
	local wave = TAU * m.t / 4.5
	if kind == "arm" then -- the shoulders roll in turn with the steps
		local roll = side * cos(pi * m.steps) * m.walk
		local z = if link == 0 then 1.8 * sin(wave) * m.idle + 10 * threat + 6 * roll
			elseif link == 1 then sin(wave) * m.idle + 4 * threat - 2 * roll
			else 0.8 * sin(wave) * m.idle + 6 * threat - 2 * roll
		return m.idle * (1 - 0.5 * threat) + m.walk, m.run, 0, 0, z, 0, 0, 0
	end
	local d = if feet > 0 then dip(m.steps) * feet else 0
	local x = 2.5 * sin(wave - 0.6 * link) * m.idle - 6 * claw * (link + 1) + 3 * (link + 1) * d
	if link >= 2 then
		x += sin(TAU * m.t / 0.3 + 7 * b.place) * (1.5 * m.idle + 4 * m.run)
	end
	return m.idle * (1 - 0.7 * threat) + m.walk, m.run, x, 0, -2 * (link + 1) * d, 0, 0, 0
end

function styles.crystal(b, m: Moment)
	local settle = m.idle + m.walk + m.run
	local ripple = if m.idle > 0 then bump(((m.t / 3) % 1 - 0.35 * b.along) / 0.22) * 2.6 * m.idle else 0
	if b.kind == "arm" then
		return settle, 0, 0, 0, 0.5 * ripple - (if m.walk > 0 then 1.5 * dip(m.steps) * m.walk else 0), 0, 0, 0
	end
	local ring = if m.gesture == "ring" and m.x > 0 then sin(TAU * 5 * m.x + 6 * b.place) * bump(m.x) * 2.5 else 0
	local feet = m.walk + m.run
	if feet > 0 then -- glass in a cupboard: rings at each footfall and fades
		local f = m.steps % 1
		ripple += sin(TAU * 4 * f) * exp(-5 * f) * 1.6 * feet
	end
	return settle, 0, 0, 2 * ring, ripple + ring, 0, 0, 0
end

function styles.insect(b, m: Moment)
	local feet = m.walk + m.run
	local burst = 1.3 * feet + (if m.x > 0 then 4 * bump(m.x) else 0)
	if m.idle > 0 then
		burst += bump((m.t / 3.2) % 1 * 8) * 5 * m.idle
	end
	return m.idle + feet, 0, 0, 0, burst * sin(TAU * 14 * m.t + 0.8 * b.order) * (if b.kind == "arm" then 0.4 else 1), 0, 0, 0
end

-- Prismatic: opens and closes like a sitting butterfly
function styles.butterfly(b, m: Moment)
	local settle = 0.7 * m.idle + m.walk + m.run
	if b.kind ~= "arm" then
		return settle, 0, 2 * sin(TAU * m.t / 4 - 1) * m.idle, 0, 0, 0, 0, 0
	end
	local twice = if m.gesture == "flap" and m.x > 0 then bump((m.x * 2) % 1) else 0
	local close = (20 - 20 * cos(TAU * m.t / 4)) * m.idle * (1 - twice)
	local feet = m.walk + m.run
	if feet > 0 then
		close += (22 - 20 * bump((m.steps / 4) % 1 * 3)) * feet
	end
	return settle, 0, if b.link == 0 then close else 0.12 * close, 0, 0, 0, 0, 0
end

function styles.floating(b, m: Moment, _now, seed: number)
	local feet = m.walk + m.run
	local settle = m.idle + feet
	if b.kind == "arm" then
		return settle, 0, 0, 0, 1.2 * sin(TAU * m.t / 4) * m.idle - (if feet > 0 then 2 * dip(m.steps) * m.walk else 0), 0, 0, 0
	end
	local k = 3 * b.order + b.link
	local r1, r2, r3, r4 = chance(seed, k), chance(seed, k + 17), chance(seed, k + 34), chance(seed, k + 51)
	local free = if m.gesture == "assemble" and m.x > 0 then 1 - ease(m.x / 0.2) * (1 - ease((m.x - 0.55) / 0.45)) else 1
	local s1 = sin(TAU * m.t / (3 + 2.5 * r1) + TAU * r1)
	local s2 = sin(TAU * m.t / (3 + 2.5 * r2) + TAU * r2)
	local s3 = sin(TAU * m.t / (3 + 2.5 * r3) + TAU * r3)
	local drift = 0.1 * free * (m.idle + 0.5 * feet + 0.4 * (m.fly + m.glide))
	local lag = if feet > 0 then 0.12 * dip(m.steps - 0.12 * r4) * feet else 0
	local gap = 0.12 * (0.5 - 0.5 * cos(TAU * m.t / 4)) * m.idle * free -- shows the glow
	return settle, 0, 2.5 * s1 * free * m.idle, 0, 3 * s2 * free * m.idle, drift * s1, drift * s2 - lag, drift * s3 + gap
end

function styles.cloth(b, m: Moment)
	local link = b.link
	local gust = if m.gesture == "gust" and m.x > 0 then bump(m.x * 1.4 - 0.12 * link) else 0
	local settle = m.idle * (1 - 0.3 * gust) + m.walk + m.run
	if b.kind == "arm" then
		return settle, 0, 0, 0, 2 * sin(TAU * m.t / 5) * m.idle + 8 * gust - (if m.walk > 0 then 2 * dip(m.steps) * m.walk else 0), 0, 0, 0
	end
	local grow = 1 + 0.2 * link
	local x, y, z = 10 * gust, 0, 0
	if m.idle > 0 then
		local w = TAU * m.t / 5 - 0.9 * link - 1.3 * b.place
		local s = sin(w)
		x, y, z = x + 3 * cos(w) * grow * m.idle, 4 * s * m.idle, 4.5 * s * grow * m.idle
	end
	local feet = m.walk + m.run
	if feet > 0 then
		local step = pi * m.steps - 0.8 * link
		x += (3 + 3 * cos(2 * step)) * m.walk + (10 + 4 * sin(2 * step)) * m.run
		z += 4 * sin(step) * feet
	end
	return settle, 0, x, y, z, 0, 0, 0
end

-- The way a wing moves: its style, but for a wing that has one of its own.
function WingMotion.kindOf(wingType: string, style: string): string
	return if wingType == "prismatic" then "butterfly" else style
end

local HOW = table.clone(FLIGHT)
HOW.butterfly = FLIGHT.insect
WingMotion.HOW = HOW

function WingMotion.pose(kind: string, b, m: Moment, now: number, side: number, seed: number)
	local how = HOW[kind]
	local settle, fold, x, y, z, mx, my, mz = styles[kind](b, m, now, seed, side)
	if side < 0 and how.step == 0 then -- never quite the same as the right one; a machine's rotors must not drift apart
		x, y, z = 0.96 * x, 0.96 * y, 0.96 * z
	end
	if m.amount ~= 1 then
		x, y, z = m.amount * x, m.amount * y, m.amount * z
	end
	local share, fx, fy, fz = flight(how, b, m)
	-- turning swings the outer side out, speeding up pulls everything back
	local swing = m.turn * side
	if m.push ~= 0 or swing < 0 then
		local soft = (1 - b.stiffness) * (b.link + 1)
		fx += 14 * soft * m.push
		if swing < 0 then
			fz -= 16 * soft * swing
		end
	end
	return settle * (1 - m.open), fold + m.fold, share, x + fx, y + fy, z + fz, mx, my, mz
end

---------------------------------------------------------------- what the player does
-- One wing pair in the game: which movement it makes, and the last second of it.
local OWN = {
	bird = { "flap", "ruffle", "stretch" }, robot = { "check" }, dragon = { "threat", "claws" }, crystal = { "ring" },
	insect = { "flap" }, butterfly = { "flap" }, floating = { "assemble" }, cloth = { "gust" },
}
local SECONDS = { flap = 1.6, ruffle = 0.9, stretch = 2.2, check = 2.4, threat = 1.6, claws = 1, ring = 0.5, assemble = 1.4, gust = 1.8 }
WingMotion.GESTURES = OWN

local MEMORY = 80 -- moments kept, FRAME apart at least: more than the slowest tip needs
local FRAME = 1 / 75
local LATELY = 0.07 -- seconds on each side over which the speed of a beat is measured
local GLIDE = 0.28 -- height of the wings in a glide
local STILL, STILL_FOR = 1.5, 0.4 -- studs/s, seconds
local RUN, WALK_AGAIN = 20, 18 -- studs/s
local BLEND, BLEND_ROBOT = 0.065, 0.04 -- time constants of two filters in a row: 95 % after 5 of them
local HOVER = 25 -- studs/s; slower than this the wings cannot glide
local SPREAD, SPREAD_IN, SPREAD_OUT = 1.15, 0.12, 0.35 -- landing
local AIR_FOR = 0.25 -- seconds in the air before a landing counts
local BUSY_AGAIN = 3 -- seconds without a gesture after anything else

export type Input = {
	speed: number, -- along the ground, studs/s
	rise: number, -- upwards, studs/s
	turning: number, -- radians/s, to the left above 0
	grounded: boolean, flying: boolean,
	meditating: boolean, busy: boolean, calm: boolean, -- calm: ReducedMotion
	fold: number, -- 0..1, the wings become a gun
}

function WingMotion.new(kind: string, seed: number)
	local live = {
		kind = kind, how = HOW[kind], seed = seed, rolls = 0,
		clock = chance(seed, 0) * 500, -- nobody beats in step
		idle = 1, walk = 0, run = 0, fly = 0, glide = 0, open = 0, amount = 1,
		aim = { idle = 1, walk = 0, run = 0, fly = 0, glide = 0 },
		steps = 0, beat = 0, beating = false, beats = 0, gliding = 0, jump = false,
		still = STILL_FOR, slow = 0, inAir = 0, wasFlying = false, landed = math.huge,
		turn = 0, turnSpeed = 0, push = 0, pushSpeed = 0,
		from = 0, to = 0, tick = 0,
		gesture = "", started = 0, one = 0, last = "", nextGesture = 0,
		head = 0, count = 0, memory = {},
	}
	for i = 1, MEMORY do
		live.memory[i] = { t = 0, idle = 1, walk = 0, run = 0, fly = 0, glide = 0, fold = 0, open = 0, steps = 0, turn = 0, push = 0, level = 0, h = 0, v = 0 }
	end
	live.nextGesture = live.clock + 7 + 7 * chance(seed, 1)
	return live
end
export type Live = typeof(WingMotion.new("bird", 1))

local function between(live: Live, a: number, b: number): number
	live.rolls += 1
	return a + (b - a) * chance(live.seed, 1 + live.rolls)
end

-- a damped spring that swings past its goal about once
local function spring(at: number, speed: number, goal: number, dt: number): (number, number)
	local steps = math.ceil(dt / 0.02)
	local d = dt / steps
	for _ = 1, steps do
		speed += ((goal - at) * 60 - speed * 6) * d
		at += speed * d
	end
	return at, speed
end

local function levelAt(live: Live, phase: number): number
	return (if live.fly > 0 then live.fly * beat(phase, live.how.down) else 0) + GLIDE * live.glide
end

local function near(share: number, goal: number, k: number): number
	share += (goal - share) * k
	return if goal == 0 and share < 0.004 then 0 elseif goal == 1 and share > 0.996 then 1 else share
end

-- the moment stored for a time, or the two around it
local function around(live: Live, t: number): (any, any, number)
	local memory, head = live.memory, live.head
	local later = memory[head]
	if t >= later.t or live.count < 2 then
		return later, later, 0
	end
	-- halving: this runs three times for every delay of every wing. new is after t, old (steps back) is not.
	local new, old = 0, live.count - 1
	local m = memory[(head - 1 - old) % MEMORY + 1]
	if m.t > t then
		return m, m, 0 -- before all that is remembered
	end
	while old - new > 1 do
		local middle = (new + old) // 2
		local it = memory[(head - 1 - middle) % MEMORY + 1]
		if it.t <= t then
			old, m = middle, it
		else
			new, later = middle, it
		end
	end
	return m, later, (t - m.t) / (later.t - m.t)
end

-- Flaps in groups of 3 to 5, then a glide of 2 to 4 s; always flaps when slow, climbing or speeding up.
local function flaps(live: Live, input: Input, dt: number): boolean
	local work = input.speed < HOVER or input.rise > 12 or live.push > 0.25
	if live.beating then
		if live.beats <= 0 and not work then
			live.beating, live.gliding = false, between(live, 2, 4)
		end
	else
		live.gliding -= dt
		if work or live.gliding <= 0 then
			live.beating, live.beats = true, floor(between(live, 3, 6))
			live.beat = live.how.down + (1 - live.how.down) / 2 -- begins level, going up
		end
	end
	return live.beating
end

local function gestures(live: Live, input: Input)
	local now = live.clock
	if live.gesture ~= "" and now > live.started + SECONDS[live.gesture] + 1 then -- the tips are done too
		live.gesture = ""
	end
	if live.idle < 0.95 or input.busy or input.meditating or input.calm or input.fold > 0 then
		live.nextGesture = math.max(live.nextGesture, now + BUSY_AGAIN)
	elseif now >= live.nextGesture and live.gesture == "" then
		local own = OWN[live.kind]
		local pick = own[floor(between(live, 1, #own + 1))]
		if pick == live.last and #own > 1 then -- never the same twice in a row
			pick = own[table.find(own, pick) :: number % #own + 1]
		end
		live.gesture, live.last, live.started = pick, pick, now
		live.one = if pick == "stretch" then (if between(live, 0, 1) < 0.5 then -1 else 1) else 0
		live.nextGesture = now + between(live, 7, 14)
	end
end

function WingMotion.advance(live: Live, dt: number, input: Input)
	dt = math.min(dt, 0.1)
	local how = live.how
	live.clock += if input.meditating then dt / 2 else dt
	-- in the air without flying: one strong beat, then the wings hold the fall
	local landing = false
	if input.grounded and not input.flying then
		landing = live.inAir > AIR_FOR and not input.calm
		live.inAir, live.jump = 0, false
	else
		if live.inAir == 0 and not input.flying and input.rise > 5 then
			live.jump, live.beat = true, 0
		end
		live.inAir += dt
		if live.inAir > how.period or input.flying then
			live.jump = false
		end
	end
	if input.flying and not live.wasFlying then
		live.beating, live.gliding = false, 0
	end
	live.wasFlying = input.flying

	live.still = if input.speed < STILL then live.still + dt else 0
	local fly, glide, walk, run, idle = 0, 0, 0, 0, 0
	if input.calm then
		if input.flying or not input.grounded then glide = 1 else idle = 1 end
	elseif input.flying then
		if flaps(live, input, dt) then fly = 1 else glide = 1 end
	elseif not input.grounded then
		if live.jump then fly = 1 else glide = 1 end
	elseif live.still >= STILL_FOR or (live.still > 0 and live.walk + live.run < 0.5) then
		idle = 1
	elseif input.speed >= (if live.run > 0.5 then WALK_AGAIN else RUN) then
		run = 1
	else
		walk = 1
	end
	local k = 1 - exp(-dt / (if how.step > 0 then BLEND_ROBOT else BLEND))
	local aim = live.aim -- follows what is wanted, and the shares follow it: a soft start as well as a soft end
	aim.fly, aim.glide = near(aim.fly, fly, k), near(aim.glide, glide, k)
	aim.idle, aim.walk, aim.run = near(aim.idle, idle, k), near(aim.walk, walk, k), near(aim.run, run, k)
	live.fly, live.glide = near(live.fly, aim.fly, k), near(live.glide, aim.glide, k)
	live.idle, live.walk, live.run = near(live.idle, aim.idle, k), near(live.walk, aim.walk, k), near(live.run, aim.run, k)
	live.amount = if input.calm then 0.5 else 1

	if live.fly > 0 then
		local before = floor(live.beat)
		live.beat += dt / how.period
		live.beats -= floor(live.beat) - before
	end
	if input.grounded and live.idle < 1 then
		live.steps += input.speed * dt / (1.6 + 0.25 * input.speed) -- the faster, the longer
	end

	live.slow += (input.speed - live.slow) * (1 - exp(-dt / 0.35))
	local goal = if input.calm then 0 else math.clamp((input.speed - live.slow) / 25, -0.6, 1)
	live.push, live.pushSpeed = spring(live.push, live.pushSpeed, goal, dt)
	live.turn, live.turnSpeed = spring(live.turn, live.turnSpeed, if input.calm then 0 else math.clamp(-input.turning / 4, -1, 1), dt)

	live.landed = if landing then 0 else live.landed + dt
	local wide = if input.meditating then 0.12 else 0
	if live.landed < SPREAD_IN + SPREAD_OUT then
		wide = if live.landed < SPREAD_IN then SPREAD * ease(live.landed / SPREAD_IN) else SPREAD * (1 - ease((live.landed - SPREAD_IN) / SPREAD_OUT))
		live.open = math.max(wide, live.open * 0.8)
	else
		live.open = near(live.open, wide, k)
	end
	gestures(live, input)

	-- the height that shows: a machine goes there in quick moves and waits after each
	local level = levelAt(live, live.beat)
	local h = level
	if how.step > 0 then
		live.tick += dt / how.step
		if live.tick >= 1 then
			live.tick %= 1
			live.from, live.to = live.to, levelAt(live, live.beat + (1 - live.tick) * how.step / how.period)
		end
		h = live.from + (live.to - live.from) * snap(live.tick / 0.8)
	end

	-- remember
	local memory = live.memory
	local previous = memory[if live.head == 1 then MEMORY else math.max(live.head - 1, 1)]
	if live.count < 2 or memory[live.head].t - previous.t >= FRAME then
		live.head = live.head % MEMORY + 1
		live.count = math.min(live.count + 1, MEMORY)
	end
	local m = memory[live.head]
	local spread = 1 - input.fold
	m.t = live.clock
	m.idle, m.walk, m.run = live.idle * spread, live.walk * spread, live.run * spread
	m.fly, m.glide, m.fold = live.fly * spread, live.glide * spread, input.fold
	m.open, m.steps, m.turn, m.push = live.open * spread, live.steps, live.turn, live.push
	m.level, m.h = level * spread, h * spread
	if level == 0 and live.fly + live.glide == 0 then
		m.v = 0
	else
		local a, b, share = around(live, live.clock - 2 * LATELY)
		m.v = math.clamp((m.level - a.level - (b.level - a.level) * share) / (2 * LATELY) * how.period / 6, -1, 1)
	end
end

-- Fills `m` with what the wing did `delay` seconds ago; gap: delay minus the delay of the parent.
function WingMotion.remember(live: Live, delay: number, gap: number, m: Moment)
	local late = live.clock - delay
	local a, b, share = around(live, late)
	m.t = late
	if share == 0 then
		m.idle, m.walk, m.run, m.fly, m.glide, m.fold = a.idle, a.walk, a.run, a.fly, a.glide, a.fold
		m.open, m.steps, m.turn, m.push, m.h = a.open, a.steps, a.turn, a.push, a.h
	else
		m.idle, m.walk, m.run = a.idle + (b.idle - a.idle) * share, a.walk + (b.walk - a.walk) * share, a.run + (b.run - a.run) * share
		m.fly, m.glide, m.fold = a.fly + (b.fly - a.fly) * share, a.glide + (b.glide - a.glide) * share, a.fold + (b.fold - a.fold) * share
		m.open, m.steps = a.open + (b.open - a.open) * share, a.steps + (b.steps - a.steps) * share
		m.turn, m.push, m.h = a.turn + (b.turn - a.turn) * share, a.push + (b.push - a.push) * share, a.h + (b.h - a.h) * share
	end
	if m.fly + m.glide == 0 and a.level == 0 and live.fly + live.glide == 0 then
		m.v, m.before = 0, m.h
	else
		a, b, share = around(live, late + LATELY)
		m.v = a.v + (b.v - a.v) * share
		if gap == 0 then
			m.before = m.h
		else
			a, b, share = around(live, late - gap)
			m.before = a.h + (b.h - a.h) * share
		end
	end
	m.amount, m.gesture, m.one = live.amount, live.gesture, live.one
	local x = if live.gesture == "" then 0 else (late - live.started) / SECONDS[live.gesture]
	m.x = if x > 0 and x < 1 then x else 0
end

function WingMotion.moment(): Moment
	return {
		t = 0, idle = 0, walk = 0, run = 0, fly = 0, glide = 0, fold = 0, open = 0, steps = 0, turn = 0, push = 0,
		h = 0, v = 0, before = 0, x = 0, gesture = "", one = 0, amount = 1,
	}
end

return WingMotion

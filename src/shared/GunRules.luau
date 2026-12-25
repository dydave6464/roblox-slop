-- Rules of the wing guns that the server (Fights, Boss) and the client share: the six guns, who is in
-- a guardian's fight zone, where the pellets go, the rhythm of the shots, what counts from right beside
-- the guardian, the aim help, the dodge roll and what stops a shot. Pure Luau;
-- a direction is { x, y, z } by name.
local GunRules = {}

export type Direction = { x: number, y: number, z: number }

GunRules.SWITCH = 0.45 -- seconds without shooting while the weapon changes
GunRules.RUN = 26 -- WalkSpeed in a fight
GunRules.JUMP = 14 -- JumpHeight in a fight
-- The dodge roll: studs, seconds, the safe moment within it, rolls in store, seconds for each to come
-- back, and seconds after it without shooting
GunRules.ROLL = { distance = 22, seconds = 0.5, safeFrom = 0.05, safeTo = 0.40, charges = 2, recharge = 4, after = 0.1 }
GunRules.GLIDE = 35 -- studs a second down, for those who come flying
GunRules.FORM = 0.9 -- seconds from wings to gun
GunRules.UNFORM = 0.7 -- and back

local ENTER_MARGIN = 10 -- studs outside the arena
local LEAVE_MARGIN = 20
local ENTER_HEIGHT = 100 -- studs above its ground
local ENTER_DEPTH = 20 -- studs below it: nobody fights through the island
local LEAVE_DEPTH = 40

---------------------------------------------------------------- guns
-- The style each wing is drawn in (client: LOOKS) decides its gun.
GunRules.STYLES = {
	starter = "blade",
	mechanical = "plate",
	advanced_mechanical = "plate",
	fire = "flame",
	solar = "flame",
	shard = "crystal",
	crystal_wings = "crystal",
	prismatic = "crystal",
	geode = "crystal",
	diamond = "crystal",
	ancient_shard = "crystal",
	ember = "blade",
	inferno = "blade",
	hellfire = "blade",
	magma = "blade",
	phoenix = "flame",
	ancient_magma = "blade",
	frost = "blade",
	frozen = "crystal",
	absolute_zero = "crystal",
	glacier = "plate",
	aurora = "void",
	ancient_frost = "plate",
	spore = "plate",
	venom = "crystal",
	blight = "blade",
	hydra = "void",
	ancient_toxic = "plate",
	pandemic = "crystal",
	comet = "flame",
	starlight = "star",
	supernova = "star",
	eclipse = "void",
	seraph = "blade",
	ancient_star = "plate",
	void = "void",
	galaxy = "void",
	pathfinder = "star",
	nebula = "blade",
	fortune = "star",
}

-- interval: seconds between shots; damage: of one bolt, as a part of the wing's blast power;
-- pellets: bolts at once, within a cone of `spread` degrees from edge to edge; burst: bolts one after the
-- other, burstGap seconds apart; hitRadius: studs around the bolt that still hit.
-- Every gun does about the same damage a second: the blast power / 0.35.
GunRules.guns = {
	rifle = { name = "Blade Rifle", style = "blade", interval = 0.16, damage = 0.457, speed = 300, range = 300, pellets = 1, spread = 0, burst = 1, burstGap = 0, hitRadius = 0 },
	gatling = { name = "Plate Gatling", style = "plate", interval = 0.10, damage = 0.286, speed = 320, range = 260, pellets = 1, spread = 0, burst = 1, burstGap = 0, hitRadius = 0 },
	scatter = { name = "Flame Scatter", style = "flame", interval = 0.70, damage = 0.40, speed = 220, range = 140, pellets = 5, spread = 12, burst = 1, burstGap = 0, hitRadius = 0 },
	lance = { name = "Crystal Lance", style = "crystal", interval = 0.90, damage = 2.571, speed = 600, range = 300, pellets = 1, spread = 0, burst = 1, burstGap = 0, hitRadius = 0 },
	launcher = { name = "Void Launcher", style = "void", interval = 1.10, damage = 3.143, speed = 130, range = 260, pellets = 1, spread = 0, burst = 1, burstGap = 0, hitRadius = 5 },
	carbine = { name = "Star Carbine", style = "star", interval = 0.75, damage = 0.714, speed = 260, range = 300, pellets = 1, spread = 0, burst = 3, burstGap = 0.09, hitRadius = 0 },
}

local gunByStyle = {}
for id, gun in GunRules.guns do
	gunByStyle[gun.style] = id
end

function GunRules.gunOf(wingType: any): string
	local style = if type(wingType) == "string" then GunRules.STYLES[wingType] else nil
	return if style then gunByStyle[style] else "rifle"
end

---------------------------------------------------------------- fight zone
-- Whether somebody is in the fight: `flatDistance` from the middle of an arena of `radius`, `height`
-- above its ground. `was`: they were a moment ago; the way out is further than the way in.
function GunRules.inZone(flatDistance: number, height: number, radius: number, was: boolean): boolean
	if height ~= height then
		return false
	end
	if was then
		return flatDistance <= radius + LEAVE_MARGIN and height >= -LEAVE_DEPTH
	end
	return flatDistance <= radius + ENTER_MARGIN and height <= ENTER_HEIGHT and height >= -ENTER_DEPTH
end

---------------------------------------------------------------- shots
local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and math.abs(n) ~= math.huge
end

local function unit(x: any, y: any, z: any): Direction?
	if not (isFinite(x) and isFinite(y) and isFinite(z)) then
		return nil
	end
	-- the largest part first: the squares of very large numbers are not finite
	local largest = math.max(math.abs(x), math.abs(y), math.abs(z))
	if largest == 0 then
		return nil
	end
	x, y, z = x / largest, y / largest, z / largest
	local length = math.sqrt(x * x + y * y + z * z)
	return { x = x / length, y = y / length, z = z / length }
end

local function cross(a: Direction, b: Direction): Direction
	return { x = a.y * b.z - a.z * b.y, y = a.z * b.x - a.x * b.z, z = a.x * b.y - a.y * b.x }
end

-- The unit vectors in which one shot's bolts leave: the aim, and for a gun with pellets the others
-- evenly around it. The pattern is fixed, so that everybody sees the bolts the server flies.
-- Empty without a usable aim.
function GunRules.directions(gunId: string, x: number, y: number, z: number): { Direction }
	local gun = GunRules.guns[gunId]
	local aim = unit(x, y, z)
	if not gun or not aim then
		return {}
	end
	local list = { aim }
	if gun.pellets > 1 then
		local reference = if math.abs(aim.y) > 0.99 then { x = 1, y = 0, z = 0 } else { x = 0, y = 1, z = 0 }
		local side = cross(aim, reference)
		local right = unit(side.x, side.y, side.z) :: Direction
		local up = cross(right, aim)
		local tilt = math.rad(gun.spread / 2)
		local around = gun.pellets - 1
		for i = 1, around do
			local angle = (i - 0.5) / around * 2 * math.pi
			local r, u = math.cos(angle) * math.sin(tilt), math.sin(angle) * math.sin(tilt)
			local ahead = math.cos(tilt)
			table.insert(list, {
				x = aim.x * ahead + right.x * r + up.x * u,
				y = aim.y * ahead + right.y * r + up.y * u,
				z = aim.z * ahead + right.z * r + up.z * u,
			})
		end
	end
	return list
end

-- Whether a shot asked for at `now` may go, and the `last` to pass next time. `last` is the time a shot
-- was scheduled for: a jittered one may come `tolerance` early, but the schedule still advances by the
-- full interval, so nobody fires faster for long. A refused shot leaves it as it is.
function GunRules.mayFire(last: number?, gunId: string, now: number, tolerance: number): (boolean, number)
	local before = if isFinite(last) then last else nil
	local gun = GunRules.guns[gunId]
	if not gun or not isFinite(now) then
		return false, before or 0
	end
	if not before then
		return true, now
	end
	local early = if isFinite(tolerance) then math.max(tolerance, 0) else 0
	if now - before < gun.interval - early then
		return false, before
	end
	return true, math.max(now, before + gun.interval)
end

-- What a bolt has to hit is a ball round the guardian's middle, and next to the guardian one stands inside
-- it. Whether a shot from in there goes at the body: `toBody` is the way from the shooter to the middle.
-- Toward it over the ground is enough, so the feet count too; so does a way up that is still over the body
-- at the height of its middle, and everything from right under it.
local UNDER = 1 -- studs from the middle, over the ground, that are right under it
local OVER = 0.75 -- of the radius: how far the body reaches out at the height of its middle
function GunRules.atBody(aim: Direction, toBody: Direction, radius: number): boolean
	if aim.x * toBody.x + aim.z * toBody.z > 0 or toBody.x * toBody.x + toBody.z * toBody.z < UNDER * UNDER then
		return true
	end
	if aim.y <= 0 or toBody.y <= 0 then
		return false
	end
	local way = toBody.y / aim.y
	local x, z = aim.x * way - toBody.x, aim.z * way - toBody.z
	return math.sqrt(x * x + z * z) <= OVER * radius
end

-- Whether the aim is within `degrees` of the direction to the guardian.
function GunRules.assist(aim: Direction, toBoss: Direction, degrees: number): boolean
	local a, b = unit(aim.x, aim.y, aim.z), unit(toBoss.x, toBoss.y, toBoss.z)
	if not a or not b then
		return false
	end
	local side = cross(a, b)
	local across = math.sqrt(side.x * side.x + side.y * side.y + side.z * side.z)
	return math.deg(math.atan2(across, a.x * b.x + a.y * b.y + a.z * b.z)) <= degrees
end

---------------------------------------------------------------- dodge roll
-- The store is one number, `fullAt`: the time at which every roll is back. Each roll moves it on by
-- `recharge`, so they come back one after the other. 0 is a full store.
local ROLL = GunRules.ROLL
local HAIR = 1e-6 -- seconds; what adding up times may be off by

-- The rolls in store at `now`, and how far the next one is (0 to 1; 1 with a full store).
function GunRules.rollCharges(fullAt: number, now: number): (number, number)
	local missing = (fullAt - now - HAIR) / ROLL.recharge
	if not (missing > 0) then
		return ROLL.charges, 1
	end
	return math.max(ROLL.charges - math.ceil(missing), 0), math.clamp(math.ceil(missing) - missing, 0, 1)
end

-- Whether a roll asked for at `now` may go, the store after it and the time it counts from. `last`: the
-- start of the one before, which has to be over. As with shots, `tolerance` forgives a jittered request,
-- but the store and the start stay on their schedule, so asking early or often gains nothing. A refused
-- roll leaves both as they are.
function GunRules.mayRoll(fullAt: number, last: number?, now: number, tolerance: number): (boolean, number, number?)
	local free = if last then last + ROLL.seconds + ROLL.after else now
	if now ~= now or now < free - tolerance or GunRules.rollCharges(fullAt, now + tolerance) < 1 then
		return false, fullAt, last
	end
	return true, math.max(fullAt, now) + ROLL.recharge, math.max(now, free)
end

-- The client's store after the server has said how many rolls there are: moved no further than needed.
function GunRules.correctRolls(fullAt: number, now: number, charges: any): number
	if type(charges) ~= "number" or charges % 1 ~= 0 or charges < 0 or charges > ROLL.charges then
		return fullAt
	elseif charges == ROLL.charges then
		return math.min(fullAt, now)
	end
	local most = (ROLL.charges - charges) * ROLL.recharge
	return math.clamp(fullAt, now + most - ROLL.recharge + 2 * HAIR, now + most)
end

-- Whether nothing in the fight can hurt somebody `elapsed` seconds after their roll began.
function GunRules.rollSafe(elapsed: number): boolean
	return elapsed >= ROLL.safeFrom and elapsed <= ROLL.safeTo
end

-- How far the roll has gone after `elapsed` seconds, in studs: fast at first, and at running speed in
-- the end, so that one runs on out of it.
local ROLL_END = GunRules.RUN * ROLL.seconds / ROLL.distance -- the last speed as a part of the mean one
function GunRules.rollWay(elapsed: number): number
	local share = math.clamp(elapsed / ROLL.seconds, 0, 1)
	return ROLL.distance * share * (2 - ROLL_END - (1 - ROLL_END) * share)
end

-- What stops a shot from `from` along `vector`, as workspace:Raycast answers it (`space` is the workspace). The part a
-- mineral or an Energy Crystal is clicked by, which is not seen itself (NodeBuilder), lets shots through; its shape, which
-- hangs under it, stops them. So the part cannot just be filtered out: its shape would be too.
local THROUGH = 0.02 -- studs into the unseen part: a ray that begins inside a part does not meet it
local MOST_UNSEEN = 40 -- so many in one line
function GunRules.cast(space: any, from: Vector3, vector: Vector3, params: RaycastParams): RaycastResult?
	local hit = space:Raycast(from, vector, params)
	for _ = 1, MOST_UNSEEN do
		local part = hit and hit.Instance
		if not part or part.Transparency ~= 1 or (part:GetAttribute("MineralId") == nil and part.Name ~= "EnergyNode") then
			return hit
		end
		local gone = (hit.Position - from).Magnitude + THROUGH
		if gone >= vector.Magnitude then
			return nil
		end
		hit = space:Raycast(from + vector.Unit * gone, vector.Unit * (vector.Magnitude - gone), params)
	end
	return hit
end

return GunRules

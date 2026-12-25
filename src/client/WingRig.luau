-- The wings with a body of their own: skinned meshes that bend with bones. Builds a pair from the numbers in
-- WingModels and the meshes in Assets.wings, in the colours of WingLooks, and sets its bones to what WingMotion
-- says. Wings whose meshes are not uploaded, or not here yet, are not `ready`: WingVisuals then builds plain ones.
--
-- What was measured in Studio (2026-12-24): meshes in one model that are welded together share bones by name, also
-- when these hang under a plain part, so one set of bones moves the whole pair; CreateMeshPartAsync brings no Bones,
-- those we make drive the mesh; the FBX turns each bone by 180 degrees about its own Y (TURN), so angles (x, y, z)
-- of WingModels are (-x, y, -z) here, (-x, -y, z) on the left; Transform is not copied by Clone and the Animator of
-- a character clears it before PreSimulation, so all of it is written there, in every frame (hold), also in frames
-- in which nothing is worked out anew.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local WingModels = require(Shared:WaitForChild("WingModels"))
local WingLooks = require(script.Parent.WingLooks)
local WingMotion = require(script.Parent.WingMotion)

local WingRig = {}

local TURN = CFrame.Angles(0, math.pi, 0)
local METAL = Color3.fromRGB(58, 62, 74)
local GLASS = 0.35 -- transparency
local NEON = 0.72 -- Neon shines brighter and yellower than the pictures it was painted for
local LEFT_LATE = 0.05 -- seconds; left and right are never quite the same
-- Wings of more than BIG studs, and those that reach DEEP studs behind the back, would hide the legs and the lower third
-- of the screen from the player's own camera, for they reach back to it, or stand so wide that people in a crowd cover
-- each other. On the ground they are held otherwise than they were modelled. tuck: share of the way from the pose
-- `settle` to `fold`; sweep, lift: degrees at the shoulder, forward beside the body and up; plume..: the same for plumes
-- that hang from the back; bend, back: degrees at the elbow, down and backward (below 0 the wing stands up), both: also
-- of a second pair; curl: degrees backward at the second bone of each finger; tail, tailBack: the same as bend, back for
-- streamers on the arm. Found by trying: at most 80 % of the span wide,
-- little in the lower third, nothing through the floor, in front of the player or right behind the head (tests/helpers/wing_extent.luau).
local BIG, DEEP = 9, 7
local DRAWN: { [string]: any } = {
	starter = { tuck = 0, sweep = -5, lift = 5 },
	prismatic = { tuck = -0.1, sweep = 56, lift = 44, bend = -84, back = 22, both = true }, -- upright, like a butterfly that rests
	galaxy = { tuck = 0.2, sweep = 60, lift = 30, bend = -80, tail = -30, tailBack = 40 },
	diamond = { tuck = 1.1, sweep = 15, lift = 40, bend = 75 },
	ancient_shard = { tuck = 1.1, sweep = 22, lift = 20, bend = 15 },
	geode = { tuck = 1.1, sweep = 25, lift = 40, bend = 45 },
	void = { tuck = 1.1, sweep = 25, lift = 50, bend = 15, back = 15 },
	nebula = { tuck = -0.2, sweep = 2, lift = 28 }, -- higher up the bands cover the head from behind
	magma = { tuck = 1.1, sweep = 40, lift = 5 },
	pathfinder = { tuck = 0.9, sweep = 25, lift = 20 },
	solar = { tuck = 0, sweep = -3, lift = 7 }, -- only off the floor
	frost = { tuck = 0, sweep = 10, lift = 30 },
	frozen = { tuck = 0.3, sweep = 10, lift = 5 },
	absolute_zero = { tuck = 0, sweep = 8, lift = 18 },
	glacier = { tuck = 0.3, sweep = 20, lift = 20 },
	aurora = { tuck = -0.2, sweep = 24, lift = -1, bend = -30, back = 24 },
	ancient_frost = { tuck = 0, sweep = 15, lift = 18 },
	venom = { tuck = 0.6, sweep = 23, lift = 37 },
	pandemic = { tuck = 0.7, sweep = 44, lift = 4, curl = 44 },
	blight = { tuck = -0.2, sweep = 40, lift = 22, bend = 2, back = 35, both = true },
	hydra = { tuck = -0.3, sweep = 46, lift = 5, bend = -11, back = 41, both = true },
	ancient_toxic = { tuck = -0.2, sweep = 40, lift = 22, bend = 2, back = 35, both = true },
	comet = { tuck = 0, sweep = 18, lift = 22 },
	starlight = { tuck = 0, sweep = 10, lift = 15 },
	supernova = { tuck = 0, sweep = 10, lift = 20 },
	eclipse = { tuck = 0, sweep = 20, lift = 18, bend = -8 },
	ancient_star = { tuck = 0.1, sweep = 16, lift = 18 },
	seraph = { tuck = 0, sweep = 28, lift = 24, bend = -26 },
	fortune = { tuck = 0, sweep = 42, lift = -15, bend = -24, back = 29 }, -- both wheels turned to whoever stands behind
}
-- The same at the shoulder while the player runs, on top of what WingMotion does then; shut: how much further the plates of a machine
-- close, which WingMotion opens by 0.35. Else these would stand wider than at rest, cut the floor
-- or stream back into the camera of the player.
local RUNNING: { [string]: any } = {
	phoenix = { sweep = 0, lift = 6 }, blight = { sweep = 0, lift = 16 }, ancient_frost = { sweep = 0, lift = 4 },
	ancient_star = { sweep = 0, lift = 0, shut = 0.7 }, fortune = { sweep = 14, lift = 12 },
}
local SUNK = { eclipse = 0.3 } -- studs; what hangs on the root bone sits so much lower than it was modelled, below the head
local DRAWN_ELSE = { tuck = 0.9, sweep = 35, lift = 15, plumeSweep = 45, plumeLift = 20 }
local MEDITATING = 0.12 -- how much wider than settled the wings are held then (WingMotion)
local FEW_ARMS = 3 -- wings with fewer arm bones move the first bone of each ribbon too when only the arms move
local REFRESH = 1.25 -- far away: seconds between two looks at the feathers
local rad = math.rad

---------------------------------------------------------------- meshes
local RETRY = 30 -- seconds after a failure
local loaded: { [string]: MeshPart } = {}
local loading: { [string]: boolean } = {}
local wanted: { [string]: boolean } = {} -- wing types somebody waits for
local warned: { [string]: boolean } = {}
local listeners: { (string) -> () } = {}

-- Whether these wings have a body of their own at all.
function WingRig.exists(wingType: string): boolean
	local model = WingModels[wingType]
	return model ~= nil and model.meshes ~= nil and Assets.wings[wingType] ~= nil
end

function WingRig.ready(wingType: string): boolean
	if not WingRig.exists(wingType) then
		return false
	end
	for name in WingModels[wingType].meshes do
		local id = Assets.wings[wingType][name]
		if not id or not loaded[id] then
			return false
		end
	end
	return true
end

-- Calls f(wingType) once the meshes of wings that were asked for are here.
function WingRig.onReady(f: (string) -> ())
	table.insert(listeners, f)
end

local function arrived()
	for wingType in table.clone(wanted) do
		if WingRig.ready(wingType) then
			wanted[wingType] = nil
			for _, f in listeners do
				task.spawn(f, wingType)
			end
		end
	end
end

local function load(id: string)
	if loaded[id] or loading[id] then
		return
	end
	loading[id] = true
	task.spawn(function()
		local ok, mesh = pcall(function()
			return (AssetService :: any):CreateMeshPartAsync((Content :: any).fromUri(id), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Automatic,
			})
		end)
		if ok then
			loading[id] = nil
			loaded[id] = mesh
			arrived()
			return
		end
		if not warned[id] then
			warned[id] = true
			warn(`Wing mesh {id} did not load: {mesh}`)
		end
		task.delay(RETRY, function()
			loading[id] = nil
			for wingType in wanted do
				for _, other in Assets.wings[wingType] do
					if other == id then
						load(id)
						return
					end
				end
			end
		end)
	end)
end

-- Loads the meshes of these wings, all at the same time. Returns at once; onReady tells when they are here.
function WingRig.ask(wingType: string)
	if not WingRig.exists(wingType) or WingRig.ready(wingType) then
		return
	end
	wanted[wingType] = true
	for _, id in Assets.wings[wingType] do
		load(id)
	end
end

---------------------------------------------------------------- building
type Pose = { whole: CFrame, axis: Vector3, angle: number, shift: Vector3? }
type Joint = {
	bone: Bone, data: any, slot: { delay: number, gap: number, m: any, always: boolean? },
	parent: Joint?, rest: CFrame, -- in the parent's axes
	settle: Pose?, fold: Pose?, up: Pose?, down: Pose?, wide: Pose?, running: Pose?,
	now: CFrame, -- its Transform
	arm: boolean, special: string?, spin: Vector3?, -- spin: the axis of a ring, in the axes of its bone
	always: boolean, -- moves far away as well
}
type Side = { side: number, joints: { Joint }, byName: { [string]: Joint }, slots: { any }, pistons: { { Joint } } }
export type Rig = {
	wingType: string, kind: string, scale: number, seed: number, root: BasePart, model: Model,
	sides: { Side }, -- right first
	parts: { [string]: BasePart }, points: { [string]: { Attachment } }, -- right first; one alone for the middle
	sunk: number, -- studs that everything on the root bone sits lower
	drawn: boolean, -- closer to the body on the ground than it was modelled
	baked: boolean, stale: number, light: Color3, -- stale: seconds since the feathers moved
	openness: number, -- 0 shut .. 1 open: what only shows in flight (lids, gates)
	compass: Vector3?, -- the way to the next goal, in the world
	turned: number, clock: number?, -- seconds the rings have turned; the time of the last step
}

local function mirror(cf: CFrame): CFrame
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

local function poseOf(turn: CFrame, shift: Vector3?): Pose
	local axis, angle = turn:ToAxisAngle()
	return { whole = if shift then CFrame.new(shift) * turn else turn, axis = axis, angle = angle, shift = shift }
end

-- A pose of WingModels in the axes of the mesh.
local function readPose(numbers: { number }?, side: number, scale: number): Pose?
	if not numbers then
		return nil
	end
	local turn = CFrame.Angles(rad(-numbers[1]), rad(side * numbers[2]), rad(-side * numbers[3]))
	local shift = if numbers[4] then Vector3.new(-side * numbers[4], numbers[5], -numbers[6]) * scale else nil
	return poseOf(turn, shift)
end

-- What a bone does on top of its style.
local RINGS = { ring = 30, ring1 = 26, ring2 = -40 } -- degrees a second, on the ground
local RINGS_FLY = 1.5 -- so much more in flight
WingRig.HEADS = 5 -- degrees; how far the end of each neck of the Hydra swings by itself
local function specialOf(name: string): string?
	return if RINGS[name] then "ring" elseif string.match(name, "^n%d_[345]$") then "neck" elseif string.match(name, "^lid%d") then "lid" elseif string.match(name, "^loose%d") then "loose" elseif name == "compass" then name else nil
end

-- How far behind the back the wings reach on the ground, about: 1.5 studs along each bone.
local function depthOf(side: Side): number
	local depth = 0
	for _, joint in side.joints do
		local cf, at: Joint? = CFrame.identity, joint
		while at do
			cf = at.rest * (if at.settle then at.settle.whole else CFrame.identity) * cf
			at = at.parent
		end
		depth = math.max(depth, (cf * Vector3.new(0, 1.5, 0)).Z)
	end
	return depth
end

local function drawIn(rig: Rig, side: Side, places: { [string]: CFrame })
	local how = DRAWN[rig.wingType] or DRAWN_ELSE
	for _, joint in side.joints do
		local from = if joint.settle then joint.settle.whole else CFrame.identity
		local near = from:Lerp(if joint.fold then joint.fold.whole else CFrame.identity, how.tuck)
		local turn = near.Rotation
		if not joint.parent then
			local plume = joint.data.kind == "ribbon"
			local out = CFrame.Angles(0, rad(side.side * (if plume then how.plumeSweep or how.sweep else how.sweep)), 0)
				* CFrame.Angles(0, 0, rad(side.side * (if plume then how.plumeLift or how.lift else how.lift)))
			local place = places[joint.data.name].Rotation
			turn = place:Inverse() * out * place * turn
		elseif how.bend and joint.arm and (joint.parent.data.name == "arm1" or how.both and not joint.parent.parent) then
			-- the elbow: what lies beyond it goes down and back, as a bird lays its wings on
			local place = places[joint.data.name].Rotation
			turn = place:Inverse() * CFrame.Angles(0, rad(side.side * -(how.back or 0)), 0) * CFrame.Angles(0, 0, rad(side.side * -how.bend)) * place * turn
		elseif how.tail and joint.data.kind == "ribbon" and joint.parent.arm then -- streamers hang down instead of standing out
			local place = places[joint.data.name].Rotation
			turn = place:Inverse() * CFrame.Angles(0, rad(side.side * -(how.tailBack or 0)), 0) * CFrame.Angles(0, 0, rad(side.side * -how.tail)) * place * turn
		elseif how.curl and joint.data.kind == "skin" and joint.data.link == 1 then -- the ends of the fingers point back, their roots stay beside the head
			local place = places[joint.data.name].Rotation
			turn = place:Inverse() * CFrame.Angles(0, rad(side.side * -how.curl), 0) * place * turn
		end
		joint.settle = poseOf(turn, if near.Position.Magnitude > 1e-4 then near.Position else nil)
	end
end

local function buildSide(rig: Rig, side: number): Side
	local made: Side = { side = side, joints = {}, byName = {}, slots = {}, pistons = {} }
	local letter = if side > 0 then "R" else "L"
	local model = WingModels[rig.wingType]
	local places, slots = {}, {}
	local late = if side > 0 or WingMotion.HOW[rig.kind].step > 0 then 0 else LEFT_LATE
	for _, b in model.bones do
		local r = b.rest
		local place = CFrame.new(r[1] * rig.scale, r[2] * rig.scale, r[3] * rig.scale, r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12])
		place = (if side > 0 then place else mirror(place)) * TURN
		places[b.name] = place
		local parent = made.byName[b.parent]
		local bone = Instance.new("Bone")
		bone.Name = `{b.name}_{letter}`
		-- bones whose delays nobody can tell apart share what they remember, which is the larger part of the work
		local delay, gap = math.round(b.delay * 60) / 60 + late, math.round((b.delay - b.before) * 60) / 60
		local key = `{delay} {gap}`
		if not slots[key] then
			slots[key] = { delay = delay, gap = gap, m = WingMotion.moment() }
			table.insert(made.slots, slots[key])
		end
		local p = b.poses
		local joint: Joint = {
			bone = bone, data = b, slot = slots[key], parent = parent,
			rest = if parent then places[b.parent]:ToObjectSpace(place) else place,
			settle = readPose(p.settle, side, rig.scale), fold = readPose(p.fold, side, rig.scale),
			up = readPose(p.up, side, rig.scale), down = readPose(p.down, side, rig.scale), wide = readPose(p.open, side, rig.scale),
			now = CFrame.identity, arm = b.kind == "arm", special = specialOf(b.name), always = b.kind == "arm" or RINGS[b.name] ~= nil,
		}
		if RINGS[b.name] then -- the rings stand upright, while their bones lean by up to 25 degrees: about these they would tumble
			joint.spin = place:VectorToObjectSpace((place.YVector * Vector3.new(1, 0, 1)).Unit)
		end
		bone.CFrame = joint.rest
		bone.Parent = if parent then parent.bone else rig.root
		made.byName[b.name] = joint
		if b.kind ~= "piston" then
			table.insert(made.joints, joint)
		end
	end
	local arms = 0
	for _, joint in made.joints do
		arms += if joint.arm then 1 else 0
	end
	if arms < FEW_ARMS then
		for _, joint in made.joints do
			joint.always = joint.always or (joint.parent ~= nil and joint.parent.arm)
		end
	end
	for _, joint in made.joints do
		joint.slot.always = joint.slot.always or joint.always
	end
	if DRAWN[rig.wingType] or model.span > BIG or depthOf(made) > DEEP * rig.scale then
		rig.drawn = true
		drawIn(rig, made, places)
	end
	local how = RUNNING[rig.wingType]
	for _, joint in if how then made.joints else {} do
		if not joint.parent then
			local out = CFrame.Angles(0, rad(side * how.sweep), 0) * CFrame.Angles(0, 0, rad(side * how.lift))
			local place = places[joint.data.name].Rotation
			joint.running = poseOf(place:Inverse() * out * place)
		end
	end
	for _, pair in model.pistons or {} do
		table.insert(made.pistons, { made.byName[pair[1]], made.byName[pair[2]] })
	end
	return made
end

-- Colour, material and transparency of each kind of surface; the meshes bring the shades.
local function slotsOf(wingType: string, mutation: string?): { [string]: { any } }
	local c1, c2, edge = WingLooks.colors(wingType, mutation)
	local smooth = Enum.Material.SmoothPlastic
	local light = Color3.new(edge.R * NEON, edge.G * NEON, edge.B * NEON)
	return {
		body = { c1, smooth, 0 }, second = { c2, smooth, 0 }, metal = { METAL, Enum.Material.Metal, 0 },
		light = { light, Enum.Material.Neon, 0 }, glass = { edge, Enum.Material.Glass, GLASS },
	}
end

-- Puts the wings on `root` in the pose `settle`, or a share of it. They must be ready.
function WingRig.build(model: Model, root: BasePart, wingType: string, mutation: string?, scale: number): Rig
	local numbers = WingModels[wingType]
	local slots = slotsOf(wingType, mutation)
	local rig: Rig = {
		wingType = wingType, kind = WingMotion.kindOf(wingType, numbers.style), scale = scale, seed = math.random(1, 900),
		root = root, model = model, sides = {}, parts = {}, points = {}, sunk = (SUNK[wingType] or 0) * scale, drawn = false, baked = false, stale = math.huge, light = slots.light[1], openness = 0, turned = 0,
	}
	local middle = Instance.new("Bone")
	middle.Name = "root"
	middle.CFrame = CFrame.new(0, -rig.sunk, 0) * TURN
	middle.Parent = root
	for _, side in { 1, -1 } do
		table.insert(rig.sides, buildSide(rig, side))
	end
	for name, mesh in numbers.meshes do
		local slot = slots[string.match(name, "^(%a+)_") :: string]
		local size = Vector3.new(mesh.size[1], mesh.size[2], mesh.size[3]) * scale
		local at = CFrame.new(mesh.centre[1] * scale, mesh.centre[2] * scale, mesh.centre[3] * scale) * TURN
		local part = WingLooks.dress(loaded[Assets.wings[wingType][name]]:Clone(), model, name, size, root.CFrame * at, slot[1], slot[2])
		part.Transparency = slot[3]
		WingLooks.weld(root, part)
		rig.parts[name] = part
	end
	for name, point in numbers.points do
		local places = {}
		for i, side in if point.bone == "root" then { rig.sides[1] } else rig.sides do
			local attachment = Instance.new("Attachment")
			attachment.Name = if name == "Tip" then "WingTip" else name
			local at = Vector3.new(point.at[1] * side.side, point.at[2], point.at[3]) * scale
			local joint = side.byName[point.bone]
			attachment.Position = if joint then WingRig.place(joint, "rest"):PointToObjectSpace(at) else at - Vector3.new(0, rig.sunk, 0)
			attachment.Parent = if joint then joint.bone else root
			places[i] = attachment
		end
		rig.points[name] = places
	end
	return rig
end

-- Where a bone is, in the axes of the root: "now", at "rest", or in the pose "fold".
function WingRig.place(joint: Joint, how: string): CFrame
	local own = joint.rest
	if how == "now" then
		own *= joint.now
	elseif how == "fold" and joint.fold then
		own *= joint.fold.whole
	end
	return if joint.parent then WingRig.place(joint.parent, how) * own else own
end

---------------------------------------------------------------- moving
local function share(pose: Pose, amount: number): CFrame
	if amount > 0.999 and amount < 1.001 then
		return pose.whole
	end
	local turn = CFrame.fromAxisAngle(pose.axis, pose.angle * amount)
	return if pose.shift then CFrame.new(pose.shift * amount) * turn else turn
end

local function aimPistons(side: Side)
	for _, pair in side.pistons do
		local frames = {}
		for i, joint in pair do
			joint.now = CFrame.identity
			frames[i] = WingRig.place(joint, "now")
		end
		for i, joint in pair do -- each looks along its Y at the other
			local to = frames[i]:PointToObjectSpace(frames[3 - i].Position)
			local axis = Vector3.yAxis:Cross(to)
			if axis.Magnitude > 1e-5 then
				joint.now = CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, to.Y))
			end
		end
	end
end

local function special(rig: Rig, joint: Joint, side: number, clock: number, cf: CFrame): CFrame
	if joint.special == "lid" then -- shut like a stone on the ground, open in flight, breathing a little
		local open = rig.openness
		return cf * CFrame.Angles(0, rad(side * (26 - 60 * open + 4 * math.sin(clock * 1.6 + joint.data.order) * (0.4 + open))), 0)
	elseif joint.special == "loose" then
		local k = joint.data.order
		return cf + Vector3.new(math.sin(clock * 1.7 + k * 2), math.sin(clock * 1.3 + k), math.sin(clock * 1.1 + k * 3)) * 0.1 * rig.scale
	elseif joint.special == "ring" then
		return cf * CFrame.fromAxisAngle(joint.spin :: Vector3, rad(side * (RINGS[joint.data.name] * rig.turned % 360)))
	elseif joint.special == "neck" then -- each head looks about in a rhythm of its own
		local m, k = joint.slot.m, string.byte(joint.data.name, 2) - 48 + (if side > 0 then 0 else 6)
		local far = rad(WingRig.HEADS * (joint.data.link - 1) / 3) * m.amount * (1 - m.fold) * (1 - 0.4 * rig.openness)
		local t = clock * 2 * math.pi - 0.5 * joint.data.link
		return cf * CFrame.Angles(far * math.sin(t / (2.9 + 0.37 * k) + 2.4 * k), 0, far * math.sin(t / (4.3 + 0.29 * k) + 1.7 * k))
	elseif joint.special == "compass" and rig.compass then
		-- about its own Y until its needle, which is -Z in the axes of the mesh, shows the way
		joint.now = CFrame.identity
		local to = (rig.root.CFrame * WingRig.place(joint, "now")):VectorToObjectSpace(rig.compass)
		if math.abs(to.X) + math.abs(to.Z) > 1e-3 then
			return CFrame.Angles(0, math.atan2(-to.X, -to.Z), 0)
		end
	end
	return cf
end

-- Writes the pose of the last step again: whatever is not written in a frame shows spread wide in it.
function WingRig.hold(rig: Rig)
	if rig.baked then
		return -- the pose is in the places of the bones
	end
	for _, wing in rig.sides do
		for _, joint in wing.byName do
			joint.bone.Transform = joint.now
		end
	end
end

-- Sets the bones as `live` (WingMotion) says. whole: false far away and on low graphics: the arms move, the
-- feathers are only looked at now and then. dt: seconds since the last step.
function WingRig.step(rig: Rig, live: any, whole: boolean, dt: number?)
	if rig.baked then -- a still picture until now
		rig.baked = false
		for _, side in rig.sides do
			for _, joint in side.byName do
				joint.bone.CFrame = joint.rest
			end
		end
	end
	rig.stale += dt or 1 / 60
	local all = whole or rig.stale >= REFRESH
	rig.stale = if all then 0 else rig.stale
	rig.openness = live.fly + live.glide
	if live.amount == 1 then -- rings stand still under ReducedMotion
		rig.turned += math.clamp(live.clock - (rig.clock or live.clock), 0, 0.5) * (1 + RINGS_FLY * rig.openness)
	end
	rig.clock = live.clock
	local pose, remember, kind, clock, seed = WingMotion.pose, WingMotion.remember, rig.kind, live.clock, live.seed
	local scale = rig.scale
	local shut = if RUNNING[rig.wingType] then RUNNING[rig.wingType].shut or 0 else 0
	for _, wing in rig.sides do
		local side = wing.side
		for _, slot in wing.slots do
			if all or slot.always then -- the rest is only for the feathers
				remember(live, slot.delay, slot.gap, slot.m)
			end
		end
		for _, joint in wing.joints do
			if not (all or joint.always) then
				continue
			end
			local settle, fold, beat, x, y, z, mx, my, mz = pose(kind, joint.data, joint.slot.m, clock, side, seed)
			local cf = CFrame.Angles(rad(-x), rad(side * y), rad(-side * z))
			local run = joint.slot.m.run
			if shut > 0 and run > 0 and not joint.arm then
				settle += shut * run * (1 - joint.slot.m.open)
			end
			local up = if beat > 0 then joint.up else joint.down
			if beat ~= 0 and up then
				cf = share(up, math.abs(beat)) * cf
			end
			if settle ~= 0 and joint.settle then
				cf = share(joint.settle, settle) * cf
			end
			if fold ~= 0 and joint.fold then
				cf = share(joint.fold, fold) * cf
			end
			if joint.running and run > 0 then
				cf = share(joint.running, run) * cf
			end
			if joint.wide and rig.openness > 0 then
				cf *= share(joint.wide, rig.openness)
			end
			if mx ~= 0 or my ~= 0 or mz ~= 0 then
				cf += Vector3.new(-side * mx, my, -mz) * scale
			end
			if joint.special then
				cf = special(rig, joint, side, clock, cf)
			end
			joint.now = cf
		end
		if wing.pistons[1] then
			aimPistons(wing)
		end
	end
	WingRig.hold(rig)
end

-- A still picture: the pose goes into the places of the bones, which a copy of the model keeps.
function WingRig.still(rig: Rig, settled: number)
	rig.baked = true
	for _, wing in rig.sides do
		for _, joint in wing.joints do
			joint.now = if joint.settle then share(joint.settle, settled) else CFrame.identity
			if joint.special == "lid" then
				joint.now *= CFrame.Angles(0, rad(wing.side * (26 - 60 * (1 - settled))), 0)
			end
		end
		aimPistons(wing)
		for _, joint in wing.byName do
			joint.bone.CFrame = joint.rest * joint.now
			joint.bone.Transform = CFrame.identity
		end
	end
end

---------------------------------------------------------------- for the guns and the trail
local FEATHERS = 12 -- places a side at most

-- Where the feathers of the folded wings are, right and left in turn, in the axes of the root. As the feathers of
-- the plain wings: -Z along the feather, X through it.
function WingRig.feathers(rig: Rig): { CFrame }
	local found: { { CFrame } } = {}
	for s, wing in rig.sides do
		local own = {}
		for _, arms in { false, true } do -- the arm only if there is little else
			for _, joint in wing.joints do
				if joint.arm == arms and joint.data.kind ~= "engine" and #own < (if arms then 5 else FEATHERS) then
					local at = WingRig.place(joint, "fold")
					table.insert(own, CFrame.fromMatrix(at.Position, at.ZVector, -at.XVector, -at.YVector))
				end
			end
		end
		found[s] = own
	end
	local places = {}
	for i = 1, #found[1] do
		table.insert(places, found[1][i])
		table.insert(places, found[2][i])
	end
	return places
end

-- How far the pair reaches from the upright axis through its root as a meditating player's wings are held, about: over
-- the ends of the bones and the points, a little more for what is round them.
local ROUND = 1.3
function WingRig.reach(rig: Rig): number
	local reach = 0
	for _, side in rig.sides do
		local places: { [Joint]: CFrame } = {}
		for _, joint in side.joints do -- parents come first
			local own = joint.rest * (if joint.settle then share(joint.settle, 1 - MEDITATING) else CFrame.identity)
			local place = if joint.parent then places[joint.parent] * own else own
			places[joint] = place
			local tip = place * Vector3.new(0, joint.data.length * rig.scale, 0)
			reach = math.max(reach, math.sqrt(tip.X * tip.X + tip.Z * tip.Z))
			for _, points in rig.points do
				for _, point in points do
					if point.Parent == joint.bone then
						local at = place * point.Position
						reach = math.max(reach, math.sqrt(at.X * at.X + at.Z * at.Z))
					end
				end
			end
		end
	end
	return reach + ROUND * rig.scale
end

-- The box round the pair as its bones are now, in the axes of the root: its middle and its size. What the parts say
-- (GetBoundingBox) is the pair spread wide, and the splinters that circle it. The meshes reach as far beyond the ends of
-- the bones as they do at rest, where their size is known.
-- studs that the meshes stand out beyond that, up, down and to each side: plates on the hand, points of feathers, drops.
-- Measured with the points of the real meshes (tests/helpers/wing_outline.luau); the tests of the pictures and the plots
-- say so when a new pair needs a line here.
local CREST: { [string]: { up: number?, down: number?, side: number? } } = {
	ancient_magma = { up = 1.5 }, magma = { up = 2.3 }, starter = { up = 0.6 },
	ancient_frost = { up = 0.3 }, spore = { up = 0.2 }, blight = { down = 0.8 }, hydra = { up = 0.1, down = 0.2 }, eclipse = { down = 0.6 },
}
local LEAST = 0.2 -- beyond the bones in any case
local AIR = 1.04
function WingRig.box(rig: Rig): (Vector3, Vector3)
	local far = Vector3.one * math.huge
	local low, high, restLow, restHigh, meshLow, meshHigh = far, -far, far, -far, far, -far
	for _, side in rig.sides do
		for _, joint in side.byName do
			local tip = Vector3.new(0, joint.data.length * rig.scale, 0)
			local now, rest = WingRig.place(joint, "now"), WingRig.place(joint, "rest")
			low, high = low:Min(now.Position):Min(now * tip), high:Max(now.Position):Max(now * tip)
			restLow, restHigh = restLow:Min(rest.Position):Min(rest * tip), restHigh:Max(rest.Position):Max(rest * tip)
		end
	end
	for _, mesh in WingModels[rig.wingType].meshes do
		local centre = Vector3.new(mesh.centre[1], mesh.centre[2], mesh.centre[3]) * rig.scale
		local half = Vector3.new(mesh.size[1], mesh.size[2], mesh.size[3]) * rig.scale / 2
		meshLow, meshHigh = meshLow:Min(centre - half), meshHigh:Max(centre + half)
	end
	local least = Vector3.one * LEAST * rig.scale
	local crest = CREST[rig.wingType] or {}
	local side = crest.side or 0
	low -= (restLow - meshLow):Max(least) + Vector3.new(side, crest.down or 0, 0) * rig.scale
	high += (meshHigh - restHigh):Max(least) + Vector3.new(side, crest.up or 0, 0) * rig.scale
	return (low + high) / 2, (high - low) * AIR
end

function WingRig.span(wingType: string): number
	return WingModels[wingType].span
end

-- The tip of a wing (1 right, 2 left) spread wide, in the axes of the root.
function WingRig.wide(rig: Rig, i: number): Vector3
	local at = WingModels[rig.wingType].points.Tip.at
	return Vector3.new(at[1] * rig.sides[i].side, at[2], at[3]) * rig.scale
end

local HOSTS = { "arm2", "hand", "f1_1" }

-- The bones of a wing (1 right, 2 left) that carry particles: along the arm, else those next to it.
function WingRig.hosts(rig: Rig, i: number): { Bone }
	local side, bones = rig.sides[i], {}
	for _, name in HOSTS do
		if side.byName[name] then
			table.insert(bones, side.byName[name].bone)
		end
	end
	for _, joint in side.joints do
		if #bones < #HOSTS and joint.always and not table.find(bones, joint.bone) then
			table.insert(bones, joint.bone)
		end
	end
	return bones
end

-- Where the tip of a wing (1 right, 2 left) is now, in the axes of the root.
function WingRig.tip(rig: Rig, i: number): Vector3
	local joint = rig.sides[i].byName[WingModels[rig.wingType].points.Tip.bone]
	return WingRig.place(joint, "now") * rig.points.Tip[i].Position
end

return WingRig

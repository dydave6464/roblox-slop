-- A guardian's body does not stop the camera: nobody should be pushed about by it. So the camera can end up inside
-- of one, and then the piece it is in fades, on this player's screen only. LocalTransparencyModifier changes neither
-- what a shot hits nor what the others see. The Leviathan lies round the whole arena, so of that one also fades what is
-- close to the camera and what stands between it and the player: in the fight, after a defeat, and while it bursts apart.
-- The pieces of any other fly apart over the heads of those who won, and fade there in the same way.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BossRig = require(Shared:WaitForChild("BossRig"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local LeviathanRules = require(Shared:WaitForChild("LeviathanRules"))
local LeviathanShape = require(Shared:WaitForChild("LeviathanShape"))

local EVERY = 0.1 -- seconds
local FADED = 0.85
local NEAR, OUT = 1, 3 -- studs round a piece: it fades from NEAR on and comes back beyond OUT
local CLOSE, FREE = 10, 13 -- the same round the Leviathan: a spike before the camera fills the picture
local BESIDE, PAST = 1, 3 -- studs round the way from the camera to the player: it fades within BESIDE and comes back beyond PAST
local FURTHEST = 140 -- studs: the camera goes 128 from the player; what is further is no way to them
local MARGIN = 40 -- studs further than its size, to look at a guardian at all

-- What sits on another piece without its name; Torso_Crystals says it by itself.
local ON = { Core = "Torso", Eyes = "Head", Jaw = "Head", LeftJaw = "Head", RightJaw = "Head" }

local SeeThrough = {}

local faded: { [BasePart]: boolean } = {}
local joints: { [string]: CFrame } = {} -- of the Leviathan's pieces: where the joint is, from the piece's middle

-- "Coil" for Coil1, Coil2 and Coil_Rift; "Torso" also for the TorsoPlate of the built stand-in (LeviathanModel)
local function limbOf(name: string): string
	return string.match((string.gsub(name, "Plate$", "")), "^%a+") or name
end

-- Whether a piece of the Leviathan is close to the camera or between it and the player; nil without its joint.
local function before(part: BasePart, at: Vector3, to: Vector3): boolean?
	local shape, joint = LeviathanShape[part.Name], joints[part.Name]
	if not shape or not joint then
		return nil
	end
	local frame = part.CFrame * joint
	local from = frame:PointToObjectSpace(at)
	local way = frame:PointToObjectSpace(to) - from
	local long = way:Dot(way)
	local close, beside = if faded[part] then FREE else CLOSE, if faded[part] then PAST else BESIDE
	for i = 1, #shape, 4 do
		local off, radius = Vector3.new(shape[i], shape[i + 1], shape[i + 2]) - from, shape[i + 3]
		if off.Magnitude <= radius + close then
			return true
		end
		local share = if long > 1e-6 then math.clamp(off:Dot(way) / long, 0, 1) else 0
		if (off - way * share).Magnitude <= radius + beside then
			return true
		end
	end
	return false
end

local function inBox(part: BasePart, at: Vector3): boolean
	local off, half = part.CFrame:PointToObjectSpace(at), part.Size / 2
	local more = if faded[part] then OUT else NEAR
	return math.abs(off.X) <= half.X + more and math.abs(off.Y) <= half.Y + more and math.abs(off.Z) <= half.Z + more
end

-- Whether the way from the camera to the player goes through a piece, or close by it.
local function inWay(part: BasePart, at: Vector3, to: Vector3): boolean
	local from, more = part.CFrame:PointToObjectSpace(at), if faded[part] then PAST else BESIDE
	local way, half = part.CFrame:PointToObjectSpace(to) - from, part.Size / 2
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local start, goes, reach = (from :: any)[axis], (way :: any)[axis], (half :: any)[axis] + more
		if math.abs(goes) < 1e-6 then
			if math.abs(start) > reach then
				return false
			end
		else
			local one, other = (-reach - start) / goes, (reach - start) / goes
			first, last = math.max(first, math.min(one, other)), math.min(last, math.max(one, other))
		end
	end
	return first <= last
end

-- What sits on a held piece goes with it.
local function holdOn(pieces: { Instance }, held: { [string]: boolean }, now: { [BasePart]: boolean })
	if not next(held) then
		return
	end
	for _, part in pieces do
		local on = ON[part.Name] or string.match(part.Name, "^(.-)_")
		if on and (held[on] or held[ON[on] or ""]) and part:IsA("BasePart") then -- also Jaw_Crystals with Head
			now[part] = true
		end
	end
end

local function look(place: string, kind: string, at: Vector3, now: { [BasePart]: boolean })
	local model = workspace:FindFirstChild("Guardian_" .. place)
	local rig = BossRig.models[kind]
	if not model or not model:IsA("Model") or not rig or model:GetAttribute("Burst") then
		return
	end
	if (model:GetPivot().Position - at).Magnitude > (rig.reach or rig.height) + MARGIN then
		return
	end
	local pieces, held = model:GetDescendants(), {} -- held: by name
	for _, part in pieces do
		if part:IsA("BasePart") and inBox(part, at) then
			now[part], held[part.Name] = true, true
		end
	end
	holdOn(pieces, held, now)
end

-- Its pieces, or after a win the copies of them that fly apart (BossBurst); nil: it is not there.
local function leviathan(): { Instance }?
	local model = workspace:FindFirstChild("Guardian_" .. LeviathanRules.PLACE)
	if model and not model:GetAttribute("Burst") then
		local pieces = model:GetDescendants()
		for _, joint in pieces do
			if joint:IsA("Motor6D") and joint.Part1 then
				joints[joint.Part1.Name] = joint.C1
			end
		end
		return pieces
	end
	local burst = workspace:FindFirstChild("BossBurst")
	return if burst and burst:FindFirstChild("Coil1") then burst:GetChildren() else nil
end

local function lookAtLeviathan(at: Vector3, to: Vector3, now: { [BasePart]: boolean })
	local pieces = leviathan()
	if not pieces then
		return
	end
	if (to - at).Magnitude > FURTHEST then
		to = at
	end
	local held, limbs = {}, {}
	for _, part in pieces do
		if part:IsA("BasePart") then
			local is = before(part, at, to)
			if is or is == nil and inBox(part, at) then
				held[part.Name], limbs[limbOf(part.Name)] = true, true
				now[part] = true
			end
		end
	end
	if next(limbs) then -- the coil and the tail are of one piece to the eye
		for _, part in pieces do
			if part:IsA("BasePart") and limbs[limbOf(part.Name)] then
				held[part.Name], now[part] = true, true
			end
		end
	end
	holdOn(pieces, held, now)
end

-- The copies of any other guardian's pieces that fly apart (BossBurst).
local function lookAtBurst(at: Vector3, to: Vector3, now: { [BasePart]: boolean })
	local burst = workspace:FindFirstChild("BossBurst")
	if not burst or burst:FindFirstChild("Coil1") or (to - at).Magnitude > FURTHEST then
		return
	end
	for _, part in burst:GetChildren() do
		if part:IsA("BasePart") and (inBox(part, at) or inWay(part, at, to)) then
			now[part] = true
		end
	end
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local at, now = camera.CFrame.Position, {}
	for planetId, planet in Catalog.planets do
		if planet.boss then
			look(planetId, planet.boss, at, now)
		end
	end
	lookAtLeviathan(at, camera.Focus.Position, now)
	lookAtBurst(at, camera.Focus.Position, now)
	for part in faded do
		if not now[part] then
			part.LocalTransparencyModifier = 0
		end
	end
	for part in now do
		if not faded[part] then
			part.LocalTransparencyModifier = FADED
		end
	end
	faded = now
end

function SeeThrough.start()
	task.spawn(function()
		local said = ""
		while true do
			local ok, err = pcall(step)
			if not ok and tostring(err) ~= said then -- ten times a second: the same one only once
				said = tostring(err)
				warn("SeeThrough: " .. said)
			end
			task.wait(EVERY)
		end
	end)
end

return SeeThrough

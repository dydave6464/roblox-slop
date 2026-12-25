-- Stands in for the Rift Leviathan's own model until that is imported: the same pieces, joints and places
-- (LeviathanRig), built from parts and hung on an anchored Root by Motor6Ds, so that everything that moves,
-- bursts and hits the real one works on this one too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeviathanRig = require(ReplicatedStorage.Shared.LeviathanRig)

local LeviathanModel = {}

local ARMOUR = Color3.fromRGB(44, 30, 74)
local PLATE = Color3.fromRGB(78, 52, 122)
local HORN = Color3.fromRGB(24, 18, 40)
local CRACK = Color3.fromRGB(206, 92, 255)
local HEART = Color3.fromRGB(255, 120, 235)
local EYE = Color3.fromRGB(255, 214, 250)
local HOLE = Color3.fromRGB(150, 60, 255)

local model: Model -- the one being built
local main: { [string]: BasePart } -- the piece each joint moves

local V, CF = Vector3.new, CFrame.new

-- One part of the piece `name`: the first is what the joint holds, the others are fixed to it.
local function part(name: string, class: string, size: Vector3, cf: CFrame, color: Color3, neon: boolean?): BasePart
	local one = Instance.new(class) :: any
	one.Name = if main[name] then name .. "Plate" else name
	one.Anchored = false
	one.CanCollide, one.CanTouch, one.CanQuery = false, false, true
	one.Massless, one.CastShadow = true, false
	one.Size = size
	one.CFrame = cf
	one.Color = color
	one.Material = if neon then Enum.Material.Neon else Enum.Material.Metal
	one.TopSurface, one.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	one.Parent = model
	local held = main[name]
	if held then
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = held, one
		weld.Parent = one
	else
		main[name] = one
	end
	return one
end

-- A bone between two places: a tapering row of balls under pointed plates, dark, with a crack along it.
local function limb(name: string, from: Vector3, to: Vector3, thick: number, thin: number, count: number, spikes: Vector3)
	local way = to - from
	for i = 0, count - 1 do
		local share = (i + 0.5) / count
		local at, wide = from + way * share, thick + (thin - thick) * share
		local ball = part(name, "Part", V(wide, wide, wide), CF(at), ARMOUR) :: any
		ball.Shape = Enum.PartType.Ball
		-- a pointed plate over it, leaning back along the bone
		local up = (spikes * wide - way.Unit * wide * 0.6).Unit
		local plate = CFrame.lookAt(at + up * wide * 0.45, at + up * wide * 0.45 + way) -- its top away from the bone
		part(name, "WedgePart", V(wide * 0.5, wide * 0.7, wide * 0.8), plate, PLATE)
	end
end

local function pointed(name: string, at: Vector3, to: Vector3, wide: number, color: Color3, neon: boolean?)
	local length = (to - at).Magnitude
	local cf = CFrame.lookAt((at + to) / 2, to) * CFrame.Angles(-math.pi / 2, 0, 0) -- its +Y along the way
	for turn = 0, 1 do
		part(name, "WedgePart", V(wide, length, wide / 2), cf * CFrame.Angles(0, turn * math.pi, 0) * CF(0, 0, -wide / 4), color, neon)
	end
end

local function build()
	local up, out = Vector3.yAxis, Vector3.zAxis
	-- chest: the heart between open plates
	limb("Torso", V(0, 4, 130), V(0, 46, 126), 46, 26, 4, out)
	for _, s in { -1, 1 } do
		pointed("Torso", V(s * 8, 46, 110), V(s * 15, 14, 108), 12, PLATE)
		pointed("Torso", V(s * 20, 40, 120), V(s * 34, 60, 128), 9, HORN)
		pointed("Torso_Rift", V(s * 12, 48, 108), V(s * 20, 20, 105), 2.4, CRACK, true)
	end
	local heart = part("Core", "Part", V(15, 15, 15), CF(0, 34, 111), HEART, true) :: any
	heart.Shape = Enum.PartType.Ball
	-- neck and head
	limb("Neck1", V(0, 42, 126), V(0, 64, 138), 30, 27, 2, out)
	limb("Neck2", V(0, 64, 138), V(0, 82, 126), 27, 24, 2, out)
	limb("Neck3", V(0, 82, 126), V(0, 84, 106), 24, 22, 2, up)
	pointed("Neck_Rift", V(0, 60, 124), V(0, 76, 120), 3, CRACK, true)
	part("Head", "Part", V(26, 17, 28), CF(0, 87, 98), ARMOUR)
	for _, s in { -1, 1 } do
		pointed("Head", V(s * 6, 86, 90), V(s * 3, 74, 60), 13, ARMOUR) -- the snout
		pointed("Head", V(s * 9, 94, 104), V(s * 20, 106, 144), 8, HORN)
		pointed("Head", V(s * 13, 84, 104), V(s * 33, 88, 124), 7, HORN)
		pointed("Head", V(s * 4, 76, 66), V(s * 4, 68, 64), 2.4, EYE)
		for i = 0, 2 do
			part("Eyes", "Part", V(1.4, 2, 5 - i), CF(s * 13.2, 90 - i * 2, 98 - i * 5) * CFrame.Angles(s * 0.1, 0, s * 0.4), EYE, true)
		end
		pointed(if s < 0 then "LeftJaw" else "RightJaw", V(s * 8, 76, 108), V(s * 8, 64, 67), 7, ARMOUR)
		pointed(if s < 0 then "LeftJaw" else "RightJaw", V(s * 8, 65, 72), V(s * 8, 71, 70), 2.4, EYE)
	end
	part("Jaw", "Part", V(13, 5, 14), CF(0, 74, 102) * CFrame.Angles(-0.25, 0, 0), ARMOUR)
	part("Head_Rift", "Part", V(11, 3, 24), CF(0, 77, 90) * CFrame.Angles(-0.25, 0, 0), CRACK, true)
	-- the claws on the edge
	for side, s in { Left = -1, Right = 1 } do
		limb(side .. "Arm", V(s * 24, 34, 118), V(s * 63, 50, 125), 20, 16, 3, up)
		limb(side .. "Forearm", V(s * 67, 55, 128), V(s * 47, 32, 91), 17, 12, 3, up)
		for i = -1, 1 do
			pointed(side .. "Forearm", V(s * 46 + i * 7, 32, 94), V(s * 44 + i * 13, 20.5, 76), 5, HORN)
		end
	end
	-- the body round the edge
	local function round(degrees: number, y: number, distance: number)
		local a = math.rad(degrees)
		return V(math.sin(a) * distance, y, math.cos(a) * distance)
	end
	for i = 0, 7 do
		local name = if i < 3 then "Coil1" else "Coil2"
		local from, to = 26 + i * 17, 26 + (i + 1) * 17
		local function high(degrees)
			return 21 + 5 * math.sin(math.rad(degrees * 3))
		end
		local near, on = 121 + 14 * math.max(0, 1 - i / 2), 121 + 14 * math.max(0, 1 - (i + 1) / 2) -- further out behind the arm
		limb(name, round(from, high(from), near), round(to, high(to), on), 31, 31, 2, up)
		pointed("Coil_Rift", round(from + 2, high(from) + 6, 106), round(to - 4, high(to) + 2, 106), 2.6, CRACK, true)
	end
	-- the tail
	local at = { V(0, 14, -112), V(0, 40, -124), V(0, 66, -122), V(0, 88, -108), V(0, 98, -84) }
	for i = 1, 4 do
		limb("Tail" .. i, at[i], at[i + 1], 25 - i * 3, 22 - i * 3, 2, V(0, 0.3, -1).Unit)
	end
	limb("Tail5", at[5], V(0, 92, -72), 11, 9, 1, up)
	pointed("Tail5", V(0, 94, -76), V(0, 77, -42), 9, HORN) -- it hangs: REST in LeviathanRig
	for _, s in { -1, 1 } do
		pointed("Tail5", V(s * 3, 95, -78), V(s * 9, 88, -62), 5, HORN)
	end
	pointed("Tail_Rift", V(0, 68, -113), V(0, 86, -102), 2.4, CRACK, true)
	-- the torn hole it comes out of: a ragged ring behind it
	for i = 0, 13 do
		local a, b = i / 14 * 2 * math.pi, (i + 1.3) / 14 * 2 * math.pi
		local far, near = 34 + i % 3 * 5, 36 + (i + 1) % 3 * 4
		pointed("Rift", V(math.cos(a) * far, 40 + math.sin(a) * far, 138), V(math.cos(b) * near, 40 + math.sin(b) * near, 138), 6, HOLE, true)
	end
end

function LeviathanModel.build(): Model
	model, main = Instance.new("Model"), {}
	model.Name = "Rift Leviathan"
	local rig = LeviathanRig.model
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size, root.Transparency, root.Anchored = Vector3.one, 1, true
	root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = false, false, false, false
	root.CFrame = CF(0, rig.height / 2, 0)
	root.Parent = model
	model.PrimaryPart = root
	build()
	for _, joint in rig.joints do
		local held, piece = if joint.parent then main[joint.parent] else root, main[joint.name]
		local frame = CF(joint.pos[1], joint.pos[2], joint.pos[3])
		local motor = Instance.new("Motor6D")
		motor.Name = joint.name
		motor.Part0, motor.Part1 = held, piece
		motor.C0 = held.CFrame:ToObjectSpace(frame)
		motor.C1 = piece.CFrame:ToObjectSpace(frame)
		motor.Parent = held
	end
	for name, light in { Core = { HEART, 1.2, 24 }, Head_Rift = { CRACK, 1, 20 } } do
		local lamp = Instance.new("PointLight")
		lamp.Color, lamp.Brightness, lamp.Range, lamp.Shadows = light[1], light[2], light[3], false
		lamp.Parent = main[name]
	end
	return model
end

return LeviathanModel

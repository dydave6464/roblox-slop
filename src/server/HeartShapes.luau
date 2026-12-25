--[[ Shapes that stand in the heartland of more than one planet: the Energy Crystal one collects, needles, and what rings
the third hidden spot. Drawn with ShapeKit; what only one planet has is drawn in its decoration module. ]]
local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
local ShapeKit = require(script.Parent.ShapeKit)

local HeartShapes = {}

local PI, TAU = math.pi, math.pi * 2
local V = Vector3.new
local M = Enum.Material
local UP = Vector3.yAxis
local body, blade, claw, spindle, lean, round = ShapeKit.body, ShapeKit.blade, ShapeKit.claw, ShapeKit.spindle, ShapeKit.lean, ShapeKit.round

local function C(hex: number): Color3
	return Color3.fromRGB(hex // 65536, hex // 256 % 256, hex % 256)
end
local WHITE = C(0xFFFFFF)

--[[ A giant crystal: two four-edged blades through each other, turned against each other, so that it has eight edges and
no flat side, and a narrow core in it that shines. It is widest where it leaves the ground. ]]
function HeartShapes.giant(skin, core, foot: Vector3, dir: Vector3, h: number, w: number, dark: Color3, light: Color3, glow: Color3, turn: number)
	local whole = h / 0.88 -- so much of it stands out of the ground
	local root = foot - dir.Unit * (whole - h)
	blade(skin, root, dir, whole, w, w * 0.78, dark, turn, 0.135)
	blade(skin, root, dir, whole * 0.92, w * 0.82, w * 0.92, light, turn + PI / 4, 0.17)
	if core then
		blade(core, root, dir, whole * 0.8, w * 0.22, w * 0.22, glow, turn, 0.16) -- rooted: its foot must not hang in the glass
	end
end

-- What the ground's skin breaks into, crust or ice: a slab on its edge and a wedge pushed under it, no higher than a knee.
-- Lies at `at`, `wide` studs across and raised by `rise` radians outward, in the direction of angle `a`.
function HeartShapes.slab(b, at: Vector3, a: number, wide: number, rise: number, i: number, tones)
	ShapeKit.add(b, "Part", CFrame.new(at) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0.1 * (i % 3 - 1), 0, rise), V(wide * 0.62, 0.9, wide), tones[1 + i % 2])
	ShapeKit.add(b, "WedgePart", CFrame.new(at + V(0, 0.1, 0)) * CFrame.Angles(0, 0.7 - a, 0) * CFrame.Angles(0.12, 0, rise * 0.7), V(wide * 0.7, 0.8, wide * 0.6), tones[3 - i % 3 // 2])
end

-- Whether something that lies at `at`, `wide` studs to each side and `long` to front and back, leaves the foot of every
-- mineral of planet `P` free.
function HeartShapes.offTheNodes(P, at: CFrame, wide: number, long: number): boolean
	for tier, list in P.nodes do
		local room = Layout.nodeRadius[tier] or Layout.nodeRadius.common
		for _, node in list do
			local spot = at:PointToObjectSpace(V(node.x, at.Y, node.z))
			if math.abs(spot.X) < wide + room and math.abs(spot.Z) < long + room then
				return false
			end
		end
	end
	return true
end

-- Needles out of one root, tinted by whoever puts them there: `mat` Neon as sparks on the ground, or Glass as icicles.
local function needles(mat: Enum.Material, turn: number, list)
	return function()
		local b = body(mat, { tint = true, glow = mat == M.Neon, solid = "none" })
		for i, one in list do
			local a = turn + one[1]
			blade(b, round(a, 0.5, -0.5), lean(a, one[2]), one[3], one[4], one[4] * 0.8, WHITE, i, 0.2)
		end
		return { b }
	end
end
local FANS = {
	{ { 0, 0.12, 5.6, 0.95 }, { 1.4, 0.5, 3.9, 0.7 }, { 2.9, 0.7, 3.2, 0.6 }, { 4.3, 0.45, 4.4, 0.75 }, { 5.4, 1, 2.4, 0.5 } },
	{ { 0.5, 0.35, 5, 0.9 }, { 3.4, 0.3, 5.4, 0.9 }, { 2, 0.95, 2.6, 0.55 }, { 4.9, 0.8, 3.2, 0.6 } },
	{ { 0, 0.6, 4.6, 0.8 }, { 0.9, 0.2, 5.8, 1 }, { 2.2, 0.75, 3.4, 0.65 }, { 4, 0.6, 3.6, 0.7 }, { 5.2, 1.1, 2.2, 0.5 } },
}
HeartShapes.sparks, HeartShapes.icicles = {}, {}
for i, list in FANS do
	HeartShapes.sparks[i] = needles(M.Neon, i, list)
	HeartShapes.icicles[i] = needles(M.Glass, i, list)
end

-- What hangs from the roof of the cave, from its middle: teeth of its rock, over everybody's head, tinted as it is
HeartShapes.hanging = function()
	local b = body(M.Slate, { tint = true, solid = "none" })
	for i = 0, 9 do
		local a = i * 2.4
		local r = 2.5 + i * 0.75
		blade(b, round(a, r, 1), V(math.sin(i) * 0.12, -1, math.cos(i) * 0.12), 2.6 + i * 5 % 7 * 0.45, 1.5 + i % 3 * 0.4, 1.4, WHITE, i, 0.2)
	end
	return { b }
end

--[[ Broken rock round the cave and before the laboratory, of the planet's own rock `mat` and tinted as it is, in the frame of
the spot. The cave's stops nobody: its walls are blocks, and no rock reaches past their inner faces into the room. ]]
local GREY = C(0xCCCCD4) -- times the tint
function HeartShapes.caveRock(mat: Enum.Material)
	return function()
		local b = body(mat, { tint = true, solid = "none", name = "Rock" })
		for _, s in { -1, 1 } do
			for i = 0, 2 do
				ShapeKit.lump(b, V(s * 18.2, 6.5 + i % 2 * 2, -6 + i * 10), V(13, 19 - i * 2, 13), WHITE, i * 1.7 + s, GREY)
			end
			ShapeKit.lump(b, V(s * 12.3, 5, -13.8), V(8.6, 13, 8), GREY, s, WHITE) -- the mouth
			blade(b, V(s * 16, 10, -8), V(s * 0.35, 1, -0.3), 15, 9, 7, WHITE, s, 0.3)
		end
		for i = -1, 1 do
			ShapeKit.lump(b, V(i * 10, 16.4, -10), V(12, 5.4, 8.4), WHITE, i * 2, GREY) -- over the mouth
			ShapeKit.lump(b, V(i * 11, 9, 24), V(14, 20 - math.abs(i) * 4, 10), GREY, i + 0.4, WHITE) -- behind
			blade(b, V(i * 9, 12, 20 - math.abs(i) * 6), V(i * 0.3, 1, 0.25), 15 - math.abs(i) * 4, 10, 8, WHITE, i, 0.3)
		end
		return { b }
	end
end
function HeartShapes.labRock(mat: Enum.Material)
	return function()
		local b = body(mat, { tint = true, solid = "exact", name = "Rock" })
		for i, one in { { V(-11, 5, -16.8), V(15, 13, 10) }, { V(17, 5, -16.8), V(12.5, 12, 10) }, { V(7.25, 5, -21.5), V(9, 11.5, 7.5) } } do
			ShapeKit.lump(b, one[1], one[2], WHITE, i * 0.3, GREY)
			blade(b, one[1] * V(1, 0, 1) - UP * 2, V(0.2 * (i - 2), 1, 0.12), one[2].Y * 1.25, one[2].X * 0.55, one[2].Z * 0.6, GREY, i, 0.4)
		end
		return { b }
	end
end

--[[ The Energy Crystal. It must say "take me" among all the other crystals: it alone hangs in the air, a deep blue point
at both ends, split so that its light shows, over a claw of four that has let it go; splinters circle it. ]]
HeartShapes.energy = function()
	local skin, light = body(M.Glass, { refl = 0.1 }), body(M.Neon, { glow = true })
	local DARK, EDGE = C(0x0A1C5C), C(0x2C62D8)
	for i = 0, 3 do -- the claw
		local a = PI / 4 + i * PI / 2
		claw(skin, round(a, 0.75, -0.5), a, 0.95, -0.5, 3.1, 0.95, DARK, 3, EDGE)
	end
	local foot = V(0, 2.1, 0)
	spindle(light, foot - UP * 0.15, UP, 7.4, 1.8, C(0x1450F0), 0.42, 0.3)
	for i = 0, 2 do -- the crystal, in three splinters
		local a = i * TAU / 3
		blade(skin, foot + round(a, 0.74, i * 0.12), UP + round(a, 0.01, 0), 6.9 - i * 0.35, 1.05, 0.8, if i == 1 then DARK else EDGE, PI / 2 - a, 0.42)
	end
	for i = 0, 4 do -- what circles it
		local a = 0.4 + i * TAU / 5
		blade(light, round(a, 1.95, 4.2 + math.sin(i * 2.4) * 0.8), V(-math.sin(a) * 0.35, 1, math.cos(a) * 0.35), 1.5, 0.42, 0.3, C(0x2E7CF8), a, 0.45)
	end
	return { skin, light }
end

-- A star with many points, all aglow: a lamp, or what one sees of a comet. One stud from its middle to its longest point.
HeartShapes.star = function()
	local b = body(M.Neon, { glow = true, tint = true })
	for i = 0, 11 do
		local y = 1 - (i + 0.5) / 6
		local flat, a = math.sqrt(1 - y * y), i * 2.4
		blade(b, Vector3.zero, V(math.cos(a) * flat, y, math.sin(a) * flat), if i % 3 == 0 then 1 else 0.68, 0.5, 0.5, WHITE, a, 0.12)
	end
	return { b }
end

--[[ What rings the third hidden spot, by PlanetLooks' `deposit`, each 40 studs long, leaning over the chest in the middle,
which lies toward -X. The second part shines in the planet's colour. ]]
local IN = PI
HeartShapes.ring = {
	glass = function()
		local skin, core = body(M.Glass, { tint = true, t = 0.08, refl = 0.08 }), body(M.Neon, { glow = true, tint = true })
		HeartShapes.giant(skin, core, V(0, 0, 0), V(-0.24, 1, 0), 40, 8, WHITE, WHITE, WHITE, 0.3)
		return { skin, core }
	end,
	rock = function()
		local rock, vein = body(M.Slate, { tint = true, solid = "exact" }), body(M.Neon, { glow = true, tint = true })
		claw(rock, V(0, -3, 0), IN, -0.12, 0.85, 42, 8.2, WHITE, 5)
		claw(vein, V(0, 1, 0) + V(-2.1, 0, 0), IN, -0.12, 0.8, 34, 3.6, WHITE, 5)
		return { rock, vein }
	end,
	ribs = function()
		local rib, joint = body(M.CorrodedMetal, { tint = true, solid = "exact" }), body(M.Neon, { glow = true, tint = true })
		claw(rib, V(0, -3, 0), IN, -0.35, 1.15, 40, 5, WHITE, 6)
		claw(joint, V(-1.5, 0, 0), IN, -0.35, 1.1, 32, 2.3, WHITE, 6) -- what still glows between its joints
		return { rib, joint }
	end,
	pods = function()
		local stalk, pod = body(M.Slate, { tint = true, solid = "exact" }), body(M.Neon, { glow = true, tint = true })
		local tip = claw(stalk, V(0, -3, 0), IN, -0.3, 0.6, 28, 5.6, WHITE, 5)
		for i = 0, 4 do -- a hooked husk, open round what glows
			local a = i / 5 * TAU
			claw(stalk, tip + round(a, 0.9, -0.5), a, 1.25, -0.75, 10, 2.8, WHITE, 3)
		end
		spindle(pod, tip, UP, 9, 4.2, WHITE, 0.4, 0)
		return { stalk, pod }
	end,
}

return HeartShapes

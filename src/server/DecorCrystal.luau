-- What stands on the Crystal Planet: giant crystals in clusters, one large and two small, sparks of them on the ground
-- between, and the crown of giants. All are drawn here and melted by ShapeKit.
local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.Layout)
local HeartShapes = require(script.Parent.HeartShapes)
local Parts = require(script.Parent.WorldParts)
local ShapeKit = require(script.Parent.ShapeKit)

local DecorCrystal = {}

local TAU = math.pi * 2
local V3 = Vector3.new
local M = Enum.Material
local body, lean, round = ShapeKit.body, ShapeKit.lean, ShapeKit.round
local V, light, anchor = Parts.V, Parts.light, Parts.anchor

local function C(hex: number): Color3
	return Color3.fromRGB(hex // 65536, hex // 256 % 256, hex % 256)
end

-- dark side, light side, core (Neon shows far paler than its colour)
local TONES = {
	violet = { C(0x4A2C9C), C(0x7650D6), C(0x5410E8) },
	cyan = { C(0x125C80), C(0x2C98BE), C(0x0884C4) },
	magenta = { C(0x7A1A74), C(0xB244AA), C(0xBC0C88) },
	blue = { C(0x26368C), C(0x4A62CC), C(0x2030DC) },
}

---------------------------------------------------------------- the shapes
local GIANT = 44 -- studs: the height of the large one of a cluster as drawn
-- each: { angle, lean, how far from the middle, height, width }; the first is the large one
local function cluster(tone: string, list)
	return function()
		local skin, core = body(M.Glass, { t = 0.06, refl = 0.08, solid = "exact" }), body(M.Neon, { glow = true })
		local tones = TONES[tone]
		for i, one in list do
			local a, thin = one[1], one[5] < 4
			HeartShapes.giant(skin, if thin then nil else core, round(a, one[3], 0), lean(a, one[2]), one[4], one[5], tones[1], tones[2], tones[3], a + i)
		end
		return { skin, core }
	end
end
local CLUSTERS = {
	cluster("violet", { { 0, 0.1, 0, GIANT, 9.5 }, { 2, 0.5, 5.5, 21, 5.6 }, { 4.4, 0.62, 5.2, 14, 4.4 }, { 5.6, 0.9, 5, 7, 2.6 } }),
	cluster("cyan", { { 0, 0.24, 1, GIANT, 9 }, { 3.3, 0.3, 5, 26, 6.2 }, { 1.7, 0.75, 5, 12, 4.2 }, { 4.9, 0.85, 5, 8, 2.8 } }),
	cluster("magenta", { { 0, 0.05, 0, GIANT, 8.6 }, { 1, 0.38, 5, 28, 6 }, { 3.6, 0.55, 5.4, 18, 5 }, { 5.1, 1, 5, 7, 2.6 } }),
	cluster("blue", { { 0, 0.17, 0, GIANT, 10 }, { 2.5, 0.62, 5.6, 17, 5 }, { 3.9, 0.36, 5, 24, 5.6 } }),
	cluster("violet", { { 0, 0.32, 1.5, GIANT, 9 }, { 3.1, 0.2, 4.5, 31, 7 }, { 1.4, 0.7, 5, 13, 4.2 }, { 4.6, 0.9, 5, 8, 2.8 } }),
	cluster("cyan", { { 0, 0.08, 0, GIANT, 9.2 }, { 0.8, 0.6, 5.4, 19, 5 }, { 3, 0.42, 5.4, 23, 5.6 }, { 4.8, 0.7, 5, 12, 4 } }),
}

-- The crown of giants, each: { x, z, height, width, lean outward, tone }
local CROWN = {
	{ 0, 0, 124, 21, 0.03, "violet" },
	{ 14, 6, 86, 14, 0.2, "cyan" },
	{ -13, 8, 78, 13, 0.24, "magenta" },
	{ 4, -15, 66, 12, 0.26, "blue" },
	{ -8, -13, 50, 10, 0.4, "violet" },
	{ 19, -8, 46, 9, 0.42, "magenta" },
	{ 2, 19, 40, 8.5, 0.45, "cyan" },
	{ -21, -3, 26, 6.5, 0.6, "blue" },
}
local function crown()
	local skin, core = body(M.Glass, { t = 0.06, refl = 0.08, solid = "exact" }), body(M.Neon, { glow = true })
	for i, one in CROWN do
		local at, tones = V3(one[1], 0, one[2]), TONES[one[6]]
		local out = if at.Magnitude > 0 then at.Unit else Vector3.xAxis
		HeartShapes.giant(skin, core, at, Vector3.yAxis + out * one[5], one[3], one[4], tones[1], tones[2], tones[3], i)
	end
	return { skin, core }
end

DecorCrystal.shapes = { cluster = CLUSTERS, crown = crown }

---------------------------------------------------------------- where they stand
local SPARKS = { TONES.violet[3], TONES.cyan[3], TONES.magenta[3], TONES.blue[3] }

function DecorCrystal.build(parent, id, P, _theme, rand)
	local function places(count, from, edge, room, put)
		local placed, tries = 0, 0
		while placed < count and tries < 4000 do
			tries += 1
			local a = rand:NextNumber(0, TAU)
			local d = rand:NextNumber(from, P.landRadius - edge)
			local x, z = P.center.x + math.cos(a) * d, P.center.z + math.sin(a) * d
			if Layout.isClear(id, x, z, room) then
				placed += 1
				put(CFrame.new(x, Layout.groundHeight(id, x, z), z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0), placed)
			end
		end
	end
	places(38, 70, 14, 12, function(ground, i)
		local kind, h = 1 + i % #CLUSTERS, rand:NextNumber(26, 62)
		ShapeKit.stand(parent, `crystal cluster {kind}`, CLUSTERS[kind], ground, h / GIANT, { shadow = true })
		if i % 4 == 1 then
			local lamp = anchor(parent, ground * CFrame.new(0, h * 0.4, 0), nil, "Lamp")
			light(lamp, SPARKS[1 + i % #SPARKS], 2.5, 45)
		end
	end)
	places(40, 30, 8, 3, function(ground, i)
		local kind = 1 + i % #HeartShapes.sparks
		ShapeKit.stand(parent, `sparks {kind}`, HeartShapes.sparks[kind], ground, rand:NextNumber(0.5, 1.05), { colors = { SPARKS[1 + i % #SPARKS] } })
	end)

	local mark = CFrame.new(V(P.landmark.pos))
	ShapeKit.stand(parent, "crystal crown", crown, mark, 1, { shadow = true })
	for i = 1, 3 do
		light(anchor(parent, mark * CFrame.new(CROWN[i][1] * 1.6, 24, CROWN[i][2] * 1.6), nil, "Lamp"), TONES[CROWN[i][6]][3], 3, 60)
	end
end

return DecorCrystal

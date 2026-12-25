-- The hidden spots of a planet: cave, laboratory and deposit, with their chest and nodes.
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.Catalog)
local Parts = require(script.Parent.WorldParts)
local HeartShapes = require(script.Parent.HeartShapes)
local NodeBuilder = require(script.Parent.NodeBuilder)
local ShapeKit = require(script.Parent.ShapeKit)

local SpotBuilder = {}

local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local V, part, upCyl, light, anchor, tag = Parts.V, Parts.part, Parts.upCyl, Parts.light, Parts.anchor, Parts.tag
local folder = Parts.folder

local function sparks(parent, ground, i, scale, color)
	local kind = 1 + i % #HeartShapes.sparks
	ShapeKit.stand(parent, `sparks {kind}`, HeartShapes.sparks[kind], ground, scale, { colors = { color } })
end

-- Hidden spots are built in a local frame: x = right, z = away from the open front (-z is the mouth).
-- Walls and roofs are blocks; rock and crystals are melted shapes.
local function buildSpotCave(parent, base, theme)
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local rock, mat = theme.rock, theme.rockMat
	local dark = rock:Lerp(C(0, 0, 0), 0.15)
	-- roof slab and overhanging lip
	part(parent, L(0, 13.5, 3) * CFrame.Angles(0.05, 0, 0.03), Vector3.new(32, 5, 32), rock, mat)
	ShapeKit.stand(parent, `cave rock {mat.Name}`, HeartShapes.caveRock(mat), base, 1, { colors = { rock } })
	-- solid side walls behind that rock, back wall, and pillars that narrow the mouth
	for _, s in { -1, 1 } do
		part(parent, L(s * 13, 7, 3), Vector3.new(6, 14, 32), dark, mat)
		part(parent, L(s * 9.5, 6, -11), Vector3.new(5, 12, 5), dark, mat)
	end
	part(parent, L(0, 7, 18.5), Vector3.new(26, 14, 5), dark, mat)
	ShapeKit.stand(parent, "cave teeth", HeartShapes.hanging, L(0, 11.3, 4), 1, { colors = { rock:Lerp(C(255, 255, 255), 0.1) } })
	-- glowing crystals along the back and walls (clear of the nodes and the chest)
	local spots = { { -9, 8 }, { 9, 9 }, { -9, 14 }, { 9, 14 }, { -3, 15 } }
	for i, sp in spots do
		sparks(parent, L(sp[1], 0, sp[2]), i, 0.5 + i % 3 * 0.12, if i % 2 == 0 then theme.accent else theme.accent2)
		if i == 1 or i == 4 then
			light(anchor(parent, L(sp[1], 2, sp[2]), nil, "Lamp"), theme.accent2, 0.4, 26)
		end
	end
end

local function buildSpotLab(parent, base, theme)
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local conc, metal = theme.labConcrete, C(60, 64, 80)
	local F = 0.8 -- floor slab thickness; everything inside stands on top of it
	-- a closed ruin: floor, four walls with one doorway (at a = 4..10 in the front wall), roof
	part(parent, L(0, 0.4, 3), Vector3.new(26, F, 26), conc, M.Concrete)
	part(parent, L(-13, 6, 3), Vector3.new(1.5, 12, 26), conc, M.Concrete)
	part(parent, L(13, 6, 3), Vector3.new(1.5, 12, 26), conc, M.Concrete)
	part(parent, L(0, 6, 16), Vector3.new(26, 12, 1.5), conc, M.Concrete)
	part(parent, L(-4.5, 6, -10), Vector3.new(17, 12, 1.5), conc, M.Concrete)
	part(parent, L(11.5, 6, -10), Vector3.new(3, 12, 1.5), conc, M.Concrete)
	part(parent, L(7, 10.5, -10), Vector3.new(6, 3, 1.5), conc, M.Concrete)
	part(parent, L(0, 12.5, 3) * CFrame.Angles(0.02, 0, 0.03), Vector3.new(27, 1, 27), metal, M.Metal)
	-- broken bits on the roof and rubble outside
	part(parent, L(-6, 14, 8) * CFrame.Angles(0.3, 0.4, 0.2), Vector3.new(9, 1, 7), conc, M.Concrete, { collide = false })
	part(parent, L(15, 1, -8) * CFrame.Angles(0.2, 0.7, 0.3), Vector3.new(3, 1.6, 2.4), conc, M.Concrete)
	-- inside: broken pillars, a fallen one, tanks, console
	upCyl(parent, L(-11.3, F + 3, -2.2), 6, 2, conc, M.Concrete)
	upCyl(parent, L(11, F + 2.5, -7), 5, 2, conc, M.Concrete)
	part(parent, L(-7.5, F + 1.2, 8.9) * CFrame.Angles(0, 0.3, 0.04), Vector3.new(6, 2.4, 2.4), conc, M.Concrete, { shape = CYL })
	local cols = { C(90, 255, 200), C(255, 120, 230) }
	for i, x in { -9.5, 9.5 } do
		upCyl(parent, L(x, F + 4.5, 12.5), 9, 4.4, C(200, 230, 255), M.Glass, { t = 0.55 })
		local core = upCyl(parent, L(x, F + 4.2, 12.5), 7.4, 3, cols[i], M.Neon, { t = 0.25, deco = true })
		light(core, cols[i], 0.4, 24)
	end
	part(parent, L(0, F + 1.8, 14.6) * CFrame.Angles(-0.25, 0, 0), Vector3.new(9, 3.6, 2.6), metal, M.Metal)
	part(parent, L(0, F + 3.3, 14.1) * CFrame.Angles(-0.25, 0, 0), Vector3.new(7, 0.2, 1.8), theme.accent2, M.Neon, { deco = true })
	-- screening rocks outside the doorway so the entrance is hard to spot
	-- The rock straight in front of the doorway hides it; the way in is round the left of it.
	ShapeKit.stand(parent, `laboratory rock {theme.rockMat.Name}`, HeartShapes.labRock(theme.rockMat), base, 1, { shadow = true, colors = { theme.rock } })
end

-- What rings the deposit is drawn so high (HeartShapes.ring); its first colour, where it is not the planet's own
local RING_HIGH = 40
local RING_SKIN = { ribs = C(58, 64, 78), pods = C(74, 58, 72) }
local function buildSpotDeposit(parent, base, theme, rand)
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	-- ring of tall shapes, each leaning over the chest, gap toward the back (+Z, the rim side)
	local RING = 21
	local kind = if HeartShapes.ring[theme.deposit] then theme.deposit else "glass"
	for i = 0, 10 do
		local a = i / 11 * TAU
		local lx, lz = math.cos(a) * RING, math.sin(a) * RING
		if not (lz > 8 and math.abs(lx) < 9) then
			local turn, h = rand:NextNumber(-0.25, 0.25), rand:NextNumber(30, 46)
			local col = if i % 2 == 0 then theme.accent else theme.accent2
			local skin = if kind == "rock" then theme.rock else RING_SKIN[kind] or col
			ShapeKit.stand(parent, `ring {kind}`, HeartShapes.ring[kind], L(lx, 0, lz) * CFrame.Angles(0, turn - a, 0), h / RING_HIGH, { shadow = true, colors = { skin, col } })
		end
	end
	-- deposit heart: small crystals round the chest at the centre
	for i = 0, 4 do
		local a = i / 5 * TAU
		sparks(parent, L(math.cos(a) * 5.4, 0, math.sin(a) * 5.4), i, rand:NextNumber(0.6, 0.95), if i % 2 == 0 then theme.accent2 else theme.accent)
	end
	light(anchor(parent, L(5.4, 2, 0), nil, "Lamp"), theme.accent2, 0.4, 14)
	upCyl(parent, L(0, 0.05, 0), 0.1, 30, theme.depositFloor, M.Neon, { deco = true })
end

function SpotBuilder.build(parent, id, P, theme, rand)
	for spotId, spot in P.spots do
		local pos = V(spot.center)
		pos = Vector3.new(pos.X, P.groundY, pos.Z)
		local right = Vector3.new(spot.right.x, 0, spot.right.z)
		local base = CFrame.fromMatrix(pos, right, Vector3.yAxis)
		local grp = folder(parent, "Spot_" .. spotId)
		if spotId == "cave" then
			buildSpotCave(grp, base, theme)
		elseif spotId == "lab" then
			buildSpotLab(grp, base, theme)
		else
			buildSpotDeposit(grp, base, theme, rand)
		end
		local trig = part(grp, CFrame.new(pos + Vector3.new(0, 10, 0)), Vector3.new(38, 20, 38), C(255, 255, 255), M.SmoothPlastic, { t = 1, deco = true, name = "Trigger" })
		tag(trig, "HiddenSpot", { SpotId = id .. "_" .. spotId, PlanetId = id, SpotName = spot.name })
		NodeBuilder.chest(grp, id, spotId, spot.chest, theme, { x = pos.X + spot.look.x * 50, z = pos.Z + spot.look.z * 50 })
		-- extra nodes
		local mats = Catalog.planets[id].minerals
		local nrand = Random.new(spotId:len() * 31 + #id)
		for _, n in spot.nodes do
			NodeBuilder.node(grp, id, mats[n.tier], n.pos, nrand, true)
		end
	end
end

return SpotBuilder

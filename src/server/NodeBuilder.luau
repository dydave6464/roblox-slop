-- What can be mined and opened on a planet: ore nodes, energy crystals and chests.
local Shared = game:GetService("ReplicatedStorage").Shared
local PlanetLooks = require(Shared.PlanetLooks)
local Catalog = require(Shared.Catalog)
local Parts = require(script.Parent.WorldParts)
local HeartShapes = require(script.Parent.HeartShapes)
local MineralShapes = require(script.Parent.MineralShapes)
local ShapeKit = require(script.Parent.ShapeKit)

local NodeBuilder = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder
local part, addEllipsoidCollider, light, sparkles, prompt, atomic, tag = Parts.part, Parts.addEllipsoidCollider, Parts.light, Parts.sparkles, Parts.prompt, Parts.atomic, Parts.tag
local place, eachOf = Parts.place, Parts.eachOf

-- Vertical half extent of a part (shape aware) so it can rest on the ground.
local function halfHeight(cf, size, shape, class)
	if shape == CYL then
		local ay = math.abs(cf.RightVector.Y)
		return 0.5 * (ay * size.X + size.Y * math.sqrt(math.max(0, 1 - ay * ay)))
	elseif shape == BALL then
		local a = 0.5 * size.X * cf.RightVector.Y
		local b = 0.5 * size.Y * cf.UpVector.Y
		local d = 0.5 * size.Z * cf.LookVector.Y
		return math.sqrt(a * a + b * b + d * d)
	end
	return 0.5 * (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z)
end

-- A mineral without a look of its own still builds, as a plain grey rock (and says so).
local DEFAULT_LOOK = { class = "Part", shape = BALL, size = Vector3.new(5, 5, 5), tilt = 0.2, mat = M.Slate, color = C(140, 140, 150) }

local looks = {} -- mineral id -> its look with Roblox types
local function lookOf(mineralId)
	local data = PlanetLooks.minerals[mineralId]
	if not data then
		warn("World: no look for mineral " .. tostring(mineralId) .. "; using a plain rock")
		return DEFAULT_LOOK
	end
	if not looks[mineralId] then
		looks[mineralId] = {
			class = data.class,
			shape = data.shape and Enum.PartType[data.shape],
			size = Vector3.new(table.unpack(data.size)),
			tilt = data.tilt,
			mat = M[data.mat],
			color = C(table.unpack(data.color)),
			refl = data.refl,
			light = data.light and { C(table.unpack(data.light[1])), data.light[2], data.light[3] },
			sparkle = data.sparkle and C(table.unpack(data.sparkle)),
		}
	end
	return looks[mineralId]
end

-- The node is the part one clicks and mines by. It is seen and solid only until the MineralShapes stand under it, which
-- hide and come back with it.
local function makeNode(parent, planetId, mineralId, p, rand, hidden)
	local look = lookOf(mineralId)
	local gy = p.y -- the ground under it, a floor slab, or the lowest ground under it on a slope
	local yaw = rand:NextNumber(0, TAU)
	local tilt = rand:NextNumber(-look.tilt, look.tilt)
	local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt, 0, 0)
	if look.shape == CYL then
		rot = rot * CFrame.Angles(0, 0, PI / 2)
	end
	local hh = halfHeight(rot, look.size, look.shape, look.class)
	local node = Instance.new(look.class)
	node.Name = mineralId
	node.Anchored = true
	local stretched = look.shape == BALL and not (look.size.X == look.size.Y and look.size.Y == look.size.Z)
	if stretched then
		local m = Instance.new("SpecialMesh") -- ellipsoid; a stretched Ball part renders as a sphere
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = node
		node.CanCollide = false -- the colliders below follow the drawn shape instead
	elseif look.shape then
		node.Shape = look.shape
	end
	node.Size = look.size
	node.Material = look.mat
	node.Color = look.color
	node.Reflectance = look.refl or 0
	node.CFrame = CFrame.new(p.x, gy + hh - 0.25, p.z) * rot
	node.TopSurface = Enum.SurfaceType.Smooth
	node.BottomSurface = Enum.SurfaceType.Smooth
	if look.light then
		light(node, look.light[1], look.light[2], look.light[3])
	end
	if look.sparkle then
		sparkles(node, look.sparkle, 5, 3, 2, 0.35)
	end
	node.Parent = parent
	if stretched then
		addEllipsoidCollider(node, node.CFrame, look.size) -- children: Mining hides them with the node
	end
	-- hundreds of small shadows cost frames and nobody misses them: only the big, rare ones cast one, on every planet
	local casts = Catalog.minerals[mineralId].tier == "special"
	node.CastShadow = casts
	if MineralShapes.minerals[mineralId] then
		local variety, scale = MineralShapes.pick(mineralId, yaw)
		local ground = CFrame.new(p.x, gy, p.z) * CFrame.Angles(0, yaw, 0)
		MineralShapes.dress(node, mineralId, ground, variety, scale, casts)
	end
	tag(node, "OreNode", { MineralId = mineralId, PlanetId = planetId, Hidden = hidden == true })
	return node
end

-- As a mineral: a post one clicks, seen until its shape stands there.
local function makeEnergyNode(parent, planetId, p, rand)
	local size = Vector3.new(8.5, 3.2, 3.2)
	local yaw = rand:NextNumber(0, TAU)
	local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(rand:NextNumber(-0.12, 0.12), 0, PI / 2)
	local gy = p.y
	local hh = halfHeight(rot, size, CYL)
	local node = Instance.new("Part")
	node.Name = "EnergyNode"
	node.Shape = CYL
	node.Anchored = true
	node.Size = size
	node.Material = M.Neon
	node.Color = C(24, 70, 190) -- deep, or it burns out to white
	node.CFrame = CFrame.new(p.x, gy + hh - 0.2, p.z) * rot
	-- Static glow; a client effect can pulse it later.
	light(node, C(110, 165, 255), 0.5, 22) -- weaker than the special minerals
	sparkles(node, C(200, 230, 255), 6, 3, 2, 0.3)
	node.Parent = parent
	ShapeKit.dress(node, "energy crystal", HeartShapes.energy, CFrame.new(p.x, gy, p.z) * CFrame.Angles(0, yaw, 0), 1, { shadow = true })
	tag(node, "EnergyNode", { PlanetId = planetId })
	return node
end

local function makeChest(parent, planetId, spotId, p, theme, faceTo)
	local model = Instance.new("Model")
	model.Name = "Chest"
	local gy = p.y
	local base = CFrame.lookAt(Vector3.new(p.x, gy, p.z), Vector3.new(faceTo.x, gy, faceTo.z))
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local gold = C(190, 150, 60)
	local body = part(model, L(0, 1.1, 0), Vector3.new(4.4, 2.2, 3), C(70, 56, 40), M.Metal)
	local art = place(model, base, "chest")
	if art then
		-- the crate itself collides; the body only keeps the prompt and the light
		body.Transparency = 1
		body.CanCollide = false
		body.CanQuery = false
		body.CanTouch = false
		body.CastShadow = false
		eachOf(art, "BasePart", function(p)
			if p.Name == "Glow" then
				p.Color = theme.accent2
			end
		end)
	else
		part(model, L(0, 1.1, 0), Vector3.new(4.6, 0.5, 3.2), gold, M.Metal, { deco = true })
		part(model, L(0, 2.2, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(4.4, 3, 3), C(80, 62, 44), M.Metal, { shape = CYL, deco = true })
		part(model, L(0, 2.2, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(4.7, 3.15, 0.6), gold, M.Metal, { shape = CYL, deco = true })
		part(model, L(0, 1.9, -1.55), Vector3.new(0.9, 1.0, 0.3), theme.accent2, M.Neon, { deco = true })
	end
	light(body, theme.accent2, 0.3, 9)
	prompt(body, "Open", "Chest", 10)
	model.PrimaryPart = body
	atomic(model) -- chest
	model.Parent = parent
	tag(model, "Chest", { SpotId = planetId .. "_" .. spotId, PlanetId = planetId })
	return model
end

NodeBuilder.node = makeNode
NodeBuilder.energyNode = makeEnergyNode
NodeBuilder.chest = makeChest

return NodeBuilder

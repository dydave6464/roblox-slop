-- Builds the Star Heart on the arena's floor. What is hit is one invisible block, the node; what is seen is a model
-- under it: the artist's (StoreAssets.star_heart, as tools/import_models.py leaves it) or, until that is imported,
-- the one built here. Both have parts or models with these names, which StarHeartFx moves: Heart (the core), Piece1,
-- Piece2, Piece3 (break off one after the other), and the light in it: Crack, also Crack_Deep and Crack_Tip.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Layout = require(ReplicatedStorage.Shared.Layout)
local Parts = require(script.Parent.WorldParts)
local StarHeartRules = require(ReplicatedStorage.Shared.StarHeartRules)

local StarHeartBuilder = {}

local C, M = Color3.fromRGB, Enum.Material
local PINK, DEEP, WHITE, ROCK = C(255, 70, 190), C(205, 50, 200), C(255, 215, 245), C(76, 56, 110)
local GOLD, BLUE = C(255, 190, 90), C(110, 140, 240) -- the artist's: its light, its shell
local SINK = 1 -- studs that the crystal stands in the floor
local MODEL = "star_heart" -- its name in StoreAssets

-- at: its foot.
local function build(at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "StarHeart"
	local function shard(parent, name: string, cf: CFrame, height: number, width: number, color: Color3, material, fine: boolean?)
		Parts.shard(parent, cf, height, width, color, material, { name = name, deco = true, t = if material == M.Glass then 0.35 else 0 }, fine)
	end
	shard(model, "Heart", at, 41, 5, PINK, M.Neon, true)
	shard(model, "Heart", at * CFrame.Angles(0, 0.5, 0.05), 35, 8, DEEP, M.Glass, true)
	-- each piece: a large crystal that leans out, one that glows in it, and two small ones at its foot
	for i = 1, 3 do
		local piece = Instance.new("Model")
		piece.Name = "Piece" .. i
		local side = at * CFrame.Angles(0, i * math.pi * 2 / 3, 0) * CFrame.new(0, 0, 2.4)
		local lean = side * CFrame.Angles(0.24 + i * 0.03, 0, 0)
		shard(piece, "Shard", lean, 33 - i * 3.5, 6, DEEP, M.Glass, true)
		shard(piece, "Glow", lean, 30 - i * 3.5, 2.8, PINK, M.Neon)
		shard(piece, "Shard", side * CFrame.new(2.4, 0, 0.6) * CFrame.Angles(0.5, 0, -0.4), 15, 3.2, PINK, M.Glass)
		shard(piece, "Shard", side * CFrame.new(-2.4, 0, 0.4) * CFrame.Angles(0.45, 0, 0.5), 12, 2.8, DEEP, M.Glass)
		piece.Parent = model
	end
	-- three lines of lightning up the core, between the pieces
	for i = 0, 2 do
		local turn = at * CFrame.Angles(0, (i + 0.5) * math.pi * 2 / 3, 0)
		local x, y = 0, 3
		for k = 1, 7 do
			local nx, ny = if k % 2 == 1 then 1.4 else -1.2, y + 3.4
			local from, to = (turn * CFrame.new(x, y, 4.5)).Position, (turn * CFrame.new(nx, ny, 4.5)).Position
			Parts.part(model, CFrame.lookAt((from + to) / 2, to), Vector3.new(0.45, 0.45, (to - from).Magnitude + 0.2), WHITE, M.Neon, { name = "Crack", deco = true, t = 1 })
			x, y = nx, ny
		end
	end
	return model
end

-- Rocks that it has pushed up around its foot; they stay until it goes.
local function rubble(parent, base: CFrame)
	for i = 0, 9 do
		local turn = base * CFrame.Angles(0, i * math.pi / 5 + 0.2, 0)
		local wide = 2.4 + (i * 3) % 4 * 0.6
		Parts.part(parent, turn * CFrame.new(0, 0.3, 7.2 + i % 3) * CFrame.Angles(0.5, i, 0.3), Vector3.new(wide, wide * 0.7, wide), ROCK, M.Slate, { deco = true, name = "Rubble" })
	end
end

-- The artist's model, its foot in the floor and its front (-Z) to where people arrive; nil when it is not imported.
-- The importer hangs its parts on an invisible Root by Motor6Ds. Those go: parts that hang together cannot be moved
-- one by one.
local function imported(node, floor: CFrame): Model?
	local assets = ServerStorage:FindFirstChild("StoreAssets")
	local stored = assets and assets:FindFirstChild(MODEL)
	if not stored then
		return nil
	end
	local model = stored:Clone()
	model.Name = "StarHeart"
	local root = model:FindFirstChild("Root")
	local parts, low, sum = {}, math.huge, Vector3.zero
	for _, d in model:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		elseif d:IsA("BasePart") and d ~= root then
			local cf, half = d.CFrame, d.Size / 2
			low = math.min(low, cf.Position.Y - math.abs(cf.RightVector.Y) * half.X - math.abs(cf.UpVector.Y) * half.Y - math.abs(cf.LookVector.Y) * half.Z)
			sum += cf.Position
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return nil
	end
	-- it leans to one side, so its middle is where its Root stands, not the middle of its parts
	local middle = if root then root.CFrame.Position else sum / #parts
	local foot = CFrame.new(middle.X, low, middle.Z)
	if root then
		root:Destroy()
	end
	local pad = Layout.starArena.pad
	local to = CFrame.lookAt(floor.Position, Vector3.new(pad.x, floor.Position.Y, pad.z)) * CFrame.new(0, -SINK, 0)
	for _, part in parts do
		part.CFrame = to * foot:ToObjectSpace(part.CFrame)
	end
	model.Parent = node
	return model
end

-- Answers the node, not yet in the world. Its attributes are set by StarHeart.
function StarHeartBuilder.build(): BasePart
	local center, size = Layout.starArena.center, StarHeartRules.SIZE
	local floor = CFrame.new(center.x, Layout.starArena.floorY, center.z)
	local node = Instance.new("Part")
	node.Name = "StarHeart"
	node.Anchored = true
	node.Size = Vector3.new(size.x, size.y, size.z)
	node.CFrame = floor * CFrame.new(0, size.y / 2, 0)
	node.Transparency = 1
	node.CastShadow = false
	node.CanTouch = false
	node.Material = M.Neon

	local own = imported(node, floor)
	local model = own or build(floor * CFrame.new(0, -SINK, 0))
	model.Parent = node
	node.Color = if own then BLUE else PINK -- of the chips that fly off (MiningController)
	Parts.eachOf(model, "BasePart", function(part)
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false -- the node is what is hit
	end)
	Parts.atomic(model) -- StarHeartFx needs all of it at once
	if not own then
		rubble(node, floor) -- the artist's has roots of its own
	end
	Parts.light(Parts.anchor(node, floor * CFrame.new(0, 12, 0), nil, "Glow"), if own then GOLD else PINK, 0.4, 60)
	return node
end

return StarHeartBuilder

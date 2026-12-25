#!/usr/bin/env python3
"""Import the approved Creator Store models into the place of a Studio window, cleaned.

Every model in Assets.models (src/shared/Assets.luau) is loaded in Edit mode with game:GetObjects
and stays outside the DataModel until it is clean: only the classes in ALLOWED survive (so no
script, remote, spawn, prompt, sound, gui, humanoid, mover or constraint can enter the place) and
tags and attributes are removed. Nothing from a model is ever run or required. The result is
anchored, recoloured, scaled, pivoted, named and stored in
  ServerStorage.StoreAssets                    world pieces, cloned by World
  ReplicatedStorage.StoreAssets.Pickaxes.<id>  held tools, cloned by Mining and the shop UI
It also makes the MaterialService variant "StorePlate" (plot pedestals) from Assets.textures.
Running it again replaces, by name, only what it has made anew. A model that fails keeps its
earlier copy (or, with none, the game builds its own version of that thing). Everything else in
both StoreAssets folders, such as the models of tools/import_models.py, is never touched.

Usage: STUDIO_FILE=<name>.rbxl python3 -I tools/import_assets.py
The window is said by STUDIO_FILE=<name>.rbxl, or STUDIO_MAIN=1 for the owner's place (tools/studio.py);
without either nothing happens. The first line of the output names it.
"""
import os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import Studio, say_window  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "src", "shared", "Assets.luau")


def model_ids(source):
    """{name: asset id} from the Assets.models table."""
    block = re.search(r"Assets\.models = \{(.*?)\n\}", source, re.S)
    if not block:
        raise SystemExit("Assets.models not found in " + ASSETS)
    return {name: int(i) for name, i in re.findall(r"^\s*(\w+) = (\d+),", block.group(1), re.M)}


LUA = r'''
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local IDS = { __IDS__ }
local PLATE_IMAGE = "__PLATE__"
local C = Color3.fromRGB
local M = Enum.Material

-- Exact class names that may enter the place. Anything else is removed and reported.
local ALLOWED = {}
for _, class in {
	"Model", "Folder", "Part", "WedgePart", "CornerWedgePart", "TrussPart", "MeshPart", "UnionOperation",
	"SpecialMesh", "BlockMesh", "CylinderMesh", "SurfaceAppearance", "Decal", "Texture", "Attachment",
	"PointLight", "SpotLight", "SurfaceLight", "ParticleEmitter", "Weld", "WeldConstraint",
} do
	ALLOWED[class] = true
end

local report = {}
local function log(text)
	table.insert(report, text)
end

local function partsOf(inst)
	local list = {}
	if inst:IsA("BasePart") then
		table.insert(list, inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function bounds(list)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in list do
		local cf, s = p.CFrame, p.Size
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local e = Vector3.new(
			math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
			math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
			math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z) / 2
		lo, hi = lo:Min(cf.Position - e), hi:Max(cf.Position + e)
	end
	return lo, hi
end

-- Loads a model into an unparented holder and strips it.
local function load(name)
	local id = IDS[name]
	local objects = game:GetObjects("rbxassetid://" .. id)
	local holder = Instance.new("Model")
	holder.Name = name
	for _, o in objects do
		o.Parent = holder
	end
	local removed = {}
	for _, d in holder:GetDescendants() do
		if d.Parent and not ALLOWED[d.ClassName] then
			removed[d.ClassName] = (removed[d.ClassName] or 0) + 1
			d:Destroy()
		end
	end
	for _, d in holder:GetDescendants() do
		assert(ALLOWED[d.ClassName] and not d:IsA("LuaSourceContainer"), "unclean: " .. d.ClassName)
		for _, tag in CollectionService:GetTags(d) do
			CollectionService:RemoveTag(d, tag)
		end
		for key in d:GetAttributes() do
			d:SetAttribute(key, nil)
		end
		if d:IsA("Model") then
			d.PrimaryPart = nil
		elseif d:IsA("Light") then
			d.Shadows = false
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.Locked = true
			if d:IsA("MeshPart") or d:IsA("UnionOperation") then
				pcall(function()
					d.RenderFidelity = Enum.RenderFidelity.Automatic
				end)
			end
		end
	end
	local gone = {}
	for class, n in removed do
		table.insert(gone, n .. " " .. class)
	end
	table.sort(gone)
	log(name .. " (" .. id .. "): removed " .. (if #gone > 0 then table.concat(gone, ", ") else "nothing"))
	return holder
end

-- A new model holding `list` (instances moved out of a loaded model).
local function model(name, list)
	local m = Instance.new("Model")
	m.Name = name
	for _, inst in list do
		inst.Parent = m
	end
	return m
end

-- The point `frame` of the loaded model becomes the stored pivot (at the origin), scaled about it.
local function finish(m, frame, scale)
	m.WorldPivot = frame
	m:PivotTo(CFrame.new())
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	return m
end

local function bottom(m)
	local lo, hi = bounds(partsOf(m))
	return CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
end

-- An invisible solid block or upright cylinder, in the stored (pivot) frame.
local function collider(m, cf, size, shape)
	local p = Instance.new("Part")
	p.Name = "Collider"
	p.Anchored = true
	if shape == "cylinder" then
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(size.Y, size.X, size.X)
		p.CFrame = cf * CFrame.Angles(0, 0, math.pi / 2)
	else
		p.Size = size
		p.CFrame = cf
	end
	p.Transparency = 1
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = m
	return p
end

-- The art itself collides: the camera ignores invisible colliders and would end up inside it.
-- fidelity applies to meshes and unions; a failure here is loud (the item is not replaced).
local function solid(part, fidelity)
	part.CanCollide = true
	part.CanQuery = true
	if fidelity and (part:IsA("MeshPart") or part:IsA("UnionOperation")) then
		part.CollisionFidelity = fidelity
	end
end

local function solidAll(m, fidelity)
	for _, p in partsOf(m) do
		if p.Transparency < 0.5 then
			solid(p, fidelity)
		end
	end
end

local function paint(part, color, material)
	part.Color = color
	if material then
		part.Material = material
	end
	if part:IsA("UnionOperation") then
		part.UsePartColor = true
	end
end

local function rgb(part)
	local c = part.Color
	return math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)
end

-- reassigned per step to staging folders (see the end)
local world = Instance.new("Folder")
world.Name = "StoreAssets"
local pickaxes = Instance.new("Folder")
pickaxes.Name = "Pickaxes"

local function group(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = world
	return f
end

local BUILD = {}

-- A block of the gate's ring shows the two faces along the ring's axis (X) and its outer one; the
-- other three face the disc or the next block.
local function ringTextures(border, block)
	for _, t in border:GetChildren() do
		if t:IsA("Texture") and (t.Face == Enum.NormalId.Right or t.Face == Enum.NormalId.Left or t.Face == Enum.NormalId.Top) then
			t:Clone().Parent = block
		end
	end
end

-- Gate: a ring you can fly through. Pivot on the floor under the portal disc, which faces +Z.
function BUILD.gate()
	local m = load("gate")
	local root = m:GetChildren()[1]
	local disc = assert(root:FindFirstChild("Portal"), "no portal disc")
	local base = assert(root:FindFirstChild("Base"), "no base")
	local border = assert(root:FindFirstChild("PortalBorder"), "no border")
	disc.Name = "Disc"
	-- the stone slab behind the disc closes the opening
	assert(root:FindFirstChild("PortalColumn"), "no column"):Destroy()
	-- the disc's pictures show from behind too
	for _, t in disc:GetChildren() do
		if t:IsA("Texture") and t.Face == Enum.NormalId.Right then
			local back = t:Clone()
			back.Face = Enum.NormalId.Left
			back.Parent = disc
		end
	end
	local at, baseLo = disc.Position, bounds({ base })
	finish(m, CFrame.new(at.X, baseLo.Y, at.Z), 1.2)
	-- the floor is a full-width slab at the back with a round dais in front of it
	local lo, hi = bounds({ base })
	collider(m, CFrame.new((lo.X + hi.X) / 2, (lo.Y + hi.Y) / 2, (lo.Z + 4.4) / 2), Vector3.new(hi.X - lo.X, hi.Y - lo.Y, 4.4 - lo.Z))
	collider(m, CFrame.new((lo.X + hi.X) / 2, lo.Y + 0.75, 3), Vector3.new(19.5, 1.5, 19.5), "cylinder")
	for _, rodName in { "ElectricRod_L", "ElectricRod_R" } do
		local rod = assert(root:FindFirstChild(rodName), "no " .. rodName)
		solidAll(rod, Enum.CollisionFidelity.Hull)
	end
	-- the store's border is one solid stone disc, a back plate across the opening that no
	-- collision setting opens, so a ring of blocks with the same colour and pictures replaces it
	local segments = 20
	local thick, outer = border.Size.X, border.Size.Y / 2
	local inner = disc.Size.Y / 2 - 0.1
	for i = 1, segments do
		local p = Instance.new("Part")
		p.Name = "Border"
		p.Size = Vector3.new(
			thick - (i % 2) * 0.03, -- neighbours overlap: their faces must not share a plane
			outer - inner,
			2 * outer * math.tan(math.pi / segments)
		)
		p.CFrame = border.CFrame * CFrame.Angles(i / segments * 2 * math.pi, 0, 0) * CFrame.new(0, (outer + inner) / 2, 0)
		p.Color, p.Material = border.Color, border.Material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, true, true, false
		ringTextures(border, p)
		p.Parent = border.Parent
	end
	border:Destroy()
	-- the thin outer ring's collision follows its shape, so it does not fill the opening either
	solid(root:FindFirstChild("Ring"), Enum.CollisionFidelity.PreciseConvexDecomposition)
	m.Parent = world
	-- the coming soon gates use a lighter copy (scripts in the game cannot set RenderFidelity)
	local far = m:Clone()
	far.Name = "gate_soon"
	for _, p in partsOf(far) do
		if p:IsA("TriangleMeshPart") then
			p.RenderFidelity = Enum.RenderFidelity.Performance
		end
	end
	far.Parent = world
end

function BUILD.lab_machine()
	local m = load("lab_machine")
	local lo, hi = bounds(partsOf(m))
	local scale = 7.6 / math.max(hi.X - lo.X, hi.Z - lo.Z)
	for _, d in m:GetDescendants() do
		if d:IsA("Weld") then
			d:Destroy() -- anchored: the joints are only clutter
		end
	end
	finish(m, bottom(m), scale)
	solidAll(m, Enum.CollisionFidelity.Box)
	m.Parent = world
end

-- Single props from the dark asset pack; their front is -Z.
function BUILD.station_props()
	local m = load("station_props")
	local pack = m:GetChildren()[1]
	local folder = group("props")
	local models = pack:GetChildren()
	table.sort(models, function(a, b)
		return a.Name < b.Name
	end)
	local wanted = {
		["01"] = { "crate", 0.65 }, ["02"] = { "cell", 0.7 }, ["03"] = { "terminal", 0.7 },
		["04"] = { "reactor", 0.55 }, ["06"] = { "supply", 0.65 }, ["07"] = { "panel", 0.78 },
		["08"] = { "robot", 0.8 },
	}
	for _, piece in models do
		local want = wanted[string.sub(piece.Name, 1, 2)]
		if want then
			local one = model(want[1], piece:GetChildren())
			finish(one, bottom(one), want[2])
			if want[1] ~= "panel" then
				solidAll(one, Enum.CollisionFidelity.Hull)
			end
			one.Parent = folder
		end
	end
	for _, want in wanted do
		assert(folder:FindFirstChild(want[1]), "prop missing from the pack: " .. want[1])
	end
end

-- A barrel and a crate from the larger kit.
function BUILD.station_kit()
	local m = load("station_kit")
	local pack = m:GetChildren()[1]
	local folder = group("kit")
	local seen = {}
	for _, piece in pack:GetChildren() do
		seen[piece.Name] = (seen[piece.Name] or 0) + 1
		local name = if piece.Name == "Barrel" and seen.Barrel == 1
			then "barrel"
			elseif piece.Name == "Box" and seen.Box == 2 then "crate"
			else nil
		if name then
			local one = model(name, piece:GetChildren())
			for _, p in partsOf(one) do
				local r, g, b = rgb(p)
				-- the pack is pale grey: darken it to the station's metals
				if r == 163 and g == 162 then
					paint(p, C(84, 92, 118), M.Metal)
				elseif r == 99 and g == 95 then
					paint(p, C(48, 54, 74), M.Metal)
				end
			end
			finish(one, bottom(one), if name == "crate" then 0.6 else 0.7)
			solidAll(one, Enum.CollisionFidelity.Hull)
			one.Parent = folder
		end
	end
	for _, name in { "barrel", "crate" } do
		assert(folder:FindFirstChild(name), "kit piece missing: " .. name)
	end
end

-- Lamp post: pivot at the foot of the post, the head reaching toward -X. The ribbed shaft of the
-- store model is most of its 4,000 triangles, and about 22 stand on the deck: the pieces on the
-- post's axis become plain cylinders with three collars, the arm and head stay.
function BUILD.lamp()
	local m = load("lamp")
	local dark = C(58, 64, 86)
	local foot, footY, head = nil, math.huge, nil
	for _, p in partsOf(m) do
		if p.Material == M.Neon then
			head = p
		else
			paint(p, dark)
			if p:IsA("MeshPart") and p.Position.Y < footY then
				foot, footY = p, p.Position.Y
			end
		end
	end
	assert(foot and head, "lamp foot or head not found")
	local axis = foot.Position
	local holder = foot.Parent
	local function cylinder(name, centre, height, diameter, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(height, diameter, diameter)
		p.CFrame = CFrame.new(centre) * CFrame.Angles(0, 0, math.pi / 2)
		p.Color = color
		p.Material = material or M.Metal
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = holder
		return p
	end
	local shaftLo, shaftHi = math.huge, -math.huge
	for _, p in partsOf(m) do
		local off = p.Position - axis
		if p ~= head and math.abs(off.X) < 0.4 and math.abs(off.Z) < 0.4 then
			local lo, hi = bounds({ p })
			cylinder("Post", (lo + hi) / 2, hi.Y - lo.Y, math.min(hi.X - lo.X, hi.Z - lo.Z), dark)
			shaftLo, shaftHi = math.min(shaftLo, lo.Y), math.max(shaftHi, hi.Y)
			p:Destroy()
		end
	end
	for i = 1, 3 do
		local y = shaftLo + (shaftHi - shaftLo) * (0.2 + 0.13 * i)
		cylinder("Collar", Vector3.new(axis.X, y, axis.Z), 0.25, 2.3, C(36, 40, 56))
	end
	-- the glowing head hangs under the lamp's disc, where it can be seen (the store model's own
	-- glow is buried inside that disc)
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Shape = Enum.PartType.Ball
	glow.Size = Vector3.one * 2.4
	glow.CFrame = CFrame.new(head.Position - Vector3.new(0, 0.5, 0))
	glow.Color = C(190, 230, 255)
	glow.Material = M.Neon
	glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch = true, false, false, false
	glow.Parent = holder
	for _, d in head:GetChildren() do
		if d:IsA("Light") then
			d.Parent = glow
		end
	end
	head:Destroy()
	for _, p in partsOf(m) do
		p.CastShadow = false
		if p:IsA("MeshPart") or p:IsA("UnionOperation") then
			p.RenderFidelity = Enum.RenderFidelity.Performance
		end
	end
	local lo = bounds(partsOf(m))
	finish(m, CFrame.new(axis.X, lo.Y, axis.Z), 0.5)
	m.Parent = world
end

-- Trading centrepiece: the hologram, with our crystal planet in place of Earth.
function BUILD.trading()
	local m = load("trading")
	local globe, plate
	for _, p in partsOf(m) do
		if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then
			plate = p
		end
		if p:IsA("MeshPart") then
			globe = p
		elseif p.Material == M.Neon then
			paint(p, C(90, 230, 170))
		else
			paint(p, C(56, 62, 84))
		end
	end
	assert(globe, "no globe")
	-- a plain ball looks the same as the untextured globe mesh, at a fraction of its triangles
	local ball = Instance.new("Part")
	ball.Name = "Planet"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * globe.Size.X
	ball.CFrame = globe.CFrame
	paint(ball, C(104, 92, 156), M.Slate)
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
	ball.Parent = globe.Parent
	globe:Destroy()
	globe = ball
	local radius = globe.Size.X / 2
	local rand = Random.new(7)
	local cols = { C(140, 100, 255), C(70, 225, 255), C(235, 90, 255) }
	for i = 1, 14 do
		-- spread over the sphere (golden angle), pointing outward
		local y = 1 - (i - 0.5) / 7
		local a = i * 2.39996
		local r = math.sqrt(1 - y * y)
		local dir = Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
		local h = rand:NextNumber(0.5, 1.1)
		local shard = Instance.new("Part")
		shard.Name = "Shard"
		shard.Size = Vector3.new(0.3, h, 0.3)
		shard.CFrame = CFrame.lookAt(globe.Position + dir * (radius + h / 2 - 0.15), globe.Position + dir * 10)
			* CFrame.Angles(-math.pi / 2, 0, 0)
		shard.Color = cols[1 + i % 3]
		shard.Material = M.Neon
		shard.Anchored, shard.CanCollide, shard.CanQuery, shard.CanTouch = true, false, false, false
		shard.CastShadow = false
		shard.Parent = m
	end
	-- the glowing ball dips below the plate: stand the plate on the deck, not the ball
	assert(plate, "no plate")
	local plateLo = bounds({ plate })
	finish(m, CFrame.new(plate.Position.X, plateLo.Y, plate.Position.Z), 1.3)
	m.Parent = world
end

-- Meditation centrepiece: a flattened rune disc. Pivot on its top face, so it can be laid into
-- the deck and nothing sinks into it (it has no collision).
function BUILD.meditation()
	local m = load("meditation")
	local stone, star
	for _, p in partsOf(m) do
		if p.Name == "Stone" then
			stone = p
		elseif p.Name == "Star" then
			star = p
		end
	end
	assert(stone and star, "no stone or star")
	paint(stone, C(52, 46, 78), M.Slate)
	paint(star, C(170, 120, 255), M.Neon)
	-- a flat piece: its detail costs thousands of triangles and shows nothing
	for _, p in { stone, star } do
		if p:IsA("MeshPart") or p:IsA("UnionOperation") then
			p.RenderFidelity = Enum.RenderFidelity.Performance
		end
	end
	local thin = 0.45
	local y = stone.Position.Y
	stone.Size = Vector3.new(stone.Size.X, thin, stone.Size.Z)
	star.CFrame = star.CFrame + Vector3.new(0, y + thin / 2 + 0.01 - star.Position.Y, 0)
	finish(m, CFrame.new(stone.Position.X, star.Position.Y, stone.Position.Z))
	m.Parent = world
end

-- Plot pedestal: the one mesh (the pack's inner neon drum is hidden inside it), so 144 stay cheap.
function BUILD.pedestal()
	local m = load("pedestal")
	local mesh
	for _, p in partsOf(m) do
		if p:IsA("MeshPart") then
			mesh = p
		end
	end
	assert(mesh, "no mesh")
	mesh.Name = "pedestal"
	mesh.Parent = nil
	mesh.Size = Vector3.new(6.4, 2, 6.4)
	mesh.CFrame = CFrame.new()
	mesh.CastShadow = false
	mesh.RenderFidelity = Enum.RenderFidelity.Performance -- up to 144 copies, half hidden under the glow disc
	mesh.Parent = world
end

-- Chest: the sci-fi crate, long side along X, glow parts named Glow.
function BUILD.chest()
	local m = load("chest")
	local longest
	for _, p in partsOf(m) do
		if not longest or p.Size.X > longest.Size.X then
			longest = p
		end
	end
	local right = longest.CFrame.RightVector
	local lo, hi = bounds({ longest })
	local centre = (lo + hi) / 2
	-- turn the crate square to the axes before measuring it
	m.WorldPivot = CFrame.new(centre) * CFrame.Angles(0, math.atan2(-right.Z, right.X), 0)
	m:PivotTo(CFrame.new(centre))
	for _, p in partsOf(m) do
		if p.Material == M.Neon then
			p.Name = "Glow"
			paint(p, C(70, 225, 255))
		end
	end
	-- dark metal with gold trim, so it reads as treasure and not as cargo
	for _, p in partsOf(m) do
		local r = rgb(p)
		if r == 202 then
			paint(p, C(190, 150, 60))
		elseif r == 159 or r == 91 then
			paint(p, C(84, 92, 118))
		end
	end
	finish(m, bottom(m), 0.55)
	solidAll(m, Enum.CollisionFidelity.Hull)
	m.Parent = world
end

function BUILD.boss_device()
	local m = load("boss_device")
	finish(m, bottom(m), 1.35)
	solidAll(m, Enum.CollisionFidelity.Hull)
	m.Parent = world
end

---------------------------------------------------------------- pickaxes
local GRIP = 0.36 -- the fist is this far up the tool

-- A held tool: an invisible Handle at the fist, everything welded to it, haft up (+Y), head along Z.
local function tool(id, parts, axis, yaw, scale, glow)
	local m = model(id, parts)
	local lo, hi = bounds(partsOf(m))
	local grip = CFrame.new(axis.X, lo.Y + (hi.Y - lo.Y) * GRIP, axis.Z) * CFrame.Angles(0, yaw, 0)
	finish(m, grip, scale)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, 0.6, 0.3)
	handle.Transparency = 1
	handle.CFrame = CFrame.new()
	handle.Parent = m
	local top, topY = nil, -math.huge
	for _, d in m:GetDescendants() do
		if d:IsA("Weld") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	for _, p in partsOf(m) do
		p.Anchored = false
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		if p ~= handle then
			local weld = Instance.new("Weld")
			weld.Part0 = handle
			weld.Part1 = p
			weld.C0 = handle.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
			if p.Position.Y > topY then
				top, topY = p, p.Position.Y
			end
		end
	end
	if glow then
		local light = Instance.new("PointLight")
		light.Color = glow
		light.Range = 8
		light.Brightness = 0.8 -- WorldLight.MAX
		light.Parent = top
	end
	m.PrimaryPart = handle
	m.Parent = pickaxes
end

-- The set of four: copper, grey, plasma and gold, told apart by where they stand.
function BUILD.pickaxe_set()
	local m = load("pickaxe_set")
	local clusters = {}
	for _, p in partsOf(m) do
		local found
		for _, c in clusters do
			if math.abs(c.x - p.Position.X) < 0.6 then
				found = c
			end
		end
		if not found then
			found = { x = p.Position.X, parts = {}, colors = {} }
			table.insert(clusters, found)
		end
		table.insert(found.parts, p)
		found.colors[table.concat({ rgb(p) }, ",")] = true
	end
	assert(#clusters == 4, "expected four pickaxes, found " .. #clusters)
	local function pick(color)
		for _, c in clusters do
			if c.colors[color] then
				return c
			end
		end
		return nil
	end
	local copper, plasma, gold = pick("165,55,0"), pick("0,255,255"), pick("165,102,0")
	local grey
	for _, c in clusters do
		if c ~= copper and c ~= plasma and c ~= gold then
			grey = c
		end
	end
	assert(copper and plasma and gold and grey, "pickaxe colours not recognised")
	local function axisOf(c)
		for _, p in c.parts do
			if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
				return p.Position -- the pommel
			end
		end
		error("no pommel")
	end
	local function copies(c)
		local list = {}
		for _, p in c.parts do
			table.insert(list, p:Clone())
		end
		return list
	end
	-- rough materials (grass, sand, cobbles) do not belong on a tool
	for _, c in clusters do
		for _, p in c.parts do
			if p.Material ~= M.Neon then
				p.Material = M.Metal
			end
		end
	end

	local iron = copies(grey)
	local steel = copies(grey)
	for _, p in steel do
		local r = rgb(p)
		if p.Size.Y >= 2 or r == 117 then
			paint(p, C(44, 56, 92), M.Metal) -- dark haft
		else
			paint(p, C(100, 160, 225), M.Metal) -- blue steel head
		end
	end
	for _, p in copies(copper) do
		p:Destroy()
	end
	for _, p in copper.parts do
		local r, g = rgb(p)
		if r == 165 and g == 55 then
			paint(p, C(255, 104, 24), M.Neon) -- the drill's molten head
		elseif r == 45 then
			paint(p, C(46, 40, 46))
		end
	end
	tool("iron", iron, axisOf(grey), 0, 0.42)
	tool("steel", steel, axisOf(grey), 0, 0.42)
	tool("plasma", plasma.parts, axisOf(plasma), 0, 0.42)
	tool("magma_drill", copper.parts, axisOf(copper), 0, 0.42, C(255, 120, 40))
	-- the later planets' tools: the gold one with its light parts in the planet's colour
	local function recoloured(color)
		local list = copies(gold)
		for _, p in list do
			if math.max(rgb(p)) >= 120 then
				paint(p, color, M.Neon)
			end
		end
		return list
	end
	tool("frost_cutter", recoloured(C(150, 215, 255)), axisOf(gold), 0, 0.42, C(150, 215, 255))
	tool("acid_drill", recoloured(C(120, 255, 90)), axisOf(gold), 0, 0.42, C(120, 255, 90))
	tool("nova_hammer", recoloured(C(255, 240, 190)), axisOf(gold), 0, 0.42, C(255, 240, 190))
	tool("star_forge", gold.parts, axisOf(gold), 0, 0.42, C(255, 215, 100))
end

-- The starter: one textured mesh whose head lies along X.
function BUILD.pickaxe_rusty()
	local m = load("pickaxe_rusty")
	local parts = partsOf(m)
	tool("rusty", parts, parts[1].Position, math.pi / 2, 1.15)
end

-- What each step stores, where that is not one thing under its own name (for the report).
local OUTPUTS = {
	gate = { "gate", "gate_soon" },
	station_props = { "props" },
	station_kit = { "kit" },
	pickaxe_set = { "iron", "steel", "plasma", "magma_drill", "star_forge", "frost_cutter", "acid_drill", "nova_hammer" },
	pickaxe_rusty = { "rusty" },
}

local function assertClean(root)
	for _, d in root:GetDescendants() do
		assert(d:IsA("Folder") or ALLOWED[d.ClassName], "not allowed in the place: " .. d.ClassName)
	end
end

-- Non-colliding meshes need no detailed collision, and small pieces no shadow.
local function cheapen(root)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			if not d.CanCollide and (d:IsA("MeshPart") or d:IsA("UnionOperation")) then
				pcall(function()
					d.CollisionFidelity = Enum.CollisionFidelity.Box
				end)
			end
			if math.max(d.Size.X, d.Size.Y, d.Size.Z) < 3 then
				d.CastShadow = false
			end
		end
	end
end

-- Moves what was made anew into the folder in the place, over earlier copies of the same names.
-- Everything else there stays as it is.
local function takeOver(fresh, target)
	for _, c in fresh:GetChildren() do
		local old = target:FindFirstChild(c.Name)
		while old do
			old:Destroy()
			old = target:FindFirstChild(c.Name)
		end
	end
	for _, c in fresh:GetChildren() do
		c.Parent = target
	end
end

local function existing(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

local worldFolder = existing(ServerStorage, "StoreAssets")
local shared = existing(ReplicatedStorage, "StoreAssets")
local toolFolder = existing(shared, "Pickaxes")
local newWorld, newPickaxes = world, pickaxes

local failed = {}
local names = {}
for name in IDS do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	-- each step builds into its own folders, which are only taken over when it is complete and clean
	world, pickaxes = Instance.new("Folder"), Instance.new("Folder")
	local ok, err = pcall(function()
		assert(BUILD[name], "no import step for this model")
		BUILD[name]()
		assertClean(world)
		assertClean(pickaxes)
	end)
	if ok then
		cheapen(world)
		cheapen(pickaxes)
		for _, c in world:GetChildren() do
			c.Parent = newWorld
		end
		for _, c in pickaxes:GetChildren() do
			c.Parent = newPickaxes
		end
	else
		table.insert(failed, name)
		log("FAILED " .. name .. ": " .. tostring(err))
		local from = if string.sub(name, 1, 8) == "pickaxe_" then toolFolder else worldFolder
		for _, output in OUTPUTS[name] or { name } do
			if from:FindFirstChild(output) then
				log("  kept the earlier " .. output)
			end
		end
	end
end

takeOver(newWorld, worldFolder)
takeOver(newPickaxes, toolFolder)

-- the pedestals' metal plate; without it they keep their plain look
local plated, why = pcall(function()
	local image = PLATE_IMAGE
	local status
	-- on an object: a bare id fails for a picture that this Studio has not loaded before
	local probe = Instance.new("Decal")
	probe.Texture = image
	game:GetService("ContentProvider"):PreloadAsync({ probe }, function(_id, s)
		status = s
	end)
	assert(status == Enum.AssetFetchStatus.Success, "the image did not load: " .. tostring(status))
	local variant = Instance.new("MaterialVariant")
	variant.Name = "StorePlate"
	variant.BaseMaterial = Enum.Material.Metal
	variant.ColorMap = image
	variant.StudsPerTile = 6
	local materials = game:GetService("MaterialService")
	local old = materials:FindFirstChild(variant.Name)
	if old then
		old:Destroy()
	end
	variant.Parent = materials
end)
if not plated then
	table.insert(failed, "metal_plate")
	log("FAILED metal_plate: " .. tostring(why))
end

for _, root in { worldFolder, shared } do
	local parts = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	log(root:GetFullName() .. ": " .. parts .. " parts, " .. #root:GetDescendants() .. " instances")
end
log(if #failed == 0 then "OK" else "INCOMPLETE: " .. table.concat(failed, ", "))
return table.concat(report, "\n")
'''


def plate_image(source):
    """The image id of Assets.textures.metal_plate."""
    found = re.search(r'metal_plate = "(rbxassetid://\d+)"', source)
    if not found:
        raise SystemExit("Assets.textures.metal_plate not found in " + ASSETS)
    return found.group(1)


def main():
    say_window()
    with open(ASSETS, encoding="utf-8") as f:
        source = f.read()
    ids = model_ids(source)
    code = LUA.replace("__IDS__", " ".join("%s = %d," % kv for kv in sorted(ids.items())))
    code = code.replace("__PLATE__", plate_image(source))
    s = Studio()
    try:
        r = s.call("execute_luau", {"code": code, "datamodel_type": "Edit"}, timeout=600)
    finally:
        s.close()
    text = "\n".join(c.get("text", "") for c in r.get("content", []) if c.get("type") == "text")
    print(text)
    return 1 if r.get("isError") or not text.rstrip().endswith("OK") else 0


if __name__ == "__main__":
    sys.exit(main())

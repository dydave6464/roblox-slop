-- Builds the Charging Station on every land. Safe to run again: it replaces only what it made.
-- Needs the two uploaded models in Workspace as "charging-base" and "charging-dock".
-- COLORS and PIECES are filled in by the runner from the .glb files and pieces.json.
local COLORS, PIECES = --[[COLORS]], --[[PIECES]]
local TOP = 1.2 -- top of the land floor
local UP = Vector3.yAxis
local missing = {}

local function makeTemplate(name)
	local src = assert(workspace:FindFirstChild(name), name .. " is not in Workspace")
	local out, ref = Instance.new("Model"), nil
	for _, d in src:GetDescendants() do
		if d:IsA("MeshPart") then
			local p = d:Clone()
			p:ClearAllChildren()
			local c = COLORS[d.Name]
			if c then
				p.Color = Color3.fromRGB(c[1], c[2], c[3])
				p.Material = c[4] == 1 and Enum.Material.Neon or Enum.Material.SmoothPlastic
			else
				table.insert(missing, d.Name)
			end
			p.Name = string.match(d.Name, "_(%w+)$") or d.Name
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
			p.Parent = out
			ref = ref or p
		end
	end
	-- Work in the model's own axes, then put the pivot where the design has its origin.
	local rot = ref.CFrame.Rotation
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in out:GetChildren() do
		local c = rot:PointToObjectSpace(p.Position)
		lo, hi = lo:Min(c - p.Size / 2), hi:Max(c + p.Size / 2)
	end
	local want = PIECES[name]
	assert(math.abs((hi - lo).X - want.size.X) < 0.1 and math.abs((hi - lo).Z - want.size.Z) < 0.1, name .. " has size " .. tostring(hi - lo))
	out.WorldPivot = rot * CFrame.new((lo + hi) / 2 - want.center)
	return out
end

local base, dock = makeTemplate("charging-base"), makeTemplate("charging-dock")

local function collider(parent, name, shape, size, cf)
	local p = Instance.new("Part")
	p.Name, p.Shape, p.Size, p.CFrame = name, shape, size, cf
	p.Anchored, p.Transparency, p.CastShadow = true, 1, false
	p.Parent = parent
end

for _, land in workspace.Lands:GetChildren() do
	for _, n in { "Station", "Docks", "Colliders" } do
		local old = land:FindFirstChild(n)
		if old then old:Destroy() end
	end
	local floor = land.Floor
	floor.Color, floor.Material = Color3.fromHex("39424f"), Enum.Material.SmoothPlastic
	local center = Vector3.new(floor.Position.X, TOP, floor.Position.Z)
	local toWalkway = Vector3.new(center.X < 0 and 1 or -1, 0, 0)
	local frame = CFrame.lookAt(center, center + toWalkway)

	local station = base:Clone()
	station.Name = "Station"
	station:PivotTo(frame)
	station.Parent = land

	local solid = Instance.new("Folder")
	solid.Name = "Colliders"
	solid.Parent = land
	for _, w in land:GetChildren() do
		if string.sub(w.Name, 1, 4) == "Wall" then w.Transparency, w.CastShadow = 1, false end
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))
	for _, s in { -1, 1 } do
		collider(solid, "Battery", Enum.PartType.Cylinder, Vector3.new(25, 10, 10), frame * CFrame.new(s * 20, 12.5, 54) * upright)
		collider(solid, "GatePost", Enum.PartType.Block, Vector3.new(3, 20, 3), frame * CFrame.new(s * 28, 10, -57))
	end

	local docks = Instance.new("Folder")
	docks.Name = "Docks"
	docks.Parent = land
	for _, slot in land.Slots:GetChildren() do
		slot.Transparency, slot.CanCollide, slot.CastShadow = 1, false, false
		local id = slot:GetAttribute("SlotId")
		local at = Vector3.new(slot.Position.X, TOP, slot.Position.Z)
		-- Side docks face the middle of the land, the back dock faces the walkway.
		local face = id == 5 and toWalkway or Vector3.new(0, 0, math.sign(center.Z - at.Z))
		local d = dock:Clone()
		d.Name = "Dock" .. id
		d:SetAttribute("SlotId", id)
		d:PivotTo(CFrame.lookAt(at, at + face))
		d.Parent = docks
		collider(solid, "DockFloor" .. id, Enum.PartType.Cylinder, Vector3.new(1.2, 23, 23), CFrame.new(at + UP * 0.6) * upright)
	end
end

workspace["charging-base"]:Destroy()
workspace["charging-dock"]:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build Charging Stations")
return "built, parts without a colour: " .. (#missing == 0 and "none" or table.concat(missing, ", "))

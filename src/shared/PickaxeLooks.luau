-- The looks of a pickaxe: some have the model of another one, each has colours of its own (Catalog.pickaxes: model,
-- color, rim, bands, shine). Pure Luau: a model is anything with GetDescendants. The server dresses the one in the hand, the
-- client the shop's; PickaxeFx puts the light about the one in the hand.
local Catalog = require("./Catalog")

local PickaxeLooks = {}

local BRIGHT = 120 / 255 -- the parts that take the colour, as in tools/import_assets.py (`recoloured`); the haft is darker
local HEAD = 0.82 -- from the pommel to the highest piece of the blade: what lies above is blade, below are the bands
local AXIS = 0.4 -- studs from the haft: the bands are round it, the ends of the blade are not

local RIM = 1.45 -- how far the rim stands out above and below the panels of the blade
local SHELL_CLEAR = 0.72 -- how transparent the glow round the blade is
-- Spikes of the last step of each planet: { along the blade, up, degrees from upright, long, broad, thick?, in the colour of
-- the bands? } from the middle of the head, in studs; each is there on both sides.
local SPIKES: { [string]: { any } } = {
	lava_forge = { { 0.2, 0.1, 12, 0.75, 0.28 }, { 0.6, 0.08, 30, 0.6, 0.26 }, { 1, 0.02, 48, 0.5, 0.22 } },
	aurora_cutter = { { 0, 0.1, 0, 1, 0.2 }, { 0.3, 0.1, 18, 0.8, 0.18 }, { 0.65, 0.06, 32, 0.6, 0.16 }, { 1.3, -0.25, 125, 0.45, 0.2 } },
	mutant_drill = { { 0.35, 0.1, -25, 0.6, 0.24 }, { 0.8, 0.06, -5, 0.6, 0.24 }, { 1.15, -0.08, 45, 0.45, 0.2 }, { 0.75, -0.2, 160, 0.5, 0.2 } },
	supernova_hammer = {
		{ 0, 0, 0, 1.5, 0.3, 0.1, true }, { 0, 0, 30, 1, 0.22, 0.1, true }, { 0, 0, 58, 1.35, 0.26, 0.1, true },
		{ 0.5, 0.1, 20, 0.6, 0.24 }, { 0.95, 0.04, 40, 0.6, 0.24 }, { 1.3, -0.25, 120, 0.7, 0.26 },
	},
}

export type Shine = { halo: number, rate: number, size: number, blade: number, shell: number, trail: number }

-- halo: studs across; rate: particles a second, 0: none; size: of one, in studs; blade: how large it is, 1 as the model
-- has it; shell: of the glow round the blade, times the blade, 0: none; trail: studs from the middle of the head to the
-- outer edge of the ribbon in a swing, 0: none
PickaxeLooks.SHINE = {
	[0] = { halo = 0, rate = 0, size = 0, blade = 1, shell = 0, trail = 0 },
	{ halo = 3.2, rate = 0, size = 0, blade = 1.05, shell = 1.15, trail = 0 },
	{ halo = 3.6, rate = 3, size = 0.28, blade = 1.1, shell = 1.15, trail = 0.4 },
	{ halo = 4, rate = 6, size = 0.32, blade = 1.15, shell = 1.2, trail = 0.5 },
	{ halo = 5, rate = 14, size = 0.45, blade = 1.3, shell = 1.25, trail = 0.75 }, -- the last step of a planet
} :: { [number]: Shine }

-- The id under which its model lies in StoreAssets.Pickaxes.
function PickaxeLooks.model(id: string): string
	local def = Catalog.pickaxes[id]
	return def and def.model or id
end

function PickaxeLooks.shine(id: string): Shine
	local def = Catalog.pickaxes[id]
	return PickaxeLooks.SHINE[def and def.shine or 0]
end

-- As bright as it goes, for what is not Neon: a light, a particle.
local function full(color: { number }): { number }
	local most = math.max(color[1], color[2], color[3], 1)
	return { color[1] * 255 / most, color[2] * 255 / most, color[3] * 255 / most }
end

-- The two colours of the light about it: of the blade and of its rim. nil: it has none.
function PickaxeLooks.lights(id: string): ({ number }?, { number }?)
	local def = Catalog.pickaxes[id]
	local blade = def and (def.light or def.color)
	if not blade then
		return nil, nil
	end
	return full(blade), full(def.rim or blade)
end

-- The pieces of the head of a tool whose haft lies along the Y of its Handle, and their middle, seen from the Handle.
-- among: only those parts count.
function PickaxeLooks.head(model, among: ((any) -> boolean)?): ({ any }, any)
	local handle = model:FindFirstChild("Handle")
	local pieces, middle = {}, nil
	if not handle then
		return pieces, middle
	end
	local all, low, high = {}, math.huge, -math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Shell" and d.Name ~= "Spike" then
			local at = handle.CFrame:PointToObjectSpace(d.CFrame.Position)
			low = math.min(low, at.Y)
			if d ~= handle and (not among or among(d)) then
				high = math.max(high, at.Y)
				table.insert(all, { part = d, at = at })
			end
		end
	end
	for _, one in all do
		if one.at.Y - low >= HEAD * (high - low) or math.sqrt(one.at.X ^ 2 + one.at.Z ^ 2) > AXIS then
			table.insert(pieces, one.part)
			middle = if middle then middle + one.at else one.at
		end
	end
	return pieces, middle and middle / #pieces
end

local function isBright(part): boolean
	return math.max(part.Color.R, part.Color.G, part.Color.B) >= BRIGHT
end

local function fix(handle, part, offset)
	part.CFrame = handle.CFrame * offset
	local weld = part:FindFirstChildOfClass("Weld")
	if weld then
		weld.C0 = offset
	end
end

-- Gives a copy of that model the pickaxe's own colours and, with each step of a planet, a larger and wilder blade.
-- types: { CFrame, Vector3, rgb = Color3.fromRGB, neon = Enum.Material.Neon } of Roblox.
function PickaxeLooks.dress(model, id: string, types: any)
	local def = Catalog.pickaxes[id]
	if not def or not def.color then
		return model
	end
	local CFrame, Vector3, rgb, neon = types.CFrame, types.Vector3, types.rgb, types.neon
	local handle = model:FindFirstChild("Handle")
	local pieces, middle = PickaxeLooks.head(model, isBright)
	local blade, rim, bands = rgb(table.unpack(def.color)), rgb(table.unpack(def.rim)), rgb(table.unpack(def.bands))
	local light = rgb(table.unpack(PickaxeLooks.lights(id) :: { number }))
	local shine = PickaxeLooks.shine(id)
	local wedge = nil
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			d.Color = light
		elseif d:IsA("BasePart") and isBright(d) then
			d.Color, d.Material = if table.find(pieces, d) then blade else bands, neon
		end
	end
	if not handle or not middle then
		return model
	end
	local by = shine.blade
	middle = Vector3.new(0, middle.Y, 0)
	local shell = {}
	for _, part in pieces do
		local offset = handle.CFrame:ToObjectSpace(part.CFrame)
		local at, inner = offset.Position - middle, math.abs(offset.X) > 0.02
		local wide = if inner then 1 else RIM -- the rim comes out from under the panels on both sides
		local turn = offset.Rotation
		-- the pieces are turned by whole quarters: what is up in the model is one of a piece's own axes
		local up = turn:VectorToObjectSpace(Vector3.yAxis)
		local grow = Vector3.one + Vector3.new(math.abs(up.X), math.abs(up.Y), math.abs(up.Z)) * (wide - 1)
		if part:IsA("WedgePart") and not inner then
			wedge = wedge or part
		end
		part.Size = part.Size * grow * by
		fix(handle, part, CFrame.new(middle + Vector3.new(at.X, at.Y * wide, at.Z) * by) * turn)
		if not inner then
			part.Color = rim
			if part:IsA("WedgePart") or part.Size.Magnitude > by then -- not the small ones on the end of the haft
				table.insert(shell, part)
			end
		end
	end
	-- a piece like the wedge of the blade, at that place in the head
	local function add(name: string, from, size, offset, color, clear: number)
		local part = from:Clone()
		for _, child in part:GetChildren() do
			if not child:IsA("Weld") then
				child:Destroy()
			end
		end
		part.Name, part.Size, part.Color, part.Transparency = name, size, color, clear
		part.CastShadow = false
		part.Parent = model
		fix(handle, part, offset)
	end
	if shine.shell > 0 then
		for _, part in shell do
			local offset = handle.CFrame:ToObjectSpace(part.CFrame)
			local thin = offset.Rotation:VectorToObjectSpace(Vector3.xAxis)
			-- under the panels, which keep their own colour
			local grow = Vector3.one * shine.shell - Vector3.new(math.abs(thin.X), math.abs(thin.Y), math.abs(thin.Z)) * (shine.shell - 0.98)
			add("Shell", part, part.Size * grow, CFrame.new(middle + (offset.Position - middle) * Vector3.new(1, 1.15, 1.05)) * offset.Rotation, rim, SHELL_CLEAR)
		end
	end
	for _, spike in wedge and SPIKES[id] or {} do
		for _, side in { 1, -1 } do
			local angle, long, broad = math.rad(spike[3]) * side, spike[4] * by, spike[5] * by
			-- the wedge's point is at its -Z: turned up, then to the side
			local base = CFrame.new(middle + Vector3.new(0, spike[2], spike[1] * side) * by) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, long / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0)
			for _, flip in { 0, math.pi } do
				add("Spike", wedge, Vector3.new((spike[6] or 0.16) * by, broad / 2, long), base * CFrame.Angles(0, 0, flip) * CFrame.new(0, broad / 4, 0), if spike[7] then bands else rim, 0)
			end
			if spike[1] == 0 and spike[3] == 0 then
				break -- in the middle: one
			end
		end
	end
	return model
end

return PickaxeLooks

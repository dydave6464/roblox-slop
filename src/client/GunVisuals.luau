-- Builds the six guns that wings turn into, and moves their pieces: wings to gun (form), gun to wings
-- (unform), one gun to the next (change), the kick of a shot (recoil).
--
-- Geometry: the PrimaryPart "Grip" is an invisible part in the middle of the right hand, -Z is the way
-- to the muzzle, +Y up. On it are the attachments "Muzzle", "LeftGrip" and "Cell". A second invisible
-- part, the hub, is welded to it and takes the recoil; every piece is welded to the hub and moves only by
-- the C0 of its weld. Pieces are named "Piece_<name>", so none is mistaken for the Grip or the Muzzle.
--
-- The flash and the ring are not part of the model: they come from a small pool of parts in the world.
-- One step serves everything that moves, and it is connected only while something does.
local AssetService = game:GetService("AssetService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WingLooks = require(script.Parent.WingLooks)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local GunModels = require(Shared:WaitForChild("GunModels"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))
local WorldLight = require(Shared:WaitForChild("WorldLight"))

local GunVisuals = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local SIZE_BY_RARITY = { common = 0.92, rare = 1, legendary = 1.06, mythical = 1.12, exclusive = 1.06 }
local GUNMETAL = Color3.fromRGB(58, 62, 74)
local GLASS = 0.35 -- transparency
local TURN = CFrame.Angles(0, math.rad(Assets.gunTurn), 0) -- from a mesh's axes to the gun's

type Piece = {
	part: BasePart,
	weld: Weld,
	home: CFrame, -- in the hub's axes
	size: Vector3, -- in the part's own axes
	color: Color3,
	material: Enum.Material,
	clear: number, -- transparency when it is all there
	spin: boolean,
	shown: boolean,
	glowing: boolean,
	scale: number,
}
-- fromAir, toAir: an end that is a place beside the body, not in the gun; it does not swing with the hand
type Flight = { from: CFrame, to: CFrame, fromAir: CFrame?, toAir: CFrame?, start: number, stop: number, side: number, scale: number, jumps: boolean }
type Motion = {
	closing: boolean, -- the pieces come together
	fade: boolean, -- ReducedMotion: nothing flies
	time: number, -- below 0 while it waits
	seconds: number,
	away: { CFrame }?, -- where the feathers are, from the body; nil: around the barrel
	body: BasePart?, -- the torso of whoever holds the gun, or the grip; nil: `away` is still in the world
	flights: { [Piece]: Flight }?, -- made on the first step, when the gun is where it belongs
	share: number, -- how much could be seen at the start of a fade
	fresh: boolean, -- it did not interrupt another motion
	done: (() -> ())?,
}
type Burst = { time: number, own: boolean, bars: { BasePart }, ring: { BasePart }, light: PointLight? }
type Entry = {
	model: Model,
	grip: BasePart,
	hub: BasePart,
	hubWeld: Weld,
	pieces: { Piece }, -- those near the hand first
	barrel: CFrame, -- a point on the middle line of the barrel
	spinAt: CFrame?,
	cell: Attachment,
	edge: Color3,
	effects: { Instance },
	share: number, -- 1: all there, less only in a fade
	motion: Motion?,
	burst: Burst?,
	kick: number,
	firing: number, -- seconds the barrels are still driven
	turning: number, -- radians a second
	angle: number,
}

local registry: { [Model]: Entry } = {}
local endBurst: (Entry) -> ()

-- Where the hub is in the world. Its own CFrame is only right after the next step of the physics.
local function hubAt(entry: Entry): CFrame
	return entry.grip.CFrame * entry.hubWeld.C0
end

-- Touch, or a saved graphics level of 1 to 3 (0 is automatic), as WingVisuals decides it.
local function isLight(): boolean
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return TrailRules.isLight(UserInputService.TouchEnabled, if ok and type(level) == "number" then level else 0)
end

---------------------------------------------------------------- meshes
-- Each mesh is loaded once and cloned from then on. Until it is there, and if it never comes, a plain
-- part stands in for it.
local RETRY = 30 -- seconds after a failure; pieces that wait get their mesh then
local MORE_TRIES = 3 -- after a failure, for a mesh that no gun in the world waits for; a picture may
local loaded: { [string]: MeshPart } = {}
local waiting: { [string]: { { model: Model, piece: Piece } } } = {} -- there while a mesh loads, or waits for the next try
local warned: { [string]: boolean } = {}
local arrivals: { (string) -> () } = {}

-- Calls f(gunId) once all meshes of a gun are here: a still picture made before that can be made again.
function GunVisuals.onArrived(f: (string) -> ())
	table.insert(arrivals, f)
end

-- The mesh `id` has just come: which guns are complete with it?
local function tellArrived(id: string)
	for gunId, meshes in Assets.guns do
		local has, whole = false, true
		for _, own in meshes do
			has = has or own == id
			whole = whole and loaded[own] ~= nil
		end
		if has and whole then
			for _, f in arrivals do
				task.spawn(f, gunId)
			end
		end
	end
end

-- The size of a piece in the axes of its mesh.
local function meshSize(size: Vector3): Vector3
	return if Assets.gunTurn % 180 == 0 then size else Vector3.new(size.Z, size.Y, size.X)
end

local function meshPiece(model: Model, name: string, mesh: MeshPart, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): BasePart
	return WingLooks.dress(mesh:Clone(), model, name, meshSize(size), cf * TURN, color, material)
end

-- The mesh in the place of the part that stood in, in whatever state that is just now.
local function putMesh(model: Model, piece: Piece, mesh: MeshPart)
	local old = piece.part
	local part = meshPiece(model, old.Name, mesh, piece.size, old.CFrame, old.Color, old.Material)
	part.Transparency = old.Transparency
	piece.part, piece.size = part, meshSize(piece.size)
	part.Size = piece.size * piece.scale
	piece.weld.C1 = TURN:Inverse()
	piece.weld.Part1 = part
	piece.weld.Parent = part
	old:Destroy()
end

-- failed: how often this mesh has failed since somebody asked for it.
local function load(id: string, failed: number)
	task.spawn(function()
		local ok, mesh = pcall(function()
			return (AssetService :: any):CreateMeshPartAsync((Content :: any).fromUri(id), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Automatic,
			})
		end)
		local list = waiting[id]
		if ok then
			waiting[id] = nil
			loaded[id] = mesh
			for _, item in list do
				if registry[item.model] then -- else it is gone by now
					putMesh(item.model, item.piece, mesh)
				end
			end
			tellArrived(id)
			return
		end
		if #list > 0 and not warned[id] then
			warned[id] = true
			warn(`Gun mesh {id} did not load: {mesh}`)
		end
		task.delay(RETRY, function()
			for i = #list, 1, -1 do
				if not registry[list[i].model] then
					table.remove(list, i)
				end
			end
			if #list > 0 or failed < MORE_TRIES then
				load(id, failed + 1)
			else
				waiting[id] = nil -- whoever needs it next asks again
			end
		end)
	end)
end

local function fetch(id: string, model: Model, piece: Piece)
	if waiting[id] then
		table.insert(waiting[id], { model = model, piece = piece })
	else
		waiting[id] = { { model = model, piece = piece } }
		load(id, 0)
	end
end

-- Loads the meshes of these guns ahead, so that the first one does not start as plain parts. Returns at once.
function GunVisuals.preload(gunIds: { string })
	for _, gunId in gunIds do
		for _, id in Assets.guns[gunId] or {} do
			if not loaded[id] and not waiting[id] then
				waiting[id] = {}
				load(id, 0)
			end
		end
	end
end

---------------------------------------------------------------- building
local function attachment(parent: Instance, name: string, at: { number }, scale: number): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = Vector3.new(at[1], at[2], at[3]) * scale
	a.Parent = parent
	return a
end

local function hiddenPart(model: Model, name: string): BasePart
	local p = WingLooks.part(model, "Part", name, Vector3.new(0.2, 0.2, 0.2), CFrame.new(), GUNMETAL, Enum.Material.SmoothPlastic)
	p.Transparency = 1
	return p
end

-- The light of the mutation as the wings have it, much smaller.
local MUTATIONS = {
	shiny = {
		light = { Color = Color3.fromRGB(255, 215, 120), Brightness = 0.4, Range = 5 },
		particles = { Texture = SPARKLE, Rate = 5, Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(0, 0.6), Size = NumberSequence.new(0.3, 0),
			LightEmission = 1, Color = ColorSequence.new(Color3.fromRGB(255, 205, 90)) },
	},
	charged = {
		light = { Color = Color3.fromRGB(90, 160, 255), Brightness = 0.4, Range = 5 },
		particles = { Texture = SPARKLE, Rate = 14, Lifetime = NumberRange.new(0.12, 0.28), Speed = NumberRange.new(2, 4), Size = NumberSequence.new(0.4, 0),
			Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NumberSequence.new(1.6), LightEmission = 0.7,
			Color = ColorSequence.new(Color3.fromRGB(110, 185, 255), Color3.fromRGB(45, 90, 255)) },
	},
	celestial = { -- the splinters that circle the wings
		particles = { Texture = SPARKLE, Rate = 8, Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(0.8, 1.6), Size = NumberSequence.new(0.35, 0),
			Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NumberSequence.new(2), LightEmission = 0.6,
			Color = ColorSequence.new(Color3.fromRGB(215, 150, 50)) },
	},
	corrupted = {
		light = { Color = Color3.fromRGB(170, 60, 255), Brightness = 0.7, Range = 5 },
		particles = { Texture = SMOKE, Rate = 7, Lifetime = NumberRange.new(0.6, 1.1), Speed = NumberRange.new(0.4, 1), Size = NumberSequence.new(0.3, 0.7),
			LightEmission = 0, Color = ColorSequence.new(Color3.fromRGB(25, 10, 35)), Transparency = NumberSequence.new(0.4, 1) },
	},
}

local function addMutation(entry: Entry, mutation: string?)
	local look = MUTATIONS[mutation or "normal"]
	if not look then
		return
	end
	local light = isLight()
	local function add(class: string, props: { [string]: any })
		local effect = Instance.new(class) :: any
		for key, value in props do
			effect[key] = value
		end
		effect.Parent = entry.cell
		table.insert(entry.effects, effect)
		return effect
	end
	local emitter = add("ParticleEmitter", { Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180) })
	for key, value in look.particles do
		emitter[key] = value
	end
	if light then
		emitter.Rate /= 2
	elseif look.light then
		add("PointLight", look.light)
	end
end

local function updateEffects(entry: Entry)
	local whole = entry.motion == nil
	for _, effect in entry.effects :: { any } do
		effect.Enabled = whole and (effect.ClassName == "PointLight" or not GuiService.ReducedMotionEnabled)
	end
end

-- The gun of these wings, complete and not parented. It is not welded to a character: whoever holds it
-- welds its PrimaryPart. The stars change nothing.
function GunVisuals.build(wingType: string, mutation: string?, _stars: number?): Model
	local gunId = GunRules.gunOf(wingType)
	local gun = GunModels[gunId]
	local meshes = Assets.guns[gunId] or {}
	local def = Catalog.wings[wingType]
	local scale = SIZE_BY_RARITY[if def then def.rarity else "common"] or 1
	local c1, c2, edge = WingLooks.colors(wingType, mutation)
	local smooth, neon = Enum.Material.SmoothPlastic, Enum.Material.Neon
	local slots = {
		body = { c1, smooth, 0 },
		second = { c2, smooth, 0 },
		metal = { GUNMETAL, Enum.Material.Metal, 0 },
		light = { edge, neon, 0 },
		glass = { edge, Enum.Material.Glass, GLASS },
	}

	local model = Instance.new("Model")
	model.Name = "Gun"
	local grip = hiddenPart(model, "Grip")
	model.PrimaryPart = grip
	local hub = hiddenPart(model, "Hub")
	attachment(grip, "Muzzle", gun.points.Muzzle, scale)
	attachment(grip, "LeftGrip", gun.points.LeftGrip, scale)

	local entry: Entry = {
		model = model, grip = grip, hub = hub, hubWeld = WingLooks.weld(grip, hub), pieces = {},
		barrel = CFrame.new(0, gun.points.Muzzle[2] * scale, 0),
		spinAt = if gun.points.Spin then CFrame.new(Vector3.new(table.unpack(gun.points.Spin)) * scale) else nil,
		cell = attachment(grip, "Cell", gun.points.Cell, scale),
		edge = edge, effects = {}, share = 1, kick = 0, firing = 0, turning = 0, angle = 0,
	}
	registry[model] = entry
	model.Destroying:Connect(function()
		endBurst(entry)
		registry[model] = nil
	end)

	for _, data in gun.pieces do
		local color, material, clear = table.unpack(slots[data.slot])
		local home = CFrame.new(Vector3.new(table.unpack(data.centre)) * scale)
		local size = Vector3.new(table.unpack(data.size)) * scale
		local id = meshes[data.name]
		local mesh = id and loaded[id]
		local name = "Piece_" .. data.name
		local part = if mesh
			then meshPiece(model, name, mesh, size, home, color, material)
			else WingLooks.part(model, "Part", name, size, home, color, material)
		part.Transparency = clear
		local weld = Instance.new("Weld")
		weld.Part0 = hub
		weld.Part1 = part
		weld.C0 = home
		weld.C1 = if mesh then TURN:Inverse() else CFrame.identity
		weld.Parent = part
		local piece: Piece = {
			part = part, weld = weld, home = home, size = if mesh then meshSize(size) else size, color = color, material = material,
			clear = clear, spin = data.spin == true, shown = true, glowing = false, scale = 1,
		}
		table.insert(entry.pieces, piece)
		if id and not mesh then
			fetch(id, model, piece)
		end
	end
	-- the grip comes into the hand first, the muzzle and the butt last
	table.sort(entry.pieces, function(a, b)
		return a.home.Position.Magnitude < b.home.Position.Magnitude
	end)
	addMutation(entry, mutation)
	updateEffects(entry)
	return model
end

---------------------------------------------------------------- pieces in motion
local function setShown(piece: Piece, share: number)
	piece.shown = share > 0
	piece.part.Transparency = 1 - (1 - piece.clear) * share
end

-- glowing: it flies as light in the edge colour of the wing, instead of its own look
local function setGlowing(entry: Entry, piece: Piece, on: boolean)
	if piece.glowing ~= on then
		piece.glowing = on
		piece.part.Color = if on then entry.edge else piece.color
		piece.part.Material = if on then Enum.Material.Neon else piece.material
	end
end

local function setScale(piece: Piece, scale: number)
	if piece.scale ~= scale then
		piece.scale = scale
		piece.part.Size = piece.size * scale
	end
end

local function homeOf(entry: Entry, piece: Piece): CFrame
	if piece.spin and entry.spinAt then
		return entry.spinAt * CFrame.Angles(0, 0, entry.angle) * entry.spinAt:Inverse() * piece.home
	end
	return piece.home
end

-- Every piece in its place and with its own look.
local function settle(entry: Entry, share: number)
	entry.share = share
	for _, piece in entry.pieces do
		piece.weld.C0 = homeOf(entry, piece)
		setGlowing(entry, piece, false)
		setScale(piece, 1)
		setShown(piece, share)
	end
end

---------------------------------------------------------------- flash and ring
local BURST = 0.32 -- seconds
local RING_FROM, RING_TO = 0.5, 2.3 -- radius
local BARS = { -- along the barrel, up, across; and how long
	{ turn = CFrame.identity, length = 3.6 },
	{ turn = CFrame.Angles(math.pi / 2, 0, 0), length = 2 },
	{ turn = CFrame.Angles(0, math.pi / 2, 0), length = 2 },
}
-- A whole fight forms its guns at the same moment. The parts are anchored, in the world, and used again.
local MOST = 60 -- parts at once; the shots (GunFx) have their own
local MOST_WITH_RING = 45 -- above this the guns of others flash without a ring

local folder: Folder? = nil
local freeParts: { BasePart } = {}
local freeLights: { PointLight } = {}
local used = 0
local bursting: { Entry } = {} -- the oldest first

local function takePart(color: Color3): BasePart
	used += 1
	local part = table.remove(freeParts)
	if not part then
		if not folder then
			local made = Instance.new("Folder")
			made.Name = "GunBursts"
			made.Parent = workspace
			folder = made
		end
		part = WingLooks.part(folder :: Folder, "Part", "Splinter", Vector3.new(0.05, 0.05, 0.05), CFrame.new(), color, Enum.Material.Neon)
		part.Anchored = true
	end
	part.Color = color
	part.Transparency = 1 -- until the first step gives it its shape
	return part
end

endBurst = function(entry: Entry)
	local burst = entry.burst
	if not burst then
		return
	end
	entry.burst = nil
	table.remove(bursting, table.find(bursting, entry))
	for _, list in { burst.bars, burst.ring } do
		for _, part in list do
			part.Transparency = 1
			used -= 1
			table.insert(freeParts, part)
		end
	end
	if burst.light then
		burst.light.Enabled = false
		table.insert(freeLights, burst.light)
	end
end

-- Ends the oldest flash of somebody else; answers whether there was one.
local function endOther(): boolean
	for _, entry in bursting do
		if entry.burst and not entry.burst.own then
			endBurst(entry)
			return true
		end
	end
	return false
end

-- Thin bars that cross at the energy cell and a ring around the barrel, both gone in a moment. The own
-- gun always has them; others have what is left.
local function startBurst(entry: Entry)
	endBurst(entry)
	local holder = entry.model.Parent
	if not holder then
		return -- only looked at
	end
	local light = isLight()
	local own = Players.LocalPlayer ~= nil and holder == Players.LocalPlayer.Character
	local segments = if light then 8 else 12
	local whole = #BARS + segments
	while own and used + whole > MOST and endOther() do
	end
	if used + whole > (if own then MOST else MOST_WITH_RING) then
		segments = 0
	end
	if used + #BARS + segments > MOST then
		return
	end
	local burst: Burst = { time = 0, own = own, bars = {}, ring = {} }
	for i = 1, #BARS do
		burst.bars[i] = takePart(entry.edge)
	end
	for i = 1, segments do
		burst.ring[i] = takePart(entry.edge)
	end
	if not light then
		local glow = table.remove(freeLights) or Instance.new("PointLight")
		glow.Color = entry.edge
		glow.Range = 9
		glow.Brightness = 0
		glow.Enabled = true
		glow.Parent = burst.bars[1]
		burst.light = glow
	end
	entry.burst = burst
	table.insert(bursting, entry)
end

local function stepBurst(entry: Entry, burst: Burst, dt: number)
	burst.time += dt
	local t = burst.time / BURST
	if t >= 1 then
		endBurst(entry)
		return
	end
	local hub = hubAt(entry)
	local out = 1 - (1 - t) ^ 3
	local flash = math.min(t * 1.7, 1) -- shorter than the ring
	for i, part in burst.bars do
		local thick = 0.1 * (1 - flash) + 0.02
		part.Transparency = 0.2 + 0.8 * flash
		part.Size = Vector3.new(thick, thick, BARS[i].length * (0.3 + 0.7 * out))
		part.CFrame = hub * CFrame.new(entry.cell.Position) * BARS[i].turn
	end
	local radius = RING_FROM + (RING_TO - RING_FROM) * out
	local count = #burst.ring
	for i, part in burst.ring do
		part.Transparency = 0.15 + 0.85 * t
		part.Size = Vector3.new(2 * math.pi * radius / count * 1.04, 0.09 * (1 - t) + 0.02, 0.05)
		part.CFrame = hub * entry.barrel * CFrame.Angles(0, 0, i / count * 2 * math.pi) * CFrame.new(0, radius, 0)
	end
	if burst.light then
		burst.light.Brightness = WorldLight.MAX * (1 - t)
	end
end

---------------------------------------------------------------- form, unform, change
local FADE = 0.2 -- seconds, under ReducedMotion
local FAR = 40 -- studs; feathers further off belong to another place (a teleport in between)
local SMALL = 0.35 -- size of a piece as it leaves the feather
local FAN = 1 -- studs the pieces spring away from the barrel
local OVERSHOOT = 1.1 -- about 4 % of the way

-- 0 to 1, a little too far just before the end
local function overshoot(t: number): number
	local u = t - 1
	return 1 + (OVERSHOOT + 1) * u ^ 3 + OVERSHOOT * u ^ 2
end

-- Half a turn around the barrel before the pieces close, half a turn after they sprang apart.
local function roll(entry: Entry, motion: Motion): CFrame
	local t = math.clamp(motion.time / motion.seconds, 0, 1)
	local angle = if motion.closing then -math.pi * (1 - t) ^ 2 else math.pi * t ^ 2
	return entry.barrel * CFrame.Angles(0, 0, angle) * entry.barrel:Inverse()
end

-- Where the pieces are when they are not a gun: away from the barrel, each on its own side.
local function fan(entry: Entry, i: number, home: CFrame): CFrame
	local out = (home.Position - entry.barrel.Position) * Vector3.new(1, 1, 0)
	if out.Magnitude < 0.08 then -- on the middle line
		local a = i * 2.4
		out = Vector3.new(math.cos(a), math.sin(a), 0)
	end
	return CFrame.new(out.Unit * FAN + Vector3.new(0, 0, home.Position.Z * 0.2)) * home
end

local function plan(entry: Entry, motion: Motion): { [Piece]: Flight }
	local flights = {}
	local count = #entry.pieces
	local light = isLight()
	local wait = motion.seconds * (if motion.away then 0.55 else 0.25) -- from the first start to the last
	local first = roll(entry, motion):Inverse()
	if motion.away and not motion.body then -- nobody holds it: from the grip, which is in its place by now
		motion.body = entry.grip
		for i, at in motion.away do
			motion.away[i] = entry.grip.CFrame:ToObjectSpace(at)
		end
	end
	local body = if motion.body then hubAt(entry):ToObjectSpace(motion.body.CFrame) else CFrame.identity
	for i, piece in entry.pieces do
		if not motion.closing and not piece.shown then
			continue -- it never arrived
		end
		local home = homeOf(entry, piece)
		local air = if motion.away then motion.away[(i - 1) % #motion.away + 1] else nil
		if air and (body * air).Position.Magnitude > FAR then
			air = nil
		end
		local away = if air then body * air else fan(entry, i, home)
		local here = if motion.away then piece.weld.C0 else first * piece.weld.C0
		local turn = if motion.closing then i else count + 1 - i
		local start = (turn - 1) / math.max(count - 1, 1) * wait
		local starts = motion.closing and not piece.shown
		flights[piece] = {
			from = if starts then away else here,
			to = if motion.closing then home else away,
			fromAir = if starts then air elseif motion.away and piece.glowing then body:ToObjectSpace(here) else nil, -- glowing: caught in the air
			toAir = if motion.closing then nil else air,
			start = start,
			stop = start + motion.seconds - wait,
			side = if (air or away).Position.X > 0 then 1 else -1,
			scale = if piece.shown then piece.scale elseif motion.away then SMALL else 1,
			jumps = light and i % 2 == 0, -- half of the pieces fly; the others are there, or gone, at once
		}
	end
	return flights
end

local function stepFlights(entry: Entry, motion: Motion)
	local flights = motion.flights or plan(entry, motion)
	motion.flights = flights
	local feathers = motion.away ~= nil
	local rolled = if feathers then CFrame.identity else roll(entry, motion)
	-- the body as the gun sees it: the hand that holds the gun rises and sinks meanwhile
	local body = if motion.body then hubAt(entry):ToObjectSpace(motion.body.CFrame) else CFrame.identity
	for piece, flight in flights do
		local t = math.clamp((motion.time - flight.start) / (flight.stop - flight.start), 0, 1)
		if flight.jumps then
			local there = if motion.closing then t >= 1 else t <= 0
			if there then
				piece.weld.C0 = homeOf(entry, piece)
				setGlowing(entry, piece, false)
				setScale(piece, 1)
			end
			setShown(piece, if there then 1 else 0)
			continue
		end
		if feathers and (if motion.closing then t <= 0 and not piece.shown else t >= 1) then
			setShown(piece, 0) -- it is still, or again, a feather
			continue
		end
		local p = if motion.closing then overshoot(t) elseif feathers then 1 - overshoot(1 - t) else 1 - (1 - t) ^ 3
		local from = if flight.fromAir then body * flight.fromAir else flight.from
		local to = if flight.toAir then body * flight.toAir else flight.to
		local a, b = from.Position, to.Position
		local position = a:Lerp(b, p)
		if feathers then
			-- along the side of the body, not through it
			position += body.RightVector * (flight.side * math.min(2, (b - a).Magnitude * 0.35) * 4 * p * (1 - p))
		end
		local turned = from.Rotation:Lerp(to.Rotation, math.clamp(p, 0, 1))
		piece.weld.C0 = rolled * CFrame.new(position) * turned
		local goal = if motion.closing then 1 elseif feathers then SMALL else 0.8
		setScale(piece, flight.scale + (goal - flight.scale) * math.clamp(p, 0, 1))
		setGlowing(entry, piece, feathers and (if motion.closing then t < 1 else t > 0))
		setShown(piece, 1)
	end
end

local active: { [Entry]: boolean } = {}
local connection: RBXScriptConnection? = nil
local wake

-- What the feathers move with: the wings sit on the torso, which the pose of the gun turns.
local function bodyOf(model: Model): BasePart?
	local holder = model.Parent
	for _, name in if holder then { "UpperTorso", "Torso", "HumanoidRootPart" } else {} do
		local part = (holder :: Instance):FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function start(model: Model, closing: boolean, away: { CFrame }?, seconds: number, done: (() -> ())?, delay: number)
	local entry = registry[model]
	if not entry then
		return -- destroyed
	end
	local before = entry.motion
	local fade = GuiService.ReducedMotionEnabled
	endBurst(entry)
	if closing and not before then
		for _, piece in entry.pieces do
			setShown(piece, 0)
		end
		entry.share = 0
	end
	local places, body = nil, nil
	if away and #away > 0 then
		body = bodyOf(model)
		places = {}
		for i, at in away do
			places[i] = if body then body.CFrame:ToObjectSpace(at) else at
		end
	end
	local motion: Motion = {
		closing = closing, fade = fade, time = if fade then 0 else -delay, seconds = math.max(if fade then FADE else seconds, 1e-3),
		away = places, body = body, share = entry.share, fresh = before == nil, done = done,
	}
	if fade then
		local visible = 0
		for _, piece in entry.pieces do
			if piece.shown then
				visible += 1
			end
		end
		motion.share = if before and before.fade then entry.share else visible / #entry.pieces
		settle(entry, motion.share)
	else
		entry.share = 1
	end
	entry.motion = motion
	updateEffects(entry)
	wake(entry)
end

-- Answers whether the motion has come to its end.
local function stepMotion(entry: Entry, motion: Motion, dt: number): boolean
	local waited = motion.time < 0
	if motion.time == 0 and not motion.closing and motion.away and motion.fresh and not motion.fade then
		startBurst(entry)
	end
	motion.time += dt
	if motion.time < 0 then
		return false
	elseif waited then
		motion.time = math.min(motion.time, dt)
	end
	local over = motion.time >= motion.seconds
	if motion.fade then
		local goal = if motion.closing then 1 else 0
		settle(entry, motion.share + (goal - motion.share) * math.min(motion.time / motion.seconds, 1))
	elseif not (over and motion.closing) then
		stepFlights(entry, motion)
	end
	if over and motion.closing then
		entry.motion = nil
		settle(entry, 1)
		updateEffects(entry)
		if not motion.fade then
			startBurst(entry)
		end
	end
	return over
end

-- The pieces fly from `sources` (in the world, where the feathers are) into place and lock together;
-- without sources they close from around the barrel with half a turn. `done` runs when the gun is whole. A
-- motion that another one, or the end of the gun, interrupts never calls its `done`; the new one goes on
-- from where the pieces are.
function GunVisuals.form(model: Model, sources: { CFrame }?, seconds: number, done: (() -> ())?)
	start(model, true, sources, seconds, done, 0)
end

-- The same backwards; at the end the model is destroyed, then `done` runs.
function GunVisuals.unform(model: Model, targets: { CFrame }?, seconds: number, done: (() -> ())?)
	start(model, false, targets, seconds, done, 0)
end

-- From one gun to the next, both held in the same hand: the old one springs apart, its pieces turn around the
-- barrel and close as the new one. The old model is destroyed halfway, `done` runs when the new one is whole.
function GunVisuals.change(old: Model?, new: Model, seconds: number, done: (() -> ())?)
	if old then
		start(old, false, nil, seconds / 2, nil, 0)
	end
	start(new, true, nil, seconds / 2, done, seconds / 2)
end

---------------------------------------------------------------- shots
local KICK_BACK, KICK_UP = 0.16, math.rad(2.5) -- of a kick of strength 1
local KICK_MOST = 2
local KICK_DECAY = 18 -- per second
local SPIN = 28 -- radians per second
local SPIN_ON = 0.3 -- seconds the barrels are driven after a shot

-- A short kick; 1 is a usual shot. The barrels of the gatling turn while these keep coming.
function GunVisuals.recoil(model: Model, strength: number?)
	local entry = registry[model]
	if not entry or entry.motion or GuiService.ReducedMotionEnabled then
		return
	end
	entry.kick = math.clamp(entry.kick + (strength or 1), 0, KICK_MOST)
	if entry.spinAt then
		entry.firing = SPIN_ON
	end
	wake(entry)
end

local function stepShots(entry: Entry, dt: number): boolean
	local busy = false
	if entry.kick > 0 then
		entry.hubWeld.C0 = CFrame.new(0, 0, entry.kick * KICK_BACK) * CFrame.Angles(entry.kick * KICK_UP, 0, 0)
		entry.kick *= math.exp(-KICK_DECAY * dt)
		if entry.kick < 0.01 then
			entry.kick = 0
			entry.hubWeld.C0 = CFrame.identity
		end
		busy = true
	end
	if entry.firing > 0 or entry.turning > 0 then
		entry.firing = math.max(entry.firing - dt, 0)
		local wanted = if entry.firing > 0 then SPIN else 0
		entry.turning += (wanted - entry.turning) * math.min(1, dt * 8)
		if wanted == 0 and entry.turning < 0.5 then
			entry.turning = 0
		end
		entry.angle = (entry.angle + entry.turning * dt) % (2 * math.pi)
		if not entry.motion then
			for _, piece in entry.pieces do
				if piece.spin then
					piece.weld.C0 = homeOf(entry, piece)
				end
			end
		end
		busy = true
	end
	return busy
end

---------------------------------------------------------------- the one step
local function step(dt: number)
	local finished = {}
	for entry in active do
		if registry[entry.model] ~= entry then
			active[entry] = nil
			continue
		end
		local burst = entry.burst -- one that starts now is drawn from the next frame on
		local motion = entry.motion
		if motion and stepMotion(entry, motion, dt) then
			table.insert(finished, { entry = entry, motion = motion })
		end
		local shots = stepShots(entry, dt)
		if burst and burst == entry.burst then
			stepBurst(entry, burst, dt)
		end
		if not entry.motion and not entry.burst and not shots then
			active[entry] = nil
		end
	end
	-- only now, for these may start or destroy others
	for _, item in finished do
		if not item.motion.closing then
			active[item.entry] = nil
			item.entry.model:Destroy()
		end
		if item.motion.done then
			task.spawn(item.motion.done)
		end
	end
	if next(active) == nil and connection then
		connection:Disconnect()
		connection = nil
	end
end

wake = function(entry: Entry)
	active[entry] = true
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

function GunVisuals.start()
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
		for _, entry in registry do
			updateEffects(entry)
		end
	end)
end

return GunVisuals

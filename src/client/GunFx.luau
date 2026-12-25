-- What one sees and hears of the wing guns' shots: the bolts of the six guns, muzzle flash, impact and
-- damage numbers. Only a picture: the server flies its own bolts and counts the damage (Boss).
-- Everything is made of one pool of parts, at most MAX_PARTS; when they run out the oldest effect goes.
-- A step runs only while there is something to move.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local LeviathanFx = require(script.Parent.LeviathanFx)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local LeviathanRules = require(Shared:WaitForChild("LeviathanRules"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))
local WorldLight = require(Shared:WaitForChild("WorldLight"))

local MAX_PARTS = 120
local MUZZLE_REACH = 14 -- studs from the shooter; a gun further away is not where the shot began
local QUALITY_CHECK = 2 -- seconds between looks at the graphics level

local GunFx = {}

---------------------------------------------------------------- the six bolts
-- pieces: at most 3, the most important first, for the light version draws only the first half.
--   shape, size, at (from the bolt's middle; -Z is ahead), dark: the dark of the void instead of neon,
--   glass: see-through.
-- half: studs from the middle to the tip. spin: turns a second. trail: width. light: range.
-- flash: size at the muzzle. impact: size of the burst, sparks: how many fly off.
local NEON, GLASS, PLAIN = Enum.Material.Neon, Enum.Material.Glass, Enum.Material.SmoothPlastic
local BLOCK, BALL, DISC, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local OVER = CFrame.Angles(0, 0, math.pi)
local DIAMOND = CFrame.Angles(0, 0, math.pi / 4)

local BOLTS = {
	-- a blade standing on edge, broad at the back
	rifle = { half = 2.1, trail = 0.5, light = 7, flash = 1.4, impact = 2.2, sparks = 2, pieces = {
		{ shape = WEDGE, size = Vector3.new(0.18, 0.6, 4.2), at = CFrame.new(0, 0.3, 0) },
		{ shape = WEDGE, size = Vector3.new(0.18, 0.6, 4.2), at = OVER * CFrame.new(0, 0.3, 0) },
	} },
	gatling = { half = 1.3, flash = 0.9, impact = 1.5, sparks = 1, pieces = {
		{ shape = BLOCK, size = Vector3.new(0.16, 0.16, 2.6), at = CFrame.new() },
	} },
	-- a tongue of flame that licks around its way
	scatter = { half = 1.2, spin = 2.5, trail = 0.6, flash = 2.4, impact = 1.8, sparks = 1, pieces = {
		{ shape = WEDGE, size = Vector3.new(0.6, 0.5, 2.4), at = CFrame.new(0, 0.2, 0) },
		{ shape = WEDGE, size = Vector3.new(0.35, 0.4, 1.7), at = OVER * CFrame.new(0, 0.2, 0.5) },
	} },
	lance = { half = 4.5, trail = 0.7, light = 12, flash = 2.8, impact = 5, sparks = 4, pieces = {
		{ shape = BLOCK, size = Vector3.new(0.24, 0.24, 9), at = DIAMOND },
		{ shape = BLOCK, size = Vector3.new(0.65, 0.65, 6), at = CFrame.new(0, 0, 0.8) * DIAMOND, glass = true },
	} },
	-- a dark orb between two bright discs, so that it has a rim from every side
	launcher = { half = 1.1, trail = 1.4, light = 12, flash = 3, impact = 6, sparks = 4, ring = true, pieces = {
		{ shape = BALL, size = Vector3.new(2.2, 2.2, 2.2), at = CFrame.new(), dark = true },
		{ shape = DISC, size = Vector3.new(0.25, 2.9, 2.9), at = CFrame.Angles(0, math.pi / 2, 0) },
		{ shape = DISC, size = Vector3.new(0.2, 2.8, 2.8), at = CFrame.new() },
	} },
	carbine = { half = 0.9, spin = 1.5, trail = 0.5, light = 7, flash = 1.4, impact = 2.4, sparks = 2, pieces = {
		{ shape = BLOCK, size = Vector3.new(0.2, 1.5, 0.5), at = CFrame.new() },
		{ shape = BLOCK, size = Vector3.new(1.5, 0.2, 0.5), at = CFrame.new() },
		{ shape = BLOCK, size = Vector3.new(0.4, 0.4, 1.8), at = DIAMOND },
	} },
}

local FLASH_PIECE = { shape = BALL, size = Vector3.one, at = CFrame.new() }
local SPARK_PIECE = { shape = BLOCK, size = Vector3.new(0.16, 0.16, 0.9), at = CFrame.new() }
local RING_PIECE = { shape = BLOCK, size = Vector3.new(1, 0.3, 0.3), at = CFrame.new() }
local FLASH_LIFE, IMPACT_LIFE, BIG_LIFE, RING_LIFE = 0.1, 0.18, 0.26, 0.35

---------------------------------------------------------------- colours
-- Neon in a light or pale colour shows as white, whatever the colour (as in the wings). A grey has no
-- colour to make stronger; it only gets darker.
local function glow(c: Color3): Color3
	local h, s, v = c:ToHSV()
	if s < 0.1 then
		return Color3.fromHSV(h, s, math.min(v, 0.65))
	end
	return Color3.fromHSV(h, math.max(s, 0.6), math.min(v, 0.8))
end

local RARITY = {
	common = Color3.fromRGB(190, 195, 205), rare = Color3.fromRGB(70, 150, 255), legendary = Color3.fromRGB(255, 170, 40),
	mythical = Color3.fromRGB(235, 70, 220), exclusive = Color3.fromRGB(70, 235, 225),
}

-- The colour of a wing's shots: its edge after the mutation, else that of its rarity.
function GunFx.colorOf(wingType: string?, mutation: string?): Color3
	if wingType then
		-- required here: the looks belong to the wings, and shots must work without them
		local ok, _, _, edge = pcall(function()
			return require(script.Parent.WingLooks).colors(wingType, mutation or "normal")
		end)
		if ok and typeof(edge) == "Color3" then
			return glow(edge)
		end
	end
	local def = wingType and Catalog.wings[wingType]
	return glow(RARITY[def and def.rarity or "common"])
end

---------------------------------------------------------------- light version
local light = false
local lightCheckedAt: number? = nil

local function isLight(): boolean
	local now = os.clock()
	if not lightCheckedAt or now - lightCheckedAt >= QUALITY_CHECK then
		lightCheckedAt = now
		local ok, level = pcall(function()
			return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
		end)
		light = TrailRules.isLight(UserInputService.TouchEnabled, if ok and type(level) == "number" then level else 0)
	end
	return light
end

---------------------------------------------------------------- pool
-- A piece is a part. Some are equipped: they carry a trail and a light, for the head of a bolt.
local folder: Folder? = nil
local free = {}
local made = 0
local used = 0 -- pieces in effects
local live = {} -- effects, the oldest first: { pieces, step = function(effect, dt) -> done, ... }
local bursts = {} -- shots with bolts still to come
local numbers = {} -- damage numbers, the oldest first
local landed = {} -- bolts that arrived in this step
local heartbeat = nil
local step -- below

local function wake()
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(step)
	end
end

local function equip(piece)
	local trail = Instance.new("Trail")
	piece.edges = {}
	for i = 1, 2 do
		local edge = Instance.new("Attachment")
		edge.Parent = piece.part
		piece.edges[i] = edge
	end
	trail.Attachment0, trail.Attachment1 = piece.edges[1], piece.edges[2]
	trail.Enabled = false
	trail.Lifetime = 0.2
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.LightEmission = 0.3
	trail.FaceCamera = true
	trail.Parent = piece.part
	piece.trail = trail
	local lamp = Instance.new("PointLight")
	lamp.Enabled = false
	lamp.Brightness = WorldLight.MAX
	lamp.Shadows = false
	lamp.Parent = piece.part
	piece.light = lamp
end

local function newPiece(equipped: boolean)
	made += 1
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "GunShots"
		created.Parent = workspace
		folder = created
	end
	local part = Instance.new("Part")
	part.Name = "Shot"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	local piece = { part = part, look = nil, trail = nil, light = nil, edges = nil }
	if equipped then
		equip(piece)
	end
	return piece
end

-- One of the free pieces, of the kind asked for if there is one or room for one more.
local function take(equipped: boolean)
	for i = #free, 1, -1 do
		if (free[i].trail ~= nil) == equipped then
			return table.remove(free, i)
		end
	end
	if made < MAX_PARTS then
		return newPiece(equipped)
	end
	local piece = table.remove(free)
	if equipped then
		equip(piece)
	end
	return piece
end

local function release(effect)
	for _, piece in effect.pieces do
		piece.part.Transparency = 1
		if piece.trail then
			piece.trail.Enabled = false -- what is drawn of it still fades
			piece.light.Enabled = false
		end
		table.insert(free, piece)
	end
	used -= #effect.pieces
end

-- Adds an effect of `count` pieces that look like `looks` (the first one where there are too few). The
-- caller places them. equipped: the first piece gets a trail or a light.
local function add(effect, looks, count: number, color: Color3, equipped: boolean?)
	while used + count > MAX_PARTS and live[1] do
		release(table.remove(live, 1))
	end
	effect.pieces = {}
	effect.age = 0
	for i = 1, count do
		local look = looks[i] or looks[1]
		local piece = take(i == 1 and equipped == true)
		local part = piece.part
		if piece.look ~= look then
			piece.look = look
			part.Shape = look.shape -- before Size, which a shape may constrain
			part.Size = look.size
			part.Material = if look.dark then PLAIN elseif look.glass then GLASS else NEON
		end
		part.Color = if look.dark then color:Lerp(Color3.new(), 0.88) else color
		part.Transparency = if look.glass then 0.45 else 0
		effect.pieces[i] = piece
	end
	used += count
	table.insert(live, effect)
	wake()
end

-- The trail of a bolt that starts now at the place of its part.
local function startTrail(piece, width: number, color: Color3)
	piece.edges[1].Position = Vector3.new(0, width / 2, 0)
	piece.edges[2].Position = Vector3.new(0, -width / 2, 0)
	piece.trail.Color = ColorSequence.new(color)
	piece.trail:Clear() -- or it would lead here from where the part was last
	piece.trail.Enabled = true
end

local function startLight(piece, range: number, color: Color3)
	piece.light.Range = range
	piece.light.Color = color
	piece.light.Enabled = true
end

---------------------------------------------------------------- what stops a bolt
local castParams: RaycastParams? = nil
local bodyParams: RaycastParams? = nil

local function paramsFor(filter): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = filter
	return params
end

local function figureOf(instance: Instance): Model?
	local model = instance:FindFirstAncestorOfClass("Model")
	return if model and model:FindFirstChildOfClass("Humanoid") then model else nil
end

-- A ray that passes through characters, and through `without`, as the server's does.
function GunFx.cast(from: Vector3, vector: Vector3, without: Instance?): RaycastResult?
	local params = castParams or paramsFor(Enum.RaycastFilterType.Exclude)
	castParams = params
	local ignore: { Instance } = { without :: any }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = GunRules.cast(workspace, from, vector, params)
	local figure = hit and figureOf(hit.Instance)
	while figure do -- the merchant and others who are no players
		table.insert(ignore, figure)
		params.FilterDescendantsInstances = ignore
		hit = GunRules.cast(workspace, from, vector, params)
		figure = hit and figureOf(hit.Instance)
	end
	return hit
end

-- half: of its height, which is what the server's bolts have to hit around its middle.
-- reach: no part of it is further from its middle. Measured again now and then: it streams in piece by piece.
local SIZE_CHECK = 1
local sizes: { [Model]: { half: number, reach: number, at: number } } = setmetatable({}, { __mode = "k" }) :: any

-- The guardian of a planet while it can be hit: its model, its middle and how far it reaches, as above.
function GunFx.guardian(planetId: any): (Model?, Vector3?, number, number)
	local model = type(planetId) == "string" and workspace:FindFirstChild("Guardian_" .. planetId)
	if not model or not model:IsA("Model") or model:GetAttribute("Burst") then
		return nil, nil, 0, 0
	end
	local size = sizes[model]
	if not size or os.clock() - size.at >= SIZE_CHECK then
		local extents = model:GetExtentsSize()
		size = { half = extents.Y / 2, reach = extents.Magnitude, at = os.clock() }
		sizes[model] = size
	end
	return model, model:GetPivot().Position, size.half, size.reach
end

-- What a shot at it has to hit, as the server sees it: { { pos, hitRadius } }. Most are one ball round their
-- middle; the Leviathan lies round its whole arena and is a row of them.
local function ballsOf(planetId: any, middle: Vector3?, half: number): { { pos: Vector3, hitRadius: number } }
	if not middle then
		return {}
	end
	return if planetId == LeviathanRules.PLACE then LeviathanFx.balls() else { { pos = middle, hitRadius = half } }
end

function GunFx.balls(planetId: any): { { pos: Vector3, hitRadius: number } }
	local _, middle, half = GunFx.guardian(planetId)
	return ballsOf(planetId, middle, half)
end

-- The same for all the bolts of one step, which looks it up once.
local seen: { [string]: { any } } = {}
local function guardianNow(planetId: any): (Model?, Vector3?, number, { { pos: Vector3, hitRadius: number } })
	if type(planetId) ~= "string" then
		return nil, nil, 0, {}
	end
	local found = seen[planetId]
	if not found then
		local model, middle, half, reach = GunFx.guardian(planetId)
		found = { model, middle, reach, ballsOf(planetId, middle, half) }
		seen[planetId] = found
	end
	return found[1], found[2], found[3], found[4]
end

local function bodyHit(model: Model, from: Vector3, vector: Vector3): RaycastResult?
	local params = bodyParams or paramsFor(Enum.RaycastFilterType.Include)
	bodyParams = params
	params.FilterDescendantsInstances = { model }
	return workspace:Raycast(from, vector, params)
end

---------------------------------------------------------------- flash and impact
-- Turned so that -Z is along `direction`.
local function facing(direction: Vector3): CFrame
	return CFrame.lookAt(Vector3.zero, direction, if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis)
end

local function stepFlash(effect, dt: number): boolean
	effect.age += dt
	local t = math.min(effect.age / effect.life, 1)
	local part = effect.pieces[1].part
	if not effect.still then
		part.Size = Vector3.one * effect.size * (0.4 + 0.6 * (1 - (1 - t) ^ 2))
	end
	part.Transparency = effect.from + (1 - effect.from) * t
	return t >= 1
end

local function flash(position: Vector3, color: Color3, size: number, life: number, lamp: boolean)
	local still = GuiService.ReducedMotionEnabled
	local effect = { step = stepFlash, size = size, life = life, still = still, from = if still then 0.5 else 0.15 }
	add(effect, { FLASH_PIECE }, 1, color, lamp)
	local piece = effect.pieces[1]
	piece.look = nil -- its size is its own
	piece.part.Size = Vector3.one * size * (if still then 0.7 else 0.4)
	piece.part.Transparency = effect.from
	piece.part.CFrame = CFrame.new(position)
	if lamp then
		startLight(piece, 4 + size * 2, color)
	end
end

local function stepSparks(effect, dt: number): boolean
	effect.age += dt
	local t = math.min(effect.age / effect.life, 1)
	for i, piece in effect.pieces do
		local way = effect.ways[i]
		piece.part.CFrame = way.facing + (effect.position + way.velocity * effect.age)
		piece.part.Transparency = t * t
	end
	return t >= 1
end

-- Splinters that fly back from what was hit.
local function sparks(position: Vector3, direction: Vector3, color: Color3, count: number, life: number)
	local ways = {}
	for i = 1, count do
		local aside = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2.4
		local away = aside - direction
		away = if away.Magnitude > 0.05 then away.Unit else -direction
		ways[i] = { facing = facing(away), velocity = away * (18 + 14 * math.random()) }
	end
	local effect = { step = stepSparks, life = life, position = position, ways = ways }
	add(effect, { SPARK_PIECE }, count, color)
	stepSparks(effect, 0)
end

local function stepRing(effect, dt: number): boolean
	effect.age += dt
	local t = math.min(effect.age / RING_LIFE, 1)
	local count = #effect.pieces
	local radius = effect.radius * (if effect.still then 1 else 0.15 + 0.85 * (1 - (1 - t) ^ 2))
	local size = Vector3.new(2 * radius * math.tan(math.pi / count) * 1.04, 0.3, 0.3)
	for i, piece in effect.pieces do
		piece.part.Size = size
		piece.part.CFrame = effect.frame * CFrame.Angles(0, 0, i / count * 2 * math.pi) * CFrame.new(0, radius, 0)
		piece.part.Transparency = 0.1 + 0.9 * t * t
	end
	return t >= 1
end

-- The launcher's burst, as wide as it really hits.
local function ring(position: Vector3, direction: Vector3, color: Color3, radius: number, count: number)
	local effect = { step = stepRing, radius = radius, frame = facing(direction) + position, still = GuiService.ReducedMotionEnabled }
	add(effect, { RING_PIECE }, count, color)
	for _, piece in effect.pieces do
		piece.look = nil
	end
	stepRing(effect, 0)
end

local function impact(gunId: string, position: Vector3, direction: Vector3, color: Color3, own: boolean)
	local look = BOLTS[gunId]
	local big = look.impact >= 5
	local less = isLight()
	local life = if big then BIG_LIFE else IMPACT_LIFE
	flash(position, color, look.impact, life, big and not less)
	if not GuiService.ReducedMotionEnabled then
		local count = if less then look.sparks // 2 else look.sparks
		if count > 0 then
			sparks(position, direction, color, count, life * 1.4)
		end
	end
	if look.ring then
		ring(position, direction, color, GunRules.guns[gunId].hitRadius, if less then 6 else 12)
	end
	if own then
		Sounds.play("gun_hit") -- apart from the others', who would take its voices and gaps
	else
		Sounds.playAt("gun_hit", position)
	end
end

---------------------------------------------------------------- bolts
local function placeBolt(bolt)
	local cf = bolt.facing
	if bolt.turn ~= 0 then
		cf *= CFrame.Angles(0, 0, bolt.turn)
	end
	cf += bolt.position
	for _, piece in bolt.pieces do
		piece.part.CFrame = cf * piece.look.at
	end
end

-- As the server sees it (Boss, aimedAt): from inside the ball round the middle only a shot at the body.
local function countsFrom(origin: Vector3, aim: Vector3, middle: Vector3, half: number, reach: number): boolean
	local toBody = middle - origin
	return toBody.Magnitude > reach
		or GunRules.atBody({ x = aim.X, y = aim.Y, z = aim.Z }, { x = toBody.X, y = toBody.Y, z = toBody.Z }, half)
end

local function stepBolt(bolt, dt: number): boolean
	local travel = math.min(bolt.speed * dt, bolt.left)
	local from, direction = bolt.position, bolt.direction
	local model, middle, reach, balls = guardianNow(bolt.planetId)
	if model and middle and (middle - from).Magnitude - travel <= reach + bolt.hitRadius then
		local hit = bodyHit(model, from, direction * travel)
		local at = hit and hit.Position
		if not at then
			-- past it, but near enough to have hit it on the server
			for _, ball in balls do
				local along = (ball.pos - from):Dot(direction)
				local nearest = from + direction * along
				if
					along >= 0
					and along <= travel
					and (ball.pos - nearest).Magnitude <= ball.hitRadius + bolt.hitRadius
					and countsFrom(bolt.origin, bolt.aim, ball.pos, ball.hitRadius, ball.hitRadius + bolt.hitRadius)
				then
					at = nearest
					break
				end
			end
		end
		if at then
			table.insert(landed, { bolt = bolt, position = at })
			return true
		end
	end
	bolt.position = from + direction * travel
	bolt.left -= travel
	if bolt.left <= 0.01 then
		if bolt.stops then
			table.insert(landed, { bolt = bolt, position = bolt.position })
		end
		return true
	end
	bolt.turn += bolt.spin * dt * 2 * math.pi
	placeBolt(bolt)
	return false
end

-- One bolt. The server's flies from `origin` along `direction`; this one leaves the muzzle and meets
-- that line where it ends: on the guardian, on the world, or at the end of the range.
local function launch(shot, model: Model?, muzzle: Vector3, origin: Vector3, direction: Vector3, lead: boolean)
	local gun, look = GunRules.guns[shot.gunId], BOLTS[shot.gunId]
	local whole = direction * gun.range
	local wall = GunFx.cast(origin, whole, model)
	local open = if wall then (wall.Position - origin).Magnitude else gun.range
	local body = model and bodyHit(model, origin, whole)
	local meet = if body then math.min((body.Position - origin).Magnitude, open) else open
	local goal = origin + direction * meet
	local way = goal - muzzle
	if way:Dot(direction) < 0.5 or way.Magnitude <= look.half then
		-- right in front of the shooter: no room for the bolt, which would begin inside what it hits
		table.insert(landed, { bolt = { gunId = shot.gunId, direction = direction, color = shot.color, own = shot.own }, position = goal })
		return
	end
	local length = way.Magnitude
	local unit = way / length
	local less = isLight()
	local bolt = {
		step = stepBolt,
		gunId = shot.gunId,
		planetId = shot.planetId,
		own = shot.own,
		color = shot.color,
		origin = origin,
		aim = direction,
		direction = unit,
		facing = facing(unit),
		position = muzzle + unit * look.half,
		speed = gun.speed,
		left = length - look.half + (open - meet),
		stops = wall ~= nil,
		hitRadius = gun.hitRadius,
		spin = if GuiService.ReducedMotionEnabled then 0 else look.spin or 0,
		turn = 0,
	}
	add(bolt, look.pieces, if less then math.ceil(#look.pieces / 2) else #look.pieces, shot.color, not less and look.trail ~= nil)
	placeBolt(bolt)
	if not less then
		if look.trail then
			startTrail(bolt.pieces[1], look.trail, shot.color)
		end
		if look.light and lead then
			startLight(bolt.pieces[1], look.light, shot.color)
		end
	end
end

local function muzzleOf(character: Model?, origin: Vector3, direction: Vector3): Vector3
	local gun = character and character:FindFirstChild("Gun")
	local point = gun and gun:FindFirstChild("Muzzle", true)
	if point and point:IsA("Attachment") and (point.WorldPosition - origin).Magnitude <= MUZZLE_REACH then
		return point.WorldPosition
	end
	return origin + direction * 1.5 + Vector3.new(0, 0.5, 0) -- in front of the chest
end

-- Everything that leaves the muzzle at once.
local function volley(shot, origin: Vector3)
	local direction = shot.direction
	local muzzle = muzzleOf(shot.character, origin, direction)
	flash(muzzle, shot.color, BOLTS[shot.gunId].flash, FLASH_LIFE, not isLight())
	local model = GunFx.guardian(shot.planetId)
	for i, d in GunRules.directions(shot.gunId, direction.X, direction.Y, direction.Z) do
		launch(shot, model, muzzle, origin, Vector3.new(d.x, d.y, d.z), i == 1)
	end
end

-- Whether somebody rolls, or has not found their feet again: no gun fires then.
function GunFx.isRolling(character: Model?): boolean
	local ok, rolling = pcall(function()
		return require(script.Parent.RollController).isRolling(character)
	end)
	return ok and rolling == true
end

-- The later bolts of a burst leave from where the shooter is then, in the direction of the shot, as long
-- as they are in the same fight with the same weapon and do not roll. Returns true when there are none left.
local function stepBurst(shot, dt: number): boolean
	shot.wait -= dt
	while shot.wait <= 0 do
		local origin = shot.origin
		local character = shot.character
		if character then
			local root = character:FindFirstChild("HumanoidRootPart")
			if
				not character.Parent
				or character:GetAttribute("Fighting") ~= shot.planetId
				or character:GetAttribute("GunSlot") ~= shot.slot
				or character:GetAttribute("GunWing") ~= shot.wing
				or GunFx.isRolling(character)
			then
				return true
			end
			origin = if root then root.Position else origin
		end
		volley(shot, origin)
		shot.toCome -= 1
		if shot.toCome <= 0 then
			return true
		end
		shot.wait += GunRules.guns[shot.gunId].burstGap
	end
	return false
end

-- No more bolts of the bursts this character has begun: another weapon was asked for, which its attributes
-- show only later.
function GunFx.endBursts(character: Model)
	for i = #bursts, 1, -1 do
		if bursts[i].character == character then
			table.remove(bursts, i)
		end
	end
end

-- One shot of a gun as the server flies it: from `origin` (the shooter's middle) along `direction`.
-- own: this player's, heard at full volume.
function GunFx.shot(gunId: string, wingType: string?, mutation: string?, origin: Vector3, direction: Vector3, shooterCharacter: Model?, own: boolean)
	local gun = GunRules.guns[gunId]
	if not gun or not GunRules.directions(gunId, direction.X, direction.Y, direction.Z)[1] then
		return
	end
	local shot = {
		gunId = gunId,
		color = GunFx.colorOf(wingType, mutation),
		origin = origin,
		direction = direction.Unit,
		own = own,
		character = shooterCharacter,
		planetId = shooterCharacter and shooterCharacter:GetAttribute("Fighting"),
		slot = shooterCharacter and shooterCharacter:GetAttribute("GunSlot"),
		wing = shooterCharacter and shooterCharacter:GetAttribute("GunWing"),
		toCome = gun.burst - 1,
		wait = gun.burstGap,
	}
	local sound = "shot_" .. gunId
	if own then
		Sounds.play(sound)
	else
		Sounds.playAt(sound, origin)
	end
	volley(shot, origin)
	if shot.toCome > 0 then
		table.insert(bursts, shot)
	end
	wake()
end

---------------------------------------------------------------- damage numbers
local NUMBER_LIFE = 0.7
local NUMBER_RISE = 4 -- studs
local NUMBER_JOIN = 0.35 -- seconds in which further hits are added to the number that is there
local NUMBER_NEAR = 15 -- studs
local MAX_NUMBERS = 8
local ROOM = Vector2.new(260, 120) -- design pixels, for the largest number and what is behind it
local freeNumbers = {}
local numberSide = 1

-- Two labels, one of them seen: the yellow number of one hit, and the white one of several on a blast.
local function newNumber()
	-- required here: shots must work without the interface (the tests of BlastController have none)
	local UiKit = require(script.Parent.UiKit)
	if not UiKit then
		return nil
	end
	local point = Instance.new("Attachment")
	point.Name = "GunDamage"
	point.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = point
	gui.Parent = point
	local root = Instance.new("Frame") -- as in Ui.layer: design pixels
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local function holder(name: string): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromScale(1, 1)
		frame.Parent = root
		return frame
	end
	local one, sum = holder("One"), holder("Sum")
	local blast = UiKit.icon(sum, "blast", { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
	local number = {
		point = point, gui = gui, root = root, scale = scale, one = one, sum = sum, blast = blast,
		oneLabel = UiKit.text(one, "", { size = 36, light = "number" }),
		sumLabel = UiKit.text(sum, "", { size = 48, light = "text" }),
		pop = UiKit.pop,
	}
	number.oneLine = number.oneLabel:FindFirstChildOfClass("UIStroke")
	number.sumLine = number.sumLabel:FindFirstChildOfClass("UIStroke")
	number.sumLabel.Rotation = -6
	return number
end

-- The size for the screen now.
local function sizeNumber(number)
	local view = Ui.view()
	local phone = view.kind == "phone"
	number.gui.Size = UDim2.fromOffset(ROOM.X * view.scale, ROOM.Y * view.scale)
	number.root.Size = UDim2.fromScale(1 / view.scale, 1 / view.scale)
	number.scale.Scale = view.scale
	number.oneLabel.TextSize = if phone then 28 else 36
	number.sumLabel.TextSize = if phone then 36 else 48
	number.blast.Size = if phone then UDim2.fromOffset(100, 74) else UDim2.fromOffset(136, 100)
end

local function writeNumber(number, joined: boolean)
	local label = if joined then number.sumLabel else number.oneLabel
	label.Text = Format.short(number.amount)
	if joined and not number.sum.Visible then
		number.pop(number.sum, 1.4, 0.12)
	end
	number.one.Visible, number.sum.Visible = not joined, joined
end

local function stepNumber(number, dt: number): boolean
	number.age += dt
	local t = math.min(number.age / NUMBER_LIFE, 1)
	local rise = if GuiService.ReducedMotionEnabled then 0 else NUMBER_RISE * (1 - (1 - t) ^ 2)
	number.gui.StudsOffsetWorldSpace = Vector3.new(0, 1 + rise, 0)
	local faded = math.clamp((t - 0.6) / 0.4, 0, 1)
	number.oneLabel.TextTransparency, number.sumLabel.TextTransparency = faded, faded
	number.oneLine.Transparency, number.sumLine.Transparency = faded, faded
	number.blast.ImageTransparency = faded
	return t >= 1
end

-- Hits that come fast add up in one number, which is a large one then. All guns have the same colours here.
function GunFx.damage(position: Vector3, amount: number, _gunColor: Color3?)
	if amount ~= amount or amount <= 0 then
		return
	end
	local number = numbers[#numbers]
	if number and number.age < NUMBER_JOIN and (number.position - position).Magnitude <= NUMBER_NEAR then
		number.amount += amount
		writeNumber(number, true)
		return
	end
	number = table.remove(freeNumbers) or (if #numbers >= MAX_NUMBERS then table.remove(numbers, 1) else newNumber())
	if not number then
		return
	end
	number.age, number.amount, number.position = 0, amount, position
	number.point.WorldPosition = position
	numberSide = -numberSide -- the next one beside the last, which is still there
	number.gui.StudsOffset = Vector3.new(numberSide * 1.5, 0, 0)
	sizeNumber(number)
	writeNumber(number, false)
	number.gui.Enabled = true
	stepNumber(number, 0)
	table.insert(numbers, number)
	wake()
end

---------------------------------------------------------------- step
local function land()
	for _, arrival in landed do
		local bolt = arrival.bolt
		impact(bolt.gunId, arrival.position, bolt.direction, bolt.color, bolt.own)
	end
	table.clear(landed)
end

function step(dt: number)
	table.clear(seen)
	for i = #live, 1, -1 do
		local effect = live[i]
		if effect.step(effect, dt) then
			table.remove(live, i)
			release(effect)
		end
	end
	for i = #bursts, 1, -1 do
		if stepBurst(bursts[i], dt) then
			table.remove(bursts, i)
		end
	end
	-- after the loops: an impact may take the parts of the oldest effect
	land()
	for i = #numbers, 1, -1 do
		local number = numbers[i]
		if stepNumber(number, dt) then
			number.gui.Enabled = false
			table.insert(freeNumbers, table.remove(numbers, i))
		end
	end
	if #live == 0 and #bursts == 0 and #numbers == 0 and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

return GunFx

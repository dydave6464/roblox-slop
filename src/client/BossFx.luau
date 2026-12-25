-- Client effects for boss fights: health bar, ground telegraphs, hit flashes and
-- the reward pop-up.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local FightController = require(script.Parent.FightController)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AttackZones = require(Shared:WaitForChild("AttackZones"))
local BossRig = require(Shared:WaitForChild("BossRig"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local LeviathanRules = require(Shared:WaitForChild("LeviathanRules"))
local Assets = require(Shared:WaitForChild("Assets"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local C = Catalog.constants
local player = Players.LocalPlayer

local BAR_RANGE = 400
local RING_SEGMENTS = 48
local FLASH_EVERY = 0.5 -- seconds
local ZONE_COLOR = Color3.fromRGB(255, 70, 50)
local ACID_COLOR = Color3.fromRGB(150, 255, 40)
local RIFT_COLOR = Color3.fromRGB(206, 92, 255)
local SAFE_COLOR = Color3.fromRGB(40, 130, 255) -- far from the red also in brightness
local EDGE_COLOR = Color3.fromRGB(255, 240, 190) -- light, and not the white of the snow

local BossFx = {}

-- What a guardian is called; the giant one of the Star Arena is not among those of the planets.
local GIANT = { name = LeviathanRules.NAME }
local function guardianOf(bossId): any
	return if bossId == LeviathanRules.ID then GIANT else Catalog.bosses[bossId]
end

local states = {} -- [planetId] = { planetId, bossId, state, health, maxHealth, position, endsAt, leavesAt }
local telegraphs = {}
local waiting = {} -- the marks that are still to land: { planetId, zone, landsAt }
local folder = nil

-- Health bar ------------------------------------------------------------------

local bar: any = nil -- { holder, all, name, amount, health }
local barKind: string? = nil -- of the screen it was built for
local showing: any = nil -- the guardian it shows

-- Draws the bar for this kind of screen. It stands in its box; while no guardian is near `all` is hidden.
local function buildBar()
	local root = Ui.layer("BossBar", 5)
	if bar then
		bar.holder:Destroy()
	end
	barKind = Ui.view().kind
	local phone = barKind == "phone"
	local holder = Instance.new("Frame")
	holder.Name = "BossBar"
	holder.BackgroundTransparency = 1
	holder.Parent = root
	local all = Instance.new("Frame")
	all.Name = "All"
	all.BackgroundTransparency = 1
	all.Size = UDim2.fromScale(1, 1)
	all.Visible = false
	all.Parent = holder

	local skull = if phone then 42 else 98
	local left, size = if phone then 48 else 116, if phone then 18 else 29
	local under = UiKit.plate(all, "night", {
		name = "Back", gloss = false, corner = if phone then 11 else 16, stroke = if phone then 3 else 5, lip = if phone then 4 else 8,
		position = if phone then UDim2.fromOffset(20, 0) else UDim2.fromOffset(30, 12),
		size = if phone then UDim2.new(1, -20, 1, 0) else UDim2.new(1, -30, 0, 74),
	})
	under.frame.ZIndex = 1
	-- white, for the skull is red
	local badge = UiKit.plate(all, "white", {
		name = "Badge", corner = if phone then 11 else 18, stroke = if phone then 3 else 5, lip = if phone then 4 else 9, rays = true,
		size = UDim2.fromOffset(skull, skull),
	})
	badge.frame.ZIndex = 2
	UiKit.icon(badge.face, "skull", { size = UDim2.fromScale(0.84, 0.9), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	local line = if phone then 20 else 34
	local top = if phone then 0 else 11
	local name = UiKit.text(all, "", {
		name = "BossName", size = size, fit = true, align = Enum.TextXAlignment.Left,
		position = UDim2.fromOffset(left + 4, top), box = UDim2.fromOffset(0, line),
	})
	local amount = UiKit.text(all, "", {
		name = "Amount", size = if phone then 18 else 26, light = "number", align = Enum.TextXAlignment.Right,
		position = UDim2.new(1, -14, 0, top), anchor = Vector2.new(1, 0), box = UDim2.fromOffset(0, line),
	})
	local health = UiKit.bar(all, "red", {
		name = "Health", corner = if phone then 6 else 9, stroke = if phone then 3 else 4,
		position = UDim2.fromOffset(left, if phone then 20 else 46), size = UDim2.new(1, -left - (if phone then 8 else 14), 0, if phone then 16 else 28),
	})
	bar = { holder = holder, all = all, name = name, amount = amount, health = health, left = left, line = line, words = "" }
	Ui.place(holder, "boss")
end

-- "1840", "20K"; rounded up, for a guardian that fights has at least 1.
local function amountOf(n: number): string
	n = math.ceil(n)
	return if n < 10000 then tostring(n) else Format.short(n)
end

local function drawBar()
	if not bar or barKind ~= Ui.view().kind then
		buildBar()
	end
	local s = showing
	bar.all.Visible = s ~= nil
	if s then
		local def = guardianOf(s.bossId)
		bar.name.Text = def and def.name or tostring(s.bossId)
		local words = amountOf(s.health) .. "/" .. amountOf(s.maxHealth)
		if words ~= bar.words then -- the name gets the room the numbers leave
			bar.words, bar.amount.Text = words, words
			local wide = math.ceil(Ui.textBounds(words, "display", bar.amount.TextSize).X) + 6
			bar.amount.Size = UDim2.fromOffset(wide, bar.line)
			bar.name.Size = UDim2.new(1, -bar.left - wide - 24, 0, bar.line)
		end
		bar.health.set(if s.maxHealth > 0 then s.health / s.maxHealth else 0)
	end
end

local function modelOf(planetId)
	return workspace:FindFirstChild("Guardian_" .. planetId)
end

local function bossPosition(s)
	local model = modelOf(s.planetId)
	if model and model:IsA("Model") then
		return model:GetPivot().Position
	end
	return s.position
end

local function updateBar()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local best, bestDist = nil, math.huge
	if root then
		for _, s in states do
			if s.state == "active" then
				local pos = bossPosition(s)
				if pos then
					local d = (pos - root.Position).Magnitude
					if d <= BAR_RANGE and d < bestDist then
						best, bestDist = s, d
					end
				end
			end
		end
	end
	showing = best
	Ui.setState({ bar = best ~= nil })
	drawBar()
end

-- Nobody in the ring ------------------------------------------------------------

local LEAVING_ORDER = -12 -- among the toasts: above them
local fought: string? = nil -- the planet whose guardian the player has fought, until that fight is over
local leaving: { frame: Frame, label: TextLabel? }? = nil

local function leavingText(leavesAt: number): string
	local left = Format.time(math.max(leavesAt - workspace:GetServerTimeNow(), 0))
	return if Ui.view().kind == "phone" then `Guardian leaves in {left}!` else `The guardian leaves in {left}. Go back!`
end

-- While the ring is empty the server says when the guardian goes: who has fought it and is
-- still near reads for how long they may come back.
local function drawLeaving()
	local character = player.Character
	local at = character and character:GetAttribute("Fighting")
	if type(at) == "string" then
		fought = at
	end
	local near = showing ~= nil and showing.planetId == fought -- elsewhere it is no news
	local s = if fought and near and not at then states[fought] else nil
	local leavesAt = if s and s.state == "active" then s.leavesAt else nil
	if not leavesAt then
		if leaving then
			leaving.frame:Destroy()
			leaving = nil
		end
		return
	end
	if leaving then
		local label, text = leaving.label, leavingText(leavesAt)
		if label and label.Text ~= text then
			label.Text = text
		end
		return
	end
	local own: any = {}
	leaving = own
	own.frame = Toasts.add("GuardianLeaves", LEAVING_ORDER, function(frame)
		local phone = Ui.view().kind == "phone"
		local high = if phone then 38 else 54
		frame.Size = UDim2.fromOffset(math.min(if phone then 340 else 470, Ui.toastArea().Size.X.Offset), high)
		local face = UiKit.plate(frame, "red", { corner = if phone then 12 else 16, stroke = if phone then 3 else 4, lip = if phone then 5 else 7 }).face
		own.label = UiKit.text(face, leavingText(leavesAt), { size = if phone then 18 else 24, font = "body", fit = true, box = UDim2.new(1, -20, 1, 0), position = UDim2.fromOffset(10, 0) })
	end)
end

-- Hit flash -------------------------------------------------------------------

local flashedAt: { [string]: number } = {} -- by planet

-- Not at every hit: with a few shooters a giant would be white all the time, and flicker over half the screen.
local function flashBoss(planetId)
	local model, now = modelOf(planetId), os.clock()
	if not model or GuiService.ReducedMotionEnabled or now - (flashedAt[planetId] or -FLASH_EVERY) < FLASH_EVERY then
		return
	end
	flashedAt[planetId] = now
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.35
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	TweenService:Create(highlight, TweenInfo.new(0.15), { FillTransparency = 1 }):Play()
	task.delay(0.2, function()
		highlight:Destroy()
	end)
end

local function onBossState(s)
	if type(s) ~= "table" or type(s.planetId) ~= "string" then
		return
	end
	local old = states[s.planetId]
	-- the part that is left, for its health also goes with the number of fighters; that rounds, and is no hit
	if old and old.state == "active" and s.state == "active" and s.health * old.maxHealth < old.health * s.maxHealth * (1 - 1e-9) then
		flashBoss(s.planetId)
	end
	Sounds.setBoss(s.planetId, s.state == "active")
	-- only a guardian seen arriving roars, not one already out when this player joins
	if old and old.state ~= "active" and s.state == "active" and s.position then
		Sounds.playAt("boss_roar", s.position)
	end
	if s.state ~= "active" then
		-- what lies on the ground hurts nobody any more
		for i = #telegraphs, 1, -1 do
			if telegraphs[i].planetId == s.planetId then
				telegraphs[i].clear()
				table.remove(telegraphs, i)
			end
		end
		for i = #waiting, 1, -1 do
			if waiting[i].planetId == s.planetId then
				table.remove(waiting, i)
			end
		end
	end
	states[s.planetId] = {
		planetId = s.planetId,
		bossId = s.bossId,
		state = s.state,
		health = tonumber(s.health) or 0,
		maxHealth = tonumber(s.maxHealth) or 0,
		position = s.position,
		progress = tonumber(s.progress) or 0,
		endsAt = tonumber(s.endsAt),
		leavesAt = tonumber(s.leavesAt),
	}
	if s.planetId == fought and s.state ~= "active" then
		fought = nil
	end
	drawLeaving()
end

-- What the server said last of a planet's guardian: { state, progress (Energy Crystals in the device), ... }, or nil.
function BossFx.stateOf(planetId: string): any
	return states[planetId]
end

-- A defeated guardian and one that vanished reach the same state; only the server's notice tells
-- them apart, or the reward for those who get one. Heard by those near it.
local function hearDefeat(isIt: (any) -> boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for _, s in states do
		local def = guardianOf(s.bossId)
		local position = s.state == "active" and bossPosition(s) or s.position
		if def and position and isIt(def) and (position - root.Position).Magnitude <= BAR_RANGE then
			Sounds.play("boss_defeat")
		end
	end
end

local function onNotice(text)
	hearDefeat(function(def)
		return text == "The " .. def.name .. " has been defeated!"
	end)
end

-- Telegraphs ------------------------------------------------------------------

local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Instance.new("Folder")
	folder.Name = "BossTelegraphs"
	folder.Parent = workspace
	return folder
end

local function zonePart(size, cf, shape, class: string?)
	local p = Instance.new(class or "Part")
	if shape then
		p.Shape = shape -- before Size, which a new shape may constrain
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = ZONE_COLOR
	p.Transparency = 0.92
	p.Size = size
	p.CFrame = cf
	p.Parent = getFolder()
	return p
end

-- Whoever is in a mark looks through it, and through several of its pieces at once: a full colour would hide the
-- guardian, the edge and the way out just when they must run (tests/boss_fx.spec.luau measures the picture). Neon
-- colours far more than its Transparency says: at 0.6 it is as good as solid.
-- On the ground: at the start of the warning, not less later, and under what stands after the blow.
local GLOWS = { material = Enum.Material.Neon, faint = 0.92, flat = 0.82, landed = 0.92, pool = 0.8, spreads = 0.9 }
-- With low graphics nobody can tell how much Neon shines. A plain colour looks the same everywhere, and as strong.
local PLAIN = { material = Enum.Material.SmoothPlastic, faint = 0.8, flat = 0.55, landed = 0.8, pool = 0.5, spreads = 0.75 }
local onGround = GLOWS -- for the marks of the next attack
local WALL_ALPHA, TALL_ALPHA = 0.7, 0.92 -- what stands: as high as a jump clears, and higher. It does not glow
-- What comes by: so faint within NEAR studs of the way from the camera to the player, as strong as ever from OFF on.
local NEAR_ALPHA, NEAR, OFF = 0.94, 6, 20
local function isTall(height: number?): boolean
	return height ~= nil and height >= AttackZones.TALL
end

-- How see-through a piece of a wave or a spray is where it is now: `alpha`, but fainter where it hides the player.
local IN_WAY = { 0, 0.35, 0.7, 1 } -- shares of the way from the camera to the player
local function passing(part, alpha: number): number
	local camera = workspace.CurrentCamera
	if not camera then
		return alpha
	end
	local from, to, half = part.CFrame:PointToObjectSpace(camera.CFrame.Position), part.CFrame:PointToObjectSpace(camera.Focus.Position), part.Size / 2
	local away = math.huge
	for _, share in IN_WAY do
		local at = from:Lerp(to, share)
		away = math.min(away, Vector3.new(math.max(math.abs(at.X) - half.X, 0), math.max(math.abs(at.Y) - half.Y, 0), math.max(math.abs(at.Z) - half.Z, 0)).Magnitude)
	end
	return alpha + (NEAR_ALPHA - alpha) * math.clamp((OFF - away) / (OFF - NEAR), 0, 1)
end

-- 0 at the start of the warning, 1 when the attack lands; warning: how many seconds it takes
local function warningProgress(landsAt, warning)
	return math.clamp(1 - (landsAt - workspace:GetServerTimeNow()) / warning, 0, 1)
end

-- Fade rule shared by circles and lines: brighten, flash, vanish.
local function fadeAlpha(landsAt, warning)
	local now = workspace:GetServerTimeNow()
	if now < landsAt then
		return 0.85 - 0.5 * warningProgress(landsAt, warning), false
	end
	local after = now - landsAt
	if after < 0.12 then
		return 0.05, false
	end
	local t = (after - 0.12) / 0.25
	return 0.05 + 0.95 * math.clamp(t, 0, 1), t >= 1
end

-- The same for the colour on the ground: fainter, for it can fill the picture.
local function flatAlpha(look, landsAt, warning)
	return look.faint - (look.faint - look.flat) * math.min(warningProgress(landsAt, warning) * 1.6, 1)
end

-- Touch, or a saved graphics level of 1 to 3 (0 is automatic), as WingVisuals decides it.
local function isLight(): boolean
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return TrailRules.isLight(UserInputService.TouchEnabled, if ok and type(level) == "number" then level else 0)
end

-- Runs update() every frame until it answers true; then, or when that planet's fight is over, the parts go.
local function follow(planetId, parts, update)
	table.insert(telegraphs, {
		planetId = planetId,
		update = update,
		clear = function()
			for _, p in parts do
				p:Destroy()
			end
		end,
	})
end

-- Marks lie flat on the ground. When they land, walls stand up from it round them, as high as the blow hurts: only
-- round them, for a body of many pieces is one red cloud to whoever is in it. zones: all marks of the attack.
local function addSimpleZone(planetId, parts, zone, zones, landsAt, warning)
	local height, walls, look = tonumber(zone.height), nil, onGround
	local least = if isTall(height) then TALL_ALPHA else WALL_ALPHA
	for _, p in parts do
		p.Material = look.material
	end
	follow(planetId, parts, function()
		local alpha, done = fadeAlpha(landsAt, warning)
		local landed = workspace:GetServerTimeNow() >= landsAt
		if height and not walls and landed then
			walls = {}
			for i, strip in AttackZones.outline(zone, zones) do
				local out = Vector3.new(math.cos(strip.out), 0, math.sin(strip.out))
				local middle = Vector3.new(strip.x, (zone.center or zone.from).Y + height / 2, strip.z) - out * AttackZones.RIM / 2
				walls[i] = zonePart(Vector3.new(strip.length, height, AttackZones.RIM), CFrame.lookAt(middle, middle + out))
				walls[i].Material = Enum.Material.SmoothPlastic
				table.insert(parts, walls[i])
			end
		end
		for _, p in parts do
			p.Transparency = if landed then math.max(alpha, look.landed) else flatAlpha(look, landsAt, warning)
		end
		for _, p in walls or {} do
			p.Transparency = math.max(alpha, least)
		end
		return done
	end)
end

-- Where nothing hurts (AttackZones: safe): blue and steady from the start, flat, until the blow is over.
local function addShelter(planetId, parts, landsAt)
	for _, p in parts do
		p.Color, p.Transparency = SAFE_COLOR, 0.35
	end
	follow(planetId, parts, function()
		return workspace:GetServerTimeNow() >= landsAt + 0.4
	end)
end

-- A thin light edge round what will hurt, flat until it is over: on bright ground, and for eyes blind to red,
-- the red alone is hard to see. zones: all marks of the attack; lasts: seconds from landing to its end.
local function addEdge(planetId, zone, zones, landsAt, warning, lasts: number?)
	local parts, shares = {}, {}
	for i, strip in AttackZones.outline(zone, zones) do
		local out = Vector3.new(math.cos(strip.out), 0, math.sin(strip.out))
		local middle = Vector3.new(strip.x, (zone.center or zone.from).Y + 0.4, strip.z) - out * AttackZones.RIM / 2
		parts[i], shares[i] = zonePart(Vector3.new(strip.length, 0.5, AttackZones.RIM), CFrame.lookAt(middle, middle + out)), strip.share
		parts[i].Color = EDGE_COLOR
	end
	follow(planetId, parts, function()
		local since = workspace:GetServerTimeNow() - landsAt
		local alpha, done = fadeAlpha(landsAt, warning)
		if lasts and since >= 0 then
			alpha, done = 0, since >= lasts
		end
		for i, p in parts do
			local behind = lasts and shares[i] and shares[i] <= since / lasts
			p.Transparency = if behind then 1 else math.max(alpha - 0.35, 0)
		end
		return done
	end)
end

local function addRing(planetId, zone, landsAt, warning)
	local parts = {}
	for i = 1, RING_SEGMENTS do
		parts[i] = zonePart(Vector3.new(1, 0.5, 1), CFrame.new(zone.center))
	end
	local function layout(radius, thickness, alpha, height, moves: boolean?)
		local center = zone.center + Vector3.new(0, height / 2, 0)
		local len = 2 * math.pi * math.max(radius, 0.5) / RING_SEGMENTS * 1.08 + 0.1
		for i, p in parts do
			local a = i / RING_SEGMENTS * math.pi * 2
			local point = center + Vector3.new(math.cos(a), 0, math.sin(a)) * radius
			p.Size = Vector3.new(len, height, thickness)
			p.CFrame = CFrame.lookAt(point, center)
			p.Transparency = if moves then passing(p, alpha) else alpha
		end
	end
	local reach, thickness = AttackZones.waveReach(zone), zone.thickness or 10
	follow(planetId, parts, function()
		local now = workspace:GetServerTimeNow()
		if now < landsAt then
			-- a faint outline at full reach that brightens, plus a pulse at the boss
			layout(reach - 0.6, 1.2, 0.85 - 0.45 * warningProgress(landsAt, warning), 0.5)
			return false
		end
		local radius = (now - landsAt) * (zone.speed or 60)
		if radius >= reach then
			return true
		end
		layout(radius, thickness, 0.55, zone.height or 0.5, true)
		return false
	end)
end

local function disc(center, radius, height)
	return zonePart(Vector3.new(0.4, radius * 2, radius * 2), CFrame.new(center + Vector3.new(0, height, 0)) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
end

-- What lands, and round it, fainter, how far the acid will spread. Then the acid itself, until it dries; a
-- tall one (for those on the arena's posts) lies on the ground too and stands as a faint column over it.
local function addPool(planetId, zone, landsAt, warning)
	local edge, pool = disc(zone.center, zone.outer, 0.25), disc(zone.center, zone.inner, 0.35)
	local parts, look = { edge, pool }, onGround
	edge.Material, pool.Material = look.material, look.material
	local column = if isTall(zone.height) then disc(zone.center, zone.inner, 0.3) else nil
	if column then
		column.Material, column.Color, column.Transparency = Enum.Material.SmoothPlastic, ACID_COLOR, 1
		table.insert(parts, column)
	end
	follow(planetId, parts, function()
		local since = workspace:GetServerTimeNow() - landsAt
		if since < 0 then
			pool.Transparency = flatAlpha(look, landsAt, warning)
			edge.Transparency = 1 - (1 - look.spreads) * (0.5 + 0.5 * warningProgress(landsAt, warning))
			return false
		end
		local radius = AttackZones.poolRadius(zone, since)
		if not radius then
			return true
		end
		pool.Color = ACID_COLOR
		local height = if column then 0.4 else zone.height or 0.4
		pool.Size = Vector3.new(height, radius * 2, radius * 2)
		pool.CFrame = CFrame.new(zone.center + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		pool.Transparency = look.pool
		if column then
			column.Size = Vector3.new(zone.height, radius * 2, radius * 2)
			column.CFrame = CFrame.new(zone.center + Vector3.new(0, zone.height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			column.Transparency = TALL_ALPHA
		end
		edge.Transparency = if since < zone.grows then look.spreads else 1
		return false
	end)
end

-- The flat pieces of a donut, a cone or a fan (AttackZones), at the height of `at`.
local function addPieces(parts, zone, at)
	for _, piece in AttackZones.pieces(zone) do
		local a, b = Vector3.new(piece.a.x, 0, piece.a.z), Vector3.new(piece.b.x, 0, piece.b.z)
		-- a wedge is solid at its bottom and its back: `b` is its up, `a` its front
		local up, back = b.Unit, -a.Unit
		local middle = Vector3.new(piece.corner.x, at.Y + 0.3, piece.corner.z) + (a + b) / 2
		table.insert(parts, zonePart(Vector3.new(0.4, b.Magnitude, a.Magnitude), CFrame.fromMatrix(middle, up:Cross(back), up, back), nil, if piece.whole then nil else "WedgePart"))
	end
end

-- The fan, with an arrow in it the way the spray will go, and the spray, behind which the ground is free.
local ARROW_STEPS = 8
local function addFan(planetId, zone, landsAt, warning)
	local parts, shares = {}, {}
	addPieces(parts, zone, zone.from)
	for i, piece in AttackZones.pieces(zone) do
		shares[i] = piece.share
	end
	local ground, look = #parts, onGround
	for _, p in parts do
		p.Material = look.material
	end
	local forward = CFrame.lookAt(zone.from, zone.to)
	local reach = (zone.to - zone.from).Magnitude
	-- the place at `share` of the way and `d` studs out; its front looks outward, its left on along the way
	local function at(share, d, height)
		return forward * CFrame.Angles(0, math.rad((share - 0.5) * zone.angle), 0) * CFrame.new(0, height, -d)
	end
	local middle = (zone.inner + reach) / 2
	local length = middle * math.rad(zone.angle) * 0.7 / ARROW_STEPS
	for i = 1, ARROW_STEPS do
		table.insert(parts, zonePart(Vector3.new(length, 0.4, 3), at(0.15 + (i - 0.5) / ARROW_STEPS * 0.7, middle, 0.6)))
	end
	for _, side in { -1, 1 } do
		table.insert(parts, zonePart(Vector3.new(12, 0.4, 3), at(0.85, middle, 0.6) * CFrame.Angles(0, side * 0.7, 0) * CFrame.new(5, 0, 0)))
	end
	local height = zone.height or 6
	local spray = zonePart(Vector3.new(5, height, reach - zone.inner), forward)
	-- one that no jump clears glows only on the ground under it
	local tall = isTall(height)
	local under = if tall then zonePart(Vector3.new(5, 0.4, reach - zone.inner), forward) else nil
	if under then
		spray.Material = Enum.Material.SmoothPlastic
		table.insert(parts, under)
	end
	spray.Color = if zone.look == "rift" then RIFT_COLOR else ACID_COLOR
	table.insert(parts, spray)
	follow(planetId, parts, function()
		local since = workspace:GetServerTimeNow() - landsAt
		local share = since / zone.seconds
		if share >= 1 then
			return true
		end
		local alpha = if since < 0 then fadeAlpha(landsAt, warning) else 0.35
		for i, p in parts do
			if i <= ground then
				p.Transparency = if shares[i] <= share then 1 else flatAlpha(look, landsAt, warning)
			else
				p.Transparency = if since < 0 then alpha - 0.3 else 1
			end
		end
		spray.CFrame = at(math.max(share, 0), middle, height / 2)
		spray.Transparency = if since < 0 then 1 else passing(spray, if tall then 0.75 else 0.55)
		if under then
			under.Color, under.Transparency = spray.Color, if since < 0 then 1 else 0.74
			under.CFrame = at(math.max(share, 0), middle, 0.5)
		end
		return false
	end)
end

-- Whether somebody whose middle is here stands in a mark that is still to land. A wave has none: one jumps over it
-- wherever one is. A jump out of a low one does not count, only a place higher than any jump.
function BossFx.isMarked(at: Vector3): boolean
	local now = workspace:GetServerTimeNow()
	for i = #waiting, 1, -1 do
		local mark = waiting[i]
		local zone, since = mark.zone, now - mark.landsAt
		if since >= (tonumber(zone.seconds) or 0) then
			table.remove(waiting, i)
		elseif AttackZones.inside(zone, at) and (since < 0 or AttackZones.fanShare(zone, at) * zone.seconds > since) then
			local height = at.Y - (zone.center or zone.from).Y
			if (tonumber(zone.height) or AttackZones.TALL) >= AttackZones.TALL or not AttackZones.overJump(height) then
				return true
			end
		end
	end
	return false
end

local function onBossAttack(attack)
	if type(attack) ~= "table" or type(attack.zones) ~= "table" or type(attack.landsAt) ~= "number" then
		return
	end
	local boss = states[attack.planetId]
	local position = boss and bossPosition(boss)
	if BossRig.roars[attack.kind] and position then
		Sounds.playAt("boss_roar", position)
	end
	local warning = if type(attack.warning) == "number" then attack.warning else C.telegraphSeconds
	local planetId = attack.planetId
	onGround = if isLight() then PLAIN else GLOWS
	for _, zone in attack.zones do
		local parts = {}
		-- one that comes later is lit later, so that their order is seen
		local landsAt = attack.landsAt + (tonumber(zone.after) or 0)
		local placed = typeof(zone.center) == "Vector3" or typeof(zone.from) == "Vector3" and typeof(zone.to) == "Vector3"
		if placed and zone.shape ~= "ring" and not zone.safe and AttackZones.outline(zone)[1] then -- a shape this version knows
			table.insert(waiting, { planetId = planetId, zone = zone, landsAt = landsAt })
		end
		if zone.shape == "circle" and typeof(zone.center) == "Vector3" then
			table.insert(parts, disc(zone.center, zone.radius, 0.3))
		elseif zone.shape == "line" and typeof(zone.from) == "Vector3" and typeof(zone.to) == "Vector3" then
			local from, to = zone.from + Vector3.new(0, 0.3, 0), zone.to + Vector3.new(0, 0.3, 0)
			local length = (to - from).Magnitude
			if length > 0.1 then
				table.insert(parts, zonePart(Vector3.new(zone.width, 0.4, length), CFrame.lookAt((from + to) / 2, to)))
			end
		elseif zone.shape == "ring" and typeof(zone.center) == "Vector3" then
			addRing(planetId, zone, landsAt, warning)
			addEdge(planetId, zone, nil, landsAt, warning, AttackZones.waveReach(zone) / (zone.speed or 60))
		elseif zone.shape == "donut" and typeof(zone.center) == "Vector3" then
			addPieces(parts, zone, zone.center)
		elseif zone.shape == "cone" and typeof(zone.from) == "Vector3" and typeof(zone.to) == "Vector3" then
			addPieces(parts, zone, zone.from)
		elseif zone.shape == "pool" and typeof(zone.center) == "Vector3" then
			addPool(planetId, zone, landsAt, warning)
			addEdge(planetId, { shape = "circle", center = zone.center, radius = zone.inner }, nil, landsAt, warning)
			addEdge(planetId, zone, nil, landsAt, warning, zone.grows + zone.stays)
		elseif zone.shape == "fan" and typeof(zone.from) == "Vector3" and typeof(zone.to) == "Vector3" then
			addFan(planetId, zone, landsAt, warning)
			addEdge(planetId, zone, nil, landsAt, warning, zone.seconds)
		end
		if zone.safe then
			addShelter(planetId, parts, landsAt)
		elseif #parts > 0 then
			addSimpleZone(planetId, parts, zone, attack.zones, landsAt, warning)
			addEdge(planetId, zone, attack.zones, landsAt, warning)
		end
	end
end

-- Reward pop-up -----------------------------------------------------------------

local REWARD_DELAY = 1.5 -- the guardian bursts apart first (BossBurst), and the window would cover that
local REWARD_SECONDS = 12 -- then the window closes by itself
local SLOT_GAP = 0.15 -- seconds from one slot to the next
local rewardQueue = {} -- rewards whose window is still to come, in order
local reward: any = nil -- the one that shows
local rewardWindow: any = nil
local waitingForRoom = false

-- What was won: the words, what UiKit.tile needs, and `best` for the large one.
local function wonThings(r): { any }
	local list = {
		{ color = "gold", art = "coins", amount = "+" .. Format.short(tonumber(r.coins) or 0), name = "Coins" },
	}
	if r.auraPoints then
		table.insert(list, { color = "purple", art = "aura", amount = "+" .. Format.short(r.auraPoints), name = "Aura points" })
	end
	if r.spins then
		table.insert(list, { color = "magenta", art = "star", amount = "+" .. r.spins, name = if r.spins == 1 then "Lucky spin" else "Lucky spins" })
	end
	if r.material then
		local material = Catalog.materials[r.material]
		table.insert(list, { color = "sky", art = Assets.items[r.material] or "power", amount = "+1", name = material and material.name or tostring(r.material) })
	end
	local wing = r.wing
	if type(wing) == "table" and Catalog.wings[wing.wingType] then
		local def, mutation = Catalog.wings[wing.wingType], Catalog.mutations[wing.mutation]
		table.insert(list, {
			color = def.rarity, wing = { wingType = wing.wingType, mutation = wing.mutation, stars = 0 }, name = def.name,
			amount = if r.waits then "Waiting" elseif r.sold then "Sold" else "New wings",
			tag = if mutation and UiTheme.mutation[wing.mutation] then { text = mutation.name, color = UiTheme.mutation[wing.mutation] } else nil,
			best = true,
		})
	end
	return list
end

-- fresh: the slots come one after the other, not all at once.
local function drawRewards(fresh: boolean)
	local r, body = reward, rewardWindow.body
	UiKit.clear(body)
	local phone = Ui.view().kind == "phone"
	local small, large = if phone then 76 else 120, if phone then 84 else 160
	local top, gap = 12, 3
	local things = wonThings(r)
	-- as many as there are side by side in the window (showRewards: 620 and 720 wide)
	local step = math.min(if phone then 180 else 215, (if phone then 600 else 690) // #things)
	local amountSize, nameSize = if phone then 20 else 28, if phone then 16 else 20
	for i, thing in things do
		local cell = Instance.new("Frame")
		cell.Name = "Won" .. i
		cell.BackgroundTransparency = 1
		cell.AnchorPoint = Vector2.new(0.5, 0)
		cell.Position = UDim2.new(0.5, (i - (#things + 1) / 2) * step, 0, top)
		cell.Size = UDim2.fromOffset(step - 8, large + 2 * amountSize + nameSize)
		cell.Parent = body
		local side = if thing.best then large else small
		local tile = UiKit.tile(cell, { size = side, color = thing.color, art = thing.art, wing = thing.wing, tag = thing.tag })
		tile.AnchorPoint = Vector2.new(0.5, 1)
		tile.Position = UDim2.new(0.5, 0, 0, large)
		UiKit.text(cell, thing.amount, {
			name = "Amount", size = amountSize, light = "number", fit = true,
			position = UDim2.fromOffset(0, large + gap), box = UDim2.new(1, 0, 0, math.ceil(amountSize * 1.2)),
		})
		UiKit.text(cell, thing.name, {
			name = "Name", size = nameSize, ink = "text", fit = true,
			position = UDim2.fromOffset(0, large + gap + math.ceil(amountSize * 1.2)), box = UDim2.new(1, 0, 0, math.ceil(nameSize * 1.2)),
		})
		if fresh and i > 1 and not GuiService.ReducedMotionEnabled then
			cell.Visible = false
			task.delay((i - 1) * SLOT_GAP, function()
				cell.Visible = true
				UiKit.pop(tile, 0.4, 0.2)
			end)
		elseif fresh then
			UiKit.pop(tile, 0.4, 0.2)
		end
	end
	local high = if phone then 52 else 68
	local words = string.format("Your damage: %d%%", math.floor((tonumber(r.share) or 0) * 100 + 0.5))
	if r.away then
		words = "It got away: half the Coins. " .. words
	elseif r.waits then
		words = "Waiting: your wing storage is full. Make room in My Wings"
	elseif r.sold then
		words = string.format("Your storage is full and ten wings wait: sold for %s Coins", Format.short(tonumber(r.sold) or 0))
	elseif not r.material and r.bossId ~= LeviathanRules.ID then
		words ..= string.format(". Deal %d%% to earn more than Coins", C.minContribution * 100)
	end
	UiKit.text(body, words, {
		name = "Share", size = if phone then 16 else 18, ink = "muted", fit = true,
		position = UDim2.new(0, 12, 1, -high - 40), box = UDim2.new(1, -24, 0, 22),
	})
	UiKit.button(body, {
		name = "Collect", text = "Collect", color = "green", rays = true, size = UDim2.fromOffset(if phone then 220 else 320, high),
		position = UDim2.new(0.5, 0, 1, -10), anchor = Vector2.new(0.5, 1), textSize = if phone then 28 else 40,
		onClick = function()
			rewardWindow.close()
		end,
	})
end

local nextReward: () -> ()

local function showRewards(r)
	if r.material or r.wing then
		Sounds.play("reward_rare")
	end
	local def = guardianOf(r.bossId)
	reward = r
	if not rewardWindow then
		rewardWindow = Ui.window("BossRewards", { title = "", w = 720, h = 420, phone = { w = 620, h = 296 } })
		rewardWindow.onClose(function()
			reward = nil
			UiKit.clear(rewardWindow.body)
			task.defer(nextReward) -- another window may be about to open in its place
		end)
		local drawn = Ui.view()
		Ui.onLayout(function()
			if drawn ~= Ui.view() then
				drawn = Ui.view()
				if reward then
					drawRewards(false)
				end
			end
		end)
	end
	rewardWindow.setTitle((def and def.name or "Guardian") .. (if r.away then " is gone" else " defeated!"))
	rewardWindow.open()
	drawRewards(true)
	task.delay(REWARD_SECONDS, function()
		if reward == r then
			rewardWindow.close()
		end
	end)
end

-- One window at a time: another reward waits until the one before it is closed, until the player has closed
-- whatever else is open, and until the own fight is over: with a window open nobody can shoot, roll or change guns.
function nextReward()
	local first = rewardQueue[1]
	if reward or not first or os.clock() < first.at then
		return
	end
	if Ui.anyOpen() or FightController.isFighting() then
		if not waitingForRoom then
			waitingForRoom = true
			task.delay(0.5, function()
				waitingForRoom = false
				nextReward()
			end)
		end
		return
	end
	table.remove(rewardQueue, 1)
	showRewards(first.reward)
end

-- The server has given the reward already; this is only the news of it.
local function onReward(r)
	if type(r) ~= "table" then
		return
	end
	hearDefeat(function(def)
		return def == guardianOf(r.bossId) -- who is paid gets no notice of it
	end)
	table.insert(rewardQueue, { reward = r, at = os.clock() + REWARD_DELAY })
	task.delay(REWARD_DELAY + 0.05, nextReward)
end

-- Start -----------------------------------------------------------------------

function BossFx.start()
	local stateEvent = Remotes.event("BossState")
	local attackEvent = Remotes.event("BossAttack")
	local rewardEvent = Remotes.event("BossRewards")

	stateEvent.OnClientEvent:Connect(onBossState)
	attackEvent.OnClientEvent:Connect(onBossAttack)
	rewardEvent.OnClientEvent:Connect(onReward)
	Remotes.event("Notify").OnClientEvent:Connect(onNotice)

	task.spawn(function()
		local ok, list = pcall(function()
			return Remotes.ask("GetBossStates") -- BossAnim asks at the same moment
		end)
		if ok and type(list) == "table" then
			for _, s in list do
				-- an event that arrived first is newer than this snapshot
				if type(s) == "table" and not states[s.planetId] then
					onBossState(s)
				end
			end
		end
	end)

	-- summoning device prompt: deposit energy crystals
	local depositing = false
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who ~= player or depositing then
			return
		end
		local device = nil
		local current = prompt.Parent
		while current and current ~= workspace do
			if CollectionService:HasTag(current, "SummonDevice") then
				device = current
				break
			end
			current = current.Parent
		end
		if not device then
			return
		end
		depositing = true
		local ok, result, reason = pcall(function()
			return Remotes.ask("Deposit", device)
		end)
		depositing = false
		if not ok then
			return
		end
		if type(result) == "table" then
			Ui.notify(string.format("Deposited %d Energy Crystals (%d/%d)", result.deposited, result.progress, C.energyToSummon), "good")
		else
			local messages = {
				none = "You have no Energy Crystals for this planet",
				busy = "The device is busy",
			}
			messages.too_far = "Move closer to the device"
			Ui.notify(messages[reason] or "Could not deposit", "bad")
		end
	end)

	local drawn = Ui.view()
	Ui.onLayout(function()
		if drawn ~= Ui.view() then
			drawn = Ui.view()
			drawBar()
		end
	end)
	drawBar()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		for i = #telegraphs, 1, -1 do
			if telegraphs[i].update() then
				telegraphs[i].clear()
				table.remove(telegraphs, i)
			end
		end
		acc += dt
		if acc >= 0.1 then
			acc = 0
			updateBar()
			drawLeaving()
		end
	end)
end

return BossFx

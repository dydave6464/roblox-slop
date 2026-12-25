-- The hidden places in play: finding them, the graveyard's wrecks, the moon's chest, the ship's
-- power cells and vault, and the nebula's heart. PlaceBuilder builds the parts; everything here is
-- found by tag. Rules and rewards come from PlaceRules, Explore and Rules.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local Explore = require(Shared.Explore)
local Format = require(Shared.Format)
local Layout = require(Shared.Layout)
local PlaceRules = require(Shared.PlaceRules)
local Rules = require(Shared.Rules)
local Storage = require(Shared.Storage)
local WorldLight = require(Shared.WorldLight)

local STEP = 0.2 -- 22 studs at 110 studs/s; the smallest target, the nebula's heart, is 32 across
local PROMPT_RANGE = 16 -- the prompts show at 12
local SHIP_LEAVE = 60 -- studs beyond the ship's radius at which a carried cell goes home
local DOOR_SECONDS = 1.2
-- Seconds after which a notice that waited is wrong: the open vault counts them, the rest is told in minutes.
local OPEN_OLD, SPENT_OLD = 10, 30
local SHIP = "long_silence"
local POWER_COLOR = Color3.fromRGB(80, 220, 255)
local DEAD_COLOR = Color3.fromRGB(255, 48, 40)

local Places = {}

local random = Random.new()
local ship = PlaceRules.newShip()
-- [player] = { character, model }: who carries a cell and the drawn one. `ship` holds the truth.
local carriers: { [Player]: any } = {}
local aboard: { [Player]: boolean } = {} -- who was in the ship at the last step
local visiting: { [Player]: string? } = {} -- the hidden place somebody is in

---------------------------------------------------------------- helpers
local function positionOf(player: Player): Vector3?
	-- required here, not at the top: Flight need not be loaded first
	return require(script.Parent.Flight).position(player)
end

local function plain(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

-- os.time(), plus workspace attribute TestTimeOffset (seconds) in Studio only, to test waiting times.
local function testOffset(): number?
	local offset = if RunService:IsStudio() then workspace:GetAttribute("TestTimeOffset") else nil
	return if type(offset) == "number" then offset else nil
end

local function now(): number
	return os.time() + (testOffset() or 0)
end

-- old: seconds after which nobody should read it any more, for a text that names a time.
local function tell(player: Player, text: string, kind: string?, old: number?)
	Remotes.event("Notify"):FireClient(player, text, kind or "info", old)
end

local function near(player: Player, part: BasePart): boolean
	local position = positionOf(player)
	return position ~= nil and (part.CFrame.Position - position).Magnitude <= PROMPT_RANGE
end

-- Runs fn(part) for every part with the tag, now and later.
local function each(tag: string, fn: (BasePart) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(fn)
	for _, part in CollectionService:GetTagged(tag) do
		fn(part)
	end
end

-- Runs fn(player, profile, part) when the part's prompt is used by somebody who is really there.
local function onPrompt(tag: string, fn: (Player, any, BasePart) -> ())
	each(tag, function(part)
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if not prompt then
			return
		end
		prompt.Triggered:Connect(function(player)
			local profile = Data.get(player)
			if profile and near(player, part) then
				if testOffset() then
					profile.debugged = true -- stays off the leaderboards
				end
				fn(player, profile, part)
			end
		end)
	end)
end

---------------------------------------------------------------- discovery
-- Marks a place as found and shows its name in big letters; true only the first time.
function Places.discover(player: Player, placeId: string): boolean
	local profile = Data.get(player)
	if not profile or not Explore.discover(profile, placeId) then
		return false
	end
	Data.changed(player)
	local place = Layout.places[placeId]
	Remotes.event("Discovered"):FireClient(player, { id = placeId, name = place.name, kind = place.kind })
	return true
end

local function visit(player: Player)
	local position = positionOf(player)
	local profile = Data.get(player)
	if not position or not profile then
		return
	end
	local at = plain(position)
	local placeId = PlaceRules.at(at)
	local arrived = visiting[player] ~= placeId
	visiting[player] = placeId
	if not placeId then
		return
	end
	local first = Places.discover(player, placeId)
	if arrived then
		Progress.record(player, "visit", 1, { placeId = placeId, kind = Layout.places[placeId].kind, first = first })
	end
	if placeId == "whisper_nebula" and PlaceRules.inHeart(at) and Explore.claimWhisperAura(profile) then
		Data.changed(player)
		tell(player, "The nebula gives you the " .. Catalog.auras.whisper_aura.name .. "!", "good")
	end
end

---------------------------------------------------------------- wrecks and the moon's chest
local function searchWreck(player: Player, profile, part: BasePart)
	local result = Explore.searchWreck(profile, part:GetAttribute("Wreck"), now(), random:NextNumber())
	if result == "wait" then
		tell(player, "You searched this wreck a short while ago. Come back later.", "answer")
		return
	end
	Data.changed(player)
	if result == "fragment" then
		local planet = Catalog.planets[Explore.highestPlanet(profile)]
		tell(player, "Found a blueprint fragment: " .. Catalog.wings[planet.ancientWing].name, "good")
	else
		tell(player, "Nothing left in here this time.", "answer")
	end
end

-- Whole minutes, in the last one seconds.
local function minutes(seconds: number): string
	return Format.time(if seconds > 60 then math.ceil(seconds / 60) * 60 else math.max(seconds, 1), true)
end

local function openMoonChest(player: Player, profile)
	local planetId = Explore.highestPlanet(profile)
	local result, reason, left = Rules.openChest(profile, "hollow_moon_chest", planetId, now(), random:NextNumber(), random:NextNumber(), require(script.Parent.Trade).heldAura(player))
	if not result then
		if reason == "cooldown" then
			tell(player, "The chest is empty. Try again in " .. minutes(left or 60) .. ".", "answer")
		end
		return
	end
	Data.changed(player)
	Progress.record(player, "chest", 1, { kind = "moon", first = result.first })
	tell(player, "+" .. Format.short(result.coins) .. " Coins", "good")
	if result.turned then
		tell(player, Storage.turnedText(result.turned), "good")
	end
	if result.aura then
		tell(player, "Found a " .. Catalog.auras[result.aura.auraType].name .. " in the chest!", "good")
	end
end

---------------------------------------------------------------- the ship: what is seen
local function setPrompt(part: BasePart, enabled: boolean)
	local prompt = part:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = enabled
	end
end

local function glow(part: BasePart, on: boolean)
	part.Transparency = if on then 0 else 1
	for _, child in part:GetChildren() do
		if child:IsA("PointLight") or child:IsA("ParticleEmitter") then
			child.Enabled = on
		end
	end
end

local function drawCell(part: BasePart)
	local cell = ship.cells[part:GetAttribute("Cell")]
	local home = cell ~= nil and cell.state == "home"
	glow(part, home)
	setPrompt(part, home)
end

local function drawSocket(part: BasePart)
	local filled = false
	for _, cell in ship.cells do
		filled = filled or cell.socket == part:GetAttribute("Socket")
	end
	glow(part, filled)
	setPrompt(part, not filled)
end

local function drawPower(part: BasePart)
	local color = if PlaceRules.placedCount(ship) >= (part:GetAttribute("Need") or 1) then POWER_COLOR else DEAD_COLOR
	part.Color = color
	local light = part:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = color
	end
end

local function drawClaim(part: BasePart)
	setPrompt(part, PlaceRules.isOpen(ship, now()))
end

local function slide(part: BasePart, distance: number)
	local shut = part:GetAttribute("Shut")
	if shut == nil then
		shut = part.CFrame
		part:SetAttribute("Shut", shut)
	end
	local away = if PlaceRules.isOpen(ship, now()) then part:GetAttribute("Side") * (distance + 0.2) else 0
	-- the parts are turned in many ways: the leaves part along the ship, not along the part
	local aside = PlaceRules.frame("long_silence").look
	local goal = shut + Vector3.new(-aside.z, 0, aside.x) * away
	TweenService:Create(part, TweenInfo.new(DOOR_SECONDS, Enum.EasingStyle.Quad), { CFrame = goal }):Play()
end

-- The teeth on the leaves: drawn only, never solid.
local function drawTooth(part: BasePart)
	slide(part, part:GetAttribute("Slide"))
end

-- The two leaves slide apart. Only a leaf that is quite shut is solid; until then stepShip keeps
-- putting out whoever is in the doorway or behind it.
local function drawDoor(part: BasePart)
	if PlaceRules.isOpen(ship, now()) then
		part.CanCollide, part.CanQuery = false, false
	else
		-- solid only once it is shut: on its way it passes where people may stand
		task.delay(DOOR_SECONDS, function()
			local shutNow = not PlaceRules.isOpen(ship, now())
			part.CanCollide, part.CanQuery = shutNow, shutNow
		end)
	end
	slide(part, part.Size.X)
end

local function drawSign(part: BasePart)
	local sign = part:FindFirstChildOfClass("BillboardGui")
	local label = sign and sign:FindFirstChildOfClass("TextLabel")
	if not label then
		return
	end
	local at = now()
	local spent = PlaceRules.spentFor(ship, at)
	local text
	if spent then
		text = "Power spent. Cells return in " .. minutes(spent)
	elseif PlaceRules.isOpen(ship, at) then
		text = "The vault is open"
	else
		text = PlaceRules.placedCount(ship) .. " of 3 power cells"
	end
	if label.Text ~= text then
		label.Text = text
	end
end

local DRAWN = { PowerCell = drawCell, CellSocket = drawSocket, ShipPower = drawPower, VaultClaim = drawClaim, ShipSign = drawSign }

local function drawShip()
	for tag, draw in DRAWN do
		for _, part in CollectionService:GetTagged(tag) do
			draw(part)
		end
	end
end

local function moveDoor()
	for _, part in CollectionService:GetTagged("VaultDoor") do
		drawDoor(part)
	end
	for _, part in CollectionService:GetTagged("VaultTooth") do
		drawTooth(part)
	end
end

---------------------------------------------------------------- the ship: carrying
-- The carried cell on the character's back: only a picture, welded, weightless and untouchable.
local function showCarried(player: Player)
	local character = player.Character
	local back = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if not character or not back then
		return nil
	end
	local cell = Instance.new("Part")
	cell.Name = "PowerCell"
	cell.Shape = Enum.PartType.Cylinder
	cell.Size = Vector3.new(3.4, 1.5, 1.5)
	cell.Color = POWER_COLOR
	cell.Material = Enum.Material.Neon
	cell.CanCollide = false
	cell.CanQuery = false
	cell.CanTouch = false
	cell.Massless = true
	local light = Instance.new("PointLight")
	light.Color = POWER_COLOR
	light.Brightness = WorldLight.of(2.5)
	light.Range = 24
	light.Shadows = false
	light.Parent = cell
	local weld = Instance.new("Weld")
	weld.Part0 = back
	weld.Part1 = cell
	weld.C0 = CFrame.new(0, 0.4, 1.7) * CFrame.Angles(0, 0, math.rad(62))
	weld.Parent = cell
	cell.Parent = character
	return cell
end

local function hideCarried(player: Player)
	local carrier = carriers[player]
	carriers[player] = nil
	if carrier and carrier.model then
		carrier.model:Destroy()
	end
end

local function dropCell(player: Player): boolean
	hideCarried(player)
	if PlaceRules.dropCell(ship, player) then
		drawShip()
		return true
	end
	return false
end

-- Whether the player has a power cell in their hands (Arena).
function Places.isCarrying(player: Player): boolean
	return carriers[player] ~= nil
end

local function eachAboard(fn: (Player) -> ())
	for _, player in Players:GetPlayers() do
		local position = positionOf(player)
		if position and PlaceRules.at(plain(position)) == SHIP then
			fn(player)
		end
	end
end

local function tellAboard(text: string, kind: string?, old: number?)
	eachAboard(function(player)
		tell(player, text, kind, old)
	end)
end

-- An Assets sound at a point of the ship, for everybody aboard.
local function soundAboard(name: string, at: Vector3)
	eachAboard(function(player)
		Remotes.event("PlaceSound"):FireClient(player, name, at)
	end)
end

local function vaultSound(name: string)
	local door = PlaceRules.toWorld(SHIP, { 0, PlaceRules.ship.door.height / 2, PlaceRules.ship.door.z })
	soundAboard(name, Vector3.new(door.x, door.y, door.z))
end

local function takeCell(player: Player, _profile, part: BasePart)
	local ok, reason = PlaceRules.takeCell(ship, part:GetAttribute("Cell"), player, now())
	if not ok then
		if reason == "carrying" then
			tell(player, "You can carry only one power cell.", "answer")
		end
		return
	end
	carriers[player] = { character = player.Character, model = showCarried(player) }
	drawShip()
	soundAboard("cell_pickup", part.CFrame.Position)
	tell(player, "Bring the cell to the reactor within 2 minutes.", "answer")
end

local function placeCell(player: Player, _profile, part: BasePart)
	local result, reason = PlaceRules.placeCell(ship, part:GetAttribute("Socket"), player, now())
	if not result then
		if reason == "no_cell" then
			tell(player, "Find a power cell first. The ship has three.", "answer")
		end
		return
	end
	hideCarried(player)
	drawShip()
	soundAboard("cell_insert", part.CFrame.Position)
	if result == "opened" then
		moveDoor()
		vaultSound("vault_open")
		tellAboard("The vault is open for 60 seconds!", "good", OPEN_OLD)
	else
		tellAboard("Power cell " .. PlaceRules.placedCount(ship) .. " of 3 is in place.", "good")
	end
end

local function claimVault(player: Player, profile)
	local at = now()
	local ok, reason = PlaceRules.claim(ship, player, at)
	if reason == "closed" then
		return
	end
	local reward = if ok then Explore.openVault(profile, at) else nil
	if not reward then
		tell(player, "You emptied this vault less than 30 minutes ago.", "answer")
		return
	end
	Data.changed(player)
	Progress.record(player, "chest", 1, { kind = "vault" })
	tell(player, "+" .. Format.short(reward.coins) .. " Coins and 1 " .. Catalog.materials[reward.material].name, "good")
end

-- Nobody stays behind the shut door: not those who were inside when it closed, and nobody who
-- comes to be there later in some other way.
local function clearVault()
	if PlaceRules.isOpen(ship, now()) then
		return
	end
	local count = 0
	for _, player in Players:GetPlayers() do
		Guard.run("Places: the vault", player, function()
			local position = positionOf(player)
			if position and PlaceRules.inVault(PlaceRules.toLocal(SHIP, plain(position))) then
				count += 1
				local exit = PlaceRules.toWorld(SHIP, PlaceRules.vaultExit(count))
				require(script.Parent.Flight).teleport(player, CFrame.new(exit.x, exit.y, exit.z))
			end
		end)
	end
end

-- Death, a new character, or flying off with it.
local function checkCarrier(player, carrier)
	local centre = Layout.places[SHIP].center
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local position = positionOf(player)
	if character ~= carrier.character or not humanoid or humanoid.Health <= 0 then
		dropCell(player)
	elseif position and (position - Vector3.new(centre.x, centre.y, centre.z)).Magnitude > Layout.places[SHIP].radius + SHIP_LEAVE then
		if dropCell(player) then
			tell(player, "The power cell went back to the ship.", "bad")
		end
	end
end

-- Somebody who arrives between a closing and the reset hears why nothing works.
local function greetArrival(player)
	local position = positionOf(player)
	local here = position ~= nil and PlaceRules.at(plain(position)) == SHIP
	if here and not aboard[player] then
		local spent = PlaceRules.spentFor(ship, now())
		if spent then
			tell(player, "The ship's power is spent. The cells return in " .. minutes(spent) .. ".", nil, math.min(spent, SPENT_OLD))
		end
	end
	aboard[player] = here or nil
end

local function shipEvent(event)
	if event.kind == "expired" then
		hideCarried(event.who)
		tell(event.who, "Too slow: the power cell went back.", "bad")
	elseif event.kind == "closed" then
		clearVault() -- before the leaves turn solid
		moveDoor()
		vaultSound("vault_close")
		local spent = PlaceRules.spentFor(ship, now()) or 0
		tellAboard("The vault is shut. The power cells return in " .. minutes(spent) .. ".", nil, math.min(spent, SPENT_OLD))
	end
end

local function stepShip()
	for player, carrier in carriers do
		Guard.run("Places: a carried cell", player, checkCarrier, player, carrier)
	end
	for _, player in Players:GetPlayers() do
		Guard.run("Places: an arrival at the ship", player, greetArrival, player)
	end
	for _, event in PlaceRules.tick(ship, now()) do
		Guard.run("Places: the ship", event.who, shipEvent, event) -- `tick` tells of each only once
		drawShip()
	end
	clearVault()
	for _, part in CollectionService:GetTagged("ShipSign") do
		drawSign(part) -- the minutes run
	end
end

---------------------------------------------------------------- start
function Places.start()
	Remotes.event("Discovered")
	Remotes.event("Notify")
	Remotes.event("PlaceSound") -- name, Vector3: to those aboard the ship

	onPrompt("PlaceWreck", searchWreck)
	onPrompt("MoonChest", openMoonChest)
	onPrompt("PowerCell", takeCell)
	onPrompt("CellSocket", placeCell)
	onPrompt("VaultClaim", claimVault)
	for tag, draw in DRAWN do
		each(tag, draw)
	end
	each("VaultDoor", drawDoor)
	each("VaultTooth", drawTooth)

	Players.PlayerRemoving:Connect(function(player)
		aboard[player] = nil
		visiting[player] = nil
		dropCell(player)
	end)

	task.spawn(function()
		while true do
			task.wait(STEP)
			for _, player in Players:GetPlayers() do
				Guard.run("Places: a visit", player, visit, player)
			end
			Guard.run("Places: the ship", nil, stepShip)
		end
	end)
end

return Places

-- Server side of mining: node health and respawn, hit validation, rewards and
-- the pickaxe model in the character's hand.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(script.Parent.Data)
local NodeLooks = require(script.Parent.NodeLooks)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local MineRules = require(ReplicatedStorage.Shared.MineRules)
local PickaxeLooks = require(ReplicatedStorage.Shared.PickaxeLooks)
local Rules = require(ReplicatedStorage.Shared.Rules)
local WorldLight = require(ReplicatedStorage.Shared.WorldLight)

local C = Catalog.constants
local COOLDOWN_TOLERANCE = 0.05
local FULL_NOTICE_GAP = 2
local MOSTLY = 0.75

local Mining = {}

-- nodeState[part] = { health, maxHealth, depleted, readyAt, visitors }
-- A node with the attribute ByVisitor ("common", "uncommon", "special", or true for special) pays
-- each player that mineral of their own highest planet. Its health is kept per visitor
-- (visitors[player] = { mineralId, health }), because the minerals differ in health: nobody can
-- wear it down cheaply for somebody else's dearer mineral. A break takes the node away from all
-- until it is back, but uses up only the breaker's work; the others go on where they were.
local nodeState = {}
-- [part] = fn(player, profile): nodes of others, see Mining.shared
local sharedNodes: { [Instance]: any } = {}
local nextAllowed = {} -- [player] = os.clock() time of the next allowed hit
local lastFullNotice = {} -- [player] = os.clock()
local random = Random.new()

-- Node bookkeeping ------------------------------------------------------------

local function nodeKind(node)
	if CollectionService:HasTag(node, "OreNode") then
		return "ore"
	elseif CollectionService:HasTag(node, "EnergyNode") then
		return "energy"
	end
	return nil
end

-- health, respawn seconds (nil, nil when the node's attributes are unusable). The attribute
-- Respawn replaces the mineral's own time.
local function nodeStats(node, kind, mineralId)
	if kind == "energy" then
		return MineRules.health(node:GetAttribute("PlanetId"), nil), C.energyRespawn
	end
	local mineral = Catalog.minerals[mineralId]
	if mineral then
		return mineral.health, node:GetAttribute("Respawn") or mineral.respawn
	end
	return nil, nil
end

local function getState(node)
	local state = nodeState[node]
	if not state then
		state = { health = nil, maxHealth = nil, depleted = false }
		nodeState[node] = state
		node.Destroying:Connect(function()
			nodeState[node] = nil
		end)
	end
	return state
end

local function register(node)
	if node:IsA("BasePart") then
		getState(node)
	end
end

local function deplete(node, state, respawn)
	state.depleted = true
	NodeLooks.hide(node)
	node:SetAttribute("Depleted", true)
	node:SetAttribute("HealthFraction", 0)
	state.readyAt = os.clock() + respawn
	task.delay(respawn, function()
		if nodeState[node] ~= state then
			return
		end
		NodeLooks.show(node)
		state.depleted = false
		state.health = state.maxHealth
		node:SetAttribute("Depleted", false)
		node:SetAttribute("HealthFraction", 1)
	end)
end

-- For nodes that come and go (Finds): 0 and the os.clock() at which it is back for a mined node,
-- else 1. How far somebody has got with it is not told; that work goes with the node.
function Mining.nodeHealth(node): (number, number?)
	local state = nodeState[node]
	if state and state.depleted then
		return 0, state.readyAt
	end
	return 1, nil
end

-- A node that somebody else keeps the health of (StarHeart): each hit that is fair (range, pace, alive) goes to
-- fn(player, profile) and nothing else happens here, neither minerals nor quests. nil: no such node any more.
function Mining.shared(node: BasePart, fn: ((Player, any) -> ())?)
	sharedNodes[node] = fn
end

-- Pickaxe model ---------------------------------------------------------------

local TIER_LOOK = {
	rusty = { Color3.fromRGB(139, 94, 60), Enum.Material.Metal, false },
	iron = { Color3.fromRGB(170, 175, 185), Enum.Material.Metal, false },
	steel = { Color3.fromRGB(110, 150, 200), Enum.Material.Metal, false },
	plasma = { Color3.fromRGB(80, 220, 255), Enum.Material.Neon, true },
	magma_drill = { Color3.fromRGB(255, 110, 40), Enum.Material.Neon, true },
	star_forge = { Color3.fromRGB(255, 225, 120), Enum.Material.Neon, true },
	frost_cutter = { Color3.fromRGB(150, 215, 255), Enum.Material.Neon, true },
	acid_drill = { Color3.fromRGB(120, 255, 90), Enum.Material.Neon, true },
	nova_hammer = { Color3.fromRGB(255, 240, 190), Enum.Material.Neon, true },
}

local function newPart(name, size, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- The imported tool (tools/import_assets.py), already welded to its Handle; nil when not there.
local function storePickaxe(pickaxeId)
	local folder = ReplicatedStorage:FindFirstChild("StoreAssets")
	folder = folder and folder:FindFirstChild("Pickaxes")
	local found = folder and folder:FindFirstChild(PickaxeLooks.model(pickaxeId))
	if not found then
		return nil
	end
	local model = PickaxeLooks.dress(WorldLight.limit(found:Clone()), pickaxeId, { CFrame = CFrame, Vector3 = Vector3, rgb = Color3.fromRGB, neon = Enum.Material.Neon })
	local handle = model:FindFirstChild("Handle")
	if not handle then
		return nil
	end
	model.Name = "Pickaxe"
	return model, handle
end

local function buildPickaxe(pickaxeId)
	local stored, storedHandle = storePickaxe(pickaxeId)
	if stored then
		return stored, storedHandle
	end
	local look = TIER_LOOK[PickaxeLooks.model(pickaxeId)] or TIER_LOOK.rusty
	local headColor, headMaterial, glows = look[1], look[2], look[3]
	local own = PickaxeLooks.lights(pickaxeId)
	if own and glows then
		headColor = Color3.fromRGB(own[1], own[2], own[3])
	end

	local model = Instance.new("Model")
	model.Name = "Pickaxe"

	local handle = newPart("Handle", Vector3.new(0.3, 3, 0.3), Color3.fromRGB(110, 75, 45), Enum.Material.Wood, model)
	handle.CFrame = CFrame.new(0, 0, 0)
	model.PrimaryPart = handle

	local function attach(part, offset)
		part.CFrame = handle.CFrame * offset
		-- no WeldConstraint: it takes a new offset when the grip moves the haft outside the world
		local w = Instance.new("Weld")
		w.Part0 = handle
		w.Part1 = part
		w.C0 = offset
		w.Parent = part
	end

	-- head: a bar across the top of the handle with a pointed wedge at each end
	local bar = newPart("HeadBar", Vector3.new(0.45, 0.45, 1.6), headColor, headMaterial, model)
	attach(bar, CFrame.new(0, 1.4, 0))
	for i, sign in { 1, -1 } do
		local tip = Instance.new("WedgePart")
		tip.Name = "HeadTip" .. i
		tip.Size = Vector3.new(0.45, 0.45, 0.7)
		tip.Color = headColor
		tip.Material = headMaterial
		tip.CanCollide = false
		tip.CanQuery = false
		tip.CanTouch = false
		tip.Massless = true
		tip.Parent = model
		-- wedge slopes toward -Z; flip the second tip to point the other way
		local turn = if sign == 1 then CFrame.Angles(0, math.pi, 0) else CFrame.new()
		attach(tip, CFrame.new(0, 1.4, sign * 1.15) * turn)
	end
	if glows then
		local light = Instance.new("PointLight")
		light.Color = headColor
		light.Range = 8
		light.Brightness = WorldLight.MAX
		light.Parent = bar
	end
	return model, handle
end

-- Carried at the side: the haft lies level through the fist, the head in front and a little raised, the
-- picks up and down. fist is the place for it on the haft, 36% up as in the store's tools, whose
-- Handle is there already; the Handle of our own is the whole haft. MiningPose turns it on from here.
local CARRY = CFrame.Angles(math.rad(-80), 0, 0)
local FIST = CFrame.new(0, -0.42, 0)

local function gripFrames(hand, handle): (CFrame, CFrame)
	local place = hand:FindFirstChild("RightGripAttachment")
	local at = if place and place:IsA("Attachment")
		then place.CFrame.Position
		else Vector3.new(0, if hand.Name == "Right Arm" then -1 else -0.15, 0)
	return CFrame.new(at) * CARRY, if handle.Size.Y > 2 then FIST else CFrame.new()
end

local function attachPickaxe(player)
	local profile = Data.get(player)
	local character = player.Character
	if not profile or not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand then
		return
	end
	local old = character:FindFirstChild("Pickaxe")
	local held = old and old:FindFirstChild("PickaxeGrip", true)
	if held and held.Part0 == hand and character:GetAttribute("Pickaxe") == profile.pickaxe then
		return
	end
	if old then
		old:Destroy()
	end
	local model, handle = buildPickaxe(profile.pickaxe)
	local grip = Instance.new("Weld")
	grip.Name = "PickaxeGrip"
	grip.Part0 = hand
	grip.Part1 = handle
	grip.C0, grip.C1 = gripFrames(hand, handle)
	grip.Parent = handle
	model.Parent = character
	character:SetAttribute("Pickaxe", profile.pickaxe)
end

local function onCharacter(player, character)
	task.spawn(function()
		character:WaitForChild("HumanoidRootPart", 10)
		if not (character:WaitForChild("RightHand", 5) or character:FindFirstChild("Right Arm")) then
			return
		end
		character:SetAttribute("Pickaxe", nil)
		-- the avatar's own body takes the place of the first one right after the spawn, or with another
		-- outfit later; a pickaxe left on the old hand would fall out of the world
		character.ChildAdded:Connect(function(child)
			if child.Name == "RightHand" or child.Name == "Right Arm" then
				task.defer(attachPickaxe, player)
			end
		end)
		attachPickaxe(player)
	end)
end

-- Hits ------------------------------------------------------------------------

local function notifyFull(player, profile)
	local now = os.clock()
	if now - (lastFullNotice[player] or -math.huge) < FULL_NOTICE_GAP then
		return
	end
	lastFullNotice[player] = now
	-- selling hardly helps when most of it is locked
	local locked = Rules.lockedCount(profile) >= Rules.backpackCapacity(profile) * MOSTLY
	local text = "Backpack full. Sell at the Merchant"
	if locked then
		text = if Catalog.backpack.levels[profile.upgrades.backpack + 1]
			then "Backpack full. Get a bigger one at the Upgrade Shop or sell what you keep"
			else "Backpack full. Sell what you keep at the Merchant"
	end
	Remotes.event("Notify"):FireClient(player, text, "bad")
end

local function closestPoint(part, to: Vector3): Vector3
	-- a melted part (MineralShapes) does not lie round its own CFrame
	local middle, half = if part:IsA("UnionOperation") then part.ExtentsCFrame else part.CFrame, part.Size / 2
	local at = middle:PointToObjectSpace(to)
	return middle * Vector3.new(math.clamp(at.X, -half.X, half.X), math.clamp(at.Y, -half.Y, half.Y), math.clamp(at.Z, -half.Z, half.Z))
end

local function handleHit(player, node)
	if typeof(node) ~= "Instance" or not node:IsA("BasePart") or not node:IsDescendantOf(workspace) then
		return
	end
	local kind = nodeKind(node)
	if not kind then
		return
	end
	local profile = Data.get(player)
	local character = player.Character
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not profile or not character or not position then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return
	end
	if character:GetAttribute("Fighting") ~= nil then
		return -- the pickaxe is away in a guardian fight (Fights)
	end
	-- distance to the closest point of the node, so tall nodes do not extend the range
	local distance = (position - closestPoint(node, position)).Magnitude
	if not (distance <= C.mineRange) then
		return
	end
	-- schedule advances by the full cooldown; only the jitter allowance is forgiven
	local now = os.clock()
	local allowedAt = nextAllowed[player] or -math.huge
	if now < allowedAt - COOLDOWN_TOLERANCE then
		return
	end
	-- the others' clients swing this character's pickaxe (MiningController). The spot is rounded, so that
	-- it is sent once for many hits at the same node
	local function swing()
		nextAllowed[player] = math.max(now, allowedAt) + C.mineCooldown
		local spot = closestPoint(node:FindFirstChild("Shape") or node, position) -- on what is seen of it (MineralShapes)
		character:SetAttribute("MineSpot", Vector3.new(math.round(spot.X), math.round(spot.Y * 2) / 2, math.round(spot.Z)))
		character:SetAttribute("MineAt", workspace:GetServerTimeNow())
	end
	if sharedNodes[node] then
		swing()
		sharedNodes[node](player, profile)
		return
	end
	local state = getState(node)
	if state.depleted then
		return
	end
	local planetId, mineralId = MineRules.contents(node, profile)
	if type(planetId) ~= "string" or not profile.unlocked[planetId] then
		return
	end
	local maxHealth, respawn = nodeStats(node, kind, mineralId)
	if not maxHealth then
		return
	end
	if kind == "ore" and Rules.backpackCount(profile) >= Rules.backpackCapacity(profile) then
		notifyFull(player, profile)
		return
	end
	swing()

	local power = Catalog.pickaxes[profile.pickaxe].power
	if node:GetAttribute("ByVisitor") then
		state.visitors = state.visitors or {}
		local mine = state.visitors[player]
		if not mine or mine.mineralId ~= mineralId then
			mine = { mineralId = mineralId, health = maxHealth }
			state.visitors[player] = mine
		end
		mine.health -= power
		if mine.health > 0 then
			-- each visitor has their own, so it is told to nobody else; the others stand in HealthFraction
			Remotes.event("MineHealth"):FireClient(player, node, mine.health / maxHealth)
			return
		end
		state.visitors[player] = nil
	else
		if not state.health then
			state.maxHealth = maxHealth
			state.health = maxHealth
		end
		state.health -= power
		if state.health > 0 then
			node:SetAttribute("HealthFraction", math.clamp(state.health / state.maxHealth, 0, 1))
			return
		end
	end

	-- the node breaks
	state.health = 0
	local lockedNow = false
	local result = { mineralId = nil, gained = 0, fragment = false, energy = 0, planetId = planetId }
	if kind == "ore" then
		local roll = random:NextNumber()
		local forced = workspace:GetAttribute("TestFragmentChance")
		if RunService:IsStudio() and type(forced) == "number" then
			profile.debugged = true -- stays off the leaderboards
			roll = if random:NextNumber() < forced then 0 else roll
		end
		local collected = Rules.collectNode(profile, mineralId, roll, node:GetAttribute("Hidden") == true)
		if collected then
			result.mineralId = mineralId
			result.gained = collected.gained
			result.fragment = collected.fragment
			lockedNow = collected.locked
		end
	else
		Rules.addEnergy(profile, planetId, 1)
		result.energy = 1
	end
	deplete(node, state, respawn)
	Data.changed(player)
	Progress.record(player, "mine", result.gained, { mineralId = mineralId, planetId = planetId })
	Progress.record(player, "energy", result.energy, { planetId = planetId })
	Remotes.event("MineResult"):FireClient(player, result)
	if lockedNow then
		Remotes.event("Notify"):FireClient(player, `"Sell all" keeps {Rules.evolveNeeds(mineralId)} {Catalog.minerals[mineralId].name} to evolve wings`)
	end
end

-- Start -----------------------------------------------------------------------

function Mining.start()
	Remotes.event("MineResult")
	Remotes.event("MineHealth")
	Remotes.event("Notify")
	Remotes.on("MineHit", handleHit)

	for _, tag in { "OreNode", "EnergyNode" } do
		for _, node in CollectionService:GetTagged(tag) do
			register(node)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(register)
	end

	local function watch(player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		nextAllowed[player] = nil
		lastFullNotice[player] = nil
		for _, state in nodeState do
			if state.visitors then
				state.visitors[player] = nil
			end
		end
	end)

	Data.onLoaded(function(player)
		attachPickaxe(player)
	end)
	Data.onChanged(function(player)
		attachPickaxe(player)
	end)
end

return Mining

-- Client side of mining: click or tap a node to swing, hold to keep mining,
-- hit flash, chips and floating result text. The other players' swings are shown too.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(script.Parent.Remotes)
local MineBar = require(script.Parent.MineBar)
local MiningPose = require(script.Parent.MiningPose)
local Sounds = require(script.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local FlightController = require(script.Parent.FlightController)
local Assets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets"))
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalog"))
local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))
local MineRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MineRules"))

local C = Catalog.constants
local player = Players.LocalPlayer

local MiningController = {}

local holding = false
local holdInput = nil -- the InputObject that started the hold
local pointer = Vector2.zero -- screen position as in InputObject.Position (GUI inset excluded)
local mineHit = nil

local function nodeOf(instance)
	local current = instance
	while current and current ~= workspace do
		if CollectionService:HasTag(current, "OreNode") or CollectionService:HasTag(current, "EnergyNode") then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function rootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart"), character
end

-- What is seen of a node (MineralShapes on the server); the node itself where nothing else is drawn.
local function seenOf(node)
	return node:FindFirstChild("Shape") or node
end

-- A melted part (MineralShapes) does not lie round its own CFrame.
local function middleOf(part): CFrame
	return if part:IsA("UnionOperation") then part.ExtentsCFrame else part.CFrame
end

local function closestPoint(part, to: Vector3): Vector3
	local middle = middleOf(part)
	local localPos = middle:PointToObjectSpace(to)
	local half = part.Size / 2
	return middle
		* Vector3.new(
			math.clamp(localPos.X, -half.X, half.X),
			math.clamp(localPos.Y, -half.Y, half.Y),
			math.clamp(localPos.Z, -half.Z, half.Z)
		)
end

-- The same measure as the server's.
local function inRange(node, root): boolean
	return MineRules.distance(node, root.Position) <= C.mineRange
end

-- In a guardian fight the wings are a gun and the pickaxe is away.
local function isFighting(character): boolean
	return character:GetAttribute("Fighting") ~= nil
end

-- The node under a screen position (InputObject.Position convention), however far, or nil.
local function nodeUnder(position: Vector2)
	local camera = workspace.CurrentCamera
	local _, character = rootPart()
	if not camera or not character then
		return nil
	end
	local ray = camera:ScreenPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not hit then
		return nil
	end
	local node = nodeOf(hit.Instance)
	return if node and node:IsA("BasePart") then node else nil
end

-- The one there that can be mined now, or nil.
local function nodeAt(position: Vector2)
	local root, character = rootPart()
	if not root or isFighting(character) then
		return nil
	end
	local node = nodeUnder(position)
	return if node and node:GetAttribute("Depleted") ~= true and inRange(node, root) then node else nil
end

function MiningController.isMiningTarget(position: Vector2): boolean
	return nodeAt(position) ~= nil
end

local function flash(node)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.4
	highlight.OutlineTransparency = 1
	highlight.Parent = node
	highlight.Adornee = seenOf(node) -- one on the node would paint the unseen part and not what hangs under it
	TweenService:Create(highlight, TweenInfo.new(0.15), { FillTransparency = 1 }):Play()
	task.delay(0.2, function()
		highlight:Destroy()
	end)
end

---------------------------------------------------------------- chips
-- Small pieces of the mineral that fly off where the pickaxe lands. Pooled, moved by hand: no physics.
local CHIPS, CHIPS_TOUCH, MOST_CHIPS = 6, 3, 36
local CHIP_SECONDS = 0.55
local chips = {} -- { part, startedAt, from, velocity, spin, size }
local spare = {}
local chipFolder = nil

local function throwChips(at: Vector3, toward: Vector3, color: Color3, neon: boolean)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local out = toward - at
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.yAxis
	if not chipFolder or not chipFolder.Parent then
		chipFolder = Instance.new("Folder")
		chipFolder.Name = "MiningChips"
		chipFolder.Parent = workspace
		table.clear(spare)
	end
	for _ = 1, if UserInputService.TouchEnabled then CHIPS_TOUCH else CHIPS do
		if #chips >= MOST_CHIPS then
			return
		end
		local part = table.remove(spare)
		if not part then
			part = Instance.new("WedgePart")
			part.Name = "Chip"
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
			part.Parent = chipFolder
		end
		part.Color = color
		part.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local size = 0.16 + math.random() * 0.2
		local side = Vector3.new(math.random() - 0.5, math.random() * 0.9, math.random() - 0.5)
		part.Size = Vector3.new(size * 0.6, size, size)
		part.CFrame = CFrame.new(at)
		table.insert(chips, {
			part = part,
			startedAt = os.clock(),
			from = at,
			velocity = out * (5 + math.random() * 5) + side * 14,
			spin = Vector3.new(math.random() * 16 - 8, math.random() * 16 - 8, 0),
			size = part.Size,
		})
	end
end

local AWAY = CFrame.new(0, -4000, 0)

local function stepChips()
	local now = os.clock()
	for i = #chips, 1, -1 do
		local chip = chips[i]
		local t = now - chip.startedAt
		if t >= CHIP_SECONDS or not chip.part.Parent then
			table.remove(chips, i)
			if chip.part.Parent then
				chip.part.CFrame = AWAY
				table.insert(spare, chip.part)
			end
		else
			local at = chip.from + chip.velocity * t - Vector3.new(0, 30 * t * t, 0)
			chip.part.CFrame = CFrame.new(at) * CFrame.Angles(chip.spin.X * t, chip.spin.Y * t, 0)
			chip.part.Size = chip.size * math.min(1, (1 - t / CHIP_SECONDS) * 2.5)
		end
	end
end

-- "+3 Quartz" over the node. line: 1 stands above another one
local function floatText(node, art, text, light, line)
	if node and node.Parent then
		Toasts.rise(node, art, text, { above = node.Size.Y / 2 + 2, line = line, light = light, name = "MiningGain" })
	end
end

local lastTarget = nil
local striking = false -- a swing is on its way to the mineral
local lastFire = -math.huge -- its start
local lastStrike = -math.huge

-- The Star Heart is so large that its foot is reached only from inside the ring on the floor (ArenaBuilder).
local RING_EVERY = 5 -- seconds
local ringAt = -math.huge
local TAP_REACH = 12 -- pixels; a finger that goes further turns the camera
local tapAt: Vector2? = nil -- where the finger went down, while it has not gone further

local function hintRing(position: Vector2)
	local root, character = rootPart()
	if not root or isFighting(character) or Ui.anyOpen() or os.clock() - ringAt < RING_EVERY then
		return
	end
	local node = nodeUnder(position)
	if node and CollectionService:HasTag(node, "StarHeart") and not inRange(node, root) then
		ringAt = os.clock()
		Ui.notify("Step inside the ring to mine")
	end
end

local function tryMine()
	if Ui.anyOpen() or not mineHit then
		return
	end
	-- The pace goes from swing to swing. A long frame can hold a strike up, and the server would refuse
	-- the next one if that came on time: so the strikes must be the cooldown apart as well.
	local now = os.clock()
	if
		striking
		or now - lastFire < C.mineCooldown + 0.03
		or now + MiningPose.STRIKE - lastStrike < C.mineCooldown
	then
		return
	end
	local node = nodeAt(pointer) -- nil in a fight
	if not node then
		return
	end
	local root, character = rootPart()
	striking = true
	lastFire = now
	FlightController.setCruise(false)
	local chest = root.Position + Vector3.new(0, 1, 0)
	local swung = MiningPose.swing(character, closestPoint(seenOf(node), chest))
	-- Everything of the hit comes when the pickaxe lands, the server's part too: a node that breaks must
	-- not be gone before. The hits keep their distance of the cooldown.
	task.delay(MiningPose.STRIKE, function()
		striking = false
		lastStrike = os.clock()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if player.Character ~= character or not node.Parent or not root.Parent or not humanoid or humanoid.Health <= 0 then
			return
		end
		if isFighting(character) or not inRange(node, root) then
			return
		end
		lastTarget = node
		mineHit:FireServer(node)
		MineBar.struck(node)
		-- without a swing (while meditating, which this hit ends) there is nothing to see or hear
		if not swung or node:GetAttribute("Depleted") == true then
			return
		end
		flash(node)
		chest = root.Position + Vector3.new(0, 1, 0)
		throwChips(closestPoint(seenOf(node), chest), chest, node.Color, node.Material == Enum.Material.Neon)
		Sounds.playAt("pickaxe_hit", node.Position)
	end)
end

---------------------------------------------------------------- the other players' swings
local SEEN_WITHIN = 150
local HEARD_WITHIN = 60
local LATE = 1.5 -- seconds after which a hit is old news (a character that streams in)
local OWN_FIRST = 0.6 -- seconds after an own hit in which the others' are silent: the voices are few

-- The node a spot belongs to; it may be broken by this very hit.
local function nodeNear(spot: Vector3)
	local best, distance = nil, 3
	for _, tag in { "OreNode", "EnergyNode" } do
		for _, node in CollectionService:GetTagged(tag) do
			if node:IsA("BasePart") then
				local d = (closestPoint(seenOf(node), spot) - spot).Magnitude -- the server takes the spot from what is seen
				if d < distance then
					best, distance = node, d
				end
			end
		end
	end
	return best
end

local function otherSwings(character: Model)
	local at, spot = character:GetAttribute("MineAt"), character:GetAttribute("MineSpot")
	local root = character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if type(at) ~= "number" or typeof(spot) ~= "Vector3" or not root or not camera or not character:IsDescendantOf(workspace) then
		return
	end
	if workspace:GetServerTimeNow() - at > LATE or (camera.CFrame.Position - root.Position).Magnitude > SEEN_WITHIN then
		return
	end
	if isFighting(character) or not MiningPose.swing(character, spot) then
		return
	end
	task.delay(MiningPose.STRIKE, function()
		local eye = workspace.CurrentCamera
		if not root.Parent or not eye or isFighting(character) then
			return
		end
		local node = nodeNear(spot)
		if node then
			throwChips(spot, root.Position + Vector3.new(0, 1, 0), node.Color, node.Material == Enum.Material.Neon)
		end
		if os.clock() - lastStrike > OWN_FIRST and (eye.CFrame.Position - root.Position).Magnitude < HEARD_WITHIN then
			Sounds.playAt("pickaxe_hit", spot, { volume = 0.45 })
		end
	end)
end

local watched: { [Model]: { RBXScriptConnection } } = {}

local function forget(character: Model)
	local links = watched[character]
	if links then
		watched[character] = nil
		for _, link in links do
			link:Disconnect()
		end
		MiningPose.forget(character)
	end
end

local function watchCharacter(owner: Player, character: Model)
	if watched[character] then
		return
	end
	local links = {}
	watched[character] = links
	table.insert(links, character.Destroying:Connect(function()
		forget(character)
	end))
	MiningPose.watch(character)
	if owner ~= player then
		table.insert(links, character:GetAttributeChangedSignal("MineAt"):Connect(function()
			otherSwings(character)
		end))
	end
end

-- the character last seen of each player, so that an old one's entries do not stay behind
local followed: { [Player]: Model } = {}

local function forgetPlayer(owner: Player)
	local old = followed[owner]
	followed[owner] = nil
	if old then
		forget(old)
	end
end

local function follow(owner: Player, character: Model)
	if followed[owner] ~= character then
		forgetPlayer(owner)
		followed[owner] = character
	end
	watchCharacter(owner, character)
end

local function watchPlayer(owner: Player)
	owner.CharacterAdded:Connect(function(character)
		follow(owner, character)
	end)
	-- one that was too far away to be there yet
	owner:GetPropertyChangedSignal("Character"):Connect(function()
		if owner.Character then
			follow(owner, owner.Character)
		end
	end)
	if owner.Character then
		follow(owner, owner.Character)
	end
end

local function onResult(result)
	local node = lastTarget
	if type(result) ~= "table" or not node then
		return
	end
	MineBar.hide() -- the "+3" rises there
	-- the node that broke is taken to be the one we hit last
	Sounds.playAt("ore_break", node.Position)
	if result.energy and result.energy > 0 then
		floatText(node, "crystal", "+" .. Format.short(result.energy) .. " Energy Crystal", "text", 0)
	elseif result.mineralId then
		local mineral = Catalog.minerals[result.mineralId]
		floatText(node, Assets.items[result.mineralId] or "chest", "+" .. Format.short(result.gained) .. " " .. (mineral and mineral.name or result.mineralId), "text", 0)
	end
	if result.fragment then
		Sounds.play("reward_rare")
		local planet = Catalog.planets[result.planetId]
		local slot = planet and Assets.items[planet.ancientWing]
		floatText(node, slot or "fragment", "Blueprint fragment!", "number", 1)
	end
end

-- An InputObject counts as held only while it is in Begin or Change (a touch can be cancelled without ever
-- reaching InputEnded), as in BlastController.
local function isLive(input): boolean
	local state = input.UserInputState
	return state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
end

local function letGo()
	holding, holdInput, tapAt = false, nil, nil
end

function MiningController.start()
	mineHit = Remotes.event("MineHit")
	Remotes.event("MineResult").OnClientEvent:Connect(onResult)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local at = Vector2.new(input.Position.X, input.Position.Y)
			if holding and isLive(holdInput) and nodeAt(pointer) then
				return -- a second finger does not take over from one that mines
			elseif input.UserInputType == Enum.UserInputType.Touch and not nodeUnder(at) then
				return -- it turns the camera
			end
			holding = true
			holdInput = input
			pointer = at
			tryMine()
			tapAt = if input.UserInputType == Enum.UserInputType.Touch then at else nil
			if not tapAt then
				hintRing(at)
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not holding then
			return
		end
		-- a mouse button hold follows MouseMovement; a touch hold follows only its own finger
		local follows = if holdInput.UserInputType == Enum.UserInputType.Touch
			then input == holdInput
			else input.UserInputType == Enum.UserInputType.MouseMovement
		if follows then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
			if tapAt and (pointer - tapAt).Magnitude > TAP_REACH then
				tapAt = nil
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		-- a mouse button may arrive as another InputObject; touches are the same object
		local mouse = Enum.UserInputType.MouseButton1
		if holding and (input == holdInput or (input.UserInputType == mouse and holdInput.UserInputType == mouse)) then
			local tap = tapAt
			letGo()
			if tap then
				hintRing(tap)
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if holding and not isLive(holdInput) then
			letGo()
		end
		if holding then
			tryMine()
		end
		if #chips > 0 then
			stepChips()
		end
	end)
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(forgetPlayer)
end

return MiningController

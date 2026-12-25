-- Client-side flight: LinearVelocity + AlignOrientation on the HumanoidRootPart.
-- Toggle with F or the Fly hud button. Speed comes from the equipped wing. Cruise (key C or its
-- button) keeps flying where the camera looks. In open space, and near a planet while it
-- is locked, a player who is not flying floats: the same forces hold the character still, so other
-- players see it steady too. Whoever falls off a hidden place floats a little below it.
-- While something blocks flying (a guardian fight) nobody flies, floats or cruises: a flight under way
-- becomes a glide down to the ground, and is a flight again if the block ends before that.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local State = require(script.Parent.State)
local Sounds = require(script.Parent.Sounds)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightRules = require(Shared:WaitForChild("FlightRules"))
local FlockRules = require(Shared:WaitForChild("FlockRules"))
local Rules = require(Shared:WaitForChild("Rules"))
local Layout = require(Shared:WaitForChild("Layout"))
local GunRules = require(Shared:WaitForChild("GunRules"))

local FlightController = {}

local ACCEL_TAU = 0.13 -- seconds; about 95% of full speed after 0.4 s
local DEFAULT_SPEED = 60
local MAX_LEAN = math.rad(55)
local MAX_BANK = math.rad(18)
local FLOOR_REACH = 12 -- studs under the feet: with ground this near one drops onto it instead of floating
local DEEP_REACH = 2000 -- studs under the feet: is there any ground at all to fall onto?
local STAND_REACH = 3 -- a floating player this near above ground lets go and stands on it
local CRUISE_LIFT, CRUISE_CLEAR = 4, 10 -- studs under the feet: cruise climbs below the first, sinks only above the second
-- Flying low by hand: who looks down no more than LOW_LOOK glides along the ground instead of landing on it. The camera
-- stands 16 degrees down when somebody joins, so W right after the take-off would be a landing.
local LOW_LOOK = math.sin(math.rad(25))
local LOW_HEIGHT, LOW_REACH = 4, 10 -- studs under the feet: kept there, and where the way down begins to flatten
local LOW_SECONDS = 0.25 -- the same as a time, for a fast way down
local LOW_AHEAD = 60 -- studs: so far ahead the hills of a land are climbed
local FLOAT_ACCEL = 300 -- studs/s2 beyond gravity: holds the character, but a push still moves it
local PUSH_TAU = 0.4 -- seconds in which a push fades
local HOVER_HEIGHT = 0.5 -- studs up and down
local HOVER_SECONDS = 4
local GLIDE_STEER = 0.5 -- of the flight speed, sideways while gliding down
local GLIDE_STUCK = 0.6 -- seconds a glide may hang on an edge that the ray down the middle misses
local WALL_NOTICE = 4 -- seconds between two messages while somebody pushes against the barrier

local player = Players.LocalPlayer
local flying = false
local floating = false
local cruising = false
local cruiseLeaving: FlightRules.Leaving? = nil -- the place cruise was switched on at, until left
local enabled = true
local blocks: { [string]: boolean } = {} -- the reasons why nobody may fly at the moment
local stuckFor = 0 -- seconds a glide has not come down
local speed = DEFAULT_SPEED

local flyButton: TextButton? = nil
local upButton: TextButton? = nil
local downButton: TextButton? = nil
local cruiseButton: TextButton? = nil
local holdInputs: { [string]: InputObject } = {} -- which finger/mouse press holds each touch button

-- a boost from the server, and how much of it is flown at the moment (1 = none)
local boost: { factor: number, seconds: number, startedAt: number }? = nil
local boostLevel = 1
local flockGoal, flockLevel = 0, 0 -- flying together: what the server grants, and what is flown (FlockUi)

-- objects of the present flight or float
local attachment: Attachment? = nil
local linearVelocity: LinearVelocity? = nil
local align: AlignOrientation? = nil
local stepConnection: RBXScriptConnection? = nil
local deathConnection: RBXScriptConnection? = nil
local activeCharacter: Model? = nil
local velocity = Vector3.zero
local flightStart = 0
local bank = 0
local lean = 0
local facing = Vector3.new(0, 0, -1)
local fallFrom: number? = nil -- the highest the walking player has been since the last ground
local lastPosition: Vector3? = nil

local function isBlocked(): boolean
	return next(blocks) ~= nil
end

local function setButtonText()
	local steering = flying and not isBlocked()
	if flyButton then
		flyButton.Text = if flying then "Land" else "Fly"
	end
	if upButton then
		upButton.Visible = steering
	end
	if downButton then
		downButton.Visible = steering
	end
	if cruiseButton then
		cruiseButton.Visible = steering
		cruiseButton:SetAttribute("On", cruising)
	end
	Ui.setState({ flying = flying }) -- where the buttons stand
end

local function getParts(): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not hrp or not hrp:IsA("BasePart") or not humanoid then
		return nil, nil, nil
	end
	return character, hrp, humanoid
end

local function keyDown(code: Enum.KeyCode): boolean
	return UserInputService:IsKeyDown(code)
end

-- Whether a touch button is held: its InputObject counts only while it is in Begin or Change (a touch can be cancelled
-- without ever reaching InputEnded), as in BlastController.
local function isHeld(id: string): boolean
	local input = holdInputs[id]
	if input and input.UserInputState ~= Enum.UserInputState.Begin and input.UserInputState ~= Enum.UserInputState.Change then
		holdInputs[id] = nil
	end
	return holdInputs[id] ~= nil
end

-- Returns forward, right, up inputs in [-1, 1].
local function readInput(humanoid: Humanoid, camera: Camera): (number, number, number)
	local forward, right, up = 0, 0, 0
	if not UserInputService:GetFocusedTextBox() then
		if keyDown(Enum.KeyCode.W) then forward += 1 end
		if keyDown(Enum.KeyCode.S) then forward -= 1 end
		if keyDown(Enum.KeyCode.D) then right += 1 end
		if keyDown(Enum.KeyCode.A) then right -= 1 end
		if keyDown(Enum.KeyCode.Space) then up += 1 end
		if keyDown(Enum.KeyCode.LeftControl) then up -= 1 end
	end
	if forward == 0 and right == 0 then
		-- thumbstick, gamepad stick, touch: the Humanoid's MoveDirection is camera relative and flat
		local md = humanoid.MoveDirection
		if md.Magnitude > 0.05 then
			local look = camera.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude < 1e-3 then
				flatLook = Vector3.new(camera.CFrame.UpVector.X, 0, camera.CFrame.UpVector.Z)
			end
			flatLook = flatLook.Unit
			local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X) -- right of flatLook
			forward = md:Dot(flatLook)
			right = md:Dot(flatRight)
		end
	end
	if UserInputService.GamepadEnabled then
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) then up += 1 end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB) then up -= 1 end
	end
	if isHeld("flyUp") then up += 1 end
	if isHeld("flyDown") then up -= 1 end
	return math.clamp(forward, -1, 1), math.clamp(right, -1, 1), math.clamp(up, -1, 1)
end

local function clearHolds()
	table.clear(holdInputs)
end

---------------------------------------------------------------- ground
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

-- Is the part one of a player's character?
local function ofPlayer(part: Instance): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if Players:GetPlayerFromCharacter(model) then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local R6_LEGS = 2 -- an R6 Humanoid's HipHeight leaves its legs out

-- How far the feet are under the middle of the root part.
local function feetOf(hrp: BasePart, humanoid: Humanoid): number
	return humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEGS else 0) + hrp.Size.Y / 2
end

-- Ground that can carry the character within `reach` studs under the feet, and how far under them it is. Other players
-- are no ground; the ray's list of characters is made again only when it meets one who is not in it.
local groundFor: Model? = nil
local function floorBelow(character: Model, hrp: BasePart, humanoid: Humanoid, reach: number): (RaycastResult?, number)
	if groundFor ~= character then
		groundFor = character
		groundParams.FilterDescendantsInstances = { character }
	end
	local feet = feetOf(hrp, humanoid)
	local down = Vector3.new(0, -(feet + reach), 0)
	local hit = workspace:Raycast(hrp.Position, down, groundParams)
	if hit and ofPlayer(hit.Instance) then
		local characters = { character }
		for _, other in Players:GetPlayers() do
			if other ~= player and other.Character then
				table.insert(characters, other.Character)
			end
		end
		groundParams.FilterDescendantsInstances = characters
		hit = workspace:Raycast(hrp.Position, down, groundParams)
	end
	return hit, if hit then hit.Distance - feet else math.huge
end

local function floorWithin(character: Model, hrp: BasePart, humanoid: Humanoid, reach: number): boolean
	return (floorBelow(character, hrp, humanoid, reach)) ~= nil
end

---------------------------------------------------------------- barrier of a locked planet
local function unlockedPlanets(): { [string]: boolean }?
	local profile = State.get()
	return if profile then profile.unlocked or {} else nil
end

-- The barrier as a wall: answers `moving` without the part that would lead through it, more and more
-- as it comes near. Without this the server would throw the player back again and again. `wanted` is
-- where the player steers: whoever pushes against the wall is told why it is there.
local wallNoticeAt = -math.huge
local function holdAtBarrier(position: Vector3, moving: Vector3, wanted: Vector3, dt: number): Vector3
	local lockedId = FlightRules.barrierAt(position.X, position.Z, unlockedPlanets())
	if not lockedId then
		return moving
	end
	local center = Layout.places[lockedId].center
	local toMiddle = Vector3.new(center.x, center.y, center.z) - position
	local away = toMiddle.Magnitude
	if away < 1 then
		return moving
	end
	local inward = toMiddle / away
	local most = math.max(FlightRules.wallSpeed(lockedId, away, dt), -speed)
	local excess = moving:Dot(inward) - most
	if excess <= 0 then
		return moving
	end
	if away < FlightRules.wall(lockedId) + 5 and wanted:Dot(inward) > speed / 4 and os.clock() - wallNoticeAt >= WALL_NOTICE then
		wallNoticeAt = os.clock()
		Ui.notify(FlightRules.barrierNotice(lockedId), "bad")
	end
	return moving - inward * excess
end

---------------------------------------------------------------- forces and floating
local function mayFloatAt(position: Vector3): boolean
	return FlightRules.mayFloat(position.X, position.Z, unlockedPlanets())
end

local function hiddenAt(position: Vector3): boolean
	return FlightRules.nearHidden(position.X, position.Z)
end

-- True if the character would float here once it is not flying.
local function canFloat(character: Model, hrp: BasePart, humanoid: Humanoid): boolean
	-- on the edge of a rock the ray below misses it, but the Humanoid knows (not while flying or
	-- floating: it does not look at the floor then)
	local standing = not flying and not floating and humanoid.FloorMaterial ~= Enum.Material.Air
	if standing or humanoid.Health <= 0 then
		return false
	elseif mayFloatAt(hrp.Position) then
		return not floorWithin(character, hrp, humanoid, FLOOR_REACH)
	end
	local fallen = flying or floating or (fallFrom ~= nil and fallFrom - hrp.Position.Y >= FlightRules.FALL)
	return fallen and hiddenAt(hrp.Position) and not floorWithin(character, hrp, humanoid, DEEP_REACH)
end

-- Takes the character over from the Humanoid, at rest.
local function attachForces(character: Model, hrp: BasePart, humanoid: Humanoid, maxForce: number)
	activeCharacter = character
	attachment = Instance.new("Attachment")
	attachment.Name = "FlightAttachment"
	attachment.Parent = hrp

	local lv = Instance.new("LinearVelocity")
	lv.Name = "FlightVelocity"
	lv.Attachment0 = attachment
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = maxForce
	lv.VectorVelocity = Vector3.zero
	lv.Parent = hrp
	linearVelocity = lv

	local ao = Instance.new("AlignOrientation")
	ao.Name = "FlightOrientation"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = attachment
	ao.RigidityEnabled = false
	ao.MaxTorque = math.huge
	ao.MaxAngularVelocity = math.huge
	ao.Responsiveness = 30
	ao.CFrame = hrp.CFrame.Rotation
	ao.Parent = hrp
	align = ao

	humanoid.PlatformStand = true
	humanoid.AutoRotate = false
	local look = hrp.CFrame.LookVector
	facing = Vector3.new(look.X, 0, look.Z)
	if facing.Magnitude < 1e-3 then
		facing = Vector3.new(0, 0, -1)
	end
	facing = facing.Unit
	velocity = Vector3.zero
	hrp.AssemblyLinearVelocity = Vector3.zero
end

local function releaseForces()
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	if deathConnection then
		deathConnection:Disconnect()
		deathConnection = nil
	end
	activeCharacter = nil
	for _, inst in { linearVelocity, align, attachment } do
		if inst then
			inst:Destroy()
		end
	end
	linearVelocity, align, attachment = nil, nil, nil
	velocity = Vector3.zero
	bank, lean = 0, 0
end

-- Gives the character back to the Humanoid, upright, keeping its heading and position.
local function standUp(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		local look = hrp.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then
			flat = facing
		end
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
	if humanoid then
		humanoid.PlatformStand = false
		humanoid.AutoRotate = true
		if humanoid.Health > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end
end

-- Turns `facing` toward where the camera looks.
local function faceCamera(camera: Camera, dt: number)
	local look = camera.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 1e-3 then
		facing = facing:Lerp(flatLook.Unit, math.min(1, dt * 6))
		if facing.Magnitude < 1e-3 then
			facing = flatLook.Unit
		end
		facing = facing.Unit
	end
end

local function endFloat(restore: boolean)
	if not floating then
		return
	end
	local character = activeCharacter
	floating = false
	releaseForces()
	if restore and character then
		standUp(character)
	end
end

local floatTime = 0
local hover = Vector3.zero -- the part of the last commanded velocity that is not a push

local function stepFloat(dt: number)
	local character, hrp, humanoid = getParts()
	if not character or not hrp or not humanoid or character ~= activeCharacter or humanoid.Health <= 0 then
		endFloat(false)
		return
	end
	-- Pushed or teleported to a place, or the planet was bought: gravity as usual, if there is ground to
	-- fall onto. Beside the place it would be a fall into the void. At the rim of a wreck this cannot go
	-- to and fro: floating starts again only FALL studs further down.
	if not mayFloatAt(hrp.Position) and floorWithin(character, hrp, humanoid, DEEP_REACH) then
		endFloat(true)
		return
	end
	-- Ground has come under the feet (a teleport onto a deck, a push onto a rock). Well below
	-- FLOOR_REACH, so floating does not start again on the way down.
	if floorWithin(character, hrp, humanoid, STAND_REACH) then
		endFloat(true)
		return
	end
	if not linearVelocity or not align then
		return
	end
	-- only a velocity is held, never a position, so a push or a teleport by the server stands
	local push = (hrp.AssemblyLinearVelocity - hover) * math.exp(-dt / PUSH_TAU)
	if push.Magnitude < 0.2 then
		push = Vector3.zero
	end
	floatTime += dt
	if GuiService.ReducedMotionEnabled then
		hover = Vector3.zero
	else
		local rate = 2 * math.pi / HOVER_SECONDS
		hover = Vector3.new(0, HOVER_HEIGHT * rate * math.cos(rate * floatTime), 0)
	end
	local moving = holdAtBarrier(hrp.Position, push + hover, Vector3.zero, dt)
	hover = moving - push -- what the wall took away is no push either
	linearVelocity.VectorVelocity = moving
	local camera = workspace.CurrentCamera
	if camera then
		faceCamera(camera, dt)
	end
	align.CFrame = CFrame.lookAt(Vector3.zero, facing)
end

local function beginFloat(character: Model, hrp: BasePart, humanoid: Humanoid)
	attachForces(character, hrp, humanoid, hrp.AssemblyMass * (workspace.Gravity + FLOAT_ACCEL))
	floating = true
	fallFrom = nil
	floatTime = 0
	hover = Vector3.zero
	deathConnection = humanoid.Died:Connect(function()
		endFloat(false)
	end)
	stepConnection = RunService.Heartbeat:Connect(stepFloat)
end

-- Whoever falls in open space (walked off a rock, came back there after a defeat) or off a hidden
-- place starts to float.
local function watchFalling()
	if flying or floating then
		return
	end
	if isBlocked() then
		fallFrom = nil
		return
	end
	local character, hrp, humanoid = getParts()
	if not character or not hrp or not humanoid then
		return
	end
	local y = hrp.Position.Y
	fallFrom = if humanoid.FloorMaterial ~= Enum.Material.Air then y else math.max(fallFrom or y, y)
	if canFloat(character, hrp, humanoid) then
		beginFloat(character, hrp, humanoid)
	end
end

---------------------------------------------------------------- flight
local function cleanup(restore: boolean)
	clearHolds()
	local character = activeCharacter
	local current, hrp, humanoid = getParts()
	local floats = not isBlocked() and current == character and hrp and humanoid and canFloat(character :: Model, hrp, humanoid)
	flying = false
	cruising = false
	cruiseLeaving = nil
	releaseForces()
	if restore and character then
		if floats and hrp and humanoid then
			beginFloat(character, hrp, humanoid)
		else
			standUp(character)
		end
	end
	Sounds.loop("wing_flap").stop(0.4)
	setButtonText()
end

function FlightController.isFlying(): boolean
	return flying
end

function FlightController.isFloating(): boolean
	return floating
end

-- True if the player is in open space with no ground below, flying or not.
function FlightController.isOverOpenSpace(): boolean
	local character, hrp, humanoid = getParts()
	if not character or not hrp or not humanoid then
		return false
	end
	return canFloat(character, hrp, humanoid) or (floating and not floorWithin(character, hrp, humanoid, FLOOR_REACH))
end

-- Cruise works only in flight. Landing, mining, a fight, a teleport and coming near a place end it.
function FlightController.setCruise(on: boolean)
	on = on and flying and not isBlocked()
	if on == cruising then
		return
	end
	cruising = on
	cruiseLeaving = nil
	if on then
		local _, hrp = getParts()
		if hrp then
			local position = hrp.Position
			cruiseLeaving = FlightRules.startCruise(position.X, position.Y, position.Z, unlockedPlanets())
		end
	end
	setButtonText()
end

-- How much faster the server lets this player fly beside others; its speed check does not listen to this copy.
function FlightController.setFlock(level: number)
	flockGoal = math.clamp(level, 0, FlockRules.MOST)
end

-- A flying or floating player goes on toward `look` (flat, length 1), e.g. out of a portal.
function FlightController.face(look: Vector3)
	facing = look
	velocity = look * velocity.Magnitude
	bank = 0
end

function FlightController.stop()
	if flying then
		cleanup(true)
	end
end

-- Ends cruise after a teleport and on coming near a place.
local function checkCruise(position: Vector3, dt: number)
	if not cruising then
		return
	end
	local moved = if lastPosition then (position - lastPosition).Magnitude else 0
	local arrived
	arrived, cruiseLeaving = FlightRules.cruiseArrived(cruiseLeaving, position.X, position.Y, position.Z, dt, unlockedPlanets())
	if arrived or FlightRules.jumped(moved, FlockRules.speed(speed, math.max(boostLevel, FlightRules.PULL), flockLevel), dt) then
		FlightController.setCruise(false)
	end
end

-- `dir` for somebody who flies by hand and does not mean to land: near the ground the way down flattens until the feet are
-- LOW_HEIGHT over it, along a slope as well, and a hill right ahead is climbed, unless the way leads into a tunnel. The station is
-- ground from rim to rim for who comes over it: between the deck and the plots there is none. Never steeper than it can be flown.
local function glideLow(character: Model, hrp: BasePart, humanoid: Humanoid, dir: Vector3): Vector3
	local flat = Vector3.new(dir.X, 0, dir.Z)
	local along = flat.Magnitude
	if along < 1e-3 then
		return dir
	end
	local way, at = flat / along, hrp.Position
	local least = FlightRules.climb(at.X, at.Y, at.Z, way.X, way.Z, LOW_AHEAD)
	least = if least > 0 and not FlightRules.entersTunnel(at.X, at.Y, at.Z, way.X, way.Z) then least else -math.huge
	local reach = math.max(LOW_REACH, -velocity.Y * LOW_SECONDS)
	local hit, height = floorBelow(character, hrp, humanoid, reach)
	local overDeck = at.Y - feetOf(hrp, humanoid) - Layout.station.deckTopY
	local onStation = overDeck >= 0 and overDeck < math.min(reach, height) and Layout.placeNear({ x = at.X, z = at.Z }, 0) == "station"
	if onStation then
		height = overDeck
	end
	if hit or onStation then
		local normal = if hit and not onStation then hit.Normal else Vector3.yAxis
		local slope = if normal.Y > 0.3 then -(normal.X * way.X + normal.Z * way.Z) / normal.Y else 0
		least = math.max(least, slope + (LOW_HEIGHT - height) / (reach - LOW_HEIGHT) * LOW_LOOK / math.sqrt(1 - LOW_LOOK ^ 2))
	end
	return Vector3.new(dir.X, math.max(dir.Y, math.min(least, 2) * along), dir.Z)
end

-- One frame of the way down while flying is blocked: upright, turned where the camera looks, with some
-- steering. Only a velocity is held, so a teleport by the server stands. Ends on the ground.
local function stepGlide(dt: number, character: Model, hrp: BasePart, humanoid: Humanoid, camera: Camera)
	local forward, right = readInput(humanoid, camera)
	local look, side = camera.CFrame.LookVector, camera.CFrame.RightVector
	local flatLook, flatSide = Vector3.new(look.X, 0, look.Z), Vector3.new(side.X, 0, side.Z)
	local steer = Vector3.zero
	if flatLook.Magnitude > 1e-3 then
		steer += flatLook.Unit * forward
	end
	if flatSide.Magnitude > 1e-3 then
		steer += flatSide.Unit * right
	end
	if steer.Magnitude > 1 then
		steer = steer.Unit
	end
	local target = steer * speed * GLIDE_STEER - Vector3.yAxis * GunRules.GLIDE
	velocity = velocity:Lerp(target, 1 - math.exp(-dt / ACCEL_TAU))
	velocity = holdAtBarrier(hrp.Position, velocity, target, dt)
	stuckFor = if hrp.AssemblyLinearVelocity.Y > -GunRules.GLIDE / 4 then stuckFor + dt else 0
	if floorWithin(character, hrp, humanoid, 1.5) or stuckFor > GLIDE_STUCK then
		cleanup(true)
		return
	end
	;(linearVelocity :: LinearVelocity).VectorVelocity = velocity
	faceCamera(camera, dt)
	lean += -lean * math.min(1, dt * 6)
	bank += -bank * math.min(1, dt * 5)
	;(align :: AlignOrientation).CFrame = CFrame.lookAt(Vector3.zero, facing) * CFrame.Angles(-lean, 0, bank)
end

local function step(dt: number)
	local character, hrp, humanoid = getParts()
	if not character or not hrp or not humanoid or character ~= activeCharacter or humanoid.Health <= 0 then
		cleanup(character == activeCharacter and character ~= nil)
		return
	end
	local camera = workspace.CurrentCamera
	if not camera or not linearVelocity or not align then
		return
	end

	if isBlocked() then
		lastPosition = hrp.Position
		stepGlide(dt, character, hrp, humanoid, camera)
		return
	end

	checkCruise(hrp.Position, dt)
	lastPosition = hrp.Position

	local forward, right, vertical = readInput(humanoid, camera)
	if cruising then
		forward = 1
	end
	if boost then
		local elapsed = os.clock() - boost.startedAt
		boostLevel = FlightRules.stepBoost(boostLevel, boost.factor, boost.seconds, elapsed, dt)
		if elapsed > boost.seconds then
			boost, boostLevel = nil, 1
		end
	end
	flockLevel = FlockRules.step(flockLevel, flockGoal, dt)
	local cf = camera.CFrame
	local dir = cf.LookVector * forward + cf.RightVector * right + Vector3.yAxis * vertical
	if cruising and vertical >= 0 and dir.Y < 0 and floorWithin(character, hrp, humanoid, CRUISE_CLEAR) then
		-- the camera normally looks down a little: that must not end a cruise at the pad it starts from
		dir = Vector3.new(dir.X, if floorWithin(character, hrp, humanoid, CRUISE_LIFT) then 0.25 else 0, dir.Z)
	end
	-- it is the look that counts, not the way: with D held as well the same look leads down less steeply
	local low = not cruising and vertical >= 0 and cf.LookVector.Y * forward >= -LOW_LOOK * math.abs(forward)
	if low then
		dir = glideLow(character, hrp, humanoid, dir)
	end
	local factor = boostLevel
	if cruising then
		-- toward and away from a wide land it goes faster, and over the land it takes the hills
		factor = math.max(factor, FlightRules.pull(hrp.Position.X, hrp.Position.Z, unlockedPlanets()))
		local flat = Vector3.new(dir.X, 0, dir.Z)
		if vertical >= 0 and flat.Magnitude > 0.1 then
			local up = FlightRules.climb(hrp.Position.X, hrp.Position.Y, hrp.Position.Z, flat.X / flat.Magnitude, flat.Z / flat.Magnitude)
			dir = Vector3.new(dir.X, math.max(dir.Y, math.min(up, 2) * flat.Magnitude), dir.Z)
		end
	end
	if dir.Magnitude > 1 then
		dir = dir.Unit
	end
	local target = dir * FlockRules.speed(speed, factor, flockLevel)
	local alpha = 1 - math.exp(-dt / ACCEL_TAU)
	velocity = velocity:Lerp(target, alpha)
	velocity = holdAtBarrier(hrp.Position, velocity, target, dt)
	linearVelocity.VectorVelocity = velocity

	-- landing: descending close to the ground ends flight; in a cruise and flying low only with the key or button for it
	if os.clock() - flightStart > 0.5 and (vertical < 0 or (velocity.Y < -2 and not cruising and not low)) then
		if floorWithin(character, hrp, humanoid, 1.5) then
			cleanup(true)
			return
		end
	end

	-- orientation: face the direction of travel (flat), lean forward with speed, bank when steering
	local flatVel = Vector3.new(velocity.X, 0, velocity.Z)
	if flatVel.Magnitude > 3 then
		facing = flatVel.Unit
	else
		faceCamera(camera, dt)
	end
	local leanTarget = math.clamp(flatVel.Magnitude / math.max(speed, 1), 0, 1) * MAX_LEAN
	lean += (leanTarget - lean) * math.min(1, dt * 6)
	local bankTarget = -right * MAX_BANK * math.clamp(flatVel.Magnitude / math.max(speed, 1), 0, 1)
	bank += (bankTarget - bank) * math.min(1, dt * 5)
	align.CFrame = CFrame.lookAt(Vector3.zero, facing) * CFrame.Angles(-lean, 0, bank)
end

local function beginFlight()
	if flying or not enabled or isBlocked() then
		return
	end
	local character, hrp, humanoid = getParts()
	if not character or not hrp or not humanoid or humanoid.Health <= 0 then
		return
	end
	endFloat(false)
	clearHolds()
	attachForces(character, hrp, humanoid, math.huge)
	lastPosition = nil
	boostLevel, flockLevel = 1, 0

	flying = true
	fallFrom = nil
	flightStart = os.clock()
	deathConnection = humanoid.Died:Connect(function()
		cleanup(false)
	end)
	stepConnection = RunService.Heartbeat:Connect(step)
	Sounds.loop("wing_flap").start(0.5)
	setButtonText()
end

local function updateFlyButton()
	if flyButton then
		flyButton:SetAttribute("Off", not enabled or isBlocked())
	end
end

function FlightController.setEnabled(value: boolean)
	enabled = value
	if not value then
		FlightController.stop()
	end
	updateFlyButton()
end

-- While any reason is on nobody flies, floats or cruises here. Each reason counts once, however often
-- it is given, so two that overlap do not end each other.
function FlightController.block(reason: string, on: boolean)
	local before = isBlocked()
	blocks[reason] = if on then true else nil
	if isBlocked() == before then
		return
	end
	stuckFor = 0
	if on then
		cruising, cruiseLeaving = false, nil
		clearHolds()
		endFloat(true)
	elseif flying then
		lastPosition = nil
		flightStart = os.clock() -- the way down is over: do not take its speed for a landing
	end
	if flying then
		if on then
			Sounds.loop("wing_flap").stop(0.4)
		else
			Sounds.loop("wing_flap").start(0.5)
		end
	end
	setButtonText()
	updateFlyButton()
end

local function toggle()
	if isBlocked() then
		return
	end
	if flying then
		FlightController.stop()
	else
		beginFlight()
	end
end

local function toggleCruise()
	FlightController.setCruise(not cruising)
end

local function holdButton(id: string, text: string): TextButton
	local b = Ui.hudButton(id, text, function() end)
	b.Visible = false
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdInputs[id] = input
		end
	end)
	-- the button may be hidden under the finger (landing hides it), so also watch the global release
	b.InputEnded:Connect(function(input)
		if holdInputs[id] == input then
			holdInputs[id] = nil
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if holdInputs[id] == input then
			holdInputs[id] = nil
		end
	end)
	return b
end

-- The character is gone or replaced: nothing of the old one is put back.
local function dropCharacter()
	endFloat(false)
	if flying then
		cleanup(false)
	end
	clearHolds()
	fallFrom = nil
	boost, boostLevel = nil, 1
end

local function onBoost(factor: any, seconds: any)
	-- the server's own numbers; its speed check does not listen to this copy
	if type(factor) ~= "number" or type(seconds) ~= "number" then
		return
	end
	boost = { factor = factor, seconds = seconds, startedAt = os.clock() }
end

function FlightController.start()
	flyButton = Ui.hudButton("fly", "Fly", toggle)
	cruiseButton = Ui.hudButton("cruise", "Boost", toggleCruise)
	if UserInputService.TouchEnabled then
		upButton = holdButton("flyUp", "Up")
		downButton = holdButton("flyDown", "Down")
	end
	setButtonText()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F then
			toggle()
		elseif input.KeyCode == Enum.KeyCode.C then
			toggleCruise()
		end
	end)

	State.onChange(function(profile)
		local wing = Rules.findWing(profile, profile.equippedWing)
		if wing then
			speed = Rules.wingStats(wing).speed
		end
	end)

	player.CharacterAdded:Connect(dropCharacter)
	player.CharacterRemoving:Connect(dropCharacter)
	RunService.Heartbeat:Connect(watchFalling)
	-- last, because it waits for the server's remote
	Remotes.event("Boost").OnClientEvent:Connect(onBoost)
end

return FlightController

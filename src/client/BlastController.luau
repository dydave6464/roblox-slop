-- The own player's shots in a guardian fight: aim, hold to fire, rhythm. Mouse: hold it, toward the
-- pointer. Touch: the fire button of GunUi (press, release) toward the middle of the screen, with some
-- help near the guardian; touches on the world never fire. The own shot shows at once (GunFx), the
-- server decides what it hits. Other players' shots come from BlastFx.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local GunFx = require(script.Parent.GunFx)
local MiningController = require(script.Parent.MiningController)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local GunRules = require(Shared:WaitForChild("GunRules"))

local C = Catalog.constants
local player = Players.LocalPlayer

local AIM_RANGE = 500
local AIM_FALLBACK = 300
local AIM_HELP = 12 -- degrees around the guardian, at the middle of the screen
-- Seconds a shot may come before it is due, so that whole frames do not slow the fast guns down. Well
-- under what the server forgives (Boss: BLAST_TOLERANCE), for the way there is not even either.
local EARLY = 0.01
-- Two changes asked for faster than this may be spread out by the server (Fights: SELECT_GAP).
local HASTY = 0.15
local ANSWER = 1 -- seconds in which the weapon that was asked for arrives

local BlastController = {}

local holdInput = nil -- the InputObject that holds fire: the mouse button, or a finger on the button
local holdFromButton = false
local holdStep = nil -- runs while fire is held
local touchMode = false -- true while touch is the input type in use
local pointer = Vector2.zero -- of the held mouse, as in InputObject.Position
local blastRemote = nil
local due: number? = nil -- when the next shot may go, whatever gun it comes from
local readyAt = 0 -- no shot before this, while the gun forms or the weapon changes
local pausedAt: number? = nil -- the last call of pause
local answerUntil = 0 -- a change that arrives before this has had its pause already
local fireListeners, hitListeners = {}, {}

local function tell(listeners, ...)
	for _, listener in listeners do
		task.spawn(listener, ...)
	end
end

-- fn(gunId, target): after each own shot.
function BlastController.onFire(fn)
	table.insert(fireListeners, fn)
end

-- fn({ planetId, damage, position, count }): when own shots have hit, at most 10 times a second.
function BlastController.onHit(fn)
	table.insert(hitListeners, fn)
end

local function isFighting(): boolean
	-- required here, not at the top: it uses this module too
	return require(script.Parent.FightController).isFighting()
end

local function rootPart()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, character
	end
	return nil, character
end

---------------------------------------------------------------- aim
local function plain(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

local function atMiddle(): boolean
	return touchMode or holdFromButton
end

-- The point of the screen aimed at, in pixels of the whole view (with the game's top bar). nil without a
-- camera.
function BlastController.screenAim(): Vector2?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	return if atMiddle() then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
end

-- The point in the world aimed at: under the pointer, or with touch in the middle of the screen, where
-- the guardian's middle counts as soon as it is near. nil without a camera.
function BlastController.aim(): Vector3?
	local camera = workspace.CurrentCamera
	local at = BlastController.screenAim()
	if not camera or not at then
		return nil
	end
	local ray = camera:ViewportPointToRay(at.X, at.Y)
	if atMiddle() then
		local character = player.Character
		-- of the middles that are near enough (the Leviathan has several) the nearest one
		local best, closest = nil, -math.huge
		for _, ball in GunFx.balls(character and character:GetAttribute("Fighting")) do
			local way = ball.pos - ray.Origin
			local near = if way.Magnitude > 0 then ray.Direction.Unit:Dot(way.Unit) else 1
			if near > closest and GunRules.assist(plain(ray.Direction), plain(way), AIM_HELP) then
				best, closest = ball.pos, near
			end
		end
		if best then
			return best
		end
	end
	local hit = GunFx.cast(ray.Origin, ray.Direction * AIM_RANGE)
	return if hit then hit.Position else ray.Origin + ray.Direction * AIM_FALLBACK
end

---------------------------------------------------------------- fire
local function tryFire()
	local now = os.clock()
	if now < readyAt or not blastRemote or Ui.anyOpen() or not isFighting() or GunFx.isRolling(player.Character) then
		return
	end
	local root, character = rootPart()
	local wingType = character and character:GetAttribute("GunWing")
	if not root or type(wingType) ~= "string" then
		return
	end
	local gunId = GunRules.gunOf(wingType)
	local interval = GunRules.guns[gunId].interval
	local may, scheduled = GunRules.mayFire(due and due - interval, gunId, now, EARLY)
	if not may or (not holdFromButton and MiningController.isMiningTarget(pointer)) then
		return
	end
	local target = BlastController.aim()
	if not target or (target - root.Position).Magnitude < 1 then
		return
	end
	-- as on the server: a shot costs the interval of its gun, also when another one comes next
	due = scheduled + interval
	blastRemote:FireServer(target)
	GunFx.shot(gunId, wingType, character:GetAttribute("GunMutation"), root.Position, (target - root.Position).Unit, character, true)
	tell(fireListeners, gunId, target)
end

-- No shot for so many seconds: for a change of the weapon, called when it is asked for. The server's own
-- pause begins when the request arrives, and a shot takes as long to get there as the request did, so
-- this one is enough and the answer brings no other. Only after hasty changes it does, for the server
-- may have made the last one later. A burst under way ends, as it does there.
function BlastController.pause(seconds: number)
	local now = os.clock()
	local hasty = pausedAt ~= nil and now - pausedAt < HASTY
	pausedAt = now
	answerUntil = if hasty then 0 else now + ANSWER
	readyAt = math.max(readyAt, now + seconds)
	if player.Character then
		GunFx.endBursts(player.Character)
	end
end

-- The pause after a change nobody asked for with `pause` (a wing evolved or sold). The server shows the
-- weapon as attributes; putting the first one into the hands is no change. But when a fight begins, the
-- wings turn into the gun first; the server does not ask for that wait.
local function watchWeapon(character)
	local held, fights = nil, character:GetAttribute("Fighting") ~= nil
	character:GetAttributeChangedSignal("Fighting"):Connect(function()
		local before = fights
		fights = character:GetAttribute("Fighting") ~= nil
		if fights and not before then
			readyAt = math.max(readyAt, os.clock() + GunRules.FORM)
		end
	end)
	local function look()
		local wingType, slot = character:GetAttribute("GunWing"), character:GetAttribute("GunSlot")
		local now = if wingType and slot then slot .. " " .. wingType else nil
		if held and now and now ~= held and os.clock() >= answerUntil then
			readyAt = math.max(readyAt, os.clock() + GunRules.SWITCH)
		end
		held = now
	end
	character:GetAttributeChangedSignal("GunWing"):Connect(look)
	character:GetAttributeChangedSignal("GunSlot"):Connect(look)
	look()
end

---------------------------------------------------------------- hold
-- An InputObject counts as held only while it is in Begin or Change (a touch can be
-- cancelled without ever reaching InputEnded).
local function isLive(input)
	local state = input.UserInputState
	return state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
end

local function letGo()
	holdInput = nil
	holdFromButton = false
	if holdStep then
		holdStep:Disconnect()
		holdStep = nil
	end
end

local function startHold(input, fromButton)
	if holdInput and isLive(holdInput) then
		return -- a second finger does not take over
	end
	letGo()
	holdInput = input
	holdFromButton = fromButton
	holdStep = RunService.Heartbeat:Connect(function()
		if holdInput and isLive(holdInput) then
			tryFire()
		else
			letGo()
		end
	end)
	tryFire()
end

local function releaseIfHeldBy(input)
	if not holdInput then
		return
	end
	-- a mouse button may arrive as another InputObject; touches are the same object
	local mouse = Enum.UserInputType.MouseButton1
	if input == holdInput or (input.UserInputType == mouse and holdInput.UserInputType == mouse) then
		letGo()
	end
end

-- For the fire button: fire while `input` is held, toward the middle of the screen.
function BlastController.press(input: InputObject)
	startHold(input, true)
end

function BlastController.release(input: InputObject)
	releaseIfHeldBy(input)
end

local function noteInputType(inputType)
	if inputType == Enum.UserInputType.Touch then
		touchMode = true
	elseif
		inputType == Enum.UserInputType.Keyboard
		or inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.MouseButton2
		or inputType == Enum.UserInputType.Gamepad1
	then
		touchMode = false
	end
end

---------------------------------------------------------------- news from the server
local function isNumber(n: any): boolean
	return type(n) == "number" and n == n and math.abs(n) ~= math.huge
end

local function onOtherShot(fx)
	if type(fx) ~= "table" or fx.shooter == player.UserId or not GunRules.guns[fx.gun] then
		return
	end
	if typeof(fx.origin) ~= "Vector3" or typeof(fx.direction) ~= "Vector3" then
		return
	end
	-- the server goes by the character; the camera may be elsewhere
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - fx.origin).Magnitude > C.blastSight then
		return
	end
	local shooter = Players:GetPlayerByUserId(fx.shooter)
	local character = shooter and shooter.Character
	GunFx.shot(
		fx.gun,
		character and character:GetAttribute("GunWing"),
		character and character:GetAttribute("GunMutation"),
		fx.origin,
		fx.direction,
		character,
		false
	)
end

-- The colour of the gun in the hands; after the last hit of a fight there may be none any more.
local function ownColor(): Color3
	local character = player.Character
	local wingType = character and character:GetAttribute("GunWing")
	if wingType then
		return GunFx.colorOf(wingType, character:GetAttribute("GunMutation"))
	end
	local profile = State.get()
	for _, wing in if profile then profile.wings else {} do
		if wing.id == profile.equippedWing then
			return GunFx.colorOf(wing.wingType, wing.mutation)
		end
	end
	return GunFx.colorOf(nil, nil)
end

local function onOwnHit(hit)
	if type(hit) ~= "table" or typeof(hit.position) ~= "Vector3" or not isNumber(hit.damage) then
		return
	end
	GunFx.damage(hit.position, hit.damage, ownColor())
	tell(hitListeners, hit)
end

function BlastController.start()
	touchMode = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	UserInputService.InputBegan:Connect(function(input, processed)
		noteInputType(input.UserInputType)
		-- only the mouse fires from the world; touch uses the button
		if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		pointer = Vector2.new(input.Position.X, input.Position.Y)
		startHold(input, false)
	end)
	UserInputService.InputChanged:Connect(function(input)
		noteInputType(input.UserInputType)
		if holdInput and not holdFromButton and input.UserInputType == Enum.UserInputType.MouseMovement then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	-- also covers a finger that slid off the button, or a button hidden under it
	UserInputService.InputEnded:Connect(releaseIfHeldBy)
	player.CharacterAdded:Connect(watchWeapon)
	if player.Character then
		watchWeapon(player.Character)
	end

	-- last, for these wait for the server
	blastRemote = Remotes.event("Blast")
	Remotes.fast("BlastFx").OnClientEvent:Connect(onOtherShot)
	Remotes.event("BlastHit").OnClientEvent:Connect(onOwnHit)
end

return BlastController

-- The client side of a guardian fight, but for the shots. The server shows who fights and with which
-- gun as attributes of the character (Fighting, GunWing, GunWingId, GunMutation, GunStars, GunSlot); from these
-- every client folds the wings of every fighter into the gun, changes it, holds it (GunPose) and folds
-- it back. The own player also cannot fly, is turned to the aim and seen a little over the shoulder.
-- Whatever ends a fight - the server, a death, a new or streamed out character - ends all of it here.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FlightController = require(script.Parent.FlightController)
local GunPose = require(script.Parent.GunPose)
local GunVisuals = require(script.Parent.GunVisuals)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local WingLooks = require(script.Parent.WingLooks)
local WingVisuals = require(script.Parent.WingVisuals)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local Rules = require(Shared:WaitForChild("Rules"))

local FightController = {}

local BLOCK = "fight" -- the name under which a fight stops flying
local CAMERA_STEP = "FightShoulder"
local HEARD_FOR, HEARD_FADE = 1.5, 0.4 -- seconds another player aims where they shot last, and back
local TOO_NEAR = 4 -- studs: an aim point nearer than this turns the body to the camera's way instead
local EYES = Vector3.new(0, 0.6, 0) -- from the middle of the root to where the gun is held
local SHOULDER = Vector3.new(1.6, 0.6, 0) -- the camera, to its right and up
local SHOULDER_TAU = 0.18
local OWN_EYES = 1 -- studs: a camera nearer than this to what it turns round is the player's own eyes, as in FightCamera
local TURN_RESPONSE = 40

local player = Players.LocalPlayer

local function blastController(): any
	return require(script.Parent.BlastController) -- not at the top: it uses this module too
end

---------------------------------------------------------------- listeners
local listeners: { () -> () } = {}

-- fn() runs when the own fight begins or ends and when the slots or the chosen one change.
function FightController.onChange(fn: () -> ())
	table.insert(listeners, fn)
end
FightController.changed = { onChange = FightController.onChange }

local function tellChange()
	for _, fn in listeners do
		task.spawn(fn)
	end
end

---------------------------------------------------------------- what the attributes say
type Want = { key: string, wingType: string, mutation: string, stars: number, gunId: string }

local function isAlive(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function inFight(character: Model?): boolean
	return character ~= nil and character:GetAttribute("Fighting") ~= nil and character:IsDescendantOf(workspace) and isAlive(character)
end

-- The gun a character is to hold, nil for none (also while its hand is not there).
local function wantOf(character: Model): Want?
	if not inFight(character) or not (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")) then
		return nil
	end
	local wingType = character:GetAttribute("GunWing")
	if type(wingType) ~= "string" or not Catalog.wings[wingType] then
		return nil
	end
	local mutation, stars = character:GetAttribute("GunMutation"), character:GetAttribute("GunStars")
	mutation = if type(mutation) == "string" then mutation else "normal"
	stars = if type(stars) == "number" then stars else 0
	return {
		-- with the slot: two equal wings are two weapons, and going from one to the other is a change
		key = wingType .. " " .. mutation .. " " .. stars .. " " .. tostring(character:GetAttribute("GunSlot")),
		wingType = wingType, mutation = mutation, stars = stars, gunId = GunRules.gunOf(wingType),
	}
end

---------------------------------------------------------------- guns of all fighters
type Fighter = {
	character: Model, model: Model, want: Want, hand: Instance?,
	heard: Vector3?, heardAt: number, died: RBXScriptConnection?,
}
local fighters: { [Model]: Fighter } = {}
local leaving: { [Model]: Model } = {} -- guns on their way back to wings

local updateStep: () -> ()
local updateOwn: () -> ()

local function handOf(character: Model): Instance?
	return character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
end

-- A wing that is not there or a gun that fails must not stop the rest.
local function fold(character: Model, on: boolean, seconds: number): { CFrame }?
	local ok, places = pcall(WingVisuals.fold, character, on, seconds)
	if not ok then
		warn("FightController: the wings did not fold: " .. tostring(places))
		return nil
	end
	return if type(places) == "table" and #places > 0 then places else nil
end

local function sound(character: Model, name: string)
	if character == player.Character then
		Sounds.play(name)
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		Sounds.playAt(name, root.Position)
	end
end

local function dropLeaving(character: Model)
	local model = leaving[character]
	if model then
		leaving[character] = nil
		model:Destroy()
	end
end

local function build(want: Want, character: Model): Model?
	local ok, model = pcall(GunVisuals.build, want.wingType, want.mutation, want.stars)
	if not ok then
		warn("FightController: no gun for " .. want.wingType .. ": " .. tostring(model))
		return nil
	end
	model.Name = "Gun" -- GunFx looks for it by this name
	model:SetAttribute("GunId", want.gunId)
	model.Parent = character
	if not GunPose.start(character, model) then
		model:Destroy()
		return nil
	end
	return model
end

-- Takes the gun away: `animate`, back into wings, else at once.
local function putAway(character: Model, animate: boolean)
	local fighter = fighters[character]
	if not fighter then
		dropLeaving(character)
		return
	end
	fighters[character] = nil
	if fighter.died then
		fighter.died:Disconnect()
	end
	dropLeaving(character)
	local places = fold(character, false, if animate then GunRules.UNFORM else 0)
	GunPose.stop(character, not animate)
	local model = fighter.model
	if animate then
		model.Name = "OldGun"
		leaving[character] = model
		model.Destroying:Connect(function() -- by GunVisuals at the end, or by whatever comes before
			if leaving[character] == model then
				leaving[character] = nil
			end
		end)
		GunVisuals.unform(model, places, GunRules.UNFORM)
		sound(character, "gun_unform")
	else
		model:Destroy()
	end
end

local function takeOut(character: Model, want: Want, animate: boolean)
	dropLeaving(character)
	local model = build(want, character)
	if not model then
		return
	end
	local fighter: Fighter = { character = character, model = model, want = want, hand = handOf(character), heard = nil, heardAt = 0, died = nil }
	fighters[character] = fighter
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		fighter.died = humanoid.Died:Connect(function()
			putAway(character, false)
			if character == player.Character then
				updateOwn()
			end
			updateStep()
		end)
	end
	local places = fold(character, true, if animate then GunRules.FORM else 0)
	if animate then
		GunVisuals.form(model, places, GunRules.FORM)
		sound(character, "gun_form")
	end
end

local function change(fighter: Fighter, want: Want, animate: boolean)
	local character, old = fighter.character, fighter.model
	old.Name = "OldGun"
	local model = build(want, character)
	if not model then
		old.Name = "Gun"
		return
	end
	fighter.model, fighter.want = model, want
	if animate then
		GunVisuals.change(old, model, GunRules.SWITCH)
		sound(character, "gun_switch")
	else
		old:Destroy()
	end
end

-- Brings the gun of a character in line with its attributes. `animate`: the attributes have just
-- changed; somebody who comes into sight in the middle of a fight simply has the gun.
local function refresh(character: Model, animate: boolean)
	local want, fighter = wantOf(character), fighters[character]
	if fighter and (not want or fighter.hand ~= handOf(character) or fighter.model.Parent ~= character) then
		putAway(character, animate and not want and character:IsDescendantOf(workspace) and isAlive(character))
		fighter = nil
		if want then
			animate = false -- only a new hand
		end
	end
	if not want then
		if not character:IsDescendantOf(workspace) then
			dropLeaving(character)
		end
		return
	end
	if not fighter then
		takeOut(character, want, animate)
	elseif fighter.want.key ~= want.key then
		change(fighter, want, animate)
	end
end

---------------------------------------------------------------- the own body
type Own = { character: Model, humanoid: Humanoid, root: BasePart, autoRotate: boolean, attachment: Attachment, align: AlignOrientation }
local own: Own? = nil

local function inFlight(): boolean
	return FlightController.isFlying() or FlightController.isFloating()
end

local function releaseBody()
	local body = own
	if not body then
		return
	end
	own = nil
	body.align:Destroy()
	body.attachment:Destroy()
	if not inFlight() then -- a flight has its own use for it, and turns it on when it ends
		body.humanoid.AutoRotate = body.autoRotate
	end
end

local function takeBody(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	local before = if inFlight() then true else humanoid.AutoRotate
	local attachment = Instance.new("Attachment")
	attachment.Name = "FightAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "FightOrientation"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = false
	align.MaxTorque = math.huge
	align.MaxAngularVelocity = math.huge
	align.Responsiveness = TURN_RESPONSE
	align.CFrame = root.CFrame.Rotation
	align.Enabled = false
	align.Parent = root
	own = { character = character, humanoid = humanoid, root = root, autoRotate = before, attachment = attachment, align = align }
end

local function flatten(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 0.05 then flat.Unit else nil
end

-- Where the own gun points: at what is under the pointer, seen from the shoulder.
local function ownAim(root: BasePart): Vector3
	local from = root.Position + EYES
	local target = blastController().aim()
	if target then
		local way = target - from
		if way.Magnitude > TOO_NEAR and way.Magnitude < math.huge then
			return way.Unit
		end
	end
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.LookVector else root.CFrame.LookVector
end

local function stepOwn()
	local character = player.Character
	local fights = inFight(character)
	local body = own
	if body and (not fights or body.character ~= character or body.humanoid.Parent ~= character or body.root.Parent ~= character) then
		releaseBody()
		body = nil
	end
	if not fights then
		return
	end
	if not body then
		takeBody(character :: Model)
		body = own
		if not body then
			return
		end
	end
	local aim = ownAim(body.root)
	GunPose.aim(body.character, aim)
	if inFlight() then -- on the way down the glide turns the body
		body.align.Enabled = false
		return
	end
	body.humanoid.AutoRotate = false
	local flat = flatten(aim)
	if flat then
		body.align.CFrame = CFrame.lookAt(Vector3.zero, flat)
	end
	body.align.Enabled = true
end

---------------------------------------------------------------- the own camera
local shoulder: { humanoid: Humanoid, base: Vector3, amount: number }? = nil

local function throughOwnEyes(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - camera.Focus.Position).Magnitude < OWN_EYES
end

local function stepCamera(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if shoulder and shoulder.humanoid ~= humanoid then
		shoulder.humanoid.CameraOffset = shoulder.base
		shoulder = nil
	end
	local goal = if inFight(character) and not GuiService.ReducedMotionEnabled and not throughOwnEyes() then 1 else 0
	if not shoulder then
		if goal == 0 or not humanoid then
			return
		end
		shoulder = { humanoid = humanoid, base = humanoid.CameraOffset, amount = 0 }
	end
	local s = shoulder :: any
	s.amount += (goal - s.amount) * (1 - math.exp(-dt / SHOULDER_TAU))
	if goal == 0 and (s.amount < 0.01 or GuiService.ReducedMotionEnabled) then
		s.humanoid.CameraOffset = s.base
		shoulder = nil
		return
	end
	-- the offset is measured in the root, which turns with the aim: it is turned back to the camera, or the
	-- view would sway with the body and the pointer with the view
	local offset = SHOULDER
	local root = (character :: Model):FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	local right = camera and flatten(camera.CFrame.RightVector)
	if root and root:IsA("BasePart") and right then
		offset = root.CFrame:VectorToObjectSpace(right * SHOULDER.X + Vector3.yAxis * SHOULDER.Y)
	end
	s.humanoid.CameraOffset = s.base + offset * s.amount
end

---------------------------------------------------------------- every frame while anybody near fights
-- Another player aims where they shot last, and a while after it where they face. Their own client turns
-- them to their aim.
local function aimOf(heard: Vector3?, facing: Vector3, age: number): Vector3
	if not heard or age >= HEARD_FOR + HEARD_FADE then
		return facing
	end
	local back = math.clamp((age - HEARD_FOR) / HEARD_FADE, 0, 1)
	local between = heard:Lerp(facing, back)
	return if between.Magnitude > 0.1 then between.Unit else facing
end

local stepConnection: RBXScriptConnection? = nil

local function step(dt: number)
	stepOwn()
	local now = os.clock()
	for character, fighter in fighters do
		if character ~= player.Character then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				GunPose.aim(character, aimOf(fighter.heard, flatten(root.CFrame.LookVector) or -Vector3.zAxis, now - fighter.heardAt))
			end
		end
	end
	updateStep()
end

updateStep = function()
	local needed = next(fighters) ~= nil or own ~= nil or shoulder ~= nil or inFight(player.Character)
	if needed and not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(step)
		-- before the camera, not with the rest: after it the offset would be for the body as it stood a frame ago, and
		-- the camera would jump aside whenever the body turns fast to another aim
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value - 1, stepCamera)
	elseif not needed and stepConnection then
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

---------------------------------------------------------------- the slot asked for
local ASKED_FOR = 1 -- seconds a request may take; then the server has refused it

-- The slot the server was last asked for, until it is in the hands.
local asked: { slot: number, at: number }? = nil

-- The answer has come. One to an earlier request leaves the last one open: after 2 and 1 in a hurry the
-- attribute turns 2 and then 1.
local function hearSlot(character: Model)
	if asked and asked.slot == character:GetAttribute("GunSlot") then
		asked = nil
	end
end

---------------------------------------------------------------- characters
local told: string? = nil -- what the listeners know: fight, slot and wing

updateOwn = function()
	local character = player.Character
	local fights = inFight(character)
	FlightController.block(BLOCK, fights)
	if not fights then
		releaseBody()
		asked = nil
	end
	updateStep()
	local now = if fights and character then `slot {character:GetAttribute("GunSlot")} {character:GetAttribute("GunWingId")}` else "none"
	if now ~= told then
		told = now
		tellChange()
	end
end

local BODY = { RightHand = true, ["Right Arm"] = true, UpperTorso = true, Torso = true, HumanoidRootPart = true, Humanoid = true }
local tracked: { [Model]: { RBXScriptConnection } } = {} -- one set of connections, however often it is announced

local function forget(character: Model)
	local connections = tracked[character]
	tracked[character] = nil
	for _, connection in connections or {} do
		connection:Disconnect()
	end
	putAway(character, false)
	dropLeaving(character)
	updateOwn()
end

local function track(character: Model)
	if tracked[character] then
		return
	end
	local pending, animate = false, true
	-- the attributes come one by one: look when all of them are there
	local function schedule(byAttribute: boolean)
		animate = animate and byAttribute
		if pending then
			return
		end
		pending = true
		task.defer(function()
			local moving = animate
			pending, animate = false, true
			if not tracked[character] then
				return
			end
			local ok, err = pcall(refresh, character, moving)
			if not ok then
				warn("FightController: " .. tostring(err))
			end
			if character == player.Character then
				updateOwn()
			else
				updateStep()
			end
		end)
	end
	local connections = {}
	for _, name in { "Fighting", "GunWing", "GunWingId", "GunMutation", "GunStars", "GunSlot" } do
		table.insert(connections, character:GetAttributeChangedSignal(name):Connect(function()
			if name == "GunSlot" and character == player.Character then
				hearSlot(character)
			end
			schedule(true)
		end))
	end
	local function onPart(child: Instance)
		if BODY[child.Name] then
			schedule(false)
		end
	end
	table.insert(connections, character.ChildAdded:Connect(onPart))
	table.insert(connections, character.ChildRemoved:Connect(onPart))
	table.insert(connections, character.AncestryChanged:Connect(function()
		schedule(false)
	end))
	table.insert(connections, character.Destroying:Connect(function()
		forget(character)
	end))
	tracked[character] = connections
	schedule(false)
end

-- the character last seen of each player, so that an old one's gun does not stay behind
local followed: { [Player]: Model } = {}

local function forgetPlayer(other: Player)
	local old = followed[other]
	followed[other] = nil
	if old then
		forget(old)
	end
end

local function follow(other: Player, character: Model)
	if followed[other] ~= character then
		forgetPlayer(other)
		followed[other] = character
	end
	track(character)
end

local function trackPlayer(other: Player)
	other.CharacterAdded:Connect(function(character)
		follow(other, character)
	end)
	-- one that was too far away to be there yet
	other:GetPropertyChangedSignal("Character"):Connect(function()
		if other.Character then
			follow(other, other.Character)
		end
	end)
	other.CharacterRemoving:Connect(function(character)
		if followed[other] == character then
			forgetPlayer(other)
		end
	end)
	if other.Character then
		task.spawn(follow, other, other.Character)
	end
end

---------------------------------------------------------------- shots
-- A shot moves the gun: heavy ones more. The root of its damage goes from 0.36 (gatling) to 1.2 (launcher).
local function recoil(character: Model?, gunId: any)
	local fighter = character and fighters[character]
	local gun = GunRules.guns[gunId]
	if not fighter or not gun then
		return
	end
	local strength = math.sqrt(gun.damage * gun.pellets) * 0.67
	GunPose.kick(fighter.character, strength) -- also raises a lowered gun
	GunVisuals.recoil(fighter.model, strength)
end

local function onOtherShot(fx: any)
	if type(fx) ~= "table" or fx.shooter == player.UserId or type(fx.shooter) ~= "number" or typeof(fx.direction) ~= "Vector3" then
		return
	end
	local length = fx.direction.Magnitude
	if not (length > 0.1 and length < math.huge) then
		return
	end
	local shooter = Players:GetPlayerByUserId(fx.shooter)
	local character = shooter and shooter.Character
	local fighter = character and fighters[character]
	if fighter then
		fighter.heard, fighter.heardAt = fx.direction.Unit, os.clock()
		recoil(character, fx.gun)
	end
end

---------------------------------------------------------------- slots
function FightController.isFighting(): boolean
	return inFight(player.Character)
end

-- The weapon in the hands, as Rules.gunSlots wants it; nil outside a fight.
local function heldNow(): { slot: number, id: string }?
	local character = player.Character
	local id = if character and inFight(character) then character:GetAttribute("GunWingId") else nil
	return if type(id) == "string" then { slot = FightController.slot(), id = id } else nil
end

-- The weapons of the own player, 1 to 3: { wing, gunId, color }. The first is the worn wing.
function FightController.slots(): { { wing: any, gunId: string, color: Color3 } }
	local profile = State.get()
	local list = {}
	for _, wing in if profile then Rules.gunSlots(profile, heldNow()) else {} do
		local _, _, edge = WingLooks.colors(wing.wingType, wing.mutation)
		table.insert(list, { wing = wing, gunId = GunRules.gunOf(wing.wingType), color = edge })
	end
	return list
end

-- The slot in the hands; 1 outside a fight.
function FightController.slot(): number
	local character = player.Character
	local slot = character and character:GetAttribute("GunSlot")
	return if type(slot) == "number" then slot else 1
end

-- The slot that will be in the hands: the one last asked for while the server has not answered yet, else
-- slot(). "The next weapon" (mouse wheel) counts from here.
function FightController.wanted(): number
	if asked and os.clock() - asked.at >= ASKED_FOR then
		asked = nil
	end
	return if asked then asked.slot else FightController.slot()
end

local selectRemote: RemoteEvent? = nil

-- Asks the server for the weapon in slot n; the attributes show when it is taken.
function FightController.select(n: number)
	if not selectRemote or not FightController.isFighting() or n == FightController.wanted() then
		return
	end
	if FightController.slots()[n] then
		asked = { slot = n, at = os.clock() }
		selectRemote:FireServer(n)
		-- the server refuses shots from now on, also of the old gun
		local blast = blastController()
		if blast.pause then
			blast.pause(GunRules.SWITCH)
		end
	end
end

function FightController.start()
	for _, other in Players:GetPlayers() do
		trackPlayer(other)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	Players.PlayerRemoving:Connect(forgetPlayer)
	State.onChange(tellChange)
	blastController().onFire(function(gunId)
		recoil(player.Character, gunId)
	end)
	-- last, for these wait for the server
	selectRemote = Remotes.event("SelectGun")
	Remotes.fast("BlastFx").OnClientEvent:Connect(onOtherShot)
end

return FightController

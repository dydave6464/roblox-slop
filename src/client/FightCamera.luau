-- The camera in a fight with a guardian and right after it. To see one from close by a player looks steeply up, and
-- then Roblox lays the camera on the floor behind them, as near to their back as the floor allows. There it would lie
-- under the marks of the attacks, which then fill the whole picture: it is kept a little over them. And when the fight
-- is over, won or lost, nothing would bring the look down again: this does, and so the camera goes back to the
-- distance the player had chosen. The way they look, the distance and any other camera stay theirs.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FightController = require(script.Parent.FightController)
local Remotes = require(script.Parent.Remotes)

local OVER = 1.2 -- studs over the floor and the marks; these and their edge reach up to 0.7
local BELOW = 3 -- studs: a camera further below the marks is somewhere else
local MARKED = 10 -- seconds after an attack has landed that its marks are over for sure
local REACH = 250 -- studs from the marks
local LEVEL = math.rad(-10) -- the look after a fight
local BACK = 0.35 -- seconds until then
local OWN_EYES = 1 -- studs: a camera nearer than this to what it turns round is the player's own eyes, and is not turned

local FightCamera = {}

local player = Players.LocalPlayer
local params = RaycastParams.new()
params.RespectCanCollide = true
local marks: { at: Vector3, till: number }? = nil -- where the last attack was marked
local fought = false
local left: number? = nil -- seconds until the look is level again

-- nil while the camera is not the usual one round the own character
local function usual(): (Camera?, Model?)
	local camera, character = workspace.CurrentCamera, player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if camera and humanoid and camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humanoid then
		return camera, character
	end
	return nil, nil
end

-- Round the player, as if they had moved the mouse; the camera script goes on from there.
local function lookDown(camera: Camera, dt: number)
	local look = camera.CFrame.LookVector
	local rest = math.asin(math.clamp(look.Y, -1, 1)) - LEVEL
	local flat = Vector3.new(look.X, 0, look.Z)
	local focus = camera.Focus.Position
	local far = (camera.CFrame.Position - focus).Magnitude
	if rest <= 0 or flat.Magnitude < 1e-3 or far < OWN_EYES then
		left = nil
		return
	end
	local share = if GuiService.ReducedMotionEnabled or left <= dt then 1 else dt / left
	left = if share < 1 then left - dt else nil
	local pitch = LEVEL + rest * (1 - share)
	local new = flat.Unit * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
	local at = focus - new * far
	camera.CFrame = CFrame.lookAt(at, at + new)
end

local function lift(camera: Camera, character: Model)
	local at = camera.CFrame.Position
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(at + Vector3.yAxis / 2, Vector3.yAxis * -(OVER + 0.5), params)
	local floor = if hit then hit.Position.Y else -math.huge
	if marks and at.Y > marks.at.Y - BELOW then
		floor = math.max(floor, marks.at.Y)
	end
	if at.Y < floor + OVER then
		camera.CFrame += Vector3.yAxis * (floor + OVER - at.Y)
	end
end

local function step(dt: number)
	local fights = FightController.isFighting()
	if fought and not fights then
		left = BACK
	end
	fought = fights
	if fights then
		left = nil
	end
	if marks and workspace:GetServerTimeNow() > marks.till then
		marks = nil
	end
	if not (fights or left or marks) then
		return
	end
	local camera, character = usual()
	if not camera or not character then
		left = nil
		return
	end
	if left then
		lookDown(camera, dt)
	end
	if fights or left or marks and (marks.at - camera.CFrame.Position).Magnitude < REACH then
		lift(camera, character)
	end
end

local function onAttack(attack: any)
	local zone = type(attack) == "table" and type(attack.zones) == "table" and attack.zones[1]
	local at = zone and (zone.center or zone.from)
	if typeof(at) == "Vector3" and type(attack.landsAt) == "number" then
		marks = { at = at, till = attack.landsAt + MARKED }
	end
end

function FightCamera.start()
	Remotes.event("BossAttack").OnClientEvent:Connect(onAttack)
	RunService:BindToRenderStep("FightCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

return FightCamera

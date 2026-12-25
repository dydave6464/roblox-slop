-- The light about the pickaxes in the hands (PickaxeLooks.shine): a halo and sparkles at the head and a trail in the
-- swing, more with each step of a planet. Only this client has it, and only near the camera: at most one emitter and one
-- trail for each pickaxe, for the others neither on touch and low graphics, and none at all under ReducedMotion; nothing
-- about the own one while the player looks through their own eyes, where it would hang before the view. In a fight
-- MiningPose hides it with the pickaxe.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local PickaxeLooks = require(Shared:WaitForChild("PickaxeLooks"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))
local MiningPose = require(script.Parent.MiningPose)

local PickaxeFx = {}

local NAME = "PickaxeFx"
local STEP = 0.1 -- seconds between two looks at the own one, which must not stay before the eyes
local ALL = 5 -- such steps between two looks at who holds what
local OWN_EYES, OUTSIDE = 2, 2.5 -- studs: a camera nearer than this to the own head is the player's own eyes; between them it stays as it is
local ON, OFF = 70, 85 -- studs from the camera; between the two it stays as it is
local LIGHT_SHARE = 0.5 -- of the own sparkles on touch and low graphics
local GLOW = Assets.skin.rarity_glow.image -- white, soft to nothing at its edge
local GLOW_CLEAR = 0.45
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
-- Studs/s^2 upwards: sparks of the forges and spores of the drills rise, frost sinks.
local RISE: { [string]: number } = { star_forge = 3, acid_drill = 1.5, frost_cutter = -2 }
local TRAIL = 0.22 -- seconds a piece of the ribbon stays

type Worn = { pickaxe: Instance, look: string, holder: Attachment, trail: Trail?, ends: { Attachment } }
local light, still = false, false -- low graphics or touch; ReducedMotion
local worn: { [Player]: Worn? } = {}

-- The player's saved graphics level, 1 to 10, or 0 for automatic.
local function savedQuality(): number
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return if ok and type(level) == "number" then level else 0
end

local function color3(color: { number }): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local function halo(holder: Attachment, across: number, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Halo"
	gui.Size = UDim2.fromScale(across, across)
	gui.StudsOffset = Vector3.new(0, 0, -0.6) -- behind the blade
	gui.LightInfluence = 0
	gui.MaxDistance = OFF
	gui.Active = false
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = GLOW
	image.ImageColor3 = color
	image.ImageTransparency = GLOW_CLEAR
	image.Parent = gui
	gui.Parent = holder
end

local function sparkles(holder: Attachment, rate: number, size: number, rise: number, from: Color3, to: Color3)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparkles"
	e.Texture = SPARKLE
	e.Color = ColorSequence.new(from, to)
	e.LightEmission = 0.6
	e.LightInfluence = 0
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Speed = NumberRange.new(0.6, 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, rise, 0)
	e.Size = NumberSequence.new(size, 0)
	e.Parent = holder
end

-- A ribbon behind the head, from the haft outwards. Off, except in a swing.
local function ribbon(holder: Attachment, reach: number, from: Color3, to: Color3): (Trail, { Attachment })
	local ends = {}
	for i, y in { reach, -reach / 2 } do
		local point = Instance.new("Attachment")
		point.Name = "End" .. i
		point.Position = holder.Position + Vector3.new(0, y, 0)
		ends[i] = point
	end
	local trail = Instance.new("Trail")
	trail.Name = "Swing"
	trail.Attachment0, trail.Attachment1 = ends[1], ends[2]
	trail.Color = ColorSequence.new(from, to)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Lifetime = TRAIL
	trail.Brightness = 3
	trail.WidthScale = NumberSequence.new(1, 0.3)
	trail.MinLength = 0.05
	trail.LightEmission, trail.LightInfluence = 1, 0
	trail.FaceCamera = false
	trail.Enabled = false
	trail.Parent = holder
	return trail, ends
end

local function put(pickaxe: Instance, look: string, id: string, rate: number, moves: boolean): Worn?
	local shine = PickaxeLooks.shine(id)
	local blade, rim = PickaxeLooks.lights(id)
	local handle = pickaxe:FindFirstChild("Handle")
	local _, middle = PickaxeLooks.head(pickaxe)
	if not blade or not rim or not handle or not middle then
		return nil
	end
	local holder = Instance.new("Attachment")
	holder.Name = NAME
	holder.Position = middle
	halo(holder, shine.halo, color3(rim))
	if rate > 0 then
		sparkles(holder, rate, shine.size, RISE[PickaxeLooks.model(id)] or 0, color3(blade), color3(rim))
	end
	local trail, ends = nil, {}
	if moves and shine.trail > 0 then
		trail, ends = ribbon(holder, shine.trail, color3(blade), color3(rim))
	end
	holder.Parent = handle
	for _, point in ends do
		point.Parent = handle
	end
	return { pickaxe = pickaxe, look = look, holder = holder, trail = trail, ends = ends }
end

local function takeOff(player: Player)
	local own = worn[player]
	worn[player] = nil
	if own then
		for _, point in own.ends do
			point:Destroy()
		end
		own.holder:Destroy()
	end
end

local function isInside(character: Model, eye: Vector3, isLit: boolean): boolean
	local head = character:FindFirstChild("Head")
	return head ~= nil and head:IsA("BasePart") and (head.CFrame.Position - eye).Magnitude < (if isLit then OWN_EYES else OUTSIDE)
end

local function look(player: Player, eye: Vector3)
	local character = player.Character
	local pickaxe = character and character:FindFirstChild("Pickaxe")
	local handle = pickaxe and pickaxe:FindFirstChild("Handle")
	local id = character and character:GetAttribute("Pickaxe")
	local isOwn, own = player == Players.LocalPlayer, worn[player]
	local reach = if own then OFF else ON
	if
		not character or not pickaxe or not handle or type(id) ~= "string"
		or PickaxeLooks.shine(id).halo == 0
		or (isOwn and isInside(character, eye, own ~= nil))
		or not (isOwn or (handle.CFrame.Position - eye).Magnitude <= reach)
	then
		takeOff(player)
		return
	end
	local rate, moves = PickaxeLooks.shine(id).rate, not still and (isOwn or not light)
	if not moves then
		rate = 0
	elseif light then
		rate *= LIGHT_SHARE
	end
	local now = `{id} {rate} {moves}`
	if not own or own.pickaxe ~= pickaxe or own.look ~= now then
		takeOff(player)
		worn[player] = put(pickaxe, now, id, rate, moves)
	end
end

function PickaxeFx.update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	light = TrailRules.isLight(UserInputService.TouchEnabled, savedQuality())
	still = GuiService.ReducedMotionEnabled
	for _, player in Players:GetPlayers() do
		look(player, camera.CFrame.Position)
	end
end

function PickaxeFx.updateOwn()
	local camera = workspace.CurrentCamera
	if camera then
		look(Players.LocalPlayer, camera.CFrame.Position)
	end
end

function PickaxeFx.start()
	Players.PlayerRemoving:Connect(takeOff)
	MiningPose.onSwing(function(character, isSwinging)
		local player = Players:GetPlayerFromCharacter(character)
		local own = player and worn[player]
		if own and own.trail and own.pickaxe.Parent == character then
			own.trail.Enabled = isSwinging
		end
	end)
	task.spawn(function()
		while true do
			PickaxeFx.update()
			for _ = 1, ALL do
				task.wait(STEP)
				PickaxeFx.updateOwn()
			end
		end
	end)
end

return PickaxeFx

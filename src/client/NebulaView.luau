-- Draws the clouds of the Whisper Nebula (shared NebulaClouds) on this client: pictures that face the
-- camera, hung on attachments, so they are no parts, do not stream and also show at the lowest graphics
-- level. They exist only within sight of the nebula; touch devices and low graphics get fewer. Under
-- ReducedMotion they do not turn.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Layout = require(Shared:WaitForChild("Layout"))
local NebulaClouds = require(Shared:WaitForChild("NebulaClouds"))
local PlaceRules = require(Shared:WaitForChild("PlaceRules"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))

local NebulaView = {}

local NEBULA = "whisper_nebula"
local middle = Layout.places[NEBULA].center
local centre = Vector3.new(middle.x, middle.y, middle.z)

local shown = nil -- { { holder, image, at, cloud } } while the nebula is in sight
local light = false -- fewer clouds, and those close by go sooner

-- Touch, or a saved graphics level of 1 to 3 (0 is automatic), as WingVisuals decides it.
local function isLight(): boolean
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return TrailRules.isLight(UserInputService.TouchEnabled, if ok and type(level) == "number" then level else 0)
end

local function clear()
	for _, item in shown or {} do
		item.holder:Destroy()
	end
	shown = nil
end

local function updateLight()
	if isLight() ~= light then
		light = not light
		clear() -- the next frame builds the other set
	end
end

local function build()
	local list = {}
	for _, cloud in NebulaClouds.list do
		if cloud.extra and light then
			continue
		end
		local p = PlaceRules.toWorld(NEBULA, cloud.at)
		local at = Vector3.new(p.x, p.y, p.z)
		local holder = Instance.new("Attachment")
		holder.Name = "NebulaCloud"
		holder.Parent = workspace.Terrain
		holder.WorldPosition = at
		local gui = Instance.new("BillboardGui")
		gui.Name = "Cloud"
		gui.LightInfluence = 0
		gui.ClipsDescendants = false -- the corners of a turned picture
		gui.ResetOnSpawn = false
		gui.Size = UDim2.fromScale(cloud.size, cloud.size)
		gui.Adornee = holder
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = if cloud.soft then Assets.textures.cloud_soft else Assets.textures.cloud_wisps
		image.ImageColor3 = Color3.fromRGB(cloud.color[1], cloud.color[2], cloud.color[3])
		image.ImageTransparency = 1
		image.Rotation = cloud.turn
		image.Parent = gui
		gui.Parent = holder
		table.insert(list, { holder = holder, image = image, at = at, cloud = cloud })
	end
	return list
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local presence = NebulaClouds.presence((eye - centre).Magnitude)
	if presence <= 0 then
		clear()
		return
	end
	local list = shown or build()
	shown = list
	local still = GuiService.ReducedMotionEnabled
	local clock = os.clock()
	for _, item in list do
		local cloud = item.cloud
		local share = presence * NebulaClouds.nearness((eye - item.at).Magnitude, cloud.size, light)
		item.image.Visible = share > NebulaClouds.LEAST
		item.image.ImageTransparency = 1 - (1 - cloud.clear) * share
		item.image.Rotation = if still then cloud.turn else (cloud.turn + clock * cloud.spin) % 360
	end
end

function NebulaView.start()
	light = isLight()
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateLight)
	pcall(function()
		(UserSettings() :: any).GameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(updateLight)
	end)
	RunService.RenderStepped:Connect(step)
end

return NebulaView

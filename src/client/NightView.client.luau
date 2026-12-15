-- Day and night on this player's screen: the light, and the white wall with a countdown that closes the road at night.
-- The times are in DayClock. The server sends players home and refuses grabs by itself (Main), so nothing here decides the game.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local DayClock = require(Shared:WaitForChild("DayClock"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local player = Players.LocalPlayer

local NIGHT = { brightness = 1.2, ambient = Color3.fromRGB(142, 144, 156), outdoor = Color3.fromRGB(140, 144, 160) } -- dark, but players must see their robots
local HEIGHT, THICK = 30, 2 -- studs

-- The light of the day, as tools/build_look.py made it
local hour, brightness, ambient, outdoor = Lighting.ClockTime, Lighting.Brightness, Lighting.Ambient, Lighting.OutdoorAmbient
local clouds, cover

local base = workspace:WaitForChild("Road"):WaitForChild("Base")
local ground = base.Position + Vector3.new(0, base.Size.Y / 2, -base.Size.Z / 2) -- where the road starts

local wall = Ui.make("Part", nil, {
	Name = "NightWall", Size = Vector3.new(2 * DayClock.HalfWidth, HEIGHT, THICK), Color = Ui.White, Material = Enum.Material.SmoothPlastic,
	Anchored = true, CanCollide = false, CanTouch = false, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
})
local face = Ui.make("SurfaceGui", wall, { -- on the side of home. Few pixels per stud: TextScaled stops at 100 pixels
	Face = Enum.NormalId.Back, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 5, MaxDistance = 1000, LightInfluence = 1,
})
local numbers = Ui.make("TextLabel", face, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.65), BackgroundTransparency = 1,
	Font = Ui.Font, TextScaled = true, TextColor3 = Ui.Ink, Text = "",
})

local shown, before -- how dark it was the last time, and whether a cutscene was on
RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow() + (Shared:GetAttribute("DayShift") or 0)

	local up = DayClock.wall(Config, now)
	if up > 0 then
		wall.Position = ground + Vector3.yAxis * (HEIGHT / 2 - (HEIGHT + 1) * (1 - up))
		wall.CanCollide = up == 1 -- not while it moves: it would lift a player who stands on it
		local phase = DayClock.at(Config, now)
		local text = if phase.night then Hatch.clock(phase.ends - now) else "0:00"
		if numbers.Text ~= text then
			numbers.Text = text
		end
	end
	wall.Parent = if up > 0 then workspace else nil

	local cutscene = player:GetAttribute("Cutscene")
	local clock, dark = DayClock.sky(Config, now, hour)
	if dark ~= shown then
		shown = dark
		if not clouds then
			clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
			cover = clouds and clouds.Cover
		end
		DayClock.Light = {
			clock = clock, brightness = brightness + (NIGHT.brightness - brightness) * dark,
			ambient = ambient:Lerp(NIGHT.ambient, dark), outdoor = outdoor:Lerp(NIGHT.outdoor, dark), cover = (cover or 0) * (1 - dark),
		}
	elseif cutscene == before then
		return
	end
	before = cutscene
	if cutscene then
		return -- HatchShow has the light now, and goes back to DayClock.Light
	end
	local light = DayClock.Light
	Lighting.ClockTime, Lighting.Brightness = light.clock, light.brightness
	Lighting.Ambient, Lighting.OutdoorAmbient = light.ambient, light.outdoor
	if clouds then
		clouds.Cover = light.cover
	end
end)

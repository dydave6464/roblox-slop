-- The column of the Core in the station (built by CoreBuilder): the light that rises in it, the board in front of it
-- and the number over it. What it shows is what CoreUi heard from the server. The parts are the server's; only this
-- client moves them. With Reduced Motion the light only changes its height.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CoreUi = require(script.Parent.CoreUi)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CoreRules = require(Shared:WaitForChild("CoreRules"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local WorldLight = require(Shared:WaitForChild("WorldLight"))

local LOW, HIGH = Color3.fromRGB(60, 220, 255), Color3.fromRGB(255, 80, 200) -- the full one has the Star Heart's colour
local CLEAR = 0.1 -- of the light
local RISE, PULSE = 1.2, 1.1 -- seconds
local WIDTH, HEIGHT = 960, 600 -- pixels of the board
local SEEN_FROM = 120 -- studs
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

local CoreView = {}

type Light = { full: CFrame, size: Vector3, pulse: Tween?, shown: number }
type Board = { gui: SurfaceGui, bar: any, line: TextLabel, names: { TextLabel }, powers: { TextLabel } }
local lights: { [BasePart]: Light } = {}
local boards: { [BasePart]: Board } = {}

---------------------------------------------------------------- the light
-- The cylinder lies on its side: its X is the height.
local function rise(part: BasePart, own: Light, now: CoreUi.Now, still: boolean)
	local share = math.clamp(now.filled, 0, 1)
	if share == own.shown then
		return
	end
	own.shown = share
	if own.pulse then
		own.pulse:Cancel()
		own.pulse = nil
	end
	local seen = math.max(share, 0.004)
	local goal = {
		Size = Vector3.new(own.size.X * seen, own.size.Y, own.size.Z),
		CFrame = own.full - Vector3.yAxis * own.size.X * (1 - seen) / 2,
		Color = LOW:Lerp(HIGH, if share >= 1 then 1 else share * 0.4),
		Transparency = if share > 0 then CLEAR else 1,
	}
	local lamp = part:FindFirstChildOfClass("PointLight")
	if lamp then
		lamp.Brightness = WorldLight.MAX * share
		lamp.Color = goal.Color
	end
	if still or GuiService.ReducedMotionEnabled then
		for key, value in goal do
			(part :: any)[key] = value
		end
	else
		TweenService:Create(part, TweenInfo.new(RISE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	end
	if share >= 1 and not GuiService.ReducedMotionEnabled then
		task.delay(RISE, function()
			if own.shown >= 1 and not own.pulse and lights[part] == own then
				own.pulse = TweenService:Create(part, TweenInfo.new(PULSE, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.45 });
				(own.pulse :: Tween):Play()
			end
		end)
	end
end

---------------------------------------------------------------- the board
local function build(part: BasePart): Board
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CoreBoard"
	gui.Adornee = part
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WIDTH, HEIGHT)
	gui.MaxDistance = SEEN_FROM
	gui.LightInfluence = 0
	gui.ClipsDescendants = true
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the plates of UiKit are built for it
	local page = Instance.new("Frame")
	page.Name = "Page"
	page.Size = UDim2.fromScale(1, 1)
	page.BorderSizePixel = 0
	local night = UiTheme.plates.night.bottom
	page.BackgroundColor3 = Color3.fromRGB(night[1], night[2], night[3])
	page.Parent = gui
	local bar = UiKit.bar(page, "sky", { name = "Filled", size = UDim2.fromOffset(WIDTH - 60, 120), position = UDim2.fromOffset(30, 30), textSize = 92, corner = 24, stroke = 6 })
	local line = UiKit.text(page, "", { name = "Line", size = 52, fit = true, box = UDim2.fromOffset(WIDTH - 60, 80), position = UDim2.fromOffset(30, 164) })
	UiKit.text(page, "Best helpers today", { name = "Title", size = 50, light = "number", box = UDim2.fromOffset(WIDTH - 60, 70), position = UDim2.fromOffset(30, 258) })
	local names, powers = {}, {}
	for i = 1, CoreRules.BEST do
		local y = 330 + (i - 1) * 84
		names[i] = UiKit.text(page, "", { name = "Helper", size = 54, fit = true, align = LEFT, box = UDim2.fromOffset(640, 80), position = UDim2.fromOffset(40, y) })
		powers[i] = UiKit.text(page, "", { name = "Power", size = 54, fit = true, light = "number", align = RIGHT, box = UDim2.fromOffset(230, 80), position = UDim2.fromOffset(WIDTH - 270, y) })
	end
	gui.Parent = part
	return { gui = gui, bar = bar, line = line, names = names, powers = powers }
end

local function write(board: Board, now: CoreUi.Now)
	board.bar.set(now.filled, CoreRules.percent(now.filled))
	board.bar.setColor(if now.filled >= 1 then "magenta" else "sky")
	board.line.Text = CoreUi.words(true)
	for i = 1, CoreRules.BEST do
		local helper = now.best[i]
		board.names[i].Text = `{i}. {if helper then helper.name else "-"}`
		board.powers[i].Text = if helper then Format.short(helper.power) else ""
	end
end

---------------------------------------------------------------- start
-- The sign over the column, which is seen from the plots.
local function sign(part: BasePart, now: CoreUi.Now)
	local holder = part.Parent and part.Parent:FindFirstChild("SignPart")
	local gui = holder and holder:FindFirstChild("Sign")
	local label = gui and gui:FindFirstChild("Label")
	if label then
		(label :: TextLabel).Text = "THE CORE " .. CoreRules.percent(now.filled)
	end
end

local function each(tag: string, added: (any) -> (), removed: (any) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
	for _, part in CollectionService:GetTagged(tag) do
		added(part)
	end
end

function CoreView.start()
	each("CoreLight", function(part)
		if not lights[part] then
			-- by the layout, not by the part: it may come back as this client had left it
			local at, light = Layout.station.core.pos, Layout.station.core.light
			local middle = Vector3.new(at.x, at.y + light.from + light.height / 2, at.z)
			lights[part] = { full = part.CFrame.Rotation + middle, size = Vector3.new(light.height, light.width, light.width), shown = -1 }
			rise(part, lights[part], CoreUi.current(), true)
			sign(part, CoreUi.current())
		end
	end, function(part)
		lights[part] = nil
	end)
	each("CoreBoard", function(part)
		if not boards[part] then
			boards[part] = build(part)
			write(boards[part], CoreUi.current())
		end
	end, function(part)
		if boards[part] then
			boards[part].gui:Destroy()
			boards[part] = nil
		end
	end)
	CoreUi.onChange(function(now)
		for part, own in lights do
			rise(part, own, now, false)
			sign(part, now)
		end
		for _, board in boards do
			write(board, now)
		end
	end)
	while true do
		task.wait(1)
		for _, board in boards do -- the time until the Star Heart
			local text = CoreUi.words(true)
			if board.line.Text ~= text then
				board.line.Text = text
			end
		end
	end
end

return CoreView

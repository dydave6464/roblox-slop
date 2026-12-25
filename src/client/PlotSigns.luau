-- The amounts on the plots: over each cube what its wing earns, over the plate the pile and "FULL".
-- And the Coins that fly from the cubes to the owner who collects. Reads the attributes that the
-- server's PlotIncome writes. Only plots nearby have signs.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local FamilyLook = require(script.Parent.FamilyLook)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Families = require(Shared:WaitForChild("Families"))
local Format = require(Shared:WaitForChild("Format"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local STEP = 0.5 -- seconds between looks at the attributes
local SIGHT = 60 -- studs
local KEEP = 70 -- a sign further away is taken down
local COINS = 12 -- flying at once
local FLIGHT = 0.7

-- The frame of the wing's label in PlotUi, which leaves its lower third free for the income, in studs.
local LABEL = Vector2.new(7.4, 3.2)
local FRONT, BACK = 5.2, 8.8 -- above the cube, first and second row
-- Over the plate: the coin and the pile, below them the words or the red tag.
local PLATE, PLATE_UP = Vector2.new(8, 2.6), 5.6
local PILE, WORDS = 1.5, 0.94 -- heights of the two lines
local GAP = 0.15

local PlotSigns = {}

type Line = { label: TextLabel, stroke: UIStroke, high: number } -- high: in studs
type Sign = {
	gui: BillboardGui, lines: { Line }, outline: number,
	coin: ImageLabel?, tag: Frame?, border: UIStroke?, drawn: string?,
}
local signs: { [Instance]: Sign } = {} -- by cube or plate

-- What stands over a cube; nil: nothing. The colour is that of the family whose weather helps the wing.
function PlotSigns.cubeText(income, wingType, weather): (string?, string?)
	if type(income) ~= "number" or income <= 0 then
		return nil, nil
	end
	local family = if type(wingType) == "string" then Families.of(wingType) else nil
	local helped = family ~= nil and family == weather
	return "+" .. Format.short(income) .. "/min" .. (if helped then " (2x)" else ""), if helped then family else nil
end

-- What stands over a plate: the pile (beside the picture of a coin), a line below it and whether that is a
-- warning. Without a pile only the line; without both nothing.
-- `collecting`: the owner stands on it already and is paid without another step.
function PlotSigns.plateText(pile, income, full, own, collecting): (string?, string?, boolean?)
	pile = if type(pile) == "number" then pile else 0
	income = if type(income) == "number" then income else 0
	if pile < 1 and income <= 0 then
		if own then
			return nil, "Put wings in the cubes", false
		end
		return nil, nil, nil
	end
	local below = if full == true
		then (if own and not collecting then "FULL! Step on the plate" else "FULL")
		elseif own and not collecting and pile >= 1 then "Step on the plate"
		else "+" .. Format.short(income) .. "/min"
	return Format.short(pile), below, full == true
end

local function removeSign(part)
	if signs[part] then
		signs[part].gui:Destroy()
		signs[part] = nil
	end
end

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function newBoard(name: string, part, size: Vector2): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Adornee = part
	gui.Size = UDim2.fromScale(size.X, size.Y) -- studs
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- as UiKit needs it
	return gui
end

local function newSign(part, size: Vector2, up: number): Sign
	local gui = newBoard("IncomeSign", part, size)
	gui.StudsOffset = Vector3.new(0, up, 0)
	gui.MaxDistance = SIGHT
	local sign: Sign = { gui = gui, lines = {}, outline = 0 }
	signs[part] = sign
	return sign
end

-- A line of text that grows as you come closer. high: in studs.
local function addLine(sign: Sign, parent: Instance, name: string, high: number, props): TextLabel
	props.name, props.size = name, 24
	local label = UiKit.text(parent, "", props)
	label.TextScaled = true
	-- the kit moves the font down by pixels of its own size; here the size is another one at each distance
	local drop = label:FindFirstChildOfClass("UIPadding")
	if drop then
		drop.PaddingTop, drop.PaddingBottom = UDim.new(0.12, 0), UDim.new(-0.12, 0)
	end
	table.insert(sign.lines, { label = label, stroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke, high = high })
	return label
end

-- An outline is in pixels, whatever the distance: this keeps it a tenth of the letters, in half pixels.
local function outline(sign: Sign, distance: number, pixels: number)
	local each = math.floor(pixels / math.max(distance, 1) * 2 + 0.5) / 2 -- pixels of a stud
	if each == sign.outline then
		return
	end
	sign.outline = each
	for _, line in sign.lines do
		line.stroke.Thickness = math.clamp(math.floor(each * line.high * 0.2 + 0.5) / 2, 1, 5)
	end
	if sign.border then
		sign.border.Thickness = math.clamp(math.floor(each * 0.2 + 0.5) / 2, 1, 5)
	end
end

local function showCube(cube, weather): Sign?
	local text, family = PlotSigns.cubeText(cube:GetAttribute("Income"), cube:GetAttribute("WingType"), weather)
	if not text then
		removeSign(cube)
		return nil
	end
	local sign = signs[cube]
	if not sign then
		local back = (cube:GetAttribute("Cube") or 0) > Catalog.constants.plotCubes
		sign = newSign(cube, LABEL, if back then BACK else FRONT)
		addLine(sign, sign.gui, "Income", 0.31 * LABEL.Y, { light = "number", box = UDim2.fromScale(1, 0.31), position = UDim2.fromScale(0, 0.68) })
		sign.gui.Parent = cube
	end
	if sign.drawn ~= text then
		sign.drawn = text
		local label = sign.lines[1].label
		label.Text = text
		label.TextColor3 = rgb(if family then UiTheme.plates[FamilyLook[family].color].top else UiTheme.light.number)
	end
	return sign
end

local function isOwn(plot): boolean
	return plot ~= nil and plot:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
end

-- How wide a text of this height is, in studs.
local function wideOf(text: string, high: number): number
	return Ui.textBounds(text, "display", 100).X / 100 * high + 0.1
end

local function newPlateSign(plate): Sign
	local sign = newSign(plate, PLATE, PLATE_UP)
	local gui = sign.gui
	local coin = UiKit.icon(gui, "coins")
	coin.Name = "Coin"
	coin.Size = UDim2.fromScale(PILE / PLATE.X, PILE / PLATE.Y)
	sign.coin = coin
	addLine(sign, gui, "Pile", PILE, { light = "number", align = Enum.TextXAlignment.Left }) -- close to its coin
	addLine(sign, gui, "Words", WORDS, { box = UDim2.fromScale(1, WORDS / PLATE.Y), position = UDim2.fromScale(0, 1 - WORDS / PLATE.Y) })
	-- not UiKit.tag: its corners and edges are in pixels, too thick from afar
	local tag = Instance.new("Frame")
	tag.Name = "Tag"
	tag.BackgroundColor3 = Color3.new(1, 1, 1)
	tag.BorderSizePixel = 0
	tag.AnchorPoint = Vector2.new(0.5, 1)
	tag.Position = UDim2.fromScale(0.5, 0.98)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = tag
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(rgb(UiTheme.plates.red.top), rgb(UiTheme.plates.red.bottom))
	shade.Rotation = 90
	shade.Parent = tag
	local border = Instance.new("UIStroke")
	border.Color = rgb(UiTheme.outline)
	border.Parent = tag
	addLine(sign, tag, "Text", WORDS * 0.8, { box = UDim2.fromScale(1, 0.8), position = UDim2.fromScale(0, 0.1) })
	tag.Parent = gui
	sign.tag, sign.border = tag, border
	gui.Parent = plate
	return sign
end

local function showPlate(plate): Sign?
	local plot = plate.Parent
	if not plot or plot:GetAttribute("OwnerUserId") == nil then
		removeSign(plate)
		return nil
	end
	local function get(name)
		return plot:GetAttribute(name)
	end
	local pile, words, warning =
		PlotSigns.plateText(get("Pile"), get("Income"), get("PileFull"), isOwn(plot), get("Collecting") == true)
	if not words then
		removeSign(plate)
		return nil
	end
	local sign = signs[plate] or newPlateSign(plate)
	local key = (pile or "") .. "|" .. words .. "|" .. tostring(warning)
	if sign.drawn == key then
		return sign
	end
	sign.drawn = key
	local coin, tag = sign.coin :: ImageLabel, sign.tag :: Frame
	local number, below, inTag = sign.lines[1].label, sign.lines[2].label, sign.lines[3].label
	coin.Visible, number.Visible = pile ~= nil, pile ~= nil
	if pile then
		-- coin and number together stand in the middle
		local wide = math.min(wideOf(pile, PILE), PLATE.X - PILE - GAP)
		local left = (PLATE.X - PILE - GAP - wide) / 2
		coin.Position = UDim2.fromScale(left / PLATE.X, 0)
		number.Text = pile
		number.Size = UDim2.fromScale(wide / PLATE.X, PILE / PLATE.Y)
		number.Position = UDim2.fromScale((left + PILE + GAP) / PLATE.X, 0)
	end
	below.Visible, tag.Visible = not warning, warning == true
	if warning then
		inTag.Text = words
		tag.Size = UDim2.fromScale(math.min(wideOf(words, WORDS * 0.8) + 0.6, PLATE.X * 0.98) / PLATE.X, WORDS / PLATE.Y)
	else
		below.Text = words
	end
	return sign
end

local function refresh()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, weather = camera.CFrame.Position, workspace:GetAttribute("SpaceWeather")
	local pixels = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) / 2)) -- of a stud, one stud away
	local near = {}
	for name, show in { PlotCube = showCube, PlotPlate = showPlate } do
		for _, part in CollectionService:GetTagged(name) do
			local distance = (part.Position - eye).Magnitude
			if distance <= KEEP then
				near[part] = true
				local sign = show(part, weather)
				if sign then
					outline(sign, distance, pixels)
				end
			end
		end
	end
	for part in signs do
		if not near[part] then
			removeSign(part) -- far away, or streamed out: the same part comes back with its children
		end
	end
end

-- One Coin from a place in the world to the player, who may walk on meanwhile.
local function flyCoin(root, from: Vector3, delay: number)
	local gui = newBoard("PlotCoin", root, Vector2.new(1.6, 1.6))
	gui.StudsOffsetWorldSpace = from - root.Position
	UiKit.icon(gui, "coins")
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(
		gui,
		TweenInfo.new(FLIGHT, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, delay),
		{ StudsOffsetWorldSpace = Vector3.zero }
	):Play()
	task.delay(delay + FLIGHT, function()
		gui:Destroy()
	end)
end

local function onCollected()
	Sounds.play("coins_sell")
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or GuiService.ReducedMotionEnabled then
		return
	end
	local places = {}
	for _, name in { "PlotCube", "PlotPlate" } do -- the plate alone when the cubes are empty by now
		for _, part in CollectionService:GetTagged(name) do
			if isOwn(part.Parent) and (name == "PlotPlate" or part:GetAttribute("Income")) then
				table.insert(places, part.Position)
			end
		end
		if #places > 0 then
			break
		end
	end
	if #places == 0 then
		return
	end
	for i = 1, COINS do
		local spread = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 3
		flyCoin(root, places[(i - 1) % #places + 1] + spread, i * 0.05)
	end
end

function PlotSigns.start()
	task.spawn(function()
		Remotes.event("PlotCollected").OnClientEvent:Connect(onCollected)
	end)
	while true do
		local ok, err = pcall(refresh)
		if not ok then
			warn("PlotSigns: " .. tostring(err))
		end
		task.wait(STEP)
	end
end

return PlotSigns

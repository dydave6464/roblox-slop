-- The pieces of the interface: plates, text, buttons, cards, tiles, counters, bars. Colours come from UiTheme,
-- pictures from Assets.art; all numbers are design pixels (see UiScreen). Whoever draws a screen puts these
-- together and never sets colours, corners or outlines itself.
--
-- `color` is a name in UiTheme.plates or a rarity. What goes on a plate is a child of its `face`: that part
-- moves when a button is pressed. Decoration carries the attribute UiSkin and stays when UiKit.clear empties it:
-- so does every corner, outline, gradient, layout and padding made here.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local Sounds = require(script.Parent.Sounds)
local UiScreen = require(script.Parent.UiScreen)
local WingPicture = require(script.Parent.WingPicture)

local UiKit = {}

export type Plate = { frame: Frame, face: Frame, setColor: (string) -> () }
export type Wing = WingPicture.Wing

local DISPLAY = Font.fromEnum(Enum.Font.LuckiestGuy)
local BODY = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
local DISPLAY_DROP = 0.143 -- the display font sits this much of its size too high (measured in Studio)
local ROBUX = utf8.char(0xE002)

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end
local OUTLINE = rgb(UiTheme.outline)
local WHITE = Color3.new(1, 1, 1)

local function make(class: string, parent: Instance?, props: { [string]: any }): any
	local instance = Instance.new(class)
	for key, value in props do
		(instance :: any)[key] = value
	end
	if string.sub(class, 1, 2) == "UI" then
		instance:SetAttribute("UiSkin", true)
	end
	instance.Parent = parent
	return instance
end

local function block(parent: Instance?, props: { [string]: any }): Frame
	props.BorderSizePixel = 0
	return make("Frame", parent, props)
end

local function round(parent: Instance, radius: number)
	make("UICorner", parent, { CornerRadius = UDim.new(0, radius) })
end

local function skin(gui: Instance): any
	gui:SetAttribute("UiSkin", true)
	return gui
end

local function shades(color: string): (ColorSequence, Color3)
	if color == "exclusive" then
		local keys = {}
		for i, c in UiTheme.rainbow do
			table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#UiTheme.rainbow - 1), rgb(c)))
		end
		return ColorSequence.new(keys), rgb(UiTheme.rainbowLip)
	end
	local plate = (UiTheme.plates :: any)[color] or (UiTheme.rarity :: any)[color]
	if not plate then
		warn("UiKit: no colour called " .. tostring(color))
		plate = UiTheme.plates.grey
	end
	return ColorSequence.new(rgb(plate.top), rgb(plate.bottom)), rgb(plate.lip)
end

-- Destroys what is on a face or a window's body, also a layout or padding put there, and keeps its decoration.
function UiKit.clear(gui: Instance)
	for _, child in gui:GetChildren() do
		if not child:GetAttribute("UiSkin") then
			child:Destroy()
		end
	end
end

---------------------------------------------------------------- motion
local function reduced(): boolean
	return GuiService.ReducedMotionEnabled == true
end

local function glide(gui: Instance, seconds: number, goals: { [string]: any }, style: Enum.EasingStyle?)
	if reduced() then
		for key, value in goals do
			(gui :: any)[key] = value
		end
	else
		TweenService:Create(gui, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals):Play()
	end
end

local function scaleOf(gui: Instance): UIScale
	return (gui:FindFirstChildOfClass("UIScale") :: any) or make("UIScale", gui, {})
end

-- Grows gui from a share of its size to all of it, with a small bounce. Nothing with Reduced Motion.
function UiKit.pop(gui: GuiObject, from: number, seconds: number)
	if not reduced() then
		local scale = scaleOf(gui)
		scale.Scale = from
		glide(scale, seconds, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

-- The one loop: whatever moves by itself and is seen, and counters on their way to a new number.
type Moving = { gui: GuiObject, step: (number) -> (), smooth: boolean, rest: (() -> ())? }
type Count = { label: TextLabel, from: number, to: number, since: number, text: string, format: (number) -> string }
local moving: { [Moving]: boolean } = {} -- one part may have several
local seen: { Moving } = {} -- those that are seen now
local counts: { [TextLabel]: Count } = {}
local loop: RBXScriptConnection? = nil
local watching = false
local pending = 0
local COUNT_SECONDS = 0.4

local function countNow(count: Count): number
	local t = math.clamp((os.clock() - count.since) / COUNT_SECONDS, 0, 1)
	return count.from + (count.to - count.from) * (1 - (1 - t) ^ 2)
end

local function stepCounts()
	for label, count in counts do
		if os.clock() - count.since >= COUNT_SECONDS or not label.Parent then
			label.Text = count.text -- the exact words, not a rounded last step
			counts[label] = nil
		else
			label.Text = count.format(countNow(count))
		end
	end
end

local function stepMoving(dt: number)
	pending += dt
	local passed = pending
	local often = passed >= (if UserInputService.TouchEnabled then 1 / 20 else 1 / 30)
	if often then
		pending = 0
	end
	if reduced() then
		return
	end
	for _, one in table.clone(seen) do
		if not moving[one] then -- one before it has ended it
			continue
		elseif one.smooth then
			one.step(dt)
		elseif often then
			one.step(passed)
		end
	end
end

local function checkLoop()
	if not loop and (#seen > 0 or next(counts) ~= nil) then
		pending = 0
		loop = RunService.RenderStepped:Connect(function(dt)
			stepCounts()
			if #seen > 0 then
				stepMoving(dt)
			end
			if #seen == 0 and next(counts) == nil and loop then
				loop:Disconnect()
				loop = nil
			end
		end)
	end
end

local function isShown(gui: GuiObject): boolean
	local at, size = gui.AbsolutePosition, gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return false
	end
	local node: Instance? = gui
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
			if node ~= gui and node.ClipsDescendants then
				local p, s = node.AbsolutePosition, node.AbsoluteSize
				if at.X + size.X <= p.X or at.X >= p.X + s.X or at.Y + size.Y <= p.Y or at.Y >= p.Y + s.Y then
					return false
				end
			end
		elseif node:IsA("LayerCollector") then
			return node.Enabled and node:FindFirstAncestorOfClass("PlayerGui") ~= nil
		end
		node = node.Parent
	end
	return false
end

local function look()
	table.clear(seen)
	local still = reduced()
	for one in moving do
		if still and one.rest then
			one.rest()
		elseif not still and isShown(one.gui) then
			table.insert(seen, one)
		end
	end
	checkLoop()
end

--[[ UiKit.animate(gui, step, smooth?, rest?) -> stop
step(dt) runs while gui is seen and the player wants motion: 30 times a second, 20 on a touch screen; smooth: every
frame, for one large thing. rest: puts it as it should stand with Reduced Motion. It ends with gui. A part can have
several, each with its own stop. Whether gui is seen is looked up twice a second. ]]
function UiKit.animate(gui: GuiObject, step: (number) -> (), smooth: boolean?, rest: (() -> ())?): () -> ()
	local one: Moving = { gui = gui, step = step, smooth = smooth == true, rest = rest }
	moving[one] = true
	local ending: RBXScriptConnection
	local function stop()
		moving[one] = nil
		ending:Disconnect()
		local at = table.find(seen, one)
		if at then
			table.remove(seen, at)
		end
	end
	ending = gui.Destroying:Connect(stop)
	if watching then
		look()
	else
		watching = true
		task.spawn(function()
			while next(moving) ~= nil do
				look()
				task.wait(0.5)
			end
			table.clear(seen)
			watching = false
		end)
	end
	return stop
end

---------------------------------------------------------------- pictures
--[[ UiKit.icon(parent, art, props?) -> ImageLabel
A picture of Assets.art, or an older one of Assets.icons. props: size, position, anchor, shadow (a dark copy
below it), tint (white pictures only), turn (degrees), z. ]]
function UiKit.icon(parent: Instance, art: string, props: any?): ImageLabel
	props = props or {}
	local def = (Assets.art :: any)[art] or (Assets.icons :: any)[art]
	if not def then
		warn("UiKit.icon: no picture called " .. tostring(art))
	end
	local function picture(on: Instance, name: string): ImageLabel
		return make("ImageLabel", on, {
			Name = name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = if def then def.image else "",
			ScaleType = Enum.ScaleType.Fit,
			Rotation = props.turn or 0,
			ZIndex = props.z or 2,
		})
	end
	local image = picture(nil :: any, "Icon")
	image.Size = props.size or UDim2.fromScale(1, 1)
	image.Position = props.position or UDim2.new()
	image.AnchorPoint = props.anchor or Vector2.zero
	if def and def.color then
		image.ImageColor3 = rgb(def.color)
	end
	if props.tint and def and (def.white or def.tint) then
		image.ImageColor3 = props.tint
	end
	if props.shadow then
		-- beside it, not in it: a child would lie over its parent
		local shadow = picture(parent, "Shadow")
		shadow.Size = image.Size
		shadow.Position = image.Position + UDim2.fromOffset(0, 3)
		shadow.AnchorPoint = image.AnchorPoint
		shadow.ImageColor3 = Color3.new()
		shadow.ImageTransparency = 0.45
		shadow.ZIndex = image.ZIndex - 1
		local function follow()
			shadow.Size, shadow.Position = image.Size, image.Position + UDim2.fromOffset(0, 3)
		end
		image:GetPropertyChangedSignal("Size"):Connect(follow)
		image:GetPropertyChangedSignal("Position"):Connect(follow)
		image.Destroying:Connect(function()
			shadow:Destroy()
		end)
	end
	image.Parent = parent
	return image
end

-- The rays behind goods, cropped to `on` with the same corners.
local function rays(on: GuiObject, radius: number, transparency: number, tint: Color3?)
	local image = skin(make("ImageLabel", on, {
		Name = "Rays",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Image = Assets.art.rays.image,
		ImageColor3 = tint or WHITE,
		ImageTransparency = transparency,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 0,
	}))
	round(image, radius)
	return image
end

---------------------------------------------------------------- plates
--[[ UiKit.plate(parent, color, props?) -> Plate
props: size, position, anchor, corner (14), stroke (4), lip (7), rays, gloss (false: none), name. ]]
function UiKit.plate(parent: Instance?, color: string, props: any?): Plate
	props = props or {}
	local radius, thick, lip = props.corner or 14, props.stroke or 4, props.lip or 7
	local frame = block(nil, {
		Name = props.name or "Plate",
		BackgroundTransparency = 1,
		Size = props.size or UDim2.fromScale(1, 1),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
	})
	local gradient, dark = shades(color)
	local under = skin(block(frame, { Name = "Lip", Size = UDim2.fromScale(1, 1), BackgroundColor3 = dark, ZIndex = 1 }))
	round(under, radius)
	make("UIStroke", under, { Color = OUTLINE, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	local face = skin(block(frame, { Name = "Face", Size = UDim2.new(1, 0, 1, -lip), BackgroundColor3 = WHITE, ZIndex = 2 }))
	face:SetAttribute("Lip", lip)
	round(face, radius)
	local shade: UIGradient = make("UIGradient", face, { Color = gradient, Rotation = if color == "exclusive" then 120 else 90 })
	if props.rays then
		rays(face, radius, 0.8)
	end
	if props.gloss ~= false then
		local gloss = skin(block(face, {
			Name = "Gloss",
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 0.42, -4),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.72,
			ZIndex = 0,
		}))
		round(gloss, math.max(radius - 4, 3))
	end
	frame.Parent = parent
	return {
		frame = frame,
		face = face,
		setColor = function(name: string)
			local now, edge = shades(name)
			shade.Color, under.BackgroundColor3 = now, edge
			shade.Rotation = if name == "exclusive" then 120 else 90
		end,
	}
end

--[[ UiKit.text(parent, text, props) -> TextLabel
props: size; font ("display", or "body": the default with `ink`); ink (a name in UiTheme.ink, for light ground,
no outline) or light (a name in UiTheme.light, with outline); align; wrap; box (UDim2), position, anchor;
fit (smaller until it fits its box, never under what can be read; follows Text). ]]
function UiKit.text(parent: Instance, text: string, props: any): TextLabel
	local font = props.font or (if props.ink then "body" else "display")
	local color = if props.ink then (UiTheme.ink :: any)[props.ink] else (UiTheme.light :: any)[props.light or "text"]
	if not color then
		warn("UiKit.text: no colour called " .. tostring(props.ink or props.light))
		color = UiTheme.ink.text
	end
	local label: TextLabel = make("TextLabel", nil, {
		Name = props.name or "Text",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.box or UDim2.fromScale(1, 1),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		Text = text,
		TextSize = props.size,
		FontFace = if font == "display" then DISPLAY else BODY,
		TextColor3 = rgb(color),
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextWrapped = props.wrap == true,
		TextTruncate = if props.fit and not props.wrap then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		ZIndex = props.z or 3,
	})
	local stroke: UIStroke? = if props.ink then nil else make("UIStroke", label, { Color = OUTLINE, LineJoinMode = Enum.LineJoinMode.Round })
	local drop: UIPadding? = if font == "display" then make("UIPadding", label, {}) else nil
	local function follow()
		if stroke then
			stroke.Thickness = math.max(2, label.TextSize * 0.1)
		end
		if drop then
			-- moved, not made lower: a line that has just enough room keeps it
			local down = math.floor(label.TextSize * DISPLAY_DROP + 0.5)
			drop.PaddingTop, drop.PaddingBottom = UDim.new(0, down), UDim.new(0, -down)
		end
	end
	label.Parent = parent
	if props.fit then
		local function fit()
			local room = UiScreen.sizeOf(label)
			if room.X > 0 and room.Y > 0 then
				label.TextSize = UiScreen.textSize(label.Text, font, props.size, room, props.wrap)
			end
			follow()
		end
		label:GetPropertyChangedSignal("Text"):Connect(fit)
		label:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	else
		label:GetPropertyChangedSignal("TextSize"):Connect(follow)
		follow()
	end
	return label
end

-- A small plate with a word, as wide as the word. props: size (18), position, anchor, height, z.
function UiKit.tag(parent: Instance, text: string, color: string, props: any?): Frame
	props = props or {}
	local size = props.size or 18
	local height = props.height or math.floor(size * 1.7 + 0.5)
	local plate = UiKit.plate(parent, color, {
		name = "Tag",
		size = UDim2.fromOffset(math.ceil(UiScreen.textBounds(text, "display", size).X) + 26, height),
		position = props.position,
		anchor = props.anchor,
		corner = 8,
		stroke = 3,
		lip = 4,
		gloss = false,
	})
	plate.frame.ZIndex = props.z or 5
	UiKit.text(plate.face, text, { size = size })
	return plate.frame
end

-- A key of the keyboard.
function UiKit.key(parent: Instance, text: string, props: any?): Frame
	props = props or {}
	local side = props.side or 34
	local plate = UiKit.plate(parent, "white", {
		name = "Key",
		size = UDim2.fromOffset(math.max(side, math.ceil(UiScreen.textBounds(text, "display", side * 0.66).X) + 16), side),
		position = props.position,
		anchor = props.anchor,
		corner = 9,
		stroke = 3,
		lip = 5,
		gloss = false,
	})
	plate.frame.ZIndex = props.z or 6
	UiKit.text(plate.face, text, { size = math.floor(side * 0.66), font = "display", ink = "text" })
	return plate.frame
end

-- The red disc on a corner: something to do there.
function UiKit.badge(parent: Instance, text: string, props: any?): Frame
	props = props or {}
	local side = props.side or 34
	local plate = UiKit.plate(parent, "red", {
		name = "Badge",
		size = UDim2.fromOffset(side, side),
		position = props.position or UDim2.new(1, -side * 0.7, 0, -side * 0.3),
		anchor = props.anchor,
		corner = math.ceil(side / 2),
		stroke = 3,
		lip = 3,
		gloss = false,
	})
	plate.frame.ZIndex = props.z or 7
	UiKit.text(plate.face, text, { size = math.floor(side * 0.68) })
	return plate.frame
end

--[[ UiKit.bar(parent, color, props?) -> { frame, set(share, text?), setColor(color) }
props: size, position, anchor, textSize, corner, stroke, name. ]]
function UiKit.bar(parent: Instance, color: string, props: any?): any
	props = props or {}
	local radius = props.corner or 9
	local track = block(nil, {
		Name = props.name or "Bar",
		Size = props.size or UDim2.fromScale(1, 1),
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		BackgroundColor3 = WHITE,
		ZIndex = props.z or 2,
	})
	round(track, radius)
	make("UIStroke", track, { Color = OUTLINE, Thickness = props.stroke or 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	make("UIGradient", track, { Color = ColorSequence.new(rgb(UiTheme.track.top), rgb(UiTheme.track.bottom)), Rotation = 90 })
	-- cut by its own width, so that the left end keeps its corners at every share
	local fill = skin(block(track, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, Visible = false, ZIndex = 1 }))
	round(fill, radius)
	local shade: UIGradient = make("UIGradient", fill, { Color = (shades(color)), Rotation = 90 })
	local label: TextLabel? = nil
	track.Parent = parent
	local bar = { frame = track }
	function bar.set(share: number, text: string?)
		share = if share == share then math.clamp(share, 0, 1) else 0
		fill.Visible = share > 0
		fill.Size = UDim2.fromScale(share, 1)
		if text and not label then
			label = UiKit.text(track, text, { size = props.textSize or 24, fit = true, box = UDim2.new(1, -8, 1, 0), position = UDim2.fromOffset(4, 0) })
		end
		if label then
			label.Text = text or ""
		end
	end
	function bar.setColor(name: string)
		shade.Color = (shades(name))
	end
	return bar
end

-- A dark strip with picture (nil: none, more room for the words), name and value. props: size, position, textSize (20), valueSize (26).
function UiKit.stat(parent: Instance, art: string?, name: string, value: string, props: any?): Frame
	props = props or {}
	local strip = block(parent, {
		Name = "Stat",
		Size = props.size or UDim2.new(1, 0, 0, 36),
		Position = props.position or UDim2.new(),
		BackgroundColor3 = rgb(UiTheme.strip.color),
		BackgroundTransparency = 1 - UiTheme.strip.alpha,
		ZIndex = 3,
	})
	round(strip, 9)
	local high = strip.Size.Y.Offset
	local from = if art then high + 8 else 8
	if art then
		UiKit.icon(strip, art, { size = UDim2.fromOffset(high - 2, high - 2), position = UDim2.fromOffset(4, 1) })
	end
	local valueSize = props.valueSize or 26
	local wide = math.ceil(UiScreen.textBounds(value, "display", valueSize).X) + 8
	UiKit.text(strip, name, {
		name = "Name", size = props.textSize or 20, font = "body", light = "text", fit = true, align = Enum.TextXAlignment.Left,
		box = UDim2.new(1, -(from + 2 + wide + 10), 1, 0), position = UDim2.fromOffset(from, 0),
	})
	UiKit.text(strip, value, {
		name = "Value", size = valueSize, align = Enum.TextXAlignment.Right,
		box = UDim2.new(0, wide, 1, 0), position = UDim2.new(1, -wide - 8, 0, 0),
	})
	return strip
end

---------------------------------------------------------------- premium
local premiums: { [GuiObject]: boolean } = {}

-- Rainbow, glow, sparkles, shine: only for what is sold for Robux and for Exclusive wings.
function UiKit.premium(plate: Plate)
	local root = plate.frame
	if premiums[root] then
		return
	end
	premiums[root] = true
	plate.setColor("exclusive")
	local def = Assets.art.premium_glow
	local glow = skin(make("ImageLabel", root, {
		Name = "Glow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-22, -22),
		Size = UDim2.new(1, 44, 1, 44),
		Image = def.image,
		ImageColor3 = rgb(UiTheme.premiumGlow),
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(def.slice[1], def.slice[2], def.slice[3], def.slice[4]),
		SliceScale = def.scale,
		ZIndex = 0,
	}))
	glow.Interactable = false
	local clip = skin(block(plate.face, {
		Name = "ShineClip", BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 1,
		Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8),
	}))
	local shine: ImageLabel = make("ImageLabel", clip, {
		Name = "Shine", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.4, 0.5),
		Size = UDim2.fromScale(0.6, 1.4), Image = Assets.art.shine.image, ImageTransparency = 0.55, Visible = false,
	})
	local sparkles = {}
	for _, spot in { { 0.12, 0.2, 40 }, { 0.88, 0.16, 46 }, { 0.86, 0.62, 34 }, { 0.12, 0.66, 32 } } do
		table.insert(sparkles, skin(make("ImageLabel", plate.face, {
			Name = "Sparkle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(spot[1], spot[2]),
			Size = UDim2.fromOffset(spot[3], spot[3]), Image = Assets.art.sparkle.image, ImageColor3 = rgb(UiTheme.premiumGlow),
			ImageTransparency = 0.3, ZIndex = 6,
		})))
	end
	root.Destroying:Connect(function()
		premiums[root] = nil
	end)
	local gradient = plate.face:FindFirstChildOfClass("UIGradient") :: UIGradient
	local elapsed = 0
	UiKit.animate(root, function(dt)
		elapsed += dt
		gradient.Rotation = 120 + elapsed * 60 % 360 -- a turn in 6 s
		local t = (elapsed % 4) / 0.9 -- a sweep every 4 s
		shine.Visible = t <= 1
		shine.Position = UDim2.fromScale(-0.4 + 1.8 * t, 0.5)
		for i, sparkle in sparkles do
			local wave = math.abs(math.sin(elapsed * 1.7 + i * 2.1))
			sparkle.ImageTransparency = 1 - wave
			sparkle.Rotation = wave * 45
		end
	end, false, function()
		shine.Visible = false
	end)
end

---------------------------------------------------------------- buttons
type Button = {
	gui: TextButton, plate: Plate, content: Frame, props: any, ring: Frame?, cover: Frame?, coverText: TextLabel?,
	enabled: boolean, busy: boolean, text: string, color: string, need: string?, progress: number?,
	size: Vector2, -- for which it was drawn
}
local buttons: { [TextButton]: Button } = {}
local LEFT = Enum.TextXAlignment.Left

local function drawPrice(content: Frame, words: string, price: any, size: number, room: Vector2)
	local gap, text = 8, tostring(price.text)
	local robux = price.art == "robux"
	local function widths(n: number): (number, number, number)
		return if words == "" then 0 else math.ceil(UiScreen.textBounds(words, "display", n).X) + 6,
			math.floor(n * 1.35),
			math.ceil(UiScreen.textBounds(text, "display", n).X) + 6
	end
	local a, b, c = widths(size)
	while size > UiScreen.minText() and room.X > 0 and a + b + c + (if a > 0 then 2 else 1) * gap > room.X do
		size -= 1
		a, b, c = widths(size)
	end
	if a > 0 and room.X > 0 and a + b + c + 2 * gap > room.X then -- the price says enough
		words, a = "", 0
	end
	local x = -(a + b + c + (if a > 0 then 2 else 1) * gap) / 2
	if a > 0 then
		UiKit.text(content, words, { name = "Words", size = size, align = LEFT, box = UDim2.new(0, a, 1, 0), position = UDim2.new(0.5, x, 0, 0) })
		x += a + gap
	end
	if robux then
		UiKit.text(content, ROBUX, { name = "Robux", size = size, font = "body", light = "text", box = UDim2.new(0, b, 1, 0), position = UDim2.new(0.5, x, 0, 0) })
	else
		UiKit.icon(content, price.art, { size = UDim2.fromOffset(b, b), position = UDim2.new(0.5, x, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true })
	end
	x += b + gap
	UiKit.text(content, text, { name = "Price", size = size, align = LEFT, box = UDim2.new(0, c, 1, 0), position = UDim2.new(0.5, x, 0, 0) })
end

local function drawButton(b: Button)
	local props, content = b.props, b.content
	local live = b.enabled and not b.busy
	b.gui:SetAttribute("UiEnabled", live)
	b.plate.setColor(if live then b.color else "grey")
	UiKit.clear(content)
	b.size = UiScreen.sizeOf(b.gui)
	local high = b.size.Y
	if high <= 0 then
		high = props.size.Y.Offset
	end
	local size = props.textSize or math.clamp(math.floor(high * 0.42), 18, 50)
	local wide = UiScreen.sizeOf(content).X
	if b.busy then
		UiKit.text(content, "...", { size = size })
	elseif not b.enabled and b.need then
		local side = math.min(math.floor(high * 0.66), 48)
		UiKit.icon(content, "lock", { size = UDim2.fromOffset(side, side), position = UDim2.new(0, 6, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true })
		local bar = b.progress ~= nil and high >= 46
		local thick = math.clamp(math.floor(high * 0.25), 10, 18)
		UiKit.text(content, b.need, {
			name = "Need", size = math.min(size, if bar and high < 56 then 18 else 22), fit = true, align = LEFT,
			box = UDim2.new(1, -side - 18, 1, if bar then -thick - 8 else 0), position = UDim2.fromOffset(side + 12, 0),
		})
		if bar then
			UiKit.bar(content, "gold", {
				size = UDim2.new(1, -side - 24, 0, thick), position = UDim2.new(0, side + 14, 1, -thick - 6), corner = 7, stroke = 3,
			}).set(b.progress :: number)
		end
	elseif props.price then
		drawPrice(content, b.text, props.price, size, Vector2.new(math.max(wide - 12, 0), high))
	elseif props.art and props.stack then -- a menu button: picture above, word below
		local line = math.ceil(size * 1.25)
		local side = props.artSize or math.floor(high - line - 4)
		UiKit.icon(content, props.art, {
			size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, 0, 1, -line - side + 4), anchor = Vector2.new(0.5, 0),
			shadow = true, turn = props.turn,
		})
		UiKit.text(content, b.text, { size = size, fit = true, box = UDim2.new(1, -6, 0, line), position = UDim2.new(0, 3, 1, -line - 1) })
	elseif props.art and b.text == "" then
		UiKit.icon(content, props.art, {
			size = UDim2.fromScale(0.78, 0.78), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true, turn = props.turn,
		})
	elseif props.art then
		local side = math.floor(high * 0.62)
		UiKit.icon(content, props.art, { size = UDim2.fromOffset(side, side), position = UDim2.new(0, 8, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true, turn = props.turn })
		UiKit.text(content, b.text, { size = size, fit = true, box = UDim2.new(1, -side - 20, 1, 0), position = UDim2.fromOffset(side + 12, 0) })
	else
		UiKit.text(content, b.text, { size = size, fit = true, box = UDim2.new(1, -12, 1, 0), position = UDim2.fromOffset(6, 0) })
	end
end

-- The cyan ring outside the outline of a plate's frame; radius: the corner of the plate. For the chosen thing, today,
-- the tracked place. Buttons and tiles make their own (selected).
function UiKit.ring(frame: GuiObject, radius: number): Frame
	local ring = skin(block(frame, { Name = "Ring", Position = UDim2.fromOffset(-9, -9), Size = UDim2.new(1, 18, 1, 18), BackgroundColor3 = rgb(UiTheme.selected), ZIndex = 0 }))
	round(ring, radius + 8)
	make("UIStroke", ring, { Color = OUTLINE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	return ring
end

--[[ UiKit.button(parent, props) -> TextButton
props: size, position, anchor, color, onClick; text, art (picture beside the text; stack: above it; artSize, turn),
textSize, key (a cap on the corner), price { art, text } (art "robux" for Roblox's sign; the text goes when
there is no room for both), corner, lip, stroke,
rays, quiet (no click sound), inset (what is drawn is smaller than what can be hit),
covered (so much of the right end lies under something: the words keep out of it), name. The button's Text can be set later. States: UiKit.setButton. ]]
function UiKit.button(parent: Instance, props: any): TextButton
	local gui: TextButton = make("TextButton", nil, {
		Name = props.name or "Button",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Size = props.size,
		Position = props.position or UDim2.new(),
		AnchorPoint = props.anchor or Vector2.zero,
		Text = props.text or "",
		TextTransparency = 1,
		ZIndex = props.z or 4,
	})
	local high = props.size.Y.Offset
	local lip = props.lip or (if high >= 64 then 10 elseif high >= 44 then 7 else 5)
	local radius = props.corner or 14
	-- in the middle, so that it grows and shrinks about it
	local plate = UiKit.plate(gui, props.color, {
		corner = radius, stroke = props.stroke or (if high >= 64 then 5 else 4), lip = lip, rays = props.rays,
		anchor = Vector2.new(0.5, 0.5), position = UDim2.fromScale(0.5, 0.5),
		size = UDim2.new(1, -2 * (props.inset or 0), 1, -2 * (props.inset or 0)),
	})
	local light = skin(block(plate.face, { Name = "Light", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = 9 }))
	round(light, radius)
	local content = skin(block(plate.face, { Name = "Content", Size = UDim2.new(1, -(props.covered or 0), 1, 0), BackgroundTransparency = 1, ZIndex = 3 }))
	if props.key then
		UiKit.key(gui, props.key, { position = UDim2.fromOffset(-10, -12) })
	end
	local b: Button = {
		gui = gui, plate = plate, content = content, props = props, enabled = true, busy = false, text = props.text or "", color = props.color,
		size = Vector2.zero,
	}
	buttons[gui] = b
	gui.Destroying:Connect(function()
		buttons[gui] = nil
	end)
	gui.Parent = parent
	drawButton(b)

	-- in design pixels: a window that opens, or another screen, only scales what is drawn
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local now = UiScreen.sizeOf(gui)
		if now.X > 0 and now.Y > 0 and (math.abs(now.X - b.size.X) > 1 or math.abs(now.Y - b.size.Y) > 1) then
			drawButton(b)
		end
	end)
	gui:GetPropertyChangedSignal("Text"):Connect(function()
		if gui.Text ~= b.text then
			b.text = gui.Text
			drawButton(b)
		end
	end)
	local scale = scaleOf(plate.frame)
	gui:GetPropertyChangedSignal("GuiState"):Connect(function()
		local live = b.enabled and not b.busy
		local pressed = live and gui.GuiState == Enum.GuiState.Press
		local hover = live and gui.GuiState == Enum.GuiState.Hover
		light.BackgroundTransparency = if hover then 0.92 else 1
		plate.face.Position = UDim2.fromOffset(0, if pressed then lip - 2 else 0)
		if not reduced() then
			local style = if pressed or hover then Enum.EasingStyle.Quad else Enum.EasingStyle.Back
			glide(scale, if pressed then 0.06 elseif hover then 0.12 else 0.18, { Scale = if pressed then 0.97 elseif hover then 1.05 else 1 }, style)
		end
	end)
	gui.Activated:Connect(function()
		if b.enabled and not b.busy then
			if not props.quiet then
				Sounds.play("ui_click")
			end
			props.onClick()
		end
	end)
	return gui
end

--[[ UiKit.setButton(button, state)
Only the given fields change; false takes away need, progress, cooldown. enabled (true also ends busy, need and
progress); text; color; price; art; need ("Need 4.84Qa") and progress (0 to 1), shown while not enabled; busy
(waits for the server); selected; cooldown { share, text } (share still covered; cheap enough for every frame). ]]
function UiKit.setButton(button: TextButton, state: any)
	local b = buttons[button]
	if not b then
		return
	end
	local anew = false
	local function set(key: string, value: any)
		if (b :: any)[key] ~= value then
			(b :: any)[key] = value
			anew = true
		end
	end
	if state.enabled ~= nil then
		set("enabled", state.enabled)
		if state.enabled then
			set("busy", false)
			set("need", nil)
			set("progress", nil)
		end
	end
	for _, key in { "busy", "color" } do
		if state[key] ~= nil then
			set(key, state[key])
		end
	end
	for _, key in { "need", "progress" } do
		if state[key] ~= nil then
			set(key, state[key] or nil)
		end
	end
	local function swap(key: string, value: any)
		b.props = table.clone(b.props)
		b.props[key] = value or nil
		anew = true
	end
	if state.price ~= nil then
		local old, new = b.props.price or { art = "", text = "" }, state.price or { art = "", text = "" }
		if old.art ~= new.art or old.text ~= new.text then
			swap("price", state.price)
		end
	end
	if state.art ~= nil and (state.art or nil) ~= b.props.art then
		swap("art", state.art)
	end
	if state.text ~= nil and state.text ~= b.text then
		b.text = state.text
		button.Text = state.text
		anew = true
	end
	if anew then
		drawButton(b)
	end
	if state.selected ~= nil then
		if state.selected and not b.ring then
			b.ring = UiKit.ring(b.plate.frame, b.props.corner or 14)
		end
		if b.ring then
			b.ring.Visible = state.selected
		end
	end
	if state.cooldown ~= nil then
		if state.cooldown and not b.cover then
			local cover = skin(block(b.plate.face, { Name = "Cover", BackgroundColor3 = rgb(UiTheme.strip.color), BackgroundTransparency = 0.28, ZIndex = 7 }))
			round(cover, b.props.corner or 14)
			b.cover = cover
			b.coverText = UiKit.text(b.plate.face, "", { name = "CoverText", size = math.max(20, math.floor(b.props.size.Y.Offset * 0.4)), z = 8 })
			skin(b.coverText :: TextLabel)
		end
		if b.cover and b.coverText then
			local share = if state.cooldown then math.clamp(state.cooldown.share, 0, 1) else 0
			b.cover.Visible = share > 0
			b.cover.Size = UDim2.fromScale(1, share)
			b.coverText.Text = if state.cooldown then state.cooldown.text or "" else ""
		end
	end
end

---------------------------------------------------------------- goods
-- Stars side by side about a point of `parent`.
function UiKit.stars(parent: Instance, count: number, side: number, position: UDim2)
	for i = 1, count do
		UiKit.icon(parent, "star", {
			size = UDim2.fromOffset(side, side), anchor = Vector2.new(0.5, 0.5), shadow = true, z = 5,
			position = position + UDim2.fromOffset((i - (count + 1) / 2) * side * 0.88, 0),
		}).Name = "Star"
	end
end

--[[ UiKit.card(parent, rarity, props) -> Card
A tall card for a shop. props: size (offsets; 200 wide and more: large text), name, premium, position, onClick.
Card: frame (TextButton), plate, picture (Frame, white ground), goods (the part of the picture that a tag leaves
free: for the wings), below (Frame under the picture), tag(text, color)
over the picture's lower edge, stat(art, name, value) (one line each), button(props) over the lower edge of the card. ]]
function UiKit.card(parent: Instance, rarity: string, props: any): any
	local wide, high = props.size.X.Offset, props.size.Y.Offset
	local large = wide >= 200
	local inset, head = if large then 12 else 7, if large then 54 else 30
	local buttonHigh, over = if large then 72 else 48, if large then 24 else 0
	local line, strip = if large then 40 else 24, if large then 36 else 23
	local below = (if large then 3 * line + 6 else 2 * line) + (buttonHigh - over) + (if large then 38 else 14)
	local pictureHigh = math.max(high - head - below, 40)
	local tagSize = if large then 20 else math.max(16, UiScreen.minText())
	local gui: TextButton = make("TextButton", nil, {
		Name = "Card", BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "", Size = props.size, Position = props.position or UDim2.new(),
	})
	gui.Active = props.onClick ~= nil
	local plate = UiKit.plate(gui, rarity, { corner = if large then 18 else 13, stroke = if large then 5 else 4, lip = if large then 9 else 6, rays = true, gloss = false })
	if props.premium then
		UiKit.premium(plate)
	end
	local face = plate.face
	UiKit.text(face, props.name, {
		name = "Name", size = if large then 32 else 18, fit = true, box = UDim2.new(1, -12, 0, head - 6), position = UDim2.fromOffset(6, 3),
	})
	local picture = block(face, {
		Name = "Picture", Position = UDim2.fromOffset(inset, head), Size = UDim2.new(1, -2 * inset, 0, pictureHigh), BackgroundColor3 = WHITE, ZIndex = 2,
	})
	round(picture, 12)
	make("UIStroke", picture, { Color = OUTLINE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	local tint = if rarity == "exclusive" then rgb(UiTheme.premiumGlow) else shades(rarity).Keypoints[2].Value
	rays(picture, 12, 0.76, tint)
	local goods = block(picture, { Name = "Goods", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, if large then -12 else 7 - math.floor(tagSize * 1.7 + 0.5)), ZIndex = 2 })
	local under = block(face, {
		Name = "Below", BackgroundTransparency = 1, ZIndex = 2,
		Position = UDim2.fromOffset(inset, head + pictureHigh + (if large then 24 else 6)),
		Size = UDim2.new(1, -2 * inset, 0, below - (buttonHigh - over) - (if large then 24 else 14)),
	})
	if props.onClick then
		gui.Activated:Connect(function()
			Sounds.play("ui_click")
			props.onClick()
		end)
	end
	gui.Parent = parent
	local lines = 0
	return {
		frame = gui,
		plate = plate,
		picture = picture,
		goods = goods,
		below = under,
		tag = function(text: string, color: string)
			UiKit.tag(face, text, color, {
				size = tagSize, anchor = Vector2.new(0.5, if large then 0.5 else 1),
				position = UDim2.new(0.5, 0, 0, head + pictureHigh + (if large then 0 else 3)),
			})
		end,
		stat = function(art: string, name: string, value: string)
			UiKit.stat(under, art, name, value, {
				size = UDim2.new(1, 0, 0, strip), position = UDim2.fromOffset(0, lines * line),
				textSize = if large then 20 else 16, valueSize = if large then 26 else 18,
			})
			lines += 1
		end,
		button = function(own: any): TextButton
			own = table.clone(own)
			own.size = UDim2.new(1, if large then -24 else -12, 0, buttonHigh)
			own.position = UDim2.new(0, if large then 12 else 6, 1, over - buttonHigh - (if large then 0 else 4))
			own.textSize = own.textSize or (if large then 30 else 20)
			return UiKit.button(gui, own)
		end,
	}
end

local tiles: { [TextButton]: { plate: Plate, size: number, ring: Frame?, tick: Frame?, tickLow: boolean?, tag: Frame?, tagKey: string? } } = {}

--[[ UiKit.setTile(tile, state): selected, tick, tickAt ("top" or "bottom": at the left end of that edge), tag
{ text, color } (false: none). Does not touch the picture.
tile: what UiKit.tile answered, or the frame of a grid with such a tile in it. ]]
function UiKit.setTile(tile: GuiObject, state: any)
	if not tiles[tile :: any] then
		for _, child in tile:GetChildren() do
			if tiles[child :: any] then
				tile = child :: GuiObject
				break
			end
		end
	end
	local own = tiles[tile :: any]
	if not own then
		warn("UiKit.setTile: no tile in " .. tile.Name)
		return
	end
	if state.selected ~= nil then
		if state.selected and not own.ring then
			own.ring = UiKit.ring(own.plate.frame, 15)
		end
		if own.ring then
			own.ring.Visible = state.selected
		end
	end
	if state.tickAt ~= nil then
		own.tickLow = state.tickAt == "bottom"
	end
	if state.tick ~= nil then
		if state.tick and not own.tick then
			local side = math.max(24, math.floor(own.size * 0.27))
			local tick = UiKit.plate(tile, "green", { name = "Tick", size = UDim2.fromOffset(side, side), corner = 9, stroke = 3, lip = 4, gloss = false })
			tick.frame.ZIndex = 7
			UiKit.icon(tick.face, "check", { size = UDim2.fromScale(0.8, 0.9), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
			own.tick = tick.frame
		end
		if own.tick then
			own.tick.Visible = state.tick
		end
	end
	if own.tick then
		own.tick.AnchorPoint = Vector2.new(0, if own.tickLow then 1 else 0)
		own.tick.Position = if own.tickLow then UDim2.new(0, -6, 1, 2) else UDim2.fromOffset(-6, -6)
	end
	if state.tag ~= nil then
		local key = if state.tag then state.tag.text .. "|" .. state.tag.color else nil
		if key ~= own.tagKey then
			if own.tag then
				own.tag:Destroy()
				own.tag = nil
			end
			own.tagKey = key
			if state.tag then
				own.tag = UiKit.tag(tile, state.tag.text, state.tag.color, {
					size = if own.size >= 140 then 18 else math.max(16, UiScreen.minText()), anchor = Vector2.new(1, 0), position = UDim2.new(1, 4, 0, -8),
				})
			end
		end
	end
end

--[[ UiKit.tile(parent, props) -> TextButton
A square with one thing. props: size (number; or w and h, then the shorter one counts for stars and words), color, premium, wing or art, dark (only the shape: not found yet),
stars, amount (text at the lower edge), name (a line at the lower edge), position, onClick, and what setTile takes. ]]
function UiKit.tile(parent: Instance, props: any): TextButton
	local w, h = props.w or props.size, props.h or props.size
	local size = math.min(w, h)
	local gui: TextButton = make("TextButton", nil, {
		Name = "Tile", BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
		Size = UDim2.fromOffset(w, h), Position = props.position or UDim2.new(),
	})
	gui.Active = props.onClick ~= nil
	local plate = UiKit.plate(gui, props.color, { corner = 15, stroke = 4, lip = if size >= 120 then 8 else 6, rays = true, gloss = false })
	if props.premium then
		if size >= 200 then
			UiKit.premium(plate)
		else
			plate.setColor("exclusive") -- small ones stand still: many may be seen at once
		end
	end
	local face = plate.face
	local words = props.amount or props.name
	local foot = if (props.stars or 0) > 0 or words then 0.2 else 0
	local holder = block(face, {
		Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5 - foot / 2),
		Size = if props.wing then UDim2.new(1, 0, 0.82, 0) else UDim2.fromScale(0.72, 0.72), ZIndex = 2,
	})
	if props.wing then
		WingPicture.wing(holder, props.wing, { dark = props.dark })
	elseif props.art then
		local image = UiKit.icon(holder, props.art, { shadow = not props.dark })
		if props.dark then
			image.ImageColor3, image.ImageTransparency = Color3.new(), 0.45
		end
	end
	if (props.stars or 0) > 0 then
		UiKit.stars(face, props.stars, math.floor(size * 0.21), UDim2.fromScale(0.5, 0.87))
	end
	if words then
		local textSize = math.max(UiScreen.minText(), math.floor(size * (if props.amount then 0.18 else 0.12)))
		UiKit.text(face, words, {
			name = "Words", size = textSize, fit = true, box = UDim2.new(1, -8, 0, math.ceil(textSize * 1.3)), position = UDim2.new(0, 4, 1, -math.ceil(textSize * 1.3)),
			align = if props.amount then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
		})
	end
	tiles[gui] = { plate = plate, size = size }
	gui.Destroying:Connect(function()
		tiles[gui] = nil
	end)
	if props.onClick then
		gui.Activated:Connect(function()
			Sounds.play("ui_click")
			props.onClick()
		end)
	end
	UiKit.setTile(gui, { selected = props.selected, tick = props.tick, tickAt = props.tickAt, tag = props.tag })
	gui.Parent = parent
	return gui
end

-- The face of a button or a tile, to put more on it than they draw themselves: it moves with a press. A button
-- draws only its own part of the face again.
function UiKit.faceOf(gui: GuiObject): Frame?
	local own = buttons[gui :: any] or tiles[gui :: any]
	return if own then own.plate.face else nil
end

--[[ UiKit.counter(parent, props) -> { frame, set(text, count?), button(onClick) }
A number with its picture over the left end. It fills `parent` unless size is given. props: art, color, size,
position, textSize, format (makes a text from a number: with it the counter counts to `count`). ]]
function UiKit.counter(parent: GuiObject, props: any): any
	local plate = UiKit.plate(parent, props.color, {
		name = "Counter", size = props.size, position = props.position, corner = props.corner or 12, stroke = 4, lip = 6,
	})
	local image = UiKit.icon(plate.frame, props.art, { anchor = Vector2.new(0.5, 0.5), shadow = true, z = 5 })
	local label = UiKit.text(plate.face, "", { size = props.textSize or 32, align = LEFT, fit = true })
	local plus = false
	local function place()
		local high = UiScreen.sizeOf(plate.frame).Y
		local side = math.floor((if high > 0 then high else 56) * 1.16 + 0.01)
		image.Size, image.Position = UDim2.fromOffset(side, side), UDim2.new(0, side / 2 - 6, 0.5, -2)
		label.Size, label.Position = UDim2.new(1, -side - (if plus then 58 else 12), 1, 0), UDim2.fromOffset(side + 4, 0)
	end
	plate.frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	local last: number? = nil
	local counter = { frame = plate.frame, setColor = plate.setColor }
	function counter.set(text: string, count: number?)
		local running = counts[label]
		if running and running.to == count then -- on its way there: it does not start again
			running.text = text
			return
		end
		local from = if running then countNow(running) else last
		last = count
		if not (count and from and props.format) or from == count or reduced() then
			counts[label] = nil
			label.Text = text
			return
		end
		counts[label] = { label = label, from = from, to = count, since = os.clock(), text = text, format = props.format }
		if count > from then
			UiKit.pop(image, 1.15, COUNT_SECONDS)
		end
		checkLoop()
	end
	function counter.button(onClick: () -> ())
		plus = true
		place()
		UiKit.button(plate.frame, {
			text = "+", color = "green", size = UDim2.fromOffset(48, 48), position = UDim2.new(1, 8, 0.5, 0), anchor = Vector2.new(1, 0.5),
			inset = 4, corner = 10, textSize = 30, onClick = onClick, name = "Plus", z = 6,
		})
	end
	label.Destroying:Connect(function()
		counts[label] = nil
	end)
	return counter
end

---------------------------------------------------------------- lists
-- The look of a list that scrolls.
function UiKit.bareScroll(frame: ScrollingFrame)
	frame.ScrollBarThickness = if UiScreen.view().kind == "phone" then 8 else 12
	frame.ScrollBarImageColor3 = rgb(UiTheme.plates.blue.bottom)
	frame.ScrollBarImageTransparency = 0
	frame.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	frame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
end

--[[ UiKit.list(parent, props?) -> ScrollingFrame
Things one after the other. props: across (side by side), gap (10), pad (room around them for outlines and what
hangs over, 8), size, position. For many tiles use UiGrid. ]]
function UiKit.list(parent: Instance, props: any?): ScrollingFrame
	props = props or {}
	local across = props.across == true
	local frame: ScrollingFrame = make("ScrollingFrame", nil, {
		Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = props.size or UDim2.fromScale(1, 1), Position = props.position or UDim2.new(), CanvasSize = UDim2.new(),
		AutomaticCanvasSize = if across then Enum.AutomaticSize.X else Enum.AutomaticSize.Y,
		ScrollingDirection = if across then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
	})
	UiKit.bareScroll(frame)
	make("UIListLayout", frame, {
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, props.gap or 10),
		FillDirection = if across then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
	})
	local pad = UDim.new(0, props.pad or 8)
	make("UIPadding", frame, { PaddingTop = pad, PaddingBottom = pad, PaddingLeft = pad, PaddingRight = pad })
	frame.Parent = parent
	return frame
end

return UiKit

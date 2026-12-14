-- The look of everything on the screen: white cards with a dark edge (chosen by the user on 2026-12-13).
-- Messages and instructions are plain text without a card (also decided by the user). Only builds and paints. What the cards say and do: Hud, EventView, Hatching, RobotMenu.
local Ui = {}

Ui.Ink, Ui.White = Color3.fromRGB(36, 48, 77), Color3.new(1, 1, 1)
Ui.Full, Ui.Yellow, Ui.Green, Ui.Red = Color3.fromRGB(165, 238, 141), Color3.fromRGB(255, 226, 92), Color3.fromRGB(79, 208, 92), Color3.fromRGB(255, 90, 95)
Ui.Font = Enum.Font.FredokaOne

-- Free pictures from the Creator Store; who made them: ui/icons.json. An event has the icon with its own id.
Ui.Icons = {
	cash = 113210417547644, speed = 120755017901740, egg = 136885239675143, place = 17157871170,
	storm = 84526685957707, freeze = 78014989261504, dark = 4525646223, gold = 17418862679, meteor = 97917358950307,
}

function Ui.image(name)
	return "rbxthumb://type=Asset&id=" .. Ui.Icons[name] .. "&w=420&h=420"
end

-- How full a card is while the player saves: 0 to 1
function Ui.saved(money, price)
	return if not price then 0 elseif price <= 0 then 1 else math.clamp((money or 0) / price, 0, 1)
end

-- How much smaller everything is on a low screen, such as a phone on its side. The second value: is it one?
function Ui.scale(height)
	return math.clamp(height / 720, 0.74, 1.1), height < 500
end

function Ui.make(class, parent, properties)
	local item = Instance.new(class)
	for key, value in properties do
		item[key] = value
	end
	item.Parent = parent
	return item
end
local make = Ui.make

-- A full screen for one kind of thing. It stays clear of a phone's notch, and gets smaller on small screens.
function Ui.screen(name, order)
	return make("ScreenGui", nil, {
		Name = name, ResetOnSpawn = false, DisplayOrder = order or 0,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
end

-- Calls back with the scale and whether the screen is low, now and after every change
function Ui.onSize(callback)
	local camera = workspace.CurrentCamera
	local function update()
		callback(Ui.scale(camera.ViewportSize.Y))
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
end

function Ui.icon(parent, name, size, order)
	return make("ImageLabel", parent, {
		Name = "Icon", BackgroundTransparency = 1, Image = Ui.image(name), ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(size, size), LayoutOrder = order or 0,
	})
end

function Ui.text(parent, size, order, color)
	return make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = Ui.Font, TextSize = size, TextColor3 = color or Ui.Ink, Text = "",
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size + 4), LayoutOrder = order or 0,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

-- Text straight on the game, for messages and instructions: white with a dark edge, readable on everything
function Ui.plain(parent, size, order, color)
	local label = Ui.text(parent, size, order, color or Ui.White)
	label.TextXAlignment = Enum.TextXAlignment.Center
	make("UIStroke", label, { Color = Ui.Ink, Thickness = 3 })
	return label
end

-- A card. width: in pixels, or nil for as wide as what is in it. Its content goes in a row, from left to right.
-- Returns the outside (to place, show and hide), and the card itself (a button when it can be clicked).
function Ui.card(parent, width, height, clicks, color)
	local outside = make("Frame", parent, {
		Name = "Card", BackgroundColor3 = Ui.Ink, BackgroundTransparency = 0.6, Size = UDim2.fromOffset(width or 0, height + 5),
		AutomaticSize = if width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
	}) -- it is also the shadow
	make("UICorner", outside, { CornerRadius = UDim.new(0, 19) })
	local card = make(if clicks then "TextButton" else "Frame", outside, {
		Name = "Face", BackgroundColor3 = color or Ui.White, BorderSizePixel = 0, Size = UDim2.new(if width then 1 else 0, 0, 0, height),
		AutomaticSize = if width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
	})
	if clicks then
		card.Text, card.AutoButtonColor = "", true
	end
	make("UICorner", card, { CornerRadius = UDim.new(0, 17) })
	make("UIStroke", card, { Color = Ui.Ink, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	make("UIPadding", card, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14) })
	make("UIListLayout", card, {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return outside, card
end

-- Fills a card with green from the left, for saving up
function Ui.fill(card, part)
	local paint = card:FindFirstChild("Fill") or make("UIGradient", card, { Name = "Fill" })
	if part <= 0.01 or part >= 1 then
		paint.Color = ColorSequence.new(if part >= 1 then Ui.Full else Ui.White)
	else
		local edge = math.min(part, 0.985)
		paint.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Ui.Full), ColorSequenceKeypoint.new(edge, Ui.Full),
			ColorSequenceKeypoint.new(edge + 0.01, Ui.White), ColorSequenceKeypoint.new(1, Ui.White),
		})
	end
end

return Ui

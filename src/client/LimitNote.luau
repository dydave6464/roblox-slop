-- "Full Coins from the Volcanic Planet on": what a window says of a wing from a planet the player has never reached
-- (shared WingLimit). Its mutation, its stars and a part of its Coins do not count until then.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local WingLimit = require(Shared:WaitForChild("WingLimit"))

local LimitNote = {}

-- The sentence for this player, nil for a wing that counts in full.
function LimitNote.of(wing: any): string?
	local profile = State.get()
	return if profile then WingLimit.text(profile, wing) else nil
end

-- The sentence on a dark strip along the upper edge of a picture, which is `wide` design pixels wide.
function LimitNote.over(picture: Instance, text: string, wide: number): Frame
	local size = (UiTheme.MIN_TEXT :: any)[Ui.view().kind]
	local high = math.ceil(Ui.textBounds(text, "body", size, wide - 8).Y) + 4
	local strip = Instance.new("Frame")
	strip.Name = "Limit"
	local c = UiTheme.strip.color
	strip.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
	strip.BackgroundTransparency = 1 - UiTheme.strip.alpha
	strip.BorderSizePixel = 0
	strip.Size = UDim2.new(1, 0, 0, high)
	strip.ZIndex = 6
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = strip
	UiKit.text(strip, text, { name = "LimitText", size = size, font = "body", light = "number", wrap = true, box = UDim2.new(1, -8, 1, 0), position = UDim2.fromOffset(4, 0) })
	strip.Parent = picture
	return strip
end

return LimitNote

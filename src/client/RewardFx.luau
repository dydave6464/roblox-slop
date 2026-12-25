-- What a player feels when a reward comes in: its pictures fly from where it was given to the counter that grows, and a
-- sound that fits. With Reduced Motion nothing flies. The numbers themselves are counted up by the counters.
local TweenService = game:GetService("TweenService")

local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)

local COUNT = 9 -- pictures of one kind
local BURST, FLIGHT, STEP = 0.18, 0.45, 0.04 -- seconds: out of the button, to the counter, between two
local OUT = 70 -- how far they burst out, in design pixels

local RewardFx = {}

-- What flies, by the field of what was given (Rewards.give), and the counter it belongs to.
local KINDS = {
	{ field = "coins", art = "coins", box = "coins" },
	{ field = "auraPoints", art = "aura", box = "aura" },
}

local function middle(gui: GuiObject, root: Frame): Vector2
	return Ui.toDesign(root, gui.AbsolutePosition + gui.AbsoluteSize / 2)
end

local function fly(root: Frame, art: string, from: Vector2, to: Vector2, side: number, turn: number)
	for i = 1, COUNT do
		local angle = (i / COUNT + turn) * 2 * math.pi
		local out = from + Vector2.new(math.cos(angle), math.sin(angle)) * OUT * (if i % 2 == 0 then 1 else 0.6)
		local image = UiKit.icon(root, art, {
			size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(from.X, from.Y), anchor = Vector2.new(0.5, 0.5),
		})
		TweenService:Create(image, TweenInfo.new(BURST, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(out.X, out.Y),
		}):Play()
		task.delay(BURST + i * STEP, function()
			if image.Parent then
				TweenService:Create(image, TweenInfo.new(FLIGHT, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(side * 0.6, side * 0.6),
				}):Play()
			end
		end)
		task.delay(BURST + i * STEP + FLIGHT, function()
			image:Destroy()
		end)
	end
end

--[[ RewardFx.play(from, given, targets?)
from: the button or card the reward comes from; given: as Rewards.give answers; targets: { [field] = a counter that is
nearer than the one on the screen, such as in the head of a window }. ]]
function RewardFx.play(from: GuiObject, given: any, targets: { [string]: GuiObject? }?)
	Sounds.play(if given.wing or given.fragments or given.trail then "reward_rare" elseif given.coins then "coins_sell" else "purchase_success")
	if UiScreen.reduced() or not from.Parent then
		return
	end
	local root = Ui.layer("RewardFx", 70)
	local start = middle(from, root)
	local side = if Ui.view().kind == "phone" then 30 else 44
	for i, kind in KINDS do
		if given[kind.field] then
			local target, at = targets and targets[kind.field], Ui.box(kind.box)
			if target and target.Parent then
				fly(root, kind.art, start, middle(target, root), side, i / 5)
			elseif at then
				fly(root, kind.art, start, Vector2.new(at.x + at.h / 2, at.y + at.h / 2), side, i / 5)
			end
		end
	end
end

return RewardFx

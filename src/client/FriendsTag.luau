-- The green "+20 %" at the Coins counter while friends in the same server make Coins grow faster.
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)

local PLUS = 56 -- the button at the right end of the counter

local FriendsTag = {}

local holder: Frame = nil :: any
local drawn = ""

local function look()
	local profile = State.get()
	local bonus = profile and profile.live and profile.live.friends
	local percent = if type(bonus) == "number" and bonus == bonus then math.floor(bonus * 100 + 0.5) else 0
	-- in a fight, and beside the bar of a guardian, only the Coins themselves are there
	local at = if percent > 0 and Ui.box("aura") then Ui.box("coins") else nil
	local phone = Ui.view().kind == "phone"
	local key = if at then `{percent} {at.x} {at.y} {at.w} {at.h} {phone}` else ""
	if key == drawn then
		return
	end
	drawn = key
	holder:ClearAllChildren()
	if at then
		UiKit.tag(holder, `+{percent} %`, "green", {
			size = if phone then 16 else 18, height = if phone then 21 else 26, anchor = Vector2.new(1, 0),
			position = UDim2.fromOffset(at.x + at.w - (if phone then 0 else PLUS), at.y + at.h - (if phone then 14 else 9)),
		})
	end
end

function FriendsTag.start()
	holder = Instance.new("Frame") -- not the root itself: that has the UIScale, which clearing would destroy
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = (Ui.layer("FriendsTag", 2))
	Ui.onLayout(look)
	State.onChange(look)
end

return FriendsTag

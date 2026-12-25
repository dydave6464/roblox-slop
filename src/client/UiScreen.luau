-- The screen in design pixels: how large everything is drawn, what is going on, and where each part stands.
-- One ScreenGui per name has one root frame with one UIScale; everything is a child of that root and uses the
-- numbers of UiLayout as they are. Reached through Ui.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiLayout = require(Shared:WaitForChild("UiLayout"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local UiScreen = {}

export type Box = UiLayout.Box
export type View = UiLayout.View

local TOP_BAR = 58 -- as UiLayout counts it
local FONTS = { display = Enum.Font.LuckiestGuy, body = Enum.Font.BuilderSansExtraBold }
local LINE = 0.97 -- of the room, for a text on one line

---------------------------------------------------------------- the view
local ruler: ScreenGui? = nil -- shows nothing: tells the size inside the bar and the notch
local view: View? = nil
local uiSize = 1
local state: { [string]: any } = {}
local boxes: { [string]: Box } = {}
local listeners: { () -> () } = {}
local telling, again = false, false
local sizeListeners: { (number) -> () } = {}

local function playerGui(): Instance
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local function newScreen(name: string, order: number, whole: boolean): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.IgnoreGuiInset = whole
	gui.Parent = playerGui()
	return gui
end

local refresh: () -> ()

local function measure(): View
	if not ruler or not ruler.Parent then
		ruler = newScreen("UiRuler", 0, false);
		(ruler :: ScreenGui):GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			refresh()
		end)
	end
	local size = (ruler :: ScreenGui).AbsoluteSize
	local width, height = size.X, size.Y + TOP_BAR
	if size.X <= 0 or size.Y <= 0 then -- not drawn yet
		local camera = workspace.CurrentCamera
		local whole = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		width, height = math.max(whole.X, 1), math.max(whole.Y, TOP_BAR + 1)
	end
	return UiLayout.view(width, height, UserInputService.TouchEnabled, uiSize)
end

local byFinger: boolean? = nil -- how the last input came

-- Whether the player taps: then words name the buttons on the screen, else keys. It goes by the last input; before the
-- first one, by what the device has. A simulated phone has touch, and says that it has a keyboard.
function UiScreen.byTouch(): boolean
	local input = UserInputService:GetLastInputType()
	if input == Enum.UserInputType.Touch then
		byFinger = true
	elseif input == Enum.UserInputType.Keyboard then
		byFinger = not UserInputService.KeyboardEnabled
	elseif string.find(input.Name, "^Mouse") and UserInputService.MouseEnabled then
		byFinger = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	end
	if byFinger == nil then
		return UserInputService.TouchEnabled and not (UserInputService.KeyboardEnabled and UserInputService.MouseEnabled)
	end
	return byFinger
end

-- Tells everybody. Who changes the state while being told is heard afterwards.
local function tell()
	if telling then
		again = true
		return
	end
	telling = true
	repeat
		again = false
		boxes = UiLayout.boxes(UiScreen.view(), state :: any)
		for _, f in table.clone(listeners) do
			if table.find(listeners, f) then -- one before it may have ended it
				local ok, message = pcall(f)
				if not ok then
					warn("Ui.onLayout: " .. tostring(message))
				end
			end
		end
	until not again
	telling = false
end

function refresh()
	local old, now = view, measure()
	if not old or old.w ~= now.w or old.h ~= now.h or old.scale ~= now.scale or old.kind ~= now.kind then
		view = now
		tell()
	end
end

function UiScreen.view(): View
	if not view then
		view = measure()
		boxes = UiLayout.boxes(view :: View, state :: any)
	end
	return view :: View
end

-- What UiLayout has to know: flying, fight, bar, menu, slots. Merges the given fields; false takes one away.
function UiScreen.setState(part: { [string]: any })
	local changed = false
	for key, value in part do
		local new = if value == false then nil else value
		if state[key] ~= new then
			state[key] = new
			changed = true
		end
	end
	if changed then
		UiScreen.view()
		tell()
	end
end

-- The place of a part, nil while it does not show.
function UiScreen.box(id: string): Box?
	UiScreen.view()
	return boxes[id]
end

-- The places of all parts that show now, by id; only to be read.
function UiScreen.boxes(): { [string]: Box }
	UiScreen.view()
	return boxes
end

-- f runs at once and after each change of view or state. Answers a function that ends it.
function UiScreen.onLayout(f: () -> ()): () -> ()
	UiScreen.view()
	table.insert(listeners, f)
	f()
	return function()
		local at = table.find(listeners, f)
		if at then
			table.remove(listeners, at)
		end
	end
end

-- 0.9, 1 or 1.15. saved: it comes from the server and need not be sent there.
function UiScreen.setUiSize(setting: number, saved: boolean?)
	if type(setting) ~= "number" or setting ~= setting then
		return
	end
	setting = math.clamp(setting, 0.9, 1.15)
	if setting == uiSize then
		return
	end
	uiSize = setting
	refresh()
	if not saved then
		for _, f in table.clone(sizeListeners) do
			task.spawn(f, setting)
		end
	end
end

function UiScreen.uiSize(): number
	return uiSize
end

-- f(setting) runs when the player has chosen another size.
function UiScreen.onUiSize(f: (number) -> ()): () -> ()
	table.insert(sizeListeners, f)
	return function()
		local at = table.find(sizeListeners, f)
		if at then
			table.remove(sizeListeners, at)
		end
	end
end

---------------------------------------------------------------- layers and places
-- The root of the screen called `name`, and the ScreenGui. whole: also under Roblox's top bar.
function UiScreen.layer(name: string, order: number?, props: { whole: boolean? }?): (Frame, ScreenGui)
	local gui = playerGui():FindFirstChild(name) :: ScreenGui?
	local root = gui and gui:FindFirstChild("Root") :: Frame?
	if gui and root then
		if order then
			gui.DisplayOrder = order
		end
		return root, gui
	end
	gui = gui or newScreen(name, order or 1, props ~= nil and props.whole == true)
	local frame = Instance.new("Frame")
	frame.Name = "Root"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Parent = gui
	local stop = UiScreen.onLayout(function()
		local s = UiScreen.view().scale
		scale.Scale = s
		frame.Size = UDim2.fromScale(1 / s, 1 / s)
	end)
	frame.Destroying:Connect(stop)
	return frame, gui :: ScreenGui
end

-- Keeps gui, a child of a root, in its box, and hides it while there is none. To hide it for another reason,
-- hide what is in it.
function UiScreen.place(gui: GuiObject, id: string)
	gui.AnchorPoint = Vector2.new(0, 0)
	local stop = UiScreen.onLayout(function()
		local at = boxes[id]
		gui.Visible = at ~= nil
		if at then
			gui.Position = UDim2.fromOffset(at.x, at.y)
			gui.Size = UDim2.fromOffset(at.w, at.h)
		end
	end)
	gui.Destroying:Connect(stop)
end

-- How many screen pixels a design pixel of gui is now: all UIScales above it, also that of a window just opening.
local function factor(gui: GuiObject): number
	local product = 1
	local node: Instance? = gui
	while node and node:IsA("GuiObject") do
		local scale = node:FindFirstChildOfClass("UIScale")
		if scale then
			product *= scale.Scale
		end
		node = node.Parent
	end
	return if product > 0 then product else 1
end

function UiScreen.sizeOf(gui: GuiObject): Vector2
	return gui.AbsoluteSize / factor(gui)
end

-- A point as InputObject.Position has it (counted from under the top bar), in design pixels from gui's corner.
function UiScreen.toDesign(gui: GuiObject, at: Vector2): Vector2
	return (Vector2.new(at.X, at.Y) - gui.AbsolutePosition) / factor(gui)
end

---------------------------------------------------------------- text
function UiScreen.minText(): number
	return (UiTheme.MIN_TEXT :: any)[UiScreen.view().kind]
end

-- Width and height of a text in design pixels, broken at `width`.
function UiScreen.textBounds(text: string, font: string, size: number, width: number?): Vector2
	return TextService:GetTextSize(text, size, (FONTS :: any)[font] or FONTS.body, Vector2.new(width or 1e5, 1e5))
end

-- The largest size up to `most` in which the text fits into the room, never under what can be read. On one line
-- only the width counts, and a little of it stays free: at the scale of the screen a line is drawn wider than it is
-- measured here, and what is too wide by one pixel loses a word. wrap: on as many lines as the height has room for.
function UiScreen.textSize(text: string, font: string, most: number, room: Vector2, wrap: boolean?): number
	local least = math.min(UiScreen.minText(), most)
	local longest = ""
	for word in string.gmatch(text, "%S+") do
		if #word > #longest then
			longest = word
		end
	end
	for size = math.floor(most), least + 1, -1 do
		if wrap then
			local whole = UiScreen.textBounds(text, font, size, room.X)
			if whole.X <= room.X and whole.Y <= room.Y and UiScreen.textBounds(longest, font, size).X <= room.X then
				return size
			end
		elseif UiScreen.textBounds(text, font, size).X <= room.X * LINE then
			return size
		end
	end
	return least
end

function UiScreen.reduced(): boolean
	return GuiService.ReducedMotionEnabled == true
end

return UiScreen

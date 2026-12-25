-- One line that tells a new player what to do next. On a desktop it has its own place at the top; on a phone it is
-- the first of the toasts and gives way when there is no room for both. What it says comes from one function
-- (GoalLine.setSource), at first GoalLine.firstFlight; after First Flight from the Star Arena (setSecond), and else it is the
-- next goal (setStanding). While the line of an event waits for the player, the arrow stays on the next goal's flight.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlightController = require(script.Parent.FlightController)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local Tracker = require(script.Parent.Tracker)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FirstFlight = require(Shared:WaitForChild("FirstFlight"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

-- tag and its plate's colour; pay: at the right end, not on a phone and only where the text leaves it room; done: the
-- whole line is green and goes before the toasts; onClick: a click on the line (without it, clicks through it still
-- mine and shoot); onShown: called once, when the player sees the line drawn for this goal; button: at the right end,
-- in the place of the pay; clock: a time behind the text, live: the text itself (`text` is then the longest it can
-- be); both are asked for again while the line stands, which is not drawn anew for it; arrow: where Tracker leads for it
export type Goal = {
	text: string, tag: string, color: string, pay: string?, done: boolean?, onClick: (() -> ())?, onShown: ((Frame) -> ())?,
	button: { text: string, color: string, onClick: () -> () }?, clock: (() -> string)?, live: (() -> string?)?, arrow: FirstFlight.Arrow?,
}

local STEP = 0.2
local PAY = 150 -- the widest pay
local LEAST_TOUCH = UiTheme.MIN_TOUCH
local BUTTON_TAG = 600 -- a narrower line has no tag beside a button
local QUIET = 2 -- seconds without the others before the standing goal comes, so that it does not flash between them

local GoalLine = {}

local player = Players.LocalPlayer
local source: () -> Goal?
local second: (() -> Goal?)? = nil -- comes after it, see setSecond
local standing: (() -> Goal?)? = nil -- comes after both, see setStanding
local heardAt = -math.huge -- when one of those two last had something to say
local waits = false -- the standing goal has something to say, but not yet
local taken = false -- the source has something to say, so the line is its
local moving: { { label: TextLabel, say: () -> string? } } = {} -- the texts that change by themselves
local line: Frame? = nil
local drawnFor = "" -- what the line was drawn for
local running = false
local isDone = false -- the line is a green one
local onShown: ((Frame) -> ())? = nil -- the player has yet to see it

local function onPhone(): boolean
	return Ui.view().kind == "phone"
end

-- Whether a window or the request for a trade is there.
function GoalLine.isCovered(): boolean
	return Ui.anyOpen() or Toasts.hasRequest()
end

local function givesWay(): boolean
	if GoalLine.isCovered() or not Ui.box("title") then -- a fight has no place for a title either
		return true
	end
	if onPhone() then
		if Ui.isMoreOpen() then -- the sheet needs its place
			return true
		elseif line and not isDone and Toasts.isTooHigh(line) then
			return true
		end
		local area = Ui.toastArea()
		for _, notice in area:GetChildren() do
			if notice ~= line and notice:IsA("GuiObject") and notice.Visible and (notice.LayoutOrder < 0 or (not isDone and Toasts.isFull(line))) then
				return true
			end
		end
	end
	return false
end

local function update()
	if line then
		for _, one in moving do
			local text = one.say()
			if text and one.label.Text ~= text then
				one.label.Text = text
			end
		end
		line.Visible = not givesWay()
		local tell = onShown
		if tell and line.Visible then
			onShown = nil
			tell(line)
		end
	end
end

-- "Press F" and "Tap Fly": what to press stands in red.
local function marked(text: string): string
	local c = UiTheme.ink.bad
	local red = string.format('<font color="rgb(%d,%d,%d)">%%2</font>', c[1], c[2], c[3])
	text = string.gsub(text, "^(Press )(%u)%f[%A]", "%1" .. red)
	return (string.gsub(text, "^(Tap )(%a+)", "%1" .. red))
end

local function drawLine(frame: Frame, goal: Goal, wide: number, high: number)
	local phone = onPhone()
	local lip = if phone then 5 else 7
	local narrow = phone and wide < 300
	local side = if narrow then 30 elseif phone then 42 else math.ceil(Ui.textBounds(goal.tag, "display", 34).X) + 34
	local button = goal.button
	if button then
		high = if phone then math.max(high, LEAST_TOUCH + 4) else high -- the button needs a finger's height
		side = if narrow or (not phone and wide < BUTTON_TAG) then 0 else side -- and the tag's place on a small screen
	end
	local room = Vector2.new(wide - side - (if narrow then 10 elseif phone then 14 else 28), high - lip - 4)
	local taken = 0 -- by the button and the time, from the right
	if button then
		local buttonWide = if narrow then 64 elseif phone then 78 else 124
		UiKit.button(frame, {
			name = "Button", text = button.text, color = button.color, size = UDim2.fromOffset(buttonWide, high), textSize = if phone then 18 else 28, z = 6,
			position = UDim2.fromScale(1, 0), anchor = Vector2.new(1, 0), corner = if phone then 12 else 16, stroke = if phone then 3 else 4, lip = lip,
			onClick = button.onClick,
		})
		taken = buttonWide
	end
	if goal.clock then
		local size = if phone then 18 else 26
		local clockWide = math.ceil(Ui.textBounds("88:88", "display", size).X) + 6
		local label = UiKit.text(frame, goal.clock(), {
			name = "Clock", size = size, ink = "price", box = UDim2.new(0, clockWide, 1, -lip), position = UDim2.new(1, -taken - 6, 0, 0), anchor = Vector2.new(1, 0),
		})
		table.insert(moving, { label = label, say = goal.clock })
		taken += clockWide + 6
	end
	room -= Vector2.new(taken, 0)
	local pay = if phone or button then nil else goal.pay
	if pay then
		local payWide = math.min(math.ceil(Ui.textBounds(pay, "body", 18).X) + 4, PAY)
		local rest = Vector2.new(room.X - payWide - 14, room.Y)
		local bounds = Ui.textBounds(goal.text, "body", 18, rest.X)
		if Ui.textBounds(pay, "body", 18, payWide).Y <= room.Y and bounds.X <= rest.X and bounds.Y <= rest.Y then
			room = rest
			UiKit.text(frame, pay, {
				name = "Pay", size = 18, ink = if goal.done then nil else "price", light = if goal.done then "number" else nil, font = "body",
				wrap = true, box = UDim2.new(0, payWide, 1, -lip), position = UDim2.new(1, -taken - payWide - 14, 0, 0),
			})
		end
	end
	local size = Ui.textSize(goal.text, "body", if phone then 16 else 21, room, true)
	if phone then -- two or three lines on a narrow one
		high = math.max(high, math.ceil(Ui.textBounds(goal.text, "body", size, room.X).Y) + lip + 5)
	end
	frame.Size = UDim2.fromOffset(wide, high)
	local look = { corner = if phone then 12 else 16, stroke = if phone then 3 else 4, lip = lip }
	UiKit.plate(frame, if goal.done then "green" else "white", look)
	local tag = UiKit.plate(frame, goal.color, { corner = look.corner, stroke = look.stroke, lip = lip, size = UDim2.new(0, side, 1, 0), name = "Tag" })
	tag.frame.ZIndex = 2
	tag.frame.Visible = side > 0
	if side == 0 then
		-- the button has its place
	elseif phone then
		UiKit.icon(tag.face, "arrow", { size = UDim2.fromOffset(if narrow then 20 else 26, 26), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	else
		UiKit.text(tag.face, goal.tag, { name = "TagText", size = 34 })
	end
	local label = UiKit.text(frame, "", {
		size = size, ink = if goal.done then nil else "text", font = "body", wrap = true,
		box = UDim2.new(0, room.X, 1, -lip), position = UDim2.fromOffset(side + (if narrow then 5 elseif phone then 7 else 14), 0),
	})
	label.RichText = true
	label.Text = if goal.live then goal.live() or "" elseif goal.done then goal.text else marked(goal.text)
	if goal.live then
		table.insert(moving, { label = label, say = goal.live })
	end
	if goal.onClick then
		local click = Instance.new("TextButton")
		click.Name = "Open"
		click.BackgroundTransparency = 1
		click.AutoButtonColor = false
		click.Text = ""
		click.AnchorPoint = Vector2.new(0, 0.5)
		click.Position = UDim2.fromScale(0, 0.5)
		click.Size = UDim2.fromOffset(wide, math.max(high, LEAST_TOUCH))
		click.ZIndex = 8
		click.Activated:Connect(goal.onClick)
		click.Parent = frame
	end
end

local function build(goal: Goal)
	if onPhone() then
		line = Toasts.add("Goal", 0, function(frame)
			frame:SetAttribute("Done", goal.done == true)
			drawLine(frame, goal, Ui.toastArea().Size.X.Offset, 40)
		end)
		return
	end
	local root = Ui.layer("Goal", 3)
	local at = Ui.box("goal")
	if not at then
		return -- the guardian's bar is there
	end
	local frame = Instance.new("Frame")
	frame.Name = "Goal"
	frame.Active = false -- clicks through it still mine and shoot
	frame.BackgroundTransparency = 1
	frame.Position = UDim2.fromOffset(at.x, at.y)
	drawLine(frame, goal, at.w, at.h)
	frame.Parent = root
	line = frame
end

local refresh: () -> ()

-- Looks again and again, for as long as there is a line or one is to come.
local function keepLooking()
	if not running then
		running = true
		task.spawn(function()
			while drawnFor ~= "" or waits do
				task.wait(STEP)
				refresh() -- flying may have started or stopped, or the screen is another
				update()
			end
			running = false
		end)
	end
end

function refresh()
	local goal = source() -- always asked: First Flight also moves its arrow and its glowing button by it
	taken = goal ~= nil
	if not goal and second then
		goal = second()
	end
	local after = if not taken and standing then standing() else nil
	waits = false
	if goal then
		heardAt = os.clock()
	elseif after then
		waits = os.clock() - heardAt < QUIET
		goal = if waits then nil else after
	end
	local arrow = goal and goal.arrow
	if not arrow and after and player:GetAttribute("InArena") ~= true then
		arrow = after.arrow -- its flight goes on while an event has the line, but for a player who has joined
	end
	Tracker.head(arrow)
	local view = Ui.view()
	local at = Ui.box(if view.kind == "phone" then "toasts" else "goal")
	local key = if goal then table.concat({ goal.text, goal.tag, goal.color, goal.pay or "", tostring(goal.done), if goal.button then goal.button.text else "", view.kind, if at then `{at.x} {at.w}` else "" }, "|") else ""
	if waits then
		keepLooking()
	end
	if key == drawnFor then
		return
	end
	drawnFor = key
	if line then
		line:Destroy()
		line = nil
	end
	onShown = nil
	table.clear(moving)
	if not goal then
		return
	end
	isDone, onShown = goal.done == true, goal.onShown
	build(goal)
	update()
	keepLooking()
end

-- The present step of First Flight in words; nil when all are done. here: FirstFlight.Here, as far as it is known.
function GoalLine.firstFlight(here: any?): Goal?
	local profile = State.get()
	local text = if profile then FirstFlight.text(profile, Ui.byTouch(), FlightController.isFlying(), here) else nil
	return if text then { text = text, tag = "Goal", color = "gold" } else nil
end
source = GoalLine.firstFlight

-- Who says what the line shows; nil from it: no line. nil instead of a function: FirstFlight again.
function GoalLine.setSource(f: (() -> Goal?)?)
	source = f or GoalLine.firstFlight
	refresh()
end

-- What the line shows while the source has nothing to say: after First Flight (ArenaUi).
function GoalLine.setSecond(f: (() -> Goal?)?)
	second = f
	refresh()
end

-- What the line shows while neither of them has something to say (NextGoalUi).
function GoalLine.setStanding(f: (() -> Goal?)?)
	standing = f
	refresh()
end

-- Whether the source has the line, so that the second one has to say it somewhere else.
function GoalLine.isTaken(): boolean
	return taken
end

-- The source's line, while it is seen: something may start from there.
function GoalLine.shown(): Frame?
	return if line and line.Visible and taken then line else nil
end

-- Looks again at once, when the source has something new.
GoalLine.refresh = refresh

function GoalLine.start()
	Ui.toastArea().ChildAdded:Connect(update) -- a toast does not wait for the next look
	State.onChange(refresh)
	Ui.onLayout(update) -- nor does a fight
end

return GoalLine

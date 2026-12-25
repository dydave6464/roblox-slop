-- The next goal on the goal line (shared NextGoal), for players who are past First Flight, and the page "Goal" of the
-- window "Settings", where it can be hidden.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GoalLine = require(script.Parent.GoalLine)
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FirstFlight = require(Shared:WaitForChild("FirstFlight"))
local Layout = require(Shared:WaitForChild("Layout"))
local NextGoal = require(Shared:WaitForChild("NextGoal"))

local NextGoalUi = {}

local CHOICES = { { off = false, text = "Show" }, { off = true, text = "Hide" } }

local chosen: boolean? = nil -- by the player since the start: newer than what the profile says
local sent: boolean? = nil
local sending = false
local knownFor, known = nil :: any, nil :: NextGoal.Next? -- the goal of that profile
local arrows: { [string]: FirstFlight.Arrow } = {} -- one for each planet, so that Tracker sees that it is the same
local buttons: { [boolean]: any } = {} -- while the page is there

local function isOff(): boolean
	local profile = State.get()
	return if chosen ~= nil then chosen else profile ~= nil and profile.goalOff == true
end

local function present(): NextGoal.Next?
	local profile = State.get()
	if profile ~= knownFor then
		knownFor = profile
		known = if profile and FirstFlight.isOver(profile) then NextGoal.next(profile) else nil
	end
	return known
end

local function arrowTo(id: string): FirstFlight.Arrow
	local arrow = arrows[id]
	if not arrow then
		local place = Layout.places[id]
		arrow = { pos = place.center, name = place.name }
		arrows[id] = arrow
	end
	return arrow
end

local function goal(): GoalLine.Goal?
	local now = if isOff() then nil else present()
	if not now then
		return nil
	end
	local text = now.longest or now.text
	return {
		text = text, tag = "Next", color = "sky", arrow = if now.planet then arrowTo(now.planet) else nil,
		live = if now.longest then function()
			local new = present()
			return if new and new.longest == text then new.text else nil
		end else nil,
	}
end

-- One after the other, so that the last choice is also the last to arrive.
local function send()
	if sending or not State.get() then
		return
	end
	sending = true
	while chosen ~= sent do
		sent = chosen
		pcall(Remotes.ask, "GoalOff", sent)
	end
	sending = false
end

local function mark()
	for off, button in buttons do
		UiKit.setButton(button, { selected = off == isOff(), color = if off == isOff() then "green" else "sky" })
	end
end

local function show(body: Frame)
	local phone = Ui.view().kind == "phone"
	UiKit.text(body, "A line on the screen names the most useful thing to do next.", {
		name = "Sentence", size = if phone then 18 else 24, font = "body", ink = "text", wrap = true, fit = true,
		box = UDim2.new(1, -40, 0, if phone then 52 else 72), position = UDim2.fromOffset(20, if phone then 12 else 30),
	})
	for i, choice in CHOICES do
		buttons[choice.off] = UiKit.button(body, {
			name = "Goal_" .. choice.text, text = choice.text, color = "sky", size = UDim2.fromOffset(160, 72), textSize = 30,
			position = UDim2.new(0.5, (i - 1.5) * 174 - 80, 0, if phone then 80 else 126),
			onClick = function()
				chosen = choice.off
				mark()
				GoalLine.refresh()
				send()
			end,
		})
	end
	mark()
end

function NextGoalUi.start()
	Ui.addPage("Settings", {
		id = "goal", title = "Goal", art = "arrow", order = 3, show = show, hide = function()
			table.clear(buttons)
		end,
	})
	State.onChange(function()
		mark()
		send()
	end)
	GoalLine.setStanding(goal)
end

return NextGoalUi

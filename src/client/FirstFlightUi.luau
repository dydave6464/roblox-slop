-- First Flight on the screen: the goal line with "3/8", the present step and its pay; for a second the finished one in
-- green; and a window with all eight steps, opened by a click on the line. What the line speaks of is shown too: the
-- arrow of Tracker leads there, the button glows. The rules are in Shared.FirstFlight.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossFx = require(script.Parent.BossFx)
local FlightController = require(script.Parent.FlightController)
local GoalLine = require(script.Parent.GoalLine)
local PlotUi = require(script.Parent.PlotUi)
local RewardFx = require(script.Parent.RewardFx)
local State = require(script.Parent.State)
local Tracker = require(script.Parent.Tracker)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local FirstFlight = require(Shared:WaitForChild("FirstFlight"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local MineRules = require(Shared:WaitForChild("MineRules"))
local Rewards = require(Shared:WaitForChild("Rewards"))

local DONE_SECONDS = 1
local WINDOW = "FirstFlight"
local MARGIN = 60 -- studs beyond a place that still count as being there
local AT_NODE = 30 -- studs from a mineral at which the arrow to it goes
local FIRST_PLANET = Catalog.planetOrder[1]
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

type Row = { id: string, name: string, done: boolean, progress: number, goal: number, reward: string, given: any }
-- steps that are done and what they pay together; untilTime: the end of their second, once the player sees them
type Finished = { name: string, count: number, given: any, untilTime: number? }

local FirstFlightUi = {}

local last: { Row }? = nil -- the steps of the profile before; nil as long as none was counted
local waiting: Finished? = nil -- done, but the line was not seen since: a window, a fight or a banner is there
local showing: Finished? = nil
local window: any = nil
local drawnRows = ""
local isFar: boolean? = nil -- the line sent them on to somewhere on the planet
local arrows: { [Instance]: FirstFlight.Arrow } = setmetatable({}, { __mode = "k" }) :: any -- one for a node: Tracker tells them apart

-- "930 Coins, 5 Energy Crystals (Crystal)" without the planet, where there is little room.
local function short(reward: string): string
	return (string.gsub(reward, " %b()", ""))
end

---------------------------------------------------------------- where the player is, and what is shown to them
-- The nearest node of a kind that breaks soon, for the arrow, and the studs to the nearest of all.
local function nodesHere(profile, tag: string, position: Vector3): (FirstFlight.Arrow?, number)
	local node, mineralId, nearest = MineRules.easiest(CollectionService:GetTagged(tag), position, profile)
	if not node then
		return nil, nearest
	end
	local at = node.Position
	local arrow: FirstFlight.Arrow = arrows[node]
		or { pos = { x = at.X, y = at.Y, z = at.Z }, name = if mineralId then Catalog.minerals[mineralId].name else "Energy Crystal", near = AT_NODE }
	arrows[node] = arrow
	return arrow, nearest
end

local function look(profile): FirstFlight.Here
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = if root then { x = root.Position.X, y = root.Position.Y, z = root.Position.Z } else nil
	local place = if at then Layout.placeNear(at, MARGIN) or "space" else nil
	local ore, energy, reach
	if place == FIRST_PLANET and not FirstFlight.isOver(profile) then
		local toOre, toEnergy
		ore, toOre = nodesHere(profile, "OreNode", root.Position)
		energy, toEnergy = nodesHere(profile, "EnergyNode", root.Position)
		reach = { ore = toOre, energy = toEnergy }
	end
	return {
		place = place,
		at = at,
		ore = ore,
		energy = energy,
		reach = reach,
		far = isFar,
		plot = PlotUi.isHome(),
		leads = Tracker.isFree(),
		device = BossFx.stateOf(FIRST_PLANET),
	}
end

local function show(profile, here: FirstFlight.Here): FirstFlight.Next?
	local now = FirstFlight.next(profile, Ui.byTouch(), FlightController.isFlying(), here)
	Tracker.guide(if now then now.arrow else nil)
	Ui.pointAt(if now then now.button else nil, true)
	isFar = now ~= nil and now.far == true
	return now
end

local function deviceClock(): string
	local device = BossFx.stateOf(FIRST_PLANET)
	return Format.time(math.max((device and device.endsAt or 0) - workspace:GetServerTimeNow(), 0))
end

---------------------------------------------------------------- the line
local function openList()
	window.open()
end

-- The player sees the green line: now its second begins.
local function celebrate(line: Frame)
	local finished = waiting
	if finished then
		waiting, showing = nil, finished
		finished.untilTime = os.clock() + DONE_SECONDS
		RewardFx.play((line:FindFirstChild("Tag") or line) :: GuiObject, finished.given)
	end
end

local function source(): GoalLine.Goal?
	local profile = State.get()
	if not profile then
		return nil
	end
	local here = look(profile)
	local now = show(profile, here)
	local count = `{FirstFlight.doneCount(profile)}/{FirstFlight.COUNT}`
	if showing and os.clock() >= (showing.untilTime or 0) then
		showing = nil
	end
	local finished = showing or waiting
	if finished then
		return {
			text = if finished.count == 1 then finished.name .. ": done!" else finished.count .. " steps done!",
			tag = count, color = "green", pay = "+" .. short(Rewards.text(finished.given)), done = true, onClick = openList,
			onShown = if finished == waiting then celebrate else nil,
		}
	end
	local goal = GoalLine.firstFlight(here)
	if goal then
		goal.tag, goal.onClick = count, openList
		goal.clock = if now and now.endsAt then deviceClock else nil
		for _, row in FirstFlight.view(profile) do
			if not row.done then
				goal.pay = short(row.reward)
				break
			end
		end
	end
	return goal
end

-- Adds the pay of one more step.
local function add(finished: Finished, row: Row)
	finished.name = row.name
	finished.count += 1
	for key, value in row.given do
		local before = finished.given[key]
		finished.given[key] = if type(value) == "number" and before then before + value else value
	end
end

-- What is done now and was not before waits until the player sees the line.
local function compare(profile)
	local rows: { Row } = FirstFlight.view(profile)
	local before = last
	-- a profile without any step: the server has yet to tick what an older player is past, which is nothing to celebrate
	last = if next(profile.firstFlight) ~= nil then rows else nil
	if not before then
		return
	end
	for i, row in rows do
		if row.done and not before[i].done then
			local finished: Finished = waiting or { name = "", count = 0, given = {} }
			waiting = finished
			add(finished, before[i])
		end
	end
end

---------------------------------------------------------------- the list
local function rowsKey(): string
	local profile = State.get()
	local parts = {}
	for _, row in if profile then FirstFlight.view(profile) else {} do
		table.insert(parts, `{row.done} {row.progress} {row.reward}`)
	end
	return table.concat(parts, "|")
end

local function drawRow(body: Frame, row: Row, at: UDim2, w: number, h: number, isNow: boolean, phone: boolean)
	local plate = UiKit.plate(body, if row.done then "green" elseif isNow then "gold" else "white", {
		name = "Step_" .. row.id, size = UDim2.fromOffset(w, h), position = at, corner = 12, stroke = if phone then 3 else 4, lip = if phone then 4 else 6, gloss = isNow or row.done,
	})
	local face = plate.face
	local side = if phone then 28 else 34
	local box = UiKit.plate(face, if row.done then "white" else "night", {
		name = "Box", size = UDim2.fromOffset(side, side), position = UDim2.new(0, 8, 0.5, 0), anchor = Vector2.new(0, 0.5), corner = 8, stroke = 3, lip = 3, gloss = false,
	})
	if row.done then
		UiKit.icon(box.face, "check", { size = UDim2.fromScale(1.3, 1.3), position = UDim2.fromScale(0.5, 0.45), anchor = Vector2.new(0.5, 0.5) })
	end
	local waits = not row.done and row.progress >= row.goal
	local name = row.name
	if not row.done and row.goal > 1 then
		name ..= ` ({math.floor(row.progress)}/{row.goal})`
	end
	local pay = if waits then "Make room first" else row.reward
	local x = side + 18
	-- a step that is done shows no pay: some were passed long ago and never paid
	local nameInk = if row.done then nil else "text"
	local payInk = if waits then "bad" elseif isNow then "text" else "price" -- the present row is gold
	if phone then
		pay = short(pay)
		UiKit.text(face, name, {
			name = "Name", size = if row.done then 18 else 16, ink = nameInk, font = "body", fit = true, align = LEFT,
			box = UDim2.new(1, -x - 6, if row.done then 1 else 0.5, 0), position = UDim2.fromOffset(x, 0),
		})
		if not row.done then
			UiKit.text(face, pay, {
				name = "Pay", size = 16, ink = payInk, fit = true, align = LEFT, box = UDim2.new(1, -x - 6, 0.5, 0), position = UDim2.new(0, x, 0.5, -2),
			})
		end
		return
	end
	local payWide = if row.done then 0 else 240
	UiKit.text(face, name, {
		name = "Name", size = 21, ink = nameInk, font = "body", fit = true, align = LEFT, box = UDim2.new(1, -x - payWide - 20, 1, 0), position = UDim2.fromOffset(x, 0),
	})
	if not row.done then
		UiKit.text(face, pay, {
			name = "Pay", size = 18, ink = payInk, wrap = true, align = RIGHT, box = UDim2.new(0, payWide, 1, 0), position = UDim2.new(1, -payWide - 12, 0, 0),
		})
	end
end

local function drawList(body: Frame)
	local profile = State.get()
	drawnRows = rowsKey()
	if not profile then
		return
	end
	local phone = Ui.view().kind == "phone"
	local room = Ui.sizeOf(body)
	local columns = if phone then 2 else 1
	local each = FirstFlight.COUNT / columns
	local gap = 6
	local w = (room.X - 16 - (columns - 1) * 8) / columns
	local h = math.min(52, (room.Y - 14 - (each - 1) * gap) / each)
	local step = FirstFlight.step(profile)
	for i, row in FirstFlight.view(profile) do
		local column, line = (i - 1) // each, (i - 1) % each
		drawRow(body, row, UDim2.fromOffset(8 + column * (w + 8), 8 + line * (h + gap)), w, h, row.id == step, phone)
	end
end

function FirstFlightUi.start()
	window = Ui.window(WINDOW, { title = "First Flight", art = "fly", w = 640, h = 560, phone = { w = 600, h = 296 } })
	Ui.addPage(WINDOW, { id = "steps", title = "First Flight", art = "fly", order = 1, show = drawList, hide = function() end })
	GoalLine.setSource(source)
	State.onChange(function(profile)
		compare(profile)
		GoalLine.refresh()
		if window.isOpen() and rowsKey() ~= drawnRows then
			UiKit.clear(window.body)
			drawList(window.body)
		end
	end)
end

return FirstFlightUi

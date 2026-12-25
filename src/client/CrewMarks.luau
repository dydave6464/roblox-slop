-- The crewmates in the world: a coloured name with an arrow that leads to them in space, their health in a guardian's
-- fight, and their heads on the star map. Nothing runs without a crew.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CrewView = require(script.Parent.CrewView)
local Toasts = require(script.Parent.Toasts)
local Tracker = require(script.Parent.Tracker)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightRules = require(Shared:WaitForChild("FlightRules"))
local Layout = require(Shared:WaitForChild("Layout"))

local CLOSE = 25 -- studs: who is that near is seen without a mark; further off a hill of a planet may hide them
local OVER = 5 -- studs over the middle of a crewmate, where the arrow points
local HEALTH_STEP = 0.2
local GAP = 7 -- between a mark and any part of the interface: pictures may hang over a part by 6
local PASSING = { title = true } -- a line of text that comes in the middle of the screen for a moment

local CrewMarks = {}

type Box = { x: number, y: number, w: number, h: number }
type Mark = { frame: Frame, arrow: Frame, label: TextLabel, name: string, w: number, h: number }

local layer: Frame = nil :: any
local marks: { [number]: Mark } = {} -- by userId
local stepping: RBXScriptConnection? = nil

---------------------------------------------------------------- where a mark stands
-- The room for the middle of a mark of one size: inside x1, y1, x2, y2 and out of the walls. x, y: the place
-- from which marks move outwards, in the largest free piece of the screen and there as near to the middle as it can be
-- with room on all sides.
export type Room = { w: number, h: number, high: number, x1: number, y1: number, x2: number, y2: number, walls: { Box }, x: number, y: number }

local function isFree(room: Room, x: number, y: number): boolean
	if x < room.x1 or y < room.y1 or x > room.x2 or y > room.y2 then
		return false
	end
	for _, wall in room.walls do
		if x > wall.x and x < wall.x + wall.w and y > wall.y and y < wall.y + wall.h then
			return false
		end
	end
	return true
end

-- view: its w, h; boxes: the parts of the interface that show; w, h: the mark.
function CrewMarks.room(view: any, boxes: { [string]: Box }, w: number, h: number): Room
	local walls = {}
	for id, box in boxes do
		if not PASSING[id] then
			table.insert(walls, { x = box.x - w / 2 - GAP, y = box.y - h / 2 - GAP, w = box.w + w + 2 * GAP, h = box.h + h + 2 * GAP })
		end
	end
	local midX, midY = view.w / 2, view.h / 2
	local room = {
		w = view.w, h = view.h, high = h, walls = walls, x = midX, y = midY,
		x1 = w / 2 + GAP, y1 = h / 2 + GAP, x2 = view.w - w / 2 - GAP, y2 = view.h - h / 2 - GAP,
	}
	table.sort(walls, function(a, b)
		return a.y < b.y
	end)
	local xs = { room.x1, room.x2 }
	for _, wall in walls do
		for _, x in { wall.x, wall.x + wall.w } do
			if x > room.x1 and x < room.x2 then
				table.insert(xs, x)
			end
		end
	end
	local most = 0
	local function try(left: number, right: number, top: number, bottom: number)
		if bottom > top and (right - left) * (bottom - top) > most then
			most = (right - left) * (bottom - top)
			local x, y, roomX, roomY = (left + right) / 2, (top + bottom) / 2, (right - left) / 4, (bottom - top) / 4
			room.x, room.y = math.clamp(midX, x - roomX, x + roomX), math.clamp(midY, y - roomY, y + roomY)
		end
	end
	for _, left in xs do
		for _, right in xs do
			if right > left then -- the free pieces of this strip, from the top down
				local y = room.y1
				for _, wall in walls do
					if wall.x < right and wall.x + wall.w > left then
						try(left, right, y, math.min(wall.y, room.y2))
						y = math.max(y, wall.y + wall.h)
					end
				end
				try(left, right, y, room.y2)
			end
		end
	end
	return room
end

-- Where the line x + t * dx is between low and high: from the first t to the second.
local function range(x: number, dx: number, low: number, high: number): (number, number)
	if math.abs(dx) < 1e-9 then
		return if x > low and x < high then -math.huge else math.huge, math.huge
	end
	local a, b = (low - x) / dx, (high - x) / dx
	return math.min(a, b), math.max(a, b)
end

-- How many times dx, dy one can go from the room's free place before a wall or the edge.
local function reach(room: Room, dx: number, dy: number): number
	local _, mostX = range(room.x, dx, room.x1, room.x2)
	local _, mostY = range(room.y, dy, room.y1, room.y2)
	local most = math.min(mostX, mostY)
	for _, wall in room.walls do
		local inX, outX = range(room.x, dx, wall.x, wall.x + wall.w)
		local inY, outY = range(room.y, dy, wall.y, wall.y + wall.h)
		local first, last = math.max(inX, inY), math.min(outX, outY)
		if first < last - 1e-6 and last > 1e-6 then
			most = math.min(most, first)
		end
	end
	return math.max(most, 0)
end

--[[ Where the middle of a mark stands, and the turn of its arrow in degrees: 180 points down at somebody on the screen,
0 up at them; else the mark is as far out as the interface lets it, and points the way to turn.
rel: the crewmate in the camera's space (x right, y up, -z ahead); fov: the camera's, in degrees; top: how much of the
camera's picture is above the view. ]]
function CrewMarks.place(rel, fov: number, top: number, room: Room): (number, number, number)
	local dx, dy, most = rel.X, -rel.Y, math.huge
	if rel.Z < -1 then
		local middle = (room.h + top) / 2
		local scale = middle / (math.tan(math.rad(fov) / 2) * -rel.Z)
		local x, y = room.w / 2 + dx * scale, middle - top + dy * scale
		if isFree(room, x, y - room.high / 2) then
			return x, y - room.high / 2, 180 -- its lower edge is at the crewmate
		elseif isFree(room, x, y + room.high / 2) then
			return x, y + room.high / 2, 0 -- from below: over them is something else
		elseif x > 0 and x < room.w and y > 0 and y < room.h then
			dx, dy, most = x - room.x, y - room.y, 1 -- on the screen, but behind something: no further than they are
		end
	end
	if math.abs(dx) + math.abs(dy) < 0.01 then
		dx, dy = 0, 1 -- straight behind
	end
	local far = math.min(reach(room, dx, dy), most)
	return room.x + dx * far, room.y + dy * far, math.deg(math.atan2(dx, -dy))
end

-- The place somebody is at, nil in open space.
local function placeAt(at: Vector3): string?
	return Layout.placeNear({ x = at.X, z = at.Z }, FlightRules.OPEN_MARGIN)
end

-- Whether a mark helps: one of the two is in open space, or both are at the same place, however wide that is.
local function wanted(here: Vector3, spot: any): boolean
	if (spot.at - here).Magnitude < CLOSE then
		return false
	end
	local own, other = placeAt(here), placeAt(spot.at)
	return own == nil or other == nil or own == other
end

local function newMark(mate: any): Mark
	local phone = Ui.view().kind == "phone"
	local side, size, most = if phone then 26 else 34, if phone then 16 else 19, if phone then 130 else 170
	local text = CrewView.shorten(mate.name, "body", size, most)
	local wide = math.max(math.ceil(Ui.textBounds(text, "body", size).X) + 10, side)
	local frame = Instance.new("Frame")
	frame.Name = "Mate" .. mate.userId
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(wide, side + size + 8)
	frame.Parent = layer
	local arrow = Tracker.arrow(frame, side, mate.color)
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	local label = UiKit.text(frame, text, {
		name = "PlayerName", size = size, font = "body", light = "text", anchor = Vector2.new(0.5, 0.5), box = UDim2.fromOffset(wide, size + 8),
	})
	label.TextColor3 = mate.color
	return { frame = frame, arrow = arrow, label = label, name = mate.name, w = wide, h = side + size + 8 }
end

local function dropMark(userId: number)
	marks[userId].frame:Destroy()
	marks[userId] = nil
end

local rooms: { [string]: Room } = {} -- by the size of a mark, until something of the interface comes or goes
local parts: { [string]: Box } = {} -- what the marks keep away from
local partsKey = ""

-- The places of notices and of a trade request count only while there are some: they are in the middle of the screen.
local function lookAtParts()
	local view, notices, request = Ui.view(), Toasts.covers(), Toasts.hasRequest()
	local key = `{request} {if notices then `{notices.x} {notices.y} {notices.w} {notices.h}` else ""}`
	if next(parts) and key == partsKey then
		return
	end
	partsKey = key
	parts = table.clone(Ui.boxes())
	parts.toasts = notices :: any
	parts.request = if request then parts.request else nil :: any
	if view.kind ~= "mouse" then -- Roblox's own jump button
		parts.jump = { x = view.w - view.jump.left, y = view.h - view.jump.top, w = view.jump.size, h = view.jump.size }
	end
	table.clear(rooms)
end

local function roomOf(mark: Mark): Room
	local key = `{mark.w} {mark.h}`
	rooms[key] = rooms[key] or CrewMarks.room(Ui.view(), parts, mark.w, mark.h)
	return rooms[key]
end

local function step()
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local off = not camera or not root or Ui.anyOpen() or Ui.box("health") ~= nil -- in a fight their health says enough
	local view = Ui.view()
	if not off then
		lookAtParts()
	end
	for _, mate in CrewView.mates() do
		local spot = if off then nil else CrewView.spot(mate.userId)
		local mark = marks[mate.userId] or newMark(mate)
		marks[mate.userId] = mark
		local on = spot ~= nil and wanted((root :: BasePart).Position, spot)
		mark.frame.Visible = on
		if on then
			local rel = camera.CFrame:PointToObjectSpace((spot :: any).at + Vector3.new(0, OVER, 0))
			-- the camera also draws under Roblox's top bar, 58 pixels of the screen
			local x, y, turn = CrewMarks.place(rel, camera.FieldOfView, 58 / view.scale, roomOf(mark))
			mark.frame.Position = UDim2.fromOffset(x, y)
			mark.arrow.Rotation = turn
			local up = math.abs(turn) < 90 -- the name stands behind the arrow
			local arrow, label = mark.arrow.Size.Y.Offset / 2, mark.label.Size.Y.Offset / 2
			mark.arrow.Position = UDim2.new(0.5, 0, 0, if up then arrow else mark.h - arrow)
			mark.label.Position = UDim2.new(0.5, 0, 0, if up then mark.h - label else label)
		end
	end
end

---------------------------------------------------------------- health in a fight
local healthRoot: Frame = nil :: any
local rows: { [number]: any } = {} -- the bars by userId
local rowsKey = ""

-- The crewmates who fight at the same place as the player.
local function fighters(): { any }
	local list = {}
	if Ui.box("health") then
		local own = Players.LocalPlayer.Character
		local root = own and own:FindFirstChild("HumanoidRootPart")
		for _, mate in CrewView.mates() do
			local spot = CrewView.spot(mate.userId)
			if spot and spot.fight and root and (spot.at - root.Position).Magnitude < 700 then
				table.insert(list, { mate = mate, health = spot.health })
			end
		end
	end
	return list
end

local function drawHealth()
	local list = fighters()
	Ui.setState({ crew = if #list > 0 then #list else false })
	local at = Ui.box("crew")
	local key = if at then `{at.w} {at.h}` else ""
	for _, one in if at then list else {} do
		key ..= ` {one.mate.userId}:{one.mate.slot}`
	end
	if key ~= rowsKey then
		rowsKey = key
		healthRoot:ClearAllChildren()
		table.clear(rows)
		for i, one in if at then list else {} do
			local high = (at :: any).h / #list
			local phone = high < 30
			rows[one.mate.userId] = UiKit.bar(healthRoot, one.mate.plate, {
				name = "Mate" .. one.mate.userId, size = UDim2.new(1, 0, 0, high - 6), position = UDim2.fromOffset(0, (i - 1) * high + 3),
				corner = if phone then 7 else 9, stroke = 3, textSize = if phone then 16 else 19,
			})
		end
	end
	for _, one in list do
		if rows[one.mate.userId] then
			local size = if (at :: any).h / #list < 30 then 16 else 19
			rows[one.mate.userId].set(one.health, CrewView.shorten(one.mate.name, "display", size, (at :: any).w - 12))
		end
	end
end

---------------------------------------------------------------- on the star map
--[[ Puts the heads of the crewmates on the map. sky: the frame of the map; at: a world position -> x, y in it.
Called again and again while the map is open. ]]
function CrewMarks.onMap(sky: Frame, at: (Vector3) -> (number, number))
	local here = {}
	for _, mate in CrewView.mates() do
		local spot = CrewView.spot(mate.userId)
		if spot then
			local name = "Mate" .. mate.userId
			here[name] = true
			local dot = sky:FindFirstChild(name) :: ImageLabel?
			if not dot then
				local side = if Ui.view().kind == "phone" then 24 else 30
				local new = Instance.new("ImageLabel")
				new.Name = name
				new.AnchorPoint = Vector2.new(0.5, 0.5)
				new.Size = UDim2.fromOffset(side, side)
				new.BackgroundColor3 = mate.color
				new.Image = `rbxthumb://type=AvatarHeadShot&id={mate.userId}&w=150&h=150`
				new.ZIndex = 7
				local round = Instance.new("UICorner")
				round.CornerRadius = UDim.new(0.5, 0)
				round.Parent = new
				local edge = Instance.new("UIStroke")
				edge.Color = mate.color
				edge.Thickness = 3
				edge.Parent = new
				new:SetAttribute("Mate", true)
				new.Parent = sky
				dot = new
			end
			(dot :: ImageLabel).Position = UDim2.fromOffset(at(spot.at))
		end
	end
	for _, child in sky:GetChildren() do
		if child:GetAttribute("Mate") and not here[child.Name] then
			child:Destroy()
		end
	end
end

---------------------------------------------------------------- start
local function onCrew()
	local here = {}
	for _, mate in CrewView.mates() do
		here[mate.userId] = mate
	end
	for userId, mark in marks do
		if not here[userId] or here[userId].name ~= mark.name then
			dropMark(userId)
		end
	end
	if next(here) and not stepping then
		stepping = RunService.RenderStepped:Connect(step)
	elseif not next(here) and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

function CrewMarks.start()
	layer = Ui.layer("CrewMarks", -1) -- under everything else
	healthRoot = Instance.new("Frame")
	healthRoot.Name = "CrewHealth"
	healthRoot.BackgroundTransparency = 1
	healthRoot.Parent = (Ui.layer("CrewHealth", 2)) -- under the crosshair
	Ui.place(healthRoot, "crew")
	local kind = Ui.view().kind
	Ui.onLayout(function()
		parts = {} -- to be looked at again
		if Ui.view().kind ~= kind then -- the marks have other sizes there
			kind = Ui.view().kind
			for userId in marks do
				dropMark(userId)
			end
		end
	end)
	CrewView.onChange(onCrew)
	task.spawn(function()
		while true do
			task.wait(HEALTH_STEP)
			if stepping or rowsKey ~= "" then
				local ok, message = pcall(drawHealth)
				if not ok then
					warn("CrewMarks: " .. tostring(message))
				end
			end
		end
	end)
end

return CrewMarks

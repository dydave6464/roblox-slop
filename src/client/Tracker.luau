-- The sign that leads to the tracked place: its name, the flight time at the speed of the equipped wings, and
-- an arrow that turns like a compass. StarMap says what is tracked; while that is nothing, it leads where First
-- Flight says (Tracker.guide), then where the goal line sends the player (Tracker.head), and without that where a
-- region's compass says (Tracker.help). Nothing runs while there is nowhere to lead. It stands where UiLayout says; in
-- a fight there is no place for it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DiscoveryTitle = require(script.Parent.DiscoveryTitle)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local WingVisuals = require(script.Parent.WingVisuals)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local MapView = require(Shared:WaitForChild("MapView"))
local Rules = require(Shared:WaitForChild("Rules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local STEP = 1 / 30 -- between two updates while it shows
local HIDDEN_STEP = 0.3
local LEFT = Enum.TextXAlignment.Left
local APART = 6 -- between the time and the planet beside it

local Tracker = {}

local pill: Frame? = nil -- everything of it, in its box
local parts: any = nil -- { arrow, name, time, planet }
local trackedId = nil
local guest = nil -- the target of something that is no place (the Nomad), as StarMap gave it
local unchosen = false -- nobody chose what is tracked: it gives way to the goal line
local guided = nil -- where First Flight leads: { pos, name, near }
local headed = nil -- the same from GoalLine
local helped = nil -- the same from RegionCompass
local target = nil -- { pos, name, planet?, near? }; near: gone within so many studs
local speed = 0
local running = false

-- An arrow with a dark edge that points up when not turned. Turn the frame.
function Tracker.arrow(parent: Instance, size: number, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Arrow"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, size)
	local function picture(share: number, tint: Color3, z: number)
		UiKit.icon(frame, "arrow", {
			size = UDim2.fromScale(share, share), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = tint, z = z,
		})
	end
	local dark = UiTheme.outline
	picture(1, Color3.fromRGB(dark[1], dark[2], dark[3]), 1)
	picture(0.72, color, 2)
	frame.Parent = parent
	return frame
end

-- Draws the sign for this kind of screen: a gold plate with the arrow, a blue one with the words.
local function draw(holder: Frame)
	local shown = pill ~= nil and pill.Visible
	if pill then
		pill:Destroy()
	end
	local phone = Ui.view().kind == "phone"
	local all = Instance.new("Frame")
	all.Name = "Pill"
	all.BackgroundTransparency = 1
	all.Size = UDim2.fromScale(1, 1)
	all.Visible = shown
	all.Parent = holder
	local high = if phone then 48 else 74
	local wide = if phone then 48 else 82
	local corner, stroke, lip = if phone then 11 else 14, if phone then 3 else 5, if phone then 5 else 8
	UiKit.plate(all, "blue", { name = "Words", corner = corner, stroke = stroke, lip = lip, rays = true })
	local gold = UiKit.plate(all, "gold", { name = "Gold", size = UDim2.new(0, wide, 1, 0), corner = corner, stroke = stroke, lip = lip })
	gold.frame.ZIndex = 2
	local side = if phone then 38 else 60
	local arrow = Tracker.arrow(gold.face, side, Color3.new(1, 1, 1))
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.ZIndex = 3
	local words = (all:FindFirstChild("Words") :: any):FindFirstChild("Face")
	local left = wide + (if phone then 7 else 12)
	local nameSize, timeSize = if phone then 17 else 23, if phone then 26 else 32
	local half = math.floor((high - lip) * 0.46)
	local function line(name: string, size: number, light: string, y: number, h: number): TextLabel
		return UiKit.text(words, "", {
			name = name, size = size, light = light, align = LEFT, fit = true,
			position = UDim2.fromOffset(left, y), box = UDim2.new(1, -left - 8, 0, h),
		})
	end
	local name = line("PlaceName", nameSize, "text", 1, half)
	local time = line("Time", timeSize, "number", half - 1, high - lip - half)
	-- the planet a hidden spot is on, right of the time
	local planet = line("Planet", if phone then 16 else 18, "text", half - 1, high - lip - half)
	pill, parts = all, { arrow = arrow, name = name, time = time, planet = planet, left = left, timeSize = timeSize }
end

local function wide(text: string, size: number): number
	return math.ceil(Ui.textBounds(text, "display", size).X)
end

local function smallest(): number
	return (UiTheme.MIN_TEXT :: any)[Ui.view().kind]
end

-- A planet without the word "Planet" if it does not fit; anything else without its first words: "Abandoned Laboratory"
-- is only "Laboratory" here. The planet beside the time says which one.
local function shorter(text: string, room: number): string
	if wide(text, smallest()) > room then
		text = string.gsub(text, " Planet$", "")
	end
	while wide(text, smallest()) > room do
		local rest = string.match(text, "^%S+%s+(.+)$")
		if not rest then
			break
		end
		text = rest
	end
	return text
end

-- Of the words, in design pixels; nil while the sign has no place. Not measured: a label that was just made, or is
-- made during a fight, has no size yet.
local function wordsRoom(): number?
	local at = Ui.box("tracker")
	return if at and parts then at.w - parts.left - 8 else nil
end

local function writeNames()
	local room = wordsRoom()
	if room and target then
		parts.name.Text = shorter(target.name, room)
	end
end

local function writeTime(text: string)
	if parts.time.Text == text and parts.written == target then
		return
	end
	parts.written = target
	local planet = if target.planet then (string.gsub(target.planet, " Planet$", "")) else ""
	local room = wordsRoom() or 0 -- it shows, so it has a place
	local size = parts.timeSize
	if planet ~= "" then -- a long time gets smaller beside it
		local taken = wide(planet, smallest()) + APART
		while size > smallest() and wide(text, size) + taken > room do
			size -= 1
		end
	end
	local timeWide = if planet == "" then room else wide(text, size)
	parts.time.Size = UDim2.new(0, timeWide, 0, parts.time.Size.Y.Offset)
	parts.time.TextSize = size
	parts.time.Text = text
	parts.planet.Position = UDim2.new(0, parts.left + timeWide + APART, 0, parts.planet.Position.Y.Offset)
	parts.planet.Size = UDim2.new(0, math.max(room - timeWide - APART, 0), 0, parts.planet.Size.Y.Offset)
	parts.planet.Text = planet
end

local function build()
	local root = Ui.layer("Tracker", 2) -- under the buttons, bars, toasts and windows
	local holder = Instance.new("Frame")
	holder.Name = "Tracker"
	holder.BackgroundTransparency = 1
	holder.Parent = root
	draw(holder)
	Ui.place(holder, "tracker")
	local kind = Ui.view().kind
	Ui.onLayout(function()
		if kind ~= Ui.view().kind then
			kind = Ui.view().kind
			draw(holder)
		end
		writeNames() -- also when it gets its place back after a fight
	end)
end

-- Returns whether the tracker shows.
local function update(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not target or not root or not camera or not Ui.box("tracker") or Ui.anyOpen() or DiscoveryTitle.isShowing() then
		return false
	end
	if Toasts.isRaised() or Toasts.hasRequest() then
		return false -- on a narrow phone they need its place
	end
	local position = Vector3.new(target.pos.x, target.pos.y, target.pos.z)
	local distance = (position - root.Position).Magnitude
	if not (distance > (target.near or MapView.HIDE_DISTANCE)) then
		return false
	end
	local rel = camera.CFrame:PointToObjectSpace(position)
	parts.arrow.Rotation = MapView.heading({ x = rel.X, z = rel.Z })
	writeTime(Format.time(MapView.flightSeconds(distance, speed)))
	return true
end

local function run()
	running = true
	while target do
		local ok, shows = pcall(update)
		if not ok then
			warn("Tracker: " .. tostring(shows))
			break
		end
		(pill :: Frame).Visible = shows -- another one after a change of the screen
		Toasts.setTracker(shows)
		task.wait(if shows then STEP else HIDDEN_STEP)
	end
	if pill then
		pill.Visible = false
	end
	Toasts.setTracker(false)
	running = false
end

local function refresh()
	local profile = State.get()
	target = if not profile then nil elseif trackedId and not (unchosen and headed) then guest or MapView.target(profile, trackedId) else guided or headed or helped
	WingVisuals.pointTo(if target and target ~= helped then Vector3.new(target.pos.x, target.pos.y, target.pos.z) else nil)
	if not target then
		return
	end
	local wing = Rules.findWing(profile, profile.equippedWing)
	speed = if wing then Rules.wingStats(wing).speed else 0
	if not pill then
		build()
	end
	writeNames()
	if not running then
		task.spawn(run)
	end
end

-- Leads to a map id, or nowhere (nil). own: { pos, name } of something that is not in Layout. byDefault: a new player's
-- first target, which nobody chose.
function Tracker.set(id: string?, own: any?, byDefault: boolean?)
	if trackedId ~= id or guest ~= own or unchosen ~= (byDefault == true) then
		trackedId, guest, unchosen = id, own, byDefault == true
		refresh()
	end
end

-- Leads there while the player follows nothing else; nil: nowhere. goal: FirstFlight.Arrow
function Tracker.guide(goal: any?)
	if guided ~= goal then
		guided = goal
		refresh()
	end
end

-- Leads there after First Flight, while the next goal is a flight (GoalLine); nil: it is none. goal: FirstFlight.Arrow
function Tracker.head(goal: any?)
	if headed ~= goal then
		headed = goal
		refresh()
	end
end

-- The last resort, without a mark at the wings: what is near on a planet. goal: RegionRules.compass
function Tracker.help(goal: any?)
	if helped ~= goal then
		helped = goal
		refresh()
	end
end

-- Whether it leads to the goal of Tracker.guide, or would.
function Tracker.isFree(): boolean
	return trackedId == nil
end

function Tracker.start()
	State.onChange(function()
		if trackedId or guided or headed or helped then
			refresh()
		end
	end)
end

return Tracker

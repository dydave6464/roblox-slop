-- Writes the times of the next events on the signs of the Star Arena (tag ArenaSign, built by ArenaBuilder): the
-- board at the rim of the deck, on both sides, and a large one that floats over the arena while it is empty.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArenaUi = require(script.Parent.ArenaUi)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gather = require(Shared:WaitForChild("Gather"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local WIDTH, HIGH = 1000, 470 -- in pixels of the sign
local STUDS = Vector2.new(64, 30) -- how large the one over the arena is
local SEEN_FROM, BIG_FROM = 240, 1200 -- studs; the board from the other end of the deck, too
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

local ArenaSigns = {}

local ROWS = {
	leviathan = { color = "purple", art = "skull" },
	star_heart = { color = "magenta", art = "crystal" },
}

-- times: { [event] = its label on each side }
type Sign = { guis: { any }, big: boolean, times: { [string]: { TextLabel } } }
local signs: { [Instance]: Sign } = {}

-- "23:10", "1:03:10".
function ArenaSigns.clock(seconds: number): string
	local whole = math.max(math.ceil(seconds - 1e-6), 0)
	local hours, minutes, rest = whole // 3600, whole % 3600 // 60, whole % 60
	return if hours > 0 then string.format("%d:%02d:%02d", hours, minutes, rest) else string.format("%d:%02d", minutes, rest)
end

-- What stands behind the name of an event: its time, or that it is on (only when it is on this server).
function ArenaSigns.timeText(kind: string, now: number, current: ArenaUi.Event?): string
	if current and current.kind == kind and now >= current.startsAt and now < current.endsAt then
		return "Now!"
	end
	local startsAt = if current and current.kind == kind and now < current.startsAt then current.startsAt else Gather.next(now, kind).startsAt
	return "in " .. ArenaSigns.clock(startsAt - now)
end

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- One side of a sign; adds its labels to `times`.
local function side(part: BasePart, big: boolean, name: string, face: Enum.NormalId, times: { [string]: { TextLabel } }): any
	local gui: any = Instance.new(if big then "BillboardGui" else "SurfaceGui")
	gui.Name = name
	gui.Adornee = part
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the plates of UiKit are built for it
	gui.LightInfluence = 0
	gui.ClipsDescendants = not big
	gui.Active = false
	local page = Instance.new("Frame")
	page.Name = "Page"
	page.Size = UDim2.fromOffset(WIDTH, HIGH)
	page.BorderSizePixel = 0
	page.BackgroundColor3 = Color3.new(1, 1, 1)
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(rgb(UiTheme.plates.night.top), rgb(UiTheme.plates.night.bottom))
	shade.Rotation = 90
	shade.Parent = page
	local scale: UIScale? = nil
	if big then
		gui.Size = UDim2.fromScale(STUDS.X, STUDS.Y) -- in studs: it grows as one comes nearer
		gui.MaxDistance = BIG_FROM
		page.BackgroundTransparency = 0.15
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 40)
		corner.Parent = page
		scale = Instance.new("UIScale")
		scale.Parent = page
	else
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(WIDTH, HIGH)
		gui.MaxDistance = SEEN_FROM
	end
	UiKit.text(page, "Star Arena", { name = "Title", size = 92, box = UDim2.fromOffset(WIDTH - 40, 120), position = UDim2.fromOffset(20, 8) })
	for i, kind in Gather.order do
		local look = ROWS[kind]
		local plate = UiKit.plate(page, look.color, {
			name = kind, position = UDim2.fromOffset(24, 136 + (i - 1) * 162), size = UDim2.fromOffset(WIDTH - 48, 148), corner = 26, stroke = 6, lip = 12,
		}).face
		UiKit.icon(plate, look.art, { size = UDim2.fromOffset(112, 112), position = UDim2.new(0, 18, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true })
		UiKit.text(plate, Gather.kinds[kind].name, { name = "Name", size = 66, align = LEFT, box = UDim2.new(0, 500, 1, 0), position = UDim2.fromOffset(148, 0) })
		times[kind] = times[kind] or {}
		table.insert(times[kind], UiKit.text(plate, "", { name = "Time", size = 66, light = "number", align = RIGHT, box = UDim2.new(0, 300, 1, 0), position = UDim2.new(1, -20, 0, 0), anchor = Vector2.new(1, 0) }))
	end
	page.Parent = gui
	gui.Parent = part
	if scale then -- a billboard is as many pixels wide as it looks: what is on it goes along
		local function fit()
			local wide = gui.AbsoluteSize.X
			if wide > 0 then
				(scale :: UIScale).Scale = wide / WIDTH
			end
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end
	return gui
end

local function build(part: BasePart): Sign
	local big, times = part:GetAttribute("Big") == true, {}
	local guis = { side(part, big, "ArenaSign", Enum.NormalId.Front, times) }
	if not big then -- the owner of the plot behind it sees its back
		table.insert(guis, side(part, big, "ArenaSignBack", Enum.NormalId.Back, times))
	end
	return { guis = guis, big = big, times = times }
end

local function draw(sign: Sign, now: number)
	local current = ArenaUi.current()
	if sign.big then -- over the middle: in an event there is something else
		local gui = sign.guis[1]
		gui.Enabled = not (current and now >= current.startsAt)
		if not gui.Enabled then
			return
		end
	end
	for kind, labels in sign.times do
		local text = ArenaSigns.timeText(kind, now, current)
		for _, label in labels do
			if label.Text ~= text then
				label.Text = text
			end
		end
	end
end

function ArenaSigns.start()
	local function add(part: any)
		if not signs[part] then
			signs[part] = build(part)
			draw(signs[part], workspace:GetServerTimeNow())
		end
	end
	CollectionService:GetInstanceAddedSignal("ArenaSign"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("ArenaSign"):Connect(function(part)
		if signs[part] then
			for _, gui in signs[part].guis do
				gui:Destroy()
			end
			signs[part] = nil
		end
	end)
	for _, part in CollectionService:GetTagged("ArenaSign") do
		add(part)
	end
	while true do
		local now = workspace:GetServerTimeNow()
		for _, sign in signs do
			local ok, err = pcall(draw, sign, now)
			if not ok then
				warn("ArenaSigns: " .. tostring(err))
			end
		end
		task.wait(1 - now % 1 + 0.02) -- just after the clock's next second
	end
end

return ArenaSigns

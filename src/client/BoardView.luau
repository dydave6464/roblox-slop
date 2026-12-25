-- Draws the leaderboards on their screens in the station (tag LeaderBoard, built by BoardBuilder): the best
-- 50 on five pages that take turns, and the player's own place below. The server sends what they show.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boards = require(Shared:WaitForChild("Boards"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local BoardView = {}

local SEEN_FROM = 150 -- studs
local ROWS = 10 -- on a page
local PAGE_SECONDS = 8
-- in pixels of the board, which is 1000 wide and about 1170 high
local WIDTH, EDGE = 1000, 16
local TITLE_TOP, TITLE = 14, 104
local FIRST, STEP, ROW = 132, 86, 78 -- the first row, from one to the next, height of one
local DOTS, DOT = 1000, 18
local OWN_TOP, OWN = 1036, 112
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

local LOOKS = {
	coins = { color = "gold", art = "coins" },
	guardians = { color = "red", art = "skull" },
	book = { color = "sky", art = "fly" },
}
local MEDALS = { "gold", "steel", "orange" }

type Row = { plate: UiKit.Plate, place: TextLabel, picture: ImageLabel, name: TextLabel, value: TextLabel, id: number?, color: string }
type View = { screen: BasePart, gui: SurfaceGui, note: TextLabel, dots: { Frame }, rows: { Row }, own: Row, boardId: string, page: number }

local views: { [Instance]: View } = {}
local latest: any = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Yellow numbers are for blue rows only: on gold and orange they would be lost.
local function colorValue(row: Row)
	row.value.TextColor3 = rgb(if row.color == "blue" then UiTheme.light.number else UiTheme.light.text)
end

local function newRow(parent: Instance, name: string, top: number, height: number, color: string): Row
	local plate = UiKit.plate(parent, color, {
		name = name, position = UDim2.fromOffset(EDGE, top), size = UDim2.fromOffset(WIDTH - 2 * EDGE, height), corner = 16, lip = 7, gloss = name == "Own",
	})
	local face = plate.face
	local large = height > ROW
	local side = height - (if large then 30 else 18)
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.BackgroundColor3 = rgb(UiTheme.body.bottom)
	picture.BorderSizePixel = 0
	picture.AnchorPoint = Vector2.new(0, 0.5)
	picture.Position = UDim2.new(0, 128, 0.5, 0)
	picture.Size = UDim2.fromOffset(side, side)
	picture.ZIndex = 3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = picture
	picture.Parent = face
	local x = 128 + side + 18
	local label = UiKit.text(face, "", {
		name = "PlayerName", size = if large then 46 else 38, font = "body", align = LEFT, position = UDim2.fromOffset(x, 0), box = UDim2.new(1, -x - 276, 1, 0),
	})
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local row: Row = {
		plate = plate,
		picture = picture,
		name = label,
		place = UiKit.text(face, "", { name = "Place", size = 44, position = UDim2.fromOffset(6, 0), box = UDim2.new(0, 116, 1, 0) }),
		value = UiKit.text(face, "", {
			name = "Value", size = if large then 52 else 44, light = "number", align = RIGHT, position = UDim2.new(1, -18, 0, 0), anchor = Vector2.new(1, 0),
			box = UDim2.new(0, 250, 1, 0),
		}),
		color = color,
	}
	colorValue(row)
	return row
end

local function setPicture(row: Row, id: number)
	if row.id ~= id then
		row.id = id
		row.picture.Image = `rbxthumb://type=AvatarHeadShot&id={id}&w=60&h=60`
	end
end

-- Writes the page that shows into the ten rows.
local function draw(view: View)
	local data = latest and latest[view.boardId]
	local rows = if data then data.rows else {}
	local pages = math.max(math.ceil(#rows / ROWS), 1)
	view.page = math.min(view.page, pages)
	for i = 1, ROWS do
		local place = (view.page - 1) * ROWS + i
		local entry, row = rows[place], view.rows[i]
		if entry then
			local color = MEDALS[place] or "blue"
			if not row then
				row = newRow(view.note.Parent :: Instance, "Row" .. i, FIRST + (i - 1) * STEP, ROW, color)
				view.rows[i] = row
			elseif row.color ~= color then
				row.color = color
				row.plate.setColor(color)
				colorValue(row)
			end
			row.place.Text = tostring(place)
			row.name.Text = entry.name
			row.value.Text = entry.text
			setPicture(row, entry.id)
		end
		if row then
			row.plate.frame.Visible = entry ~= nil
		end
	end
	for i, dot in view.dots do
		dot.Visible = pages > 1 and i <= pages
		dot.Position = UDim2.fromOffset((i - 1) * 2 * DOT + (#view.dots - pages) * DOT, 0)
		dot.BackgroundColor3 = rgb(if i == view.page then UiTheme.light.number else UiTheme.plates.grey.lip)
	end
	view.note.Text = if data then "Nobody yet. Be the first!" else "Loading..."
	view.note.Visible = #rows == 0

	local own = view.own
	own.place.Text = if data and data.place then tostring(data.place) elseif data and data.text then Boards.fetched .. "+" else "-"
	own.value.Text = if data and data.text then data.text else "0"
end

local function build(screen: BasePart, boardId: string): View
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board_" .. boardId
	gui.Adornee = screen
	gui.Face = Enum.NormalId.Front
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the plates of UiKit are built for it
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(WIDTH, WIDTH * screen.Size.Y / screen.Size.X)
	gui.LightInfluence = 0
	gui.MaxDistance = SEEN_FROM
	gui.ClipsDescendants = true
	gui.Active = false -- nothing to press

	local page = Instance.new("Frame")
	page.Name = "Page"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundColor3 = Color3.new(1, 1, 1)
	page.BorderSizePixel = 0
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(rgb(UiTheme.plates.night.top), rgb(UiTheme.plates.night.bottom))
	shade.Rotation = 90
	shade.Parent = page

	local look = LOOKS[boardId]
	local title = UiKit.plate(page, look.color, {
		name = "Title", position = UDim2.fromOffset(EDGE, TITLE_TOP), size = UDim2.fromOffset(WIDTH - 2 * EDGE, TITLE), corner = 20, stroke = 5, lip = 10, rays = true,
	}).face
	local ground = title
	if look.art == "skull" then -- a red picture: on a white plate
		ground = UiKit.plate(title, "white", { name = "Ground", position = UDim2.fromOffset(14, 8), size = UDim2.fromOffset(78, 78), corner = 14, stroke = 3, lip = 5, gloss = false }).face
	end
	UiKit.icon(ground, look.art, {
		size = if ground == title then UDim2.fromOffset(80, 80) else UDim2.new(1, -10, 1, -8), anchor = Vector2.new(0.5, 0.5),
		position = if ground == title then UDim2.new(0, 56, 0.5, 0) else UDim2.fromScale(0.5, 0.5), shadow = ground == title, z = 4,
	})
	UiKit.text(title, Boards.list[boardId].name, { size = 58, box = UDim2.new(1, -208, 1, 0), position = UDim2.fromOffset(104, 0) })

	local note = UiKit.text(page, "", { name = "Note", size = 46, position = UDim2.fromOffset(0, FIRST), box = UDim2.new(1, 0, 0, 5 * STEP) })
	local pages = math.ceil(Boards.shown / ROWS)
	local line = Instance.new("Frame")
	line.Name = "Dots"
	line.BackgroundTransparency = 1
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.Position = UDim2.new(0.5, 0, 0, DOTS)
	line.Size = UDim2.fromOffset((2 * pages - 1) * DOT, DOT)
	line.Parent = page
	local dots = {}
	for i = 1, pages do
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.BorderSizePixel = 0
		dot.Size = UDim2.fromOffset(DOT, DOT)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		dot.Parent = line
		dots[i] = dot
	end
	local own = newRow(page, "Own", OWN_TOP, OWN, "gold")
	own.name.Text = "You"
	setPicture(own, Players.LocalPlayer.UserId)
	page.Parent = gui
	return { screen = screen, gui = gui, note = note, dots = dots, rows = {}, own = own, boardId = boardId, page = 1 }
end

local function add(screen: Instance)
	local boardId = screen:GetAttribute("Board")
	if views[screen] or not LOOKS[boardId] or not Boards.list[boardId] then
		return
	end
	local view = build(screen :: BasePart, boardId)
	views[screen] = view
	draw(view)
	view.gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	if views[screen] ~= view then
		view.gui:Destroy() -- it streamed out meanwhile
	end
end

local function remove(screen: Instance)
	local view = views[screen]
	if view then
		views[screen] = nil
		view.gui:Destroy()
	end
end

-- The next page of every board that somebody can see from here.
local function turn()
	local camera = workspace.CurrentCamera
	for _, view in views do
		local rows = latest and latest[view.boardId] and latest[view.boardId].rows or {}
		if #rows > ROWS and camera and (view.screen.Position - camera.CFrame.Position).Magnitude <= SEEN_FROM then
			view.page = view.page % math.ceil(#rows / ROWS) + 1
			draw(view)
		end
	end
end

function BoardView.start()
	CollectionService:GetInstanceAddedSignal("LeaderBoard"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("LeaderBoard"):Connect(remove)
	for _, screen in CollectionService:GetTagged("LeaderBoard") do
		task.spawn(add, screen)
	end
	task.spawn(function()
		Remotes.event("Boards").OnClientEvent:Connect(function(boards)
			latest = boards
			for _, view in views do
				draw(view)
			end
		end)
	end)
	while true do
		task.wait(PAGE_SECONDS)
		local ok, err = pcall(turn)
		if not ok then
			warn("BoardView: " .. tostring(err))
		end
	end
end

return BoardView

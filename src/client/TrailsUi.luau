-- The wing trails in "My Wings": a tile for each, with its colours. A tap wears it. Inventory opens this in place of
-- the wings and hands in the function that asks the server.
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiGrid = require(script.Parent.UiGrid)
local UiKit = require(script.Parent.UiKit)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local TrailList = require(Shared:WaitForChild("TrailList"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local TrailsUi = {}

export type Look = { ribbon: { Color3 }, sparks: { Color3 } }

local NONE = "" -- the id of the tile that takes the trail off
local CENTER = Vector2.new(0.5, 0.5)

local view: any = nil
local known: { [string]: boolean }? = nil -- owned when this session began, or seen since
local fresh: { [string]: boolean } = {} -- came since, and was not looked at yet

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local GREY: Look = { ribbon = { rgb(UiTheme.plates.steel.top), rgb(UiTheme.plates.steel.lip) }, sparks = { rgb(UiTheme.plates.steel.top) } }
local PLAIN: Look = { ribbon = { Color3.new(1, 1, 1), rgb(UiTheme.plates.sky.top) }, sparks = { Color3.new(1, 1, 1) } }

-- WingVisuals is loaded late, as in WingPicture. A trail that it cannot draw is white.
local function lookOf(id: string): Look
	local ok, look = pcall(function()
		return (require(script.Parent.WingVisuals) :: any).trailLook(id)
	end)
	return if ok and look then look else PLAIN
end

local function sequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local points = {}
	for i, color in colors do
		points[i] = ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color)
	end
	return ColorSequence.new(points)
end

-- Two ribbons that run out to the right, as from the tips of both wings, and sparks between them.
local function drawTrail(parent: Instance, look: Look, w: number, h: number)
	local thick = math.max(8, math.floor(h * 0.24))
	for i, y in { 0.3, 0.72 } do
		local ribbon = Instance.new("Frame")
		ribbon.Name = "Ribbon"
		ribbon.AnchorPoint = CENTER
		ribbon.Position = UDim2.fromScale(if i == 1 then 0.47 else 0.53, y)
		ribbon.Size = UDim2.fromOffset(math.floor(w * 0.84), thick)
		ribbon.Rotation = -7
		ribbon.BorderSizePixel = 0
		ribbon.BackgroundColor3 = Color3.new(1, 1, 1)
		ribbon.ZIndex = 2
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ribbon
		local gradient = Instance.new("UIGradient")
		gradient.Color = sequence(look.ribbon)
		gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.1), NumberSequenceKeypoint.new(1, 0.9) })
		gradient.Parent = ribbon
		ribbon.Parent = parent
	end
	for i, at in { { 0.3, 0.5 }, { 0.55, 0.46 }, { 0.8, 0.52 } } do
		local side = math.max(4, math.floor(h * (0.14 - i * 0.02)))
		local spark = Instance.new("Frame")
		spark.Name = "Spark"
		spark.AnchorPoint = CENTER
		spark.Position = UDim2.fromScale(at[1], at[2])
		spark.Size = UDim2.fromOffset(side, side)
		spark.Rotation = 45
		spark.BorderSizePixel = 0
		spark.BackgroundColor3 = look.sparks[math.min(i, #look.sparks)]
		spark.ZIndex = 3
		spark.Parent = parent
	end
end

-- One tile: the trail, its name, and below it where it comes from or that it is worn.
local function drawTile(cell: Instance, entry: any, onClick: () -> ())
	local phone, w, h = view.phone, view.w, view.h
	local none, locked = entry.id == NONE, entry.where ~= nil
	local tile = UiKit.tile(cell, { w = w, h = h, color = if locked then "grey" else "night", onClick = onClick })
	local face = UiKit.faceOf(tile) :: Frame
	local least = (UiTheme.MIN_TEXT :: any)[Ui.view().kind]
	local nameSize, line = if phone then 18 else 24, least + 2
	local note = if entry.where then entry.where elseif none then "Only the wings" elseif entry.worn then "Worn" else nil
	local foot = if locked then math.ceil(2.4 * least) + 2 elseif note then line + 4 else line // 2 -- where it comes from may take two lines
	local top = h - (if phone then 8 else 10) - foot - (nameSize + 6) -- the lip lies below the face
	local picture = Instance.new("Frame")
	picture.Name = "Trail"
	picture.BackgroundTransparency = 1
	picture.Size, picture.Position = UDim2.fromOffset(w - 12, top - 4), UDim2.fromOffset(6, 4)
	picture.Parent = face
	if none then
		UiKit.icon(picture, "fly", { size = UDim2.fromScale(0.8, 0.8), position = UDim2.fromScale(0.5, 0.5), anchor = CENTER, shadow = true })
	else
		drawTrail(picture, if locked then GREY else lookOf(entry.id), w - 12, top - 4)
		if locked then
			local side = math.min(40, top - 8)
			UiKit.icon(picture, "lock", { size = UDim2.fromOffset(side, side), position = UDim2.fromScale(0.5, 0.5), anchor = CENTER, shadow = true, z = 5 })
		end
	end
	UiKit.text(face, entry.name, { name = "TrailName", size = nameSize, fit = true, box = UDim2.new(1, -10, 0, nameSize + 6), position = UDim2.fromOffset(5, top) })
	if note then
		UiKit.text(face, note, {
			name = "TrailNote", size = least, font = "body", light = if entry.worn then "number" else "text", wrap = true, fit = true,
			box = UDim2.new(1, -10, 0, foot), position = UDim2.fromOffset(5, top + nameSize + 6),
		})
	end
end

-- The way in: a button with the colours of the worn trail, grey without one. props: name, size, position, onClick.
function TrailsUi.button(parent: Instance, props: any): TextButton
	props.color, props.text = "night", ""
	return UiKit.button(parent, props)
end

-- Call it with every change: draws only what is different.
function TrailsUi.mark(button: TextButton, profile)
	local worn, face = profile.trail or NONE, UiKit.faceOf(button) :: Frame
	if button:GetAttribute("Shows") ~= worn then
		button:SetAttribute("Shows", worn)
		local old = face:FindFirstChild("Trail")
		if old then
			old:Destroy()
		end
		local phone = Ui.view().kind == "phone"
		local w, h = button.Size.X.Offset - 8, button.Size.Y.Offset - (if phone then 14 else 38)
		local picture = Instance.new("Frame")
		picture.Name = "Trail"
		picture.BackgroundTransparency = 1
		picture.Size, picture.Position = UDim2.fromOffset(w, h), UDim2.fromOffset(4, 4)
		picture.Parent = face
		drawTrail(picture, if worn == NONE then GREY else lookOf(worn), w, h)
		if not phone then
			UiKit.text(picture, "Trail", { size = 18, fit = true, box = UDim2.new(1, 0, 0, 24), position = UDim2.new(0, 0, 1, -1) })
		end
	end
	if next(fresh) and not button:FindFirstChild("Badge") then
		UiKit.badge(button, "!", { side = 26, position = UDim2.new(1, -18, 0, -8) })
	end
end

local function setDots()
	Ui.setDot("wings", "trails", next(fresh) ~= nil)
end

--[[ TrailsUi.open(body, head, props): fills both. w, h: the room of the body; phone;
wear(id, or false for none) asks the server; back() shows the wings again. ]]
function TrailsUi.open(body: Frame, head: Frame, props: { w: number, h: number, phone: boolean, wear: (any) -> (), back: () -> () })
	local phone = props.phone
	local gap = if phone then 10 else 18
	local room = props.w - 24 - (if phone then 8 else 12) -- UiGrid keeps 12 free on both sides, and the scroll bar
	local cols = math.max((room + gap) // ((if phone then 132 else 170) + gap), 1)
	local w, h = (room - (cols - 1) * gap) // cols, if phone then 104 elseif props.h >= 500 then 190 else 158
	view = {
		phone = phone, w = w, h = h, head = head, wear = props.wear,
		grid = UiGrid.new(body, {
			tile = Vector2.new(w, h), step = Vector2.new(w + gap, h + gap),
			size = UDim2.fromOffset(props.w, props.h - 4), position = UDim2.fromOffset(0, 2),
		}),
	}
	local wide = if phone then 104 else 190
	UiKit.button(head, {
		name = "ToWings", text = if phone then "Back" else "Back to wings", color = "blue", size = UDim2.fromOffset(wide, 48), textSize = if phone then 18 else 20, corner = 11,
		position = UDim2.new(1, -(if phone then 72 else 96) - wide, 0, if phone then -3 else 3), onClick = props.back,
	})
end

function TrailsUi.close()
	view = nil
end

function TrailsUi.render(profile)
	if not view then
		return
	end
	table.clear(fresh)
	setDots()
	local entries = TrailList.of(profile)
	local items, owned = {}, 0
	local function add(entry)
		local id = entry.id
		table.insert(items, {
			id = id,
			key = table.concat({ entry.name, entry.where or "", tostring(entry.owned), tostring(entry.worn) }, "|"),
			draw = function(cell)
				drawTile(cell, entry, function()
					if entry.where then
						Ui.notify(`{entry.name} trail: {entry.where}`, "info")
					else -- also the worn one: another may be on its way to the server
						view.wear(if id == NONE then false else id)
					end
				end)
			end,
			mark = function(cell)
				cell.ZIndex = if entry.worn then 2 else 1 -- its ring lies over the tiles beside it
				UiKit.setTile(cell:FindFirstChild("Tile"), { selected = entry.worn, tick = entry.worn })
			end,
		})
	end
	add({ id = NONE, name = "None", owned = true, worn = profile.trail == nil })
	for _, entry in entries do
		owned += if entry.owned then 1 else 0
		add(entry)
	end
	view.grid.set(items)
	local text = owned .. "/" .. #entries
	if view.count ~= text then
		view.count = text
		if view.counter then
			view.counter:Destroy()
		end
		local phone = view.phone
		view.counter = UiKit.tag(view.head, text, "night", { size = if phone then 18 else 26, height = if phone then 38 else 48, anchor = Vector2.new(1, 0), position = UDim2.new(1, 0, 0, if phone then 2 else 3) })
		view.counter.Name = "Count"
	end
end

-- changed() runs when there is a new trail. Not called start: that one Main calls for every module, without anything.
function TrailsUi.watch(changed: () -> ())
	State.onChange(function(profile)
		if not known then -- what he has when he joins is not new
			known = table.clone(profile.trails)
			return
		end
		local any = false
		for id in profile.trails do
			if not known[id] then
				known[id], fresh[id], any = true, true, true
			end
		end
		if any then
			setDots()
			changed()
		end
	end)
end

return TrailsUi

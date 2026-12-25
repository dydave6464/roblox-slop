-- The windows: a blue frame with a light body, a gold title plate and a red X over its edge, tabs, and the world
-- behind it darker. One is open at a time. Reached through Ui.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiLayout = require(Shared:WaitForChild("UiLayout"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local Sounds = require(script.Parent.Sounds)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)

local UiWindow = {}

export type Page = { id: string, title: string, art: string, order: number, show: (Frame) -> (), hide: () -> () }
export type Window = {
	gui: ScreenGui, frame: Frame, body: Frame, head: Frame,
	open: () -> (), close: () -> (), isOpen: () -> boolean,
	onOpen: (() -> ()) -> (), onClose: (() -> ()) -> (),
	setTitle: (string) -> (), setPage: (id: string) -> (),
}

local ORDER = 20
local LEFT = Enum.TextXAlignment.Left

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

---------------------------------------------------------------- one at a time
type Entry = { isOpen: () -> boolean, close: (quiet: boolean?) -> () } -- close(true) makes no sound
local entries: { [string]: Entry } = {}
local windows: { [string]: Window } = {}

-- Closes all the others without a sound: `name` takes their place.
local function takeOver(name: string)
	for other, entry in entries do
		if other ~= name and entry.isOpen() then
			entry.close(true)
		end
	end
end

function UiWindow.closeAll()
	for _, entry in entries do
		if entry.isOpen() then
			entry.close()
		end
	end
end

local listeners: { () -> () } = {}

-- Calls f whenever a window opened, closed or got another size.
function UiWindow.onChange(f: () -> ())
	table.insert(listeners, f)
end

local function tell()
	for _, f in listeners do
		f()
	end
end

function UiWindow.anyOpen(): boolean
	for _, entry in entries do
		if entry.isOpen() then
			return true
		end
	end
	return false
end

-- The name of the open window and its box in design pixels, without what hangs over its edge; nil without one.
function UiWindow.shown(): (string?, UiLayout.Box?)
	for name, window in windows do
		if window.isOpen() then
			local at, size = window.frame.Position, window.frame.Size
			local w, h = size.X.Offset, size.Y.Offset
			return name, { x = at.X.Offset - w / 2, y = at.Y.Offset - h / 2, w = w, h = h }
		end
	end
	return nil, nil
end

---------------------------------------------------------------- the dark behind
local dim: Frame? = nil

local function showDim()
	local _, gui = UiScreen.layer("WindowDim", ORDER - 1, { whole = true })
	if not dim or not dim.Parent then
		local frame = Instance.new("Frame")
		frame.Name = "Dim"
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = Color3.new()
		frame.Size = UDim2.fromScale(1, 1)
		frame.Parent = gui
		dim = frame
	end
	local any = UiWindow.anyOpen()
	local frame = dim :: Frame
	if gui.Enabled == any and frame:GetAttribute("Set") then
		return
	end
	frame:SetAttribute("Set", true)
	gui.Enabled = any
	frame.BackgroundTransparency = 1 - UiTheme.dim
	if any and not UiScreen.reduced() then
		frame.BackgroundTransparency = 1
		TweenService:Create(frame, TweenInfo.new(0.15), { BackgroundTransparency = 1 - UiTheme.dim }):Play()
	end
end

---------------------------------------------------------------- windows
local pages: { [string]: { Page } } = {} -- by window, in their order
local changed: { [string]: () -> () } = {} -- by window: its pages are others now

--[[ UiWindow.window(name, props) -> Window
props: title; art (a picture on the title plate); w, h (body and frame together; as large as there is room without);
phone { w, h } (its size on a phone; without it w and h, as far as there is room);
tabs (true: leave room for tabs also while there is only one page);
head (what its pages put into the title row of a phone is so wide: tabs that would lie under it lose their words).
A window with pages (UiWindow.addPage) shows them in its body; one without: the caller fills `body` itself, on
onOpen, and again on Ui.onLayout when it depends on the kind of screen. The same name answers the same window. ]]
function UiWindow.window(name: string, props: { title: string, art: string?, w: number?, h: number?, phone: { w: number?, h: number? }?, tabs: boolean?, head: number? }): Window
	if windows[name] then
		return windows[name]
	end
	local root, gui = UiScreen.layer("Window_" .. name, ORDER)
	gui.Enabled = false

	local frame = Instance.new("Frame")
	frame.Name = "Window"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Active = true -- taps on empty parts must not reach the buttons underneath
	frame.Parent = root
	UiKit.plate(frame, "blue", { name = "Back", corner = 22, stroke = 5, lip = 10, rays = true, gloss = false })
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BorderSizePixel = 0
	body.BackgroundColor3 = Color3.new(1, 1, 1)
	body.ZIndex = 2
	local radius = Instance.new("UICorner")
	radius.CornerRadius = UDim.new(0, 14)
	radius.Parent = body
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(UiTheme.outline)
	edge.Thickness = 4
	edge.Parent = body
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(rgb(UiTheme.body.top), rgb(UiTheme.body.bottom))
	shade.Rotation = 90
	shade.Parent = body
	for _, part in { radius, edge, shade } :: { Instance } do
		part:SetAttribute("UiSkin", true) -- UiKit.clear keeps them
	end
	body.Parent = frame
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.BackgroundTransparency = 1
	head.ZIndex = 4
	head.Parent = frame
	local rail = Instance.new("Frame") -- the tabs
	rail.Name = "Tabs"
	rail.BackgroundTransparency = 1
	rail.Size = UDim2.fromScale(1, 1)
	rail.Parent = frame
	local top = Instance.new("Frame") -- title plate and X
	top.Name = "Top"
	top.BackgroundTransparency = 1
	top.Size = UDim2.fromScale(1, 1)
	top.ZIndex = 3
	top.Parent = frame

	local title = props.title
	local opened = false
	local current: string? = nil
	local shown: Page? = nil
	local openCalls: { () -> () }, closeCalls: { () -> () } = {}, {}
	local window = {} :: Window
	local place: () -> ()

	local function list(): { Page }
		return pages[name] or {}
	end

	local function hidePage()
		local page = shown
		if page then
			shown = nil
			local ok, message = pcall(page.hide)
			if not ok then
				warn(`Ui.window {name}: {message}`)
			end
			UiKit.clear(body)
		end
	end

	local function showPage()
		hidePage()
		local own = list()
		local page = own[1]
		for _, one in own do
			if one.id == current then
				page = one
			end
		end
		if page then
			current, shown = page.id, page
			local ok, message = pcall(page.show, body)
			if not ok then
				warn(`Ui.window {name}: {message}`)
			end
		end
	end

	local function drawTop(phone: boolean)
		UiKit.clear(top)
		local size, high = if phone then 24 else 46, if phone then 42 else 74
		local side = if props.art then (if phone then 40 else 84) else 14
		local tabs = #list() > 1
		if not (phone and tabs) then -- on a phone the tabs say it
			local most = if phone then 300 else 520
			local wide = math.min(math.ceil(UiScreen.textBounds(title, "display", size).X) + side + (if phone then 24 else 44), most)
			local plate = UiKit.plate(top, "gold", {
				name = "Title", size = UDim2.fromOffset(wide, high), position = if phone then UDim2.fromOffset(6, 4) else UDim2.fromOffset(-16, -36),
				corner = if phone then 11 else 16, stroke = if phone then 3 else 5, lip = if phone then 5 else 9,
			})
			if props.art then
				UiKit.icon(plate.face, props.art, {
					size = UDim2.fromOffset(side, side), position = UDim2.new(0, if phone then 2 else -6, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true,
				})
			end
			UiKit.text(plate.face, title, {
				name = "TitleText", size = size, fit = true, align = LEFT,
				box = UDim2.new(1, -side - (if phone then 12 else 20), 1, 0), position = UDim2.fromOffset(side + (if phone then 6 else 10), 0),
			})
		end
		local x = if phone then 48 else 74
		local close = UiKit.button(top, {
			name = "Close", text = "X", color = "red", size = UDim2.fromOffset(x, x), textSize = if phone then 30 else 48, quiet = true,
			position = if phone then UDim2.new(1, -x, 0, 0) else UDim2.new(1, -50, 0, -30),
			corner = if phone then 12 else 16, onClick = function()
				window.close()
			end,
		})
		close.ZIndex = 5
		close.Modal = true -- frees the mouse, which first person holds in the middle
	end

	local function drawTabs(phone: boolean)
		UiKit.clear(rail)
		rail.ZIndex = if phone then 4 else 0 -- on a desktop the window lies over their right end
		local own = list()
		if #own < 2 then
			return
		end
		local x, total = 6, 6
		for _, page in own do
			total += math.ceil(UiScreen.textBounds(page.title, "display", 18).X) + 68
		end
		-- no room beside what the pages put into the title row: only the open one keeps its word
		local short = phone and props.head ~= nil and total > frame.Size.X.Offset - 56 - props.head
		for i, page in own do
			local on = page.id == current
			local function pick()
				window.setPage(page.id)
			end
			if phone then
				local bare = short and not on
				local wide = if bare then 52 else math.ceil(UiScreen.textBounds(page.title, "display", 18).X) + 60
				UiKit.button(rail, {
					name = "Tab_" .. page.id, text = if bare then "" else page.title, art = page.art, color = if on then "gold" else "blue", textSize = 18,
					size = UDim2.fromOffset(wide, 48), position = UDim2.fromOffset(x, 0), corner = 11, onClick = pick,
				})
				x += wide + 8
			else
				UiKit.button(rail, {
					name = "Tab_" .. page.id, text = page.title, art = page.art, stack = true, color = if on then "gold" else "blue", textSize = 24,
					size = UDim2.fromOffset(if on then 120 else 108, 112), position = UDim2.fromOffset(if on then -104 else -92, 78 + (i - 1) * 126),
					corner = 16, lip = 8, covered = 20, onClick = pick,
				})
			end
		end
	end

	function place()
		local view = UiScreen.view()
		local phone = view.kind == "phone"
		local size = if phone and props.phone then props.phone else { w = props.w, h = props.h }
		local at = UiLayout.window(view, size.w, size.h, props.tabs or #list() > 1)
		frame.Position = UDim2.fromOffset(at.x + at.w / 2, at.y + at.h / 2)
		frame.Size = UDim2.fromOffset(at.w, at.h)
		body.Position = if phone then UDim2.fromOffset(8, 52) else UDim2.fromOffset(16, 50)
		body.Size = if phone then UDim2.new(1, -16, 1, -60) else UDim2.new(1, -32, 1, -76)
		head.AnchorPoint = Vector2.new(1, 0)
		head.Position = if phone then UDim2.new(1, -56, 0, 4) else UDim2.new(1, -64, 0, -26)
		head.Size = if phone then UDim2.fromOffset(300, 42) else UDim2.fromOffset(420, 54)
		drawTop(phone)
	end

	local function redraw()
		if opened then
			hidePage()
			place()
			showPage()
			drawTabs(UiScreen.view().kind == "phone")
			tell()
		end
	end

	local function run(calls: { () -> () })
		for _, f in table.clone(calls) do
			task.spawn(f)
		end
	end

	local function close(quiet: boolean?)
		if not opened then
			return
		end
		if quiet ~= true then
			Sounds.play("ui_close")
		end
		opened = false
		gui.Enabled = false
		local x = top:FindFirstChild("Close") :: TextButton?
		if x then
			x.Modal = false
		end
		hidePage()
		showDim()
		tell()
		run(closeCalls)
	end

	window.gui, window.frame, window.body, window.head = gui, frame, body, head
	window.close = close
	function window.open()
		if opened then
			return
		end
		takeOver(name)
		Sounds.play("ui_open")
		opened = true
		gui.Enabled = true
		redraw()
		showDim()
		UiKit.pop(frame, 0.85, 0.22)
		run(openCalls)
	end
	function window.isOpen()
		return opened
	end
	function window.onOpen(f)
		table.insert(openCalls, f)
	end
	function window.onClose(f)
		table.insert(closeCalls, f)
	end
	function window.setTitle(text)
		if text ~= title then
			title = text
			if opened then
				drawTop(UiScreen.view().kind == "phone")
			end
		end
	end
	function window.setPage(id)
		if id == current and shown then
			return
		end
		current = id
		if opened then
			showPage()
			drawTabs(UiScreen.view().kind == "phone")
		end
	end
	windows[name] = window
	changed[name] = redraw
	entries[name] = { isOpen = window.isOpen, close = close }
	local drawn = UiScreen.view()
	UiScreen.onLayout(function() -- not when only the state has changed: that would lose the place in a list
		if drawn ~= UiScreen.view() then
			drawn = UiScreen.view()
			redraw()
		end
	end)
	return window
end

-- Adds a tab to a window, made already or not. show(body) fills the empty body, also again after a change of the
-- screen; hide() ends what the page has running (its parts are destroyed for it). One page alone has no tab.
function UiWindow.addPage(window: string, page: Page)
	local list = pages[window] or {}
	pages[window] = list
	for i, one in list do
		if one.id == page.id then
			table.remove(list, i)
			break
		end
	end
	table.insert(list, page)
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	if changed[window] then
		changed[window]()
	end
end

return UiWindow

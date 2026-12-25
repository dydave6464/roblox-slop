-- The buttons over the world: the menu, Fly and what belongs to it, map, sound, the event button. Reached through
-- Ui (Ui.hudButton, Ui.hideHud, Ui.setDot, Ui.setEvent, Ui.pointAt). Must not require Ui, which requires it.
--
-- A module makes a button once and keeps it. It may set Text, Visible and these attributes:
--   Art (a picture of Assets.art), On (cyan ring), Off (grey, not to be pressed), Crossed (a red bar over the picture)
-- Where the button stands is decided here, from UiLayout and LOOKS, never by which one was made first: the modules all
-- start at once. One without a place now waits in the frame "Away".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local HudButtons = {}

-- text: in the place of the time left
-- stays: it takes no turns, the others wait until it is gone
export type Event = { art: string, color: string, endsAt: number, onClick: () -> (), text: string?, stays: boolean? }
-- place: a box of UiLayout; none: in the menu. stays: never behind "More"
type Look = { color: string, art: string?, place: string?, order: number?, stays: boolean?, quiet: boolean?, key: string?, turn: number? }
type Handle = {
	id: string, gui: TextButton, look: Look, face: Frame, order: number, onClick: () -> (),
	size: Vector2?, drawn: string?, label: TextLabel?, badge: Frame?,
}

local SHEET = Vector2.new(100, 84) -- a button behind "More"
local GAP = 12
local TURN_SECONDS = 4 -- two events take turns

local LOOKS: { [string]: Look } = {
	fly = { color = "orange", art = "fly", place = "main", key = "F" },
	cruise = { color = "sky", art = "boost", place = "cruise", key = "C" },
	flyUp = { color = "sky", art = "land", turn = 180, place = "up", quiet = true },
	flyDown = { color = "sky", art = "land", place = "down", quiet = true },
	map = { color = "sky", art = "map", place = "map" },
	sound = { color = "sky", art = "sound", place = "sound" },
	event = { color = "gold", place = "event" },
	leave = { color = "orange", art = "arrow", turn = 180, place = "leave" }, -- in a fight in the Star Arena
	more = { color = "green", order = math.huge },
	inventory = { color = "blue", order = 1, stays = true },
	plot = { color = "green", art = "plot", order = 2 },
	store = { color = "gold", art = "store", order = 3, stays = true },
	meditate = { color = "purple", art = "meditate", order = 4, stays = true },
	rewards = { color = "sky", art = "gift", order = 5 },
	crew = { color = "magenta", art = "heart", order = 6 },
}
local SAME: { [string]: string } = { wings = "inventory" } -- another name of the same button

local handles: { [string]: Handle } = {}
local list: { Handle } = {}
local OTHERS = 100 -- the order of a button that is not in LOOKS: behind those, by its id
local hidden: { [string]: boolean } = {} -- ids, by hideHud
local dots: { [string]: { [string]: boolean } } = {}
local root: Frame? = nil
local away: Frame = nil :: any
local sheet: { root: Frame, plate: UiKit.Plate, shut: TextButton }? = nil
local behindMore: { Handle } = {}
local wingKey = ""
local pointed: { id: string, keep: boolean }? = nil -- the button that the goal line speaks of
local glow: { frame: Frame, on: Handle }? = nil

---------------------------------------------------------------- how a button looks
-- high: from the upper edge to the word. On a phone that is so little that they are thinner.
local function threeBars(face: Frame, high: number, wide: number)
	local step = math.min(13, high // 3)
	local bar = math.min(8, step - 3)
	for i = -1, 1 do
		UiKit.plate(face, "white", {
			size = UDim2.fromOffset(wide, bar), position = UDim2.new(0.5, 0, 0, high / 2 + (if step < 13 then 1 else 3) + i * step), anchor = Vector2.new(0.5, 0.5),
			corner = bar // 2, stroke = 2, lip = 2, gloss = false,
		})
	end
end

local function wornWing(): any
	local profile = State.get()
	for _, wing in if profile then profile.wings else {} do
		if wing.id == profile.equippedWing then
			return wing
		end
	end
	return nil
end

-- Fly: the wing hangs over the upper edge, beside it an arrow, below it the word.
local function drawBig(handle: Handle, size: Vector2, phone: boolean)
	local face, flying = handle.face, handle.gui.Text ~= "Fly"
	local unit = size.X / 170
	local over = if phone then 8 else 26
	UiKit.icon(face, "fly", {
		size = UDim2.fromOffset(118 * unit, 100 * unit), position = UDim2.fromOffset(8 * unit, -over), shadow = true,
	})
	UiKit.icon(face, "land", {
		size = UDim2.fromOffset(42 * unit, 62 * unit), position = UDim2.fromOffset(120 * unit, 4 * unit), turn = if flying then 0 else 180,
	})
	local textSize = if phone then 36 else 50
	local line = math.ceil(textSize * 1.2)
	handle.label = UiKit.text(face, handle.gui.Text, {
		size = textSize, fit = true, box = UDim2.new(1, -8, 0, line), position = UDim2.new(0, 4, 1, -line), z = 4,
	})
end

-- The others: picture above, word below.
local function drawSmall(handle: Handle, size: Vector2, phone: boolean)
	local face, gui = handle.face, handle.gui
	local textSize = if phone then (if size.X >= 70 then 18 else 16) else (if size.X >= 100 then 24 else 22)
	local line = math.ceil(textSize * 1.25)
	local high = size.Y - (face.Parent :: Frame):GetAttribute("Lip") :: number
	local side = high - line + 4 -- the picture reaches a little over the upper edge
	local art = gui:GetAttribute("Art") or (if handle.id == "fly" and gui.Text ~= "Fly" then "land" else handle.look.art)
	local wing = if handle.id == "inventory" then wornWing() else nil
	if handle.id == "more" then
		threeBars(face, high - line, size.X * 0.5)
	elseif wing then
		local holder = Instance.new("Frame")
		holder.Name = "Wing"
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0)
		holder.Position = UDim2.new(0.5, 0, 0, -4)
		holder.Size = UDim2.fromOffset(size.X + 10, side)
		holder.ZIndex = 2
		holder.Parent = face
		WingPicture.wing(holder, wing)
	else
		UiKit.icon(face, art or "fly", {
			size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, 0, 0, -3), anchor = Vector2.new(0.5, 0), shadow = true, turn = handle.look.turn,
		})
	end
	if gui:GetAttribute("Crossed") then
		local bar = UiKit.plate(face, "red", {
			name = "Crossed", size = UDim2.fromOffset(side, 10), position = UDim2.new(0.5, 0, 0, side / 2 - 3), anchor = Vector2.new(0.5, 0.5),
			corner = 5, stroke = 3, lip = 3, gloss = false,
		})
		bar.frame.Rotation = -45
		bar.frame.ZIndex = 3
	end
	handle.label = UiKit.text(face, gui.Text, {
		size = textSize, fit = true, box = UDim2.new(1, -4, 0, line), position = UDim2.new(0, 2, 1, -line - 1), z = 4,
	})
end

local function draw(handle: Handle)
	local size = handle.size
	if not size then
		return
	end
	local kind = UiScreen.view().kind
	local phone = kind == "phone"
	handle.face:ClearAllChildren()
	if handle.id == "fly" and size.Y >= 90 then
		drawBig(handle, size, phone)
	else
		drawSmall(handle, size, phone)
	end
	local key = handle.gui:FindFirstChild("Key")
	if key then
		key:Destroy()
	end
	if handle.look.key and kind == "mouse" then
		UiKit.key(handle.gui, handle.look.key, { side = 38, position = UDim2.fromOffset(-16, -18) })
	end
end

local function hasDot(id: string): boolean
	return dots[id] ~= nil and next(dots[id]) ~= nil
end

local function drawDot(handle: Handle)
	local on = hasDot(handle.id)
	if handle.id == "more" then
		for _, one in behindMore do
			on = on or hasDot(one.id)
		end
	end
	if handle.badge then
		handle.badge:Destroy()
		handle.badge = nil
	end
	if on then
		local side = if UiScreen.view().kind == "phone" then 28 else 34
		handle.badge = UiKit.badge(handle.gui, "!", { side = side, position = UDim2.new(1, -side + 6, 0, -6) })
	end
end

-- A gold ring round the button that is spoken of, or round "More" while that one is in there.
local function drawGlow()
	local handle = if pointed then handles[pointed.id] else nil
	local on = if handle and table.find(behindMore, handle) and not (sheet and sheet.root.Visible) then handles.more else handle
	if (glow and glow.on) == on then
		return
	end
	if glow then
		glow.frame:Destroy()
		glow = nil
	end
	if not on then
		return
	end
	local ring = UiKit.ring(on.gui, 16)
	ring.Name = "Glow"
	local gold = UiTheme.plates.gold.top
	ring.BackgroundColor3 = Color3.fromRGB(gold[1], gold[2], gold[3])
	glow = { frame = ring, on = on }
	local time = 0
	UiKit.animate(ring, function(dt)
		time += dt
		ring.BackgroundTransparency = 0.7 * math.sin(time * 4) ^ 2
	end, false, function()
		ring.BackgroundTransparency = 0
	end)
end

---------------------------------------------------------------- where the buttons stand
local arrange: () -> ()
local arranging, again = false, false

local function closeSheet()
	if sheet then
		sheet.root.Visible = false
		sheet.shut.Modal = false
	end
	drawGlow()
	UiScreen.setState({ more = false })
end

-- The sheet of "More": below its button on a phone, else to the right of it.
local function sheetFrame(): Frame
	if not sheet then
		local layer = UiScreen.layer("HudMore", 15)
		local root = Instance.new("Frame")
		root.Name = "Sheet"
		root.BackgroundTransparency = 1
		root.Size = UDim2.fromScale(1, 1)
		root.Visible = false
		root.Parent = layer
		local shut = Instance.new("TextButton") -- a tap beside the sheet closes it
		shut.Name = "Shut"
		shut.BackgroundTransparency = 1
		shut.Text = ""
		shut.AutoButtonColor = false
		shut.Size = UDim2.fromScale(1, 1)
		shut.Activated:Connect(closeSheet)
		shut.Parent = root
		local plate = UiKit.plate(root, "white", { name = "Plate", corner = 18, stroke = 5, lip = 8, gloss = false })
		plate.frame.Active = true
		plate.frame.ZIndex = 2
		sheet = { root = root, plate = plate, shut = shut }
	end
	return (sheet :: any).plate.face
end

local function toggleSheet()
	local shows = sheet ~= nil and sheet.root.Visible
	closeSheet()
	if sheet and not shows then
		sheet.root.Visible = true
		sheet.shut.Modal = true -- frees the mouse, as the X of a window does
		drawGlow()
		UiScreen.setState({ more = true }) -- the goal line makes room (GoalLine)
		UiKit.pop(sheet.plate.frame, 0.85, 0.18)
	end
end

local function put(handle: Handle, parent: Instance, x: number, y: number, w: number, h: number)
	local gui = handle.gui
	gui.Position = UDim2.fromOffset(x, y)
	gui.Size = UDim2.fromOffset(w, h)
	if gui.Parent ~= parent then
		gui.Parent = parent
	end
	local key = `{w} {h} {UiScreen.view().kind}`
	if handle.drawn ~= key then
		handle.drawn = key
		handle.size = Vector2.new(w, h)
		draw(handle)
	end
end

local function newHandle(id: string, name: string, text: string, onClick: () -> (), look: Look): Handle
	if not root then
		local layer = UiScreen.layer("HudButtons", 5)
		root = layer
		away = Instance.new("Frame")
		away.Name = "Away"
		away.Visible = false
		away.Parent = layer.Parent
		UiScreen.onLayout(function()
			arrange()
		end)
		State.onChange(function()
			local wing = wornWing()
			local key = if wing then `{wing.wingType}|{wing.mutation}|{wing.stars}` else ""
			if key ~= wingKey then
				wingKey = key
				if handles.inventory then
					draw(handles.inventory)
				end
			end
		end)
	end
	local gui = UiKit.button(away, {
		name = name, text = text, color = look.color, size = UDim2.fromOffset(108, 100), corner = 16, quiet = look.quiet, rays = true,
		stroke = 4, lip = if id == "fly" then 10 elseif UiScreen.view().kind == "phone" then 6 else 8,
		onClick = function()
			closeSheet()
			onClick()
		end,
	})
	-- The pictures here hang over the edge, which UiKit's own content does not do: ours takes its place.
	local plateFace = gui:FindFirstChild("Plate"):FindFirstChild("Face") :: Frame
	(plateFace:FindFirstChild("Content") :: Frame).Visible = false
	local face = Instance.new("Frame")
	face.Name = "Look"
	face.BackgroundTransparency = 1
	face.Size = UDim2.fromScale(1, 1)
	face.ZIndex = 3
	face.Parent = plateFace
	local handle: Handle = { id = id, gui = gui, look = look, face = face, order = look.order or OTHERS, onClick = onClick }
	handles[id] = handle
	table.insert(list, handle)

	gui:GetPropertyChangedSignal("Text"):Connect(function()
		if id == "fly" then
			draw(handle) -- its arrow turns
		elseif handle.label then
			handle.label.Text = gui.Text
		end
	end)
	for _, attribute in { "Art", "Crossed" } do
		gui:GetAttributeChangedSignal(attribute):Connect(function()
			draw(handle)
		end)
	end
	gui:GetAttributeChangedSignal("On"):Connect(function()
		UiKit.setButton(gui, { selected = gui:GetAttribute("On") == true })
	end)
	gui:GetAttributeChangedSignal("Off"):Connect(function()
		UiKit.setButton(gui, { enabled = gui:GetAttribute("Off") ~= true })
	end)
	if hidden[id] then
		gui.Visible = false
	end
	gui:GetPropertyChangedSignal("Visible"):Connect(function()
		arrange()
	end)
	gui.Destroying:Connect(function()
		if handles[id] == handle then
			handles[id] = nil
			table.remove(list, table.find(list, handle))
			arrange()
		end
	end)
	return handle
end

local function arrangeOnce()
	local kind = UiScreen.view().kind
	local phone = kind == "phone"
	local menu: { Handle } = {}
	local places: { [Handle]: string } = {}
	for _, handle in list do
		local id = handle.id
		if handle.look.place then
			places[handle] = handle.look.place :: string
		elseif id == "meditate" and phone then
			places[handle] = "upper"
		elseif id ~= "more" and handle.gui.Visible then
			table.insert(menu, handle)
		end
	end
	table.sort(menu, function(a, b)
		return if a.order == b.order then a.id < b.id else a.order < b.order
	end)

	-- more than there is room for: the last place opens a sheet with the rest
	local room = if phone then 3 elseif kind == "tablet" then 4 else 6
	table.clear(behindMore)
	if #menu > room then
		local free = room - 1
		local staying = {}
		for _, handle in menu do
			if handle.look.stays or (pointed and pointed.keep and pointed.id == handle.id) then
				table.insert(staying, handle)
			end
		end
		while #staying > free do -- the one that is needed now takes the place of another
			local last = #staying
			table.remove(staying, if pointed and staying[last].id == pointed.id then last - 1 else last)
		end
		free -= #staying
		local outside = {}
		for _, handle in menu do
			if table.find(staying, handle) then
				table.insert(outside, handle)
			elseif free > 0 then
				free -= 1
				table.insert(outside, handle)
			else
				table.insert(behindMore, handle)
			end
		end
		table.insert(outside, handles.more or newHandle("more", "Hud_more", "More", toggleSheet, LOOKS.more))
		menu = outside
	else
		closeSheet()
	end
	UiScreen.setState({ menu = math.max(#menu, 1) })
	for i, handle in menu do
		places[handle] = "menu" .. i
	end

	for _, handle in list do
		local at = UiScreen.box(places[handle] or "")
		if at then
			put(handle, root :: Frame, at.x, at.y, at.w, at.h)
		elseif not table.find(behindMore, handle) and handle.gui.Parent ~= away and (handle.gui.Visible or handle.id == "more") then
			handle.gui.Parent = away
		end
	end
	local more = UiScreen.box("menu" .. #menu)
	if #behindMore > 0 and more then
		local face = sheetFrame()
		local across = math.min(#behindMore, 3)
		local w = across * (SHEET.X + GAP) + GAP
		local h = math.ceil(#behindMore / 3) * (SHEET.Y + GAP) + GAP + 8
		local frame = (sheet :: any).plate.frame
		frame.Size = UDim2.fromOffset(w, h)
		frame.Position = if phone
			then UDim2.fromOffset(math.max(more.x + more.w - w, 14), more.y + more.h + 10)
			else UDim2.fromOffset(more.x + more.w + 14, math.min(more.y, UiScreen.view().h - h - 8))
		for i, handle in behindMore do
			put(handle, face, GAP + (i - 1) % 3 * (SHEET.X + GAP), GAP + (i - 1) // 3 * (SHEET.Y + GAP), SHEET.X, SHEET.Y)
		end
	elseif not more then
		closeSheet() -- a fight has begun
	end
	if handles.more then
		drawDot(handles.more)
	end
	drawGlow()
end

-- Setting the state of the screen, a hidden or a new button all ask for this again: the last one counts.
function arrange()
	if not root then
		return
	end
	if arranging then
		again = true
		return
	end
	arranging = true
	local rounds = 0
	repeat
		again = false
		rounds += 1
		arrangeOnce()
	until not again or rounds > 5
	arranging = false
end

---------------------------------------------------------------- for the others
-- Whether the sheet of "More" is open.
function HudButtons.isMoreOpen(): boolean
	return sheet ~= nil and sheet.root.Visible
end

-- art: a picture of Assets.art or Assets.icons for a button that is not known here. A new one goes into the menu.
function HudButtons.hudButton(id: string, text: string, onClick: () -> (), art: string?, color: string?): TextButton
	id = SAME[id] or id
	if handles[id] then
		return handles[id].gui
	end
	local handle = newHandle(id, "Hud_" .. id, text, onClick, LOOKS[id] or { color = color or "sky", art = art or "star" })
	arrange()
	drawDot(handle)
	return handle.gui
end

-- As if the player had pressed that button, for another way to the same window.
function HudButtons.press(id: string)
	local handle = handles[SAME[id] or id]
	if handle then
		handle.onClick()
	end
end

-- Hides these buttons, also those made later, and shows those of the call before again. Not for a button that its
-- own module shows and hides.
function HudButtons.hideHud(ids: { string })
	local hide = {}
	for _, id in ids do
		hide[SAME[id] or id] = true
	end
	local before = hidden
	hidden = hide
	local was = arranging
	arranging = true -- once for all of them
	for id, handle in handles do
		if hide[id] then
			handle.gui.Visible = false
		elseif before[id] then
			handle.gui.Visible = true
		end
	end
	arranging = was
	arrange()
end

-- The red "!" on a button while any source is on.
function HudButtons.setDot(button: string, source: string, on: boolean)
	button = SAME[button] or button
	dots[button] = dots[button] or {}
	dots[button][source] = if on then true else nil
	for _, id in { button, "more" } do
		if handles[id] then
			drawDot(handles[id])
		end
	end
end

-- The button that the player is told to press glows; nil: none. keep: it stands outside of "More" meanwhile. Without
-- that "More" glows, and the button once the sheet is open.
function HudButtons.pointAt(id: string?, keep: boolean?)
	id = if id then SAME[id] or id else nil
	if (pointed and pointed.id) == id and (pointed == nil or pointed.keep == (keep == true)) then
		return
	end
	pointed = if id then { id = id, keep = keep == true } else nil
	arrange()
	drawGlow()
end

---------------------------------------------------------------- the event button
local events: { { id: string, event: Event } } = {}
local shownEvent: Event? = nil
local eventsRun = false

local function pressEvent()
	if shownEvent then
		shownEvent.onClick()
	end
end

-- Shows the event whose turn it is; answers whether there is one.
local function stepEvents(): boolean
	local now = workspace:GetServerTimeNow()
	for i = #events, 1, -1 do
		if events[i].event.endsAt <= now then
			table.remove(events, i)
		end
	end
	local gui = if #events > 0 then HudButtons.hudButton("event", "", pressEvent) else nil
	if not gui then
		shownEvent = nil
		if handles.event then
			handles.event.gui.Visible = false
		end
		return false
	end
	local event = events[math.floor(os.clock() / TURN_SECONDS) % #events + 1].event
	for _, one in events do
		event = if one.event.stays then one.event else event
	end
	if event ~= shownEvent then
		shownEvent = event
		UiKit.setButton(gui, { color = event.color })
		gui:SetAttribute("Art", event.art)
	end
	gui.Text = event.text or Format.time(event.endsAt - now)
	gui.Visible = true
	return true
end

-- The event button beside the map, with the time left; nil takes the event away. endsAt: the server's clock.
function HudButtons.setEvent(id: string, event: Event?)
	for i, one in events do
		if one.id == id then
			if event then
				one.event = event
			else
				table.remove(events, i)
			end
			stepEvents()
			return
		end
	end
	if not event then
		return
	end
	table.insert(events, { id = id, event = event })
	table.sort(events, function(a, b) -- their turns do not depend on which was told first
		return a.id < b.id
	end)
	if stepEvents() and not eventsRun then
		eventsRun = true
		task.spawn(function()
			repeat
				task.wait(0.25)
			until not stepEvents()
			eventsRun = false
		end)
	end
end

return HudButtons

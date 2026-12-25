-- The star map: places around the station by direction and flight minutes, the list of the 12
-- finds, the rewards, and the portal price. Everything on it is built when it opens and removed
-- when it closes, so a closed map costs nothing. On a phone the sky fills the window, the list is a
-- narrow one over its right end, and the place tapped last comes first in it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CrewMarks = require(script.Parent.CrewMarks)
local Inventory = require(script.Parent.Inventory)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Tracker = require(script.Parent.Tracker)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Explore = require(Shared:WaitForChild("Explore"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local MapView = require(Shared:WaitForChild("MapView"))
local RegionRules = require(Shared:WaitForChild("RegionRules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local StarMap = {}

local STEP = 0.1 -- between two moves of the player's own arrow
local STARS = 60
local FIRST_PLANET = Catalog.planetOrder[1]

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end
local OUTLINE, WHITE = rgb(UiTheme.outline), rgb(UiTheme.light.text)
local NIGHT = rgb(UiTheme.plates.night.bottom)
local CYAN, MUTED = rgb(UiTheme.selected), rgb(UiTheme.plates.grey.top)
local EVENT_COLOR = rgb(UiTheme.plates.orange.top)
local TIME_TAG = string.format('<font color="rgb(%d,%d,%d)">%%s</font>', table.unpack(UiTheme.light.number))
local EVENT_TAG = string.format('<font color="rgb(%d,%d,%d)">%%s</font>', table.unpack(UiTheme.plates.orange.top))
local REWARD_ICONS = { [4] = "coins_sticker", [8] = "trail_stardust", [12] = "wings_pathfinder", [16] = "trail_aurora", [20] = "trail_spores", [24] = "trail_starfall" }
local REWARD_COLORS = { [4] = "gold", [8] = "purple", [12] = "legendary", [16] = "green", [20] = "green", [24] = "gold" }

local REASONS = {
	unknown = "That place is not on your map.",
	not_discovered = "Fly there first.",
	already = "That planet is already unlocked.",
	not_enough = "You do not have enough Coins.",
	claimed = "You already have that reward.",
	not_yet = "Find more places first.",
	cooldown = "Wait a moment.",
	no_profile = "Your data is still loading. Try again in a moment.",
}

local window: any = nil
local sky, list = nil, nil -- while it is open
local pane: any = nil -- { width, height, look } of the sky, phone, listWidth
local rows = Inventory.rowCache()
local revealed = {} -- set of place ids
local event = nil -- MapView.event
local tracked = nil -- may be ahead of the server for a moment
local picked = nil -- what the player chose to track since the start
local sending = false
local busy = false
local armed = nil -- { planetId, at }: the first tap on a price
local markers = {} -- the places now on the map
local mapKey = nil
local chosen = nil -- the place tapped last, for the phone
local ownArrow, route, routeTo = nil, nil, nil
local landId = nil -- the wide planet the player is on
local onLand = false -- the map shows that planet's land, not space
local landGoal = nil -- what is tracked there: { id, goal }. Only this client knows it, like the Nomad
local landButton: TextButton? = nil
local eventLabel, eventLines, eventDetail = nil, nil, nil

local render -- below

local function reasonText(reason)
	return REASONS[reason] or "Something went wrong. Try again."
end

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function eventTime(): string
	return Format.time(if event then event.endsAt - serverNow() else 0)
end

---------------------------------------------------------------- actions
-- The Nomad comes and goes: only this client follows it, and for the server nothing is tracked then.
local function serverWish()
	return if tracked == MapView.NOMAD or landGoal then nil else tracked
end

local function lead()
	local own = if landGoal then landGoal.goal elseif tracked == MapView.NOMAD then event else nil
	Tracker.set(tracked, own, tracked == FIRST_PLANET and picked ~= tracked) -- each profile starts with that one
end

-- The newest wish is sent until the server has it, so quick taps do not get lost. goal: of a mark on a land.
local function setTracked(id, goal: any?)
	tracked, picked = id, id
	landGoal = if goal then { id = id, goal = goal } else nil
	lead()
	render()
	if sending then
		return
	end
	sending = true
	task.spawn(function()
		while true do
			local asked = serverWish()
			local ok, result, reason = pcall(function()
				return Remotes.fn("TrackPlace"):InvokeServer(asked)
			end)
			if ok and result then
				if serverWish() == asked then
					break
				end
			elseif ok and reason == "cooldown" then
				task.wait(0.3)
			else
				local profile = State.get()
				tracked, landGoal = if profile then profile.tracked else nil, nil
				lead()
				Ui.notify(reasonText(reason), "bad")
				break
			end
		end
		sending = false
		render()
	end)
end

local function toggleTracked(id)
	setTracked(if tracked == id then nil else id)
end

-- A new event, or none. With the Nomad goes the arrow that led to it.
local function setEvent(new)
	event = new
	if tracked == MapView.NOMAD then
		if not (new and new.kind == "nomad") then
			tracked = nil
		end
		lead()
	end
end

-- invoke() -> result | nil, reason
local function perform(invoke, onDone)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result, reason = pcall(invoke)
		busy = false
		if ok and result then
			onDone(result)
		else
			Ui.notify(reasonText(if ok then reason else nil), "bad")
		end
	end)
end

local function claim(step, name)
	perform(function()
		return Remotes.fn("ClaimMapReward"):InvokeServer(step)
	end, function(reward)
		Sounds.play("reward_rare")
		if reward.coins then
			Ui.notify("+" .. Format.short(reward.coins) .. " Coins", "good")
		elseif reward.trail then
			Ui.notify("Your wings now leave the " .. name .. ".", "good")
		else
			Ui.notify("Pathfinder Wings are yours. Find them under Wings.", "good")
		end
	end)
end

local function tapPrice(planetId)
	if busy then
		return
	end
	local step = MapView.confirmTap(if armed and armed.planetId == planetId then armed.at else nil, os.clock())
	if step == "arm" then
		local mine = { planetId = planetId, at = os.clock() }
		armed = mine
		render()
		task.delay(MapView.CONFIRM_SECONDS, function()
			if armed == mine then
				armed = nil
				render()
			end
		end)
	elseif step == "spend" then
		armed = nil
		perform(function()
			return Remotes.fn("UnlockFromMap"):InvokeServer(planetId)
		end, function()
			Sounds.play("purchase_success")
			Ui.notify(Catalog.planets[planetId].name .. " unlocked. Its portal is open.", "good")
		end)
		render()
	end
end

---------------------------------------------------------------- map
local function shape(parent, size, x, y, zIndex)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Parent = parent
	return frame
end

local function circle(parent, size, x, y, zIndex)
	local frame = shape(parent, size, x, y, zIndex)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = frame
	return frame
end

local function stroke(frame, color, thickness, transparency)
	local line = Instance.new("UIStroke")
	line.Color = color
	line.Thickness = thickness
	line.Transparency = transparency or 0
	line.Parent = frame
end

local function ring(size, x, y, color, thickness, transparency, zIndex)
	local frame = circle(sky, size, x, y, zIndex)
	frame.BackgroundTransparency = 1
	stroke(frame, color, thickness, transparency)
end

-- A planet: a ball lit from the upper left, with a dark edge.
local function ball(parent, size, x, y, color, zIndex)
	local frame = circle(parent, size, x, y, zIndex)
	frame.Name = "Ball"
	frame.BackgroundColor3 = WHITE
	stroke(frame, OUTLINE, math.max(2, math.floor(size / 16)))
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color:Lerp(WHITE, 0.45)), ColorSequenceKeypoint.new(0.45, color), ColorSequenceKeypoint.new(1, color:Lerp(OUTLINE, 0.65)),
	})
	shade.Rotation = 55
	shade.Parent = frame
	local light = circle(frame, 1, 0, 0, 2)
	light.Position = UDim2.fromScale(0.33, 0.28)
	light.Size = UDim2.fromScale(0.3, 0.2)
	light.Rotation = -35
	light.BackgroundColor3 = WHITE
	light.BackgroundTransparency = 0.45
	return frame
end

-- One that nobody has been to.
local function darkBall(parent, size, x, y, edge, zIndex)
	local frame = circle(parent, size, x, y, zIndex)
	frame.Name = "Ball"
	frame.BackgroundColor3 = NIGHT
	stroke(frame, edge, math.max(2, math.floor(size / 18)))
	UiKit.text(frame, "?", { size = math.max(math.floor(size * 0.6), Ui.view().kind == "phone" and 16 or 18) })
	return frame
end

-- Lays a thin frame between two points.
local function span(frame, x0, y0, x1, y1, thickness)
	local dx, dy = x1 - x0, y1 - y0
	frame.Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2)
	frame.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), thickness)
	frame.Rotation = math.deg(math.atan2(dy, dx))
end

local function text(content, box, align, zIndex)
	local label = UiKit.text(sky, content, {
		name = "Label", size = pane.look.text, font = "body", light = "text", align = align, z = zIndex,
		box = UDim2.fromOffset(box.w, box.h), position = UDim2.fromOffset(box.x, box.y),
	})
	label.RichText = true
	return label
end

local ALIGN = {
	left = Enum.TextXAlignment.Left,
	right = Enum.TextXAlignment.Right,
	center = Enum.TextXAlignment.Center,
}

-- the time, where a label has one, is its last line
local function labelText(lines, hasTime, tag)
	if not hasTime then
		return table.concat(lines, "\n")
	end
	local out = table.clone(lines)
	out[#out] = string.format(tag, out[#out])
	return table.concat(out, "\n")
end

local function drawBackground(width, height, cx, cy, radius)
	local random = Random.new(7)
	for _ = 1, STARS do
		local star = shape(sky, random:NextInteger(2, 3), random:NextInteger(2, width - 2), random:NextInteger(2, height - 2), 1)
		star.BackgroundColor3 = WHITE
		star.BackgroundTransparency = random:NextNumber(0.3, 0.75)
	end
	for _, minutes in MapView.RINGS do
		ring(2 * MapView.ringRadius(minutes) * radius, cx, cy, rgb(UiTheme.plates.sky.bottom), 3, 0.5, 1)
	end
	local station = shape(sky, math.floor(pane.look.station * 1.2), cx, cy, 3)
	station.Rotation = 45
	station.BackgroundColor3 = WHITE
	stroke(station, OUTLINE, 3)
end

-- The direction a beacon showed: a fan of light from the station.
local function drawHint(marker, cx, cy, radius)
	local angle = math.atan2(marker.y, marker.x)
	for i = -4, 4 do
		local a = angle + math.rad(i * 2.5)
		local beam = shape(sky, 1, cx, cy, 2)
		beam.BackgroundColor3 = CYAN
		beam.BackgroundTransparency = 0.8
		local length = MapView.HINT_RADIUS * radius
		span(beam, cx + math.cos(a) * 14, cy + math.sin(a) * 14, cx + math.cos(a) * length, cy + math.sin(a) * length, 4)
	end
end

local function drawMarker(marker, x, y)
	local size = 2 * MapView.markerSize(marker, pane.look)
	if marker.tracked then
		ring(size + pane.look.ring, x, y, CYAN, 4, 0, 4)
	end
	if marker.state == "found" then
		ball(sky, size, x, y, rgb(marker.color), 4)
	else
		darkBall(sky, size, x, y, if marker.state == "hint" then CYAN else MUTED, 4)
	end
end

local function clearMap()
	if sky then
		UiKit.clear(sky)
	end
	mapKey, ownArrow, route, routeTo, eventLabel, eventLines = nil, nil, nil, nil, nil, nil
end

-- The player's own arrow, and the line from it to what is tracked.
local function addArrow(cx, cy)
	route = shape(sky, 1, cx, cy, 3)
	route.BackgroundColor3 = CYAN
	route.BackgroundTransparency = 0.3
	route.Visible = false
	ownArrow = Tracker.arrow(sky, if pane.phone then 32 else 44, rgb(UiTheme.plates.green.top))
	ownArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	ownArrow.ZIndex = 8
	ownArrow.Visible = false
end

local function eventMarker()
	if not event then
		return nil
	end
	local at = if event.planetId then MapView.point(Layout.places[event.planetId].center) else event
	return {
		id = if event.kind == "nomad" then MapView.NOMAD else "event",
		kind = "event",
		name = event.name,
		time = "0:00",
		x = at.x,
		y = at.y,
		tracked = event.kind == "nomad" and tracked == MapView.NOMAD,
	}
end

-- The land of a wide planet from above: its outline, the way round it, its regions, pads and the merchant.
local function drawLand(profile)
	local land = MapView.land(profile, landId)
	markers = land.marks
	local key = { pane.width, pane.height, landId, tostring(tracked) }
	for _, mark in land.marks do
		table.insert(key, tostring(mark.found))
	end
	local joined = table.concat(key, "|")
	if joined == mapKey then
		return
	end
	clearMap()
	mapKey = joined
	local look, phone = pane.look, pane.phone
	local cx, cy, radius = MapView.frame(pane.width, pane.height, look)
	local color = rgb(Layout.places[landId].color)
	local function line(points, tint, thickness, transparency, zIndex)
		for i, a in points do
			local b = points[i % #points + 1]
			local piece = shape(sky, 1, 0, 0, zIndex)
			piece.BackgroundColor3 = tint
			piece.BackgroundTransparency = transparency
			span(piece, cx + a.x * radius, cy + a.y * radius, cx + b.x * radius, cy + b.y * radius, thickness)
		end
	end
	local ground = circle(sky, 2 * radius * 0.9, cx, cy, 1)
	ground.BackgroundColor3 = color:Lerp(OUTLINE, 0.7)
	line(land.edge, color, if phone then 3 else 5, 0, 2)
	line(land.path, WHITE, 2, 0.55, 2)
	local heart = circle(sky, 2 * land.heart * radius, cx, cy, 2)
	heart.BackgroundColor3 = color:Lerp(OUTLINE, 0.45)
	for _, mark in land.marks do
		local x, y = cx + mark.x * radius, cy + mark.y * radius
		if mark.id == tracked then
			ring(if mark.r then 2 * mark.r * radius + 8 else look.ring + 22, x, y, CYAN, 4, 0, 4)
			routeTo = { x = x, y = y }
		end
		if mark.kind == "region" then
			local area = circle(sky, 2 * mark.r * radius, x, y, 3)
			area.Name = "Region"
			area.BackgroundColor3 = if mark.found then color else NIGHT
			area.BackgroundTransparency = if mark.found then 0.35 else 0.2
			stroke(area, if mark.found then WHITE else MUTED, 2, 0.3)
			local high = 2 * look.line + 4
			local wide = math.floor(2 * mark.r * radius + 40)
			text(mark.name or "?", { x = x - wide / 2, y = y - high / 2, w = wide, h = high }, ALIGN.center, 6).TextWrapped = true
		elseif mark.kind == "pad" then
			local dot = circle(sky, if phone then 9 else 13, x, y, 5)
			dot.Name = "Pad"
			dot.BackgroundColor3 = CYAN
			stroke(dot, OUTLINE, 2)
		else
			local dot = shape(sky, if phone then 11 else 15, x, y, 5)
			dot.Name = "Merchant"
			dot.Rotation = 45
			dot.BackgroundColor3 = EVENT_COLOR
			stroke(dot, OUTLINE, 2)
			text("Merchant", { x = x + 12, y = y - look.line / 2, w = 130, h = look.line }, ALIGN.left, 6)
		end
	end
	addArrow(cx, cy)
end

local function drawMap(profile)
	if onLand and landId then
		drawLand(profile)
		return
	end
	local width, height, look = pane.width, pane.height, pane.look
	local places = MapView.markers(profile, revealed, tracked)
	local special = eventMarker()
	markers = table.clone(places)
	if special and special.id == MapView.NOMAD then
		table.insert(markers, special) -- a tap finds it like a place
	end
	local key = { width, height, if event then event.kind .. event.endsAt .. tostring(tracked == MapView.NOMAD) else "" }
	for _, marker in places do
		table.insert(key, marker.id .. marker.state .. tostring(marker.tracked))
	end
	local joined = table.concat(key, "|")
	if joined == mapKey then
		return
	end
	clearMap()
	mapKey = joined

	local cx, cy, radius = MapView.frame(width, height, look)
	drawBackground(width, height, cx, cy, radius)
	local shown = table.clone(places)
	if special then
		table.insert(shown, special)
		local x, y = cx + special.x * radius, cy + special.y * radius
		ring(2 * MapView.markerReach(special, look) - 6, x, y, EVENT_COLOR, 4, 0, 3)
		if not event.planetId then
			ball(sky, 2 * look.hidden, x, y, EVENT_COLOR, 4)
		end
		if special.tracked then
			ring(2 * look.hidden + look.ring, x, y, CYAN, 4, 0, 4)
			routeTo = { x = x, y = y }
		end
	end
	local byId = {}
	for _, marker in places do
		local x, y = cx + marker.x * radius, cy + marker.y * radius
		byId[marker.id] = marker
		if marker.state == "hint" then
			drawHint(marker, cx, cy, radius)
		end
		drawMarker(marker, x, y)
		if marker.tracked and marker.state ~= "hint" then -- a hint is only a direction from the station
			routeTo = { x = x, y = y }
		end
	end

	local labels, rings = MapView.labels(shown, width, height, look)
	for _, label in labels do
		local marker = byId[label.id]
		local hasTime = label.lines[#label.lines] == (if marker then marker.time else "0:00")
		if marker then
			text(labelText(label.lines, hasTime, TIME_TAG), label, ALIGN[label.align], 6)
		else
			eventLabel = text("", label, ALIGN[label.align], 6)
			eventLines = { lines = label.lines, hasTime = hasTime }
		end
	end
	for _, item in rings do
		text(item.text, item, ALIGN.center, 2).TextTransparency = 0.25
	end

	addArrow(cx, cy)
end

-- Where the map draws a place of the world now, before it is put into the pane.
local function onMap(position: Vector3)
	local pos = { x = position.X, y = position.Y, z = position.Z }
	return if onLand and landId then MapView.landPoint(landId, pos) else MapView.point(pos)
end

local function moveOwnArrow()
	if not ownArrow then
		return
	end
	local cx, cy, radius = MapView.frame(pane.width, pane.height, pane.look)
	CrewMarks.onMap(sky, function(position)
		local at = onMap(position)
		return cx + at.x * radius, cy + at.y * radius
	end)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	ownArrow.Visible = root ~= nil
	route.Visible = root ~= nil and routeTo ~= nil
	if not root then
		return
	end
	local at = onMap(root.Position)
	local x, y = cx + at.x * radius, cy + at.y * radius
	local look = root.CFrame.LookVector
	ownArrow.Position = UDim2.fromOffset(x, y)
	ownArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	if routeTo then
		span(route, x, y, routeTo.x, routeTo.y, 4)
	end
end

local function eventPlace(profile): string
	if tracked == MapView.NOMAD then
		return "Tracked. Follow the arrow"
	elseif not event.planetId then
		return "Look for it on the map"
	elseif Explore.isDiscovered(profile, event.planetId) then
		return "On " .. Layout.places[event.planetId].name
	end
	return "On a planet you have not reached"
end

local function updateEventTime(profile)
	if not event then
		return
	end
	local time = eventTime()
	if eventLabel and eventLines then
		local lines = table.clone(eventLines.lines)
		if eventLines.hasTime then
			lines[#lines] = time
		end
		eventLabel.Text = labelText(lines, eventLines.hasTime, EVENT_TAG)
	end
	if eventDetail then
		eventDetail.Text = eventPlace(profile) .. ". " .. time .. " left."
	end
end

local function tapMap(input)
	local at = Ui.toDesign(sky, Vector2.new(input.Position.X, input.Position.Y))
	local id = MapView.pick(markers, pane.width, pane.height, at.X, at.Y, pane.look)
	if id then
		Sounds.play("ui_click")
		if onLand and landId then
			for _, mark in markers do
				if mark.id == id then
					setTracked(if tracked == id then nil else id, if tracked == id then nil else mark.goal)
					return
				end
			end
		end
		chosen = id
		toggleTracked(id)
		if pane.phone then
			list.CanvasPosition = Vector2.zero -- its card is the first one
		end
	end
end

---------------------------------------------------------------- list
-- How the cards look: on a desktop, on a phone.
local CARD = {
	desktop = { title = 24, detail = 18, picture = 48, button = 56, side = 112, words = 24, pad = 10 },
	phone = { title = 20, detail = 16, picture = 34, button = 48, side = 84, words = 19, pad = 8 },
}

--[[ One card of the list; its height follows its text. props: title, detail, detailInk (a name in UiTheme.ink),
and as its picture color (of a planet, `hollow` when not found) or art and artColor (a plate); bar (0 to 1), button
({ text, onClick, color, price, need, progress }, wide: under the text), tracked. Returns the card and its detail label. ]]
local function card(props)
	local look = if pane.phone then CARD.phone else CARD.desktop
	local pad, width = look.pad, pane.listWidth - 32 -- the scroll bar, and room for outlines
	local left = pad + look.picture + 10
	local button = props.button
	local beside = button and not button.wide
	local room = width - left - pad
	local detailRoom = room - (if beside then look.side + 8 else 0)
	local titleHigh = math.ceil(look.title * 1.25)
	-- counted a little narrower than it is: Roblox must not need a line more
	local detailHigh = math.ceil(Ui.textBounds(props.detail, "body", look.detail, detailRoom - 6).Y) + 2
	local textHigh = titleHigh + (if beside then math.max(detailHigh, look.button + 2) else detailHigh)
	local barHigh = if props.bar then 28 else 0
	local buttonHigh = if button and button.wide then look.button + 8 else 0
	local lip = 5
	local high = pad + math.max(textHigh, look.picture) + barHigh + buttonHigh + pad + lip

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(width, high)
	if props.tracked then
		local edge = shape(frame, 0, 0, 0, 0)
		edge.Name = "Tracked"
		edge.Position = UDim2.fromScale(0.5, 0.5)
		edge.Size = UDim2.new(1, 14, 1, 14)
		edge.BackgroundColor3 = CYAN
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 18)
		corner.Parent = edge
	end
	local plate = UiKit.plate(frame, "white", { corner = 12, stroke = 3, lip = lip, gloss = false })
	local face = plate.face
	local middle = pad + look.picture / 2
	if props.color then
		if props.hollow then
			darkBall(face, look.picture, middle, middle, MUTED, 2)
		else
			ball(face, look.picture, middle, middle, props.color, 2)
		end
	else
		local under = UiKit.plate(face, props.artColor, {
			name = "Art", corner = 10, stroke = 3, lip = 4, gloss = false, rays = true,
			size = UDim2.fromOffset(look.picture, look.picture), position = UDim2.fromOffset(pad, pad),
		})
		UiKit.icon(under.face, props.art, { size = UDim2.fromScale(0.8, 0.8), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	end
	UiKit.text(face, props.title, {
		name = "Title", size = look.title, ink = "text", fit = true, align = ALIGN.left,
		position = UDim2.fromOffset(left, pad - 2), box = UDim2.fromOffset(room, titleHigh),
	})
	local detail = UiKit.text(face, props.detail, {
		name = "Detail", size = look.detail, ink = props.detailInk or "muted", wrap = true, align = ALIGN.left,
		position = UDim2.fromOffset(left, pad + titleHigh), box = UDim2.fromOffset(detailRoom, detailHigh),
	})
	detail.TextYAlignment = Enum.TextYAlignment.Top
	local y = pad + math.max(textHigh, look.picture)
	if props.bar then
		UiKit.bar(face, "green", { size = UDim2.new(1, -2 * pad, 0, 16), position = UDim2.fromOffset(pad, y + 8), corner = 7, stroke = 3 }).set(props.bar)
	end
	if button then
		local own = UiKit.button(face, {
			text = button.text, color = button.color or "green", textSize = look.words, onClick = button.onClick, price = button.price, quiet = button.quiet,
			size = UDim2.fromOffset(if beside then look.side else width - 2 * pad, look.button),
			position = if beside then UDim2.fromOffset(width - pad - look.side, pad + titleHigh + 2) else UDim2.fromOffset(pad, y + 6),
		})
		if button.need then
			UiKit.setButton(own, { enabled = false, need = button.need, progress = button.progress })
		end
	end
	frame.Parent = list
	return frame, detail
end

-- A list entry for Inventory.rowCache: rebuilt when anything it shows has changed.
local function entry(id, props, onBuilt)
	local key = { props.title, props.detail, tostring(props.tracked), tostring(props.hollow), tostring(props.bar) }
	if props.button then
		table.insert(key, props.button.text .. tostring(props.button.need) .. tostring(props.button.progress))
	end
	return {
		id = id,
		key = table.concat(key, "|"),
		build = function()
			local frame, detail = card(props)
			if onBuilt then
				onBuilt(detail)
			end
			return frame
		end,
	}
end

local function trackButton(id, isTracked: boolean)
	return {
		text = if isTracked then "Stop" else "Track",
		color = if isTracked then "red" else "blue",
		onClick = function()
			toggleTracked(id)
		end,
	}
end

local function eventEntry(profile)
	local isTracked = tracked == MapView.NOMAD
	return entry("event", {
		title = event.name,
		detail = eventPlace(profile) .. ". 0:00 left.",
		detailInk = if isTracked then "accent" else nil,
		art = "warning",
		artColor = "red",
		tracked = isTracked,
		button = if event.kind == "nomad" then trackButton(MapView.NOMAD, isTracked) else nil,
	}, function(detail)
		eventDetail = detail
	end)
end

local function priceEntry(profile, planetId, unlock)
	local price = Format.short(unlock.price)
	local detail, button
	if unlock.state == "short" then
		detail = "Its portal costs " .. price .. " Coins. You need " .. unlock.missing .. " more."
		button = { text = "Need " .. unlock.missing, need = "Need " .. unlock.missing, progress = math.floor(profile.coins / unlock.price * 100) / 100 }
	elseif armed and armed.planetId == planetId then
		detail = "Tap again to pay " .. price .. " Coins."
		button = { text = "Pay " .. price, color = "gold" }
	else
		detail = "Its portal costs " .. price .. " Coins."
		button = { text = "Unlock", price = { art = "coins", text = price } }
	end
	button.wide = true
	button.onClick = function()
		tapPrice(planetId)
	end
	return entry("price_" .. planetId, {
		title = Layout.places[planetId].name,
		detail = detail,
		art = "lock",
		artColor = "grey",
		button = button,
	})
end

local function rewardEntry(reward)
	local step = reward.step
	local claimed, ready = reward.state == "claimed", reward.state == "ready"
	return entry("reward" .. step, {
		title = reward.name,
		detail = if claimed
			then "Claimed"
			elseif ready then step .. " places found"
			else reward.found .. " of " .. step .. " places found",
		detailInk = if claimed or ready then "good" else nil,
		art = REWARD_ICONS[step],
		artColor = REWARD_COLORS[step],
		button = if ready
			then {
				text = "Claim",
				onClick = function()
					claim(step, reward.name)
				end,
			}
			else nil,
	})
end

local PORTAL_TEXT = { fly = "Fly there first.", open = "Portal open.", buy = "Portal locked.", short = "Portal locked." }

local function placeEntry(profile, row)
	local detail = row.detail
	if row.kind == "planet" then
		detail ..= ". " .. PORTAL_TEXT[MapView.unlock(profile, row.id).state]
	end
	return entry(row.id, {
		title = row.title,
		detail = if row.tracked then "Tracked. " .. detail else detail,
		detailInk = if row.tracked then "accent" else nil,
		color = rgb(row.color),
		hollow = not row.found,
		tracked = row.tracked,
		button = if row.trackable then trackButton(row.id, row.tracked) else nil,
	})
end

local function drawList(profile)
	local entries = {}
	if event then
		table.insert(entries, eventEntry(profile))
	else
		eventDetail = nil
	end
	for _, planetId in Layout.placeOrder do
		if Layout.planets[planetId] then
			local unlock = MapView.unlock(profile, planetId)
			if unlock.state == "buy" or unlock.state == "short" then
				table.insert(entries, priceEntry(profile, planetId, unlock))
			end
		end
	end
	local found, total = Explore.mapCount(profile)
	table.insert(entries, entry("count", {
		title = found .. " of " .. total .. " found",
		detail = "Tap a place to track it. Tap again to stop.",
		art = "star",
		artColor = "purple",
		bar = found / total,
	}))
	local claimed = {}
	for _, reward in MapView.rewards(profile) do
		table.insert(if reward.state == "claimed" then claimed else entries, rewardEntry(reward))
	end
	for _, row in MapView.rows(profile, revealed, tracked) do
		table.insert(entries, placeEntry(profile, row))
	end
	table.move(claimed, 1, #claimed, #entries + 1, entries)
	if pane.phone and chosen then -- its card and its price come first
		local first, id = 1, if chosen == MapView.NOMAD then "event" else chosen
		for _, wanted in { id, "price_" .. id } do
			for i, one in entries do
				if one.id == wanted then
					table.insert(entries, first, table.remove(entries, i))
					first += 1
					break
				end
			end
		end
	end
	rows.sync(entries)
end

---------------------------------------------------------------- window
-- Which land the player is on, and the button that changes between it and space. `first`: the map was just opened: out
-- in the wilds and the regions the land comes first.
local function findLand(first: boolean)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = root and { x = root.Position.X, y = root.Position.Y, z = root.Position.Z }
	landId = if at then MapView.landAt(at) else nil
	if first then
		onLand = at ~= nil and landId ~= nil and (RegionRules.at(at) ~= nil or RegionRules.wildsAt(at) ~= nil)
	end
	if landButton then
		landButton.Visible = landId ~= nil
		landButton.Text = if onLand and landId then "Space" else "This planet"
	end
end

function render()
	if not window or not window.isOpen() then
		return
	end
	local profile = State.get()
	if not profile then
		return -- drawn when it arrives
	end
	if event and event.endsAt <= serverNow() then
		setEvent(nil)
	end
	findLand(false)
	drawMap(profile)
	drawList(profile)
	updateEventTime(profile)
	moveOwnArrow()
end

-- Moves the arrow and counts the event down, only while the map is open.
local function run()
	local shown = nil
	while window.isOpen() do
		moveOwnArrow()
		if event then
			local time = eventTime()
			if event.endsAt <= serverNow() then
				render()
			elseif time ~= shown then
				shown = time
				updateEventTime(State.get())
			end
		end
		task.wait(STEP)
	end
end

local running = false

-- Removes everything from the window.
local function drop()
	rows.clear()
	clearMap()
	UiKit.clear(window.body)
	sky, list, pane, eventDetail, landButton = nil, nil, nil, nil, nil
end

-- Fills the window for the screen as it is now. The sizes come from the window's own numbers: what is
-- measured changes from frame to frame while it opens.
local function fill()
	drop()
	local body = window.body
	local width = math.floor(window.frame.Size.X.Offset + body.Size.X.Offset)
	local height = math.floor(window.frame.Size.Y.Offset + body.Size.Y.Offset)
	local phone = Ui.view().kind == "phone"
	local edge = if phone then 4 else 8
	local listWidth = if phone then 260 elseif width >= 1000 then 380 else 340
	local plateWidth = if phone then width - 2 * edge else width - listWidth - 2 * edge
	local plate = UiKit.plate(body, "night", {
		name = "Map", corner = if phone then 11 else 14, stroke = 3, lip = if phone then 4 else 7, gloss = false,
		position = UDim2.fromOffset(edge, edge), size = UDim2.fromOffset(plateWidth, height - 2 * edge),
	})
	pane = {
		width = if phone then plateWidth - listWidth else plateWidth,
		height = height - 2 * edge - (if phone then 4 else 7),
		look = if phone then MapView.LOOKS.phone else MapView.LOOKS.desktop,
		phone = phone,
		listWidth = listWidth,
	}
	sky = Instance.new("Frame")
	sky.Name = "Sky"
	sky.BackgroundTransparency = 1
	sky.Size = UDim2.fromOffset(pane.width, pane.height)
	sky.ZIndex = 2
	sky.Parent = plate.face
	-- one button for all places: the nearest one is taken, so close neighbours never share a touch
	local tap = Instance.new("TextButton")
	tap.Name = "Tap"
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.Size = sky.Size
	tap.ZIndex = 10
	tap.Selectable = false -- a gamepad has no point to give; the cards beside the map can be chosen
	tap.Parent = plate.face
	tap.Activated:Connect(tapMap)
	landButton = UiKit.button(plate.face, {
		name = "Land", text = "This planet", color = "blue", textSize = if phone then 17 else 22,
		size = UDim2.fromOffset(if phone then 128 else 170, if phone then 48 else 50), position = UDim2.fromOffset(8, 8),
		onClick = function()
			onLand = not onLand
			render()
		end,
	})
	landButton.ZIndex = 12
	landButton.Visible = false
	list = UiKit.list(body, {
		size = UDim2.fromOffset(listWidth, height - 2 * edge - 2), gap = if phone then 10 else 14, pad = 10,
		position = UDim2.fromOffset(width - listWidth - (if phone then edge else 0), edge),
	})
	list.ZIndex = 3
end

local function build()
	window = Ui.window("StarMap", { title = "Star Map", art = "map" })
	window.onClose(function()
		drop()
		armed, chosen = nil, nil
	end)
	local drawn = Ui.view()
	Ui.onLayout(function()
		if drawn ~= Ui.view() then
			drawn = Ui.view()
			if window.isOpen() then
				fill()
				render()
			end
		end
	end)
end

function StarMap.isOpen(): boolean
	return window ~= nil and window.isOpen()
end

-- Leads the player to a map id, MapView.NOMAD for the ship. As a tap on the map, but it never stops at a second one.
function StarMap.track(id: string)
	if tracked ~= id then
		setTracked(id)
	end
end

function StarMap.toggle()
	if not window then
		build()
	end
	if window.isOpen() then
		window.close()
		return
	end
	window.open()
	fill()
	findLand(true)
	render()
	if not running then
		running = true
		task.spawn(function()
			local ok, err = pcall(run)
			running = false
			if not ok then
				warn("StarMap: " .. tostring(err))
			end
		end)
	end
end

-- SpaceEvent belongs to the events of space and may come later or never.
local function listenForEvents()
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	local told = 0 -- how often SpaceEvent has spoken
	local heard, question, asked = false, nil, false
	local function show(raw)
		local own = raw
		if type(raw) == "table" and typeof(raw.pos) == "Vector3" then
			own = table.clone(raw) -- other listeners may hold the same table
			own.pos = { x = raw.pos.X, y = raw.pos.Y, z = raw.pos.Z }
		end
		setEvent(MapView.event(own))
		render()
	end
	-- A player who joins during an event was told before anybody listened here, so ask once.
	local function ask()
		if asked or not heard or not question then
			return
		end
		asked = true
		task.spawn(function()
			local before = told
			local ok, raw = pcall(function()
				return question:InvokeServer()
			end)
			if ok and raw ~= nil and told == before then
				show(raw)
			end
		end)
	end
	local function listen(remote)
		if remote.Name == "GetSpaceEvent" and remote:IsA("RemoteFunction") then
			question = remote
			ask()
		end
		if heard or remote.Name ~= "SpaceEvent" or not remote:IsA("RemoteEvent") then
			return
		end
		heard = true
		remote.OnClientEvent:Connect(function(raw)
			told += 1
			show(raw)
		end)
		ask()
	end
	folder.ChildAdded:Connect(listen)
	for _, remote in folder:GetChildren() do
		listen(remote)
	end
end

function StarMap.start()
	State.onChange(function(profile)
		if not sending and tracked ~= MapView.NOMAD and not landGoal then
			tracked = profile.tracked
			lead()
		end
		render()
	end)
	task.spawn(listenForEvents)
	Remotes.event("MapReveal").OnClientEvent:Connect(function(ids)
		if type(ids) ~= "table" then
			return
		end
		table.clear(revealed)
		for _, id in ids do
			revealed[id] = true
		end
		render()
	end)
end

return StarMap

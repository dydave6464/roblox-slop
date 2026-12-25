-- The Crew window: who is in it, where they are and the way to them, the crew's job of the day, and whom to ask. Also
-- the banner of an invitation and the prompt "Invite" at a player who is near. CrewView knows it all.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CrewView = require(script.Parent.CrewView)
local State = require(script.Parent.State)
local StoreUi = require(script.Parent.StoreUi)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CrewRules = require(Shared:WaitForChild("CrewRules"))
local Days = require(Shared:WaitForChild("Days"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rewards = require(Shared:WaitForChild("Rewards"))

local LEFT = Enum.TextXAlignment.Left
local MIDDLE = Vector2.new(0, 0.5)
local ART = "heart"

local CrewUi = {}

type Row = { button: TextButton, words: TextLabel, userId: number }

local window: any = nil
local shown: { id: string, body: Frame, refresh: (() -> ())? }? = nil -- the page on screen
local drawn = "" -- what it shows, apart from what changes every second
local asking = false -- an answer of the server is awaited
local told: { [number]: boolean } = {} -- invitations that have had their banner

local render: () -> ()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isPhone(): boolean
	return Ui.view().kind == "phone"
end

local function send(...: any)
	if asking then
		return
	end
	asking = true
	local args = table.pack(...)
	task.spawn(function()
		render()
		CrewView.ask(table.unpack(args, 1, args.n))
		asking = false
		render()
	end)
end

---------------------------------------------------------------- pieces
-- The head of a player, as Roblox draws it, on a plate of their colour.
local function head(parent: Instance, userId: number, plate: string, side: number, x: number)
	local corner = if side < 50 then 9 else 12
	local face = UiKit.plate(parent, plate, { name = "Head", size = UDim2.fromOffset(side, side), position = UDim2.new(0, x, 0.5, 0), anchor = MIDDLE, corner = corner, stroke = 3, lip = 0, gloss = false }).face
	local image = Instance.new("ImageLabel")
	image.Name = "Photo"
	image.BackgroundTransparency = 1
	image.Size = UDim2.new(1, -8, 1, -8) -- the colour stands round it
	image.Position = UDim2.fromOffset(4, 4)
	image.Image = `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
	image.ZIndex = 2
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, corner - 3)
	round.Parent = image
	image.Parent = face
end

-- A row with a head, a name and words below it; what is right of them (`free` wide) is the caller's.
local function row(parent: Instance, one: { userId: number, name: string, plate: string }, words: string, props: any): (Frame, TextLabel)
	local phone = isPhone()
	local plate = UiKit.plate(parent, "white", {
		name = "Row", size = props.size, position = props.position, corner = if phone then 10 else 14, stroke = 3, lip = if phone then 3 else 5, gloss = false,
	})
	plate.frame.LayoutOrder = props.order or 0
	local side = if phone then 38 else 54
	head(plate.face, one.userId, one.plate, side, 6)
	local x = side + 14
	local nameSize, wordSize = if phone then 17 else 22, if phone then 16 else 18
	UiKit.text(plate.face, one.name, {
		name = "PlayerName", size = nameSize, ink = "text", fit = true, align = LEFT,
		box = UDim2.new(1, -x - props.free, 0.5, 0), position = UDim2.new(0, x, 0, if phone then 1 else 3),
	})
	local label = UiKit.text(plate.face, words, {
		name = "Words", size = wordSize, ink = "muted", fit = true, align = LEFT,
		box = UDim2.new(1, -x - props.free, 0.5, 0), position = UDim2.new(0, x, 0.5, if phone then -1 else -3),
	})
	return plate.face, label
end

local function sideButton(face: Frame, text: string, color: string, wide: number, right: number, name: string, onClick: () -> ()): TextButton
	local phone = isPhone()
	return UiKit.button(face, {
		name = name, text = text, color = color, size = UDim2.fromOffset(wide, 48), position = UDim2.new(1, -right, 0.5, 0), anchor = Vector2.new(1, 0.5),
		textSize = if phone then 18 else 22, corner = 11, lip = 5, stroke = 3, onClick = onClick,
	})
end

---------------------------------------------------------------- the job of the day
local function today(): number
	return Days.day(now())
end

-- The card with the crew's job; without a crew it says what there would be to do.
local function jobCard(parent: Frame, x: number, y0: number, wide: number, high: number)
	local phone = isPhone()
	local crew, profile = CrewView.crew(), State.get()
	local day = if crew then crew.day else today()
	local job = CrewRules.job(day)
	local least = CrewRules.share(job)
	local count = if crew then math.min(crew.count, job.goal) else 0
	local mine = if crew then crew.shares[tostring(Players.LocalPlayer.UserId)] or 0 else 0
	local paid = profile ~= nil and profile.crew ~= nil and profile.crew.paid >= day
	local face = UiKit.plate(parent, "blue", {
		name = "Job", size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x, y0), corner = if phone then 11 else 16, stroke = if phone then 3 else 4, lip = if phone then 4 else 7, rays = true, gloss = false,
	}).face
	local pad = if phone then 8 else 14
	local inside = wide - 2 * pad
	local small = if phone then 16 else 19
	local y = if phone then 3 else 8
	local function line(name: string, text: string, size: number, tall: number, props: any?)
		props = props or {}
		UiKit.text(face, text, {
			name = name, size = size, fit = true, font = props.font, light = props.light, wrap = props.wrap,
			box = UDim2.fromOffset(inside, tall), position = UDim2.fromOffset(pad, y),
		})
		y += tall
	end
	line("Title", "Today's crew job", if phone then 18 else 25, if phone then 22 else 34)
	if not phone then
		UiKit.icon(face, job.art, { size = UDim2.fromOffset(84, 84), position = UDim2.new(0.5, 0, 0, y + 2), anchor = Vector2.new(0.5, 0), shadow = true, tint = Color3.new(1, 1, 1) })
		y += 90
	end
	line("What", job.text, if phone then 17 else 22, if phone then 21 else 30, { light = "number" })
	y += if phone then 3 else 6
	UiKit.bar(face, if count >= job.goal then "green" else "gold", {
		size = UDim2.fromOffset(inside, if phone then 22 else 32), position = UDim2.fromOffset(pad, y), textSize = if phone then 16 else 20, stroke = 3,
	}).set(count / job.goal, `{count} / {job.goal}`)
	y += if phone then 25 else 40
	local own = if paid then "You have today's reward!"
		elseif not crew then "For a crew, all together"
		elseif mine >= least then "Your part is done!"
		else `Your part: {mine} / {least}`
	line("Own", own, small, if phone then 20 else 28, { font = "body", light = "text" })
	if profile then
		line("Reward", `{Rewards.text(Rewards.preview(profile, CrewRules.REWARD))}, 1 spin`, small, if phone then 20 else 28, { font = "body", light = "number" })
	end
end

---------------------------------------------------------------- the page of the crew
local GOES = 118 -- the button "Go to"

-- What the button of a crewmate says now, and whether it can be pressed.
local function goState(userId: number): (string, boolean, string)
	local spot = CrewView.spot(userId)
	if not spot then
		return "Go to", false, "Coming back..."
	end
	local words = CrewView.placeName(spot.place)
	if spot.fight then
		words = `Fights! {words}`
	end
	local place = if spot.place then Layout.places[spot.place] else nil
	local profile = State.get()
	local open = spot.place == "station" or (place ~= nil and place.kind == "planet" and profile ~= nil and profile.unlocked[spot.place] == true)
	if place and place.kind == "planet" and not open then
		words = `{words} (locked)`
	end
	local left = CrewView.goLeft()
	if open and left > 0 then
		return `{left} s`, false, words
	end
	return "Go to", open, words
end

local function inviteButton(body: Frame, position: UDim2, anchor: Vector2, size: Vector2)
	UiKit.button(body, {
		name = "Invite", text = "Invite", art = ART, color = "green", size = UDim2.fromOffset(size.X, size.Y), position = position, anchor = anchor,
		textSize = math.floor(size.Y * 0.44), onClick = function()
			window.setPage("invite")
		end,
	})
end

local function drawAlone(body: Frame, wide: number, edge: number)
	local phone = isPhone()
	local lines = {
		`Fly with 2 to {CrewRules.MOST} players`,
		`+{CrewRules.EACH * 100} % from mining for each one near you`,
		"See and visit each other",
		"One crew job every day",
	}
	local x, y = edge + 4, edge
	UiKit.text(body, "Make a crew!", { name = "Title", size = if phone then 24 else 36, align = LEFT, fit = true, box = UDim2.fromOffset(wide, if phone then 30 else 48), position = UDim2.fromOffset(x, y) })
	y += if phone then 34 else 66
	for _, text in lines do
		local side = if phone then 20 else 32
		UiKit.icon(body, "check", { size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(x, y + 2), shadow = true })
		UiKit.text(body, text, { name = "Line", size = if phone then 17 else 23, ink = "text", align = LEFT, fit = true, box = UDim2.fromOffset(wide - side - 10, side + 4), position = UDim2.fromOffset(x + side + 10, y) })
		y += if phone then 28 else 50
	end
	inviteButton(body, UDim2.new(0, x, 1, -edge - 2), Vector2.new(0, 1), if phone then Vector2.new(180, 50) else Vector2.new(260, 72))
end

local function drawCrew(body: Frame)
	local room = StoreUi.room(body)
	local phone = isPhone()
	local edge, gap = if phone then 4 else 12, if phone then 9 else 16
	local crew = CrewView.crew()
	local wide = math.floor((room.X - 2 * edge) * 0.61)
	local x = edge + wide + gap
	local right = room.X - x - edge
	if not crew then
		drawAlone(body, wide, edge)
		jobCard(body, x, edge, right, room.Y - 2 * edge)
		return
	end
	local step = math.min(math.floor((room.Y - 2 * edge + 7) / CrewRules.MOST), 100)
	local rows: { Row } = {}
	local me = Players.LocalPlayer.UserId
	local mine: TextLabel? = nil
	for i, one in crew.members do
		local own = one.userId == me
		local face, words = row(body, { userId = one.userId, name = one.name, plate = CrewView.PLATES[one.slot] }, "", {
			size = UDim2.fromOffset(wide, step - 7), position = UDim2.fromOffset(edge, edge + (i - 1) * step), free = if own then 8 else (if phone then 100 else GOES + 20),
		})
		if own then
			mine = words
		else
			local button = sideButton(face, "Go to", "blue", if phone then 88 else GOES, if phone then 5 else 12, "Go", function()
				window.close() -- the way there is to be seen
				send("CrewGo", one.userId)
			end)
			table.insert(rows, { button = button, words = words, userId = one.userId })
		end
	end
	if #crew.members < CrewRules.MOST then
		inviteButton(body, UDim2.fromOffset(edge, edge + #crew.members * step), Vector2.zero, Vector2.new(if phone then 160 else 220, math.min(step - 7, 64)))
	end
	local foot = if phone then 48 else 58
	jobCard(body, x, edge, right, room.Y - 2 * edge - foot - (if phone then 5 else 10))
	UiKit.button(body, {
		name = "Leave", text = "Leave crew", color = "red", size = UDim2.fromOffset(right, foot), position = UDim2.new(0, x, 1, -edge),
		anchor = Vector2.new(0, 1), textSize = if phone then 18 else 24, onClick = function()
			send("CrewLeave")
		end,
	})
	local page = shown :: any
	page.refresh = function()
		for _, one in rows do
			local text, enabled, words = goState(one.userId)
			UiKit.setButton(one.button, { text = text, enabled = enabled and not asking })
			one.words.Text = words
		end
		local profile = State.get()
		local share = if profile and profile.live then profile.live.crew or 0 else 0;
		(mine :: TextLabel).Text = if share > 0 then `You: +{math.round(share * 100)} % from mining` else "You"
	end
	page.refresh()
end

---------------------------------------------------------------- the page of the invitations
-- Everybody else of the server but those who wait for an answer; those who can be asked first.
local function others(): { Player }
	local list, waits = {}, {}
	for _, one in CrewView.invitations() do
		waits[one.userId] = true
	end
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer and not waits[player.UserId] and not CrewView.isBlocked(player.UserId) then
			table.insert(list, player)
		end
	end
	table.sort(list, function(a, b)
		local freeA, freeB = CrewView.cannotAsk(a) == nil, CrewView.cannotAsk(b) == nil
		if freeA ~= freeB then
			return freeA
		end
		return string.lower(a.DisplayName) < string.lower(b.DisplayName)
	end)
	return list
end

local STATUS = { asked = "Invited", mate = "In your crew", taken = "In another crew", quiet = "Takes no invitations", full = "Your crew is full" }

local function isOff(): boolean
	local profile = State.get()
	return profile ~= nil and profile.crew ~= nil and profile.crew.off == true
end

local scrolled = 0 -- how far down the list was

local function drawInvite(body: Frame)
	local room = StoreUi.room(body)
	local phone = isPhone()
	local high = if phone then 54 else 70 -- the switch above the list
	local off = isOff()
	UiKit.text(body, "Invitations from others", {
		name = "Question", size = if phone then 17 else 22, ink = "text", align = LEFT, fit = true, box = UDim2.fromOffset(room.X - 140, high - 8), position = UDim2.fromOffset(12, 4),
	})
	UiKit.button(body, {
		name = "Switch", text = if off then "Off" else "On", color = if off then "grey" else "green", size = UDim2.fromOffset(104, 48), position = UDim2.fromOffset(room.X - 114, if phone then 4 else 12),
		textSize = if phone then 20 else 24, corner = 11, lip = 5, stroke = 3, onClick = function()
			send("CrewQuiet", not off)
		end,
	})
	local list = UiKit.list(body, { size = UDim2.fromOffset(room.X, room.Y - high), position = UDim2.fromOffset(0, high), gap = if phone then 7 else 10 })
	local size = UDim2.new(1, -4, 0, if phone then 52 else 70)
	local order = 0
	local function add(one: any, words: string, free: number): Frame
		order += 1
		local face = row(list, one, words, { size = size, order = order, free = free })
		return face
	end
	for _, one in CrewView.invitations() do
		local face = add({ userId = one.userId, name = one.name, plate = "green" }, "asks you to join!", if phone then 176 else 236)
		sideButton(face, "Join", "green", if phone then 84 else 110, if phone then 88 else 118, "Join", function()
			send("CrewAnswer", one.id, true)
		end)
		sideButton(face, "No", "red", if phone then 76 else 104, 6, "No", function()
			send("CrewAnswer", one.id, false)
		end)
	end
	for _, player in others() do
		local why = CrewView.cannotAsk(player)
		local face = add({ userId = player.UserId, name = player.DisplayName, plate = "blue" }, if why then STATUS[why] else "Can join you", if phone then 108 else 146)
		UiKit.setButton(sideButton(face, "Invite", "green", if phone then 96 else 130, 6, "Ask", function()
			send("CrewInvite", player.UserId)
		end), { enabled = why == nil and not asking })
	end
	if order == 0 then
		order += 1
		local label = UiKit.text(list, "Nobody else is here now. Invite your friends to the game!", { name = "Empty", size = if phone then 17 else 22, ink = "muted", wrap = true, box = UDim2.new(1, -4, 0, 70) })
		label.LayoutOrder = order
	end
	list.CanvasPosition = Vector2.new(0, scrolled)
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		scrolled = list.CanvasPosition.Y
	end)
end

---------------------------------------------------------------- drawing
-- What the page shows, but for places and seconds: only when it changes, everything is drawn anew.
local function keyOf(id: string): string
	local parts = { id, tostring(isOff()), tostring(today()) }
	local crew, profile = CrewView.crew(), State.get()
	if id == "crew" then
		for _, one in if crew then crew.members else {} do
			table.insert(parts, `{one.userId}:{one.slot}`)
		end
		if crew then
			table.insert(parts, `{crew.count} {crew.shares[tostring(Players.LocalPlayer.UserId)]}`)
		end
		if profile and profile.crew then
			table.insert(parts, `{profile.crew.paid} {Rewards.preview(profile, CrewRules.REWARD).coins}`)
		end
	else
		table.insert(parts, tostring(asking))
		for _, one in CrewView.invitations() do
			table.insert(parts, "i" .. one.id)
		end
		for _, player in others() do
			table.insert(parts, `{player.UserId}{CrewView.cannotAsk(player)}`)
		end
	end
	return table.concat(parts, "|")
end

function render()
	Ui.setDot("crew", "invitation", #CrewView.invitations() > 0)
	local page = shown
	if not page then
		return
	end
	local key = keyOf(page.id)
	if key ~= drawn then
		drawn = key
		page.refresh = nil
		UiKit.clear(page.body)
		if page.id == "crew" then
			drawCrew(page.body)
		else
			drawInvite(page.body)
		end
	elseif page.refresh then
		page.refresh()
	end
end

local function page(id: string, title: string, art: string, order: number)
	Ui.addPage("Crew", {
		id = id, title = title, art = art, order = order,
		show = function(body)
			shown = { id = id, body = body }
			drawn = ""
			render()
		end,
		hide = function()
			shown = nil
		end,
	})
end

---------------------------------------------------------------- an invitation
local function onInvitations()
	for _, one in CrewView.invitations() do
		if not told[one.id] then
			told[one.id] = true
			Ui.banner({
				title = "Join a crew?", text = `{one.name} asks you to join.`, short = one.name, color = "magenta", art = ART,
				endsAt = now() + one.ends - os.clock(), action = "Join", onAction = function()
					send("CrewAnswer", one.id, true)
				end,
				over = function()
					for _, open in CrewView.invitations() do
						if open.id == one.id then
							return false
						end
					end
					return true
				end,
			})
		end
	end
end

---------------------------------------------------------------- the prompt at a player who is near
local function refreshPrompt(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or player == Players.LocalPlayer then
		return
	end
	local prompt = root:FindFirstChild("CrewPrompt") :: ProximityPrompt?
	if not prompt then
		local new = Instance.new("ProximityPrompt")
		new.Name = "CrewPrompt"
		new.ObjectText = player.DisplayName
		new.ActionText = "Invite to crew"
		new.MaxActivationDistance = CrewRules.NEAR
		new.HoldDuration = 0
		new.RequiresLineOfSight = false
		new.KeyboardKeyCode = Enum.KeyCode.G
		new.UIOffset = Vector2.new(0, 84) -- below "Trade" at the same player
		new.Parent = root
		prompt = new
	end
	(prompt :: ProximityPrompt).Enabled = CrewView.cannotAsk(player) == nil
end

local function refreshPrompts()
	for _, player in Players:GetPlayers() do
		refreshPrompt(player)
	end
end

local function watch(player: Player)
	if player == Players.LocalPlayer then
		return
	end
	local function look()
		refreshPrompt(player)
		render()
	end
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		refreshPrompt(player)
	end)
	player:GetAttributeChangedSignal("Crew"):Connect(look)
	look()
end

---------------------------------------------------------------- start
function CrewUi.toggle()
	if window.isOpen() then
		window.close()
	else
		window.setPage(if #CrewView.invitations() > 0 then "invite" else "crew")
		window.open()
	end
end

function CrewUi.start()
	window = Ui.window("Crew", { title = "Crew", art = ART, w = 820, h = 510, phone = {}, tabs = true })
	page("crew", "Crew", ART, 1)
	page("invite", "Invite", "star", 2)
	Ui.hudButton("crew", "Crew", CrewUi.toggle)
	CrewView.onChange(function()
		onInvitations()
		refreshPrompts()
		render()
	end)
	State.onChange(function()
		render()
	end)
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function()
		task.defer(render)
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerer)
		if prompt.Name ~= "CrewPrompt" or (triggerer and triggerer ~= Players.LocalPlayer) then
			return
		end
		local target = Players:GetPlayerFromCharacter((prompt.Parent and prompt.Parent.Parent) :: any)
		if target then
			send("CrewInvite", target.UserId)
		end
	end)
	-- the places, the seconds of a button, an invitation that ends
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, message = pcall(render)
			if not ok then
				warn("CrewUi: " .. tostring(message))
			end
		end
	end)
end

return CrewUi

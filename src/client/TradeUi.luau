-- Trading: a "Trade" prompt on other players, the request, and the trade window. The server decides everything;
-- here a changed offer has to be seen: the band turns red, the buttons wait a second, what is new is marked.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local StoreUi = require(script.Parent.StoreUi)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiGrid = require(script.Parent.UiGrid)
local UiKit = require(script.Parent.UiKit)
local LimitNote = require(script.Parent.LimitNote)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local PROMPT_DISTANCE = 15
local SLOTS = Catalog.constants.tradeMaxItems
local COLS = 3
local ALERT_SECONDS = 1 -- red band, and Ready and Confirm wait
local ANSWER_SECONDS = 1 -- the server says nothing when it refuses a press
local NOT_ALLOWED = "Trading is not available for your account."
local LEFT = Enum.TextXAlignment.Left
local CENTER = Vector2.new(0.5, 0.5)
local MIDDLE = UDim2.fromScale(0.5, 0.5)

local REASONS = { equipped = "Equipped", displayed = "On display" } -- all others: "No trade"
local SHORT = { ancient_shard = "Anc. Shard", ancient_magma = "Anc. Magma" } -- where the name has one line
local ORDER = { common = 1, rare = 2, legendary = 3, mythical = 4, exclusive = 5 }

type Item = { kind: string, id: string, wingType: string?, auraType: string?, mutation: string?, stars: number? }
type Band = { frame: Frame, face: Frame, setColor: (string) -> (), label: TextLabel }
type Side = { grid: Frame, cell: Vector2, step: Vector2, drawn: { [number]: string }, setColor: (string) -> (), tag: Frame?, state: string?, head: Frame }
type Shown = {
	large: boolean, body: Frame, mine: Side, theirs: Side, band: Band, main: TextButton, back: TextButton,
	offers: Frame, sheet: GuiObject, list: any, cell: Vector2,
}

local TradeUi = {}

local snapshot: any = nil -- the last TradeState while a trade or a request is on
local window: any = nil
local shown: Shown? = nil
local sheetOpen = false -- phone: your wings lie over the offers
local settling = false -- just closed: the second tap on Done must not be one on Ready
local closingFromServer = false
local left = false -- the player closed the window: whatever is still on its way does not open it again

local alert: string? = nil -- what the red band says
local alertToken = 0
local unseen = false -- they changed the offer, and Ready was not pressed since
local fresh: { [string]: boolean } = {} -- the things of their offer that are marked while unseen, see notice
local known: { Item }? = nil -- their offer as the player last accepted it with Ready, or was alarmed about it
local asked: string? = nil -- "ready", "back" or "confirm": pressed, and not yet answered
local askToken = 0

local render: () -> ()

local function send(...: any)
	local args = table.pack(...)
	local ok = pcall(function()
		Remotes.event("Trade"):FireServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		Ui.notify("Something went wrong. Try again.", "bad")
	end
end

-- The head of a player, as Roblox draws it.
local function headPicture(parent: Instance, userId: number, props: any)
	local plate = UiKit.plate(parent, "white", { name = "Head", size = props.size, position = props.position, corner = props.corner or 14, stroke = props.stroke or 4, lip = 0, gloss = false })
	local image = Instance.new("ImageLabel")
	image.Name = "Photo"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
	image.ZIndex = 2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, props.corner or 14)
	corner.Parent = image
	image.Parent = plate.face
end

---------------------------------------------------------------- the request
local requestRoot: Frame? = nil
local requestBox: Frame? = nil
local requestBar: any = nil

local function drawRequest()
	local root, box = requestRoot :: Frame, requestBox :: Frame
	local on = snapshot ~= nil and snapshot.phase == "requested"
	root.Visible = on
	UiKit.clear(box)
	requestBar = nil
	local at = Ui.box("request")
	Toasts.setRequest(on and at ~= nil)
	if not on or not at then
		return
	end
	local phone = Ui.view().kind == "phone"
	local plate = UiKit.plate(box, "blue", { name = "Request", corner = if phone then 12 else 18, stroke = if phone then 3 else 5, lip = if phone then 5 else 9, rays = true })
	local face = plate.face
	local pad = if phone then 6 else 12
	local side = if phone then 58 else 96
	local x = pad
	if at.w >= 340 then
		headPicture(face, snapshot.partnerUserId or 0, { size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(pad, pad), corner = if phone then 10 else 16, stroke = if phone then 3 else 4 })
		x += side + pad
	end
	local wide = at.w - x - pad
	-- the name may be long: it is cut off, never what it is about
	local words = if snapshot.incoming then "wants to trade" else "Waiting for an answer"
	local name = { name = "Partner", font = "body", light = "number", fit = true, align = LEFT }
	local about = { name = "About", font = "body", light = "text", fit = true, align = LEFT }
	if phone then
		local need = math.ceil(Ui.textBounds(words, "body", 16).X) + 6
		if snapshot.incoming or wide - need >= 90 then
			name.size, name.box, name.position = 18, UDim2.fromOffset(wide - need - 4, 22), UDim2.fromOffset(x, 3)
			about.size, about.box, about.position = 16, UDim2.fromOffset(need, 22), UDim2.fromOffset(x + wide - need, 3)
			UiKit.text(face, snapshot.partnerName, name)
		else
			about.size, about.box, about.position = 16, UDim2.fromOffset(wide, 22), UDim2.fromOffset(x, 3)
		end
	else
		name.size, name.box, name.position = 26, UDim2.fromOffset(wide, 32), UDim2.fromOffset(x, 8)
		about.size, about.box, about.position = 20, UDim2.fromOffset(wide, 24), UDim2.fromOffset(x, 39)
		UiKit.text(face, snapshot.partnerName, name)
	end
	UiKit.text(face, words, about)
	local high, gap = if phone then 48 else 60, if phone then 8 else 12
	local y = if phone then 26 else 68
	local each = math.min((wide - gap) / 2, 200)
	local function button(id: string, text: string, color: string, left: number, w: number, onClick: () -> ())
		UiKit.button(face, {
			name = id, text = text, color = color, size = UDim2.fromOffset(w, high), position = UDim2.fromOffset(left, y),
			textSize = if phone then 22 else 30, corner = if phone then 11 else 14, onClick = onClick,
		})
	end
	if snapshot.incoming then
		button("Accept", "Accept", "green", x, each, function()
			send("answer", true)
		end)
		button("No", "No", "red", x + each + gap, each, function()
			send("answer", false)
		end)
	else
		button("Cancel", "Cancel", "red", x, math.min(wide, 200), function()
			send("cancel")
		end)
	end
	local thick = if phone then 6 else 14
	requestBar = UiKit.bar(face, "gold", {
		name = "Time", size = UDim2.new(1, -2 * pad, 0, thick), position = UDim2.new(0, pad, 1, -thick - (if phone then 4 else 8)),
		corner = thick // 2, stroke = if phone then 2 else 3,
	})
end

---------------------------------------------------------------- one thing that is traded
local function keyOf(item: Item): string
	return item.kind .. ":" .. item.id
end

-- Everything about it that has a value; another look is another thing.
local function lookOf(item: Item): string
	return table.concat({ tostring(item.wingType or item.auraType), tostring(item.mutation or "normal"), tostring(item.stars or 0) }, "|")
end

-- Name, short name, rarity, what it does to Coins.
local function describe(item: Item): (string, string, string, number?)
	if item.kind == "aura" then
		local aura = Catalog.auras[item.auraType]
		if not aura then
			return "Unknown", "Unknown", "common", nil
		end
		return aura.name, aura.name, aura.tier, aura.coinMult
	end
	local wing = Catalog.wings[item.wingType]
	if not wing then
		return "Unknown", "Unknown", "common", nil
	end
	local name = string.gsub(wing.name, " Wings$", "")
	return name, SHORT[item.wingType] or name, wing.rarity, Rules.wingStats(item).coinMult
end

-- What does not count yet of a wing that they would get: "Phoenix: Full Coins from the Volcanic Planet on".
local function limitOf(item: Item): string?
	local note = if item.kind == "wing" and Catalog.wings[item.wingType] then LimitNote.of(item) else nil
	if not note then
		return nil
	end
	local _, short = describe(item)
	return short .. ": " .. note
end

--[[ A thing with picture, stars, Coins, name and mutation: all that makes it worth something.
props: size (Vector2), position, large, limited (its Coins do not count in full yet), new (true: marked as new), cover (words over it, dark), tick, onClick. ]]
local function drawItem(parent: Instance, item: Item, props: any): TextButton
	local size: Vector2, large = props.size, props.large
	local name, short, rarity, mult = describe(item)
	local gui = Instance.new("TextButton")
	gui.Name = "Item"
	gui.BackgroundTransparency = 1
	gui.BorderSizePixel = 0
	gui.AutoButtonColor = false
	gui.Text = ""
	gui.Size = UDim2.fromOffset(size.X, size.Y)
	gui.Position = props.position or UDim2.new()
	gui.Active = props.onClick ~= nil
	local lip = if large then 6 else 3
	local face = UiKit.plate(gui, rarity, { corner = if large then 14 else 10, stroke = if large then 4 else 3, lip = lip, rays = true, gloss = false }).face
	local text = if large then 18 else 16
	local line = if large then 22 else 17 -- from one line to the next; a line itself is `tall`
	local tall = math.ceil(text * 1.2)
	local wide, high = size.X - 4, size.Y - lip
	local mutation = if item.mutation and item.mutation ~= "normal" then Catalog.mutations[item.mutation] else nil
	local lines = 1
	if Ui.textBounds(name, "body", text).X > wide then
		if large and high - 2 * line - (if mutation then line else 0) >= 48 then
			lines = 2
		else
			name = short
		end
	end
	local foot = lines * line + (if mutation then line else 0) + (if large then 3 else 1)
	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.new(1, -4, 0, high - foot - 2)
	picture.Position = UDim2.fromOffset(2, 2)
	picture.ZIndex = 2
	picture.Parent = face
	if item.kind == "aura" then
		local art = Assets.items[item.auraType]
		if art then
			UiKit.icon(picture, art, { size = UDim2.fromScale(0.86, 0.86), position = MIDDLE, anchor = CENTER, shadow = true })
		end
	elseif Catalog.wings[item.wingType] then
		WingPicture.wing(picture, { wingType = item.wingType :: string, mutation = item.mutation, stars = item.stars })
	end
	UiKit.text(face, name, {
		name = "ItemName", size = text, font = "body", light = "text", fit = true, wrap = lines == 2,
		box = UDim2.new(1, -4, 0, (lines - 1) * line + tall), position = UDim2.new(0, 2, 1, -foot - (if large then 0 else 2)),
	})
	if mutation then
		UiKit.text(face, mutation.name, {
			name = "Mutation", size = text, font = "body", light = "number", fit = true,
			box = UDim2.new(1, -4, 0, tall), position = UDim2.new(0, 2, 1, -tall - (if large then 2 else 0)),
		})
	end
	if mult then
		UiKit.text(face, Format.multiplier(mult), {
			name = "Coins", size = text, font = "body", light = if props.limited then "number" else "text", align = Enum.TextXAlignment.Right, z = 4,
			box = UDim2.new(1, -8, 0, tall), position = UDim2.fromOffset(4, 1),
		})
	end
	local count = item.stars or 0
	if large then
		for i = 1, count do
			UiKit.icon(face, "star", { size = UDim2.fromOffset(18, 18), anchor = Vector2.new(0.5, 1), position = UDim2.new(0.5, (i - (count + 1) / 2) * 19, 0, high - foot), shadow = true, z = 5 }).Name = "Star"
		end
	elseif count > 0 then -- a row of them would hide the small picture
		UiKit.icon(face, "star", { size = UDim2.fromOffset(16, 16), position = UDim2.fromOffset(2, 2), shadow = true, z = 5 }).Name = "Star"
		UiKit.text(face, tostring(count), { name = "Stars", size = text, font = "body", light = "number", align = LEFT, z = 5, box = UDim2.fromOffset(12, tall), position = UDim2.fromOffset(19, 1) })
	end
	if props.cover or props.tick then
		local cover = Instance.new("Frame")
		cover.Name = "Cover"
		cover.BorderSizePixel = 0
		local c = UiTheme.strip.color
		cover.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
		cover.BackgroundTransparency = 1 - UiTheme.strip.alpha
		cover.Size = UDim2.new(1, 0, 0, high - foot)
		cover.ZIndex = 6
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, if large then 14 else 10)
		corner.Parent = cover
		cover.Parent = face
		if props.tick then
			local side = math.min(high - foot - 4, 48)
			UiKit.icon(cover, "check", { size = UDim2.fromOffset(side, side), position = MIDDLE, anchor = CENTER, shadow = true, z = 7 })
		else
			UiKit.text(cover, props.cover, { name = "Reason", size = text, font = "body", light = "text", wrap = true, fit = true, box = UDim2.new(1, -4, 1, 0), position = UDim2.fromOffset(2, 0), z = 7 })
		end
	end
	if props.new then -- a red frame: it covers nothing of what there is to read
		local ring = Instance.new("Frame")
		ring.Name = "New"
		ring.BackgroundTransparency = 1
		ring.Size = UDim2.fromScale(1, 1)
		ring.ZIndex = 8
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, if large then 14 else 10)
		corner.Parent = ring
		local stroke = Instance.new("UIStroke")
		local c = UiTheme.plates.red.bottom
		stroke.Color = Color3.fromRGB(c[1], c[2], c[3])
		stroke.Thickness = if large then 6 else 5
		stroke.Parent = ring
		ring.Parent = gui
	end
	if props.onClick then
		gui.Activated:Connect(function()
			Sounds.play("ui_click")
			props.onClick()
		end)
	end
	gui.Parent = parent
	return gui
end

---------------------------------------------------------------- the two offers
local function drawSide(parent: Instance, title: string, name: string?, large: boolean, x: number, wide: number, high: number): Side
	local plate = UiKit.plate(parent, "blue", {
		name = if name then "Theirs" else "Mine", size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x, 0),
		corner = if large then 16 else 11, stroke = if large then 4 else 3, lip = if large then 6 else 3, rays = true, gloss = false,
	})
	local face = plate.face
	local pad, gap, top = if large then 7 else 5, 4, if large then 52 else 22
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.BackgroundTransparency = 1
	head.Size = UDim2.new(1, -2 * pad, 0, top)
	head.Position = UDim2.fromOffset(pad, 0)
	head.ZIndex = 3
	head.Parent = face
	local size = if large then 26 else 18
	local long = math.ceil(Ui.textBounds(title, "display", size).X) + 6
	UiKit.text(head, title, { name = "Title", size = size, align = LEFT, box = if large then UDim2.fromOffset(long, 32) else UDim2.new(0, long, 1, 0), position = UDim2.new() })
	if name then -- beside the title on a phone, under it elsewhere; the right end is for "Ready"
		UiKit.text(head, name, {
			name = "Partner", size = if large then 18 else 16, font = "body", light = "number", fit = true, align = LEFT,
			box = if large then UDim2.new(1, -126, 0, 22) else UDim2.new(1, -long - 82, 1, 0), position = if large then UDim2.fromOffset(0, 29) else UDim2.fromOffset(long + 4, 0),
		})
	end
	local grid = Instance.new("Frame")
	grid.Name = "Cells"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 1, -top)
	grid.Position = UDim2.fromOffset(0, top)
	grid.ZIndex = 2
	grid.Parent = face
	local lip = if large then 6 else 3
	local cell = Vector2.new((wide - 2 * pad - (COLS - 1) * gap) // COLS, (high - lip - top - (if large then pad else 4) - gap) // 2)
	return { grid = grid, cell = cell, step = cell + Vector2.new(gap, gap), drawn = {}, setColor = plate.setColor, head = head, tag = nil, state = nil }
end

local function setSheet(on: boolean)
	if sheetOpen == on or (on and (alert or snapshot.phase ~= "open")) then
		return
	end
	sheetOpen = on
	if not on then
		settling = true
		task.delay(0.4, function()
			settling = false
			render()
		end)
	end
	render()
end

-- Fills the cells of one offer; those that show the same thing stay.
local function fillSide(now: Shown, side: Side, items: { Item }, own: boolean)
	local pad = if now.large then 7 else 5
	for i = 1, SLOTS do
		local item = items[i]
		local new = item ~= nil and not own and unseen and fresh[keyOf(item)] == true
		local limited = item ~= nil and not own and limitOf(item) ~= nil
		local key = if item then keyOf(item) .. "|" .. lookOf(item) .. tostring(new) .. tostring(limited) else ""
		if side.drawn[i] ~= key then
			side.drawn[i] = key
			local name = "Cell" .. i
			local old = side.grid:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			local position = UDim2.fromOffset(pad + (i - 1) % COLS * side.step.X, (i - 1) // COLS * side.step.Y)
			if item then
				drawItem(side.grid, item, {
					size = side.cell, position = position, large = now.large, new = new, limited = limited,
					onClick = if own then function()
						send("offer", item.kind, item.id, false)
					end else nil,
				}).Name = name
			else
				local empty = Instance.new("TextButton")
				empty.Name = name
				empty.AutoButtonColor = false
				empty.BorderSizePixel = 0
				empty.Text = ""
				local c = UiTheme.strip.color
				empty.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
				empty.BackgroundTransparency = 1 - UiTheme.strip.alpha / 2
				empty.Size = UDim2.fromOffset(side.cell.X, side.cell.Y)
				empty.Position = position
				empty.Active = own and not now.large
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, if now.large then 14 else 10)
				corner.Parent = empty
				if empty.Active then -- a phone has no list beside the offers
					UiKit.text(empty, "+", { size = 34 }).TextTransparency = 0.4
					empty.Activated:Connect(function()
						Sounds.play("ui_click")
						setSheet(true)
					end)
				end
				empty.Parent = side.grid
			end
		end
	end
end

local function markSide(now: Shown, side: Side, ready: boolean, confirmed: boolean)
	local state = if confirmed then "Said yes" elseif ready then "Ready" else ""
	if side.state ~= state then
		side.state = state
		side.setColor(if state == "" then "blue" else "green")
		if side.tag then
			side.tag:Destroy()
			side.tag = nil
		end
		if state ~= "" then
			side.tag = UiKit.tag(side.head, state, "gold", {
				size = if now.large then 20 else 16, anchor = Vector2.new(1, 0.5), position = UDim2.new(1, 0, 0.5, 0), height = if now.large then 34 else 24,
			})
		end
	end
end

---------------------------------------------------------------- your things
local AURAS_STAY = "Auras can't be traded"

-- For somebody who has auras and would look for them in the list.
local function missesAuras(): boolean
	local profile = State.get()
	return not Catalog.constants.aurasTradeable and profile ~= nil and #profile.auras > 0
end

local function fillList(now: Shown, profile: any)
	local offered = {}
	for _, item in snapshot.mine do
		offered[keyOf(item)] = true
	end
	local all = {}
	local function add(kind: string, thing: any)
		local item: Item = { kind = kind, id = thing.id, wingType = thing.wingType, auraType = thing.auraType, mutation = thing.mutation, stars = thing.stars }
		local ok, reason = Rules.tradable(profile, kind, thing.id)
		local _, _, rarity, mult = describe(item)
		table.insert(all, {
			item = item, blocked = if ok then nil else REASONS[reason] or "No trade",
			-- what can be traded first, wings before auras, the best before the rest
			rank = (if ok then 0 else 1e6) + (if kind == "wing" then 0 else 1e5) - (ORDER[rarity] or 0) * 1e3, mult = mult or 0,
		})
	end
	for _, wing in profile.wings do
		add("wing", wing)
	end
	for _, aura in if Catalog.constants.aurasTradeable then profile.auras else {} do
		add("aura", aura)
	end
	table.sort(all, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.mult ~= b.mult then
			return a.mult > b.mult
		end
		return a.item.id < b.item.id
	end)
	local items = {}
	for _, one in all do
		local item, blocked = one.item, one.blocked
		local on = offered[keyOf(item)] == true
		table.insert(items, {
			id = keyOf(item),
			key = lookOf(item) .. "|" .. tostring(on) .. "|" .. tostring(blocked),
			draw = function(tile: Frame)
				drawItem(tile, item, {
					size = now.cell, large = now.large, tick = on, cover = if on then nil else blocked,
					onClick = if on or not blocked then function()
						send("offer", item.kind, item.id, not on)
					end else nil,
				})
			end,
		})
	end
	now.list.set(items)
end

---------------------------------------------------------------- band and buttons
local LENT = "A friend's wings don't raise chests and rewards." -- Economy.withoutLoans

-- What the band says, and its colour. Red: something was taken back or is wrong.
local function bandState(): (string, string)
	local s = snapshot
	local agreed = s.phase == "countdown" or s.phase == "confirm"
	if alert then
		return alert, "red"
	elseif s.phase == "saving" then
		return "Trading...", "night"
	elseif agreed and #s.theirs == 0 then
		return if s.myConfirmed then "You get nothing back! Waiting" else "You get nothing back!", "red"
	elseif s.phase == "confirm" and s.myConfirmed then
		return "Waiting for their yes", "sky"
	elseif agreed then
		return if unseen then "They changed it: look again!" else "Both ready: check again", "gold"
	elseif unseen then
		return "They changed it: look again!", "gold"
	elseif s.myReady then
		return "You are ready. Waiting", "sky"
	elseif s.theirReady then
		return "They are ready. Are you?", "green"
	elseif sheetOpen and missesAuras() then -- a phone's list has no line of its own
		return AURAS_STAY, "sky"
	end
	for _, item in s.theirs do
		local limit = limitOf(item)
		if limit then
			return limit, "sky"
		end
	end
	if #s.theirs > 0 and shown and not shown.line then
		return LENT, "sky"
	end
	return "Choose", "sky"
end

local function renderBar(now: Shown)
	local s = snapshot
	local text, color = bandState()
	now.band.setColor(color)
	if now.band.label.Text ~= text then
		now.band.label.Text = text
	end
	-- Back stands beside, never where Ready and Confirm are
	local canGoBack = s.myReady and s.phase ~= "saving"
	if now.large then
		UiKit.setButton(now.back, { enabled = canGoBack and asked ~= "back" })
	else
		now.back.Visible = not sheetOpen
		UiKit.setButton(now.back, if canGoBack then { enabled = asked ~= "back", text = "Back", color = "red" } else { enabled = s.phase == "open" and not alert, text = "Add", color = "blue" })
	end
	local main = now.main
	if sheetOpen then
		UiKit.setButton(main, { enabled = true, text = "Done", color = "blue" })
	elseif s.phase == "saving" or asked == "ready" or asked == "confirm" then
		UiKit.setButton(main, { busy = true })
	elseif s.phase == "countdown" then
		local left = math.max(1, math.ceil((s.countdownEndsAt or 0) - workspace:GetServerTimeNow()))
		UiKit.setButton(main, { busy = false, enabled = false, text = "Wait " .. left })
	elseif s.phase == "confirm" and not s.myConfirmed then
		UiKit.setButton(main, { busy = false, enabled = not alert, text = "Confirm", color = "green" })
	elseif s.myReady then
		UiKit.setButton(main, { busy = false, enabled = false, text = "Waiting" })
	else
		UiKit.setButton(main, { busy = false, enabled = not alert and not settling and #s.mine + #s.theirs > 0, text = "Ready", color = "green" })
	end
end

-- Waits for the answer to a press, and gives up when there is none.
local function ask(what: string, ...: any)
	askToken += 1
	local token = askToken
	asked = what
	send(...)
	render()
	task.delay(ANSWER_SECONDS, function()
		if token == askToken and asked then
			asked = nil
			render()
		end
	end)
end

local function pressMain()
	if sheetOpen then
		setSheet(false)
	elseif snapshot and snapshot.phase == "confirm" then -- for the offers that are shown now, see Trade on the server
		ask("confirm", "confirm", snapshot.revision)
	elseif snapshot and snapshot.phase == "open" then
		unseen, known = false, snapshot.theirs
		table.clear(fresh)
		ask("ready", "ready", true, snapshot.revision)
	end
end

local function pressBack()
	if snapshot and snapshot.myReady then
		ask("back", "ready", false)
	elseif not (shown and shown.large) then
		setSheet(true)
	end
end

function render()
	local now, profile = shown, State.get()
	if not now or not snapshot or snapshot.phase == "requested" then
		return
	end
	now.offers.Visible = now.large or not sheetOpen
	now.sheet.Visible = now.large or sheetOpen
	fillSide(now, now.mine, snapshot.mine, true)
	fillSide(now, now.theirs, snapshot.theirs, false)
	markSide(now, now.mine, snapshot.myReady, snapshot.myConfirmed)
	markSide(now, now.theirs, snapshot.theirReady, snapshot.theirConfirmed)
	if profile and now.sheet.Visible then
		fillList(now, profile)
	end
	renderBar(now)
end

---------------------------------------------------------------- the window
local function draw(body: Frame)
	local large = Ui.view().kind ~= "phone"
	local room = StoreUi.room(body)
	local pad, gap = if large then 10 else 4, if large then 10 else 5
	local listWide = if large then math.clamp(room.X - 2 * 330 - 2 * pad - 2 * gap, 232, 360) else 0
	local offersWide = if large then math.min(room.X - listWide - 2 * pad - gap, 2 * 330 + gap) else room.X - 2 * pad
	local buttonHigh, bandHigh = if large then 64 else 52, if large then 48 else 52
	local offersHigh = room.Y - 2 * pad - buttonHigh - gap - (if large then bandHigh + gap else 0)
	local lineHigh = if large and offersHigh >= 300 then 24 else 0 -- in lower windows the things need the room
	offersHigh -= lineHigh

	local offers = Instance.new("Frame")
	offers.Name = "Offers"
	offers.BackgroundTransparency = 1
	offers.Size = UDim2.fromOffset(offersWide, offersHigh)
	offers.Position = UDim2.fromOffset(pad, pad)
	offers.Parent = body
	local each = (offersWide - gap) // 2
	local mine = drawSide(offers, "You give", nil, large, 0, each, offersHigh)
	local theirs = drawSide(offers, "You get", snapshot.partnerName, large, each + gap, each, offersHigh)

	local y = room.Y - pad - buttonHigh
	local backWide, mainWide = if large then 190 else 100, if large then offersWide - 190 - gap else 150
	local back = UiKit.button(body, {
		name = "Back", text = if large then "Go back" else "Add", color = if large then "red" else "blue", textSize = if large then 28 else 22,
		size = UDim2.fromOffset(backWide, buttonHigh), position = UDim2.fromOffset(pad, y), onClick = pressBack,
	})
	local main = UiKit.button(body, {
		name = "Main", text = "Ready", color = "green", textSize = if large then 36 else 24,
		size = UDim2.fromOffset(mainWide, buttonHigh), position = UDim2.fromOffset(pad + offersWide - mainWide, y), onClick = pressMain,
	})
	local plate = UiKit.plate(body, "sky", {
		name = "Band", corner = 12, stroke = 4, lip = if large then 6 else 5, gloss = false,
		size = if large then UDim2.fromOffset(offersWide, bandHigh) else UDim2.fromOffset(offersWide - backWide - mainWide - 2 * gap, bandHigh),
		position = if large then UDim2.fromOffset(pad, y - gap - bandHigh) else UDim2.fromOffset(pad + backWide + gap, y),
	})
	local label = UiKit.text(plate.face, "", { name = "BandText", size = if large then 24 else 20, fit = true, wrap = not large, box = UDim2.new(1, -12, 1, 0), position = UDim2.fromOffset(6, 0) })

	if lineHigh > 0 then
		UiKit.text(body, LENT, {
			name = "Lent", size = 18, font = "body", ink = "muted", fit = true,
			box = UDim2.fromOffset(offersWide, lineHigh), position = UDim2.fromOffset(pad, y - gap - bandHigh - lineHigh - gap / 2),
		})
	end

	-- your things: beside the offers, on a phone over them
	local sheet: GuiObject
	local listAt, listHigh, wide
	if large then
		local column = Instance.new("Frame")
		column.BackgroundTransparency = 1
		column.Size = UDim2.fromOffset(room.X - offersWide - 2 * pad - gap, room.Y - pad)
		column.Position = UDim2.fromOffset(pad + offersWide + gap, pad)
		column.Parent = body
		UiKit.text(column, "Tap to give", { name = "Hint", size = 24, ink = "accent", box = UDim2.new(1, 0, 0, 30) })
		local headHigh = 30
		if missesAuras() then
			UiKit.text(column, AURAS_STAY, { name = "AurasStay", size = 18, font = "body", ink = "muted", fit = true, box = UDim2.new(1, 0, 0, 24), position = UDim2.fromOffset(0, headHigh) })
			headHigh += 26
		end
		sheet, listAt, listHigh, wide = column, headHigh, room.Y - pad - headHigh, column.Size.X.Offset
	else
		local own = UiKit.plate(body, "white", { size = UDim2.fromOffset(offersWide, offersHigh), position = UDim2.fromOffset(pad, pad), corner = 11, stroke = 3, lip = 4, gloss = false })
		sheet, listAt, listHigh, wide = own.frame, 0, offersHigh - 4, offersWide
	end
	sheet.Name = "Yours"
	local step = if large then 8 else 6
	local inner = wide - 24 - (if large then 12 else 8) + step
	local cols = math.max(1, inner // 98)
	local cell = Vector2.new(inner // cols - step, if large then math.min(theirs.cell.Y, 128) else 72)
	local list = UiGrid.new(if large then sheet else sheet:FindFirstChild("Face") :: GuiObject, {
		tile = cell, step = cell + Vector2.new(step, step), empty = "Nothing to trade yet",
		position = UDim2.fromOffset(0, listAt), size = UDim2.new(1, 0, 0, listHigh),
	})
	shown = {
		large = large, line = lineHigh > 0, body = body, mine = mine, theirs = theirs, back = back, main = main, offers = offers, sheet = sheet, list = list, cell = cell,
		band = { frame = plate.frame, face = plate.face, setColor = plate.setColor, label = label },
	}
	render()
end

---------------------------------------------------------------- what the server says
-- What is new or other in `after`, and what of `before` is gone or other.
local function compare(before: { Item }, after: { Item }): ({ Item }, { Item })
	local was, new, lost = {}, {}, {}
	for _, item in before do
		was[keyOf(item)] = item
	end
	for _, item in after do
		local key = keyOf(item)
		local old = was[key]
		if not old or lookOf(old) ~= lookOf(item) then
			table.insert(new, item)
		else
			was[key] = nil
		end
	end
	for _, item in was do
		table.insert(lost, item)
	end
	return new, lost
end

local function raise(text: string)
	alertToken += 1
	local token = alertToken
	alert = text
	setSheet(false) -- the offers must be seen
	Sounds.play("purchase_error")
	if shown then
		UiKit.pop(shown.band.frame, 0.9, 0.25)
	end
	task.delay(ALERT_SECONDS, function()
		if token == alertToken then
			alert = nil
			render()
		end
	end)
end

-- Compares the offers themselves, not the Ready marks: a snapshot can bring a change and a new phase at once.
local function notice(old: any, new: any)
	local pressed = asked
	local ready = old.myReady or old.theirReady or pressed == "ready"
	local added, lost = compare(old.theirs, new.theirs)
	if #lost > 0 or (#added > 0 and (ready or unseen)) then
		-- Marked is what came since the offer the player knows, also what came without an alarm. Who has not
		-- accepted anything yet knows the offer as it was just now.
		for _, item in (compare(known or old.theirs, new.theirs)) do
			fresh[keyOf(item)] = true
		end
		-- and what could be taken for the thing that went: a worse one may have been beside the good one all the time
		for _, gone in lost do
			for _, item in new.theirs do
				if item.kind == gone.kind and item.wingType == gone.wingType and item.auraType == gone.auraType then
					fresh[keyOf(item)] = true
				end
			end
		end
		unseen, known = true, new.theirs
		raise("They changed the offer!")
		return
	end
	local mine, gone = compare(old.mine, new.mine)
	if #mine + #gone > 0 and ready then
		raise("You changed the offer!")
	elseif old.myReady and not new.myReady and pressed ~= "back" then
		raise(if new.revision ~= old.revision then "The offer changed!" else "They are not ready!")
	end
end

local function forget()
	alertToken += 1
	askToken += 1
	alert, asked, unseen, sheetOpen, known = nil, nil, false, false, nil
	table.clear(fresh)
end

local function closeWindow()
	if window.isOpen() then
		closingFromServer = true
		window.close()
		closingFromServer = false
	end
end

local function onSnapshot(new: any)
	if typeof(new) ~= "table" then
		return
	end
	local old, phase = snapshot, new.phase
	if phase == "done" or phase == "cancelled" or phase == "requested" then
		left = false
	elseif left then
		return
	end
	if phase == "done" or phase == "cancelled" then
		snapshot = nil
		forget()
		drawRequest()
		closeWindow()
		if phase == "done" then
			Sounds.play("purchase_success")
		end
		if new.reason then
			Ui.notify(new.reason, if phase == "done" then "good" else "bad")
		end
		return
	end
	snapshot = new
	if phase == "requested" then
		forget()
		closeWindow()
		drawRequest()
		return
	end
	if old and old.phase ~= "requested" then
		notice(old, new)
		-- the answer to what was pressed; another change may come before it
		if alert or new.revision ~= old.revision or (asked == "ready" and new.myReady) or (asked == "back" and not new.myReady) or (asked == "confirm" and (new.myConfirmed or phase ~= "confirm")) then
			asked = nil
		end
	else
		forget()
	end
	if phase ~= "open" then
		sheetOpen = false
	end
	drawRequest()
	if window.isOpen() then
		render()
	else
		window.open()
	end
end

-- The time bar of a request and the seconds before Confirm.
local function tick()
	if not snapshot then
		return
	elseif snapshot.phase == "requested" then
		if requestBar and snapshot.requestEndsAt then
			requestBar.set((snapshot.requestEndsAt - workspace:GetServerTimeNow()) / Catalog.constants.tradeRequestSeconds)
		end
	elseif snapshot.phase == "countdown" and shown then
		renderBar(shown)
	end
end

---------------------------------------------------------------- prompts on other players
-- Set by the server's Policy service; nil or false means restricted.
local function mayTrade(): boolean
	return Players.LocalPlayer:GetAttribute("PaidTradingAllowed") == true
end

local function ensurePrompt(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local prompt = root:FindFirstChild("TradePrompt") :: ProximityPrompt?
	if prompt == nil then
		local new = Instance.new("ProximityPrompt")
		new.Name = "TradePrompt"
		new.ObjectText = player.DisplayName
		new.MaxActivationDistance = PROMPT_DISTANCE
		new.HoldDuration = 0
		new.RequiresLineOfSight = false
		new.KeyboardKeyCode = Enum.KeyCode.T
		new.Parent = root
		prompt = new
	end
	-- a restricted player keeps a prompt that says why it will not work
	local own = prompt :: ProximityPrompt
	own.ActionText = if mayTrade() then "Trade" else "Trading unavailable"
	own.Enabled = snapshot == nil
end

local function refreshPrompts()
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer then
			ensurePrompt(player)
		end
	end
end

local function onPrompt(prompt: ProximityPrompt, triggerer: Player)
	if triggerer ~= Players.LocalPlayer or prompt.Name ~= "TradePrompt" or snapshot ~= nil then
		return
	end
	if not mayTrade() then
		Ui.notify(NOT_ALLOWED, "bad")
		return
	end
	local target = Players:GetPlayerFromCharacter((prompt.Parent and prompt.Parent.Parent) :: any)
	if target and target ~= triggerer then
		send("request", target.UserId)
	end
end

function TradeUi.start()
	local state = Remotes.event("TradeState")
	window = Ui.window("Trade", { title = "Trade", art = "trade" })
	Ui.addPage("Trade", {
		id = "trade", title = "Trade", art = "trade", order = 1,
		show = function(body)
			if snapshot and snapshot.phase ~= "requested" then
				draw(body)
			end
		end,
		hide = function()
			shown = nil
		end,
	})
	window.onClose(function()
		-- the player closed the window (X or another window): that cancels the trade
		if not closingFromServer and snapshot ~= nil then
			left = true
			send("cancel")
		end
	end)
	local root = Ui.layer("TradeRequest", 30)
	local box = Instance.new("Frame")
	box.Name = "Toast"
	box.BackgroundTransparency = 1
	box.Active = true -- taps must not reach what is underneath
	box.Parent = root
	requestRoot, requestBox = root, box
	Ui.place(box, "request")
	Ui.onLayout(drawRequest)
	state.OnClientEvent:Connect(onSnapshot)
	State.onChange(function()
		render()
	end)
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	RunService.Heartbeat:Connect(tick)
	task.spawn(function()
		while true do
			pcall(refreshPrompts)
			task.wait(1)
		end
	end)
end

return TradeUi

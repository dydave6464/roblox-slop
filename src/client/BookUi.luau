-- The page "Book" of the window "My Wings": what is found and the next reward on top, one button for each family,
-- its wings as tiles (dark until found) with a dot for each mutation, and beside them where the missing ones are.
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Inventory = require(script.Parent.Inventory)
local WingPicture = require(script.Parent.WingPicture)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Bonus = require(Shared:WaitForChild("Bonus"))
local Book = require(Shared:WaitForChild("Book"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local PROFILE_LIMIT = 1 -- seconds "Claim" waits for the profile after a success; it comes within 0.1 s
local WINDOW = "Wings"
local LEFT, CENTER = Enum.TextXAlignment.Left, Vector2.new(0.5, 0.5)

-- what one entry gives, and all mutations of a wing on top of theirs: asked from the rules, not typed in
local ENTRY = Bonus.book({ book = { [Bonus.bookKey("fire", "normal")] = true } })
local COMPLETE
do
	local whole = {}
	for _, mutation in Catalog.mutationOrder do
		whole[Bonus.bookKey("fire", mutation)] = true
	end
	COMPLETE = Bonus.book({ book = whole }) - #Catalog.mutationOrder * ENTRY
end

local BookUi = {}

-- the page on screen, and keys of what it shows
local page: any = nil
local family = "sky"
local selected: string? = nil -- a wing type
local claiming = false
local awaited: {}? = nil -- the server said yes; the profile that shows it is still on its way

local REASONS = {
	locked = "Find more wings first.",
	claimed = "You have this reward already.",
	inventory_full = "Make room first. The reward stays here.",
	no_profile = "Your data is still loading. Try again in a moment.",
	cooldown = "Wait a moment, then try again.",
	error = "Something went wrong. Try again.",
}

local function colorOf(mutation: string): string
	return (UiTheme.mutation :: any)[mutation] or "steel"
end

local function percent(part: number): string
	return "+" .. math.floor(part * 100 + 0.5) .. " %"
end

-- The reward to show: the first that waits, else the next one. nil: all are taken.
local function nextStep(profile): (any, boolean)
	for _, state in { "ready", "locked" } do
		for _, step in Book.steps do
			if Book.stepState(profile, step.entries) == state then
				return step, state == "ready"
			end
		end
	end
	return nil, false
end

-- What a reward holds, as pictures with a number or a word: { art, short, long }.
local function goods(given): { { art: string, short: string, long: string } }
	local out = {}
	local function add(art: string, short: string, long: string)
		table.insert(out, { art = art, short = short, long = short .. " " .. long })
	end
	if given.coins then
		add("coins", Format.short(given.coins), "Coins")
	end
	if given.auraPoints then
		add("aura", Format.short(given.auraPoints), "Aura points")
	end
	if given.fragments then
		add(Assets.items[Catalog.planets[given.planetId].ancientWing], Format.short(given.fragments), "fragments")
	end
	if given.trail then
		table.insert(out, { art = "fly", short = "Trail", long = "Wing trail" })
	end
	return out
end

local function claim(entries: number)
	if claiming then
		return
	end
	claiming = true
	BookUi.render()
	task.spawn(function()
		local ok, given, reason = pcall(Remotes.ask, "BookClaim", entries)
		if ok and given then
			-- until the profile is here the button would offer the same reward again
			local token = {}
			awaited = token
			task.delay(PROFILE_LIMIT, function()
				if awaited == token then
					awaited, claiming = nil, false
					BookUi.render()
				end
			end)
			Sounds.play("reward_rare")
			Ui.notify("Book reward: " .. Rewards.text(given), "good")
		else
			claiming = false
			Ui.notify((if ok then REASONS[reason] else REASONS.error) or "That did not work.", "bad")
		end
		BookUi.render()
	end)
end

---------------------------------------------------------------- what is found, and the next reward
-- "23 found: +28 % Coins"; below it a bar to the next reward and what that is; "Claim" when it waits.
local function drawTop(profile)
	local phone, w, h = page.phone, page.topW, page.topH
	UiKit.clear(page.top)
	page.claim = nil
	local plate = UiKit.plate(page.top, "night", { corner = if phone then 11 else 16, stroke = if phone then 3 else 4, lip = if phone then 4 else 7, gloss = false })
	local face = plate.face
	local found = Bonus.bookCount(profile)
	local step, ready = nextStep(profile)
	local soon = step ~= nil and step.entries > Book.total() -- there are not so many wings in this version
	local pad, inner = if phone then 8 else 14, h - (if phone then 4 else 7)
	local size, icon = if phone then 16 else 22, if phone then 20 else 32
	local free = w - 2 * pad
	if ready then
		local wide, high = if phone then 96 else 170, if phone then 48 else 58
		free -= wide + pad
		-- on a phone it stands a little over the edges of the strip: a finger needs 48
		page.claim = UiKit.button(face, {
			name = "Claim", text = "Claim", color = "green", size = UDim2.fromOffset(wide, high), textSize = if phone then 22 else 34,
			position = UDim2.fromOffset(w - pad - wide, (inner - high) / 2),
			onClick = function()
				claim(step.entries)
			end,
		})
	end

	local first, line = found .. " found: ", if phone then 20 else 30
	local firstW = math.ceil(Ui.textBounds(first, "display", size).X) + 6
	UiKit.text(face, first, { name = "Found", size = size, align = LEFT, box = UDim2.fromOffset(firstW, line), position = UDim2.fromOffset(pad, if phone then 2 else 6) })
	local bonus, bonusY = percent(Bonus.book(profile)), if phone then 2 else 6
	local full = Ui.textBounds(bonus .. " Coins", "display", size).X <= free - firstW
	local bonusW = if full then free - firstW else math.ceil(Ui.textBounds(bonus, "display", size).X) + 4
	UiKit.text(face, if full then bonus .. " Coins" else bonus, {
		name = "Bonus", size = size, light = "number", align = LEFT, box = UDim2.fromOffset(bonusW, line), position = UDim2.fromOffset(pad + firstW, bonusY),
	})
	-- beside "Claim": the picture of Coins instead of the word, and not even that when much is found
	if not full and firstW + bonusW + line <= free then
		UiKit.icon(face, "coins", { size = UDim2.fromOffset(line, line), position = UDim2.fromOffset(pad + firstW + bonusW, bonusY), shadow = true })
	end
	if not phone and not ready and step and not soon then
		UiKit.text(face, "Next reward", { name = "Next", size = 18, light = "text", align = Enum.TextXAlignment.Right, box = UDim2.fromOffset(150, line), position = UDim2.fromOffset(w - pad - 150, 6) })
	end

	local x, y = pad, if phone then 23 else 39
	if not step or soon then
		UiKit.text(face, if soon then "More wings come with new planets" else "You have every reward of the book!", { name = "Done", size = if phone then 16 else 20, font = "body", light = "text", align = LEFT, box = UDim2.fromOffset(free, icon), position = UDim2.fromOffset(x, y) })
		return
	end
	local given = goods(Rewards.preview(profile, step.reward))
	-- words beside the pictures where there is room for them, else the numbers alone
	local function wide(words: string, own: number): number
		local sum = 0
		for _, good in given do
			sum += icon + 4 + math.ceil(Ui.textBounds((good :: any)[words], "body", own).X) + (if phone then 8 else 16)
		end
		return sum
	end
	local own = if phone then 16 else 20
	local barLeast = if ready then 0 elseif phone then 100 + icon else 200 + icon -- with the arrow
	local words = if wide("long", own) + barLeast <= free then "long" else "short"
	if not ready then
		local barW = math.floor(math.min(free - wide(words, own) - icon - 4, if phone then 190 else 340))
		UiKit.bar(face, "gold", { size = UDim2.fromOffset(barW, if phone then 18 else 24), position = UDim2.fromOffset(x, y + (if phone then 1 else 4)), textSize = if phone then 16 else 20, corner = 8, stroke = 3 })
			.set(found / step.entries, found .. "/" .. step.entries)
		x += barW + 6
		UiKit.icon(face, "arrow", { size = UDim2.fromOffset(icon - 6, icon - 6), position = UDim2.fromOffset(x + (icon - 6) / 2, y + icon / 2), anchor = CENTER, turn = 90, shadow = true })
		x += icon
	end
	for _, good in given do
		UiKit.icon(face, good.art, { size = UDim2.fromOffset(icon, icon), position = UDim2.fromOffset(x, y), shadow = true })
		x += icon + 4
		local text = (good :: any)[words]
		local textW = math.ceil(Ui.textBounds(text, "body", own).X) + 2
		UiKit.text(face, text, { name = "Good", size = own, font = "body", light = "text", align = LEFT, box = UDim2.fromOffset(textW, icon), position = UDim2.fromOffset(x, y) })
		x += textW + (if phone then 6 else 14)
	end
end

local function renderTop(profile)
	local found = Bonus.bookCount(profile)
	local step, ready = nextStep(profile)
	local text = if step then Rewards.text(Rewards.preview(profile, step.reward)) else ""
	local key = table.concat({ found, Bonus.book(profile), if step then step.entries else 0, tostring(ready), text }, "|")
	if key ~= page.topKey then
		page.topKey = key
		drawTop(profile)
	end
	if page.claim then
		UiKit.setButton(page.claim, if claiming then { busy = true } else { enabled = true })
	end
end

---------------------------------------------------------------- the chosen wing
-- Its picture, dark until one is found; its mutations, each with what it gives; where to find it.
local function drawWing(wing)
	local phone, w = page.phone, page.wide
	UiKit.clear(page.pane)
	local face = Inventory.pane(page.pane, wing.rarity, phone)
	local h = page.high - (if phone then 5 else 9)
	local side, head = if phone then 8 else 14, if phone then 32 else 48
	UiKit.text(face, wing.name, { name = "Name", size = if phone then 24 else 34, fit = true, box = UDim2.fromOffset(w - 16, head - 2), position = UDim2.fromOffset(8, if phone then 1 else 4) })
	local whereH = if phone then 40 else 68
	local rowsW = if phone then 146 else w - 2 * side
	local step = if phone then 29 else math.min(36, (h - head - whereH - 110) // 5)
	local rows = #wing.entries
	local ground: Inventory.Box = if phone
		then { x = side, y = head + 2, w = w - 2 * side - rowsW - 8, h = h - head - whereH - 8 }
		else { x = side, y = head + 2, w = rowsW, h = h - head - whereH - rows * step - 28 }
	local best, all = nil, true -- the rarest one that is found is the one to look at
	for _, entry in wing.entries do
		best, all = if entry.found then entry.mutation else best, all and entry.found
	end
	local some = best ~= nil
	local picture = Inventory.ground(face, wing.rarity, ground)
	WingPicture.wing(Inventory.box(picture, "Goods", { x = 0, y = 0, w = ground.w, h = ground.h - 16 }), { wingType = wing.wingType, mutation = best }, { turning = some, dark = not some })
	-- over the lower edge of the picture
	local tag = if wing.complete then { "Complete!", "green" } elseif rows > 1 then { (if phone then "All: " else "All five: ") .. percent(COMPLETE), "gold" } elseif some then { "Found", "green" } else { "Not found", "steel" }
	UiKit.tag(face, tag[1], tag[2], {
		size = if phone then 16 else 18, anchor = Vector2.new(0.5, 1), position = UDim2.fromOffset(ground.x + ground.w / 2, ground.y + ground.h + (if phone then 0 else 12)),
	}).Name = "All"

	local x, y = if phone then ground.x + ground.w + 8 else side, if phone then ground.y else ground.y + ground.h + 20
	for i, entry in wing.entries do
		local plate = UiKit.plate(face, if entry.found then colorOf(entry.mutation) else "night", {
			name = "Entry", size = UDim2.fromOffset(rowsW, step - 6), position = UDim2.fromOffset(x, y + (i - 1) * step), corner = 8, stroke = 3, lip = 3, gloss = false,
		})
		plate.frame:SetAttribute("Found", entry.found) -- for the tests
		local size, high = if phone then 16 else 18, step - 9
		UiKit.text(plate.face, Catalog.mutations[entry.mutation].name, { size = size, align = LEFT, box = UDim2.new(1, -50, 1, 0), position = UDim2.fromOffset(8, 0) })
		if entry.found then
			UiKit.icon(plate.face, "check", { size = UDim2.fromOffset(high, high), position = UDim2.new(1, -high - 6, 0, 0), shadow = true })
		else
			UiKit.text(plate.face, percent(ENTRY), { name = "Gives", size = size, light = "number", align = Enum.TextXAlignment.Right, box = UDim2.fromOffset(48, high), position = UDim2.new(1, -54, 0, 0) })
		end
	end
	local where, whereSize = "Get it: " .. wing.where, if phone then 16 else 20
	-- a very long one goes without the first words
	if all or Ui.textBounds(where, "body", if phone then 16 else 18, w - 2 * side).Y > whereH then
		where = wing.where
	end
	UiKit.text(face, where, {
		name = "Where", size = whereSize, font = "body", light = "text", fit = true, wrap = true,
		box = UDim2.fromOffset(w - 2 * side, whereH), position = UDim2.fromOffset(side, h - whereH - 2),
	})
end

---------------------------------------------------------------- the families
local function drawFamilies(pages)
	UiKit.clear(page.tabs)
	page.buttons = {}
	local phone = page.phone
	for i, one in pages do
		local id = one.id
		-- on a phone only the name: the numbers have no room
		local text = if phone then one.name else one.name .. " " .. one.found .. "/" .. one.total
		local size = if phone then 16 else 18
		local button = UiKit.button(page.tabs, {
			name = "Family_" .. id, text = text, color = "blue", textSize = size, corner = 11,
			size = UDim2.fromOffset(math.max(math.ceil(Ui.textBounds(text, "display", size).X) + (if phone then 16 else 26), 48), 48),
			onClick = function()
				if family ~= id then
					family, selected = id, nil
					page.grid.frame.CanvasPosition = Vector2.zero
					BookUi.render()
				end
			end,
		})
		button.LayoutOrder = i
		page.buttons[id] = button
	end
end

-- The tile of a wing: a dark shape until it is found, and a dot for each mutation there is.
local function drawTile(cell: Frame, wing, size: number, some: boolean)
	local wingType = wing.wingType
	local tile = UiKit.tile(cell, {
		size = size, color = wing.rarity, premium = wing.rarity == "exclusive", wing = { wingType = wingType }, dark = not some,
		amount = "", -- leaves the lower edge free, for the dots
		onClick = function()
			selected = wingType
			BookUi.render()
		end,
	})
	local dot = math.floor(size * 0.14)
	local step = dot + (if page.phone then 4 else 6)
	for i, entry in wing.entries do
		local plate = UiKit.plate(tile, if entry.found then colorOf(entry.mutation) else "night", {
			name = "Dot", size = UDim2.fromOffset(dot, dot), anchor = CENTER, corner = math.ceil(dot / 2), stroke = 3, lip = 2, gloss = false,
			position = UDim2.new(0.5, (i - (#wing.entries + 1) / 2) * step, 0.84, 0),
		})
		plate.frame.ZIndex = 5
		plate.frame:SetAttribute("Found", entry.found)
	end
end

function BookUi.render()
	local profile = State.get()
	if not page or not profile then
		return
	end
	renderTop(profile)
	local pages = Book.pages(profile)
	local now, counts = pages[1], {}
	for _, one in pages do
		now = if one.id == family then one else now
		table.insert(counts, one.id .. one.found)
	end
	local key = table.concat(counts, "|")
	if key ~= page.tabsKey then
		page.tabsKey = key
		drawFamilies(pages)
	end
	for id, button in page.buttons do
		UiKit.setButton(button, { color = if id == now.id then "gold" else "blue" })
	end

	local wing = nil
	for _, one in now.wings do
		wing = if one.wingType == selected then one else wing
	end
	for _, one in now.wings do -- without a choice the first that is not complete: there is something to do
		for _, entry in one.entries do
			wing = wing or if entry.found then nil else one
		end
	end
	wing = wing or now.wings[1]
	selected = wing.wingType

	local items, shown = {}, ""
	for _, one in now.wings do
		local marks, some, all = {}, false, true
		for i, entry in one.entries do
			marks[i] = if entry.found then "x" else "-"
			some, all = some or entry.found, all and entry.found
		end
		local look = one.wingType .. table.concat(marks)
		if one == wing then
			shown = look
		end
		table.insert(items, {
			id = one.wingType, key = look,
			draw = function(cell)
				drawTile(cell, one, page.tile, some)
			end,
			mark = function(cell)
				Inventory.mark(cell:FindFirstChild("Tile") :: TextButton, { selected = one.wingType == selected, tick = all })
			end,
		})
	end
	page.grid.set(items)
	if shown ~= page.shown then
		page.shown = shown
		drawWing(wing)
	end
end

local function show(body: Frame)
	local phone = Ui.view().kind == "phone"
	local topH, tabsH = if phone then 46 else 80, if phone then 0 else 66
	Inventory.leaveTrails()
	page = Inventory.beside(body, topH + (if phone then 7 else 6) + tabsH)
	page.phone, page.topH, page.topW = phone, topH, page.gridBox.w - (if phone then 12 else 24)
	page.top = Inventory.box(body, "Top", { x = if phone then 8 else 20, y = if phone then 6 else 10, w = page.topW, h = topH })
	page.top.ZIndex = 3
	-- the families: on a phone in the title row, the tiles need the height
	local window = Ui.window(WINDOW, { title = "My Wings" }) -- it is open, so this is the one Inventory made
	local list = UiKit.list(if phone then window.head else body, {
		across = true, gap = if phone then 5 else 10, pad = if phone then 4 else 5, -- for the outlines
		size = if phone then UDim2.new(1, 0, 0, 56) else UDim2.fromOffset(page.gridBox.w - 12, 58),
		position = if phone then UDim2.fromOffset(0, -7) else UDim2.fromOffset(14, topH + 18),
	})
	list.Name = "Families"
	list.ScrollBarThickness = 0 -- there is no height for it; a cut button at the end says that it goes on
	page.tabs = list
	BookUi.render()
end

function BookUi.start()
	Ui.addPage(WINDOW, {
		id = "book", title = "Book", art = "star", order = 3, show = show,
		hide = function()
			page = nil
			UiKit.clear(Ui.window(WINDOW, { title = "My Wings" }).head)
		end,
	})
	State.onChange(function(profile)
		if awaited then
			awaited, claiming = nil, false
		end
		local _, ready = nextStep(profile)
		Ui.setDot("wings", "book", ready)
		BookUi.render()
	end)
end

return BookUi

-- The window "My Wings": the pages Wings and Auras, a grid of tiles beside a large picture with its numbers. A button
-- beside Equip puts the wing trails (TrailsUi) in place of the wings. "Sell" turns the pane into one that sells the
-- chosen wing or the spare ones of its kind, until "Back"; the pane of an aura turns it into Aura points.
-- Also what the other lists of wings share: the grid, its tiles and their marks, the picture with its numbers.
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local TrailsUi = require(script.Parent.TrailsUi)
local Ui = require(script.Parent.Ui)
local UiGrid = require(script.Parent.UiGrid)
local UiKit = require(script.Parent.UiKit)
local WingPicture = require(script.Parent.WingPicture)
local LimitNote = require(script.Parent.LimitNote)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local Assets = require(Shared:WaitForChild("Assets"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local MapView = require(Shared:WaitForChild("MapView"))
local Rewards = require(Shared:WaitForChild("Rewards"))
local Storage = require(Shared:WaitForChild("Storage"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local RARITY_ORDER = { mythical = 1, exclusive = 2, legendary = 3, rare = 4, common = 5 }

local Inventory = {}

--[[ Inventory.rowCache() -> { sync, clear }
Keeps a list's rows by id, so a change rebuilds only the rows it touches and the list keeps
its place. sync(entries): { { id, key, build = function() -> GuiObject } } in list order; a
row is kept while its key (everything it shows and acts on) stays the same. ]]
function Inventory.rowCache()
	local rows = {} -- id -> { key, gui }
	local cache = {}
	function cache.sync(entries)
		local seen = {}
		for order, entry in entries do
			seen[entry.id] = true
			local row = rows[entry.id]
			if row and row.key ~= entry.key then
				row.gui:Destroy()
				row = nil
			end
			if not row then
				row = { key = entry.key, gui = entry.build() }
				rows[entry.id] = row
			end
			row.gui.LayoutOrder = order
		end
		for id, row in rows do
			if not seen[id] then
				row.gui:Destroy()
				rows[id] = nil
			end
		end
	end
	function cache.clear()
		for _, row in rows do
			row.gui:Destroy()
		end
		table.clear(rows)
	end
	return cache
end

-- Shared pieces of the lists of wings --------------------------------------------

export type Box = { x: number, y: number, w: number, h: number }
-- what a tile shows besides its wing: ring, green tick, and something in the corner of the tick
export type Mark = { selected: boolean?, tick: boolean?, key: string?, art: string? }
-- a thing with its numbers: rarity colours it; tags: { text, color }; stats: { art, name, value }; note: LimitNote; keep: so much
-- at the right of the picture lies under a button, its tags keep out of it (not on a phone)
export type Info = { name: string, rarity: string, wing: WingPicture.Wing?, art: string?, stars: number?, tags: { any }, stats: { any }, note: string?, keep: number? }

-- The size of a window's body in design pixels, and whether the screen is laid out as a phone.
function Inventory.room(body: Frame): (number, number, boolean)
	local frame = body.Parent :: Frame -- its size is given in offsets, so it is known before anything is drawn
	return frame.Size.X.Offset + body.Size.X.Offset, frame.Size.Y.Offset + body.Size.Y.Offset, Ui.view().kind == "phone"
end

function Inventory.box(parent: Instance, name: string, at: Box): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Position = UDim2.fromOffset(at.x, at.y)
	frame.Size = UDim2.fromOffset(at.w, at.h)
	frame.Parent = parent
	return frame
end

-- A grid of square tiles in this box, and the size of a tile. cols: as many as there is room for without it.
-- Between two tiles is room for the ring of a chosen one and for a tag that hangs over.
function Inventory.grid(parent: GuiObject, at: Box, phone: boolean, cols: number?)
	local room = at.w - 24 - (if phone then 8 else 12) -- UiGrid keeps 12 free on both sides, and the scroll bar
	local gap = if phone then 6 else 20
	local own = cols or (if phone then math.max(room // 88, 1) else math.max((room + gap) // 170, math.min((room + gap) // 145, 3), 1))
	local tile = math.min((room - (own - 1) * gap) // own, if phone then 100 else 150)
	local step = if own > 1 then math.min((room - tile) // (own - 1), tile + 40) else tile + gap
	return UiGrid.new(parent, {
		tile = Vector2.new(tile, tile), step = Vector2.new(step, tile + (if phone then 16 else gap)), -- the ring must not hide the tag below it
		size = UDim2.fromOffset(at.w, at.h), position = UDim2.fromOffset(at.x, at.y),
	}), tile
end

-- A grid beside a pane, which My Wings, its book and the choice for a cube share. On a phone four tiles of 100
-- beside 310. top: what stays free above the grid.
-- Answers { grid, tile (size), gridBox, pane (Frame to draw into), wide, high (of the pane) }.
function Inventory.beside(body: Frame, top: number?): any
	local w, h, phone = Inventory.room(body)
	local wide, edge = if phone then math.min(310, math.floor(w * 0.47)) else 316, if phone then 5 else 10
	local at: Box = { x = if phone then 0 else 8, y = 2 + (top or 0), w = w - wide - (if phone then 8 else 24), h = h - 4 - (top or 0) }
	local grid, tile = Inventory.grid(body, at, phone)
	return {
		grid = grid, tile = tile, gridBox = at, wide = wide, high = h - 2 * edge,
		pane = Inventory.box(body, "PaneArea", { x = w - wide - 8, y = edge, w = wide, h = h - 2 * edge }),
	}
end

-- The mutation as a tag; nil for a normal wing.
function Inventory.mutationTag(mutation: string?): { text: string, color: string }?
	local color = UiTheme.mutation[mutation or "normal"]
	return if color then { text = Catalog.mutations[mutation].name, color = color } else nil
end

-- The square tile of a wing: rarity colour, its own model, mutation as a tag (`plain`: as a dot of its colour), stars.
function Inventory.wingTile(parent: Instance, wing: WingPicture.Wing, size: number, props: any?): TextButton
	local rarity = Catalog.wings[wing.wingType].rarity
	local own = table.clone(props or {})
	own.size, own.color, own.premium = size, rarity, rarity == "exclusive"
	own.wing, own.stars = wing, own.stars or wing.stars
	local tag, phone = Inventory.mutationTag(wing.mutation), Ui.view().kind == "phone"
	own.tag = if own.plain or phone then nil else tag
	local tile = UiKit.tile(parent, own)
	if tag and own.plain then -- no room for the word: only its colour
		local side = math.max(18, size // 3)
		UiKit.plate(tile, tag.color, {
			name = "MutationMark", size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, 0, 0, -6), anchor = Vector2.new(0.5, 0), corner = math.ceil(side / 2), stroke = 3, lip = 3,
		}).frame.ZIndex = 5
	elseif tag and phone then -- hardly wider than the tile, so that two beside each other can be read
		local plate = UiKit.plate(tile, tag.color, {
			name = "Tag", size = UDim2.fromOffset(math.ceil(Ui.textBounds(tag.text, "display", 16).X) + 12, 25),
			position = UDim2.new(0.5, 0, 0, -5), anchor = Vector2.new(0.5, 0), corner = 7, stroke = 3, lip = 3, gloss = false,
		})
		plate.frame.ZIndex = 5
		UiKit.text(plate.face, tag.text, { size = 16 })
	end
	return tile
end

-- Which wings are in the weapon slots 2 and 3, also those that came there by themselves: { [wing id]: "2" }.
function Inventory.slotsOf(profile): { [string]: string }
	local slotOf = {}
	for slot, wing in Rules.gunSlots(profile) do
		slotOf[wing.id] = if slot > 1 then tostring(slot) else nil
	end
	return slotOf
end

-- Ring, tick and corner of a tile. They change without drawing its picture again.
function Inventory.mark(tile: TextButton, state: Mark)
	local cell = tile.Parent :: GuiObject
	cell.ZIndex = if state.selected then 2 else 1 -- its ring lies over the tiles beside it
	-- on a small tile the tag of a mutation takes the whole upper edge: there the marks go to the lower one
	local small = tile.Size.X.Offset < 140 and tile:FindFirstChild("Tag") ~= nil
	UiKit.setTile(tile, { selected = state.selected == true, tick = state.tick == true, tickAt = if small then "bottom" else "top" })
	local phone = Ui.view().kind == "phone"
	local x = if phone then 8 else -6 -- there the tiles stand so close that a chosen one's ring would hide it
	local place = if small then UDim2.new(0, x, 1, 2) else UDim2.fromOffset(x, -6)
	local anchor = Vector2.new(0, if small then 1 else 0)
	local shows = state.key or state.art
	local corner = tile:FindFirstChild("Corner") :: Frame?
	if corner and corner:GetAttribute("Shows") ~= shows then
		corner:Destroy()
		corner = nil
	end
	if shows and not corner then
		local side = if phone then 25 else 36
		local new: Frame
		if state.key then
			new = UiKit.key(tile, state.key, { side = side })
		else
			local plate = UiKit.plate(tile, "green", { size = UDim2.fromOffset(side + 6, side + 6), corner = 9, stroke = 3, lip = 4, gloss = false })
			UiKit.icon(plate.face, state.art :: string, { size = UDim2.fromScale(0.86, 0.86), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
			new = plate.frame
		end
		new.Name = "Corner"
		new.ZIndex = 7
		new.AnchorPoint, new.Position = anchor, place
		new:SetAttribute("Shows", shows)
	end
end

-- An item of the grid for a wing. mark() answers how it is marked now. onClick may only use the id: the tile stays
-- while the wing looks the same.
function Inventory.wingItem(wing: any, size: number, mark: () -> Mark, onClick: () -> ()): UiGrid.Item
	return {
		id = wing.id,
		key = table.concat({ wing.wingType, wing.mutation, wing.stars or 0, size }, "|"),
		draw = function(cell)
			Inventory.wingTile(cell, { wingType = wing.wingType, mutation = wing.mutation, stars = wing.stars }, size, { onClick = onClick })
		end,
		mark = function(cell)
			Inventory.mark(cell:FindFirstChild("Tile") :: TextButton, mark())
		end,
	}
end

-- Best first: "rarity" (then what they earn), "newest" or "speed".
function Inventory.sorted(wings: { any }, by: string?): { any }
	local order, sort = {}, {}
	for i, wing in wings do
		local stats = Rules.wingStats(wing)
		local rarity = RARITY_ORDER[Catalog.wings[wing.wingType].rarity] or 9
		local number = tonumber(string.match(wing.id, "%d+")) or 0
		order[i] = wing
		sort[wing] = if by == "newest" then { -number } elseif by == "speed" then { -stats.speed, rarity, -stats.coinMult } else { rarity, -stats.coinMult }
	end
	table.sort(order, function(a, b)
		for i, value in sort[a] do
			if value ~= sort[b][i] then
				return value < sort[b][i]
			end
		end
		return a.id < b.id
	end)
	return order
end

-- One picture and one sentence where a list would be empty.
function Inventory.nothing(parent: GuiObject, art: string, text: string, at: Box): Frame
	local frame = Inventory.box(parent, "Nothing", at)
	local side = math.min(120, math.floor(at.h * 0.4))
	local plate = UiKit.plate(frame, "blue", {
		size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, 0, 0.5, -10), anchor = Vector2.new(0.5, 1), corner = 18, rays = true,
	})
	UiKit.icon(plate.face, art, { size = UDim2.fromScale(0.74, 0.74), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	local size = if Ui.view().kind == "phone" then 18 else 24
	UiKit.text(frame, text, { size = size, fit = true, ink = "text", wrap = true, box = UDim2.new(0.86, 0, 0.5, -4), position = UDim2.new(0.07, 0, 0.5, 2) }).TextYAlignment = Enum.TextYAlignment.Top
	return frame
end

-- The white ground of a large picture, with rays in the colour of the rarity.
function Inventory.ground(parent: Instance, rarity: string, at: Box): Frame
	local plate = UiKit.plate(parent, "white", {
		name = "Ground", size = UDim2.fromOffset(at.w, at.h), position = UDim2.fromOffset(at.x, at.y), corner = 12, stroke = 3, lip = 0, rays = true, gloss = false,
	})
	plate.frame.ZIndex = 2
	local tint = if rarity == "exclusive" then UiTheme.premiumGlow else (UiTheme.rarity :: any)[rarity].bottom
	local rays = plate.face:FindFirstChild("Rays") :: ImageLabel
	rays.ImageColor3 = Color3.fromRGB(tint[1], tint[2], tint[3])
	return plate.face
end

--[[ Inventory.info(parent, what, w, h, phone)
Name, large turning picture, tags, stars and numbers, from the upper edge of `parent`, w wide and h high. The
picture gets all the height that is left; on a phone the numbers stand beside it. Answers the picture's box and the rows of the numbers. ]]
function Inventory.info(parent: Instance, what: Info, w: number, h: number, phone: boolean): (Box, { Frame })
	UiKit.text(parent, what.name, {
		name = "Name", size = if phone then 24 else 34, fit = true,
		box = UDim2.fromOffset(w - 16, if phone then 30 else 42), position = UDim2.fromOffset(8, if phone then 1 else 5),
	})
	local line, strip = if phone then 29 else 40, if phone then 26 else 36
	local side = if phone then 8 else 14
	local at: Box = if phone
		then { x = side, y = 34, w = w - 2 * side - 160, h = h - 36 }
		else { x = side, y = 50, w = w - 2 * side, h = h - 50 - 22 - #what.stats * line }
	local ground = Inventory.ground(parent, what.rarity, at)
	if what.wing then
		-- the part that the tags on the lower edge leave free
		WingPicture.wing(Inventory.box(ground, "Goods", { x = 0, y = 0, w = at.w, h = at.h - (if phone then 0 else 14) }), what.wing, { turning = true })
	elseif what.art then
		UiKit.icon(ground, what.art, { size = UDim2.fromScale(0.7, 0.7), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	end
	if phone then -- inside the picture, only the last one: the rarity is the colour all around
		local tag = what.tags[#what.tags]
		if tag then
			UiKit.tag(ground, tag.text, tag.color, { size = 16, anchor = Vector2.new(0.5, 0), position = UDim2.new(0.5, 0, 0, 3) })
		end
		UiKit.stars(ground, what.stars or 0, 28, UDim2.new(0.5, 0, 0, at.h - 17))
	else -- in the middle of the lower edge
		local wide, widths = -8, {}
		for i, tag in what.tags do
			widths[i] = math.ceil(Ui.textBounds(tag.text, "display", 18).X) + 26
			wide += widths[i] + 8
		end
		local x = at.x + (at.w - (what.keep or 0) - wide) / 2
		for i, tag in what.tags do
			UiKit.tag(parent, tag.text, tag.color, { size = 18, height = 34, position = UDim2.fromOffset(x, at.y + at.h - 17) })
			x += widths[i] + 8
		end
		UiKit.stars(ground, what.stars or 0, 44, UDim2.new(0.5, 0, 0, at.h - 40))
	end
	local x, y = if phone then at.x + at.w + 8 else side, if phone then at.y else at.y + at.h + 24
	if what.note and phone then -- the picture is too small for it: below the numbers
		UiKit.text(parent, what.note, {
			name = "LimitText", size = 16, font = "body", light = "number", wrap = true, fit = true,
			box = UDim2.fromOffset(152, 40), position = UDim2.fromOffset(x, y + #what.stats * line),
		})
	elseif what.note then
		LimitNote.over(ground, what.note, at.w)
	end
	local rows = {}
	for i, stat in what.stats do
		-- on a phone long numbers would cut the word "Coins": there the picture says it
		local row = UiKit.stat(parent, stat.art, if phone and stat.art == "coin_mult" then "" else stat.name, stat.value, {
			size = UDim2.fromOffset(if phone then 152 else at.w, strip), position = UDim2.fromOffset(x, y + (i - 1) * line),
			textSize = if phone then 16 else 20, valueSize = if phone then 18 else 26,
		})
		if stat.value == "" then -- only words: they get the room of the value too
			(row:FindFirstChild("Name") :: TextLabel).Size = UDim2.new(1, -strip - 12, 1, 0)
		end
		rows[i] = row
	end
	return at, rows
end

local function capital(text: string): string
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- The gun a wing becomes in a guardian fight.
local function gunName(wing): string
	return GunRules.guns[GunRules.gunOf(wing.wingType)].name
end

-- What Inventory.info shows of a wing.
function Inventory.wingInfo(wing: any): Info
	local def, stats = Catalog.wings[wing.wingType], Rules.wingStats(wing)
	local tags = { { text = capital(def.rarity), color = (UiTheme.tag :: any)[def.rarity] } }
	table.insert(tags, Inventory.mutationTag(wing.mutation))
	return {
		name = def.name,
		rarity = def.rarity,
		wing = { wingType = wing.wingType, mutation = wing.mutation, stars = wing.stars },
		stars = wing.stars,
		tags = tags,
		note = LimitNote.of(wing),
		stats = {
			{ art = "speed", name = "Speed", value = Format.short(stats.speed) },
			{ art = "power", name = "Power", value = Format.short(stats.power) },
			{ art = "coin_mult", name = "Coins", value = Format.multiplier(stats.coinMult) },
		},
	}
end

-- A pane: the plate in the colour of a rarity, premium for Exclusive wings. Answers its face.
function Inventory.pane(parent: Instance, rarity: string?, phone: boolean): Frame
	local plate = UiKit.plate(parent, rarity or "white", {
		name = "Pane", corner = if phone then 13 else 18, stroke = if phone then 4 else 5, lip = if phone then 5 else 9, rays = rarity ~= nil, gloss = false,
	})
	if rarity == "exclusive" then
		UiKit.premium(plate)
	end
	return plate.face
end

-- The window ----------------------------------------------------------------------

local WINDOW = "Wings" -- Ui.addPage takes this name

local window: any = nil
-- the page on screen: its parts, and keys of what they show, so that a change of Coins draws nothing again
local page: any = nil
local selectedId, selectedAura = nil, nil
local sortBy, onlyRarity = "rarity", nil
local SORTS = { "rarity", "newest", "speed" }
local RARITIES = { "common", "rare", "legendary", "mythical", "exclusive" }
local SHORT = { legendary = "Legend", mythical = "Mythic", exclusive = "Excl." } -- on a phone's button

local REASONS = {
	not_owned = "You do not own that wing.",
	bad_request = "That request was not valid.",
	no_profile = "Your data is still loading. Try again in a moment.",
	cooldown = "Wait a moment, then try again.",
	bad_slot = "That request was not valid.",
	equipped = "The wings you wear are always weapon 1.",
	error = "Something went wrong. Try again.",
}
local AURA_REASONS = {
	not_owned = "You do not own that aura.",
	bad_request = "That request was not valid.",
	no_profile = "Your data is still loading. Try again in a moment.",
	cooldown = "Wait a moment, then try again.",
	error = "Something went wrong. Try again.",
}

local TRAIL_REASONS = table.clone(AURA_REASONS)
TRAIL_REASONS.not_owned = "You do not own that trail."

-- why something cannot be sold or turned: also what the pane says
local ROOM_REASONS = table.clone(AURA_REASONS)
ROOM_REASONS.not_owned = "You do not have it any more."
ROOM_REASONS.exclusive = "This one is special: it stays."
ROOM_REASONS.equipped = "You wear this one."
ROOM_REASONS.displayed = "This one stands on a cube."
ROOM_REASONS.last = "This is your last one."
ROOM_REASONS.offered = "This one is in a trade."
ROOM_REASONS.none = "You have no spare ones."

-- A function that asks `remote` to equip an id (nil: nothing); a `slot` goes before the id. The newest wish made while an answer is
-- on its way is sent after it, so quick clicks do not get lost; only the last refusal is told.
local function equipper(remote: string, reasons, slot: number?)
	local wish, sending = nil, false
	return function(id: string?)
		if sending and wish.id == id then
			return
		end
		wish = { id = id }
		if sending then
			return
		end
		sending = true
		task.spawn(function()
			while true do
				local asked = wish
				local ok, result, reason = pcall(function()
					if slot then
						return Remotes.ask(remote, slot, asked.id)
					end
					return Remotes.ask(remote, asked.id)
				end)
				if wish == asked then
					sending = false
					if not ok then
						Ui.notify(reasons.error, "bad")
					elseif not result then
						Ui.notify(reasons[reason] or "That did not work.", "bad")
					end
					return
				end
			end
		end)
	end
end

local equipWing = equipper("Equip", REASONS)
local equipAura = equipper("EquipAura", AURA_REASONS) -- nil takes it off
local wearTrail = equipper("WearTrail", TRAIL_REASONS) -- false: none
local chooseSlot = { [2] = equipper("SetGunSlot", REASONS, 2), [3] = equipper("SetGunSlot", REASONS, 3) }

local function toggleSlot(slot: number)
	local profile = State.get()
	if profile and selectedId then
		chooseSlot[slot](if (profile.gunSlots or {})[tostring(slot)] == selectedId then nil else selectedId)
	end
end

-- Selling and turning --------------------------------------------------------------

local selling = false -- the pane sells
local armed: { what: string, at: number }? = nil -- tapped once: the next tap on it does it
local asking = false -- the server's answer is on its way

local function isArmed(what: string): boolean
	return armed ~= nil and armed.what == what
end

local function disarm()
	armed = nil
end

-- A tap on something that cannot be taken back: the first one asks, the second one does it.
local function tapTwice(what: string, act: () -> ())
	local step = MapView.confirmTap(if armed and armed.what == what then armed.at else nil, os.clock())
	if step == "arm" then
		local mine = { what = what, at = os.clock() }
		armed = mine
		Inventory.render()
		task.delay(MapView.CONFIRM_SECONDS, function()
			if armed == mine then
				disarm()
				Inventory.render()
			end
		end)
	elseif step == "spend" then
		disarm()
		act()
	end
end

local DOUBLE_TAP = 0.4 -- seconds, as MapView.confirmTap has it
local LONGEST = 5 -- seconds to wait for the changed profile

-- Asks the server; done(result) makes the sentence for the player. left(): the thing is no longer in the profile. Until
-- then, and as long as a double tap can last, nothing else can be sold: the next thing takes the place of this one.
local function ask(remote: string, id: string, done: (any) -> string, left: () -> boolean)
	if asking then
		return
	end
	asking = true
	local tapped = os.clock()
	Inventory.render()
	task.spawn(function()
		local ok, result, reason = pcall(function()
			return Remotes.ask(remote, id)
		end)
		if ok and result then
			Sounds.play("coins_sell")
			Ui.notify(done(result), "good")
			local answered = os.clock()
			while os.clock() - tapped < DOUBLE_TAP or (not left() and os.clock() - answered < LONGEST) do
				task.wait(0.05)
			end
		else
			Ui.notify(if ok then ROOM_REASONS[reason] or "That did not work." else ROOM_REASONS.error, "bad")
		end
		asking = false
		Inventory.render()
	end)
end

-- What comes after the chosen thing in its list, then what is before it, the nearest first: when it is sold, the player
-- goes on with the first of them that is still there, not with something that came in meanwhile.
local after: { wings: { string }, auras: { string } } = { wings = {}, auras = {} }

local function neighbours(list: { any }, id: string?): { string }
	local place, ids = nil, {}
	for i, one in list do
		if one.id == id then
			place = i
		elseif place then
			table.insert(ids, one.id)
		end
	end
	for i = (place or 1) - 1, 1, -1 do
		table.insert(ids, list[i].id)
	end
	return ids
end

local function firstLeft(list: { any }, ids: { string }): any
	local byId = {}
	for _, one in list do
		byId[one.id] = one
	end
	for _, id in ids do
		if byId[id] then
			return byId[id]
		end
	end
	return nil
end

-- Grid and pane, for both pages. top: what stays free above the grid.
local function open(id: string, body: Frame, top: number?)
	page = Inventory.beside(body, top)
	page.id, page.body, page.phone = id, body, Ui.view().kind == "phone"
end

local function close()
	page = nil
	TrailsUi.close()
	UiKit.clear(window.head)
end

-- The wings, or the trails in their place.
local trailsOpen = false

local function waiting(): number
	local profile = State.get()
	return if profile and profile.waiting then #profile.waiting else 0
end

local function waitText(waits: number): string
	return if waits == 1 then "1 wing waits: make room" else waits .. " wings wait: make room"
end

local function openWings(body: Frame)
	if not trailsOpen then
		local phone, waits = Ui.view().kind == "phone", waiting()
		local high = if waits == 0 then 0 elseif phone then 24 else 34
		open("wings", body, high)
		page.waits = waits
		if waits > 0 then -- won wings that found no room
			page.waitLine = UiKit.text(body, waitText(waits), {
				name = "Waiting", size = if phone then 18 else 24, ink = "bad", fit = true,
				box = UDim2.fromOffset(page.gridBox.w, high), position = UDim2.fromOffset(page.gridBox.x, 2),
			})
		end
		return
	end
	local w, h, phone = Inventory.room(body)
	page = { id = "trails", body = body, phone = phone }
	TrailsUi.open(body, window.head, { w = w, h = h, phone = phone, wear = wearTrail, back = function()
		Inventory.showTrails(false)
	end })
end

-- Builds the page of the wings again.
local function anew()
	local body = page.body
	close()
	UiKit.clear(body)
	openWings(body)
end

function Inventory.showTrails(on: boolean)
	if page and on ~= trailsOpen then
		trailsOpen = on
		anew()
		Inventory.render()
	end
end

-- Another page of the window was opened: "Wings" shows the wings again, and to equip. (Not when a page is hidden: a
-- change of the screen does that too, and keeps the trails or the selling.)
function Inventory.leaveTrails()
	trailsOpen, selling, armed = false, false, nil
end

-- "14/60" at the right end of the title row. Answers how much room it takes.
local function showCount(count: number, limit: number): number
	local text, head = count .. "/" .. limit, window.head
	local color = if count >= limit then "red" else "night"
	local wide = if page.phone then math.ceil(Ui.textBounds("000/000", "display", 18).X) + 26 else 176
	if page.count ~= text then
		page.count = text
		if page.counter then
			page.counter:Destroy()
		end
		if page.phone then
			page.counter = UiKit.tag(head, text, color, { size = 18, height = 38, anchor = Vector2.new(1, 0), position = UDim2.new(1, 0, 0, 2) })
		else
			local counter = UiKit.counter(head, { art = "backpack", color = color, size = UDim2.fromOffset(wide, 48), position = UDim2.new(1, -wide, 0, 3), textSize = 26 })
			counter.set(text)
			page.counter = counter.frame
		end
		page.counter.Name = "Count"
	end
	return wide
end

-- The lower part of a pane: a button over its whole width.
local function mainButton(face: Frame, props: any): TextButton
	local phone = page.phone
	local side, high = if phone then 8 else 14, if phone then 50 else 66
	props.name = props.name or "Equip"
	props.textSize = if phone then 26 else 40
	props.size = UDim2.fromOffset(page.wide - 2 * side - (props.keep or 0), high)
	props.position = UDim2.fromOffset(side, page.high - (if phone then 5 else 9) - high - (if phone then 7 else 10))
	return UiKit.button(face, props)
end

-- The button above the main one: on a phone below the numbers, else over the whole width.
local function upperButton(face: Frame, props: any): TextButton
	local phone, wide, inner = page.phone, page.wide, page.high - (if page.phone then 5 else 9)
	props.size = UDim2.fromOffset(if phone then 152 else wide - 28, if phone then 48 else 54)
	props.position = UDim2.fromOffset(if phone then wide - 8 - 152 else 14, inner - (if phone then 114 else 140))
	props.textSize = if phone then 18 else 24
	return UiKit.button(face, props)
end

-- Wings ---------------------------------------------------------------------------

-- A thing of the player's, by its id, in the profile as it is now.
local function hasWing(id: string): boolean
	local profile = State.get()
	return profile ~= nil and Rules.findWing(profile, id) ~= nil
end

local function sellChosen()
	local profile = State.get()
	local wing = if profile and selectedId then Rules.findWing(profile, selectedId) else nil
	if not wing or asking then
		return
	end
	local function act()
		ask("SellWing", wing.id, function(sold)
			return `Sold {Rewards.wingName(sold)} for {Format.short(sold.coins)} Coins`
		end, function()
			return not hasWing(wing.id)
		end)
	end
	if Storage.asks(profile, wing) then
		tapTwice(wing.id, act)
	else
		disarm()
		act()
	end
end

local function sellSpare()
	local profile = State.get()
	local wing = if profile and selectedId then Rules.findWing(profile, selectedId) else nil
	if wing and not asking then
		tapTwice("spare " .. wing.wingType, function()
			local spare = Storage.spare(State.get(), wing.wingType)
			ask("SellSpare", wing.wingType, function(sold)
				return `Sold {sold.count} {Catalog.wings[sold.wingType].name} for {Format.short(sold.coins)} Coins`
			end, function()
				for _, one in spare do -- one that lies in a trade stays
					if not hasWing(one.id) then
						return true
					end
				end
				return spare[1] == nil
			end)
		end)
	end
end

function Inventory.showSelling(on: boolean)
	selling = on
	disarm()
	Inventory.render()
end

-- The pane that sells: what the wing gives, "Sell", and "Sell 5 spare" for more of its kind.
local function drawSell(wing, coins: number)
	local phone, wide = page.phone, page.wide
	local face = Inventory.pane(page.pane, Catalog.wings[wing.wingType].rarity, phone)
	local what = Inventory.wingInfo(wing)
	what.note = nil
	what.stats = { { art = "coins", name = if phone then "Get" else "You get", value = Format.short(coins) } }
	local inner = page.high - (if phone then 5 else 9)
	local at, rows = Inventory.info(face, what, wide, inner - (if phone then 64 else 196), phone)
	page.hint = UiKit.text(face, "", {
		name = "Hint", size = if phone then 16 else 20, font = "body", light = "text", wrap = true, fit = true,
		box = if phone then UDim2.fromOffset(152, 42) else UDim2.fromOffset(wide - 28, 46),
		position = if phone then UDim2.fromOffset(at.x + at.w + 8, at.y + 28) else UDim2.fromOffset(14, inner - 192),
	})
	-- the question with the name of what goes: on a phone it needs the room of the numbers too
	page.numbers = rows[1]
	page.question = if phone
		then UiKit.text(face, "", {
			name = "Question", size = 16, font = "body", light = "text", wrap = true, fit = true,
			box = UDim2.fromOffset(152, 72), position = UDim2.fromOffset(at.x + at.w + 8, at.y),
		})
		else page.hint
	page.spare = upperButton(face, { name = "SellSpare", text = "", color = "blue", onClick = sellSpare })
	local back = if phone then 84 else 100
	page.sell = mainButton(face, { name = "Sell", text = "Sell", color = "gold", keep = back + 8, onClick = sellChosen })
	UiKit.button(face, {
		name = "Back", text = "Back", color = "blue", size = UDim2.fromOffset(back, page.sell.Size.Y.Offset), textSize = if phone then 20 else 26,
		position = UDim2.fromOffset(wide - (if phone then 8 else 14) - back, page.sell.Position.Y.Offset),
		onClick = function()
			Inventory.showSelling(false)
		end,
	})
end

local function renderSell(profile, wing)
	local problem = Storage.problem(profile, wing)
	local spare, sum = Storage.spare(profile, wing.wingType)
	local sureSpare = isArmed("spare " .. wing.wingType)
	local sure = isArmed(wing.id)
	local question = if sureSpare then `Sell {#spare} {Catalog.wings[wing.wingType].name}? {Storage.KEPT} stay.`
		elseif sure and page.phone then `Sell {Rewards.wingName(wing)} for {Format.short(Storage.value(profile, wing))}?`
		elseif sure then `Sell {Rewards.wingName(wing)}?`
		else ""
	page.numbers.Visible = question == "" or not page.phone
	page.question.Text = question
	page.hint.Text = if question ~= "" then (if page.phone then "" else question)
		elseif problem then ROOM_REASONS[problem]
		elseif wing.traded then "From a trade: it gives no Coins."
		elseif #spare > 0 then `Sell the spare ones: {Storage.KEPT} stay.`
		else ""
	page.spare.Visible = #spare > 0
	UiKit.setButton(page.spare, {
		enabled = true, busy = asking, color = if sureSpare then "red" else "blue",
		text = if sureSpare then "Sure?" else `Sell {#spare} spare`,
		price = if sureSpare then { art = "coins", text = Format.short(sum) } else false,
	})
	UiKit.setButton(page.sell, {
		enabled = problem == nil, busy = asking and problem == nil,
		color = if sure then "red" else "gold", text = if sure then "Sure?" else "Sell",
	})
end

local function sellButton(parent: Instance, position: UDim2, wide: number, high: number): TextButton
	return UiKit.button(parent, {
		name = "SellMode", text = "Sell", art = "coins", stack = true, color = "gold", textSize = if page.phone then 16 else 18, corner = 11,
		size = UDim2.fromOffset(wide, high), position = position,
		onClick = function()
			Inventory.showSelling(not selling)
		end,
	})
end

local function drawWing(wing)
	local phone, wide = page.phone, page.wide
	local def = Catalog.wings[wing.wingType]
	local face = Inventory.pane(page.pane, def.rarity, phone)
	local what = Inventory.wingInfo(wing)
	local inner = page.high - (if phone then 5 else 9)
	local slotAt: (number) -> UDim2
	if phone then
		if not what.note then -- it takes the place of the gun's name
			table.insert(what.stats, { art = "blast", name = gunName(wing), value = "" })
		end
		Inventory.info(face, what, wide, inner - 64, true)
		slotAt = function(slot)
			return UDim2.fromOffset(wide - 8 - 48 - (3 - slot) * 56, inner - 57)
		end
	else
		-- "Sell" lies in the lower corner of the picture, above the tags, or beside them when the picture is too low; on a
		-- phone it stands in the title row
		local low = inner - 146 - 50 - 22 - #what.stats * 40 < 84
		if low then -- room for one tag, as on a phone: the rarity is the colour all around
			what.keep, what.tags = 70, { what.tags[#what.tags] }
		end
		local at = Inventory.info(face, what, wide, inner - 146, false)
		sellButton(face, UDim2.fromOffset(at.x + at.w - 70, at.y + (if low then math.max(at.h - 58, 2) else at.h - 78)), 64, 54)
		-- the gun of these wings, and the weapon slots it can go to
		local y = inner - 66 - 10 - 60
		local strip = UiKit.stat(face, "blast", "", "", { size = UDim2.fromOffset(wide - 28 - 112, 48), position = UDim2.fromOffset(14, y) })
		strip.Name = "Gun"
		UiKit.clear(strip)
		WingPicture.gun(Inventory.box(strip, "GunPicture", { x = 4, y = 3, w = 68, h = 42 }), what.wing :: any)
		UiKit.text(strip, gunName(wing), {
			name = "GunName", size = 18, font = "body", light = "text", wrap = true, align = Enum.TextXAlignment.Left,
			box = UDim2.new(1, -80, 1, 0), position = UDim2.fromOffset(76, 0),
		})
		slotAt = function(slot)
			return UDim2.fromOffset(wide - 14 - 50 - (3 - slot) * 56, y)
		end
	end
	page.slots = {}
	for slot = 2, 3 do
		page.slots[slot] = UiKit.button(face, {
			name = "Slot" .. slot, text = tostring(slot), color = "blue", size = UDim2.fromOffset(if phone then 48 else 50, if phone then 50 else 48),
			position = slotAt(slot), textSize = 28,
			onClick = function()
				toggleSlot(slot)
			end,
		})
	end
	page.equip = mainButton(face, {
		text = "Equip", color = "green", keep = if phone then 168 else 74,
		onClick = function()
			if selectedId then
				equipWing(selectedId)
			end
		end,
	})
	local side = if phone then 48 else 66
	page.trails = TrailsUi.button(face, {
		name = "Trails",
		size = UDim2.fromOffset(side, if phone then 50 else 66),
		position = UDim2.fromOffset(wide - (if phone then 8 + 160 else 14 + side), page.equip.Position.Y.Offset),
		onClick = function()
			Inventory.showTrails(true)
		end,
	})
end

local function renderWing(profile)
	local wing = if selectedId then Rules.findWing(profile, selectedId) else nil
	local coins = if wing and selling then Storage.value(profile, wing) else 0
	local key = if wing
		then table.concat({ wing.id, wing.wingType, wing.mutation, wing.stars or 0, LimitNote.of(wing) or "", if selling then "sell " .. Format.short(coins) else "" }, "|")
		else "none"
	if key ~= page.shown then
		page.shown = key
		UiKit.clear(page.pane)
		if wing and selling then
			drawSell(wing, coins)
		elseif wing then
			drawWing(wing)
		else
			UiKit.text(Inventory.pane(page.pane, nil, page.phone), "Choose a wing", { size = 24, ink = "muted" })
		end
	end
	if not wing then
		return
	elseif selling then
		renderSell(profile, wing)
		return
	end
	TrailsUi.mark(page.trails, profile)
	local worn = wing.id == profile.equippedWing
	UiKit.setButton(page.equip, { enabled = not worn, text = if worn then "Equipped" else "Equip" })
	for slot, button in page.slots do
		-- green: chosen for this slot; another press lets the slot fill itself again
		local chosen = not worn and (profile.gunSlots or {})[tostring(slot)] == wing.id
		UiKit.setButton(button, { enabled = not worn, color = if chosen then "green" else "blue" })
	end
end

local function following(list: { string }, now: string?): string?
	return list[(if now then table.find(list, now) or 0 else 0) + 1]
end

-- "Sort" and "Show" left of the count. Each press takes the next one.
local function renderTools(profile, owned: { string })
	local phone, right = page.phone, showCount(#profile.wings, Rules.wingLimit(profile)) + (if page.phone then 6 else 10)
	local words = Ui.view().w >= 1150 -- a narrow window has no room for them beside its title
	if not page.sort then
		local show, sort = if phone then 76 elseif words then 176 else 110, if phone then 76 elseif words then 152 else 90
		local function tool(name: string, wide: number, x: number, onClick: () -> ())
			return UiKit.button(window.head, {
				name = name, text = "", color = "blue", size = UDim2.fromOffset(wide, 48), textSize = if phone then 16 else 18, corner = 11,
				position = UDim2.new(1, -x - wide, 0, if phone then -3 else 3), onClick = onClick,
			})
		end
		page.show = tool("Show", show, right, function()
			onlyRarity = following(page.owned, onlyRarity)
			page.grid.frame.CanvasPosition = Vector2.zero
			Inventory.render()
		end)
		page.sort = tool("Sort", sort, right + show + (if phone then 6 else 8), function()
			sortBy = following(SORTS, sortBy) or SORTS[1]
			page.grid.frame.CanvasPosition = Vector2.zero
			Inventory.render()
		end)
		if phone then
			sellButton(window.head, UDim2.new(1, -right - show - sort - 12 - 48, 0, -3), 48, 48)
		end
	end
	page.owned = owned
	local rarity = if onlyRarity then (if phone then SHORT[onlyRarity] else nil) or capital(onlyRarity) else "All"
	UiKit.setButton(page.sort, { text = (if words then "Sort: " else "") .. capital(sortBy) })
	UiKit.setButton(page.show, { text = (if words then "Show: " else "") .. rarity, color = if onlyRarity then (UiTheme.tag :: any)[onlyRarity] else "blue" })
end

local function renderWings(profile)
	local waits, scrolled = waiting(), nil
	if (page.waits > 0) ~= (waits > 0) then -- the line above the grid comes or goes; the list keeps its place
		scrolled = page.grid.frame.CanvasPosition
		anew()
	elseif page.waits ~= waits then
		page.waits = waits
		page.waitLine.Text = waitText(waits)
	end
	local has, owned = {}, {}
	for _, wing in profile.wings do
		has[Catalog.wings[wing.wingType].rarity] = true
	end
	for _, rarity in RARITIES do
		if has[rarity] then
			table.insert(owned, rarity)
		end
	end
	if onlyRarity and not has[onlyRarity] then
		onlyRarity = nil
	end
	renderTools(profile, owned)

	local shown = {}
	for _, wing in Inventory.sorted(profile.wings, sortBy) do
		if not onlyRarity or Catalog.wings[wing.wingType].rarity == onlyRarity then
			table.insert(shown, wing)
		end
	end
	if selectedId and not Rules.findWing(profile, selectedId) then
		local next = if selling then firstLeft(shown, after.wings) else nil
		selectedId = if next then next.id else nil
	end
	if not selectedId and Rules.findWing(profile, profile.equippedWing) then
		selectedId = profile.equippedWing
	end
	local items, slotOf = {}, Inventory.slotsOf(profile)
	after.wings = if selling then neighbours(shown, selectedId) else {}
	for _, wing in shown do
		local id = wing.id
		table.insert(items, Inventory.wingItem(wing, page.tile, function()
			return { selected = id == selectedId, tick = id == profile.equippedWing, key = slotOf[id] }
		end, function()
			disarm()
			selectedId = id
			Inventory.render()
		end))
	end
	page.grid.set(items)
	if scrolled then
		local grid = page.grid
		grid.frame.CanvasPosition = scrolled
		task.defer(function() -- the new grid may have its size only now
			if page and page.grid == grid then
				grid.frame.CanvasPosition = scrolled
			end
		end)
	end
	renderWing(profile)
end

-- Auras ---------------------------------------------------------------------------

local AURA_TIER_ORDER = { mythical = 1, legendary = 2, rare = 3, common = 4 }

local function sortedAuras(profile)
	local auras = {}
	for _, aura in profile.auras do
		if Catalog.auras[aura.auraType] then
			table.insert(auras, aura)
		end
	end
	table.sort(auras, function(a, b)
		local da, db = Catalog.auras[a.auraType], Catalog.auras[b.auraType]
		local ra = AURA_TIER_ORDER[da.tier] or 9
		local rb = AURA_TIER_ORDER[db.tier] or 9
		if ra ~= rb then
			return ra < rb
		end
		if da.coinMult ~= db.coinMult then
			return da.coinMult > db.coinMult
		end
		return a.id < b.id
	end)
	return auras
end

local function turnChosen()
	local id = selectedAura
	if id and not asking then
		tapTwice(id, function()
			ask("TurnAura", id, function(turned)
				return `{Catalog.auras[turned.auraType].name} turned into {turned.points} Aura points`
			end, function()
				local profile = State.get()
				return profile ~= nil and Rules.findAura(profile, id) == nil
			end)
		end)
	end
end

local function renderAura(profile, aura)
	local worn = aura.id == profile.equippedAura
	local total = Format.multiplier(Rules.coinMultiplier(profile))
	local gain, problem = Storage.auraPoints(aura), Storage.auraProblem(profile, aura)
	local key = table.concat({ aura.id, aura.auraType, total, gain, problem or "" }, "|")
	if key ~= page.shown then
		page.shown = key
		UiKit.clear(page.pane)
		local def, phone = Catalog.auras[aura.auraType], page.phone
		local face = Inventory.pane(page.pane, def.tier, phone)
		Inventory.info(face, {
			name = def.name, rarity = def.tier, art = Assets.items[aura.auraType],
			tags = { { text = capital(def.tier), color = (UiTheme.tag :: any)[def.tier] } },
			stats = {
				{ art = "coin_mult", name = "Coins", value = Format.multiplier(def.coinMult) },
				-- wings and aura together; on a phone in one text, which has the whole line
				{ art = "coins", name = if phone then "Total " .. total else "Total", value = if phone then "" else total },
			},
		}, page.wide, page.high - (if phone then 69 else 157), phone)
		page.turn = upperButton(face, { name = "Turn", text = "", color = "blue", onClick = turnChosen })
		page.hint = UiKit.text(face, "", {
			name = "Hint", size = if phone then 16 else 20, font = "body", light = "text", wrap = true, fit = true,
			box = page.turn.Size, position = page.turn.Position,
		})
		local beside = phone and not problem -- on a phone "Turn in" stands beside "Equip": there it has room for its words
		page.equip = mainButton(face, {
			text = "Equip", color = "green", keep = if beside then 168 else 0,
			onClick = function()
				local now = State.get()
				if now and selectedAura and not asking then -- the second tap on "Sure?" may land here
					equipAura(if now.equippedAura == selectedAura then nil else selectedAura)
				end
			end,
		})
		if beside then
			page.turn.Size = UDim2.fromOffset(160, 50)
			page.turn.Position = UDim2.fromOffset(page.wide - 8 - 160, page.equip.Position.Y.Offset)
		end
	end
	UiKit.setButton(page.equip, { text = if worn then "Take off" else "Equip", color = if worn then "red" else "green" })
	local sure = isArmed(aura.id)
	page.turn.Visible = problem == nil
	page.hint.Text = if problem then ROOM_REASONS[problem] else ""
	UiKit.setButton(page.turn, {
		enabled = true, busy = asking, color = if sure then "red" else "blue",
		text = if sure then "Sure?" elseif gain == 0 then "Remove" elseif page.phone then "Turn in" else "Turn into",
		price = if gain > 0 then { art = "aura", text = tostring(gain) } else false,
	})
end

local function renderAuras(profile)
	showCount(#profile.auras, Catalog.constants.auraLimit)
	local auras = sortedAuras(profile)
	local chosen = nil
	for _, aura in auras do
		if aura.id == selectedAura then
			chosen = aura
		end
	end
	if selectedAura and not chosen then
		chosen = firstLeft(auras, after.auras)
	end
	for _, aura in auras do
		if not chosen and aura.id == profile.equippedAura then
			chosen = aura
		end
	end
	chosen = chosen or auras[1]
	selectedAura = if chosen then chosen.id else nil
	after.auras = neighbours(auras, selectedAura)
	page.grid.frame.Visible = chosen ~= nil
	page.pane.Visible = chosen ~= nil
	if page.nothing then
		page.nothing:Destroy()
		page.nothing = nil
	end
	local items = {}
	for _, aura in auras do
		local id, size = aura.id, page.tile
		table.insert(items, {
			id = id,
			key = aura.auraType .. "|" .. size,
			draw = function(cell)
				local def = Catalog.auras[aura.auraType]
				UiKit.tile(cell, {
					size = size, color = def.tier, art = Assets.items[aura.auraType], name = (string.gsub(def.name, " Aura$", "")),
					onClick = function()
						disarm()
						selectedAura = id
						Inventory.render()
					end,
				})
			end,
			mark = function(cell)
				Inventory.mark(cell:FindFirstChild("Tile") :: TextButton, { selected = id == selectedAura, tick = id == profile.equippedAura })
			end,
		})
	end
	page.grid.set(items)
	if chosen then
		renderAura(profile, chosen)
	else
		page.shown = nil
		local w, h = Inventory.room(page.body)
		page.nothing = Inventory.nothing(page.body, "aura", "You have no auras yet. Meditate in the Aura Zone or buy one at the Aura Shop.", { x = 0, y = 0, w = w, h = h })
	end
end

function Inventory.render()
	local profile = State.get()
	if page and profile then
		if page.id == "auras" then
			renderAuras(profile)
		elseif page.id == "trails" then
			TrailsUi.render(profile)
		else
			renderWings(profile)
		end
	end
end

function Inventory.start()
	for order, tab in { { "wings", "Wings", "fly" }, { "auras", "Auras", "aura" } } do
		Ui.addPage(WINDOW, {
			id = tab[1], title = tab[2], art = tab[3], order = order,
			show = function(body)
				if tab[1] == "wings" then
					openWings(body)
				else
					Inventory.leaveTrails()
					open(tab[1], body)
				end
				Inventory.render()
			end,
			hide = close,
		})
	end
	window = Ui.window(WINDOW, { title = "My Wings", art = "fly", tabs = true, head = 320 }) -- head: sort, filter and count on a phone
	window.onClose(Inventory.leaveTrails)
	TrailsUi.watch(Inventory.render)
	State.onChange(Inventory.render)
	Ui.hudButton("inventory", "Wings", function()
		if window.isOpen() then
			window.close()
		else
			window.open()
		end
	end)
end

return Inventory

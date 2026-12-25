-- The windows of the station: wing, pickaxe, upgrade and aura shop, the Merchant and the planet gate.
-- Each is a window of its own with one page. A new profile only changes the buttons; the goods are drawn again
-- when what they show has changed.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Prices = require(script.Parent.Prices)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local StoreUi = require(script.Parent.StoreUi)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local LimitNote = require(script.Parent.LimitNote)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Explore = require(Shared:WaitForChild("Explore"))
local Format = require(Shared:WaitForChild("Format"))
local MutationNote = require(Shared:WaitForChild("MutationNote"))
local PickaxeLooks = require(Shared:WaitForChild("PickaxeLooks"))
local Rules = require(Shared:WaitForChild("Rules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local WingLimit = require(Shared:WaitForChild("WingLimit"))

local CLOSE_DISTANCE = 30
local PROFILE_LIMIT = 1 -- seconds a button waits for the profile after a purchase; it comes within 0.1 s
local LEFT = Enum.TextXAlignment.Left
local CENTER = Vector2.new(0.5, 0.5)
local MIDDLE = UDim2.fromScale(0.5, 0.5)

local ShopUi = {}

-- w, h: a window smaller than the usual one; phone: its size there. help: "?" tells the chances.
type Mode = { window: string, title: string, art: string, w: number?, h: number?, phone: { w: number?, h: number? }?, help: boolean?, points: boolean? }
local MODES: { [string]: Mode } = {
	wing = { window = "WingShop", title = "Wing Shop", art = "store", help = true },
	pickaxe = { window = "PickaxeShop", title = "Pickaxe Shop", art = "pickaxe_iron" },
	upgrade = { window = "UpgradeShop", title = "Upgrade Shop", art = "backpack", h = 440 },
	merchant = { window = "Merchant", title = "Merchant", art = "coins", w = 940, h = 520 },
	planet = { window = "PlanetGate", title = "Planet Gate", art = "map", w = 820, h = 440, phone = { w = 640, h = 290 } },
	aura = { window = "AuraShop", title = "Aura Shop", art = "aura", help = true, points = true },
}

-- The open window. update: what a new profile changes without drawing, by the id of what is sold.
type Shown = {
	mode: string, window: any, body: Frame, large: boolean, room: Vector2, counter: any, help: boolean, helpButton: TextButton?,
	drawn: string?, goods: ScrollingFrame?, used: boolean, update: { [string]: (any) -> () },
}
local shown: Shown? = nil
local planetId: any = nil
local openedAt: Vector3? = nil
local waiting: string? = nil -- the id whose button waits for the server
local bought: {}? = nil -- the server said yes; the profile that shows it is still on its way

local REASONS = {
	not_enough = "You do not have enough Coins.",
	inventory_full = "Your wing storage is full.",
	not_for_sale = "That item is not for sale.",
	not_next = "Buy the previous pickaxe first.",
	maxed = "That upgrade is already at its maximum.",
	already = "That planet is already unlocked.",
	unknown = "That item does not exist.",
	too_far = "You are too far away.",
	bad_request = "That request was not valid.",
	no_profile = "Your data is still loading. Try again in a moment.",
	not_owned = "You do not own that.",
	empty = "You have nothing to sell.",
	poor = "You do not have enough Aura points.",
	full = "Your aura storage is full.",
	error = "Something went wrong. Try again.",
}

local function reasonText(reason)
	return REASONS[reason] or "That did not work."
end

local render: () -> ()

-- Pieces ----------------------------------------------------------------------

-- The store model of a pickaxe, or nil when the place does not have one.
local function pickaxeModel(id)
	local assets = ReplicatedStorage:FindFirstChild("StoreAssets")
	local pickaxes = assets and assets:FindFirstChild("Pickaxes")
	local source = pickaxes and pickaxes:FindFirstChild(PickaxeLooks.model(id))
	if not source then
		return nil
	end
	local model = source:Clone()
	if model and not model:IsA("Model") then
		local holder = Instance.new("Model")
		model.Parent = holder
		model = holder
	end
	if model and not model:FindFirstChildWhichIsA("BasePart", true) then
		model:Destroy()
		return nil
	end
	return PickaxeLooks.dress(model, id, { CFrame = CFrame, Vector3 = Vector3, rgb = Color3.fromRGB, neon = Enum.Material.Neon })
end

-- The frame that scrolls sideways or down; the one that is there is emptied and keeps its place.
local function goodsFrame(now: Shown, across: boolean, position: UDim2, size: UDim2, canvas: UDim2): ScrollingFrame
	local frame = now.goods or StoreUi.scroller(now.body, across, position, size)
	now.goods, now.used = frame, true
	UiKit.clear(frame)
	frame.CanvasSize = canvas
	return frame
end

-- Shows the row from `x` on, in design pixels. Roblox cuts CanvasPosition off at the canvas as it is laid out now,
-- and a window that opens grows for 0.22 s: so again whenever the canvas gets another size in that time.
local function startAt(frame: ScrollingFrame, seen: number, x: number)
	local whole = frame.CanvasSize.X.Offset
	x = math.clamp(x, 0, math.max(whole - seen, 0))
	local function place()
		local size = frame.AbsoluteCanvasSize.X
		frame.CanvasPosition = Vector2.new(x * (if size > 0 and whole > 0 then size / whole else Ui.view().scale), 0)
	end
	local connection = frame:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(place)
	place()
	task.delay(0.5, function()
		connection:Disconnect()
	end)
end

type Good = { wide: number, draw: (parent: Instance, position: UDim2, size: UDim2) -> (), premium: boolean? }

-- Cards side by side: in the middle when all fit, else the row scrolls.
local function cardRow(now: Shown, goods: { Good })
	local large = now.large
	local gap, pad = if large then 18 else 12, if large then 22 else 14
	local total = 2 * pad + (#goods - 1) * gap
	for _, good in goods do
		total += good.wide
	end
	local over = if large then 12 else 4 -- the light of a premium card goes over the edge of the body
	local high = if large then math.min(474, now.room.Y - 56) else math.min(226, now.room.Y - 10)
	local y = over + (if large then math.floor((now.room.Y - high - 28) / 2) else 4)
	local frame = goodsFrame(now, true, UDim2.fromOffset(0, -over), UDim2.new(1, 0, 1, over), UDim2.fromOffset(if total > now.room.X then total else 0, 0))
	local x = pad + math.max(0, math.floor((now.room.X - total) / 2))
	for _, good in goods do
		local more = if good.premium and large then 6 else 0 -- the best one stands out
		good.draw(frame, UDim2.fromOffset(x, y - more), UDim2.fromOffset(good.wide, high + more))
		x += good.wide + gap
	end
end

-- On a phone wide enough for "Need 4.84Qa" beside the lock; four cards still fit side by side.
local function cardWidth(now: Shown): number
	return if now.large then 232 else 168
end

-- A card with light behind what it sells. picture(frame) fills the part of the picture that no tag covers.
local function card(parent: Instance, position: UDim2, size: UDim2, color: string, name: string, picture: (Frame) -> (), premium: boolean?): any
	local own = UiKit.card(parent, color, { size = size, position = position, name = name, premium = premium })
	StoreUi.halo(own.goods, color)
	picture(own.goods)
	return own
end

local function wingPicture(id: string): (Frame) -> ()
	return function(parent)
		WingPicture.wing(parent, { wingType = id }).ZIndex = 3
	end
end

local function artPicture(art: string, dark: boolean?): (Frame) -> ()
	return function(parent)
		local image = UiKit.icon(parent, art, { size = UDim2.fromScale(0.8, 0.8), position = MIDDLE, anchor = CENTER, shadow = not dark, z = 3 })
		if dark then -- only its shape
			local c = UiTheme.outline
			image.ImageColor3, image.ImageTransparency = Color3.fromRGB(c[1], c[2], c[3]), 0.4
		end
	end
end

-- The words for a rarity or tier: "Legendary".
local function titled(word: string): string
	return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
end

-- Keeps the button of `id` right: "..." while the server is asked, else what state(profile) says.
local function follow(now: Shown, id: string, button: TextButton, state: (any) -> any)
	now.update[id] = function(profile)
		local new = if waiting == id then { busy = true } else state(profile)
		if new.busy == nil then
			new.busy = false
		end
		UiKit.setButton(button, new)
	end
end

-- The state of a button with a price in Coins or points: the price, or what is missing and how far one is.
local function priced(words: string, art: string, have: number, price: number, need: string?): any
	if have >= price then
		return { enabled = true, text = words, price = { art = art, text = Format.short(price) } }
	end
	return { enabled = false, need = need or ("Need " .. Format.missing(price - have)), progress = have / price }
end

local function done(text: string): any
	return { enabled = false, need = false, progress = false, price = false, art = "check", text = text }
end

-- A sentence on the lower part of a card that has no button.
local function cardNote(now: Shown, own: any, lines: number, text: string)
	local large = now.large
	local from = own.below.Position.Y.Offset + lines * (if large then 40 else 24)
	UiKit.text(own.plate.face, text, {
		name = "Note", size = if large then 22 else 16, font = "body", light = "text", wrap = true, fit = true,
		box = UDim2.new(1, if large then -28 else -14, 1, -from - 6), position = UDim2.fromOffset(if large then 14 else 7, from),
	})
end

-- "40 (arrow) 60" from x on, as large as the room allows, at most `size`.
local function change(parent: Instance, from: string, to: string, size: number, x: number, y: number, room: number)
	local high = math.ceil(size * 1.3) -- of the line, also when the text is smaller
	local least = (UiTheme.MIN_TEXT :: any)[Ui.view().kind]
	local a, b
	while true do
		a, b = math.ceil(Ui.textBounds(from, "display", size).X) + 6, math.ceil(Ui.textBounds(to, "display", size).X) + 8
		if a + size + 14 + b <= room or size <= least then
			break
		end
		size -= 1
	end
	UiKit.text(parent, from, { name = "From", size = size, align = LEFT, box = UDim2.fromOffset(a, high), position = UDim2.fromOffset(x, y) })
	UiKit.icon(parent, "arrow", { size = UDim2.fromOffset(size, size), position = UDim2.fromOffset(x + a + 6 + size / 2, y + high / 2), anchor = CENTER, turn = 90, shadow = true })
	UiKit.text(parent, to, { name = "To", size = size, light = "number", align = LEFT, box = UDim2.fromOffset(b, high), position = UDim2.fromOffset(x + a + size + 14, y) })
end

-- A picture with a large number beside it, both in the middle of `parent`.
local function amount(parent: Instance, art: string, text: string, size: number, y: number)
	local side, wide = math.floor(size * 1.3), math.ceil(Ui.textBounds(text, "display", size).X) + 8
	local x = -(side + 8 + wide) / 2
	UiKit.icon(parent, art, { size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, x, 0, y), shadow = true, z = 3 })
	UiKit.text(parent, text, { name = "Amount", size = size, light = "number", align = LEFT, box = UDim2.fromOffset(wide, side), position = UDim2.new(0.5, x + side + 8, 0, y) })
end

-- Actions ---------------------------------------------------------------------

-- The profile comes up to 0.1 s after the server's answer. Until then a button would sell the next level while it
-- still shows the old price, so it goes on waiting.
local function awaitProfile()
	local token = {}
	bought = token
	task.delay(PROFILE_LIMIT, function()
		if bought == token then
			bought, waiting = nil, nil
			render()
		end
	end)
end

local function onProfile()
	if bought then
		bought, waiting = nil, nil
	end
	render()
end

-- id: whose button shows that the server is asked. invoke answers a result, or nil and why not; "silent": it was
-- done and invoke has told so itself.
local function perform(id: string, label: string, invoke: () -> any)
	if waiting then
		return
	end
	waiting = id
	render()
	task.spawn(function()
		local ok, result, reason = pcall(invoke)
		if ok and (result or reason == "silent") then
			awaitProfile()
		else
			waiting = nil
		end
		if not ok then
			Ui.notify(reasonText("error"), "bad")
		elseif result then
			Sounds.play("purchase_success")
			Ui.notify(label, "good")
		elseif reason ~= "silent" then
			Ui.notify(reasonText(reason), "bad")
		end
		render()
	end)
end

local function buy(kind, id, label)
	perform(id, label, function()
		return Remotes.ask("Buy", kind, id)
	end)
end

local function buyAura(auraType, label)
	perform(auraType, label, function()
		return Remotes.ask("BuyAura", auraType)
	end)
end

-- Views: draw(now, profile) fills the empty body; key(profile) names all that it draws -------------

type View = { draw: (Shown, any) -> (), key: (any) -> string }
local views: { [string]: View } = {}

local shopWings: { string } = {}
for id, wing in Catalog.wings do
	if wing.source == "shop" then
		table.insert(shopWings, id)
	end
end
table.sort(shopWings, function(a, b)
	return Catalog.wings[a].price < Catalog.wings[b].price
end)

local function wingStats(now: Shown, own: any, wing: any)
	own.stat("speed", "Speed", Format.short(wing.speed))
	if now.large then -- a phone has room for two lines
		own.stat("power", "Power", Format.short(wing.power))
	end
	own.stat("coin_mult", "Coins", Format.multiplier(wing.coinMult))
end

local function wingName(wing: any): string
	return (string.gsub(wing.name, " Wings$", ""))
end

-- What the Nebula Wings give this player now.
local function nebulaStats(profile): any
	return Rules.wingStats({ wingType = "nebula", mutation = "normal", stars = 0, grade = WingLimit.reached(profile) })
end

-- The Nebula Wings: the one card here that costs Robux, and the one that glows.
local function nebulaGood(now: Shown, profile): Good
	local wing = Catalog.wings.nebula
	return {
		wide = if now.large then 254 else 176, premium = true,
		draw = function(parent, position, size)
			local own = card(parent, position, size, "exclusive", wingName(wing), wingPicture("nebula"), true)
			own.frame.Name = "Card_nebula"
			own.tag("Exclusive", UiTheme.tag.exclusive)
			local text, side = if now.large then 20 else 16, if now.large then 50 else 34
			local half = (Ui.textBounds("Exclusive", "display", text).X + 26) / 2
			local edge = own.picture.Position.Y.Offset + own.picture.Size.Y.Offset
			-- it hangs on the tag's end, beside the word
			StoreUi.crown(own.plate.face, side, UDim2.new(0.5, -half + 7 - side / 2, 0, edge - (if now.large then 6 else 14)))
			LimitNote.over(own.picture, "Grows with each new planet", size.X.Offset + own.picture.Size.X.Offset)
			wingStats(now, own, nebulaStats(profile))
			local button = own.button({ name = "Buy", color = "green", textSize = if now.large then 38 else 20, onClick = function()
				StoreUi.buy("pass", "nebula")
			end })
			follow(now, "nebula", button, function(profile)
				return StoreUi.offer("pass", "nebula", profile.passes.nebula)
			end)
		end,
	}
end

views.wing = {
	key = function(profile) -- which wings do not count in full yet, and what the Nebula Wings have grown to
		local notes = { tostring(WingLimit.reached(profile)) }
		for _, id in shopWings do
			table.insert(notes, LimitNote.of({ wingType = id }) or "")
		end
		return table.concat(notes, "|")
	end,
	draw = function(now, profile)
		local goods: { Good } = {}
		for _, id in shopWings do
			local wing = Catalog.wings[id]
			table.insert(goods, {
				wide = cardWidth(now),
				draw = function(parent, position, size)
					local own = card(parent, position, size, wing.rarity, wingName(wing), wingPicture(id))
					own.frame.Name = "Card_" .. id
					own.tag(titled(wing.rarity), (UiTheme.tag :: any)[wing.rarity])
					local note = LimitNote.of({ wingType = id })
					if note then
						LimitNote.over(own.picture, note, size.X.Offset + own.picture.Size.X.Offset)
					end
					wingStats(now, own, wing)
					local button = own.button({ name = "Buy", text = "Buy", color = "green", onClick = function()
						buy("wing", id, "Bought " .. wing.name)
					end })
					follow(now, id, button, function(profile)
						return priced("Buy", "coins", profile.coins, wing.price)
					end)
				end,
			})
		end
		table.insert(goods, nebulaGood(now, profile))
		cardRow(now, goods)
	end,
}

-- Pickaxes have no rarity; their cards take these colours from the first to the last.
local PICKAXE_COLORS = { "common", "common", "rare", "rare", "legendary", "mythical" }
-- "Supernova Hammer" needs a wider card on a phone.
local function pickaxeWidth(now: Shown, name: string): number
	return math.max(cardWidth(now), if now.large then 0 else math.ceil(Ui.textBounds(name, "display", 16).X) + 20)
end

local BEHIND, AHEAD = 1, 5 -- so many stand beside the one in use; there are too many to look through them all

views.pickaxe = {
	key = function(profile)
		return profile.pickaxe
	end,
	draw = function(now, profile)
		local at = Catalog.pickaxes[profile.pickaxe].order
		local goods: { Good } = {}
		local first = math.max(at - BEHIND, 1)
		for i = first, math.min(at + AHEAD, #Catalog.pickaxeOrder) do
			local id = Catalog.pickaxeOrder[i]
			local pick = Catalog.pickaxes[id]
			local locked = pick.order > at + 1
			table.insert(goods, {
				wide = pickaxeWidth(now, pick.name),
				draw = function(parent, position, size)
					local own = card(parent, position, size, PICKAXE_COLORS[i] or "mythical", pick.name, function(picture)
						local model = pickaxeModel(id)
						if model then
							local view = WingPicture.model(picture, model, { zoom = 0.94, slanted = true })
							view.ZIndex = 3
							view.ImageTransparency = if locked then 0.6 else 0
						else
							artPicture(Assets.items[id], locked)(picture)
						end
					end)
					own.frame.Name = "Card_" .. id
					own.stat("power", "Power", Format.short(pick.power))
					own.stat("crystal", "Ore", "x" .. Format.short(pick.yield))
					if pick.order == at then
						own.tag("Using", "green")
					elseif locked then
						local side = if now.large then 64 else 36
						UiKit.icon(own.picture, "lock", { size = UDim2.fromOffset(side, side), position = UDim2.fromScale(0.5, if now.large then 0.5 else 0.28), anchor = CENTER, shadow = true, z = 5 })
						-- under the two stats; a phone has room for it only over the picture
						UiKit.text(if now.large then own.below else own.picture, "Buy " .. Catalog.pickaxes[Catalog.pickaxeOrder[i - 1]].name .. " first", {
							name = "Reason", size = if now.large then 20 else 16, font = "body", light = "text", wrap = true, fit = true, z = 6,
							box = if now.large then UDim2.new(1, 0, 1, -82) else UDim2.new(1, -8, 0.5, 0), position = if now.large then UDim2.fromOffset(0, 80) else UDim2.new(0, 4, 0.5, 0),
						})
					end
					local button = own.button({ name = "Buy", text = "Buy", color = "green", onClick = function()
						buy("pickaxe", id, "Bought " .. pick.name)
					end })
					follow(now, id, button, function(new)
						if locked then
							return { enabled = false, text = "Locked", art = "lock" }
						elseif pick.order <= at then
							return done(if pick.order == at then "Using" else "Owned")
						end
						return priced("Buy", "coins", new.coins, pick.price)
					end)
				end,
			})
		end
		local fresh = now.goods == nil
		cardRow(now, goods)
		if fresh and now.goods then -- the one in use comes first
			local x = 0
			for i = 1, at - first do
				x += goods[i].wide + (if now.large then 18 else 12)
			end
			startAt(now.goods, now.room.X, x)
		end
	end,
}

local function percent(share: number): string
	return "+" .. math.floor(share * 100 + 0.5) .. "%"
end

type Upgrade = { id: string, name: string, color: string, words: string, levels: { any }, from: (any) -> string, to: (any, any) -> string, bought: string }
local UPGRADES: { Upgrade } = {
	{
		id = "backpack", name = "Backpack", color = "blue", words = "Room for more ore", levels = Catalog.backpack.levels, bought = "Backpack upgraded",
		from = function(profile)
			return Format.short(Rules.backpackCapacity(profile))
		end,
		to = function(profile, level)
			return Format.short(level.capacity + (if profile.passes.backpack then Catalog.constants.backpackPassBonus else 0))
		end,
	},
	{
		id = "blast", name = "Blast", color = "purple", words = "Hit guardians harder", levels = Catalog.blast.levels, bought = "Blast upgraded",
		from = function(profile)
			local level = Catalog.blast.levels[profile.upgrades.blast]
			return percent(if level then level.bonus else 0)
		end,
		to = function(_profile, level)
			return percent(level.bonus)
		end,
	},
}

views.upgrade = {
	key = function(profile)
		return `{profile.upgrades.backpack}|{profile.upgrades.blast}|{profile.passes.backpack}`
	end,
	draw = function(now, profile)
		local large = now.large
		local gap = if large then 16 else 12
		local wide = math.min(if large then 508 else 376, math.floor((now.room.X - 3 * gap) / 2) + (if large then 8 else 0))
		local high = if large then 300 else math.min(226, now.room.Y - 10)
		local x = math.floor((now.room.X - 2 * wide - gap) / 2)
		local y = if large then math.floor((now.room.Y - high - 18) / 2) else 4
		for i, upgrade in UPGRADES do
			local level = profile.upgrades[upgrade.id]
			local nextLevel = upgrade.levels[level + 1]
			local plate = UiKit.plate(now.body, upgrade.color, {
				name = "Card_" .. upgrade.id, size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x + (i - 1) * (wide + gap), y),
				corner = if large then 18 else 13, stroke = if large then 5 else 4, lip = if large then 9 else 6, rays = true, gloss = false,
			})
			plate.frame.ZIndex = 2
			local face = plate.face
			UiKit.text(face, upgrade.name, { name = "Name", size = if large then 36 else 22, box = UDim2.new(1, -16, 0, if large then 50 else 30), position = UDim2.fromOffset(8, if large then 4 else 2) })
			local side = if large then 156 else 92
			local pad = if large then 16 else 10
			local top = if large then 58 else 36
			local ground = StoreUi.ground(face, upgrade.color, { size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(pad, top) })
			StoreUi.halo(ground, upgrade.color)
			UiKit.icon(ground, Assets.items[upgrade.id], { size = UDim2.fromScale(0.82, 0.82), position = MIDDLE, anchor = CENTER, shadow = true, z = 3 })
			local right = pad + side + (if large then 20 else 12)
			local room = wide - right - pad
			UiKit.text(face, upgrade.words, {
				name = "Words", size = if large then 22 else 16, font = "body", light = "text", align = LEFT, fit = true,
				box = UDim2.fromOffset(room, if large then 30 else 22), position = UDim2.fromOffset(right, top),
			})
			local from = upgrade.from(profile)
			local line = top + (if large then 36 else 24)
			if nextLevel then
				change(face, from, upgrade.to(profile, nextLevel), if large then 44 else 26, right, line, room)
			else
				UiKit.text(face, from, { name = "From", size = if large then 44 else 26, light = "number", align = LEFT, box = UDim2.fromOffset(room, if large then 58 else 34), position = UDim2.fromOffset(right, line) })
			end
			local thick = if large then 34 else 24
			UiKit.bar(face, "green", {
				name = "Level", size = UDim2.fromOffset(room - 4, thick), position = UDim2.fromOffset(right, top + side - thick - 2), textSize = if large then 22 else 16, stroke = 3,
			}).set(level / #upgrade.levels, `Level {level} of {#upgrade.levels}`)
			local button = UiKit.button(plate.frame, {
				name = "Buy", text = "Upgrade", color = "green", size = UDim2.new(1, -2 * pad, 0, if large then 64 else 50),
				position = UDim2.new(0, pad, 1, if large then -46 else -62), textSize = if large then 34 else 22, onClick = function()
					buy("upgrade", upgrade.id, upgrade.bought)
				end,
			})
			follow(now, upgrade.id, button, function(new)
				return if nextLevel then priced("Upgrade", "coins", new.coins, nextLevel.price) else done("Max")
			end)
		end
	end,
}

local shopAuras: { string } = {}
for id in Catalog.auras do
	table.insert(shopAuras, id)
end
table.sort(shopAuras, function(a, b)
	local one, two = Catalog.auras[a], Catalog.auras[b]
	if (one.price or math.huge) ~= (two.price or math.huge) then
		return (one.price or math.huge) < (two.price or math.huge)
	end
	return one.coinMult < two.coinMult
end)

local function aurasOf(profile, id: string): number
	local count = 0
	for _, aura in profile.auras do
		count += if aura.auraType == id then 1 else 0
	end
	return count
end

views.aura = {
	key = function(profile)
		local parts = { tostring(Explore.isDiscovered(profile, "whisper_nebula")) }
		for _, id in shopAuras do
			table.insert(parts, tostring(aurasOf(profile, id)))
		end
		return table.concat(parts, "|")
	end,
	draw = function(now, profile)
		local goods: { Good } = {}
		for _, id in shopAuras do
			local aura = Catalog.auras[id]
			local count = aurasOf(profile, id)
			table.insert(goods, {
				wide = cardWidth(now),
				draw = function(parent, position, size)
					local dark = not aura.price and count == 0
					local own = card(parent, position, size, aura.tier, (string.gsub(aura.name, " Aura$", "")), artPicture(Assets.items[id], dark))
					own.frame.Name = "Card_" .. id
					own.tag(titled(aura.tier), (UiTheme.tag :: any)[aura.tier])
					own.stat("coin_mult", "Coins", Format.multiplier(aura.coinMult))
					if aura.price then
						own.stat("aura", "You have", tostring(count))
						local button = own.button({ name = "Buy", text = "Buy", color = "green", onClick = function()
							buyAura(id, "Bought " .. aura.name)
						end })
						follow(now, id, button, function(new)
							return priced("Buy", "aura", new.auraPoints, aura.price, `{Format.short(new.auraPoints)}/{Format.short(aura.price)}`)
						end)
					elseif count > 0 then
						cardNote(now, own, 1, "You found it!")
					elseif aura.source == "place" then
						cardNote(now, own, 1, if Explore.isDiscovered(profile, "whisper_nebula") then "Find it in the Whisper Nebula" else "Hidden far out in space")
					else
						cardNote(now, own, 1, "Meditate in the Aura Zone to find it")
					end
				end,
			})
		end
		cardRow(now, goods)
	end,
}

---------------------------------------------------------------- the Merchant
local TIER_COLORS = { common = "common", uncommon = "rare", special = "legendary", outland = "mythical" }

local function sellAll()
	perform("sell", "Sold", function()
		local gained, reason = Remotes.ask("SellAll")
		if gained and gained > 0 then
			Sounds.play("coins_sell")
			-- `reason` is then what of it the crew has brought
			local crew = if type(reason) == "number" and reason >= 1 then `, +{Format.short(reason)} from your crew` else ""
			Ui.notify("Sold for " .. Format.short(gained) .. " Coins" .. crew, "good")
			return nil, "silent"
		elseif gained == 0 then
			return nil, "empty"
		end
		return nil, reason
	end)
end

-- What a tap on a mineral's button does, by Rules.lockOf, and what it asks for.
local function lockLook(id: string, lockOf: string?): (string, any)
	local need = Rules.evolveNeeds(id)
	if lockOf == "some" then
		return "Keep all", true
	elseif lockOf == "all" then
		return "Don't keep", false -- it sells nothing by itself
	elseif need then
		return `Keep {need}`, "auto"
	end
	return "Keep", true
end

-- What happens to `count` of it with "Sell all", over that button.
local function lockState(count: number, kept: number, coins: number): string
	if kept == 0 then
		return "Sells for " .. Format.short(coins)
	end
	return if kept < count then `{Format.short(kept)} of {Format.short(count)} kept` else "Kept"
end

local function lock(id: string, to: any)
	perform("lock_" .. id, "", function()
		local ok, reason = Remotes.ask("LockMineral", id, to)
		if ok and to == "auto" then
			Ui.notify(`Keeps {Rules.evolveNeeds(id)} to evolve wings`)
		end
		return nil, if ok then "silent" else reason
	end)
end

local function minerals(profile): { string }
	local ids = {}
	for id, count in profile.minerals do
		if Catalog.minerals[id] and count > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Catalog.minerals[a].value < Catalog.minerals[b].value
	end)
	return ids
end

views.merchant = {
	key = function(profile)
		local parts = { tostring(Rules.coinMultiplier(profile)), tostring(Rules.crewNote(profile)) }
		for _, id in minerals(profile) do
			table.insert(parts, `{id}={profile.minerals[id]}{Rules.lockOf(profile, id) or ""}`)
		end
		return table.concat(parts, "|")
	end,
	draw = function(now, profile)
		local large, room = now.large, now.room
		local ids = minerals(profile)
		if #ids == 0 then
			local side = if large then 200 else 110
			local y = math.floor((room.Y - side - (if large then 60 else 40)) / 2)
			UiKit.icon(now.body, "backpack", { size = UDim2.fromOffset(side, side), position = UDim2.new(0.5, 0, 0, y), anchor = Vector2.new(0.5, 0), shadow = true })
			UiKit.text(now.body, "Mine crystals first", { name = "Empty", size = if large then 34 else 24, box = UDim2.new(1, -20, 0, if large then 48 else 34), position = UDim2.fromOffset(10, y + side + 8) })
			return
		end
		local mult = Rules.coinMultiplier(profile)
		local gap = if large then 12 else 8
		local panelWide = if large then 344 else 204
		local tilesWide = room.X - panelWide - 2 * gap
		-- From above: tile, name (not on a phone), worth, button. Two whole rows on a computer; on a phone the
		-- second one is cut in the middle of its pictures, which shows that there is more.
		local cols = math.max(1, math.floor((tilesWide - gap) / (if large then 160 else 120)))
		local wide = math.floor((tilesWide - gap) / cols) - gap
		local high, line, press = if large then 98 else 80, if large then 22 else 20, if large then 48 else 52
		local below = high + 3 + (if large then line else 0)
		local step = below + line + 2 + press + (if large then 10 else 8)
		local first = if large then 6 else 8
		-- a little wider than the tiles need: the scroll bar stands beside them
		local frame = goodsFrame(now, false, UDim2.new(), UDim2.new(0, tilesWide + gap / 2, 1, 0), UDim2.fromOffset(0, first + math.ceil(#ids / cols) * step))
		local base = 0
		for i, id in ids do
			local mineral, count, lockOf = Catalog.minerals[id], profile.minerals[id], Rules.lockOf(profile, id)
			local kept = Rules.kept(profile, id)
			local worth = mineral.value * (count - kept)
			base += worth
			local x, y = gap + (i - 1) % cols * (wide + gap), first + (i - 1) // cols * step
			local function text(name: string, words: string, at: number, ink: string)
				UiKit.text(frame, words, {
					name = name, size = if large then 18 else 16, ink = ink, fit = true,
					box = UDim2.fromOffset(wide + 2 * gap, line), position = UDim2.fromOffset(x - gap, y + at),
				})
			end
			UiKit.tile(frame, { w = wide, h = high, color = (TIER_COLORS :: any)[mineral.tier] or "common", art = Assets.items[id], amount = "x" .. Format.short(count), position = UDim2.fromOffset(x, y) }).Name = "Mineral_" .. id
			if large then
				text("Name_" .. id, mineral.name, high + 3, "text")
			end
			text("Worth_" .. id, lockState(count, kept, worth * mult), below, if worth > 0 then "price" else "muted")
			local words, to = lockLook(id, lockOf)
			local button = UiKit.button(frame, {
				name = "Lock_" .. id, text = words, art = if to == false then "coins" else "lock", color = if to == false then "sky" else "gold",
				stack = not large, artSize = if large then nil else 28, textSize = if large then 20 else 16, lip = 5, corner = 11, stroke = 3,
				size = UDim2.fromOffset(wide, press), position = UDim2.fromOffset(x, y + below + line + 2),
				onClick = function()
					lock(id, to)
				end,
			})
			follow(now, "lock_" .. id, button, function()
				return { enabled = true }
			end)
		end

		local crew = if base > 0 then math.floor(Rules.crewNote(profile) * mult) else 0
		local total = base * mult + crew
		local panelHigh = if large then room.Y - 44 else room.Y - 10
		local plate = UiKit.plate(now.body, "blue", {
			name = "Total", size = UDim2.fromOffset(panelWide, panelHigh), position = UDim2.fromOffset(room.X - panelWide - gap, if large then 14 else 4),
			corner = if large then 18 else 13, stroke = if large then 5 else 4, lip = if large then 9 else 6, rays = true, gloss = false,
		})
		plate.frame.ZIndex = 2
		local face = plate.face
		if large then
			UiKit.text(face, "You get", { size = 32, box = UDim2.new(1, -20, 0, 44), position = UDim2.fromOffset(10, 8) })
			local up = if crew >= 1 then 42 else 0 -- room for one line more
			local ground = StoreUi.ground(face, "gold", { size = UDim2.new(1, -28, 0, 166 - up), position = UDim2.fromOffset(14, 58) })
			StoreUi.halo(ground, "gold")
			UiKit.icon(ground, "coinpack_medium", { size = UDim2.fromScale(0.9, 0.9), position = MIDDLE, anchor = CENTER, shadow = true, z = 3 })
			amount(face, "coins", Format.short(total), 40, 232 - up)
			UiKit.stat(face, "coin_mult", "Your bonus", Format.multiplier(mult), { size = UDim2.new(1, -28, 0, 36), position = UDim2.fromOffset(14, 294 - up) })
			if crew >= 1 then
				UiKit.stat(face, "heart", "Crew bonus", "+" .. Format.short(crew), { size = UDim2.new(1, -28, 0, 36), position = UDim2.fromOffset(14, 294) }).Name = "Crew"
			end
		else
			UiKit.text(face, "You get", { size = 20, box = UDim2.new(1, -12, 0, 28), position = UDim2.fromOffset(6, 6) })
			amount(face, "coins", Format.short(total), 28, 42)
			UiKit.stat(face, "coin_mult", "Bonus", Format.multiplier(mult), { size = UDim2.new(1, -16, 0, 30), position = UDim2.fromOffset(8, if crew >= 1 then 88 else 96), textSize = 16, valueSize = 18 })
			if crew >= 1 then
				UiKit.stat(face, nil, "Crew bonus", "+" .. Format.short(crew), { size = UDim2.new(1, -16, 0, 30), position = UDim2.fromOffset(8, 122), textSize = 16, valueSize = 18 }).Name = "Crew"
			end
		end
		local button = UiKit.button(plate.frame, {
			name = "Sell", text = "Sell all", color = "green", size = UDim2.new(1, if large then -24 else -12, 0, if large then 72 else 56),
			position = UDim2.new(0, if large then 12 else 6, 1, if large then -48 else -68), textSize = if large then 40 else 24, onClick = sellAll,
		})
		follow(now, "sell", button, function()
			return { enabled = total > 0, text = if total > 0 then "Sell all" else "All kept" }
		end)
	end,
}

---------------------------------------------------------------- the planet gate
views.planet = {
	key = function(profile)
		return `{planetId}|{profile.unlocked[planetId] == true}|{Explore.flyOnce(profile, planetId)}`
	end,
	draw = function(now, profile)
		local large, body = now.large, now.body
		local planet = Catalog.planets[planetId]
		if not planet then
			UiKit.text(body, "Unknown planet", { size = 28, ink = "muted" })
			return
		end
		local flight = Explore.flyOnce(profile, planetId)
		local side, pad = if large then 260 else 150, if large then 24 else 14
		UiKit.tile(body, { size = side, color = "night", art = Assets.items[planetId], position = UDim2.fromOffset(pad, math.floor((now.room.Y - side) / 2)) })
		local x = 2 * pad + side
		local function text(name: string, words: string, y: number, high: number, props: any)
			props.name, props.align, props.fit = name, LEFT, true
			props.box, props.position = UDim2.new(1, -x - pad, 0, high), UDim2.fromOffset(x, y)
			UiKit.text(body, words, props)
		end
		text("Name", planet.name, if large then 14 else 4, if large then 58 else 38, { size = if large then 44 else 28 })
		local names = {}
		for _, tier in { "common", "uncommon", "special" } do
			table.insert(names, Catalog.minerals[planet.minerals[tier]].name)
		end
		text("There", `{names[1]}, {names[2]} and {names[3]}. Guardian: {Catalog.bosses[planet.boss].name}.`, if large then 76 else 44, if large then 58 else 42, { size = if large then 22 else 16, ink = "text", wrap = true })
		if flight then
			text("Flight", flight, if large then 208 else 90, if large then 56 else 60, { size = if large then 22 else 16, ink = "accent", wrap = true })
		end
		if large then -- what one can mine there, and who guards it
			for i, tier in { "common", "uncommon", "special" } do
				UiKit.icon(body, Assets.items[planet.minerals[tier]], { size = UDim2.fromOffset(60, 60), position = UDim2.fromOffset(x + (i - 1) * 72, 142), shadow = true })
			end
			UiKit.icon(body, "skull", { size = UDim2.fromOffset(60, 60), position = UDim2.fromOffset(x + 3 * 72, 142), shadow = true })
		end
		local size = if large then Vector2.new(340, 76) else Vector2.new(220, 56)
		local button = UiKit.button(body, {
			name = "Unlock", text = "Unlock", color = "green", size = UDim2.fromOffset(size.X, size.Y),
			position = UDim2.fromOffset(x, now.room.Y - size.Y - (if large then 14 else 8)), textSize = if large then 38 else 22, onClick = function()
				buy("planet", planetId, planet.name .. " unlocked" .. (if flight then ". " .. flight else ""))
			end,
		})
		follow(now, planetId, button, function(new)
			return if new.unlocked[planetId] then done("Unlocked") else priced("Unlock", "coins", new.coins, planet.unlockCost)
		end)
	end,
}

---------------------------------------------------------------- "?": the chances
-- Says what a bought wing's mutation can be, or how likely an aura is. The server decides; this only explains.
local function drawHelp(now: Shown, profile: any)
	local large, room = now.large, now.room
	local list = {}
	local head: string
	if now.mode == "wing" then
		-- nil means the server has not said yet, which it treats as restricted
		if Players.LocalPlayer:GetAttribute("PaidRandomRestricted") ~= false then
			head = MutationNote.text("bought", true)
		else
			head = "Each bought wing is one of these. Luck decides which:"
			for _, id in Catalog.mutationOrder do
				local mutation = Catalog.mutations[id]
				table.insert(list, { name = mutation.name, chance = mutation.chance, color = (UiTheme.mutation :: any)[id] or "steel", text = "Coins " .. Format.multiplier(mutation.coinMult) })
			end
		end
	else
		head = `Meditate in the Aura Zone to find auras. You have {#profile.auras} of {Catalog.constants.auraLimit}.`
		for _, entry in Catalog.auraTiers do
			table.insert(list, { name = titled(entry.tier), chance = entry.chance, color = entry.tier, text = "each minute" })
		end
	end
	local y = if large then 40 else 8
	local headHigh = if #list == 0 then room.Y - 2 * y - 80 elseif large then 80 else 46
	UiKit.text(now.body, head, {
		name = "Help", size = if large then 30 else 18, ink = "text", wrap = true, fit = true, box = UDim2.new(1, if large then -80 else -24, 0, headHigh), position = UDim2.fromOffset(if large then 40 else 12, y),
	})
	local gap = if large then 16 else 8
	local wide = math.floor(math.min(if large then 220 else 150, (room.X - gap) / math.max(#list, 1) - gap))
	local top = y + headHigh + (if large then 20 else 4)
	local above = room.Y - (if large then 22 + 72 + 16 else 6 + 52 + 8) -- where "Got it" begins, and a gap
	local high = math.min(if large then 220 else 104, above - top)
	local x = math.floor((room.X - #list * (wide + gap) + gap) / 2)
	for i, entry in list do
		local plate = UiKit.plate(now.body, entry.color, {
			name = "Chance", size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x + (i - 1) * (wide + gap), top),
			corner = if large then 18 else 12, stroke = if large then 5 else 3, lip = if large then 9 else 5, rays = true, gloss = false,
		})
		plate.frame.ZIndex = 2
		UiKit.text(plate.face, entry.name, { size = if large then 28 else 18, fit = true, box = UDim2.new(1, -8, 0.3, 0), position = UDim2.new(0, 4, 0.03, 0) })
		UiKit.text(plate.face, string.format("%g%%", entry.chance), { size = if large then 52 else 28, light = "number", fit = true, box = UDim2.new(1, -8, 0.38, 0), position = UDim2.new(0, 4, 0.32, 0) })
		UiKit.text(plate.face, entry.text, { size = if large then 22 else 16, font = "body", light = "text", fit = true, box = UDim2.new(1, -8, 0.26, 0), position = UDim2.new(0, 4, 0.7, 0) })
	end
	UiKit.button(now.body, {
		name = "Back", text = "Got it", color = "green", size = if large then UDim2.fromOffset(280, 72) else UDim2.fromOffset(200, 52), textSize = if large then 40 else 24,
		position = UDim2.new(0.5, 0, 1, if large then -22 else -6), anchor = Vector2.new(0.5, 1), onClick = function()
			now.help = false
			render()
		end,
	})
end

---------------------------------------------------------------- drawing
function render()
	local now = shown
	if not now then
		return
	end
	local profile = State.get()
	if not profile then
		return -- drawn when it arrives
	end
	local count = if MODES[now.mode].points then profile.auraPoints else profile.coins
	now.counter.set(Format.short(count), count)
	if now.helpButton then
		UiKit.setButton(now.helpButton, { selected = now.help })
	end
	local view = views[now.mode]
	local drawn = if now.help
		then `help|{Players.LocalPlayer:GetAttribute("PaidRandomRestricted")}|{#profile.auras}`
		else "goods|" .. view.key(profile)
	if drawn ~= now.drawn then
		now.drawn, now.used = drawn, false
		table.clear(now.update)
		for _, child in now.body:GetChildren() do
			if child ~= now.goods and not child:IsA("UIComponent") then
				child:Destroy()
			end
		end
		if now.help then
			drawHelp(now, profile)
		else
			view.draw(now, profile)
		end
		if now.goods and not now.used then
			now.goods:Destroy()
			now.goods = nil
		end
	end
	for _, f in now.update do
		f(profile)
	end
end

local function show(mode: string, window: any, body: Frame)
	local props = MODES[mode]
	local large = Ui.view().kind ~= "phone"
	UiKit.clear(window.head)
	local wide, high = if large then 216 else 150, if large then 54 else 38
	local now: Shown = {
		mode = mode, window = window, body = body, large = large, room = StoreUi.room(body), help = false, helpButton = nil,
		used = false, update = {}, drawn = nil, goods = nil,
		counter = UiKit.counter(window.head, {
			art = if props.points then "aura" else "coins", color = if props.points then "purple" else "gold", format = Format.short,
			size = UDim2.fromOffset(wide, high), position = UDim2.new(1, -wide, 0, if large then 0 else 1), textSize = if large then 32 else 22,
		}),
	}
	if props.help then
		local side = if large then 52 else 48
		now.helpButton = UiKit.button(window.head, {
			name = "Help", text = "?", color = "sky", size = UDim2.fromOffset(side, side), corner = 12, textSize = 32,
			position = UDim2.new(1, -wide - side - (if large then 24 else 18), 0, if large then 0 else -4), onClick = function()
				now.help = not now.help
				render()
			end,
		})
	end
	shown = now
	render()
end

-- Made when it is opened for the first time.
local function windowOf(mode: string): any
	local props = MODES[mode]
	local window = Ui.window(props.window, { title = props.title, art = props.art, w = props.w, h = props.h, phone = props.phone })
	Ui.addPage(props.window, {
		id = mode, title = props.title, art = props.art, order = 1,
		show = function(body)
			show(mode, window, body)
		end,
		hide = function()
			shown = nil
		end,
	})
	return window
end

-- Opening ---------------------------------------------------------------------

local function characterPosition()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local TAGS = {
	{ "WingShop", "wing" },
	{ "PickaxeShop", "pickaxe" },
	{ "UpgradeShop", "upgrade" },
	{ "Merchant", "merchant" },
	{ "PlanetGate", "planet" },
	{ "AuraShop", "aura" },
}

local windows: { [string]: any } = {}

local function open(mode: string, id: any)
	windows[mode] = windows[mode] or windowOf(mode)
	local window = windows[mode]
	if window.isOpen() and planetId ~= id then
		window.close(true) -- another gate
	end
	planetId = id
	openedAt = characterPosition()
	window.open()
end

local function onPrompt(prompt, triggerer)
	if triggerer ~= Players.LocalPlayer then
		return
	end
	local current = prompt.Parent
	while current and current ~= workspace do
		for _, entry in TAGS do
			if CollectionService:HasTag(current, entry[1]) then
				open(entry[2], if entry[2] == "planet" then current:GetAttribute("PlanetId") else nil)
				return
			end
		end
		current = current.Parent
	end
end

function ShopUi.start()
	State.onChange(onProfile)
	Prices.onChange(render)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(render)
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	RunService.Heartbeat:Connect(function()
		if shown and openedAt then
			local position = characterPosition()
			if position and (position - openedAt).Magnitude > CLOSE_DISTANCE then
				shown.window.close()
			end
		end
	end)
end

return ShopUi

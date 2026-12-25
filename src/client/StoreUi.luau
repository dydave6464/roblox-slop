-- The Robux store: passes as rainbow cards, coin packs as gold ones. A price comes from Roblox (Prices) or does
-- not show at all, and nothing can be bought without one. Nothing here has a random result.
-- ShopUi uses the first part too: the Nebula Wings also stand in the wing shop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Prices = require(script.Parent.Prices)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Format = require(Shared:WaitForChild("Format"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local Rules = require(Shared:WaitForChild("Rules"))
local SoundRules = require(Shared:WaitForChild("SoundRules"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local StoreUi = {}

local CENTER = Vector2.new(0.5, 0.5)
local MIDDLE = UDim2.fromScale(0.5, 0.5)

local wanted = {} -- pass keys asked for this session
local info: any = nil -- what the server said last; nil: nothing

---------------------------------------------------------------- pieces ShopUi uses too
-- The light colour of a plate or rarity; "exclusive": the pink of premium goods.
function StoreUi.tone(name: string): Color3
	local plate = (UiTheme.plates :: any)[name] or (UiTheme.rarity :: any)[name]
	local c = if plate then plate.top else UiTheme.premiumGlow
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- The room in a window's body in design pixels. From the sizes that were set: nothing has to be drawn yet.
function StoreUi.room(body: Frame): Vector2
	local frame = (body.Parent :: Frame).Size
	return Vector2.new(frame.X.Offset + body.Size.X.Offset, frame.Y.Offset + body.Size.Y.Offset)
end

-- A soft light behind the thing in a picture. Premium goods have a white one that breathes: pink would swallow
-- the Nebula Wings.
function StoreUi.halo(picture: GuiObject, color: string)
	local light = UiKit.icon(picture, "glow", { tint = StoreUi.tone(if color == "exclusive" then "white" else color), size = UDim2.fromScale(1.15, 1.15), position = MIDDLE, anchor = CENTER, z = 1 })
	light.Name = "Halo"
	light.ImageTransparency = 0.2
	if color == "exclusive" then
		local elapsed = 0
		UiKit.animate(light, function(dt)
			elapsed += dt
			local wave = 0.5 + 0.5 * math.sin(elapsed * 2.1) -- once in 3 s
			light.ImageTransparency = 0.45 - 0.45 * wave
			light.Size = UDim2.fromScale(1.05 + 0.25 * wave, 1.05 + 0.25 * wave)
		end, false, function()
			light.ImageTransparency, light.Size = 0.2, UDim2.fromScale(1.15, 1.15)
		end)
	end
end

-- The white ground of a picture, with rays and light in one colour. Answers what the picture goes into.
function StoreUi.ground(parent: Instance, color: string, props: { size: UDim2, position: UDim2 }): Frame
	local plate = UiKit.plate(parent, "white", { name = "Ground", size = props.size, position = props.position, corner = 12, stroke = 3, lip = 0, gloss = false })
	-- 5 inside: there its square corners lie within the round ones
	local rays = UiKit.icon(plate.face, "rays", { tint = StoreUi.tone(color), size = UDim2.new(1, -10, 1, -10), position = UDim2.fromOffset(5, 5), z = 0 })
	rays.ScaleType = Enum.ScaleType.Crop
	rays.ImageTransparency = 0.7
	return plate.face
end

-- The crown of premium goods, its middle at `position`.
function StoreUi.crown(parent: Instance, side: number, position: UDim2)
	UiKit.icon(parent, "crown", { size = UDim2.fromOffset(side, side), position = position, anchor = CENTER, shadow = true, turn = -14, z = 8 }).Name = "Crown"
end

-- A frame that scrolls; whoever fills it sets its CanvasSize and places things itself.
function StoreUi.scroller(parent: Instance, across: boolean, position: UDim2, size: UDim2): ScrollingFrame
	local frame = Instance.new("ScrollingFrame")
	frame.Name = "Goods"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Position = position
	frame.Size = size
	frame.CanvasSize = UDim2.new()
	frame.ScrollingDirection = if across then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y
	UiKit.bareScroll(frame)
	frame.Parent = parent
	return frame
end

local function robuxText(robux: number): string
	local text = string.format("%d", robux)
	repeat
		local n
		text, n = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	until n == 0
	return text
end

-- What a button for Robux shows now, for UiKit.setButton. narrow: there is no room for the long words.
function StoreUi.offer(kind: string, key: string, owned: boolean?, narrow: boolean?): any
	local state = { enabled = false, busy = false, need = false, progress = false, price = false :: any, art = false :: any, text = "" }
	if owned then
		state.text, state.art = "Owned", "check"
		return state
	end
	local answer, robux = Prices.get(kind, key)
	if answer == "price" and robux then
		state.enabled = true
		state.price = { art = "robux", text = robuxText(robux) }
	elseif answer == "asking" then
		state.busy = true
	elseif answer == "soon" then
		state.text = "Coming soon"
	else
		state.text = if narrow then "Not on sale" else "Not for sale now"
	end
	return state
end

-- Asks the server to open Roblox's own window for it.
function StoreUi.buy(kind: string, key: string)
	if kind == "pass" then
		wanted[key] = true
	end
	-- with the number on the screen: the server opens no prompt for a pack that is worth less by now
	local entry = kind == "pack" and info and info.packs[key]
	Remotes.event("StoreBuy"):FireServer(kind, key, entry and entry.coins or nil)
end

---------------------------------------------------------------- the store
local PACKS = { "small", "medium", "large" }
local PACKS_NOTE = "A pack is worth minutes of your normal mining, so it gives more Coins on later planets."
local PASSES = { "nebula", "coins2x", "backpack", "meditation2x", "storage", "cubes" }
-- text: one sentence. wings: these are the picture. tint: white pictures need a colour on the white ground.
local PASS: { [string]: { text: string, wings: { string }?, tint: string? } } = {
	nebula = { text = "Exclusive wings that grow stronger with each new planet.", wings = { "nebula" } },
	coins2x = { text = "Doubles all the Coins you earn." },
	backpack = { text = "Adds 100 slots to your backpack." },
	meditation2x = { text = "Doubles your meditation income.", tint = "purple" },
	storage = { text = "Adds 60 places in your wing storage.", wings = { "mechanical", "void", "fire" } },
	cubes = { text = "Adds a second row of cubes." },
}

type Pack = { card: Frame, stat: (string) -> (), worth: TextLabel, best: Frame? }
type Shown = { large: boolean, body: Frame, buttons: { [string]: (any) -> () }, packs: { [string]: Pack }, coins: any?, note: TextLabel?, goods: ScrollingFrame }

local window: any = nil
local shown: Shown? = nil
local failed = false -- it was asked and did not answer
local refreshing, stale = false, false
local purchases = nil -- what the last profile said was bought

local function owned(key: string): boolean
	local profile = State.get()
	local entry = info and info.passes[key]
	return (profile ~= nil and profile.passes[key] == true) or (entry ~= nil and entry.owned == true)
end

-- The plate, name and price button that passes and packs share. Heights: name, ground, button.
local function card(now: Shown, kind: string, key: string, color: string, x: number, y: number, wide: number, high: number)
	local large = now.large
	local plate = UiKit.plate(now.goods, color, {
		name = kind .. "_" .. key, size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x, y),
		corner = if large then 18 else 13, stroke = if large then 5 else 4, lip = if large then 9 else 6, rays = true, gloss = false,
	})
	local side = if large then 12 else 7
	local buttonHigh, over = if large then 64 else 48, if large then 18 else -6
	local button = UiKit.button(plate.frame, {
		name = "Buy", color = "green", size = UDim2.new(1, -2 * side, 0, buttonHigh), position = UDim2.new(0, side, 1, over - buttonHigh),
		textSize = if large then 34 elseif wide < 200 then 17 else 20, onClick = function()
			StoreUi.buy(kind, key)
		end,
	})
	now.buttons[kind .. ":" .. key] = function(state: any)
		UiKit.setButton(button, state)
	end
	return plate, side
end

local function drawPass(now: Shown, key: string, x: number, y: number, wide: number, high: number)
	local large = now.large
	local look = PASS[key]
	local plate, side = card(now, "pass", key, "exclusive", x, y, wide, high)
	UiKit.premium(plate)
	local crown = if large then 56 else 36
	StoreUi.crown(plate.frame, crown, if large then UDim2.fromOffset(14, 8) else UDim2.fromOffset(6, 8))
	UiKit.text(plate.face, Monetization.passes[key].name, {
		name = "Name", size = if large then 28 else 18, fit = true,
		box = UDim2.new(1, if large then -64 else -31, 0, if large then 40 else 28), position = UDim2.fromOffset(if large then 44 else 25, if large then 4 else 2),
	})
	local groundHigh = if large then 146 else 126
	local ground = StoreUi.ground(plate.face, "exclusive", {
		size = UDim2.new(1, -2 * side, 0, groundHigh), position = UDim2.fromOffset(side, if large then 46 else 33),
	})
	local inner = wide - 2 * side
	local pictureWide = math.floor(math.min(groundHigh, inner * (if large then 0.48 else 0.4)))
	local picture = Instance.new("Frame")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.new(0, pictureWide, 1, 0)
	picture.Position = UDim2.fromOffset(4, 0)
	picture.ZIndex = 2
	picture.Parent = ground
	StoreUi.halo(picture, "exclusive")
	if look.wings then
		local count = #look.wings
		for i, wing in look.wings do -- several: one below the other, to the left and to the right
			local view = WingPicture.wing(picture, { wingType = wing })
			view.ZIndex = 3
			if count > 1 then
				view.AnchorPoint = CENTER
				view.Size = UDim2.fromScale(0.72, 0.5)
				view.Position = UDim2.fromScale(if i % 2 == 1 then 0.4 else 0.62, 0.22 + (i - 1) * 0.56 / (count - 1))
			end
		end
	else
		local tint = if look.tint then (UiTheme.plates :: any)[look.tint].bottom else nil
		UiKit.icon(picture, Assets.items[key], {
			size = UDim2.fromScale(0.82, 0.82), position = MIDDLE, anchor = CENTER, shadow = true, z = 3,
			tint = if tint then Color3.fromRGB(tint[1], tint[2], tint[3]) else nil,
		})
	end
	UiKit.text(ground, look.text, {
		name = "Sentence", size = if large then 20 else 16, ink = "text", wrap = true, fit = true, align = Enum.TextXAlignment.Left,
		box = UDim2.new(1, -(pictureWide + 14), 1, -8), position = UDim2.fromOffset(pictureWide + 8, 4),
	})
end

local function drawPack(now: Shown, key: string, x: number, y: number, wide: number, high: number)
	local large = now.large
	local plate, side = card(now, "pack", key, "gold", x, y, wide, high)
	local name = Monetization.packs[key].name
	UiKit.text(plate.face, if large then name else (string.gsub(name, " Coin Pack$", " Pack")), {
		name = "Name", size = if large then 26 else 18, fit = true, box = UDim2.new(1, -12, 0, if large then 40 else 28), position = UDim2.fromOffset(6, if large then 4 else 2),
	})
	local top, groundHigh = if large then 46 else 33, if large then 106 else 58
	local ground = StoreUi.ground(plate.face, "gold", { size = UDim2.new(1, -2 * side, 0, groundHigh), position = UDim2.fromOffset(side, top) })
	StoreUi.halo(ground, "gold")
	UiKit.icon(ground, Assets.items[key], { size = UDim2.fromScale(0.94, 0.94), position = MIDDLE, anchor = CENTER, shadow = true, z = 3 })
	local strip: Frame? = nil
	local text = ""
	local below = top + groundHigh + (if large then 43 else 32) -- the strip with the Coins
	now.packs[key] = {
		card = plate.frame,
		worth = UiKit.text(plate.face, "", {
			name = "Worth", size = if large then 20 else 16, font = "body", light = "text", wrap = true, fit = true,
			box = UDim2.new(1, -2 * side, 0, if large then 52 else 44), position = UDim2.fromOffset(side, below),
		}),
		stat = function(value: string)
			if value ~= text then
				text = value
				if strip then
					strip:Destroy()
				end
				strip = UiKit.stat(plate.face, "coins", if large then "Coins" else "", value, {
					size = UDim2.new(1, -2 * side, 0, if large then 34 else 26), position = UDim2.fromOffset(side, top + groundHigh + (if large then 7 else 5)),
					valueSize = if large then 26 else 18,
				})
			end
		end,
	}
end

-- The pack with the most Coins for a Robux; nil until all prices and amounts are known.
local function bestPack(): string?
	local best, most = nil, 0
	for _, key in PACKS do
		local answer, robux = Prices.get("pack", key)
		local entry = info and info.packs[key]
		if answer ~= "price" or not robux or not entry then
			return nil
		end
		if entry.coins / robux > most then
			best, most = key, entry.coins / robux
		end
	end
	return best
end

local function minutesText(minutes: number): string
	return if minutes == 1 then "= 1 minute of your normal mining" else `= {minutes} minutes of your normal mining`
end

local function render()
	local now = shown
	if not now then
		return
	end
	local profile = State.get()
	if now.coins and profile then
		now.coins.set(Format.short(profile.coins), profile.coins)
	end
	now.goods.Visible = not failed
	if failed and not now.note then
		now.note = UiKit.text(now.body, "The store is not available right now.", {
			name = "Note", size = if now.large then 28 else 20, ink = "muted", wrap = true, box = UDim2.new(1, -40, 1, 0), position = UDim2.fromOffset(20, 0),
		})
	elseif not failed and now.note then
		now.note:Destroy()
		now.note = nil
	end
	for _, key in PASSES do
		now.buttons["pass:" .. key](StoreUi.offer("pass", key, owned(key)))
	end
	local best = bestPack()
	for _, key in PACKS do
		local pack = now.packs[key]
		local entry = info and info.packs[key]
		pack.stat(if entry then "+" .. Format.short(entry.coins) else "...")
		pack.worth.Text = if entry and profile then minutesText(Rules.packMinutes(profile, entry.coins)) else ""
		local offer = StoreUi.offer("pack", key, false, not now.large)
		if offer.enabled and not entry then -- nobody pays for a number that is not there yet
			offer = { enabled = false, busy = true, price = false }
		end
		now.buttons["pack:" .. key](offer)
		if key == best and not pack.best then
			pack.best = UiKit.tag(pack.card, "Best value", "green", {
				size = if now.large then 22 else 16, anchor = Vector2.new(0.5, 0.5), z = 8,
				position = if now.large then UDim2.new(0.5, 0, 0, -16) else UDim2.new(0.5, 0, 0, 46),
			})
		elseif key ~= best and pack.best then
			pack.best:Destroy()
			pack.best = nil
		end
	end
end

local function show(body: Frame)
	local large = Ui.view().kind ~= "phone"
	local room = StoreUi.room(body)
	-- over the upper edge of the body too, so that the light of the first row is not cut off
	local over = if large then 0 else 4
	local goods = StoreUi.scroller(body, not large, UDim2.fromOffset(if large then -8 else 0, -over), UDim2.new(1, if large then 8 else 0, 1, over))
	local now: Shown = { large = large, body = body, buttons = {}, packs = {}, goods = goods }
	UiKit.clear(window.head)
	now.coins = UiKit.counter(window.head, {
		art = "coins", color = "gold", format = Format.short, textSize = if large then 32 else 22,
		size = if large then UDim2.fromOffset(216, 54) else UDim2.fromOffset(150, 38), position = UDim2.new(1, if large then -216 else -150, 0, if large then 0 else 1),
	})
	shown = now
	if large then
		local gap = 14
		local wide = math.floor(math.min(330, (room.X - 30 - 2 * gap) / 3))
		local x0, y = 8 + math.floor((room.X - 3 * wide - 2 * gap) / 2), 26
		for i, key in PASSES do
			drawPass(now, key, x0 + (i - 1) % 3 * (wide + gap), y + (i - 1) // 3 * 298, wide, 254)
		end
		y += math.ceil(#PASSES / 3) * 298
		UiKit.tag(goods, "Coin packs", "gold", { size = 28, anchor = Vector2.new(0.5, 0), position = UDim2.fromOffset(8 + math.floor(room.X / 2), y) })
		UiKit.text(goods, PACKS_NOTE, {
			name = "PacksNote", size = 20, font = "body", ink = "text", fit = true, box = UDim2.fromOffset(room.X, 28), position = UDim2.fromOffset(8, y + 44),
		})
		y += 100
		x0 = 8 + math.floor((room.X - 3 * 246 - 2 * 28) / 2)
		for i, key in PACKS do
			drawPack(now, key, x0 + (i - 1) * (246 + 28), y, 246, 306)
		end
		goods.CanvasSize = UDim2.fromOffset(0, y + 306 + 40)
	else
		local x, y = 22, over + 4
		for _, key in PASSES do
			drawPass(now, key, x, y, 220, 226)
			x += 220 + 16
		end
		local note = UiKit.plate(goods, "white", { name = "PacksNote", size = UDim2.fromOffset(148, 220), position = UDim2.fromOffset(x, y), corner = 13, stroke = 4, lip = 6, gloss = false })
		UiKit.text(note.face, PACKS_NOTE, { name = "Sentence", size = 16, font = "body", ink = "text", wrap = true, fit = true, box = UDim2.new(1, -14, 1, -10), position = UDim2.fromOffset(7, 5) })
		x += 148 + 12
		for _, key in PACKS do
			drawPack(now, key, x, y, 168, 226)
			x += 168 + 12
		end
		goods.CanvasSize = UDim2.fromOffset(x + 6, 0)
	end
	render()
end

local function refresh()
	if refreshing then
		stale = true -- ask again: the answer in flight may predate this change
		return
	end
	refreshing = true
	task.spawn(function()
		repeat
			stale = false
			local ok, result = pcall(function()
				return Remotes.ask("StoreInfo")
			end)
			info = if ok and type(result) == "table" then result else nil
			failed = info == nil
			render()
		until not stale
		refreshing = false
	end)
end

-- The server has fixed what a pack pays (StoreQuote). With a reason it has opened no prompt.
local function onQuote(packId, coins, reason)
	local entry = info and info.packs[packId]
	if not entry then
		return
	end
	entry.coins = coins
	stale = refreshing -- an answer on its way may be older
	render()
	if reason == "changed" then
		Ui.notify(`This pack gives {Format.short(coins)} Coins now. Press Buy again to get it.`, "info")
	elseif reason == "waiting" then
		Ui.notify("Your last purchases are still on their way. Try again later.", "info")
	end
end

function StoreUi.open()
	window.open()
end

function StoreUi.start()
	window = Ui.window("Store", { title = "Store", art = "store" })
	Ui.addPage("Store", {
		id = "store", title = "Store", art = "store", order = 1, show = show, hide = function()
			shown = nil
		end,
	})
	window.onOpen(refresh)
	Prices.onChange(render)
	Ui.hudButton("store", "Store", function()
		if window.isOpen() then
			window.close()
		else
			window.open()
		end
	end)
	-- Amounts depend on the profile (meditation rate) and owned passes change
	-- with it, so ask again whenever the profile arrives while the store is open.
	State.onChange(function(profile)
		-- the success sound waits for the server's profile to show the purchase
		local now = SoundRules.purchases(profile)
		if SoundRules.purchased(purchases, now, wanted) then
			Sounds.play("purchase_success")
		end
		purchases = now
		if window.isOpen() then
			render()
			refresh()
		end
	end)
	Remotes.event("StoreQuote").OnClientEvent:Connect(onQuote) -- last, because it waits for the server's remote
end

return StoreUi

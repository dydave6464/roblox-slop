-- The window of the Star Recycler: the page of the wheel, with its true chances beside it, and the page where spare wings
-- go in. The server draws; the wheel turns to what it has answered, and a tap ends the turning. Whoever may have no
-- paid random items (PaidRandomRestricted, also while that is not known) sees a fixed exchange in its place.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Inventory = require(script.Parent.Inventory)
local Remotes = require(script.Parent.Remotes)
local RewardFx = require(script.Parent.RewardFx)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Recycler = require(Shared:WaitForChild("Recycler"))
local Rewards = require(Shared:WaitForChild("Rewards"))

local WINDOW, TAG = "Recycler", "Recycler"
local CLOSE_DISTANCE = 30 -- studs from where it was opened, as at the shops
local PLACE = 360 / #Recycler.prizes -- degrees of a place on the wheel
local SPEED = 540 -- degrees a second while the server draws
local WAY = 420 -- degrees it turns at least after the answer, slower and slower; one round more at most: 2.3 to 4.3 s
local DOUBLE_TAP = 0.4 -- "Spin" stands where "Skip" was, "Are you sure?" where "Put in" was
local SURE_SECONDS = 4 -- how long the button asks whether special wings may go
local LEFT, RIGHT, TOP = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextYAlignment.Top
local MIDDLE = Vector2.new(0.5, 0.5)

local COLORS = { coins = "gold", aura = "purple", energy = "sky", more_coins = "orange", fragment = "magenta", wing = "green", fortune = "exclusive" }

local REASONS = {
	too_far = "Come closer to the machine.",
	offered = "Take it out of your trade first.",
	busy = "Wait a moment, then try again.",
	cooldown = "Wait a moment, then try again.",
	changed = "Something has changed. Look again.",
	no_spins = "You have no spins left.",
	day_over = "No more spins from wings today.",
	no_profile = "Your data is still loading. Try again in a moment.",
	last = "One of each kind stays with you.",
	error = "Something went wrong. Try again.",
}
local OTHER = "Something has changed. Look again."

local RecyclerUi = {}

local window: any = nil
local page: any = nil -- the one on screen: its parts, and keys of what they show
local openedAt: Vector3? = nil
-- a spin on its way: { prize?, given? (once the server has answered), from, to (the wheel, in degrees), since, takes }
local spin: any = nil
local won: any = nil -- the last answer, while it is shown
local angle = 0 -- of the wheel
local endedAt = 0
local chosen: { [string]: boolean } = {} -- wing ids
local sure = 0 -- until then the next tap puts special wings in
local putting = false

local render: () -> ()

local function restricted(): boolean
	return Players.LocalPlayer:GetAttribute("PaidRandomRestricted") ~= false
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function count(n: number, one: string, many: string): string
	return `{Format.short(n)} {if n == 1 then one else many}`
end

local function refuse(reason: any)
	Ui.notify(REASONS[reason] or OTHER, "bad")
end

local function exchangeText(profile): string
	return (string.gsub(Rewards.text(Rewards.preview(profile, Recycler.exchange)), ", ", " and "))
end

-- What became of a won wing that found no room; nil if it did.
local function fate(given): string?
	local gone = given.gone
	if given.sold then
		return `No room, and ten wings wait: sold for {Format.short(given.sold)} Coins.`
	elseif gone then
		return `It waits until you make room. Too many wait: {Rewards.wingName(gone.wing)} sold for {Format.short(gone.coins)} Coins.`
	end
	return if given.waits then "It waits until you make room." else nil
end

---------------------------------------------------------------- a spin
-- Ends the turning, if any, and shows or tells what was won. The prize is in the save already.
local function finish()
	local done = spin
	if not done or not done.given then
		return
	end
	spin, endedAt = nil, os.clock()
	angle = done.to or angle
	if page and page.id == "wheel" then
		won = done
		render()
		if page.result then
			RewardFx.play(page.result, done.given)
		end
	else
		local more = fate(done.given)
		Ui.notify("Star Recycler: " .. Rewards.text(done.given) .. (if more then ". " .. more else ""), "good")
	end
end

local function step(dt: number)
	if not spin or not page or not page.wheel then
		return
	elseif spin.given then
		local t = math.clamp((os.clock() - spin.since) / spin.takes, 0, 1)
		angle = spin.from + (spin.to - spin.from) * (1 - (1 - t) ^ 3)
	else
		angle += SPEED * dt
	end
	page.wheel.Rotation = angle % 360
end

local function land(answer)
	local own = spin
	own.prize, own.given = answer.prize, answer.given
	local place = 0
	for i, prize in Recycler.prizes do
		if prize.id == answer.prize then
			place = i - 1
		end
	end
	if not answer.prize or UiScreen.reduced() or not (page and page.wheel) then
		own.to = -place * PLACE
		finish()
		return
	end
	own.from, own.since = angle, os.clock()
	own.to = angle + WAY + (-place * PLACE - angle - WAY) % 360
	own.takes = 3 * (own.to - own.from) / SPEED -- so it goes on as fast as it turned (see step)
	render()
	task.delay(own.takes, function()
		if spin == own then
			finish()
		end
	end)
end

local function ask()
	if spin or os.clock() - endedAt < DOUBLE_TAP then
		return
	end
	local own = {}
	spin, won = own, nil
	render()
	task.spawn(function()
		local ok, answer, reason = pcall(Remotes.ask, "RecyclerSpin", if restricted() then "exchange" else "wheel")
		if ok and answer then
			land(answer)
			return
		end
		spin = nil
		refuse(if ok then reason else "error")
		render()
	end)
end

---------------------------------------------------------------- the page of the wheel
local function roundPlate(parent: Instance, name: string, color: string, side: number, middle: number, z: number): Frame
	local plate = UiKit.plate(parent, color, {
		name = name, size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(middle, middle), anchor = MIDDLE, corner = side // 2, stroke = 4, lip = 0, gloss = false,
	})
	plate.frame.ZIndex = z
	return plate.face
end

local function drawWheel(profile, area: Frame, side: number)
	local middle = side / 2
	roundPlate(area, "Rim", "gold", side - 8, middle, 1)
	roundPlate(area, "Disc", "night", side - 8 - (if page.phone then 14 else 28), middle, 2)
	local wheel = Inventory.box(area, "Wheel", { x = 0, y = 0, w = side, h = side })
	wheel.ZIndex = 3
	wheel.Rotation = angle % 360
	page.wheel, page.places = wheel, {}
	local tile, far = math.floor(side * 0.22), side * 0.335
	for i, prize in Recycler.prizes do
		local turn = math.rad((i - 1) * PLACE)
		local wing = if prize.id == "fortune"
			then { wingType = Recycler.WING, mutation = "normal" }
			elseif prize.id == "wing" then Rewards.guardianWing(profile, 0, 0)
			else nil
		local gui = UiKit.tile(wheel, { size = tile, color = COLORS[prize.id], art = if wing then nil else prize.art, wing = wing })
		gui.Name = "Place_" .. prize.id
		gui.AnchorPoint = MIDDLE
		gui.Position = UDim2.fromOffset(middle + math.sin(turn) * far, middle - math.cos(turn) * far)
		gui.Rotation = (i - 1) * PLACE
		page.places[prize.id] = gui
	end
	UiKit.icon(area, "arrow", {
		size = UDim2.fromOffset(side * 0.13, side * 0.13), position = UDim2.fromOffset(middle, side * 0.05), anchor = MIDDLE, turn = 180, shadow = true, z = 6,
	}).Name = "Pointer"
	local hub = roundPlate(area, "Hub", "gold", side * 0.27, middle, 4)
	page.left = UiKit.text(hub, "", { name = "Left", size = if page.phone then 24 else 44, fit = true, box = UDim2.new(1, -8, 0.56, 0), position = UDim2.new(0, 4, 0.08, 0) })
	page.leftWord = UiKit.text(hub, "", { name = "LeftWord", size = if page.phone then 16 else 22, box = UDim2.fromScale(1, 0.34), position = UDim2.fromScale(0, 0.58) })
	-- a tap on the wheel ends its turning
	local cover = Instance.new("TextButton")
	cover.Name = "Skip"
	cover.BackgroundTransparency = 1
	cover.Text = ""
	cover.Size = UDim2.fromScale(1, 1)
	cover.ZIndex = 8
	cover.Activated:Connect(finish)
	cover.Parent = area
	page.stop = UiKit.animate(wheel, step, true)
end

-- What can come and how often: from the table that draws.
local function drawChances(profile, parent: Frame, w: number, line: number)
	local size = if page.phone then 16 else 22
	local wide = math.ceil(Ui.textBounds("30 %", "body", size).X) + 10
	for i, prize in Recycler.prizes do
		local y = (i - 1) * line
		local ink = if prize.id == "fortune" then "exclusive" else "text"
		local wing = prize.reward and prize.reward.wing
		if wing then -- the pair itself, standing still: a copy of the one on the wheel; it is broad, so it goes up to the words
			WingPicture.wing(Inventory.box(parent, "Goods", { x = 0, y = y + 1, w = line + 4, h = line - 2 }), wing, { zoom = 1.1 })
		else
			UiKit.icon(parent, prize.art or "wings", { size = UDim2.fromOffset(line - 2, line - 2), position = UDim2.fromOffset(0, y + 1) })
		end
		UiKit.text(parent, Recycler.text(profile, prize), {
			name = "Prize", size = size, ink = ink, fit = true, wrap = line >= 44, align = LEFT, box = UDim2.fromOffset(w - line - 6 - wide, line), position = UDim2.fromOffset(line + 6, y),
		})
		UiKit.text(parent, `{prize.chance} %`, {
			name = "Chance", size = size, ink = ink, align = RIGHT, box = UDim2.fromOffset(wide, line), position = UDim2.fromOffset(w - wide, y),
		})
	end
end

-- The two things of the exchange, in place of the wheel.
local function drawExchange(profile, area: Frame, side: number)
	local tile = math.floor(side * 0.42)
	local given = Rewards.preview(profile, Recycler.exchange)
	UiKit.text(area, "1 spin gives you", { size = if page.phone then 18 else 28, ink = "text", fit = true, box = UDim2.fromOffset(side, side * 0.2), position = UDim2.fromOffset(0, side * 0.06) })
	for i, one in { { "coins", "gold", given.coins }, { "aura", "purple", given.auraPoints } } do
		UiKit.tile(area, {
			size = tile, art = one[1], color = one[2], amount = Format.short(one[3] or 0),
			position = UDim2.fromOffset(side * (if i == 1 then 0.05 else 0.53), side * 0.3),
		})
	end
end

local function drawResult(area: Frame, side: number)
	local phone, wing, more = page.phone, won.given.wing, fate(won.given)
	local w, h = math.floor(side * (if more then 0.98 else 0.86)), math.floor(side * (if more then 0.96 elseif wing then 0.66 else 0.46))
	local plate = UiKit.plate(area, "white", {
		name = "Result", size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(side / 2, side / 2), anchor = MIDDLE, corner = 16, lip = if phone then 5 else 8, rays = true, gloss = false,
	})
	plate.frame.ZIndex = 7
	page.result = plate.frame
	local head, foot = if phone then 26 else 50, if phone then 44 else 70
	local under = if not more then 0 elseif phone then 78 else 104
	UiKit.text(plate.face, if won.prize == "fortune" and wing then "Fortune!" elseif won.prize then "You won" else "You got", {
		name = "Head", size = if phone then 22 else 38, fit = true, box = UDim2.new(1, -12, 0, head), position = UDim2.fromOffset(6, 2),
	})
	if wing then
		local tile = h - head - foot - under - (if phone then 12 else 22)
		Inventory.wingTile(plate.face, { wingType = wing.wingType, mutation = wing.mutation, stars = wing.stars }, tile, { position = UDim2.fromOffset((w - tile) / 2, head + 4), plain = tile < 100 })
	end
	UiKit.text(plate.face, Rewards.text(won.given), {
		name = "What", size = if phone then 18 else 26, ink = "text", wrap = true, fit = true,
		box = if wing then UDim2.new(1, -16, 0, foot) else UDim2.new(1, -16, 1, -head - 8), position = if wing then UDim2.new(0, 8, 1, -foot - under - 2) else UDim2.fromOffset(8, head + 2),
	})
	if more then
		UiKit.text(plate.face, more, {
			name = "Fate", size = if phone then 16 else 22, ink = "price", wrap = true, fit = true, box = UDim2.new(1, -16, 0, under), position = UDim2.new(0, 8, 1, -under - 2),
		})
	end
	UiKit.pop(plate.frame, 0.6, 0.25)
end

local function wheelKey(profile): string
	local parts = { tostring(restricted()), tostring(Recycler.hasFortune(profile)) }
	for _, prize in Recycler.prizes do
		table.insert(parts, Recycler.text(profile, prize))
	end
	table.insert(parts, exchangeText(profile))
	return table.concat(parts, "|")
end

local function press()
	local profile = State.get()
	if spin then
		finish()
	elseif profile then
		local events, dust = Recycler.spins(profile, now())
		if events + dust > 0 then
			ask()
		elseif os.clock() - endedAt >= DOUBLE_TAP then
			window.setPage("wings")
		end
	end
end

-- What does not change with every spin: the wheel and its chances, or the exchange.
local function drawOffer(profile)
	local key = wheelKey(profile)
	if page.key == key then
		return
	end
	page.key = key
	if page.stop then
		page.stop()
		page.stop = nil
	end
	page.wheel, page.places, page.result, page.left = nil, nil, nil, nil
	page.area:ClearAllChildren()
	page.list:ClearAllChildren()
	if restricted() then
		drawExchange(profile, page.area, page.side)
		UiKit.text(page.list, `A fixed exchange: each spin gives you {exchangeText(profile)}.\nThere is no wheel for your account.`, {
			name = "Fixed", size = if page.phone then 18 else 24, ink = "text", wrap = true, fit = true, align = LEFT, box = UDim2.fromScale(1, 1),
		}).TextYAlignment = TOP
	else
		drawWheel(profile, page.area, page.side)
		drawChances(profile, page.list, page.wide, page.line)
	end
end

local function renderWheel(profile)
	local button = page.button
	if spin then -- what the profile says already would tell the prize before the wheel does
		if not page.key then
			drawOffer(profile)
		end
		if page.result then
			page.result:Destroy()
			page.result = nil
		end
		for _, gui in page.places or {} do
			UiKit.setTile(gui, { selected = false })
		end
		if spin.given then
			UiKit.setButton(button, { enabled = true, text = "Skip", color = "blue" })
		else
			UiKit.setButton(button, { busy = true })
		end
		return
	end
	drawOffer(profile)
	local events, dust = Recycler.spins(profile, now())
	local total = events + dust
	if page.left then
		page.left.Text, page.leftWord.Text = tostring(total), if total == 1 then "spin" else "spins"
		page.wheel.Rotation = angle % 360
	end
	local last = Recycler.sureIn(profile)
	local own = `{Format.short(profile.recycler.dust)} Stardust`
	page.note.Text = if restricted() then `You have {count(total, "spin", "spins")} and {own}.`
		elseif not last then "You have the Fortune Wings."
		elseif last == 1 then "The next spin gives Fortune Wings!"
		else `Fortune at the latest in {last} spins`
	if page.more then
		page.more.Text = if restricted() then `{Recycler.COST} Stardust are 1 spin.` else `{own}. {Recycler.COST} are 1 spin.`
	end
	if total > 0 then
		UiKit.setButton(button, { enabled = true, text = if restricted() then "Exchange" else "Spin", color = "green" })
	elseif profile.recycler.dust >= Recycler.COST then
		UiKit.setButton(button, { busy = false, enabled = false, need = "More spins tomorrow" })
	else
		UiKit.setButton(button, { enabled = true, text = "Put wings in", color = "gold" })
	end
	if won and not page.result then
		drawResult(page.area, page.side)
		if page.places and won.prize then
			UiKit.setTile(page.places[won.prize], { selected = true })
		end
	end
end

local function openWheel(body: Frame)
	local w, h, phone = Inventory.room(body)
	local edge = if phone then 5 else 12
	local side = math.min(h - 2 * edge, math.floor(w * 0.48))
	local x, high = edge + side + (if phone then 12 else 26), if phone then 50 else 68
	local wide = w - x - edge
	page.side, page.wide = side, wide
	page.area = Inventory.box(body, "WheelArea", { x = edge, y = (h - side) / 2, w = side, h = side })
	local note, more = if phone then 22 else 32, if phone then 0 else 28
	local under = h - edge - high - (if phone then 4 else 10) - note - more
	page.line = math.min(math.floor((under - edge) / #Recycler.prizes), 52)
	page.list = Inventory.box(body, "Chances", { x = x, y = edge, w = wide, h = under - edge })
	page.note = UiKit.text(body, "", { name = "Note", size = if phone then 16 else 22, ink = "price", fit = true, align = LEFT, box = UDim2.fromOffset(wide, note), position = UDim2.fromOffset(x, under) })
	if more > 0 then
		page.more = UiKit.text(body, "", { name = "More", size = 20, ink = "muted", fit = true, align = LEFT, box = UDim2.fromOffset(wide, more), position = UDim2.fromOffset(x, under + note) })
	end
	page.button = UiKit.button(body, {
		name = "Spin", text = "Spin", color = "green", size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x, h - edge - high), onClick = press,
	})
end

---------------------------------------------------------------- the page of the wings
local function chosenOnes(profile, known): ({ string }, number, number)
	local ids, dust, special = {}, 0, 0
	for _, wing in profile.wings do
		if chosen[wing.id] and not known[wing.id].problem then
			table.insert(ids, wing.id)
			dust += known[wing.id].dust
			special += if Recycler.asks(wing) then 1 else 0
		end
	end
	return ids, dust, special
end

local function choose(id: string)
	local profile = State.get()
	if putting or not profile then
		return
	end
	sure = 0
	if chosen[id] then
		chosen[id] = nil
	else
		chosen[id] = true
		local ids = chosenOnes(profile, Recycler.wings(profile))
		local wings, reason = Recycler.check(profile, ids)
		if not wings then
			chosen[id] = nil
			refuse(reason)
		end
	end
	render()
end

local function putIn()
	local profile = State.get()
	if putting or not profile then
		return
	end
	local ids, _, special = chosenOnes(profile, Recycler.wings(profile))
	if #ids == 0 then
		return
	elseif special > 0 and os.clock() >= sure then
		sure = os.clock() + SURE_SECONDS
		render()
		task.delay(SURE_SECONDS + 0.05, render)
		return
	elseif special > 0 and os.clock() < sure - SURE_SECONDS + DOUBLE_TAP then -- the second half of a double tap
		return
	end
	putting, sure = true, 0
	render()
	task.spawn(function()
		local ok, done, reason = pcall(Remotes.ask, "RecyclerPut", ids)
		putting = false
		if ok and done then
			table.clear(chosen)
			Sounds.play("purchase_success")
			Ui.notify(`+{Format.short(done.dust)} Stardust`, "good")
		else
			refuse(if ok then reason else "error")
		end
		render()
	end)
end

local function spareOnes()
	local profile = State.get()
	if putting or not profile then
		return
	end
	sure = 0
	if next(chosen) ~= nil then
		table.clear(chosen)
	else
		for _, id in Recycler.spare(profile) do
			chosen[id] = true
		end
		if next(chosen) == nil then
			Ui.notify("No common or rare spare wings now.", "info")
		end
	end
	render()
end

local function rates(): string
	local D = Recycler.DUST
	return `Common {D.common}, Rare {D.rare}, Legendary {D.legendary}, Mythical {D.mythical}. Each star x{Recycler.STAR}, mutation x{Recycler.MUTATED}.`
end

local STAYS = "Here are only wings you won and do not use."

local function openWings(body: Frame)
	local parts = Inventory.beside(body)
	page.grid, page.tile, page.gridBox = parts.grid, parts.tile, parts.gridBox
	local phone, w = page.phone, parts.wide
	local plate = UiKit.plate(parts.pane, "white", { name = "Pane", corner = if phone then 13 else 18, stroke = if phone then 4 else 5, lip = if phone then 5 else 9, gloss = false })
	local face, h = plate.face, parts.high - (if phone then 5 else 9)
	local edge = if phone then 8 else 14
	local inner = w - 2 * edge
	local function line(name: string, y: number, high: number, size: number, ink: string): TextLabel
		return UiKit.text(face, "", { name = name, size = size, ink = ink, wrap = true, fit = true, align = LEFT, box = UDim2.fromOffset(inner, high), position = UDim2.fromOffset(edge, y) })
	end
	local button, gap = if phone then 48 else 64, if phone then 6 else 12
	page.bar = UiKit.bar(face, "gold", { size = UDim2.fromOffset(inner - 4, if phone then 26 else 38), position = UDim2.fromOffset(edge + 2, edge), textSize = if phone then 18 else 24 })
	local y = edge + (if phone then 30 else 46)
	page.worth = line("Worth", y, if phone then 60 else 76, if phone then 16 else 20, "text")
	y += if phone then 60 else 80
	page.today = line("Today", y, if phone then 21 else 28, if phone then 16 else 20, "muted")
	y += if phone then 21 else 30
	local bottom = h - gap - button
	local sum = if phone then 24 else 34
	if not phone then
		local rest = bottom - sum - 8 - y
		line("Rates", y, math.floor(rest * 0.6), 18, "muted").Text = rates()
		line("Stays", y + math.floor(rest * 0.6), math.floor(rest * 0.4), 18, "muted").Text = STAYS
	end
	page.sum = line("Sum", bottom - sum - 4, sum, if phone then 18 else 24, "good")
	local half = math.floor((inner - 10) * 0.46)
	page.spare = UiKit.button(face, {
		name = "Spare", text = "Spare ones", color = "blue", size = UDim2.fromOffset(half, button), position = UDim2.fromOffset(edge, bottom), textSize = if phone then 16 else 20, onClick = spareOnes,
	})
	page.put = UiKit.button(face, {
		name = "Put", text = "Put in", color = "green", textSize = if phone then 20 else 30,
		size = UDim2.fromOffset(inner - half - 10, button), position = UDim2.fromOffset(edge + half + 10, bottom), onClick = putIn,
	})
end

local function renderWings(profile)
	local known, free = Recycler.wings(profile), {}
	for _, wing in profile.wings do
		if not known[wing.id].problem then
			table.insert(free, wing)
		end
	end
	for id in chosen do -- gone, or in use now
		if not known[id] or known[id].problem then
			chosen[id] = nil
		end
	end
	if #free == 0 and not page.nothing then
		page.nothing = Inventory.nothing(page.body, "wings", "No spare wings now. Win some from guardians. One of each kind stays with you, the others can go in here.", page.gridBox)
	elseif #free > 0 and page.nothing then
		page.nothing:Destroy()
		page.nothing = nil
	end
	local items = {}
	for _, wing in Inventory.sorted(free) do
		local id = wing.id
		table.insert(items, Inventory.wingItem(wing, page.tile, function()
			return { selected = chosen[id] == true, tick = chosen[id] == true }
		end, function()
			choose(id)
		end))
	end
	page.grid.set(items)

	local dust = profile.recycler.dust
	page.bar.set(dust / Recycler.COST, `{Format.short(dust)} Stardust`) -- full: enough for a spin, also when today's are used up
	local ids, sum, special = chosenOnes(profile, known)
	page.worth.Text = if page.phone and #ids == 0
		then STAYS -- it has no line of its own there
		elseif restricted()
		then `{Recycler.COST} Stardust = {exchangeText(profile)}. There is no wheel for your account.`
		else `{Recycler.COST} Stardust = 1 spin of the wheel. The rest stays here for later.`
	page.today.Text = `Today: up to {count(Recycler.leftToday(profile, now()), "more spin", "more spins")}.`
	page.sum.Text = if os.clock() < sure then `{count(special, "special wing", "special wings")} will go!`
		elseif #ids == 0 then "Tap wings to choose them." else `{count(#ids, "wing", "wings")}: +{Format.short(sum)} Stardust`
	UiKit.setButton(page.spare, { enabled = not putting, text = if next(chosen) == nil then "Spare ones" else "Clear" })
	if putting then
		UiKit.setButton(page.put, { busy = true })
	elseif #ids == 0 then
		UiKit.setButton(page.put, { busy = false, enabled = false, text = "Put in" })
	elseif os.clock() < sure then
		UiKit.setButton(page.put, { enabled = true, color = "red", text = "Are you sure?" })
	else
		UiKit.setButton(page.put, { enabled = true, color = "green", text = "Put in" })
	end
end

---------------------------------------------------------------- the window
local PAGES = {
	{ id = "wheel", title = "Spins", art = "star", open = openWheel, render = renderWheel },
	{ id = "wings", title = "Wings", art = "wings", open = openWings, render = renderWings },
}

function render()
	local profile = State.get()
	if page and profile then
		for _, one in PAGES do
			if one.id == page.id then
				one.render(profile)
			end
		end
	end
end

local function characterPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and (root :: BasePart).Position
end

local function onPrompt(prompt: ProximityPrompt, triggerer: Player)
	local node = prompt.Parent
	while node and node ~= workspace and triggerer == Players.LocalPlayer do
		if CollectionService:HasTag(node, TAG) then
			openedAt = characterPosition()
			window.open()
			return
		end
		node = node.Parent
	end
end

function RecyclerUi.start()
	for order, one in PAGES do
		Ui.addPage(WINDOW, {
			id = one.id, title = one.title, art = one.art, order = order,
			show = function(body)
				page = { id = one.id, body = body, phone = Ui.view().kind == "phone" }
				one.open(body)
				render()
			end,
			hide = function()
				page = nil
				won, sure = nil, 0
				finish() -- a wheel that still turns: its prize is told
			end,
		})
	end
	window = Ui.window(WINDOW, { title = "Star Recycler", art = "star", w = 1000, h = 600, tabs = true })
	window.onClose(function()
		table.clear(chosen)
	end)
	State.onChange(render)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(render)
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	RunService.Heartbeat:Connect(function()
		if window.isOpen() and openedAt then
			local position = characterPosition()
			if position and (position - openedAt).Magnitude > CLOSE_DISTANCE then
				window.close()
			end
		end
	end)
end

return RecyclerUi

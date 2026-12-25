-- The window of the ascension gate: what goes, what stays, what comes for good and what is still missing, then a
-- second question, then the moment itself. An ascension cannot be undone and the server does not ask again:
-- nothing is sent before the second question has stood for a while, and never twice. What there is to say comes
-- from the shared rules (Ascension.needs and .lists).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AscensionBadge = require(script.Parent.AscensionBadge)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bonus = require(Shared:WaitForChild("Bonus"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Ascension"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local TAG = "AscensionGate"
local CLOSE_DISTANCE = 30 -- studs from where it was opened, as at the shops
local WAIT_SECONDS = 2 -- before the second question can be answered with yes
local DOUBLE_TAP = 0.4 -- "Go back" stands where "Ascend" was
local HOLD_SECONDS, LEAVE_SECONDS = 3.2, 0.3 -- the moment
local LOOK_SECONDS = 0.1
local BOUGHT = "coins" -- the id of the line about Coins, also those paid with real money
local GAIN = "bonus" -- and of the lasting Coins
local LEFT = Enum.TextXAlignment.Left
local MIDDLE = Vector2.new(0.5, 0.5)

local COLUMNS = {
	{ name = "Lose", list = "goes", title = "You lose", color = "red", ink = "bad" },
	{ name = "Keep", list = "stays", title = "You keep", color = "green", ink = "good" },
	{ name = "Get", list = "comes", title = "You get", color = "gold", ink = "good" },
}

local MISSING = "Something is still missing. Look at the list."
local REASONS = {
	too_far = "Come closer to the gate.",
	travelling = "Finish your flight first.",
	trading = "Finish your trade first.",
	fighting = "Finish your fight first.",
	rolling = "Stand still, then try again.",
	buying = "Finish your purchase first.", -- also until the Coins of a pack have arrived
	cooldown = "Wait a moment, then try again.",
	count = "Something has changed. Look at the list again.",
	planet = MISSING,
	guardian = MISSING,
	coins = MISSING,
}
local YES = "Yes, ascend"
local OTHER = "That did not work. Please try again."

local AscensionUi = {}

local window
local body: Frame? = nil -- while the window shows
local step = "look" -- or "ask"
local askedAt = 0 -- os.clock() of the second question
local askedCount = 0 -- the ascension it was about
local sending = false
local openedAt: Vector3? = nil
local drawn = "" -- all that the window says now

local draw: () -> ()

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

---------------------------------------------------------------- pieces
local function bounds(text: string, size: number, width: number?): Vector2
	return Ui.textBounds(text, "body", size, width)
end

-- Text in the body font, on as many lines as it needs in this width. Answers its height.
local function lines(parent: Instance, text: string, size: number, x: number, y: number, width: number, look: any): number
	local high = math.ceil(bounds(text, size, width).Y)
	local props = table.clone(look)
	props.size, props.font, props.align, props.wrap = size, "body", LEFT, true
	props.box, props.position = UDim2.fromOffset(width, high), UDim2.fromOffset(x, y)
	UiKit.text(parent, text, props)
	return high
end

-- Name and amount side by side, or below each other when they do not fit.
local function row(parent: Instance, one: any, size: number, y: number, width: number, ink: string): number
	local wide = math.ceil(bounds(one.text, size).X) + 4
	if math.ceil(bounds(one.name, size).X) + 12 + wide <= width then
		local high = lines(parent, one.name, size, 0, y, width - wide - 8, { ink = "text" })
		UiKit.text(parent, one.text, {
			size = size, ink = ink, align = Enum.TextXAlignment.Right, box = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(width - wide, y),
		})
		return high
	end
	local high = lines(parent, one.name, size, 0, y, width, { ink = "text" })
	return high + lines(parent, one.text, size, 0, y + high, width, { ink = ink })
end

-- The line about the Coins: a plate of its own, because somebody may have paid real money for them.
local function bought(parent: Instance, one: any, size: number, x: number, y: number, width: number, across: boolean): number
	local side = math.ceil(size * 1.5)
	local tight = not across and size <= 16 -- a phone's list: the next line has to be seen too
	local number, pad = size + (if tight then 2 else 4), if tight then 8 else 14
	local amount = math.ceil(Ui.textBounds(one.text, "display", number).X) + 6
	local room = width - side - 22 - (if across then amount + 10 else 0)
	local first = math.ceil(bounds(one.name, size, room).Y)
	local second = math.ceil(number * 1.25)
	local high = if across then math.max(first, second, side) + pad else first + second + pad
	local plate = UiKit.plate(parent, "red", {
		name = "Bought", size = UDim2.fromOffset(width - 6, high), position = UDim2.fromOffset(x + 3, y + 3), corner = 10, stroke = 3, lip = 4, gloss = false,
	})
	UiKit.icon(plate.face, "coins", { size = UDim2.fromOffset(side, side), position = UDim2.new(0, 5, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true })
	lines(plate.face, one.name, size, side + 10, if across then math.floor((high - 4 - first) / 2) else (pad - 4) / 2, room, { light = "text" })
	UiKit.text(plate.face, one.text, {
		name = "Amount", size = number, light = "number", align = if across then Enum.TextXAlignment.Right else LEFT,
		box = UDim2.fromOffset(amount, second),
		position = if across then UDim2.new(1, -amount - 10, 0.5, -second // 2) else UDim2.fromOffset(side + 10, (pad - 4) / 2 + first),
	})
	return high + 6
end

local function numbersWidth(count: number, side: number): number
	return AscensionBadge.width(tostring(count - 1), side) + math.floor(side * 0.6) + 20 + AscensionBadge.width(tostring(count), side)
end

-- The number now and the number after. Answers the width.
local function numbers(parent: Instance, count: number, side: number, x: number, y: number): number
	local from, to = tostring(count - 1), tostring(count)
	local wide, arrow = AscensionBadge.width(from, side), math.floor(side * 0.6)
	AscensionBadge.disc(parent, from, side, { position = UDim2.fromOffset(x, y) })
	UiKit.icon(parent, "arrow", {
		size = UDim2.fromOffset(arrow, arrow), position = UDim2.fromOffset(x + wide + 10, y + (side - arrow) / 2), tint = rgb(UiTheme.plates.gold.lip), turn = 90, -- drawn upwards
	})
	AscensionBadge.disc(parent, to, side, { position = UDim2.fromOffset(x + wide + arrow + 20, y) })
	return numbersWidth(count, side)
end

local function scrollOf(root: Instance, name: string): number
	local column = root:FindFirstChild(name)
	for _, child in if column then column:GetDescendants() else {} do
		if child:IsA("ScrollingFrame") then
			return if child.CanvasPosition then child.CanvasPosition.Y else 0
		end
	end
	return 0
end

local function column(root: Instance, look: any, entries: { any }, count: number, x: number, y: number, w: number, h: number, phone: boolean, scrolled: number)
	local size, head = if phone then 16 else 18, if phone then 25 else 38
	local plate = UiKit.plate(root, look.color, {
		name = look.name, size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(x, y), corner = 14, stroke = if phone then 3 else 4, lip = if phone then 4 else 6, gloss = false,
	})
	UiKit.text(plate.face, look.title, { size = if phone then 20 else 26, box = UDim2.new(1, -16, 0, head), position = UDim2.fromOffset(8, 0) })
	local paper = UiKit.plate(plate.face, "white", {
		name = "Paper", size = UDim2.new(1, -12, 1, -head - 6), position = UDim2.fromOffset(6, head), corner = 10, stroke = 3, lip = 0, gloss = false,
	})
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Position, list.Size = UDim2.fromOffset(8, 3), UDim2.new(1, -11, 1, -6)
	list.ZIndex = 3
	UiKit.bareScroll(list)
	list.Parent = paper.face

	local width = w - 12 - 11 - (if phone then 8 else 12) - 5 -- the bar has room at any time
	local gap, down = if phone then 3 else 6, 3
	if look.name == "Get" then
		local side = if phone then 30 else 60
		while side > 24 and numbersWidth(count, side) + 8 > width do
			side -= 2
		end
		numbers(list, count, side, 4, down + 1)
		down += side + (if phone then 6 else 10)
		entries = table.clone(entries) -- the lasting gain is what it is about: it is seen without scrolling
		for i, one in entries do
			if one.id == GAIN then
				table.insert(entries, 1, table.remove(entries, i))
				break
			end
		end
	end
	for _, one in entries do
		if look.name == "Lose" and one.id == BOUGHT then
			down += bought(list, one, size, 0, down, width, false) + gap
		else
			down += row(list, one, size, down, width, look.ink) + gap
		end
	end
	list.CanvasSize = UDim2.fromOffset(0, down)
	list.CanvasPosition = Vector2.new(0, scrolled)
end

-- One thing that has to be done: a tick, or how far it is.
local function chip(root: Instance, need: any, x: number, y: number, w: number, h: number, phone: boolean)
	local size, side = if phone then 16 else 18, if phone then 22 else 34
	local plate = UiKit.plate(root, "white", {
		name = "Need_" .. need.id, size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(x, y), corner = 12, stroke = 3, lip = if phone then 3 else 5, gloss = false,
	})
	local picture = UiKit.icon(plate.face, if need.done then "check" else "lock", {
		size = UDim2.fromOffset(side, side), position = UDim2.new(0, 6, 0.5, 0), anchor = Vector2.new(0, 0.5),
	})
	picture.Name = if need.done then "Done" else "Missing"
	local left = side + 12
	local width = w - left - 8
	local bar = not need.done and need.have ~= nil and need.need ~= nil
	local thick = if phone then 21 else 24
	UiKit.text(plate.face, need.text, {
		size = size, ink = if need.done then "good" else "text", align = LEFT, wrap = not bar,
		box = UDim2.new(0, width, 1, if bar then -thick - 5 else 0), position = UDim2.fromOffset(left, 0),
	})
	if bar then
		UiKit.bar(plate.face, "gold", {
			size = UDim2.fromOffset(width, thick), position = UDim2.new(0, left, 1, -thick - 4), textSize = size, corner = 7, stroke = 2,
		}).set(need.have / need.need, `{Format.short(need.have)} / {Format.short(need.need)}`)
	end
end

---------------------------------------------------------------- the two steps
local function room(parent: Frame): (number, number)
	local whole = parent.Parent :: Frame
	return whole.Size.X.Offset + parent.Size.X.Offset, whole.Size.Y.Offset + parent.Size.Y.Offset
end

local function doneOf(needs): number
	local n = 0
	for _, need in needs.list do
		n += if need.done then 1 else 0
	end
	return n
end

-- The place of "Ascend", and in the second question of "Go back".
local function corner(W: number, H: number, phone: boolean): (UDim2, UDim2)
	local w, h = if phone then 220 else 340, if phone then 52 else 72
	return UDim2.fromOffset(w, h), UDim2.fromOffset(W - w - (if phone then 8 else 14), H - h - (if phone then 6 else 12))
end

local function drawLook(root: Frame, needs, lists, phone: boolean, scrolled: { [string]: number })
	local W, H = room(root)
	local pad, gap = if phone then 8 else 14, if phone then 10 else 14
	local below = if phone then 64 else 94 -- the button's row
	local third = (W - 2 * pad - 2 * gap) / 3
	-- a phone has one row at the bottom: what is missing, or the button
	local chips = if phone then 52 else 64
	local ready = needs.ready
	local top = if phone then 4 else 14
	local bottom = H - below - (if phone then 0 else chips + gap - 4)
	for i, look in COLUMNS do
		column(root, look, lists[look.list], needs.count, pad + (i - 1) * (third + gap), top, third, bottom - top - 2, phone, scrolled[look.name] or 0)
	end
	if not (phone and ready) then
		for i, need in needs.list do
			chip(root, need, pad + (i - 1) * (third + gap), if phone then H - chips - 6 else bottom + 8, third, chips, phone)
		end
	end
	local hint = if ready then "All done! You can ascend now." else `Do these {#needs.list} things, then you can ascend.`
	local size, at = corner(W, H, phone)
	if not phone or ready then
		UiKit.text(root, hint, {
			name = "Hint", size = if phone then 18 else 22, ink = if ready then "good" else "text", align = LEFT, wrap = true,
			box = UDim2.fromOffset(at.X.Offset - pad - 16, size.Y.Offset), position = UDim2.fromOffset(pad + 4, at.Y.Offset),
		})
		local done = doneOf(needs)
		local button = UiKit.button(root, {
			name = "Ascend", text = "Ascend", color = "green", size = size, position = at, textSize = if phone then 26 else 38,
			onClick = function()
				step, askedAt, askedCount = "ask", os.clock(), needs.count
				draw()
			end,
		})
		if not ready then
			UiKit.setButton(button, { enabled = false, need = `{done} of {#needs.list} done`, progress = done / #needs.list })
		end
	end
	if phone and not ready then
		UiKit.text(window.head, `{doneOf(needs)} of {#needs.list} done`, { size = 20, light = "number", align = Enum.TextXAlignment.Right, box = UDim2.new(1, -10, 1, 0) })
	end
end

local send: () -> ()

local function drawAsk(root: Frame, needs, lists, phone: boolean)
	local W, H = room(root)
	local pad, gap = if phone then 8 else 14, if phone then 4 else 10
	local size = if phone then 16 else 26
	local side = if phone then 32 else 60
	local y = if phone then 4 else 12
	local wide = numbers(root, needs.count, side, pad + 2, y)
	local x = pad + wide + 20
	UiKit.text(root, `Ascend to {needs.count}?`, {
		name = "Title2", size = if phone then 24 else 40, align = LEFT, fit = true,
		box = UDim2.fromOffset((W - x - pad) * 0.5, side), position = UDim2.fromOffset(x, y),
	})
	UiKit.text(root, "This cannot be undone!", {
		name = "Undo", size = if phone then 18 else 24, ink = "bad", align = Enum.TextXAlignment.Right,
		box = UDim2.fromOffset((W - x - pad) * 0.5 - 4, side), position = UDim2.fromOffset(x + (W - x - pad) * 0.5, y),
	})
	y += side + gap

	local goes, comes = {}, {}
	for _, one in lists.goes do
		if one.id == BOUGHT then
			local coins = table.clone(one)
			coins.name = "You lose: " .. one.name
			y += bought(root, coins, if phone then 16 else 24, pad, y, W - 2 * pad, true) + gap - 3
		else
			table.insert(goes, one.name)
		end
	end
	for _, one in lists.comes do
		table.insert(comes, `{one.name}: {one.text}`)
	end
	local place, at = corner(W, H, phone)
	local half = (at.Y.Offset - y - gap * 2) / 2
	for _, part in { { "LoseAll", "red", if #goes > 0 then "Also: " else "", goes }, { "GetAll", "green", "You get for good: ", comes } } :: { any } do
		if #part[4] > 0 then
			local plate = UiKit.plate(root, part[2], {
				name = part[1], size = UDim2.fromOffset(W - 2 * pad - 6, half), position = UDim2.fromOffset(pad + 3, y), corner = 10, stroke = 3, lip = if phone then 2 else 5, gloss = false,
			})
			UiKit.text(plate.face, part[3] .. table.concat(part[4], " \u{B7} "), {
				size = size, font = "body", light = "text", align = LEFT, wrap = true, fit = true, box = UDim2.new(1, -20, 1, 0), position = UDim2.fromOffset(10, 0),
			})
		end
		y += half + gap
	end

	local yes = UiKit.button(root, {
		name = "Yes", text = YES, color = "red", size = place, position = UDim2.fromOffset(pad, at.Y.Offset), textSize = if phone then 24 else 36,
		onClick = send,
	})
	local back = UiKit.button(root, {
		name = "GoBack", text = "Go back", color = "blue", size = place, position = at, textSize = if phone then 24 else 36,
		onClick = function()
			if not sending and os.clock() - askedAt >= DOUBLE_TAP then
				step = "look"
				draw()
			end
		end,
	})
	if sending then
		UiKit.setButton(yes, { busy = true })
		UiKit.setButton(back, { enabled = false })
	end
end

-- The button of the second question fills up while it waits.
local function showWait()
	local yes = body and body:FindFirstChild("Yes")
	if yes and not sending then
		local left = WAIT_SECONDS - (os.clock() - askedAt)
		if left > 0 then
			UiKit.setButton(yes, { enabled = false, text = `Wait {math.ceil(left)}`, cooldown = { share = left / WAIT_SECONDS } })
		else
			UiKit.setButton(yes, { enabled = true, text = YES, cooldown = false })
		end
	end
end

-- All that the lists and needs say, to see whether anything is new.
local function saying(needs, lists): string
	local out = { step, tostring(needs.count) }
	for _, need in needs.list do
		table.insert(out, `{need.id} {need.done} {need.text} {if need.have then Format.short(need.have) else ""}`)
	end
	for _, look in COLUMNS do
		for _, one in lists[look.list] do
			table.insert(out, `{one.name} {one.text}`)
		end
	end
	return table.concat(out, "\n")
end

function draw()
	local profile, root = State.get(), body
	if not root or not profile then
		return
	end
	local needs, lists = Rules.needs(profile), Rules.lists(profile)
	if step == "ask" and not sending and not (needs.ready and needs.count == askedCount) then
		step = "look"
	end
	drawn = saying(needs, lists)
	local scrolled = {}
	for _, look in COLUMNS do
		scrolled[look.name] = scrollOf(root, look.name)
	end
	UiKit.clear(root)
	UiKit.clear(window.head)
	local phone = Ui.view().kind == "phone"
	if step == "ask" then
		drawAsk(root, needs, lists, phone)
		showWait()
	else
		drawLook(root, needs, lists, phone, scrolled)
	end
end

---------------------------------------------------------------- the moment
local function inFight(): boolean
	local character = Players.LocalPlayer.Character
	return character ~= nil and character:GetAttribute("Fighting") ~= nil
end

local function tween(gui: Instance, seconds: number, goals: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(gui, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals):Play()
end

local function shade(parent: Instance, name: string, color: Color3, z: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = z
	frame.Parent = parent
	return frame
end

-- The new number in light, over everything, for a few seconds. Taps go through it, and a fight ends it.
local function celebrate(given, extras: { string })
	local percent = math.floor(Bonus.ascension({ ascension = given.ascension }) * 100 + 0.5)
	local title, gain = `Ascension {given.ascension}!`, `+{percent} % Coins for good`
	if inFight() then
		Ui.notify(`{title} {gain}`, "good")
		return
	end
	local still, phone = UiScreen.reduced(), Ui.view().kind == "phone"
	local gold = rgb(UiTheme.plates.gold.top)
	local root = Ui.layer("Ascended", 56, { whole = true })
	local old = root:FindFirstChild("Moment")
	if old then
		old:Destroy()
	end
	local moment = Instance.new("Frame")
	moment.Name = "Moment"
	moment.BackgroundTransparency = 1
	moment.Size = UDim2.fromScale(1, 1)
	moment.Parent = root
	local dim = shade(moment, "Dim", Color3.new(), 1)
	dim.BackgroundTransparency = 1 - UiTheme.dim
	local centre = Instance.new("Frame") -- the middle of the disc
	centre.Name = "Centre"
	centre.BackgroundTransparency = 1
	centre.Position = UDim2.fromScale(0.5, 0.34)
	centre.ZIndex = 2
	centre.Parent = moment

	local side = if phone then 112 else 200
	local view = Ui.view()
	local reach = 2.1 * math.max(view.w, view.h) -- past the corners also while they turn
	local beams = UiKit.icon(centre, "rays", { size = UDim2.fromOffset(reach, reach), anchor = MIDDLE, tint = rgb(UiTheme.plates.gold.bottom), z = 1 })
	beams.Name = "Beams"
	beams.ImageTransparency = 0.4
	local glow = UiKit.icon(centre, "glow", { size = UDim2.fromOffset(side * 3.4, side * 3.4), anchor = MIDDLE, tint = gold, z = 2 })
	local disc = AscensionBadge.disc(centre, tostring(given.ascension), side, { anchor = MIDDLE, z = 4 })
	local down = side / 2 + (if phone then 8 else 22)
	local function line(text: string, size: number, light: string)
		local high = math.ceil(size * 1.25)
		local width = view.w - 32
		UiKit.text(centre, text, { size = size, light = light, fit = true, z = 5, box = UDim2.fromOffset(width, high), position = UDim2.fromOffset(-width / 2, down) })
		down += high + (if phone then 1 else 6)
	end
	line(title, if phone then 38 else 72, "text")
	line(gain, if phone then 24 else 38, "number")
	for _, text in extras do
		line(text, if phone then 18 else 26, "text")
	end

	Sounds.play("discovery")
	Sounds.play("beacon_light")
	if not still then
		local flash = shade(moment, "Flash", gold, 9)
		flash.BackgroundTransparency = 0.35
		tween(flash, 0.6, { BackgroundTransparency = 1 })
		UiKit.pop(disc, 0.3, 0.5)
		local passed = 0
		UiKit.animate(beams, function(dt)
			passed += dt
			beams.Rotation = passed * 24
			glow.ImageTransparency = 0.15 + 0.15 * math.sin(passed * 4)
		end, true)
	end
	task.spawn(function()
		local ends = os.clock() + HOLD_SECONDS
		while os.clock() < ends do
			if inFight() then
				moment:Destroy()
				return
			end
			task.wait(LOOK_SECONDS)
		end
		if not still and moment.Parent then
			local scale = Instance.new("UIScale")
			scale.Parent = centre
			tween(scale, LEAVE_SECONDS, { Scale = 0 })
			tween(dim, LEAVE_SECONDS, { BackgroundTransparency = 1 })
			task.wait(LEAVE_SECONDS)
		end
		moment:Destroy()
	end)
end

---------------------------------------------------------------- the server
function send()
	local profile = State.get()
	if sending or step ~= "ask" or not profile or os.clock() - askedAt < WAIT_SECONDS then
		return
	end
	local count, comes = askedCount, Rules.lists(profile).comes
	sending = true
	draw()
	local ok, given, reason = pcall(Remotes.ask, "Ascend", count)
	sending = false
	step = "look"
	if ok and type(given) == "table" then
		window.close()
		local extras = {}
		for _, one in comes do
			if one.id == "cube" and given.cube then
				table.insert(extras, one.name)
			elseif one.id == "trail" and given.trail then
				table.insert(extras, `{one.name}: {one.text}`)
			end
		end
		celebrate(given, extras)
	else
		draw()
		Ui.notify(if ok then REASONS[reason] or OTHER else OTHER, "bad")
	end
end

---------------------------------------------------------------- opening
local function standing(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root then (root :: BasePart).Position else nil
end

function AscensionUi.open()
	if sending or not State.get() then -- the last one has no answer yet
		return
	end
	openedAt = standing()
	window.open()
end

function AscensionUi.start()
	window = Ui.window("Ascension", { title = "Ascension", art = "star", w = 900, h = 560, phone = { w = 784, h = 296 } })
	Ui.addPage("Ascension", {
		id = "ascend", title = "Ascension", art = "star", order = 1,
		show = function(root)
			body = root
			draw()
		end,
		hide = function()
			body = nil
			UiKit.clear(window.head)
		end,
	})
	window.onClose(function()
		if not sending then
			step = "look"
		end
	end)
	State.onChange(function(profile)
		-- while the server answers, the new profile may be here first
		if body and not sending and saying(Rules.needs(profile), Rules.lists(profile)) ~= drawn then
			draw()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if player ~= Players.LocalPlayer then
			return
		end
		local thing: Instance? = prompt.Parent
		while thing and thing ~= workspace do
			if CollectionService:HasTag(thing, TAG) then
				AscensionUi.open()
				return
			end
			thing = thing.Parent
		end
	end)
	RunService.Heartbeat:Connect(function()
		if body then
			local position = standing()
			if openedAt and position and (position - openedAt).Magnitude > CLOSE_DISTANCE then
				window.close()
			elseif step == "ask" then
				showWait()
			end
		end
	end)
end

return AscensionUi

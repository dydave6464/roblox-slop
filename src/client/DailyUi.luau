-- The page "Daily" of the window Rewards: the ladder of seven days and the button that claims today's. The rules are in
-- Shared.Daily; RewardsUi makes the window.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local RewardFx = require(script.Parent.RewardFx)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Daily = require(Shared:WaitForChild("Daily"))
local Explore = require(Shared:WaitForChild("Explore"))
local Rewards = require(Shared:WaitForChild("Rewards"))

local SAY = 5 -- seconds an answer stands beside the button
local LEFT = Enum.TextXAlignment.Left
local NORMAL, LAST = 130, 190 -- the width of a card and of day 7, before they are made to fit
local FULL = "Make room first: your wing storage is full"

local DailyUi = {}

DailyUi.FULL = FULL

local body: Frame? = nil -- while the page shows
local message: TextLabel? = nil
local button: TextButton? = nil
local drawn = ""
local busy = false
local claimed = false -- paid, but the profile that says so has yet to come
local said: { text: string, ink: string, untilTime: number }? = nil -- instead of the usual line
local purse: () -> GuiObject? = function()
	return nil
end

---------------------------------------------------------------- what a day gives, in a picture and two short texts
type Gift = { art: string?, amount: string, what: string }
local ARTS = { { "^Coins", "coins" }, { "^Aura point", "aura" }, { "^Energy Crystal", "crystal" }, { "fragment", "fragment" } }

-- text: as Daily.view has it, "8.2K Coins". One without a number is a wing.
function DailyUi.gift(text: string, small: boolean): Gift
	local amount, what = string.match(text, "^(%d%S*) (.+)$")
	if not amount or not what then
		return { amount = "Wing", what = if small then "with a mutation" else text }
	end
	for _, pair in ARTS do
		if string.find(what, pair[1]) then
			if small then
				what = if pair[2] == "fragment" then "Wing fragment" else string.gsub(what, " %b()", "")
			end
			return { art = pair[2], amount = amount, what = what }
		end
	end
	return { art = "star", amount = amount, what = what }
end

-- The rarer of the two wings that day 7 can bring.
local function guardianWing(profile): string?
	for _, drop in Catalog.bosses[Catalog.planets[Explore.highestPlanet(profile)].boss].drops do
		if drop.rarity == "rare" then
			return drop.wing
		end
	end
	return nil
end

---------------------------------------------------------------- the clock
-- "2d 5h", "5h 12m", "12m", "less than a minute", for what is far away.
function DailyUi.span(seconds: number): string
	local minutes = math.floor(math.max(seconds, 0) / 60)
	local hours = minutes // 60
	if hours >= 24 then
		return `{hours // 24}d {hours % 24}h`
	elseif hours > 0 then
		return `{hours}h {minutes % 60}m`
	end
	return if minutes > 0 then minutes .. "m" else "less than a minute"
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Something to claim here.
function DailyUi.isReady(profile): boolean
	return not claimed and Daily.canClaim(profile, now())
end

---------------------------------------------------------------- drawing
local function drawCard(parent: Frame, profile, day, x: number, y: number, w: number, h: number, phone: boolean)
	local taken, today = day.state == "taken", day.state == "now"
	if claimed and today then
		taken, today = true, false
	end
	local last = day.step == Daily.STEPS
	local plate = UiKit.plate(parent, if taken then "green" elseif today then "gold" elseif last then "purple" else "blue", {
		name = "Day" .. day.step, size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(x + w / 2, y + h / 2), anchor = Vector2.new(0.5, 0.5),
		corner = if phone then 12 else 16, stroke = if phone then 3 else 5, lip = if phone then 5 else 9, rays = today or last,
	})
	local face = plate.face
	if today then
		plate.frame.ZIndex = 3 -- its ring lies over the neighbours
		UiKit.ring(plate.frame, if phone then 12 else 16)
		local scale = Instance.new("UIScale")
		scale.Parent = plate.frame
		local time = 0
		UiKit.animate(plate.frame, function(dt)
			time += dt
			scale.Scale = 1 + 0.02 * math.sin(time * 4) ^ 2
		end, false, function()
			scale.Scale = 1
		end)
	end
	local gift = DailyUi.gift(day.text, phone)
	local title, number, small = 30, 34, 18
	if phone then
		title, number, small = 20, 22, 16
	end
	local titleHigh, numberHigh = math.ceil(title * 1.3), math.ceil(number * 1.2)
	local textHigh = if phone then 40 else math.min(88, h * 0.27)
	UiKit.text(face, "Day " .. day.step, { name = "Title", size = title, fit = true, box = UDim2.new(1, -8, 0, titleHigh), position = UDim2.fromOffset(4, if phone then 1 else 6) })
	local top = titleHigh + (if phone then 0 else 8)
	local room = h - (if phone then 5 else 9) - top - numberHigh - textHigh - 4
	local side = math.min(room, w - 10)
	local at, middle = UDim2.new(0.5, 0, 0, top + room / 2), Vector2.new(0.5, 0.5)
	if gift.art then
		UiKit.icon(face, gift.art, { size = UDim2.fromOffset(side, side), position = at, anchor = middle, shadow = true })
	else
		local holder = Instance.new("Frame")
		holder.Name = "Wing"
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = middle
		holder.Position = at
		holder.Size = UDim2.fromOffset(w - 12, side)
		holder.ZIndex = 2
		holder.Parent = face
		local wingType = guardianWing(profile)
		if wingType then
			WingPicture.wing(holder, { wingType = wingType })
		end
	end
	UiKit.text(face, gift.amount, { name = "Amount", size = number, light = "number", fit = true, box = UDim2.new(1, -8, 0, numberHigh), position = UDim2.fromOffset(4, top + room) })
	local what = UiKit.text(face, gift.what, {
		name = "What", size = small, font = "body", light = "text", wrap = true, box = UDim2.new(1, -4, 0, textHigh), position = UDim2.fromOffset(2, top + room + numberHigh),
	})
	what.TextYAlignment = Enum.TextYAlignment.Top
	if taken then
		local tick = if phone then 54 else math.min(96, w - 10)
		UiKit.icon(face, "check", { size = UDim2.fromOffset(tick, tick), position = at, anchor = middle, shadow = true, z = 6 }).Name = "Tick"
	end
end

local claim: () -> ()

local function say(text: string, ink: string)
	if body then -- else nobody reads it, and it would stand there the next time
		said = { text = text, ink = ink, untilTime = os.clock() + SAY }
	end
end

-- What stands beside the button.
local function line(profile): (string, string)
	if said then
		return said.text, said.ink
	elseif DailyUi.isReady(profile) then
		return `Day {Daily.next(profile)} is ready!`, "text"
	end
	return "Next gift in " .. DailyUi.span(Daily.readyAt(profile, now()) - now()), "muted"
end

local function key(profile): string
	local parts = { tostring(claimed), tostring(busy), if said then said.text else "" }
	for _, day in Daily.view(profile, now()) do
		table.insert(parts, day.state .. day.text)
	end
	return table.concat(parts, "|")
end

local function draw()
	local profile, page = State.get(), body
	if not page or not profile then
		return
	end
	drawn = key(profile)
	UiKit.clear(page)
	local phone = Ui.view().kind == "phone"
	local room = Ui.sizeOf(page)
	local gap, edge = if phone then 8 else 12, if phone then 12 else 16
	local buttonHigh = if phone then 52 else 72
	local days = Daily.view(profile, now())
	local unit = math.min((room.X - 2 * edge - (#days - 1) * gap) / ((#days - 1) * NORMAL + LAST), 1)
	local high = math.min(if phone then 150 else 330, room.Y - buttonHigh - (if phone then 32 else 48))
	local top = if phone then 12 else math.max(16, (room.Y - high - buttonHigh - 24) / 2)
	local x = (room.X - ((#days - 1) * (NORMAL * unit + gap) + LAST * unit)) / 2
	for _, day in days do
		local w = (if day.step == #days then LAST else NORMAL) * unit
		drawCard(page, profile, day, x, top, w, high, phone)
		x += w + gap
	end

	local ready = DailyUi.isReady(profile)
	local wide = if phone then 200 else 340
	local y = top + high + (if phone then 14 else 24)
	button = UiKit.button(page, {
		name = "Claim", text = if ready then "Claim" else "Claimed", color = "green", size = UDim2.fromOffset(wide, buttonHigh),
		position = UDim2.fromOffset(room.X - edge - wide, y), onClick = function()
			claim()
		end,
	})
	UiKit.setButton(button :: TextButton, { enabled = ready })
	if busy then
		UiKit.setButton(button :: TextButton, { busy = true })
	end
	local text, ink = line(profile)
	message = UiKit.text(page, text, {
		name = "Message", size = if phone then 20 else 28, ink = ink, wrap = true, fit = true, align = LEFT,
		box = UDim2.fromOffset(room.X - 2 * edge - wide - 16, buttonHigh), position = UDim2.fromOffset(edge + 4, y),
	})
end

-- Draws again when something is another now; else only the time goes on.
function DailyUi.look()
	local profile = State.get()
	if not body or not profile then
		return
	end
	if said and os.clock() >= said.untilTime then
		said = nil
	end
	if key(profile) ~= drawn then
		draw()
	elseif message then
		local text = line(profile)
		if message.Text ~= text then
			message.Text = text
		end
	end
end

function claim()
	local profile = State.get()
	if busy or not profile or not DailyUi.isReady(profile) then
		return
	end
	local step = Daily.next(profile)
	busy, said = true, nil
	draw()
	local ok, given, reason = pcall(Remotes.ask, "DailyClaim")
	busy = false
	if ok and type(given) == "table" then
		claimed = Daily.canClaim(State.get() or profile, now()) -- until the profile says it too
		say(`You got {Rewards.text(given)}!`, "good")
		draw()
		local card = body and body:FindFirstChild("Day" .. step) :: GuiObject?
		if card then
			UiKit.pop(card, 0.8, 0.3)
			RewardFx.play(card, given, { coins = purse() })
		else -- the page was closed in the meantime
			Ui.notify("+" .. Rewards.text(given), "good")
		end
	else
		if reason == "inventory_full" then
			say(FULL, "bad")
			Ui.notify(FULL, "bad")
		elseif reason ~= "claimed" then
			say("That did not work. Try again.", "bad")
		end
		draw()
	end
end

---------------------------------------------------------------- for RewardsUi
-- target() answers where the Coins fly: the counter in the head of the window.
function DailyUi.setup(target: () -> GuiObject?)
	purse = target
	State.onChange(function()
		claimed = false
		DailyUi.look()
	end)
end

DailyUi.page = {
	id = "daily", title = "Daily", art = "gift", order = 1,
	show = function(frame: Frame)
		body = frame
		draw()
	end,
	hide = function()
		body, message, button, said = nil, nil, nil, nil
	end,
}

return DailyUi

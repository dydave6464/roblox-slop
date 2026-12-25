-- Short notices at the top in the middle: toasts, the banner of an event, and what other modules put there (the
-- goal on a phone, an aura that dropped, the travel sign). Reached through Ui (Ui.notify, Ui.toastArea,
-- Ui.banner). Must not require Ui, which requires it.
--
-- While a window is open, all of this waits but the answers to what the player does in there (Toasts.notify): they stand
-- at the lower edge of the window, away from its title, its tabs and what it shows.
--
-- They stand in the frame "Holder" one below the other, in the order of their LayoutOrder: large ones below 0, the
-- goal 0, toasts from 1. Sizes in there are design pixels.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Sounds = require(script.Parent.Sounds)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local UiWindow = require(script.Parent.UiWindow)
local WingPicture = require(script.Parent.WingPicture)
local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))

local Toasts = {}

export type Banner = {
	art: string?, model: Model?, color: string, title: string, text: string, short: string?, endsAt: number?, action: string?,
	onAction: (() -> ())?, onDone: (() -> ())?, over: (() -> boolean)?,
}

local GAP = 6
local BOTH = 80 -- a box this high has room for two
local DROP_SECONDS = 0.2
local SHORT, LONG = 2, 3 -- seconds a toast stays
local BUSY = 2 -- with more than so many waiting, each stays only as long as it takes to read
local READ, HURRY, SLOW = 20, 1.5, 4 -- characters in a second; the shortest and the longest time that gives
local AGAIN = 1 -- seconds that one stays at least that comes again
local ANSWERED = { Trade = true, Store = true } -- windows whose answers come as news of the server
local MOST_OTHERS, MOST = 3, 12 -- that wait: of news about others, of all
local BANNER_SECONDS = 6
local BANNER_ORDER = -20
local LEFT = Enum.TextXAlignment.Left

local holder: Frame? = nil
local redraws: { [Frame]: () -> () } = {} -- draws a notice again for another room
local counter = 0
local drops: { [GuiObject]: { tween: Tween, ends: number, at: UDim2 } } = {} -- on their way down
local stacking = false
local raised = false
local tracked = false -- the tracker shows
local requested = false -- a trade request stands in the place of a banner

-- What a notice looks like. others: it is not about the player's own things, and the higher, the sooner it gives way;
-- old: seconds after which nobody needs it. minor: the first of the player's own to go when far too many wait.
local KINDS = {
	good = { color = "green", art = "check" },
	bad = { color = "red", art = "warning" },
	info = { color = "blue", art = "info", minor = true },
	answer = { color = "blue", art = "info" },
	purchase = { color = "blue", art = "info" },
	waking = { color = "blue", art = "info", others = 1, old = 10 },
	vanished = { color = "blue", art = "info", others = 1, old = 60 },
	defeated = { color = "green", art = "check", others = 1, old = 60 },
	far = { color = "blue", art = "info", others = 2, old = 10 },
}

-- What happened, not what the player did. times: how often, when several wait with the same words; old: as above, for this
-- one alone; seen: for so many seconds, before something pushed it away.
type News = { text: string, look: any, times: number, at: number, old: number?, seen: number }
local line: { News } = {} -- that wait: for a window to close, or for one before them
local showing: { [Instance]: News } = {}
local hasHadItsTime: { [Instance]: () -> boolean } = {} -- also counts the seconds until now as seen

local function isOld(news: News): boolean
	local old = news.old or news.look.old
	return old ~= nil and os.clock() - news.at >= old
end

-- Whether news have to wait: a window is open.
local function newsWait(): boolean
	local window = UiWindow.shown()
	return window ~= nil and not ANSWERED[window]
end

---------------------------------------------------------------- the stack
local function shownIn(area: Frame): { GuiObject }
	local items = {}
	for _, child in area:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			table.insert(items, child)
		end
	end
	table.sort(items, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	return items
end

-- Where the notices stand on a phone while a trade request shows, or nil: in the place of the title and the tracker,
-- which wait then. Below the request they would lie over the buttons at the right thumb. And how much room is there.
local function besideRequest(): (any, number)
	local title, request = UiScreen.box("title"), UiScreen.box("request")
	if requested and title and request and UiScreen.view().kind == "phone" then
		return title, title.y + title.h - request.y - request.h - GAP
	end
	return nil, 0
end

-- How far down from the top of the list notices may reach: on a phone buttons stand below it.
local function reach(): number
	local beside, room = besideRequest()
	if beside then
		return room
	end
	local at = UiScreen.box("toasts")
	local below = UiScreen.box("up") or UiScreen.box("health") or UiScreen.box("title")
	return if at and below and UiScreen.view().kind == "phone" then below.y - 2 - at.y else math.huge
end

-- Whether what the list shows (those that `counts` answers true for) is too much for its room.
local function crowded(counts: (GuiObject) -> boolean): boolean
	local sum, n = 0, 0
	for _, item in if holder then holder:GetChildren() else {} do
		if item:IsA("GuiObject") and counts(item) then
			sum += item.Size.Y.Offset
			n += 1
		end
	end
	return n > 1 and sum + (n - 1) * GAP > reach()
end

-- Large notices give way: a banner to a fight, and all of them to a toast where there is no room for both.
local function hideLarge(area: Frame)
	local toast = false
	for _, item in area:GetChildren() do
		toast = toast or item.Name == "Toast"
	end
	local full = toast and crowded(function(item)
		return item.LayoutOrder ~= 0
	end)
	-- in flight on a narrow phone a toast would lie over the Up button for the second in which a step is celebrated
	local goal = area:FindFirstChild("Goal") :: GuiObject?
	local waits = goal and goal.Visible and goal:GetAttribute("Done") and UiScreen.box("up") ~= nil and crowded(function(item)
		return item.LayoutOrder >= 0
	end)
	local window, news = UiWindow.anyOpen(), newsWait()
	for _, item in area:GetChildren() do
		if item.Name == "Toast" then
			(item :: GuiObject).Visible = not waits and not (news and item:GetAttribute("News") == true)
		elseif item == goal then
			if window then
				(item :: GuiObject).Visible = false -- GoalLine shows it again
			end
		elseif item:IsA("GuiObject") and window and item.Name ~= "TravelSign" then
			item.Visible = false
		elseif item:IsA("GuiObject") and item.LayoutOrder == 0 then
			item.Visible = true
		elseif item:IsA("GuiObject") and item.LayoutOrder < 0 then
			local free = item.Name ~= "Banner" or (UiScreen.box("request") ~= nil and not requested)
			item.Visible = free and not full and not (requested and UiScreen.view().kind == "phone")
		end
	end
end

local function drop(item: GuiObject, at: UDim2)
	local tween = TweenService:Create(item, TweenInfo.new(DROP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = at })
	drops[item] = { tween = tween, ends = os.clock() + DROP_SECONDS, at = at }
	tween:Play()
end

-- Puts everything one below the other. fresh: this one drops in from above. One that still drops in goes on to
-- its new place: its tween would write the old one.
local function stack(fresh: GuiObject?)
	local area = holder
	if not area or stacking then
		return
	end
	stacking = true
	hideLarge(area)
	stacking = false
	local items = shownIn(area)
	local y = 0
	local own, request = UiScreen.box("toasts"), UiScreen.box("request")
	local sum, goal = -GAP, 0 -- the goal line is on its own: it must not take the tracker away
	for _, item in items do
		if item.LayoutOrder == 0 then
			goal = item.Size.Y.Offset + GAP
		else
			sum += item.Size.Y.Offset + GAP
		end
	end
	raised = false
	local x, beside = 0, besideRequest()
	local _, window = UiWindow.shown()
	if beside and own then -- on its lower edge, and up from there
		x = beside.x + beside.w / 2 - own.x - own.w / 2
		y = beside.y + beside.h - math.max(sum, 0) - own.y
	elseif requested and own and request then
		y = request.y + request.h + GAP - own.y -- below it
	elseif window and own then -- under the window, or over its lower edge where there is no room
		x = window.x + window.w / 2 - own.x - own.w / 2
		y = math.min(window.y + window.h + 2 * GAP, UiScreen.view().h - math.max(sum, 0) - 4) - own.y
	elseif items[1] and own and request and request.y < own.y and (items[1].Name == "Banner" or sum > reach()) then
		y = request.y - own.y -- on a narrow phone the tracker stands there, and gives way
		raised = true
	elseif own and request and request.y < own.y and not tracked and sum + goal > reach() then
		y = request.y - own.y -- nobody stands there
	end
	for _, item in items do
		local at = UDim2.new(0.5, x, 0, y)
		item.AnchorPoint = Vector2.new(0.5, 0)
		local running = drops[item]
		if running and os.clock() >= running.ends then
			drops[item], running = nil, nil :: any
		end
		if item == fresh and not UiScreen.reduced() then
			if running then
				running.tween:Cancel()
			end
			item.Position = at - UDim2.fromOffset(0, 20)
			drop(item, at)
		elseif not running then
			item.Position = at
		elseif running.at ~= at then
			running.tween:Cancel()
			drop(item, at)
		end
		y += item.Size.Y.Offset + GAP
	end
end

local function area(): Frame
	if holder and holder.Parent then
		return holder
	end
	local _, gui = UiScreen.layer("Toasts", 60)
	local frame = Instance.new("Frame")
	frame.Name = "Holder"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.BackgroundTransparency = 1
	frame.Active = false
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Parent = gui
	holder = frame
	frame.ChildAdded:Connect(function(child)
		if child:IsA("GuiObject") then
			for _, key in { "Size", "Visible" } do
				child:GetPropertyChangedSignal(key):Connect(function()
					stack()
				end)
			end
			stack()
		end
	end)
	frame.ChildRemoved:Connect(function()
		stack()
	end)
	UiWindow.onChange(function()
		for toast, news in table.clone(showing) do
			if not (toast :: Frame).Visible and isOld(news) then
				toast:Destroy() -- the window hid it for too long
			end
		end
		stack()
	end)
	local drawn = ""
	frame.Destroying:Connect(UiScreen.onLayout(function()
		local at = UiScreen.box("toasts")
		if not at then
			return
		end
		local s = UiScreen.view().scale
		scale.Scale = s
		frame.Position = UDim2.fromOffset((at.x + at.w / 2) * s, at.y * s) -- outside of its own UIScale
		frame.Size = UDim2.fromOffset(at.w, at.h)
		local request = UiScreen.box("request")
		local key = `{at.w} {if request then request.w else ""} {UiScreen.view().kind}`
		if key ~= drawn then
			drawn = key
			for _, redraw in table.clone(redraws) do
				redraw()
			end
		end
		stack()
	end))
	return frame
end

-- The list the notices stand in, for another one that must not overlap them.
function Toasts.toastArea(): Frame
	return area()
end

-- Puts a notice into the list. draw(frame) sets its size and fills it, also again after a change of the room.
function Toasts.add(name: string, order: number, draw: (Frame) -> ()): Frame
	local parent = area()
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.LayoutOrder = order
	frame.Active = false -- taps go through it to the game
	frame.BackgroundTransparency = 1
	redraws[frame] = function()
		frame:ClearAllChildren()
		draw(frame)
	end
	frame.Destroying:Connect(function()
		redraws[frame], drops[frame] = nil, nil
	end)
	draw(frame)
	frame.Parent = parent
	stack(frame)
	return frame
end

-- What the notices cover now, in design pixels; nil while none shows.
function Toasts.covers(): { x: number, y: number, w: number, h: number }?
	local at = UiScreen.box("toasts")
	local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
	for _, item in if holder and at then shownIn(holder) else {} do
		local size, own = UiScreen.sizeOf(item), if drops[item] then drops[item].at else item.Position
		local x, y = (at :: any).x + (at :: any).w / 2 + own.X.Offset, (at :: any).y + own.Y.Offset
		left, right = math.min(left, x - size.X / 2), math.max(right, x + size.X / 2)
		top, bottom = math.min(top, y), math.max(bottom, y + size.Y)
	end
	return if right > left then { x = left, y = top, w = right - left, h = bottom - top } else nil
end

-- A trade request shows, or is gone: the notices go below it, on a phone beside it, and a banner waits.
function Toasts.setRequest(on: boolean)
	if on ~= requested then
		requested = on
		stack()
	end
end

function Toasts.hasRequest(): boolean
	return requested
end

-- The tracker shows, or not: on a narrow phone it stands over the notices.
function Toasts.setTracker(on: boolean)
	if on ~= tracked then
		tracked = on
		stack()
	end
end

-- Whether this one is too high for the room between the tracker and the buttons.
function Toasts.isTooHigh(item: GuiObject): boolean
	return tracked and item.Size.Y.Offset > reach()
end

-- Whether the notices stand higher than their box, in the place of the tracker.
function Toasts.isRaised(): boolean
	return raised
end

-- Whether the goal line has no room beside the toasts there are.
function Toasts.isFull(line: GuiObject?): boolean
	local toast = false
	for _, item in if holder then shownIn(holder) else {} do
		toast = toast or item.Name == "Toast"
	end
	local at = UiScreen.box("toasts")
	return toast and ((at ~= nil and at.h < BOTH) or crowded(function(item)
		return item == line or item.LayoutOrder > 0
	end))
end

-- Fades everything in there and destroys it. At once with Reduced Motion.
function Toasts.fade(gui: Instance, seconds: number)
	if not gui.Parent then
		return
	end
	local function gone()
		gui:Destroy()
		stack()
	end
	if UiScreen.reduced() then
		gone()
		return
	end
	local info = TweenInfo.new(seconds)
	for _, part in gui:GetDescendants() do
		local goal: { [string]: any }? = nil
		if part:IsA("TextLabel") then
			goal = { TextTransparency = 1 }
		elseif part:IsA("ImageLabel") then
			goal = { ImageTransparency = 1 }
		elseif part:IsA("UIStroke") then
			goal = { Transparency = 1 }
		elseif part:IsA("Frame") then
			goal = { BackgroundTransparency = 1 }
		end
		if goal then
			TweenService:Create(part, info, goal):Play()
		end
	end
	task.delay(seconds, gone)
end

-- Fades a notice after so many seconds. Only the time in which it shows counts: others may hide it. fade: how long that takes.
-- Answers a function that tells for how long it has been seen.
function Toasts.expire(frame: GuiObject, seconds: number, fade: number?): () -> number
	local seen, last = 0, os.clock()
	local function count(): number
		local now = os.clock()
		seen += if frame.Visible then now - last else 0
		last = now
		return seen
	end
	task.spawn(function()
		while count() < seconds and frame.Parent do
			task.wait(math.clamp(seconds - seen, 0.01, 0.1))
		end
		Toasts.fade(frame, fade or 0.3)
	end)
	return count
end

---------------------------------------------------------------- toasts
-- Sets the size of the toast and fills it; answers whether the text is a long one.
local function drawToast(frame: Frame, text: string, kind: any): boolean
	local phone = UiScreen.view().kind == "phone"
	local high, icon, side, pad = 56, 58, 76, 20
	local size, small = 27, 22
	if phone then
		high, icon, side, pad = 38, 36, 46, 12
		size, small = 19, 16
	end
	local most = area().Size.X.Offset
	if most < 300 then
		icon, side, pad = 28, 36, 8
	end
	local bounds = UiScreen.textBounds(text, "display", size)
	local long = bounds.X + 6 + side + pad > most
	if long then
		size = small
		bounds = UiScreen.textBounds(text, "display", size, most - side - pad - 6)
	end
	local lip = if phone then 5 else 7
	frame.Size = UDim2.fromOffset(math.min(math.ceil(bounds.X) + 6 + side + pad, most), math.max(high, math.ceil(bounds.Y) + lip + 12))
	UiKit.plate(frame, kind.color, { corner = if phone then 12 else 16, stroke = if phone then 3 else 4, lip = lip })
	UiKit.icon(frame, kind.art, {
		size = UDim2.fromOffset(icon, icon), position = UDim2.new(0, if phone then 6 else 10, 0.5, -lip / 2), anchor = Vector2.new(0, 0.5),
		tint = Color3.new(1, 1, 1), shadow = true, z = 4,
	})
	UiKit.text(frame, text, {
		size = size, wrap = long, align = LEFT, z = 5,
		box = UDim2.new(1, -side - pad + 6, 1, -lip), position = UDim2.fromOffset(side, 0),
	})
	return long
end

-- Which one goes when too many wait: the first about others, those far away before a guardian here; else the oldest minor
-- one of the player's own. Never `kept`. Nil when there is none: what the player got is told, however long that takes.
local function leastNeeded(kept: News?, onlyOthers: boolean): number?
	local out, most = nil, 0
	for i, one in line do
		local need = one.look.others or (if one.look.minor and not onlyOthers then 0.5 else 0)
		if one ~= kept and need > most then
			out, most = i, need
		end
	end
	return out
end

local nextNews: () -> boolean
local lineRuns = false

local function runLine()
	if lineRuns then
		return
	end
	lineRuns = true
	task.spawn(function()
		while #line > 0 do
			task.wait(0.1)
			while nextNews() do
			end
		end
		lineRuns = false
	end)
end

-- One that waits. back: it was seen for a moment and comes again as the next one.
local function queue(news: News, back: boolean?)
	for _, one in line do
		if one.text == news.text and one.look == news.look then
			one.times += if news.look.others then 0 else news.times
			one.at = math.max(one.at, news.at)
			one.seen = 0 -- it says something new now
			return
		end
	end
	table.insert(line, if back then 1 else #line + 1, news)
	local kept, others = if back then news else nil, 0
	for _, one in line do
		others += if one.look.others then 1 else 0
	end
	local out = if others > MOST_OTHERS then leastNeeded(kept, true) elseif #line > MOST then leastNeeded(kept, false) else nil
	if out then
		table.remove(line, out)
	end
	runLine()
end

-- The toasts there are, the first one to give way first: those about others, then the oldest.
local function toastsNow(): ({ Frame }, number)
	local toasts, others = {}, 0
	for _, item in area():GetChildren() do
		if item.Name == "Toast" then
			table.insert(toasts, item) -- also one that waits for the goal line: else they all come at once after it
		elseif item:IsA("GuiObject") and item.Visible then
			others += 1
		end
	end
	local function rank(toast: Instance): number
		local news = showing[toast]
		return (toast :: Frame).LayoutOrder - (news and news.look.others or 0) * 1e6
	end
	table.sort(toasts, function(a, b)
		return rank(a) < rank(b)
	end)
	return toasts, others
end

local function room(others: number, news: boolean): number
	local at = UiScreen.box("toasts")
	return if others > 0 or (news and UiScreen.view().kind == "phone") or (at and at.h < BOTH) or UiWindow.anyOpen() then 1 else 2
end

-- Makes room for another one. News that had no time to be read come again later, but not those from far away.
local function giveWay(toast: Frame)
	local news, isDone = showing[toast], hasHadItsTime[toast]
	local done = isDone ~= nil and isDone()
	toast:Destroy()
	if news and not done and news.look ~= KINDS.far and not isOld(news) then
		queue(news, true)
	end
end

local function lookOf(kind: string?): any
	return (KINDS :: any)[kind or "info"] or KINDS.info
end

-- The seconds it takes to read this. Characters count, not their bytes and not the tags between them.
local function readingTime(text: string): number
	local plain = string.gsub(text, "<[^<>]+>", "")
	return math.clamp((utf8.len(plain) or #plain) / READ, HURRY, SLOW)
end

local function show(text: string, look: any, news: News?)
	if look == KINDS.bad then
		Sounds.play("purchase_error")
	end
	local toasts, others = toastsNow()
	while #toasts >= room(others, news ~= nil) do
		giveWay(table.remove(toasts, 1) :: Frame)
	end
	counter += 1
	local long = false
	local toast = Toasts.add("Toast", counter, function(frame)
		long = drawToast(frame, text, look)
	end)
	toast:SetAttribute("News", news ~= nil)
	showing[toast] = news
	toast.Destroying:Connect(function()
		showing[toast], hasHadItsTime[toast] = nil, nil
	end)
	if #toasts > 0 and crowded(function(item)
		return item.Name == "Toast"
	end) then
		giveWay(toasts[1]) -- a long one needs the room of both
		stack()
	end
	local time = if long then LONG else SHORT
	if news and #line > BUSY then
		time = math.min(time, readingTime(text))
	end
	local before = if news then news.seen else 0
	local rest = if before > 0 then math.max(time - before, AGAIN) else time
	local count = Toasts.expire(toast, rest, 0.2)
	if news then
		hasHadItsTime[toast] = function()
			local now = count()
			news.seen = before + now
			return now >= rest or news.seen >= time
		end
	end
end

-- An answer to what the player just did: it shows at once, also with a window open.
-- kind: "good" (green), "bad" (red, with a sound) or none (blue)
function Toasts.notify(text: string, kind: string?)
	show(text, lookOf(kind))
end

-- Shows the next one that waits, if there is room: own ones first. They push nothing away but one from far away.
function nextNews(): boolean
	for i = #line, 1, -1 do
		if isOld(line[i]) then
			table.remove(line, i)
		end
	end
	local at, least = 0, math.huge
	for i, one in line do
		local others = one.look.others or 0
		if others < least then
			at, least = i, others
		end
	end
	local news = line[at]
	if not news then
		return false
	end
	local far = news.look == KINDS.far
	if newsWait() or (far and UiWindow.anyOpen()) then
		return false
	end
	local toasts, others = toastsNow()
	local first = showing[toasts[1]]
	if #toasts >= room(others, true) and (far or not (first and first.look == KINDS.far)) then
		return false
	end
	table.remove(line, at)
	show(if news.times > 1 then `{news.text} (x{news.times})` else news.text, news.look, news)
	return true
end

--[[ Something that happened, whatever the player is doing: it waits until a window closes and those before it have been
seen. What the player got or did is never lost, unless it has an `old`. kind: as above, or
"purchase": blue, and never the one to go when far too many wait, as "good";
"answer": the blue answer to what the player just did in the world; it shows at once, as a refusal ("bad") does;
"waking", "vanished", "defeated": about the guardian here; "far": about others somewhere else. Of these few wait, and not for long.
old: seconds after which it is not true any more, for one that names a time. ]]
function Toasts.news(text: string, kind: string?, old: number?)
	local look = lookOf(kind)
	if look == KINDS.bad or look == KINDS.answer then
		show(text, look)
		return
	end
	queue({ text = text, look = look, times = 1, at = os.clock(), old = old, seen = 0 })
	while nextNews() do
	end
end

---------------------------------------------------------------- the banner of an event
local banners: { Banner } = {}
local bannerRuns = false

local function timeLeft(props: Banner): number?
	return if props.endsAt then props.endsAt - workspace:GetServerTimeNow() else nil
end

local function isOver(props: Banner): boolean
	local left = timeLeft(props)
	return (left ~= nil and left <= 0) or (props.over ~= nil and props.over())
end

-- Answers the label of the time, if there is one. On a phone it says only what and where (`short`).
local function drawBanner(frame: Frame, props: Banner, onAction: () -> ()): TextLabel?
	local phone = UiScreen.view().kind == "phone"
	local room = (UiScreen.box("request") or UiScreen.box("toasts") :: any).w
	local wide = math.min(if phone then 400 else 560, room)
	local narrow = phone and wide < 300 -- the title and the place on two lines each
	local high, side, pad, first = 96, 72, 12, 38
	local titleSize, textSize, timeSize, buttonWide = 28, 20, 24, 128
	if phone then
		high, side, pad, first = 64, 48, 6, 28
		titleSize, textSize, timeSize, buttonWide = 20, 16, 16, 84
	end
	if narrow then
		high, side, first, buttonWide = 90, 44, 42, 68
	end
	frame.Size = UDim2.fromOffset(wide, high)
	local lip = if phone then 6 else 9
	local face = UiKit.plate(frame, props.color, { corner = if phone then 14 else 18, stroke = if phone then 4 else 5, lip = lip, rays = true }).face
	local left = timeLeft(props)
	local x = if props.model or props.art or left then 2 * pad + side else 2 * pad
	if props.model then
		local picture = Instance.new("Frame")
		picture.Name = "Picture"
		picture.BackgroundTransparency = 1
		picture.Size = UDim2.fromOffset(side, side)
		picture.Position = UDim2.new(0, pad, 0.5, -side / 2)
		picture.ZIndex = 3
		picture.Parent = face
		WingPicture.model(picture, props.model:Clone())
	elseif props.art then
		UiKit.icon(face, props.art, {
			size = UDim2.fromOffset(side, side), position = UDim2.new(0, pad, 0.5, 0), anchor = Vector2.new(0, 0.5), tint = Color3.new(1, 1, 1), shadow = true,
		})
	end
	local words = wide - x - pad - (if props.action then buttonWide + pad else 0)
	UiKit.text(face, props.title, {
		name = "Title", size = titleSize, fit = true, wrap = narrow, align = LEFT, box = UDim2.fromOffset(words, first), position = UDim2.fromOffset(x, 2),
	})
	UiKit.text(face, if phone then props.short or props.text else props.text, {
		name = "Words", size = textSize, fit = true, wrap = true, font = "body", light = "text", align = LEFT,
		box = UDim2.fromOffset(words, high - lip - first - 3), position = UDim2.fromOffset(x, first + 2),
	})
	local label: TextLabel? = nil
	if left then -- over the lower edge of the picture: the words need all the room beside it
		label = UiKit.text(face, Format.time(left), {
			name = "Time", size = timeSize, light = "number", z = 6, box = UDim2.fromOffset(side + 2 * pad, timeSize + 6), position = UDim2.new(0, 0, 1, -timeSize - 6),
		})
	end
	if props.action then
		local buttonHigh = if phone then 48 else 60
		UiKit.button(face, {
			name = "Action", text = props.action, color = "green", size = UDim2.fromOffset(buttonWide, buttonHigh), textSize = if phone then 18 else 26,
			position = UDim2.new(1, -pad, 0.5, 0), anchor = Vector2.new(1, 0.5), onClick = onAction,
		})
	end
	return label
end

local function showBanner(props: Banner)
	local label: TextLabel? = nil
	local done = false
	local frame = Toasts.add("Banner", BANNER_ORDER, function(frame)
		label = drawBanner(frame, props, function()
			done = true
			if props.onAction then
				props.onAction()
			end
		end)
	end)
	local seen, last = 0, os.clock() -- only the time in which it shows counts
	while not done and seen < BANNER_SECONDS and frame.Parent do
		if isOver(props) then
			break
		end
		local left = timeLeft(props)
		if left and label then
			label.Text = Format.time(left)
		end
		task.wait(0.1)
		local now = os.clock()
		seen += if frame.Visible then now - last else 0
		last = now
	end
	Toasts.fade(frame, 0.2)
end

--[[ Ui.banner(props)
A large notice of an event, for 6 seconds; several wait for each other and for the end of a fight. props: title,
text (one sentence), short (a few words instead of it on a phone), color, art or model (stays the caller's), endsAt
(the server's clock: shows the time left), action and onAction (a button), onDone (it is gone, or its event ended
before it could show), over (answers whether it is no longer true: then it goes, or never comes). ]]
function Toasts.banner(props: Banner)
	table.insert(banners, props)
	if bannerRuns then
		return
	end
	bannerRuns = true
	task.spawn(function()
		while #banners > 0 do
			local next = table.remove(banners, 1) :: Banner
			while (requested or UiWindow.anyOpen() or not UiScreen.box("request")) and not isOver(next) do -- a fight has no place for it
				task.wait(0.3)
			end
			if not isOver(next) then
				local ok, message = pcall(showBanner, next)
				if not ok then
					warn("Ui.banner: " .. tostring(message))
				end
			end
			if next.onDone then
				task.spawn(next.onDone)
			end
			task.wait(0.25)
		end
		bannerRuns = false
	end)
end

---------------------------------------------------------------- over a thing in the world
--[[ Toasts.rise(part, art, text, props?)
"+3" that rises from a part and fades. props: above (studs over its middle, 3), line (how many lines
higher than another one there), light (a colour of UiTheme.light, "text"), name. ]]
function Toasts.rise(part: BasePart, art: string, text: string, props: any?)
	props = props or {}
	local view = UiScreen.view()
	local phone = view.kind == "phone"
	local size, icon = if phone then 24 else 30, if phone then 32 else 40
	local wide = math.ceil(UiScreen.textBounds(text, "display", size).X) + 8
	local gui = Instance.new("BillboardGui")
	gui.Name = props.name or "Rise"
	gui.Adornee = part
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset((icon + 6 + wide) * view.scale, (icon + 8) * view.scale)
	gui.StudsOffsetWorldSpace = Vector3.new(0, props.above or 3, 0)
	gui.SizeOffset = Vector2.new(0, props.line or 0) -- in its own heights
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1 / view.scale, 1 / view.scale)
	local scale = Instance.new("UIScale")
	scale.Scale = view.scale
	scale.Parent = root
	root.Parent = gui
	UiKit.icon(root, art, { size = UDim2.fromOffset(icon, icon), position = UDim2.fromOffset(0, 2), shadow = true })
	UiKit.text(root, text, { size = size, light = props.light, align = LEFT, box = UDim2.new(0, wide, 1, 0), position = UDim2.fromOffset(icon + 6, 0) })
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	if not UiScreen.reduced() then
		TweenService:Create(gui, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 3, 0),
		}):Play()
	end
	task.delay(0.8, function()
		Toasts.fade(gui, 0.4)
	end)
end

return Toasts

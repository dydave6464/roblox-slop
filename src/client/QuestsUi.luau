-- The page "Quests" of the window Rewards: three quests of the day and three of the week, each with its own claim, and
-- the bonus for all three. The rules are in Shared.Quests; RewardsUi makes the window.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyUi = require(script.Parent.DailyUi)
local Remotes = require(script.Parent.Remotes)
local RewardFx = require(script.Parent.RewardFx)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Quests = require(Shared:WaitForChild("Quests"))
local Rewards = require(Shared:WaitForChild("Rewards"))

local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local PERIODS = { { id = "daily", title = "Daily" }, { id = "weekly", title = "Weekly" } }

local QuestsUi = {}

local body: Frame? = nil -- while the page shows
local times: { [string]: TextLabel } = {}
local drawn = ""
local asking: { [string]: boolean } = {} -- by quest id
local got: { [string]: boolean } = {} -- paid, but the profile that says so has yet to come
local purse: () -> GuiObject? = function()
	return nil
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- done, claimed: of a quest or a bonus
local function isOpen(item): boolean
	return item.done and not item.claimed and not got[item.id]
end

-- Something to claim here.
function QuestsUi.isReady(profile): boolean
	local view = Quests.view(profile, now())
	if view.owed and not got[view.owed.id] then
		return true
	end
	for _, period in PERIODS do
		local one = view[period.id]
		if isOpen(one.all) then
			return true
		end
		for _, quest in one.quests do
			if isOpen(quest) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------- claiming
local draw: () -> ()

local function claim(id: string)
	if asking[id] or got[id] then
		return
	end
	asking[id] = true
	draw()
	local ok, given, reason = pcall(Remotes.ask, "QuestClaim", id)
	asking[id] = nil
	if ok and type(given) == "table" then
		got[id] = true
		draw()
		local row = body and body:FindFirstChild(id) :: GuiObject?
		if row then
			UiKit.pop(row, 0.9, 0.3)
			RewardFx.play(row, given, { coins = purse() })
		end
		Ui.notify("+" .. Rewards.text(given), "good")
		return
	end
	draw()
	if reason == "inventory_full" then
		Ui.notify(DailyUi.FULL, "bad")
	elseif reason == "unknown" or reason == "not_done" then
		Ui.notify("New quests are here!")
	elseif reason ~= "claimed" then
		Ui.notify("That did not work. Try again.", "bad")
	end
end

---------------------------------------------------------------- drawing
type Place = { x: number, y: number, w: number, h: number }

local function frameAt(name: string, at: Place): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(at.x + at.w / 2, at.y + at.h / 2)
	frame.Size = UDim2.fromOffset(at.w, at.h)
	frame.Parent = body
	return frame
end

local function tick(parent: Instance, side: number, right: number, down: number?)
	UiKit.icon(parent, "check", {
		size = UDim2.fromOffset(side, side), position = UDim2.new(1, -right, 0.5, down or -3), anchor = Vector2.new(1, 0.5), shadow = true, z = 6,
	}).Name = "Tick"
end

-- "8.2K Coins, 30 Aura": a row is narrow.
local function short(reward: string): string
	return (string.gsub(reward, "Aura points?", "Aura"))
end

-- "12/30", "1.2K/45K"
local function progressText(quest): string
	return Format.short(quest.progress) .. "/" .. Format.short(quest.goal)
end

local function share(quest): number
	return if quest.goal > 0 then quest.progress / quest.goal else 0
end

local function claimButton(parent: Instance, id: string, size: UDim2, position: UDim2, anchor: Vector2)
	local button = UiKit.button(parent, {
		name = "Claim", text = "Claim", color = "green", size = size, position = position, anchor = anchor, z = 6,
		onClick = function()
			claim(id)
		end,
	})
	if asking[id] then
		UiKit.setButton(button, { busy = true })
	end
end

-- A desktop's row: the text, a bar and the pay, in a low window beside the bar; the button at the right end.
local function drawRow(quest, at: Place)
	local open, claimed = isOpen(quest), quest.claimed or got[quest.id]
	local frame = frameAt(quest.id, at)
	local face = UiKit.plate(frame, if claimed then "steel" elseif open then "gold" else "white", { corner = 14, stroke = 4, lip = 7, gloss = open }).face
	local h = at.h - 7
	local free = if open then 156 elseif claimed then 70 else 0
	local low = at.h < 100
	local barHigh, payHigh = 24, if low then 0 else 22
	local textHigh = h - barHigh - payHigh - (if low then 6 else 10)
	UiKit.text(face, quest.text, {
		name = "Quest", size = 22, ink = "text", wrap = true, fit = true, align = LEFT, box = UDim2.new(1, -24 - free, 0, textHigh), position = UDim2.fromOffset(14, 2),
	})
	local whole = low and quest.done -- the pay takes the place of the full bar
	if not whole then
		UiKit.bar(face, if quest.done then "green" else "sky", {
			size = if low then UDim2.new(0.4, -20 - free / 2, 0, barHigh) else UDim2.new(1, -28 - free, 0, barHigh), position = UDim2.fromOffset(14, 2 + textHigh), textSize = 20, stroke = 3,
		}).set(share(quest), progressText(quest))
	end
	local payRoom = if low and not whole then at.w * 0.6 - 10 - free / 2 else at.w - 24 - free
	local pay = if Ui.textBounds(quest.reward, "body", 18).X <= payRoom then quest.reward else short(quest.reward)
	UiKit.text(face, pay, {
		name = "Pay", size = 18, ink = if open or claimed then "text" else "price", fit = true, align = LEFT,
		box = if low and not whole then UDim2.new(0.6, -10 - free / 2, 0, barHigh) else UDim2.new(1, -24 - free, 0, math.max(payHigh, 22)),
		position = if whole then UDim2.fromOffset(14, 2 + textHigh) elseif low then UDim2.new(0.4, 4 - free / 2, 0, 2 + textHigh) else UDim2.fromOffset(14, h - payHigh - 4),
	})
	if open then
		claimButton(frame, quest.id, UDim2.fromOffset(140, 66), UDim2.new(1, -10, 0.5, -3), Vector2.new(1, 0.5))
	elseif claimed then
		tick(face, 56, 10)
	end
end

-- A phone's row. Ready to claim, the row itself is the button.
local function drawSmallRow(quest, at: Place)
	local open, claimed = isOpen(quest), quest.claimed or got[quest.id]
	local pay = short(quest.reward)
	local frame = frameAt(quest.id, at)
	if open then
		local button = UiKit.button(frame, {
			name = "Claim", text = "", color = "green", size = UDim2.fromScale(1, 1), corner = 11, lip = 5, stroke = 3, onClick = function()
				claim(quest.id)
			end,
		})
		if asking[quest.id] then
			UiKit.setButton(button, { busy = true })
			return
		end
		local face = UiKit.faceOf(button) :: Frame
		local right = 74
		UiKit.text(face, quest.text, { name = "Quest", size = 16, font = "body", light = "text", fit = true, align = LEFT, box = UDim2.new(1, -14, 0.5, 0), position = UDim2.fromOffset(8, 0), z = 4 })
		UiKit.text(face, pay, { name = "Pay", size = 16, font = "body", light = "number", fit = true, align = LEFT, box = UDim2.new(1, -20 - right, 0.5, 0), position = UDim2.new(0, 8, 0.5, -1), z = 4 })
		UiKit.text(face, "Claim", { name = "Word", size = 22, box = UDim2.new(0, right, 0, 24), position = UDim2.new(1, -right - 8, 1, -26), z = 4 })
		return
	end
	local face = UiKit.plate(frame, if claimed then "steel" else "white", { corner = 11, stroke = 3, lip = 5, gloss = false }).face
	UiKit.text(face, quest.text, { name = "Quest", size = 16, ink = "text", fit = true, align = LEFT, box = UDim2.new(1, -14, 0, 21), position = UDim2.fromOffset(8, 1) })
	local barWide = math.min(130, at.w * 0.34)
	local progress = progressText(quest)
	if Ui.textBounds(progress, "display", 16).X > barWide - 8 then -- the goal itself stands in the text above
		progress = `{math.floor(100 * math.min(share(quest), 1))}%`
	end
	UiKit.bar(face, if quest.done then "green" else "sky", {
		size = UDim2.fromOffset(barWide, 18), position = UDim2.fromOffset(8, 23), textSize = 16, stroke = 2, corner = 6,
	}).set(share(quest), progress)
	if claimed then
		tick(face, 28, 8, 9)
	else
		UiKit.text(face, pay, { name = "Pay", size = 16, ink = "price", fit = true, align = RIGHT, box = UDim2.new(1, -barWide - 26, 0, 20), position = UDim2.fromOffset(barWide + 16, 22) })
	end
end

-- The bonus for all three; wings of past weeks that found no room come first and stand in its place.
local function drawBonus(period, one, owed, at: Place, phone: boolean)
	local item = one.all
	local text, color = "All 3: " .. item.reward, "purple"
	local open, claimed = isOpen(item), item.claimed or got[item.id]
	if owed and not got[owed.id] then
		item, open, claimed = owed, true, false
		text, color = (if owed.count > 1 then `{owed.count} wings` else "A wing") .. " from last week", "magenta"
		if at.w >= 370 and not phone then -- else the button leaves no room
			text ..= ": " .. owed.reward
		end
	end
	local frame = frameAt(item.id, at)
	local free = if open then (if phone then 92 else 156) elseif claimed then (if phone then 44 else 76) else (if phone then 50 else 84)
	local face = UiKit.plate(frame, if claimed then "steel" else color, {
		corner = if phone then 11 else 14, stroke = if phone then 3 else 4, lip = if phone then 5 else 8, rays = open,
	}).face
	UiKit.text(face, text, {
		name = "Bonus", size = if phone then 16 else 22, font = "body", light = "text", wrap = true, fit = true, align = LEFT,
		box = UDim2.new(1, -20 - free, 1, 0), position = UDim2.fromOffset(12, 0),
	})
	if open then
		claimButton(frame, item.id, if phone then UDim2.fromOffset(88, 48) else UDim2.fromOffset(140, 64), UDim2.new(1, if phone then -2 else -10, 0.5, if phone then 0 else -3), Vector2.new(1, 0.5))
	elseif claimed then
		tick(face, if phone then 38 else 60, 8)
	else
		local n = 0
		for _, quest in one.quests do
			n += if quest.claimed or got[quest.id] then 1 else 0
		end
		UiKit.text(face, n .. "/3", { name = "Count", size = if phone then 22 else 34, light = "number", box = UDim2.new(0, free, 1, 0), position = UDim2.new(1, -free, 0, 0) })
	end
end

local function timeText(one): string
	return "New in " .. DailyUi.span(one.endsAt - now())
end

local function key(view): string
	local parts = {}
	local function add(item)
		table.insert(parts, table.concat({ item.id, tostring(item.done), tostring(item.claimed), item.reward, tostring(asking[item.id]), tostring(got[item.id]) }, " "))
	end
	for _, period in PERIODS do
		add(view[period.id].all)
		for _, quest in view[period.id].quests do
			add(quest)
			table.insert(parts, quest.text .. progressText(quest))
		end
	end
	if view.owed then
		add(view.owed)
		table.insert(parts, tostring(view.owed.count))
	end
	return table.concat(parts, "|")
end

function draw()
	local profile, page = State.get(), body
	if not page or not profile then
		return
	end
	local view = Quests.view(profile, now())
	drawn = key(view)
	table.clear(times)
	UiKit.clear(page)
	local phone = Ui.view().kind == "phone"
	local room = Ui.sizeOf(page)
	local edge, between, gap = 14, 16, 10
	local head, bonus, most = 42, 84, 110
	if phone then
		edge, between, gap = 6, 8, 4
		head, bonus, most = 24, 44, 50
	end
	local w = (room.X - 2 * edge - between) / 2
	local top = if phone then 2 else 8
	local h = math.min(most, (room.Y - top - head - bonus - 4 * gap - (if phone then 0 else 4)) / 3)
	for i, period in PERIODS do
		local one = view[period.id]
		local x = edge + (i - 1) * (w + between)
		UiKit.text(page, period.title, {
			name = "Title_" .. period.id, size = if phone then 20 else 32, align = LEFT, box = UDim2.fromOffset(w * 0.45, head), position = UDim2.fromOffset(x + 4, top),
		})
		times[period.id] = UiKit.text(page, timeText(one), {
			name = "Time_" .. period.id, size = if phone then 16 else 20, ink = "muted", fit = true, align = RIGHT, box = UDim2.fromOffset(w * 0.55 - 8, head), position = UDim2.fromOffset(x + w * 0.45, top),
		})
		local y = top + head + (if phone then 0 else 4)
		for _, quest in one.quests do
			local at = { x = x, y = y, w = w, h = h }
			if phone then
				drawSmallRow(quest, at)
			else
				drawRow(quest, at)
			end
			y += h + gap
		end
		drawBonus(period, one, if period.id == "weekly" then view.owed else nil, { x = x, y = y, w = w, h = bonus }, phone)
	end
end

-- Draws again when something is another now; else only the times go on.
function QuestsUi.look()
	local profile = State.get()
	if not body or not profile then
		return
	end
	local view = Quests.view(profile, now())
	if key(view) ~= drawn then
		draw()
		return
	end
	for id, label in times do
		local text = timeText(view[id])
		if label.Text ~= text then
			label.Text = text
		end
	end
end

---------------------------------------------------------------- for RewardsUi
function QuestsUi.setup(target: () -> GuiObject?)
	purse = target
	State.onChange(function()
		table.clear(got)
		QuestsUi.look()
	end)
end

QuestsUi.page = {
	id = "quests", title = "Quests", art = "star", order = 2,
	show = function(frame: Frame)
		body = frame
		draw()
	end,
	hide = function()
		body = nil
		table.clear(times)
	end,
}

return QuestsUi

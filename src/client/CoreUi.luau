-- The Core of the station for the player: its window, opened with the prompt of the column, with how full it is, the
-- minerals that it takes, "Give" for each and "Give all", and today's best helpers. The server (StationCore) decides
-- everything; what a gift would bring comes from the same rules (CoreRules). How the column looks is in CoreView.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local CoreRules = require(Shared:WaitForChild("CoreRules"))
local Format = require(Shared:WaitForChild("Format"))

local TAG, WINDOW = "StationCore", "Core"
local CLOSE_DISTANCE = 30 -- studs from where it was opened, as at the shops
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local COLORS = { common = "common", uncommon = "rare" }
local REASONS = {
	full = "The Core is full already. Nothing was taken.",
	half = "Others can help too: you gave your half.",
	nothing = "You have no minerals for the Core.",
	too_far = "Come closer to the Core.",
	no_profile = "Your data is still loading. Try again in a moment.",
	cooldown = "Wait a moment, then try again.",
}
local OTHER = "That did not work. Please try again."

export type Now = { filled: number, players: number, mine: number, limited: boolean?, comesAt: number?, best: { { name: string, power: number } } }

local CoreUi = {}

local now: Now = { filled = 0, players = 1, mine = 0, best = {} } -- what the server last said
local listeners: { (Now) -> () } = {}
local window
local body: Frame? = nil -- while the window shows
local drawn = "" -- what it shows
local line: TextLabel? = nil -- under the bar; with a time in it
local sending = false
local openedAt: Vector3? = nil

function CoreUi.current(): Now
	return now
end

-- Calls f with every news of the server, and at once with the last.
function CoreUi.onChange(f: (Now) -> ())
	table.insert(listeners, f)
	f(now)
end

-- What stands under the bar: what the Core is for, or when the Star Heart comes.
function CoreUi.words(short: boolean?): string
	if now.filled >= 1 then
		local left = (now.comesAt or 0) - workspace:GetServerTimeNow()
		return if left > 0 then "Full! The Star Heart comes in " .. Format.time(left) else "Full! The Star Heart is coming"
	end
	return if short then "Full, it calls the Star Heart" else "When it is full, the Star Heart comes to the Star Arena"
end

local function plan(profile, mineralId: string?): (CoreRules.Plan?, string?)
	-- the player is 0 here; 1 stands for the others, who have just given if the server says there is a limit
	local core: any = { filled = now.filled, shared = { [0] = now.mine }, gaveAt = if now.limited then { 0 } else {}, day = 0, today = {} }
	return CoreRules.plan(core, profile, 0, now.players, 0, mineralId)
end

---------------------------------------------------------------- giving
local draw: () -> ()

local function give(mineralId: string?)
	if sending then
		return
	end
	sending = true
	draw()
	task.spawn(function()
		local ok, given, why = pcall(Remotes.ask, "CoreGive", mineralId)
		sending = false
		if ok and type(given) == "table" then
			Sounds.play("coins_sell")
			Ui.notify(`{Format.short(given.count)} minerals for the Core: +{Format.short(given.coins)} Coins`, "good")
		else
			Ui.notify(if ok then REASONS[why] or OTHER else OTHER, "bad")
		end
		draw()
	end)
end

---------------------------------------------------------------- the window
-- How full it is, over the whole width.
local function drawTop(root: Frame, x: number, y: number, w: number, h: number, phone: boolean)
	local face = UiKit.plate(root, "night", {
		name = "Top", size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(x, y), corner = if phone then 11 else 16, stroke = if phone then 3 else 4,
		lip = if phone then 4 else 7, gloss = false,
	}).face
	local pad, high = if phone then 8 else 14, if phone then 18 else 38
	UiKit.bar(face, if now.filled >= 1 then "magenta" else "sky", {
		name = "Filled", size = UDim2.fromOffset(w - 2 * pad, high), position = UDim2.fromOffset(pad, if phone then 4 else 10), textSize = if phone then 16 else 28,
		corner = 9, stroke = 3,
	}).set(now.filled, CoreRules.percent(now.filled))
	local size = if phone then 16 else 22
	line = UiKit.text(face, CoreUi.words(), {
		name = "Line", size = size, font = "body", light = "text", fit = true, box = UDim2.fromOffset(w - 2 * pad, math.ceil(size * (if phone then 1.2 else 1.4))),
		position = UDim2.fromOffset(pad, if phone then 23 else 52),
	})
end

-- One mineral: its picture, its name, how many, and what the Core gives for them.
local function drawRow(list: ScrollingFrame, profile, id: string, order: number, w: number, h: number, phone: boolean)
	local mineral = Catalog.minerals[id]
	local plate = UiKit.plate(list, (COLORS :: any)[mineral.tier], {
		name = "Row_" .. id, size = UDim2.fromOffset(w, h), corner = 11, stroke = 3, lip = if phone then 3 else 5, gloss = false,
	})
	plate.frame.LayoutOrder = order
	local inner, wide = h - (if phone then 3 else 5), if phone then 130 else 170
	local side = inner - (if phone then 14 else 12)
	UiKit.icon(plate.face, (Assets.items :: any)[id], { size = UDim2.fromOffset(side, side), position = UDim2.new(0, 6, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true })
	local x, room = side + 12, w - side - 12 - wide - 14
	local size = if phone then 16 else 22
	UiKit.text(plate.face, mineral.name, { name = "Name", size = size, fit = true, align = LEFT, box = UDim2.fromOffset(room, math.ceil(size * 1.3)), position = UDim2.fromOffset(x, if phone then 4 else 5) })
	UiKit.text(plate.face, "x" .. Format.short(CoreRules.spare(profile, id)), {
		name = "Count", size = size, light = "number", align = LEFT, box = UDim2.fromOffset(room, math.ceil(size * 1.3)), position = UDim2.fromOffset(x, inner - math.ceil(size * 1.3) - 3),
	})
	local would = plan(profile, id)
	local high = if phone then 48 else 50
	local button = UiKit.button(plate.face, {
		name = "Give", text = "Give", color = "green", size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(w - wide - 5, (inner - high) / 2),
		textSize = if phone then 18 else 24, corner = 11, price = if would then { art = "coins", text = Format.short(would.coins) } else nil,
		onClick = function()
			give(id)
		end,
	})
	UiKit.setButton(button, if sending then { busy = true } else { enabled = would ~= nil })
end

local function drawBest(root: Frame, x: number, y: number, w: number, h: number, phone: boolean)
	local face = UiKit.plate(root, "purple", {
		name = "Best", size = UDim2.fromOffset(w, h), position = UDim2.fromOffset(x, y), corner = 11, stroke = 3, lip = if phone then 3 else 6, gloss = false,
	}).face
	local size, step = if phone then 16 else 22, if phone then 18 else 34
	local top = if phone then 1 else 8
	UiKit.text(face, "Best helpers today", { name = "Title", size = size, fit = true, box = UDim2.fromOffset(w - 16, step), position = UDim2.fromOffset(8, top) })
	for i = 1, CoreRules.BEST do
		local helper, rowY = now.best[i], top + i * step
		local value = if helper then Format.short(helper.power) else ""
		local valueW = math.ceil(Ui.textBounds(value, "display", size).X) + 6
		UiKit.text(face, `{i}. {if helper then helper.name else "-"}`, {
			name = "Helper", size = size, font = "body", light = "text", fit = true, align = LEFT, box = UDim2.fromOffset(w - 20 - valueW, step), position = UDim2.fromOffset(10, rowY),
		})
		if helper then
			UiKit.text(face, value, { name = "Power", size = size, light = "number", align = RIGHT, box = UDim2.fromOffset(valueW, step), position = UDim2.fromOffset(w - 10 - valueW, rowY) })
		end
	end
end

-- What there is to know beside the button.
local function hint(profile, why: string?): string
	if why == "full" then
		return "You can fill it again after the Star Heart has come."
	elseif why == "half" then
		return "Others can help too: you gave your half."
	end
	for id, count in profile.minerals do
		local mineral = Catalog.minerals[id]
		if mineral and (CoreRules.TIERS :: any)[mineral.tier] and CoreRules.spare(profile, id) < count then
			return "You get half of their Coins. Locked minerals stay yours."
		end
	end
	return "You get half of the Coins that the Merchant pays."
end

-- All that the window says, but the time.
local function saying(profile): string
	local parts = { now.filled, now.players, now.mine, tostring(now.limited), tostring(sending), Ui.view().kind }
	for _, id in CoreRules.givable(profile) do
		local would = plan(profile, id)
		table.insert(parts, id .. CoreRules.spare(profile, id) .. "/" .. (if would then would.coins else 0))
	end
	for _, helper in now.best do
		table.insert(parts, helper.name .. helper.power)
	end
	return table.concat(parts, "|")
end

function draw()
	local profile, root = State.get(), body
	if not profile or not root then
		return
	end
	local key = saying(profile)
	if key == drawn then
		return
	end
	drawn = key
	local old = root:FindFirstChild("List") :: ScrollingFrame?
	local scrolled = if old then old.CanvasPosition else Vector2.zero
	UiKit.clear(root)
	local phone = Ui.view().kind == "phone"
	local room = Ui.sizeOf(root)
	local W, H = room.X, room.Y
	local pad, gap = if phone then 8 else 20, if phone then 6 else 14
	local topH = if phone then 47 else 92
	drawTop(root, pad, if phone then 6 else 14, W - 2 * pad, topH, phone)
	local y = topH + (if phone then 6 else 14) + gap
	local h = H - y - (if phone then 6 else 16)

	-- on the right: the helpers, a word about it, "Give all"
	local rightW = math.floor((W - 2 * pad - gap) * (if phone then 0.42 else 0.4))
	local rightX = W - pad - rightW
	local buttonH = if phone then 48 else 74
	local would, why = plan(profile)
	drawBest(root, rightX, y, rightW, if phone then 77 else 158, phone)
	local hintY = y + (if phone then 80 else 168)
	UiKit.text(root, hint(profile, why), {
		name = "Hint", size = if phone then 16 else 20, ink = "text", wrap = true, fit = true, box = UDim2.fromOffset(rightW, y + h - buttonH - (if phone then 4 else 6) - hintY), position = UDim2.fromOffset(rightX, hintY),
	})
	local all = UiKit.button(root, {
		name = "GiveAll", text = "Give all", color = "green", size = UDim2.fromOffset(rightW, buttonH), position = UDim2.fromOffset(rightX, y + h - buttonH), textSize = if phone then 20 else 34,
		price = if would then { art = "coins", text = Format.short(would.coins) } else nil,
		onClick = function()
			give(nil)
		end,
	})
	UiKit.setButton(all, if sending then { busy = true } else { enabled = would ~= nil })

	-- on the left: what it takes
	local listW = rightX - gap - pad
	local ids = CoreRules.givable(profile)
	if #ids == 0 then
		UiKit.text(root, "Mine common and uncommon minerals and bring them here!", {
			name = "Empty", size = if phone then 18 else 26, ink = "muted", wrap = true, fit = true, box = UDim2.fromOffset(listW - 20, h), position = UDim2.fromOffset(pad + 10, y),
		})
		return
	end
	local list = UiKit.list(root, { gap = if phone then 7 else 10, pad = 4, size = UDim2.fromOffset(listW, h), position = UDim2.fromOffset(pad, y) })
	for i, id in ids do
		drawRow(list, profile, id, i, listW - 8 - (if phone then 10 else 14), if phone then 56 else 68, phone)
	end
	list.CanvasPosition = scrolled
end

---------------------------------------------------------------- start
local function standing(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root then (root :: BasePart).Position else nil
end

local function onState(data: any)
	if type(data) ~= "table" or type(data.filled) ~= "number" then
		return
	end
	now = data
	for _, f in listeners do
		f(now)
	end
	draw()
end

function CoreUi.start()
	window = Ui.window(WINDOW, { title = "The Core", art = "crystal", w = 900, h = 560, phone = { w = 784, h = 296 } })
	Ui.addPage(WINDOW, {
		id = "core", title = "The Core", art = "crystal", order = 1,
		show = function(root)
			body, drawn = root, ""
			draw()
		end,
		hide = function()
			body, line = nil, nil
		end,
	})
	State.onChange(draw)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if player ~= Players.LocalPlayer then
			return
		end
		local thing: Instance? = prompt.Parent
		while thing and thing ~= workspace do
			if CollectionService:HasTag(thing, TAG) then
				if State.get() then
					openedAt = standing()
					window.open()
				end
				return
			end
			thing = thing.Parent
		end
	end)
	local heard = false
	Remotes.event("CoreState").OnClientEvent:Connect(function(data)
		heard = true
		onState(data)
	end)
	task.spawn(function()
		local ok, first = pcall(Remotes.ask, "GetCoreState")
		if ok and not heard then -- what arrived meanwhile is newer than this answer
			onState(first)
		end
	end)
	while true do
		task.wait(0.5)
		if body then
			local position = standing()
			if openedAt and position and (position - openedAt).Magnitude > CLOSE_DISTANCE then
				window.close()
			elseif line and line.Text ~= CoreUi.words() then
				line.Text = CoreUi.words()
			end
		end
	end
end

return CoreUi

-- The window "Wing Lab" with the pages Evolve, Combine and Craft, and the chests of the planets.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Inventory = require(script.Parent.Inventory)
local WingPicture = require(script.Parent.WingPicture)
local LimitNote = require(script.Parent.LimitNote)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local MutationNote = require(Shared:WaitForChild("MutationNote"))
local Rules = require(Shared:WaitForChild("Rules"))
local Assets = require(Shared:WaitForChild("Assets"))
local MapView = require(Shared:WaitForChild("MapView"))

local CLOSE_DISTANCE = 30
local COSTS_HIGH = 100 -- least height of the row of costs, not on a phone: tile 68 and its name
local PROFILE_LIMIT = 1 -- seconds the buttons wait for the profile after a success; it comes within 0.1 s

local LabUi = {}

local WINDOW = "Lab"

local window: any = nil
-- the page on screen: its parts, and keys of what they show, so that a change of Coins draws no wing again
local page: any = nil
local openedAt = nil
local busy = false
local awaited: {}? = nil -- the server said yes; the profile that shows it is still on its way

local evolveId = nil -- selected wing id
local groupKey = nil -- "wingType|stars"
local picked = {} -- ordered wing ids chosen for combining
local keepId = nil -- nil means "rarest mutation"
local armed: { what: string, at: number }? = nil -- tapped once: the next tap joins these wings

-- Evolution effects, by evolved wing id (from the design spec).
local EFFECTS = {
	advanced_mechanical = "Blue energy trail",
	prismatic = "Rainbow particles",
	solar = "Burning trail",
	hellfire = "Burning trail with embers",
	galaxy = "Floating stars",
	absolute_zero = "Icy blue trail",
	pandemic = "Acid trail",
	supernova = "Comet trail",
}

local REASONS = {
	not_owned = "You do not own that wing.",
	displayed = "Take that wing off display first.",
	no_evolution = "That wing cannot evolve.",
	missing_materials = "You are missing materials.",
	not_enough = "You do not have enough Coins.",
	need_three = "Pick exactly three wings.",
	mismatch = "The wings must be the same type and star level.",
	max_stars = "Those wings are already at the maximum stars.",
	bad_keep = "Choose which wing keeps its mutation.",
	not_enough_fragments = "You need more fragments.",
	inventory_full = "Your wing storage is full.",
	unknown = "That does not exist.",
	too_far = "You are too far away.",
	bad_request = "That request was not valid.",
	no_profile = "Your data is still loading. Try again in a moment.",
	locked = "Unlock that planet first.",
	opened = "You have already emptied this chest.",
	error = "Something went wrong. Try again.",
}

local function reasonText(reason)
	return REASONS[reason] or "That did not work."
end

local function starText(stars)
	return string.rep("\u{2605}", stars or 0)
end

local function mutationRank(id)
	for i, m in Catalog.mutationOrder do
		if m == id then
			return i
		end
	end
	return 1
end

local function describe(wing)
	local text = Catalog.wings[wing.wingType].name
	if (wing.stars or 0) > 0 then
		text ..= " " .. starText(wing.stars)
	end
	if wing.mutation ~= "normal" then
		text ..= " (" .. Catalog.mutations[wing.mutation].name .. ")"
	end
	return text
end

local function needText(missing, name)
	return "Need " .. Format.missing(missing) .. " " .. name
end

-- Actions ------------------------------------------------------------------------

-- The profile comes up to 0.1 s after the server's answer. Until then a page still shows the old fragments and
-- wings, and a second tap would craft once more, so the buttons go on waiting.
local function awaitProfile()
	local token = {}
	awaited = token
	task.delay(PROFILE_LIMIT, function()
		if awaited == token then
			awaited, busy = nil, false
			LabUi.render()
		end
	end)
end

local function onProfile()
	if awaited then
		awaited, busy = nil, false
	end
	LabUi.render()
end

-- invoke() -> wing | nil, reason; onDone(wing) builds the success message.
local function perform(invoke, onDone)
	if busy then
		return
	end
	busy = true
	LabUi.render()
	task.spawn(function()
		local ok, wing, reason = pcall(invoke)
		if ok and wing then
			awaitProfile()
		else
			busy = false
		end
		if not ok then
			Ui.notify(reasonText("error"), "bad")
		elseif wing then
			local def = Catalog.wings[wing.wingType]
			local rare = def ~= nil and def.rarity ~= "common" and def.rarity ~= "rare"
			Sounds.play(if rare then "reward_rare" else "purchase_success")
			Ui.notify(onDone(wing), "good")
		else
			Ui.notify(reasonText(reason), "bad")
		end
		LabUi.render()
	end)
end

-- Pages ---------------------------------------------------------------------------

-- The white plate that carries what is worked on. Answers its face and the size of that.
local function bench(parent: Frame, w: number, h: number, phone: boolean): (Frame, number, number)
	local lip = if phone then 5 else 9
	local plate = UiKit.plate(parent, "white", { name = "Bench", corner = if phone then 13 else 18, stroke = if phone then 4 else 5, lip = lip, gloss = false })
	return plate.face, w, h - lip
end

-- A small gold plate with an arrow to the right. y: its middle.
local function arrow(parent: Instance, side: number, x: number, y: number)
	local plate = UiKit.plate(parent, "gold", {
		name = "Arrow", size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(x, y), anchor = Vector2.new(0, 0.5), corner = side // 3, stroke = 3, lip = 4, gloss = false,
	})
	UiKit.icon(plate.face, "arrow", { size = UDim2.fromScale(0.72, 0.72), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), turn = 90, shadow = true })
end

-- What the main button of a page can do now. share: how much of what is missing is there.
local function setAction(button: TextButton, text: string, need: string?, share: number?)
	if busy then
		UiKit.setButton(button, { busy = true })
	elseif need then
		UiKit.setButton(button, { busy = false, enabled = false, need = need, progress = share or false })
	else
		UiKit.setButton(button, { enabled = true, text = text })
	end
end

-- Cost lines for an evolution: { name, icon, have, need, ok } each, plus the first missing thing and how much of it is there.
local function costLines(profile, evo)
	local lines = {}
	local firstMissing, share = nil, nil
	local function add(name, icon, have, need)
		local ok = have >= need
		table.insert(lines, { name = name, icon = icon, have = have, need = need, ok = ok })
		if not ok and not firstMissing then
			firstMissing, share = needText(need - have, name), have / need
		end
	end
	for _, kind in { "materials", "minerals" } do
		local ids = {}
		for id in evo[kind] do
			table.insert(ids, id)
		end
		table.sort(ids)
		for _, id in ids do
			add((Catalog :: any)[kind][id].name, Assets.items[id], profile[kind][id] or 0, evo[kind][id])
		end
	end
	if evo.coins > 0 then
		add("Coins", "coins", profile.coins, evo.coins)
	end
	return lines, firstMissing, share
end

-- Before, arrow, after, what changes, and the button, for this wing. The costs come into page.costs.
local function drawEvolve(wing, evo)
	local phone = page.phone
	UiKit.clear(page.side)
	local face, w, h = bench(page.side, page.sideW, page.sideH, phone)
	local across = phone or w >= 620 -- the changes side by side; else one below the other
	local narrow = phone and w < 440 -- the Coins have a line of their own there
	local big = if phone then 106 elseif across then 200 else 170
	local k = math.min(1, w / (if phone then 520 elseif across then 668 else 417))
	if not phone then -- in a low window the pictures give way: the costs must stay readable
		k = math.min(k, (h - (if across then 34 else 78) - 14 - 12 - 12 - COSTS_HIGH - 8 - 68 - 14) / big)
	end
	local before, after = math.floor((if phone then 88 elseif across then 150 else 130) * k), math.floor(big * k)
	local mark, gap = math.floor((if phone then 32 elseif across then 56 else 45) * k), if phone then 6 else 16
	local left, top = if phone then 10 elseif across then 20 else math.floor((w - before - after - mark - 2 * gap) / 2), if phone then 8 else 14
	local middle = top + after / 2
	local target = { wingType = evo.to, mutation = wing.mutation, stars = wing.stars }
	local def = Catalog.wings[evo.to]
	local limit = LimitNote.of(target)
	local tight = narrow and limit ~= nil -- one line more: the others stand closer together
	Inventory.wingTile(face, wing, before, { position = UDim2.fromOffset(left, middle - before / 2), plain = before < 80 }).Name = "Before"
	arrow(face, mark, left + before + gap, middle)
	local x = left + before + 2 * gap + mark
	Inventory.wingTile(face, target, after, { position = UDim2.fromOffset(x, top), plain = narrow }).Name = "After"
	x += after + (if phone then 12 else 18)
	local effect = if limit then limit .. "." else "Effect: " .. (EFFECTS[evo.to] or "none") .. "."
	local kept = "Mutation and stars stay."

	local old, new = Rules.wingStats(wing), Rules.wingStats(target)
	local changes = {
		{ "speed", "Speed", Format.short(old.speed), Format.short(new.speed) },
		{ "power", "Power", Format.short(old.power), Format.short(new.power) },
		{ "coin_mult", "Coins", Format.multiplier(old.coinMult), Format.multiplier(new.coinMult) },
	}
	local line = if tight then 19 elseif phone then 21 elseif across then 34 else 26
	local y = top + (if phone then math.max(after, 98) + (if tight then 1 else 5) else after + 12)
	local edge = if phone then 10 else 20
	local room = w - 2 * edge
	-- the Coins have the longest numbers: the widest place, and their picture says what they are
	local places = if narrow
		then { { 0, 0, 0.5 }, { 0.5, 0, 0.5 }, { 0, 1, 0.52 } }
		elseif phone then { { 0, 0, 0.31 }, { 0.31, 0, 0.31 }, { 0.62, 0, 0.38 } }
		elseif across then { { 0, 0, 0.32 }, { 0.32, 0, 0.32 }, { 0.64, 0, 0.36 } }
		else { { 0, 0, 0.52 }, { 0, 1, 0.52 }, { 0, 2, 0.52 } }
	for i, change in changes do
		local x, down, share = edge + places[i][1] * room, y + places[i][2] * line, places[i][3]
		UiKit.icon(face, change[1], { size = UDim2.fromOffset(line - 2, line - 2), position = UDim2.fromOffset(x, down) })
		UiKit.text(face, (if phone or i == 3 then "" else change[2] .. " ") .. change[3] .. " \u{2192} " .. change[4], {
			name = "Change", size = if phone then 16 else 24, fit = true, ink = "good", align = Enum.TextXAlignment.Left,
			box = UDim2.fromOffset(share * room - line - 6, line), position = UDim2.fromOffset(x + line + 2, down),
		})
	end
	if narrow then -- only the name, beside the Coins: the effect has no room
		UiKit.text(face, (string.gsub(def.name, " Wings$", "")), {
			name = "Name", size = 18, fit = true, ink = def.rarity, align = Enum.TextXAlignment.Right,
			box = UDim2.fromOffset(0.48 * room, line), position = UDim2.fromOffset(edge + 0.52 * room, y + line),
		})
	end
	y += if narrow then 2 * line elseif across then line else 3 * line

	local high = if phone then 50 else 68
	local under = h - high - (if phone then 6 else 14) -- the button's place
	if phone then -- that the mutation and the stars stay can be seen
		if not narrow then
			UiKit.text(face, def.name .. ". " .. effect, {
				size = 16, fit = true, wrap = true, ink = "muted", align = Enum.TextXAlignment.Left, box = UDim2.fromOffset(w - 20, under - y - 5), position = UDim2.fromOffset(10, y),
			})
		end
		if tight then
			UiKit.text(face, limit, { name = "LimitText", size = 16, fit = true, wrap = true, ink = "price", box = UDim2.fromOffset(w - 20, under - y - 2), position = UDim2.fromOffset(10, y) })
		end
		page.costs = Inventory.box(face, "Costs", { x = x, y = 6, w = w - x - 4, h = math.max(after, 98) })
	else
		-- beside the picture, or beside the changes
		local at: Inventory.Box = if across
			then { x = x, y = top, w = w - x - 10, h = after }
			else { x = w * 0.52 + 6, y = y - 3 * line - 4, w = w * 0.48 - 16, h = 3 * line + 14 }
		UiKit.text(face, def.name, {
			name = "Name", size = if across then 26 else 22, fit = true, wrap = true, ink = def.rarity, align = Enum.TextXAlignment.Left,
			box = UDim2.fromOffset(at.w, at.h * 0.48), position = UDim2.fromOffset(at.x, at.y),
		})
		UiKit.text(face, effect .. (if across then "\n" .. kept else ""), {
			size = 18, wrap = true, ink = "muted", align = Enum.TextXAlignment.Left,
			box = UDim2.fromOffset(at.w, at.h * 0.52), position = UDim2.fromOffset(at.x, at.y + at.h * 0.48),
		})
		page.costs = Inventory.box(face, "Costs", { x = edge, y = y + 12, w = w - 2 * edge, h = under - y - 20 })
	end
	page.costKey = nil
	local size = math.min(420, w - 20)
	page.action = UiKit.button(face, {
		name = "Evolve", text = "Evolve", color = "green", size = UDim2.fromOffset(if phone then w - 20 else size, high), textSize = if phone then 26 else 40,
		position = UDim2.fromOffset(if phone then 10 else (w - size) / 2, under),
		onClick = function()
			local id = evolveId
			perform(function()
				return Remotes.ask("Evolve", id)
			end, function(result)
				return "Evolved into " .. describe(result)
			end)
		end,
	})
end

-- The costs as tiles: green with a tick when there is enough, else red.
local function drawCosts(lines)
	local phone, holder = page.phone, page.costs
	holder:ClearAllChildren()
	local w, h = holder.Size.X.Offset, holder.Size.Y.Offset
	local step = math.min(if phone then 112 else 210, w // #lines)
	local words = if phone then 40 else 24
	local x = if phone then 0 else (w - step * #lines) / 2
	local steps = table.create(#lines, step)
	for i, line in if phone then lines else {} do -- "Mutated Energy Stone" takes some room from the others on the narrow phone
		while steps[i] < step * 1.25 and Ui.textBounds(line.name, "display", 16, steps[i]).Y > words do
			for k in lines do
				steps[k] += if k == i then 2 else -2 / (#lines - 1)
			end
		end
	end
	local size = math.min(if phone then 64 else 100, math.min(table.unpack(steps)) - 8, h - words - 8)
	for i, line in lines do
		local step = steps[i]
		-- of Coins only the price: both numbers would not fit
		local amount = if line.name == "Coins" then Format.short(line.need) else Format.short(line.have) .. "/" .. Format.short(line.need)
		if line.ok and line.name ~= "Coins" and (if phone then Ui.textBounds(amount, "body", 16).X > size else Ui.textBounds(amount, "display", 18).X > size - 8) then
			amount = Format.short(line.need) .. "/" .. Format.short(line.need) -- no more than is needed: the tick says it too
		end
		local tile = UiKit.tile(holder, {
			size = size, color = if line.ok then "green" else "red", art = line.icon, tick = line.ok,
			amount = if phone then nil else amount,
			position = UDim2.fromOffset(x + (step - size) / 2, 8),
		})
		tile.Name = "Cost"
		if phone then -- in the narrow font, over the whole width
			UiKit.text(tile, amount, { name = "Words", size = 16, font = "body", light = "text", z = 5, box = UDim2.new(1, 0, 0, 20), position = UDim2.new(0, 0, 1, -25) })
		end
		UiKit.text(holder, line.name, {
			name = "CostName", size = if phone then 16 else 20, fit = true, wrap = phone, ink = if line.ok then "good" else "bad",
			box = UDim2.fromOffset(step, words), position = UDim2.fromOffset(x, 8 + size),
		})
		x += step
	end
end

-- The parts of the page: tiles in two columns, and room for the bench beside them.
local function openEvolve(body: Frame)
	local w, h, phone = Inventory.room(body)
	local edge = if phone then 4 else 10
	local wide = if phone then math.min(238, w * 3 // 8) else math.min(360, w * 36 // 100)
	page.list = Inventory.box(body, "ListArea", { x = 0, y = 0, w = w, h = h })
	page.grid, page.tile = Inventory.grid(page.list, { x = if phone then 0 else 8, y = 2, w = wide, h = h - 4 }, phone, 2)
	page.sideW, page.sideH = w - wide - (if phone then 10 else 28), h - 2 * edge
	page.side = Inventory.box(page.list, "Side", { x = w - page.sideW - 8, y = edge, w = page.sideW, h = page.sideH })
end

-- "Fire, Void and Crystal Wings", weakest first.
local function canEvolve(): string
	local ids, names = {}, {}
	for id in Catalog.evolutions do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return Catalog.wings[a].coinMult < Catalog.wings[b].coinMult
	end)
	for i, id in ids do
		names[i] = string.gsub(Catalog.wings[id].name, " Wings$", "")
	end
	local last = table.remove(names)
	return `{table.concat(names, ", ")} and {last} Wings`
end

local function renderEvolve(profile)
	local candidates = {}
	for _, wing in profile.wings do
		if Catalog.evolutions[wing.wingType] then
			table.insert(candidates, wing)
		end
	end
	if evolveId then
		local selected = Rules.findWing(profile, evolveId)
		-- gone, or evolved as far as it goes. No other wing takes its place by itself: the player may be about to press.
		if not selected or not Catalog.evolutions[selected.wingType] then
			evolveId = nil
		end
	end
	page.list.Visible = #candidates > 0
	if #candidates == 0 and not page.nothing then
		local w, h = Inventory.room(page.body)
		page.nothing = Inventory.nothing(page.body, "evolve", "None of your wings can evolve. " .. canEvolve() .. " can.", { x = 0, y = 0, w = w, h = h })
	elseif #candidates > 0 and page.nothing then
		page.nothing:Destroy()
		page.nothing = nil
	end

	local items = {}
	for _, wing in Inventory.sorted(candidates) do
		local id = wing.id
		table.insert(items, Inventory.wingItem(wing, page.tile, function()
			return { selected = id == evolveId, art = if Rules.isDisplayed(profile, id) then "plot" else nil }
		end, function()
			evolveId = id
			LabUi.render()
		end))
	end
	page.grid.set(items)

	local wing = if evolveId then Rules.findWing(profile, evolveId) else nil
	local evo = if wing then Catalog.evolutions[wing.wingType] else nil
	local limit = if evo then LimitNote.of({ wingType = evo.to, mutation = wing.mutation, stars = wing.stars }) else nil
	local key = if wing then table.concat({ wing.id, wing.wingType, wing.mutation, wing.stars or 0, limit or "" }, "|") else "none"
	if key ~= page.key then
		page.key = key
		if wing then
			drawEvolve(wing, evo)
		else
			UiKit.clear(page.side)
			UiKit.text(bench(page.side, page.sideW, page.sideH, page.phone), "Choose a wing to evolve", { size = if page.phone then 22 else 30, ink = "muted" })
		end
	end
	if not wing then
		return
	end
	local lines, missing, share = costLines(profile, evo)
	local parts = {}
	for _, line in lines do
		table.insert(parts, if line.name == "Coins" then tostring(line.ok) else Format.short(line.have))
	end
	local costKey = table.concat(parts, "|")
	if costKey ~= page.costKey then
		page.costKey = costKey
		drawCosts(lines)
	end
	if Rules.isDisplayed(profile, wing.id) then
		setAction(page.action, "Evolve", "On display")
	else
		setAction(page.action, "Evolve", missing, share)
	end
end

-- Combine ------------------------------------------------------------------------

-- Groups of undisplayed wings with the same type and stars (>= 3, below max stars).
local function combineGroups(profile)
	local groups = {}
	for _, wing in profile.wings do
		if (wing.stars or 0) < Catalog.constants.maxStars and not Rules.isDisplayed(profile, wing.id) then
			local key = wing.wingType .. "|" .. (wing.stars or 0)
			local group = groups[key]
			if not group then
				group = { key = key, wingType = wing.wingType, stars = wing.stars or 0, wings = {} }
				groups[key] = group
			end
			table.insert(group.wings, wing)
		end
	end
	local result = {}
	for _, group in groups do
		if #group.wings >= 3 then
			table.sort(group.wings, function(a, b)
				return a.id < b.id
			end)
			table.insert(result, group)
		end
	end
	table.sort(result, function(a, b)
		if a.wingType ~= b.wingType then
			return a.wingType < b.wingType
		end
		return a.stars < b.stars
	end)
	return result
end

local function isPicked(id)
	return table.find(picked, id) ~= nil
end

-- The wing that keeps its mutation: the chosen one, else the rarest mutation.
local function effectiveKeep(profile)
	if keepId and isPicked(keepId) then
		return keepId
	end
	local best, bestRank = nil, 0
	for _, id in picked do
		local wing = Rules.findWing(profile, id)
		if wing and mutationRank(wing.mutation) > bestRank then
			best, bestRank = id, mutationRank(wing.mutation)
		end
	end
	return best
end

local function leaveGroup()
	groupKey, keepId, armed = nil, nil, nil
	picked = {}
end

-- What the player should know before joining own wings with some from a trade: the new one is no longer his own
-- (Rules.combine). nil when there is nothing to lose.
local function mixed(profile): string?
	local traded = 0
	for _, id in picked do
		local wing = Rules.findWing(profile, id)
		traded += if wing and wing.traded then 1 else 0
	end
	if #picked < 3 or traded == 0 or traded == 3 then
		return nil
	end
	return (if traded == 1 then "One is" else "Two are") .. " from a trade: the new wing counts as traded."
end

-- With own wings and some from a trade the first tap only asks.
local function mayJoin(profile): boolean
	if not mixed(profile) then
		return true
	end
	local what = table.concat(picked, "|")
	local step = MapView.confirmTap(if armed and armed.what == what then armed.at else nil, os.clock())
	if step == "arm" then
		local mine = { what = what, at = os.clock() }
		armed = mine
		LabUi.render()
		task.delay(MapView.CONFIRM_SECONDS, function()
			if armed == mine then
				armed = nil
				LabUi.render()
			end
		end)
	end
	return step == "spend"
end

-- First step: one tile for each kind of which there are three.
local function openGroups(body: Frame)
	local w, h, phone = Inventory.room(body)
	local head = if phone then 30 else 48
	page.hint = UiKit.text(body, "Three wings of one kind become one with one more star.", {
		size = if phone then 18 else 24, fit = true, ink = "text", box = UDim2.fromOffset(w - 24, head), position = UDim2.fromOffset(12, 2),
	})
	page.grid, page.tile = Inventory.grid(body, { x = 8, y = head, w = w - 16, h = h - head - 2 }, phone, if phone then w // 135 else nil)
end

local function renderGroups(groups)
	page.hint.Visible = #groups > 0
	if #groups == 0 and not page.nothing then
		local w, h = Inventory.room(page.body)
		page.nothing = Inventory.nothing(page.body, "combine", "You need three wings of the same type and star level to combine.", { x = 0, y = 0, w = w, h = h })
	elseif #groups > 0 and page.nothing then
		page.nothing:Destroy()
		page.nothing = nil
	end
	local items = {}
	for _, group in groups do
		local key, count = group.key, #group.wings
		table.insert(items, {
			id = key,
			key = tostring(count),
			draw = function(cell)
				UiKit.tag(Inventory.wingTile(cell, { wingType = group.wingType, stars = group.stars }, page.tile, {
					onClick = function()
						leaveGroup()
						groupKey = key
						LabUi.render()
					end,
				}), count .. " wings", "gold", { size = 18, height = 29, anchor = Vector2.new(0.5, 0), position = UDim2.new(0.5, 0, 0, -6) })
			end,
		})
	end
	page.grid.set(items)
end

-- Second step: three places, the result, the button; the wings of this kind below, on a phone beside it.
local function openPicks(body: Frame)
	local w, h, phone = Inventory.room(body)
	if phone then
		page.sideW, page.sideH = math.min(408, w * 56 // 100), h - 8
		page.side = Inventory.box(body, "Side", { x = w - page.sideW - 8, y = 4, w = page.sideW, h = page.sideH })
		page.grid, page.tile = Inventory.grid(body, { x = 2, y = 2, w = w - page.sideW - 14, h = h - 4 }, phone)
	else
		page.sideW, page.sideH = w - 20, 226
		page.side = Inventory.box(body, "Side", { x = 10, y = 10, w = page.sideW, h = page.sideH })
		page.grid, page.tile = Inventory.grid(body, { x = 8, y = 242, w = w - 16, h = h - 244 }, phone)
	end
end

-- Draws the bench anew: which wings are in the places, which one gives its mutation, what comes out.
local function drawPicks(profile, group, keep, limit: string?, warning: string?)
	local phone = page.phone
	UiKit.clear(page.side)
	local face, w, h = bench(page.side, page.sideW, page.sideH, phone)
	local k = math.min(1, w / (if phone then 408 else 1028))
	local size, result = math.floor((if phone then 76 else 130) * k), math.floor((if phone then 100 else 180) * k)
	local gap, mark = if phone then 10 else 18, math.floor((if phone then 26 else 48) * k)
	local back = if phone then 50 else 56
	local x = if phone then (w - 3 * size - result - mark - 4 * gap) / 2 else 14 + back + 14
	local middle = if phone then 12 + result / 2 else h / 2 - 2
	local slotY = middle - size / 2
	for i = 1, 3 do
		local id = picked[i]
		local wing = if id then Rules.findWing(profile, id) else nil
		local slot = Inventory.wingTile(face, wing or { wingType = group.wingType, stars = group.stars }, size, {
			dark = wing == nil, plain = size < 70, position = UDim2.fromOffset(x, slotY), selected = wing ~= nil and id == keep,
			onClick = if wing
				then function()
					keepId = id
					LabUi.render()
				end
				else nil,
		})
		slot.Name = "Slot" .. i
		x += size + gap
	end
	arrow(face, mark, x, middle)
	x += mark + gap
	local kept = if keep then Rules.findWing(profile, keep) else nil
	Inventory.wingTile(face, { wingType = group.wingType, mutation = if kept then kept.mutation else nil, stars = group.stars + 1 }, result, {
		position = UDim2.fromOffset(x, middle - result / 2),
	}).Name = "Result"
	x += result + gap

	local high = if phone then 50 else 68
	local buttonW = if phone then w - 20 - back - 8 else math.min(w - x - 14, 280)
	page.wordy = buttonW >= 200 -- room for lock and words in the button; else the hint tells how many are missing
	local hint = if warning then warning
		elseif #picked == 3
		then "The ringed wing gives its mutation. Tap to change."
		elseif page.wordy then "Choose three wings."
		else "Pick " .. (3 - #picked) .. " more " .. (if #picked == 2 then "wing." else "wings.")
	if limit and (phone or not warning) then -- no room for both beside the places; it stood there until the third pick
		hint ..= " " .. limit .. "."
	end
	local buttonX = if phone then 10 + back + 8 else w - 14 - buttonW
	local buttonY = h - high - (if phone then 6 else 16)
	if phone then
		UiKit.text(face, hint, { name = "Hint", size = 16, fit = true, wrap = true, ink = "text", box = UDim2.fromOffset(w - 16, buttonY - result - 20), position = UDim2.fromOffset(8, result + 16) })
	else
		UiKit.text(face, hint, { name = "Hint", size = 20, fit = true, wrap = true, ink = "text", box = UDim2.fromOffset(buttonW, buttonY - 16), position = UDim2.fromOffset(buttonX, 8) })
	end
	UiKit.button(face, {
		name = "ToGroups", text = "", art = "arrow", turn = -90, color = "blue", size = UDim2.fromOffset(back, back),
		position = if phone then UDim2.fromOffset(10, buttonY) else UDim2.fromOffset(14, slotY + (size - back) / 2),
		onClick = function()
			leaveGroup()
			LabUi.render()
		end,
	})
	page.action = UiKit.button(face, {
		name = "Combine", text = "Combine", color = "green", size = UDim2.fromOffset(buttonW, high), textSize = if phone then 26 else 38,
		position = UDim2.fromOffset(buttonX, buttonY),
		onClick = function()
			local now = State.get()
			if busy or (now and not mayJoin(now)) then
				return
			end
			armed = nil
			local ids, k = table.clone(picked), if now then effectiveKeep(now) else nil
			perform(function()
				return Remotes.ask("Combine", ids, k)
			end, function(done)
				leaveGroup()
				return "Combined into " .. describe(done)
			end)
		end,
	})
end

local function renderPicks(profile, group)
	-- drop picks that are gone
	for i = #picked, 1, -1 do
		local ok = false
		for _, wing in group.wings do
			ok = ok or wing.id == picked[i]
		end
		if not ok then
			table.remove(picked, i)
		end
	end
	local items, slotOf = {}, Inventory.slotsOf(profile)
	for _, wing in Inventory.sorted(group.wings) do
		local id = wing.id
		table.insert(items, Inventory.wingItem(wing, page.tile, function()
			return { selected = isPicked(id), tick = id == profile.equippedWing, key = slotOf[id] } -- the ones the player uses
		end, function()
			if busy then
				return
			end
			local at = table.find(picked, id)
			if at then
				table.remove(picked, at)
			elseif #picked < 3 then
				table.insert(picked, id)
			else
				Ui.notify("You can pick only three wings.", "info")
				return
			end
			LabUi.render()
		end))
	end
	page.grid.set(items)

	local keep = effectiveKeep(profile)
	local limit = LimitNote.of({ wingType = group.wingType, stars = group.stars + 1 })
	local warning = mixed(profile)
	local parts = { tostring(keep), limit or "", warning or "" }
	for _, id in picked do
		table.insert(parts, id .. Rules.findWing(profile, id).mutation)
	end
	local key = table.concat(parts, "|")
	if key ~= page.key then
		page.key = key
		drawPicks(profile, group, keep, limit, warning)
	end
	local missing = 3 - #picked
	if missing > 0 and not page.wordy and not busy then
		UiKit.setButton(page.action, { busy = false, enabled = false })
	else
		local sure = warning ~= nil and armed ~= nil and armed.what == table.concat(picked, "|")
		setAction(page.action, if sure then "Sure?" else "Combine", if missing > 0 then "Pick " .. missing .. " more" else nil, #picked / 3)
		UiKit.setButton(page.action, { color = if sure then "red" else "green" })
	end
end

local function renderCombine(profile)
	local groups = combineGroups(profile)
	local current = nil
	for _, group in groups do
		if group.key == groupKey then
			current = group
		end
	end
	if not current then
		leaveGroup()
	end
	local step = groupKey or "groups"
	if page.step ~= step then -- another step: an empty body
		UiKit.clear(page.body)
		page = { id = page.id, body = page.body, phone = page.phone, step = step };
		(if current then openPicks else openGroups)(page.body)
	end
	if current then
		renderPicks(profile, current)
	else
		renderGroups(groups)
	end
end

-- Craft --------------------------------------------------------------------------

-- One card for each planet: its ancient wing, the fragments as dots, and the button.
local function craftCard(id: string, w: number, h: number)
	local phone = page.phone
	local planet = Catalog.planets[id]
	local def = Catalog.wings[planet.ancientWing]
	local holder = Inventory.box(page.cards, "Card", { x = 0, y = 0, w = w, h = h })
	holder.LayoutOrder = planet.order
	local plate = UiKit.plate(holder, def.rarity, { corner = if phone then 13 else 18, stroke = if phone then 4 else 5, lip = if phone then 6 else 9, rays = true, gloss = false })
	local face, inner = plate.face, h - (if phone then 6 else 9)
	local side, head, high = if phone then 10 else 16, if phone then 30 else 52, if phone then 48 else 68
	local rightW = if phone then 160 else 206
	UiKit.text(face, def.name, { name = "Name", size = if phone then 20 else 32, fit = true, box = UDim2.fromOffset(w - 16, head - 4), position = UDim2.fromOffset(8, 3) })
	local bottom = inner - high - (if phone then 8 else 14)
	local groundW = w - 2 * side - rightW - 10
	local ground = Inventory.ground(face, def.rarity, { x = side, y = head, w = groundW, h = bottom - head - (if phone then 9 else 16) })
	WingPicture.wing(ground, { wingType = planet.ancientWing }).ZIndex = 2

	local x, need = w - side - rightW, Catalog.constants.fragmentsPerCraft
	UiKit.tag(face, planet.name, "night", { size = if phone then 16 else 18, position = UDim2.fromOffset(x + 2, head) }).Size = UDim2.fromOffset(rightW - 4, if phone then 27 else 36)
	local step = rightW / need
	local dot = math.floor(math.min(step - 8, 40))
	local picture, dots = if phone then 34 else 64, {}
	local rowY = head + (if phone then 36 else 52)
	UiKit.icon(face, Assets.items[planet.ancientWing], { size = UDim2.fromOffset(picture, picture), position = UDim2.fromOffset(x + 6, rowY), shadow = true })
	local count = UiKit.text(face, "", {
		name = "Count", size = if phone then 24 else 32, align = Enum.TextXAlignment.Left, fit = true,
		box = UDim2.fromOffset(rightW - picture - 20, picture), position = UDim2.fromOffset(x + picture + 16, rowY),
	})
	local dotsY = rowY + picture + (if phone then 6 else 18)
	for i = 1, need do
		dots[i] = UiKit.plate(face, "night", {
			name = "Dot", size = UDim2.fromOffset(dot, dot), position = UDim2.fromOffset(x + (i - 0.5) * step, dotsY), anchor = Vector2.new(0.5, 0),
			corner = math.ceil(dot / 2), stroke = 3, lip = 3, gloss = false,
		})
	end
	local button = UiKit.button(face, {
		name = "Craft", text = "Craft", color = "green", size = UDim2.fromOffset(w - 2 * side, high), position = UDim2.fromOffset(side, bottom), textSize = if phone then 24 else 38,
		onClick = function()
			perform(function()
				return Remotes.ask("Craft", id)
			end, function(result)
				return "Crafted " .. describe(result)
			end)
		end,
	})
	local note, strip = nil :: string?, nil :: Frame?
	return function(profile)
		local new = LimitNote.of({ wingType = planet.ancientWing })
		if new ~= note then
			note = new
			if strip then
				strip:Destroy()
			end
			strip = if new then LimitNote.over(ground, new, groundW) else nil
		end
		local have = profile.fragments[id] or 0
		count.Text = Format.short(have) .. "/" .. need
		for i, plateOf in dots do
			plateOf.setColor(if i <= have then "magenta" else "night")
		end
		if have < need then
			setAction(button, "Craft", "Need " .. need - have .. " more", have / need)
		else
			setAction(button, "Craft", if #profile.wings >= Rules.wingLimit(profile) then "No room for wings" else nil)
		end
	end
end

local function openCraft(body: Frame)
	local w, h, phone = Inventory.room(body)
	local note = if phone then 0 else 66 -- the chances: on a phone behind the "?"
	page.cards = UiKit.list(body, { across = true, gap = 12, pad = if phone then 7 else 10, size = UDim2.fromOffset(w, h - note) })
	local ids = {}
	for id in Catalog.planets do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return Catalog.planets[a].order < Catalog.planets[b].order
	end)
	local pad, bar = if phone then 7 else 10, if #ids > 2 then (if phone then 8 else 12) else 0
	local wide = math.max(math.min((w - 2 * pad - 12) // 2, 508), if phone then 330 else 370)
	local high = math.min(h - note - 2 * pad - bar, 420)
	page.updates = {}
	for _, id in ids do
		table.insert(page.updates, craftCard(id, wide, high))
	end
	if phone then
		page.sheet = Inventory.box(body, "Chances", { x = 8, y = 6, w = w - 16, h = h - 14 })
		page.sheet.ZIndex = 8
		page.sheet.Visible = false
		page.note = UiKit.text(UiKit.plate(page.sheet, "white", { corner = 13, lip = 5, gloss = false }).face, "", {
			name = "Note", size = 20, fit = true, wrap = true, ink = "text", box = UDim2.new(1, -32, 1, -16), position = UDim2.fromOffset(16, 8),
		})
		UiKit.button(window.head, {
			name = "Help", text = "?", color = "sky", size = UDim2.fromOffset(48, 48), position = UDim2.new(1, -52, 0, -3), textSize = 30, corner = 11,
			onClick = function()
				page.sheet.Visible = not page.sheet.Visible
				page.cards.Visible = not page.sheet.Visible
			end,
		})
	else
		page.note = UiKit.text(body, "", {
			name = "Note", size = 20, fit = true, wrap = true, ink = "text", box = UDim2.fromOffset(w - 40, note - 6), position = UDim2.fromOffset(20, h - note),
		})
	end
end

local function renderCraft(profile)
	-- nil means the server has not said yet, which it treats as restricted
	page.note.Text = MutationNote.text("crafted", Players.LocalPlayer:GetAttribute("PaidRandomRestricted") ~= false)
	for _, update in page.updates do
		update(profile)
	end
end

-- Window -------------------------------------------------------------------------

local PAGES = {
	{ id = "evolve", title = "Evolve", open = openEvolve, render = renderEvolve },
	{ id = "combine", title = "Combine", render = renderCombine }, -- opens the step it is at
	{ id = "craft", title = "Craft", open = openCraft, render = renderCraft },
}

function LabUi.render()
	local profile = State.get()
	if page and profile then
		for _, one in PAGES do
			if one.id == page.id then
				one.render(profile)
			end
		end
	end
end

local function characterPosition()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

-- Prompts ------------------------------------------------------------------------

local function taggedAncestor(prompt, tagName)
	local current = prompt.Parent
	while current and current ~= workspace do
		if CollectionService:HasTag(current, tagName) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local chestBusy = false

local function openChest(chest)
	if chestBusy then
		return
	end
	chestBusy = true
	task.spawn(function()
		local ok, result, reason, left = pcall(function()
			return Remotes.ask("OpenChest", chest)
		end)
		chestBusy = false
		if not ok then
			Ui.notify(reasonText("error"), "bad")
		elseif result then
			Sounds.play("reward_rare")
			Ui.notify("+" .. Format.short(result.coins) .. " Coins", "good")
		elseif reason == "opened" then
			Ui.notify(reasonText(reason), "info")
		elseif reason == "cooldown" and type(left) == "number" then
			Ui.notify("Chest refills in " .. Format.time(left), "info")
		else
			Ui.notify(reasonText(reason), "bad")
		end
	end)
end

local function onPrompt(prompt, triggerer)
	if triggerer ~= Players.LocalPlayer then
		return
	end
	if taggedAncestor(prompt, "Lab") then
		openedAt = characterPosition()
		window.open()
		return
	end
	local chest = taggedAncestor(prompt, "Chest")
	if chest then
		openChest(chest)
	end
end

function LabUi.start()
	for order, one in PAGES do
		Ui.addPage(WINDOW, {
			id = one.id, title = one.title, art = one.id, order = order, -- the ids are pictures too
			show = function(body)
				page = { id = one.id, body = body, phone = Ui.view().kind == "phone" }
				if one.open then
					one.open(body)
				end
				LabUi.render()
			end,
			hide = function()
				page = nil
				UiKit.clear(window.head)
			end,
		})
	end
	window = Ui.window(WINDOW, { title = "Wing Lab", art = "lab", tabs = true })
	State.onChange(onProfile)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(LabUi.render)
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

return LabUi

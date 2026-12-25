-- The counters (Coins, Aura points, backpack), the card of the planet one is near, what rises when Coins come in, an
-- aura that dropped, the pay for the time away, and the Map button.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HudButtons = require(script.Parent.HudButtons)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local State = require(script.Parent.State)
local Sounds = require(script.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Remotes = require(script.Parent.Remotes)

local MARGIN = 60 -- studs beyond a planet that still count as being there
local LEFT = Enum.TextXAlignment.Left
local DROP_ORDER = -10 -- among the toasts: above them
local DROP_SECONDS = 3
local MOST_DROPS = 3 -- cards at once; the others wait
local COUNTERS = {
	coins = { art = "coins", color = "gold" },
	aura = { art = "aura", color = "purple" },
	pack = { art = "backpack", color = "blue" },
}

local Hud = {}

local root: Frame = nil :: any
local counters: { [string]: any } = {} -- while they have a place: UiKit.counter
local planetCard: any = nil -- { energy, fragments }: their bars
local lastCoins: number? = nil
local nearPlanet: string? = nil

---------------------------------------------------------------- counters
local function whole(n: number): string
	return Format.short(math.floor(n))
end

local function isFull(profile): boolean
	return Rules.backpackCount(profile) >= Rules.backpackCapacity(profile)
end

-- "160/320", or only the "160" where not both fit.
local function packText(profile): string
	local count = Format.short(Rules.backpackCount(profile))
	local whole = count .. "/" .. Format.short(Rules.backpackCapacity(profile))
	local label = counters.pack.label
	if label then
		local room = Ui.sizeOf(label)
		local least = Ui.textSize(whole, "display", label.TextSize, room)
		if room.X > 0 and Ui.textBounds(whole, "display", least).X > room.X then
			return count
		end
	end
	return whole
end

local function refresh()
	local profile = State.get()
	if not profile then
		return
	end
	if counters.coins then
		counters.coins.set(Format.short(profile.coins), profile.coins)
	end
	if counters.aura then
		local points = profile.auraPoints or 0
		counters.aura.set(Format.short(points), points)
	end
	if counters.pack then
		local full = isFull(profile)
		counters.pack.setColor(if full then "red" else "blue")
		counters.pack.set(if full then "Full" else packText(profile))
	end
	local planet = nearPlanet and Catalog.planets[nearPlanet]
	if planetCard and planet then
		local energy, need = profile.energy[nearPlanet] or 0, Catalog.constants.energyToSummon
		local fragments, all = profile.fragments[nearPlanet] or 0, Catalog.constants.fragmentsPerCraft
		-- with their words: the pictures alone say too little. On a phone there is no room for both numbers, the bar shows how full it is
		local phone = Ui.view().kind == "phone"
		local function count(have: number, of: number): string
			return if phone then Format.short(have) else Format.short(have) .. "/" .. Format.short(of)
		end
		planetCard.energy.set(energy / need, "Energy " .. count(energy, need))
		planetCard.fragments.set(fragments / all, "Blueprint " .. count(fragments, all))
	end
end

-- Keeps a part in its box and draws it again whenever that has another size or what() answers something else (nil:
-- nothing to show). Answers a function that looks again.
local function part(id: string, draw: (Frame, number, number) -> (), gone: () -> (), what: (() -> string?)?): () -> ()
	local holder = Instance.new("Frame")
	holder.Name = id
	holder.BackgroundTransparency = 1
	holder.Parent = root
	Ui.place(holder, id)
	local drawn = ""
	local function look()
		local at = Ui.box(id)
		local about = if what then what() else ""
		local key = if at and about then `{about} {at.w} {at.h} {Ui.view().kind}` else ""
		if key == drawn then
			return
		end
		drawn = key
		gone()
		holder:ClearAllChildren()
		if at and about then
			draw(holder, at.w, at.h)
			refresh()
		end
	end
	Ui.onLayout(look)
	return look
end

-- A full backpack asks to be sold.
local function pulse(frame: Frame)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local time = 0
	UiKit.animate(frame, function(dt)
		local profile = State.get()
		time = if profile and isFull(profile) then time + dt else 0
		scale.Scale = 1 + 0.05 * math.sin(time * 5) ^ 2
	end, false, function()
		scale.Scale = 1
	end)
end

local function addCounter(id: string)
	local look = COUNTERS[id]
	part(id, function(holder, w, h)
		local counter = UiKit.counter(holder, {
			art = look.art, color = look.color, format = whole,
			textSize = if h >= 56 then 32 elseif h >= 50 then 28 elseif w >= 126 and h >= 38 and Ui.view().w >= 700 then 26 else 22,
		})
		if id == "coins" and h >= 56 then
			counter.button(function()
				HudButtons.press("store")
			end)
		end
		counters[id] = counter
		if id == "pack" then
			for _, gui in counter.frame:GetDescendants() do
				if gui:IsA("TextLabel") then
					counter.label = gui
				end
			end
			pulse(counter.frame)
		end
	end, function()
		counters[id] = nil
	end)
end

-- Energy for the guardian and fragments for its wing.
local function drawPlanet(holder: Frame, w: number, h: number)
	local planet = Catalog.planets[nearPlanet :: string]
	local fragment = Assets.items[planet.ancientWing] or "fragment"
	local function line(parent: Instance, art: string, color: string, y: number, x: number, wide: number, high: number, textSize: number)
		local bar = UiKit.bar(parent, color, {
			size = UDim2.fromOffset(wide, high), position = UDim2.fromOffset(x, y), textSize = textSize, stroke = if high < 30 then 3 else 4,
		})
		local side = high * 1.5
		UiKit.icon(parent, art, {
			size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(x - side / 2 + 2, y + high / 2), anchor = Vector2.new(0.5, 0.5), shadow = true, z = 6,
		})
		return bar
	end
	if h < 100 then -- a phone: only the bars
		planetCard = {
			energy = line(holder, "crystal", "sky", 2, w - 122, 120, 26, 20),
			fragments = line(holder, fragment, "magenta", 34, w - 122, 120, 26, 20),
		}
	else
		local face = UiKit.plate(holder, "blue", { corner = 16, rays = true }).face
		UiKit.text(face, planet.name, { name = "Name", size = 24, fit = true, box = UDim2.new(1, -16, 0, 34), position = UDim2.fromOffset(8, 2) })
		planetCard = {
			energy = line(face, "crystal", "sky", 42, 50, w - 62, 32, 24),
			fragments = line(face, fragment, "magenta", 84, 50, w - 62, 32, 24),
		}
	end
end

---------------------------------------------------------------- what rises
-- "+N" beside a counter; on a phone there is no room.
local function riseBeside(id: string, text: string)
	local at = Ui.box(id)
	if not at or Ui.view().kind == "phone" then
		return
	end
	local holder = Instance.new("Frame")
	holder.Name = "Gain"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(180, at.h)
	holder.Position = UDim2.fromOffset(at.x + at.w + 12, at.y)
	holder.Parent = root
	UiKit.text(holder, text, { size = 28, light = "number", align = LEFT })
	if not GuiService.ReducedMotionEnabled then
		TweenService:Create(holder, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = holder.Position - UDim2.fromOffset(0, 24),
		}):Play()
	end
	task.delay(0.7, function()
		Toasts.fade(holder, 0.3)
	end)
end

local function gain(amount: number)
	local text = "+" .. Format.short(amount)
	riseBeside("coins", text)
	local character = Players.LocalPlayer.Character
	local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	if head then
		Toasts.rise(head :: BasePart, "coins", text, { light = "number", name = "CoinGain" })
	end
end

-- The planet the player is on, however far from its pad; nil at the station, a hidden place and in space.
local function planetHere(): string?
	local character = Players.LocalPlayer.Character
	local body = character and character:FindFirstChild("HumanoidRootPart")
	if not body then
		return nil
	end
	local id = Layout.placeNear({ x = body.Position.X, z = body.Position.Z }, MARGIN)
	return if id and Layout.planets[id] then id else nil
end

---------------------------------------------------------------- an aura that dropped
local cards = 0
local waitingDrops: { string } = {}

local function dropCard(auraType: string)
	local def = Catalog.auras[auraType]
	Sounds.play("aura_drop")
	cards += 1
	local card = Toasts.add("AuraDrop", DROP_ORDER, function(frame)
		local phone = Ui.view().kind == "phone"
		local high, side, size, line = 110, 90, 32, 20
		if phone then
			high, side, size, line = 72, 56, 22, 16
		end
		local x = side + (if phone then 16 else 26)
		local room = Ui.toastArea().Size.X.Offset - x - 16
		local wide = math.min(math.max(Ui.textBounds(def.name, "display", size).X, Ui.textBounds("Aura drop!", "display", line).X) + 8, room)
		frame.Size = UDim2.fromOffset(x + wide + 16, high)
		local face = UiKit.plate(frame, def.tier, { corner = 18, stroke = if phone then 4 else 5, lip = if phone then 6 else 9, rays = true }).face
		UiKit.icon(face, Assets.items[auraType] or "aura", {
			size = UDim2.fromOffset(side, side), position = UDim2.new(0, if phone then 8 else 12, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true,
		})
		UiKit.text(face, "Aura drop!", {
			name = "Kind", size = line, light = "number", align = LEFT, box = UDim2.new(0, wide, 0.4, 0), position = UDim2.fromOffset(x, 2),
		})
		UiKit.text(face, def.name, {
			name = "Name", size = size, fit = true, align = LEFT, box = UDim2.new(0, wide, 0.55, 0), position = UDim2.new(0, x, 0.38, 0),
		})
	end)
	card.Destroying:Connect(function()
		cards -= 1
		local following = table.remove(waitingDrops, 1)
		if following then
			task.defer(dropCard, following)
		end
	end)
	Toasts.expire(card, DROP_SECONDS)
end

local function auraDrop(auraType: string)
	local def = Catalog.auras[auraType]
	if not def then
		return
	elseif def.tier == "common" then
		Sounds.play("aura_drop")
		Toasts.news("New aura: " .. def.name, "good")
	elseif cards + #waitingDrops >= MOST_DROPS then
		table.insert(waitingDrops, auraType)
	else
		dropCard(auraType)
	end
end

---------------------------------------------------------------- the pay for the time away
local away: { coins: number, minutes: number } = { coins = 0, minutes = 0 }

local function drawAway(body: Frame)
	local phone = Ui.view().kind == "phone"
	local h, m = math.floor(away.minutes / 60), away.minutes % 60
	local span = if h > 0 then (h .. " h " .. m .. " min") else (m .. " min")
	-- the server sends the paid minutes, which stop at the cap: at the cap the real absence is unknown
	local line = if away.minutes >= Catalog.constants.offlineCapMinutes
		then "Paid for " .. span .. " (the most that counts)."
		else "You were away for " .. span .. "."
	local side, size, high = 140, 56, 72
	if phone then
		side, size, high = 90, 40, 56
	end
	UiKit.text(body, line, {
		name = "Line", size = if phone then 18 else 22, ink = "muted", fit = true, box = UDim2.new(1, -24, 0, 30), position = UDim2.fromOffset(12, if phone then 6 else 14),
	})
	UiKit.icon(body, "coins", {
		size = UDim2.fromOffset(side, side), position = UDim2.new(0, if phone then 24 else 20, 0, 40), shadow = true,
	})
	UiKit.text(body, "+" .. Format.short(away.coins), {
		name = "Amount", size = size, light = "number", fit = true, align = LEFT,
		box = UDim2.new(1, -side - 60, 0, side), position = UDim2.fromOffset(side + 44, 40),
	})
	UiKit.button(body, {
		name = "Collect", text = "Collect", color = "green", size = UDim2.new(0, if phone then 300 else 380, 0, high),
		position = UDim2.new(0.5, 0, 1, if phone then -10 else -14), anchor = Vector2.new(0.5, 1),
		onClick = function()
			Ui.window("AwayPay", { title = "" }).close()
		end,
	})
end

local function showAway(coins: number, minutes: number)
	away = { coins = coins, minutes = minutes }
	local window = Ui.window("AwayPay", { title = "Welcome back", art = "coins", w = 560, h = 340, phone = { w = 480, h = 270 } })
	Ui.addPage("AwayPay", { id = "pay", title = "Welcome back", art = "coins", order = 1, show = drawAway, hide = function() end })
	window.open()
end

local function connectMeditation()
	Remotes.event("MeditateTick").OnClientEvent:Connect(function(kind, amount, auraType)
		if kind == "aura" and type(amount) == "number" then
			riseBeside("aura", "+" .. Format.short(amount))
		elseif kind == "drop" and type(auraType) == "string" then
			auraDrop(auraType)
		end
		-- "coins": the Coins counter already pops on the change
	end)
	Remotes.event("AwayPay").OnClientEvent:Connect(function(coins, minutes)
		if type(coins) == "number" and type(minutes) == "number" then
			showAway(coins, minutes)
		end
	end)
	Remotes.event("AwayPayReady"):FireServer()
end

-- The Map button and key M. Loaded apart, so that a broken map does not take the counters with it.
local function addMapButton()
	local ok, StarMap = pcall(function()
		return require(script.Parent.StarMap)
	end)
	if not ok then
		warn("Hud: no star map: " .. tostring(StarMap))
		return
	end
	-- In a fight there is no place for its button either, and with a window open nobody can shoot or roll.
	local function toggle()
		if StarMap.isOpen() or Ui.box("map") then
			StarMap.toggle()
		end
	end
	Ui.hudButton("map", "Map", toggle)
	UserInputService.InputBegan:Connect(function(input, processed)
		-- not over another panel: opening the map would close it, and a closed trade is cancelled
		if not processed and input.KeyCode == Enum.KeyCode.M and (StarMap.isOpen() or not Ui.anyOpen()) then
			toggle()
		end
	end)
end

function Hud.start()
	root = Ui.layer("Hud", 1)
	for id in COUNTERS do
		addCounter(id)
	end
	local showPlanet = part("planet", drawPlanet, function()
		planetCard = nil
	end, function()
		return nearPlanet
	end)

	State.onChange(function(profile)
		if lastCoins ~= nil and profile.coins > lastCoins then
			gain(profile.coins - lastCoins)
		end
		lastCoins = profile.coins
		refresh()
	end)
	task.spawn(addMapButton)

	task.spawn(function()
		local ok, err = pcall(connectMeditation)
		if not ok then
			warn("Hud: meditation remotes not connected: " .. tostring(err))
		end
	end)

	task.spawn(function()
		while true do
			local planet = planetHere()
			if planet ~= nearPlanet then
				nearPlanet = planet
				showPlanet()
			end
			task.wait(0.5)
		end
	end)
end

return Hud

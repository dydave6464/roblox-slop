-- Client side of the space events: the warning circles and falling meteors of the Meteor Shower, the
-- Nomad's coming and going, and the window with its one offer.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local LimitNote = require(script.Parent.LimitNote)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local EventRules = require(Shared:WaitForChild("EventRules"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local MapView = require(Shared:WaitForChild("MapView"))

local SIGHT = 1500 -- studs; effects further away are not drawn
local CLOSE_DISTANCE = 30 -- walking this far from where the window was opened closes it
local CONFIRM_SECONDS = 4
local DOUBLE_TAP = 0.4 -- a second tap this soon after the first confirms nothing
local CIRCLE_HEIGHT = 0.95 -- above the ground: Volcanic's lava pools reach 0.75
local FRESH = 4 -- seconds after its start that an arrival still shows its effect
local LEFT = Enum.TextXAlignment.Left
local WORTH_SAYING = 10 -- seconds: an event about to end is not announced

local DANGER = Color3.fromRGB(255, 70, 50) -- as the guardians' warnings
local FIRE = Color3.fromRGB(255, 160, 70)

local EventUi = {}

local event = nil -- what SpaceEvent last said
local folder = nil

---------------------------------------------------------------- effects
local function effectPart(shape, size, cf, color, transparency)
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "SpaceEventFx"
		folder.Parent = workspace
	end
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = size
	p.CFrame = cf
	p.Parent = folder
	return p
end

local function tween(p, seconds, goal, style)
	TweenService:Create(p, TweenInfo.new(seconds, style or Enum.EasingStyle.Linear), goal):Play()
end

local function inSight(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= SIGHT
end

-- A glowing disc or ball that grows and fades.
local function burst(shape, cf, from, to, color, seconds)
	local p = effectPart(shape, from, cf, color, 0.1)
	tween(p, seconds, { Size = to, Transparency = 1 }, Enum.EasingStyle.Quad)
	Debris:AddItem(p, seconds + 0.1)
end

local LYING = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's height is its X

local function onImpact(data)
	if type(data) ~= "table" or typeof(data.pos) ~= "Vector3" or type(data.landsAt) ~= "number" then
		return
	end
	local pos = data.pos
	local left = math.min(data.landsAt - workspace:GetServerTimeNow(), EventRules.WARNING)
	if left <= 0 or not inSight(pos) then
		return
	end
	Sounds.playAt("meteor_fall", pos)
	local calm = GuiService.ReducedMotionEnabled
	-- the circle is exactly the ground that is hurt
	local across = EventRules.RADIUS * 2
	local flat = CFrame.new(pos + Vector3.new(0, CIRCLE_HEIGHT, 0)) * LYING
	local circle = effectPart(Enum.PartType.Cylinder, Vector3.new(0.3, across, across), flat, DANGER, 0.6)
	Debris:AddItem(circle, left)
	if not calm then
		-- fills up until the meteor hits
		local fill = effectPart(Enum.PartType.Cylinder, Vector3.new(0.4, 0.5, 0.5), flat + Vector3.new(0, 0.05, 0), DANGER, 0.25)
		tween(fill, left, { Size = Vector3.new(0.4, across, across) })
		Debris:AddItem(fill, left)

		local from = pos + Vector3.new(110, 260, 60)
		local meteor = effectPart(Enum.PartType.Ball, Vector3.new(6, 6, 6), CFrame.new(from), FIRE, 0)
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, bottom.Position = Vector3.new(0, 2.6, 0), Vector3.new(0, -2.6, 0)
		top.Parent, bottom.Parent = meteor, meteor
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, bottom
		trail.Lifetime = 0.5
		trail.LightEmission = 1
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(FIRE, DANGER)
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Parent = meteor
		tween(meteor, left, { CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) })
		Debris:AddItem(meteor, left)
	end
	task.delay(left, function()
		Sounds.playAt("meteor_impact", pos)
		if not calm then
			burst(Enum.PartType.Ball, CFrame.new(pos), Vector3.new(4, 4, 4), Vector3.new(20, 20, 20), FIRE, 0.4)
			burst(Enum.PartType.Cylinder, flat, Vector3.new(0.3, 6, 6), Vector3.new(0.3, 44, 44), FIRE, 0.6)
		end
	end)
end

-- The ship comes and goes in a flash with rings running out from it.
local function warpFlash(pos, sound: string)
	if not inSight(pos) then
		return
	end
	Sounds.playAt(sound, pos)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local at = CFrame.new(pos)
	burst(Enum.PartType.Ball, at, Vector3.new(30, 30, 30), Vector3.new(170, 170, 170), FIRE, 0.8)
	burst(Enum.PartType.Cylinder, at * LYING, Vector3.new(1, 40, 40), Vector3.new(1, 420, 420), FIRE, 1.4)
	burst(Enum.PartType.Cylinder, at * LYING, Vector3.new(500, 6, 6), Vector3.new(900, 0.2, 0.2), FIRE, 1)
end

---------------------------------------------------------------- the Nomad's window
local window = nil
local widgets = nil -- while the window shows
local shownVisit = nil -- the visit the window was opened for
local openedAt = nil
local armedUntil = nil -- until then a tap on the button buys
local busy = false

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

-- nil means the server has not said yet, which it treats as restricted
local function mutationFixed(): boolean
	return Players.LocalPlayer:GetAttribute("PaidRandomRestricted") ~= false
end

local render

local function buy()
	if busy or not event or event.kind ~= "nomad" then
		return
	end
	local now = serverNow()
	if not armedUntil or now > armedUntil then
		armedUntil = now + CONFIRM_SECONDS
		render()
		return
	end
	if now < armedUntil - CONFIRM_SECONDS + DOUBLE_TAP then
		return
	end
	armedUntil = nil
	busy = true
	render()
	local visitId, name = event.visitId, event.offer.name
	task.spawn(function()
		local called, ok, reason = pcall(function()
			return Remotes.ask("NomadBuy", visitId)
		end)
		busy = false
		if called and ok == true then
			Sounds.play("purchase_success")
			Ui.notify("Bought: " .. name, "good")
		else
			Ui.notify(EventRules.reasonText(if called then reason else "error"), "bad")
		end
		render()
	end)
end

-- The goods on the left, what they are on the right, the price below.
local function build(body)
	local offer = event and event.offer
	if not offer then
		return
	end
	local phone = Ui.view().kind == "phone"
	local side, pad, nameSize, line, high = 240, 28, 36, 46, 72
	if phone then
		side, pad, nameSize, line, high = 130, 12, 24, 30, 54
	end
	local goods: any = { size = side, color = "purple", position = UDim2.new(0, pad, 0.5, -side / 2) }
	if offer.kind == "wing" then
		goods.color = Catalog.wings[offer.wingType].rarity
		goods.wing = { wingType = offer.wingType, mutation = if mutationFixed() then "shiny" else "normal", stars = 0 }
	elseif offer.kind == "material" then
		goods.art = Assets.items[offer.materialId]
	else
		goods.color = "magenta"
		goods.art = Assets.items[Catalog.planets[offer.planetId].ancientWing] or "fragment"
	end
	UiKit.tile(body, goods).Name = "Goods"

	local x = side + 2 * pad
	local wide = UDim2.new(1, -x - pad, 0, line)
	local y = if phone then 4 else 16
	UiKit.text(body, offer.name, { name = "Name", size = nameSize, fit = true, align = LEFT, box = wide, position = UDim2.fromOffset(x, y) })
	y += line
	local timeSize = if phone then 22 else 32
	local before = "Leaves in"
	local room = math.ceil(Ui.textBounds(before, "body", if phone then 16 else 22).X) + 10
	UiKit.text(body, before, {
		name = "Leaves", size = if phone then 16 else 22, ink = "muted", align = LEFT, box = UDim2.fromOffset(room, line), position = UDim2.fromOffset(x, y),
	})
	widgets = {}
	widgets.left = UiKit.text(body, "", {
		name = "Time", size = timeSize, light = "number", align = LEFT, box = UDim2.new(1, -x - room - pad, 0, line), position = UDim2.fromOffset(x + room, y),
	})
	y += line + (if phone then 0 else 6)
	local foot = high + (if phone then 10 else 24)
	local noteHigh = if phone then 22 else 30
	widgets.what = UiKit.text(body, "", {
		name = "What", size = if phone then 16 else 22, ink = "text", wrap = true, fit = true, align = LEFT,
		box = UDim2.new(1, -x - pad, 1, -y - foot - noteHigh), position = UDim2.fromOffset(x, y),
	})
	widgets.what.TextYAlignment = Enum.TextYAlignment.Top
	-- one label for each colour: which one shows says how it stands
	widgets.notes = {}
	for _, ink in { "muted", "good", "bad" } do
		widgets.notes[ink] = UiKit.text(body, "", {
			name = "Note_" .. ink, size = if phone then 16 else 20, ink = ink, fit = true, align = LEFT,
			box = UDim2.new(1, -x - pad, 0, noteHigh), position = UDim2.new(0, x, 1, -foot - noteHigh),
		})
	end
	widgets.price = { art = if offer.currency == "coins" then "coins" else "aura", text = Format.short(offer.price) }
	widgets.button = UiKit.button(body, {
		name = "Buy", text = "Buy", color = "green", price = widgets.price, size = UDim2.fromOffset(if phone then 300 else 340, high),
		position = UDim2.new(0, x, 1, if phone then -6 else -16), anchor = Vector2.new(0, 1), textSize = if phone then 24 else 34, onClick = buy,
	})
	render()
end

function render()
	if not widgets or not event or event.visitId ~= shownVisit then
		return
	end
	local profile, offer = State.get(), event.offer
	local view = EventRules.offerView(profile, offer, event.visitId, mutationFixed())
	local limit = if offer.kind == "wing" then LimitNote.of({ wingType = offer.wingType, mutation = if mutationFixed() then "shiny" else "normal" }) else nil
	widgets.what.Text = view.what .. (if limit then " " .. limit .. "." else "")
	widgets.left.Text = Format.time(event.endsAt - serverNow())
	local ink = if view.bought then "good" elseif view.problem then "bad" else "muted"
	for own, note in widgets.notes do
		note.Text = if own == ink then view.problem or "One purchase per visit." else ""
	end
	local button = widgets.button
	if view.bought then
		UiKit.setButton(button, { enabled = false, busy = false, need = false, progress = false, price = false, text = "Bought" })
	elseif busy then
		UiKit.setButton(button, { busy = true })
	elseif not view.canBuy then
		local purse = if not profile then 0 elseif offer.currency == "coins" then profile.coins else profile.auraPoints
		local short = profile ~= nil and purse < offer.price
		UiKit.setButton(button, {
			enabled = false, busy = false, text = "Buy", color = "green", price = widgets.price,
			need = if short then "Need " .. Format.missing(offer.price - purse) else "Not available", progress = if short then purse / offer.price else false,
		})
	elseif armedUntil and serverNow() <= armedUntil then
		UiKit.setButton(button, { enabled = true, price = false, text = "Tap again to buy", color = "gold" })
	else
		UiKit.setButton(button, { enabled = true, price = widgets.price, text = "Buy", color = "green" })
	end
end

local function openWindow()
	if not event or event.kind ~= "nomad" then
		return
	end
	shownVisit = event.visitId
	armedUntil = nil
	openedAt = rootPosition()
	window.open()
	-- the time left, the end of a confirmation, and walking away
	task.spawn(function()
		while window.isOpen() and event and event.visitId == shownVisit do
			local position = rootPosition()
			if not position or (openedAt and (position - openedAt).Magnitude > CLOSE_DISTANCE) then
				break
			end
			render()
			task.wait(0.25)
		end
		window.close()
	end)
end

local function onPrompt(prompt, triggerer)
	if triggerer ~= Players.LocalPlayer then
		return
	end
	local ship = prompt:FindFirstAncestorOfClass("Model")
	if ship and CollectionService:HasTag(ship, "NomadShip") then
		openWindow()
	end
end

---------------------------------------------------------------- the banner and the button of an event
-- Leads to the event, as a tap on it in the star map does.
local function track(own)
	if event == own then
		require(script.Parent.StarMap).track(if own.kind == "nomad" then MapView.NOMAD else own.planetId)
	end
end

-- "North-west of the station", in the words of Explore.wayTo.
local COMPASS = { "East", "South-east", "South", "South-west", "West", "North-west", "North", "North-east" }
local function whereIs(pos: Vector3): string
	local from = Layout.station.center
	return COMPASS[math.floor(math.atan2(pos.Z - from.z, pos.X - from.x) / (math.pi / 4) + 0.5) % 8 + 1]
end

local function announce(own)
	local look
	if own.kind == "nomad" and typeof(own.pos) == "Vector3" then
		look = { art = "merchant", color = "gold", title = "The Nomad" }
		local where = whereIs(own.pos)
		look.short = where .. " of station"
		look.text = "Rare offer " .. string.lower(where) .. " of the station"
	elseif own.kind == "meteor" and Catalog.planets[own.planetId] then
		look = { art = "blast", color = "red", title = "Meteor Shower", short = Catalog.planets[own.planetId].name }
		look.text = "Minerals rain on " .. look.short
	else
		return
	end
	local function go()
		track(own)
	end
	local function button() -- after the banner
		if event == own then
			Ui.setEvent(own.kind, { art = look.art, color = look.color, endsAt = own.endsAt, onClick = go })
		end
	end
	if own.endsAt - serverNow() >= WORTH_SAYING then
		Ui.banner({
			art = look.art, color = look.color, title = look.title, text = look.text, short = look.short, endsAt = own.endsAt,
			action = "Track", onAction = go, onDone = button,
		})
	else
		button()
	end
end

---------------------------------------------------------------- start
local function onEvent(data)
	local old = event
	event = if type(data) == "table" and type(data.endsAt) == "number" then data else nil
	-- the server says the same event twice to somebody who has just joined
	local same = old and event and old.kind == event.kind and old.startsAt == event.startsAt
	if same then
		event = old -- the banner and the button know it by this table
		return
	end
	if old then
		Ui.setEvent(old.kind, nil)
	end
	if event then
		announce(event)
	end
	if old and old.kind == "nomad" then
		warpFlash(old.pos, "nomad_leave")
	end
	if event and event.kind == "nomad" and serverNow() - event.startsAt <= FRESH then
		warpFlash(event.pos, "nomad_arrive")
	end
end

-- The ship hums while it is there; the sound goes when the ship does.
local function hum(ship: Instance)
	local part = if ship:IsA("Model") then ship.PrimaryPart else nil
	if part then
		Sounds.attach("nomad_hum", part)
	end
end

function EventUi.start()
	window = Ui.window("Nomad", { title = "The Nomad", art = "merchant", w = 820, h = 480, phone = { w = 640, h = 290 } })
	Ui.addPage("Nomad", { id = "offer", title = "The Nomad", art = "merchant", order = 1, show = build, hide = function()
		widgets = nil
	end })
	State.onChange(function()
		render()
	end)
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	CollectionService:GetInstanceAddedSignal("NomadShip"):Connect(hum)
	for _, ship in CollectionService:GetTagged("NomadShip") do
		hum(ship)
	end
	Remotes.event("MeteorImpact").OnClientEvent:Connect(onImpact)
	local heard = false
	Remotes.event("SpaceEvent").OnClientEvent:Connect(function(data)
		heard = true
		onEvent(data)
	end)
	local ok, running = pcall(function()
		return Remotes.fn("GetSpaceEvent"):InvokeServer()
	end)
	-- an event that arrived meanwhile is newer than this answer
	if ok and not heard then
		onEvent(running)
	end
end

return EventUi

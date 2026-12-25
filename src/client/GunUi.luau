-- The screen of a guardian fight: the crosshair, the weapon slots, the own health, the rolls and, on touch,
-- the fire button; also the keys 1, 2, 3 and the mouse wheel. It comes and goes with the own fight. Places
-- come from UiLayout, amounts from GunView, the weapons from FightController, the rolls from RollController.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local BlastController = require(script.Parent.BlastController)
local BossFx = require(script.Parent.BossFx)
local FightController = require(script.Parent.FightController)
local Remotes = require(script.Parent.Remotes)
local RollController = require(script.Parent.RollController)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local WingPicture = require(script.Parent.WingPicture)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local GunView = require(Shared:WaitForChild("GunView"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Design pixels.
local CROSS = {
	color = rgb(UiTheme.light.text), outline = rgb(UiTheme.outline), hit = rgb(UiTheme.plates.red.top),
	edge = 2, length = 14, thick = 4, dot = 4, hitGap = 11, hitLength = 15, hitThick = 5,
}
local LINE_SECONDS = 10 -- the line of the first fight
local UP, UP_STILL = math.sin(math.rad(30)), math.sin(math.rad(25)) -- from here on the ground is out of sight, and until there again
local LINGER = 0.2 -- seconds the warning stays, not to flicker from one mark to the next

local WHEEL_ACTION = "GunWheel"
local WHEEL_PRIORITY = 3000 -- above the camera, which would zoom
local WHEEL_GAP = 0.12 -- seconds between two steps: a touchpad sends many at once
local REFUSED = 1.05 -- seconds after which FightController.wanted has given up on a refused weapon
local KEYS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.KeypadOne] = 1, [Enum.KeyCode.KeypadTwo] = 2, [Enum.KeyCode.KeypadThree] = 3,
}

local GunUi = {}

---------------------------------------------------------------- state
local fighting = false
local touch = false
local weapon: string? = nil -- the chosen slot and what is in it
local waitFrom, waitFor = 0, 0 -- the chosen gun cannot shoot for `waitFor` seconds from `waitFrom` on
local gunId = "rifle" -- the chosen gun
local lastShot, lastHit = -math.huge, -math.huge
local lastWheel = -math.huge
local toldLine = false -- in this session; the profile says it for all others
local stepConnection: RBXScriptConnection? = nil

local refresh: () -> ()

---------------------------------------------------------------- what the pointer is over
local CHAT = { "ChatWindowConfiguration", "ChatInputBarConfiguration" }

-- Something of ours that takes the click: a button, or a frame that lets none through.
local function takesClicks(gui: Instance): boolean
	if not gui:IsA("GuiObject") or not (gui:IsA("GuiButton") or gui.Active) then
		return false
	end
	local node: Instance? = gui
	while node and node:IsA("GuiObject") do
		if not node.Visible then
			return false
		end
		node = node.Parent
	end
	return node ~= nil and node:IsA("LayerCollector") and node.Enabled
end

local function overChat(x: number, y: number): boolean
	local known, shown = pcall(function()
		return StarterGui:GetCore("ChatActive")
	end)
	if known and shown == false then
		return false
	end
	for _, class in CHAT do
		local part = TextChatService:FindFirstChildOfClass(class) :: any
		if part and part.Enabled then
			local at, size = part.AbsolutePosition, part.AbsoluteSize
			if x >= at.X and x < at.X + size.X and y >= at.Y and y < at.Y + size.Y then
				return true
			end
		end
	end
	return false
end

-- Whether this point of the whole view is over a button, a window, Roblox's own bar or the chat: the
-- pointer of the system belongs there, not the crosshair, which most of it would cover.
local function overInterface(at: Vector2): boolean
	local inset = GuiService:GetGuiInset()
	local x, y = at.X - inset.X, at.Y - inset.Y
	if y < 0 or overChat(x, y) then
		return true
	end
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui") :: any
	for _, gui in if playerGui then playerGui:GetGuiObjectsAtPosition(x, y) else {} do
		if takesClicks(gui) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- drawing
local root: Frame? = nil -- slots, health, rolls, fire
local screen: ScreenGui? = nil
local crossScreen: ScreenGui? = nil
local cross: any = nil
local cards: { TextButton } = {} -- one for each slot
local cardsKey: string? = nil
local controlsKey: string? = nil
local rollButton: TextButton? = nil
local rollBars: { any } = {}
local health: { frame: Frame, bar: any }? = nil
local shownHealth: string? = nil
local lineFrame: Frame? = nil
local first: { text: string, till: number }? = nil -- the line of the first fight
local markedAt = -math.huge -- when the player last stood in a mark they could not see

local function isPhone(): boolean
	return Ui.view().kind == "phone"
end

-- The gun of these wings; until its picture is there, and if there is none, the picture of a blast.
local function gunPicture(face: Frame, wing: any, foot: number)
	local holder = Instance.new("Frame")
	holder.Name = "Gun"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(6, 4)
	holder.Size = UDim2.new(1, -12, 1, -foot - 4)
	holder.ZIndex = 2
	holder.Parent = face
	local icon = UiKit.icon(holder, "blast")
	local view = WingPicture.gun(holder, wing)
	view:GetAttributeChangedSignal("Ready"):Connect(function()
		icon:Destroy()
	end)
end

-- "Void Launcher"; where that is too long "Launcher", and where that is too, "Void".
local function gunName(gunId: string, size: number, room: number): string
	local name = GunRules.guns[gunId].name
	local first, last = string.match(name, "^%S+") or name, string.match(name, "%S+$") or name
	for _, text in { name, last } do
		if Ui.textBounds(text, "display", size).X <= room then
			return text
		end
	end
	return first
end

local function buildCard(parent: Frame, index: number, slot: any): TextButton
	local at, phone = Ui.box("slot" .. index) :: any, isPhone()
	local def = Catalog.wings[slot.wing.wingType]
	local card = UiKit.button(parent, {
		name = "Slot" .. index,
		color = if def then def.rarity else "common",
		size = UDim2.fromOffset(at.w, at.h),
		corner = 15, stroke = 4, lip = if phone then 6 else 8, rays = true, quiet = true,
		onClick = function()
			GunUi.choose(index)
		end,
	})
	local face = (card:FindFirstChild("Plate") :: any):FindFirstChild("Face") :: Frame
	local size = if phone then 16 else 19
	local foot = math.ceil(size * 1.35)
	gunPicture(face, slot.wing, foot)
	UiKit.text(face, gunName(slot.gunId, size, at.w - 6), {
		name = "GunName", size = size, box = UDim2.new(1, -4, 0, foot), position = UDim2.new(0, 2, 1, -foot),
	})
	if not touch then
		-- on a phone the ring of the chosen one beside it reaches over this one's edge, and the health stands right above
		UiKit.key(card, tostring(index), { side = if phone then 26 else 34, position = if phone then UDim2.fromOffset(9, 1) else UDim2.fromOffset(-9, -10) })
	end
	Ui.place(card, "slot" .. index)
	return card
end

-- What roll and fire do happens at the press, not at the end of it: a dodge does not wait.
local function held(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function control(parent: Frame, name: string, id: string, color: string, art: string): TextButton
	local at = Ui.box(id) :: any
	local button = UiKit.button(parent, {
		name = name, text = name, art = art, stack = true, color = color, size = UDim2.fromOffset(at.w, at.h),
		textSize = if at.h >= 100 then 23 else 18, corner = 18, rays = true, quiet = true, onClick = function() end,
	})
	Ui.place(button, id)
	return button
end

local function buildRoll(parent: Frame)
	local button = control(parent, "Roll", "roll", "sky", "roll")
	button.InputBegan:Connect(function(input)
		if held(input) then
			RollController.roll()
		end
	end)
	-- the rolls in store, over the lower edge
	rollBars = {}
	local n = GunRules.ROLL.charges
	for i = 1, n do
		local bar = UiKit.bar(button, "green", {
			name = "Charge" .. i, corner = 5, stroke = 3, z = 5,
			size = UDim2.new(1 / n, -14, 0, 9), position = UDim2.new((i - 1) / n, 7, 1, -11),
		})
		table.insert(rollBars, bar)
	end
	if not touch then
		UiKit.key(button, "Q", { side = if isPhone() then 26 else 34, position = UDim2.new(1, 8, 0, -10), anchor = Vector2.new(1, 0) })
	end
	rollButton = button
end

local function buildFire(parent: Frame)
	local button = control(parent, "Fire", "fire", "red", "blast")
	button.InputBegan:Connect(function(input)
		if held(input) then
			BlastController.press(input)
		end
	end)
	button.InputEnded:Connect(BlastController.release)
end

local function buildHealth(parent: Frame)
	local at = Ui.box("health") :: any
	local phone = isPhone()
	local high = if phone then at.h - 4 else math.floor(at.h * 0.66)
	local heart = if phone then at.h + 8 else at.h
	local frame = Instance.new("Frame")
	frame.Name = "Health"
	frame.BackgroundTransparency = 1
	frame.ZIndex = 6 -- over the ring of the chosen slot
	frame.Parent = parent
	local left = math.floor(heart * 0.45)
	local bar = UiKit.bar(frame, "green", {
		position = UDim2.new(0, left, 0.5, 0), anchor = Vector2.new(0, 0.5), size = UDim2.new(1, -left - 4, 0, high),
		corner = if phone then 8 else 12, stroke = if phone then 3 else 5, textSize = if phone then 18 else 31,
	})
	UiKit.icon(frame, "heart", {
		size = UDim2.fromOffset(heart, heart), position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), shadow = true, z = 5,
	})
	health = { frame = frame, bar = bar }
	shownHealth = nil
	Ui.place(frame, "health")
end

-- Four lines around a point and a cross over it for a hit; each a bright bar on a dark one.
local function buildCross()
	local parent, gui = Ui.layer("GunCross", 4, { whole = true })
	local function box(on: Instance, name: string, color: Color3): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Parent = on
		return frame
	end
	local middle = box(parent, "Middle", CROSS.color)
	middle.BackgroundTransparency = 1
	middle.AnchorPoint = Vector2.new(0.5, 0.5)
	local function bar(name: string, color: Color3, length: number, thick: number, turn: number): (Frame, Frame)
		local outer = box(middle, name, CROSS.outline)
		outer.AnchorPoint = Vector2.new(0.5, 0.5)
		outer.Size = UDim2.fromOffset(length + 2 * CROSS.edge, thick + 2 * CROSS.edge)
		outer.Rotation = turn
		local inner = box(outer, "Inner", color)
		inner.Position = UDim2.fromOffset(CROSS.edge, CROSS.edge)
		inner.Size = UDim2.new(1, -2 * CROSS.edge, 1, -2 * CROSS.edge)
		return outer, inner
	end
	local lines, hits = {}, {}
	for i = 0, 3 do
		local angle = math.rad(i * 90)
		table.insert(lines, { bar = bar("Line", CROSS.color, CROSS.length, CROSS.thick, i * 90), x = math.cos(angle), y = math.sin(angle) })
		local slant = math.rad(45 + i * 90)
		local outer, inner = bar("Hit", CROSS.hit, CROSS.hitLength, CROSS.hitThick, 45 + i * 90)
		local far = CROSS.hitGap + CROSS.hitLength / 2
		outer.Position = UDim2.fromOffset(math.cos(slant) * far, math.sin(slant) * far)
		table.insert(hits, { outer = outer, inner = inner })
	end
	bar("Dot", CROSS.color, CROSS.dot, CROSS.dot, 0)
	crossScreen = gui
	cross = { root = parent, middle = middle, lines = lines, hits = hits }
end

local function drawCross(now: number)
	local at = BlastController.screenAim()
	-- on touch it stands in the middle of the screen, where nothing is pressed
	local pointing = Ui.anyOpen() or (not touch and at ~= nil and overInterface(at))
	local gui = crossScreen :: ScreenGui
	gui.Enabled = at ~= nil and not pointing
	UserInputService.MouseIconEnabled = touch or pointing
	if not at or pointing then
		return
	end
	local point, whole = Ui.toDesign(cross.root, at - GuiService:GetGuiInset()), Ui.sizeOf(cross.root)
	if whole.X > 0 and whole.Y > 0 then
		cross.middle.Position = UDim2.fromScale(point.X / whole.X, point.Y / whole.Y) -- offsets are whole numbers
	end
	local far = GunView.open(gunId, now - lastShot, GuiService.ReducedMotionEnabled) + CROSS.length / 2
	for _, line in cross.lines do
		line.bar.Position = UDim2.fromOffset(line.x * far, line.y * far)
	end
	local clear = 1 - GunView.hitMark(now - lastHit)
	for _, hit in cross.hits do
		hit.outer.BackgroundTransparency = clear
		hit.inner.BackgroundTransparency = clear
	end
end

local function drawRolls()
	local count, progress = RollController.charges()
	local fills, wait = GunView.rolls(count, progress)
	for i, bar in rollBars do
		bar.set(fills[i])
	end
	-- the seconds show while a roll comes back; it is dark only when there is none left
	UiKit.setButton(rollButton :: TextButton, {
		cooldown = if wait then { share = if count > 0 then 0 else 1 - progress, text = tostring(math.ceil(wait)) } else false,
	})
end

local function drawHealth()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not health then
		return -- a new character, not all there yet
	end
	local share, text, low = GunView.health(humanoid.Health, humanoid.MaxHealth)
	local key = share .. text
	if key ~= shownHealth then
		shownHealth = key
		health.bar.setColor(if low then "red" else "green")
		health.bar.set(share, text)
	end
end

local function drawCover(now: number)
	local card = cards[FightController.wanted()]
	if card then
		UiKit.setButton(card, { cooldown = { share = GunView.cover(now - waitFrom, waitFor) } })
	end
end

-- Builds what has changed. UiLayout puts it in its place.
local function draw(slots: { any }, active: number)
	if not root then
		root, screen = Ui.layer("GunUi", 5)
	end
	local parent = root :: Frame
	Ui.setState({ fight = true, slots = #slots })
	local view = Ui.view()
	local size = `{view.kind} {view.w} {view.h} {touch}`
	if size ~= controlsKey then
		controlsKey = size
		for _, name in { "Roll", "Fire", "Health" } do
			local old = parent:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
		buildRoll(parent)
		if touch then
			buildFire(parent)
		end
		buildHealth(parent)
	end
	local keys = { size }
	for _, slot in slots do
		table.insert(keys, table.concat({ slot.wing.id, slot.wing.wingType, slot.wing.mutation, tostring(slot.wing.stars) }, "|"))
	end
	local key = table.concat(keys, " ")
	if key ~= cardsKey then
		cardsKey = key
		for _, card in cards do
			card:Destroy()
		end
		table.clear(cards)
		for i, slot in slots do
			cards[i] = buildCard(parent, i, slot)
		end
	end
	for i, card in cards do
		card.ZIndex = if i == active then 5 else 4 -- its ring lies over the others
		UiKit.setButton(card, { selected = i == active, cooldown = false })
	end
	if not cross then
		buildCross()
	end
end

-- Roblox's own health bar, which would stand beside ours. A field, for the tests to look at.
function GunUi.showRobloxHealth(on: boolean)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, on)
end

local function show(on: boolean)
	for _, gui in { screen, crossScreen } do
		(gui :: ScreenGui).Enabled = on
	end
end

---------------------------------------------------------------- the line under the guardian's bar
-- One at a time: what to do in the first fight, or for whoever looks so far up that they cannot see the ground, that they
-- stand in a mark. That one wins, and the first one comes back for the rest of its time.
local function drawLine(name: string?, text: string?)
	local at = Ui.box("toasts")
	if lineFrame and lineFrame.Name == name then
		return
	end
	if lineFrame then
		lineFrame:Destroy()
		lineFrame = nil
	end
	if not name or not text or not at then
		return
	end
	local size = if isPhone() then 16 else 21
	local wide = Ui.textBounds(text, "body", size, at.w - 28)
	local plate = UiKit.plate(Ui.toastArea(), "white", {
		name = name, corner = 12, lip = 5, size = UDim2.fromOffset(math.min(math.ceil(wide.X) + 30, at.w), math.ceil(wide.Y) + 19),
	})
	plate.frame.LayoutOrder = 0 -- above the toasts
	UiKit.text(plate.face, text, { size = size, ink = "text", wrap = true, box = UDim2.new(1, -28, 1, 0), position = UDim2.fromOffset(14, 0) })
	lineFrame = plate.frame
end

local function firstLine()
	local character = Players.LocalPlayer.Character
	local text = if toldLine then nil else GunView.firstLine(State.get(), Ui.byTouch(), character and character:GetAttribute("Fighting"))
	if not text or not Ui.box("toasts") then
		return
	end
	toldLine, first = true, { text = text, till = os.clock() + LINE_SECONDS }
	task.spawn(function() -- may wait for the remote
		Remotes.event("GunsTold"):FireServer()
	end)
end

local function isUnseenMark(): boolean
	local camera, character = workspace.CurrentCamera, Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local warned = lineFrame ~= nil and lineFrame.Name == "MarkWarning"
	return camera ~= nil and root ~= nil and camera.CFrame.LookVector.Y > (if warned then UP_STILL else UP) and BossFx.isMarked(root.Position)
end

local function drawLines(now: number)
	if isUnseenMark() then
		markedAt = now
	end
	if now - markedAt < LINGER then
		drawLine("MarkWarning", "Move! You are in the mark")
	elseif first and now < first.till then
		drawLine("FirstFight", first.text)
	else
		drawLine()
	end
end

---------------------------------------------------------------- input
-- Asks for the weapon in slot n and shows it at once.
function GunUi.choose(n: number)
	if not fighting or Ui.anyOpen() or n == FightController.wanted() or not FightController.slots()[n] then
		return
	end
	FightController.select(n)
	refresh()
	task.delay(REFUSED, refresh)
end

local function onWheel(_name: string, _state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if not fighting or Ui.anyOpen() then
		return Enum.ContextActionResult.Pass -- a list is scrolled
	end
	local now = os.clock()
	if input.Position.Z ~= 0 and now - lastWheel >= WHEEL_GAP then
		lastWheel = now
		-- from the slot last asked for, not from the one in the hands: the answer takes a moment
		GunUi.choose(GunView.step(FightController.wanted(), #FightController.slots(), input.Position.Z > 0))
	end
	return Enum.ContextActionResult.Sink
end

---------------------------------------------------------------- the fight
local function step()
	if not FightController.isFighting() then
		refresh() -- a death or a character that is gone, before anybody said so
		return
	end
	local now = os.clock()
	drawCross(now)
	drawRolls()
	drawHealth()
	drawCover(now)
	drawLines(now)
end

local function begin()
	fighting = true
	touch = UserInputService.TouchEnabled
	weapon = nil
	lastShot, lastHit = -math.huge, -math.huge
	ContextActionService:BindActionAtPriority(WHEEL_ACTION, onWheel, false, WHEEL_PRIORITY, Enum.UserInputType.MouseWheel)
	Ui.hideHud(GunView.hiddenButtons())
	GunUi.showRobloxHealth(false)
end

local function finish()
	fighting = false
	ContextActionService:UnbindAction(WHEEL_ACTION)
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	GunUi.showRobloxHealth(true)
	UserInputService.MouseIconEnabled = true
	Ui.hideHud({})
	Ui.setState({ fight = false, slots = false })
	first, markedAt = nil, -math.huge
	drawLine()
	if screen and crossScreen then
		show(false)
	end
end

refresh = function()
	local slots = FightController.slots()
	local fights = FightController.isFighting() and #slots > 0
	if not fights then
		if fighting then
			finish()
		end
		return
	end
	local begins = not fighting
	if begins then
		begin()
	end
	local active = math.clamp(FightController.wanted(), 1, #slots)
	local slot = slots[active]
	local now = active .. " " .. slot.wing.id .. " " .. slot.wing.wingType
	if now ~= weapon then
		-- the wings turn into the first gun; after that, one gun into the next
		local clock = os.clock()
		waitFor = if begins then GunRules.FORM else GunView.wait(clock, waitFrom, waitFor)
		waitFrom = clock
		weapon, gunId = now, slot.gunId
	end
	draw(slots, active)
	if begins then
		show(true)
		firstLine()
		stepConnection = RunService.RenderStepped:Connect(step)
	end
	step()
end

function GunUi.start()
	FightController.onChange(refresh)
	local drawn = Ui.view()
	Ui.onLayout(function() -- another screen; a change of state alone builds nothing
		if drawn ~= Ui.view() then
			drawn = Ui.view()
			refresh()
		end
	end)
	BlastController.onFire(function()
		lastShot = os.clock()
	end)
	BlastController.onHit(function()
		lastHit = os.clock()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local slot = KEYS[input.KeyCode]
		if slot and not processed then
			GunUi.choose(slot)
		end
	end)
	refresh()
end

return GunUi

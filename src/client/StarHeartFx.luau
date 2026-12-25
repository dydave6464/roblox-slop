-- How the Star Heart looks while it is mined (server: StarHeart, StarHeartBuilder): it grows out of the floor, cracks
-- spread, three pieces break off, at the end it bursts or sinks back; "Together x3" over those who mine it. The
-- parts are the server's; only this client moves them. With Reduced Motion things only appear and go.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ArenaUi = require(script.Parent.ArenaUi)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))

local PIECES = 3
local GROW, FALL, SINK, FLASH = 2.4, 1.3, 2.6, 0.7 -- seconds
local GRAVITY = 60
local LABEL_HEIGHT = 15 -- studs over the floor: in sight of who stands at its foot
local LABEL_FROM = 140 -- studs
local GLOW = Color3.fromRGB(255, 205, 240)
-- The light in it, from the root to the tips. What the builder has hidden (the lines of the stand-in) appears bit by
-- bit; what shows through the gaps of the artist's shell is there from the start, the further out the fainter.
local LIGHTS = { Crack_Deep = { order = 1, faint = 0 }, Crack = { order = 2, faint = 0.35 }, Crack_Tip = { order = 3, faint = 0.6 } }
local OTHER = LIGHTS.Crack

local StarHeartFx = {}

type Piece = { part: BasePart, at: CFrame, size: Vector3, clear: number, group: string, order: number, faint: number }
type Flying = { piece: Piece, velocity: Vector3, spin: Vector3, since: number }
type Heart = {
	node: BasePart, foot: CFrame, pieces: { Piece }, cracks: { Piece }, stage: number, cracked: number, flying: { Flying },
	growing: number?, sinking: number?, over: boolean, label: BillboardGui?, words: TextLabel?, light: PointLight?,
	links: { RBXScriptConnection },
}

local heart: Heart? = nil -- there is only one

local function reduced(): boolean
	return GuiService.ReducedMotionEnabled
end

---------------------------------------------------------------- its parts
-- Which of the named groups a part belongs to: itself, or the nearest one it lies in. Every name that begins with
-- "Crack" is light; the second answer is that name.
function StarHeartFx.groupOf(part: Instance, top: Instance): (string, string)
	local at: Instance? = part
	while at and at ~= top do
		if string.match(at.Name, "^Crack") then
			return "Crack", at.Name
		elseif at.Name == "Heart" or string.match(at.Name, "^Piece[1-3]$") then
			return at.Name, at.Name
		end
		at = at.Parent
	end
	return "Heart", "Heart"
end

local function show(piece: Piece, there: boolean)
	piece.part.Transparency = if there then piece.clear else 1
end

-- The cracks come one after the other, as the crystal wears down.
local function drawCracks(own: Heart)
	local left = own.node:GetAttribute("Left") or 1
	local worn = 1 - left
	if own.cracked == worn then
		return
	end
	own.cracked = worn
	local count = #own.cracks
	for i, crack in own.cracks do
		local seen = math.clamp(worn * 1.15 * count - (i - 1), 0, 1)
		crack.part.Transparency = if crack.clear < 1 then math.max(crack.clear, crack.faint * (1 - seen)) else 1 - 0.95 * seen
	end
	if own.light then
		own.light.Brightness = 0.4 + 0.4 * worn -- more would burn out white clothes
	end
end

local function throw(own: Heart, group: string?)
	local since = os.clock()
	for i, piece in own.pieces do
		if piece.part.Transparency < 1 and (group == nil or piece.group == group) then
			if reduced() then
				show(piece, false)
			else
				local out = piece.at.Position - own.foot.Position
				local flat = Vector3.new(out.X, 0, out.Z)
				local way = if flat.Magnitude > 0.5 then flat.Unit else Vector3.new(math.cos(i), 0, math.sin(i))
				table.insert(own.flying, {
					piece = piece, since = since, velocity = way * (16 + i * 7 % 13) + Vector3.new(0, 14 + i * 5 % 17, 0), spin = Vector3.new(i % 3 - 1, i % 5 - 2, i % 4 - 1.5) * 1.6,
				})
			end
		end
	end
	if group == nil then
		for _, crack in own.cracks do
			show(crack, false)
			crack.part.Transparency = 1
		end
	end
end

local function flash(at: Vector3, size: number, clear: number)
	if reduced() then
		return
	end
	local ball = Instance.new("Part")
	ball.Name = "StarHeartFlash"
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = false, false, false, false
	ball.Material = Enum.Material.Neon
	ball.Color = GLOW
	ball.Transparency = clear
	ball.Size = Vector3.new(4, 4, 4)
	ball.CFrame = CFrame.new(at)
	ball.Parent = workspace
	TweenService:Create(ball, TweenInfo.new(FLASH, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(size, size, size), Transparency = 1 }):Play()
	Debris:AddItem(ball, FLASH + 0.1)
end

---------------------------------------------------------------- "Together x3"
local function buildLabel(node: BasePart): (BillboardGui, TextLabel)
	local phone = Ui.view().kind == "phone"
	local wide, high = if phone then 220 else 340, if phone then 40 else 62
	local gui = Instance.new("BillboardGui")
	gui.Name = "Together"
	gui.Adornee = node
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = LABEL_FROM
	gui.Size = UDim2.fromOffset(wide, high)
	gui.StudsOffsetWorldSpace = Vector3.new(0, LABEL_HEIGHT - node.Size.Y / 2, 0)
	gui.Enabled = false
	local words = UiKit.text(gui, "", { name = "Words", size = if phone then 28 else 44, light = "number", box = UDim2.fromScale(1, 1) })
	gui.Parent = node
	return gui, words
end

local function drawTogether(own: Heart)
	local count = own.node:GetAttribute("Together") or 0
	local gui, words = own.label, own.words
	if not gui or not words then
		return
	end
	local text = "Together x" .. count
	gui.Enabled = count >= 2 and not own.over
	if words.Text ~= text then
		words.Text = text
	end
end

---------------------------------------------------------------- from one state to the next
local function setStage(own: Heart, now: boolean)
	local stage = own.node:GetAttribute("Stage") or 0
	for i = own.stage + 1, math.min(stage, PIECES) do
		if now then
			for _, piece in own.pieces do
				if piece.group == "Piece" .. i then
					show(piece, false)
				end
			end
		else
			throw(own, "Piece" .. i)
			Sounds.playAt("ore_break", own.node.Position)
			flash(own.foot.Position + Vector3.new(0, 16, 0), 34, 0.25)
		end
	end
	own.stage = math.max(own.stage, stage)
end

local function finish(own: Heart, broken: boolean)
	if own.over then
		return
	end
	own.over = true
	drawTogether(own)
	if own.light then
		own.light.Enabled = false
	end
	if broken then
		throw(own, nil)
		flash(own.foot.Position + Vector3.new(0, 18, 0), 110, 0.6)
		Sounds.playAt("meteor_impact", own.node.Position)
		Sounds.playAt("ore_break", own.node.Position)
	elseif reduced() then
		for _, piece in own.pieces do
			show(piece, false)
		end
		for _, crack in own.cracks do
			show(crack, false)
		end
	else
		own.sinking = os.clock()
	end
end

-- The whole crystal at `scale` of its size, `down` studs lower.
local function placeAll(own: Heart, scale: number, down: number)
	for _, list in { own.pieces, own.cracks } do
		for _, piece in list do
			if piece.part.Transparency < 1 then
				local offset = own.foot:ToObjectSpace(piece.at)
				piece.part.Size = piece.size * scale
				piece.part.CFrame = own.foot * CFrame.new(offset.Position * scale - Vector3.new(0, down, 0)) * offset.Rotation
			end
		end
	end
end

-- Rises fast and swings a little over its size.
function StarHeartFx.growth(t: number): number
	local x = math.clamp(t, 0, 1) - 1
	return math.max(1 + 2.2 * x ^ 3 + 1.2 * x ^ 2, 0.02)
end

local function step()
	local own = heart
	if not own then
		return
	end
	local now = os.clock()
	if own.growing then
		local t = (now - own.growing) / GROW
		placeAll(own, StarHeartFx.growth(t), 0)
		if t >= 1 then
			own.growing = nil
		end
	elseif own.sinking then
		local t = math.min((now - own.sinking) / SINK, 1)
		placeAll(own, 1, 44 * t * t)
	end
	for i = #own.flying, 1, -1 do
		local one = own.flying[i]
		local t = now - one.since
		if t >= FALL then
			show(one.piece, false)
			table.remove(own.flying, i)
		else
			local at = one.piece.at
			one.piece.part.CFrame = CFrame.new(at.Position + one.velocity * t - Vector3.new(0, GRAVITY * t * t / 2, 0))
				* CFrame.Angles(one.spin.X * t, one.spin.Y * t, one.spin.Z * t)
				* at.Rotation
			one.piece.part.Size = one.piece.size * math.min(1, (1 - t / FALL) * 2)
		end
	end
end

---------------------------------------------------------------- the node comes and goes
-- The same node comes back when the player does: nothing of the last time may stay on it, and its parts are again as the
-- server made them.
local function drop()
	local own = heart
	if not own then
		return
	end
	heart = nil
	for _, link in own.links do
		link:Disconnect()
	end
	if own.label then
		own.label:Destroy()
	end
	for _, list in { own.pieces, own.cracks } do
		for _, piece in list do
			piece.part.CFrame, piece.part.Size, piece.part.Transparency = piece.at, piece.size, piece.clear
		end
	end
end

local function add(node: BasePart)
	local model = node:WaitForChild("StarHeart", 10)
	if not model or not node.Parent then
		return
	end
	drop() -- before its parts are looked at
	local own: Heart = {
		node = node, foot = node.CFrame * CFrame.new(0, -node.Size.Y / 2, 0), pieces = {}, cracks = {}, stage = 0, cracked = -1, flying = {},
		over = false, links = {},
	}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local group, name = StarHeartFx.groupOf(part, model)
			local light = LIGHTS[name] or OTHER
			local list = if group == "Crack" then own.cracks else own.pieces
			table.insert(list, {
				part = part, at = part.CFrame, size = part.Size, clear = part.Transparency, group = group,
				order = light.order * 1000 + #list, faint = light.faint,
			})
		end
	end
	table.sort(own.cracks, function(a, b)
		return a.order < b.order
	end)
	local glow = node:FindFirstChild("Glow")
	own.light = if glow then glow:FindFirstChildOfClass("PointLight") else nil
	own.label, own.words = buildLabel(node)
	heart = own
	if node:GetAttribute("Broken") or node:GetAttribute("Gone") then -- over before the player came (back): nothing to see
		own.over = true
		for _, list in { own.pieces, own.cracks } do
			for _, piece in list do
				piece.part.Transparency = 1
			end
		end
		if own.light then
			own.light.Enabled = false
		end
		return
	end
	setStage(own, true)
	drawCracks(own)
	drawTogether(own)
	local age = workspace:GetServerTimeNow() - (node:GetAttribute("StartsAt") or 0)
	if age < GROW then
		Sounds.playAt("meteor_impact", node.Position)
		if not reduced() then
			own.growing = os.clock()
			step()
		end
	end
	local function on(name: string, look: () -> ())
		table.insert(own.links, node:GetAttributeChangedSignal(name):Connect(look))
	end
	on("Left", function()
		if not own.over then
			drawCracks(own)
		end
	end)
	on("Stage", function()
		setStage(own, false)
	end)
	on("Together", function()
		drawTogether(own)
	end)
	for _, name in { "Broken", "Gone" } do
		local function look()
			if node:GetAttribute(name) then
				finish(own, name == "Broken")
			end
		end
		on(name, look)
		look()
	end
end

local function remove(node: Instance)
	if heart and heart.node == node then
		drop()
	end
end

---------------------------------------------------------------- what the player reads
-- In the line at the top while they are there.
function StarHeartFx.line(): string?
	local own = heart
	if not own or own.over then
		return nil
	end
	local left, count = own.node:GetAttribute("Left") or 1, own.node:GetAttribute("Together") or 0
	return `Star Heart {math.ceil(left * 100)}%` .. (if count >= 2 then ` - Together x{count}` else "")
end

-- "+8.2K Coins, 5 Glowing Crystal, 3 Energy Crystals, 1 spin"
function StarHeartFx.rewardText(given: any): string
	local parts = { "+" .. Format.short(given.coins) .. " Coins" }
	local mineral = Catalog.minerals[given.mineralId]
	if mineral and given.minerals > 0 then
		table.insert(parts, given.minerals .. " " .. mineral.name)
	end
	table.insert(parts, given.energy .. " Energy Crystals")
	if given.spins and given.spins > 0 then
		table.insert(parts, if given.spins == 1 then "1 spin" else given.spins .. " spins")
	end
	if given.fragments then
		table.insert(parts, "blueprint fragment")
	end
	return table.concat(parts, ", ")
end

local function onPaid(given: any)
	if type(given) ~= "table" or type(given.coins) ~= "number" then
		return
	end
	Sounds.play(if given.fragments then "reward_rare" else "coins_sell")
	Ui.banner({ art = "crystal", color = "magenta", title = if given.fragments then "Lucky find!" else "Star Heart broken!", text = StarHeartFx.rewardText(given) })
end

function StarHeartFx.start()
	ArenaUi.tell("star_heart", "Star Heart 100% - Together x12", StarHeartFx.line)
	CollectionService:GetInstanceAddedSignal("StarHeart"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("StarHeart"):Connect(remove)
	for _, node in CollectionService:GetTagged("StarHeart") do
		task.spawn(add, node)
	end
	RunService.Heartbeat:Connect(step)
	Remotes.event("StarHeartPaid").OnClientEvent:Connect(onPaid)
end

return StarHeartFx

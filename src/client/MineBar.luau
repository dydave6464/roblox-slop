-- The bar over the mineral this player is mining: its name, what is left of it, and which pickaxe to get when
-- it is too hard. There is one, made once. It changes when the server has counted a hit and never in between,
-- so a frame costs nothing; it goes before the "+3" rises in its place. What is too hard is told in a notice as well, with
-- what is easy there: a beginner would think that mining is broken.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local MineRules = require(Shared:WaitForChild("MineRules"))

local KEEP = 3 -- seconds after the last own hit
local LOOK = 0.2 -- seconds between two looks whether the player still stands there; only while there is a target
local ABOVE_NODE, ABOVE_PLAYER = 2, 7 -- studs: over the node, but not out of sight over a tall one
local SIGHT = 80
local HERE = 160 -- studs within which the notice names something easier
local TELL_AGAIN = 60 -- seconds between two of these notices

local MineBar = {}

type Board = { gui: BillboardGui, root: Frame, scale: UIScale, name: TextLabel, bar: any, hard: TextLabel, better: TextLabel }
local board: Board? = nil
local target: BasePart? = nil
local links: { RBXScriptConnection } = {}
local drawn: string? = nil -- for which pickaxe and screen the words stand there
local struckAt = -math.huge
local watching = false
local toldAt = -math.huge

local function build(): Board
	local gui = Instance.new("BillboardGui")
	gui.Name = "MineBar"
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.MaxDistance = SIGHT
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.SizeOffset = Vector2.new(0, 0.5) -- it stands on its place
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Parent = root
	root.Parent = gui
	local new: Board = {
		gui = gui, root = root, scale = scale,
		name = UiKit.text(root, "", { name = "Name", size = 24 }),
		bar = UiKit.bar(root, "green", { name = "Health", stroke = 3 }),
		hard = UiKit.text(root, "Too hard for your pickaxe", { name = "Hard", size = 20, light = "number" }),
		better = UiKit.text(root, "", { name = "Better", size = 20 }),
	}
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return new
end

-- The words, the size and the place: once for a target. False when it cannot be said what it is.
local function draw(on: Board, node: BasePart, profile: any): boolean
	local health, name = MineRules.health(MineRules.contents(node, profile))
	if not health or not name then
		return false
	end
	local view = UiScreen.view()
	local phone = view.kind == "phone"
	local large, small = if phone then 18 else 24, if phone then 16 else 20
	local high, line, thick = math.ceil(large * 1.3), math.ceil(small * 1.3), if phone then 12 else 16
	local better = MineRules.betterPickaxe(health, profile.pickaxe)
	on.name.Text, on.name.TextSize = name, large
	on.better.Text = if better then `Get the {Catalog.pickaxes[better].name}` else ""
	local wide = math.max(if phone then 130 else 180, UiScreen.textBounds(name, "display", large).X)
	for _, label in { on.hard, on.better } do
		label.TextSize, label.Visible = small, better ~= nil
		if better then
			wide = math.max(wide, UiScreen.textBounds(label.Text, "display", small).X)
		end
	end
	wide = math.ceil(wide) + 12
	local top = if better then 2 * line + 2 else 0
	on.hard.Size, on.hard.Position = UDim2.fromOffset(wide, line), UDim2.new()
	on.better.Size, on.better.Position = UDim2.fromOffset(wide, line), UDim2.fromOffset(0, line)
	on.name.Size, on.name.Position = UDim2.fromOffset(wide, high), UDim2.fromOffset(0, top)
	on.bar.frame.Size, on.bar.frame.Position = UDim2.fromOffset(wide - 12, thick), UDim2.fromOffset(6, top + high + 2)
	on.bar.setColor(if better then "red" else "green")
	local whole = Vector2.new(wide, top + high + thick + 8)
	on.root.Size, on.scale.Scale = UDim2.fromOffset(whole.X, whole.Y), view.scale
	on.gui.Size = UDim2.fromOffset(whole.X * view.scale, whole.Y * view.scale)

	local at, size = node.CFrame, node.Size
	local up = (math.abs(at.RightVector.Y) * size.X + math.abs(at.UpVector.Y) * size.Y + math.abs(at.LookVector.Y) * size.Z) / 2 + ABOVE_NODE
	local character = Players.LocalPlayer.Character
	local own = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if own then
		up = math.clamp(own.Position.Y + ABOVE_PLAYER - at.Position.Y, math.min(0, up), up)
	end
	on.gui.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	on.gui.Adornee = node
	return true
end

function MineBar.hide()
	for _, link in links do
		link:Disconnect()
	end
	table.clear(links)
	target, drawn = nil, nil
	if board then
		board.gui.Enabled = false
		board.gui.Adornee = nil
	end
end

local function tellHard(node: BasePart, profile: any)
	local health = MineRules.health(MineRules.contents(node, profile))
	local better = health and MineRules.betterPickaxe(health, profile.pickaxe)
	if not better or os.clock() - toldAt < TELL_AGAIN then
		return
	end
	toldAt = os.clock()
	local _, easy = MineRules.easiest(CollectionService:GetTagged("OreNode"), node.Position, profile, HERE)
	local instead = if easy then `Try the {MineRules.called(easy)}.` else `Get the {Catalog.pickaxes[better].name}.`
	Toasts.notify(`Too hard for your pickaxe! {instead}`, "answer")
end

local function show(node: BasePart, share: any)
	local profile = State.get()
	if node ~= target or type(share) ~= "number" or not profile then
		return
	elseif not (share > 0 and share < 1) then -- broken, or back again
		MineBar.hide()
		return
	end
	local on = board
	if not on or not on.gui.Parent then
		on, drawn = build(), nil
		board = on
	end
	local key = `{profile.pickaxe}|{UiScreen.view().scale}`
	if key ~= drawn then
		if not draw(on, node, profile) then
			return
		end
		drawn = key
	end
	on.bar.set(share)
	on.gui.Enabled = true
	tellHard(node, profile)
end

-- Ends the bar when the player has stopped, or is out of reach.
local function watch()
	local node, character = target, Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if node and root and os.clock() - struckAt < KEEP and MineRules.distance(node, root.Position) <= Catalog.constants.mineRange then
		task.delay(LOOK, watch)
		return
	end
	watching = false
	MineBar.hide()
end

-- The own pickaxe has landed on this node. The bar comes with the server's answer: a hit it refuses shows none.
function MineBar.struck(node: BasePart)
	struckAt = os.clock()
	if node ~= target then
		MineBar.hide()
		target = node
		table.insert(links, node:GetAttributeChangedSignal("HealthFraction"):Connect(function()
			show(node, node:GetAttribute("HealthFraction"))
		end))
		table.insert(links, node.Destroying:Connect(MineBar.hide))
	end
	if not watching then
		watching = true
		task.delay(LOOK, watch)
	end
end

function MineBar.start()
	Remotes.event("MineHealth").OnClientEvent:Connect(show) -- of a node that each visitor has for themselves
end

return MineBar

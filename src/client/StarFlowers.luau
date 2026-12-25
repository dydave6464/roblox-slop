-- The glass flowers of the Star Garden (Celestial Planet; RegionsCelestial builds them shut). They open while
-- somebody stands near and shut again behind them, on this client only: the petals turn on their hinges, all of a
-- flower in one call, and only while something changes.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Sounds = require(script.Parent.Sounds)

local SEEN = 240 -- studs from the camera at which a flower moves
local LOOK = 0.2 -- seconds between two looks at who is near
local SPEED = 0.9 -- of the whole way, in a second
local CHIME_AGAIN = 4

local StarFlowers = {}

type Petal = { part: BasePart, hinge: CFrame, rest: CFrame, shut: number, open: number }
type Flower = { at: Vector3, near: number, least: number, pitch: number, petals: { Petal }, parts: { BasePart }, now: number, goal: number, rungAt: number }

local flowers: { [Instance]: Flower } = {}
local lastLook = -math.huge

-- How far a flower opens, `least` to 1, for somebody `distance` studs away: whole within `near`.
function StarFlowers.goal(distance: number, near: number, least: number): number
	return math.clamp(1 - (distance - near) / (near * 0.6), least, 1)
end

local function read(model: any): Flower?
	local heart = model.PrimaryPart
	if not heart then
		return nil
	end
	local base: CFrame = heart.CFrame
	local petals, parts = {}, {}
	for _, child in model:GetChildren() do
		if child.Name == "Petal" then
			local hinge = base * CFrame.new(0, child:GetAttribute("Lift"), 0) * CFrame.Angles(0, child:GetAttribute("Turn"), 0) * CFrame.new(0, 0, -child:GetAttribute("Room"))
			local shut = child:GetAttribute("Shut")
			table.insert(parts, child)
			table.insert(petals, {
				part = child,
				hinge = hinge,
				rest = (hinge * CFrame.Angles(shut, 0, 0)):Inverse() * child.CFrame,
				shut = shut,
				open = child:GetAttribute("Open"),
			})
		end
	end
	return {
		at = base.Position,
		near = model:GetAttribute("Near") or 30,
		least = model:GetAttribute("Rest") or 0,
		pitch = model:GetAttribute("Pitch") or 1,
		petals = petals,
		parts = parts,
		now = 0,
		goal = 0,
		rungAt = -math.huge,
	}
end

local function turn(flower: Flower)
	local s = flower.now * flower.now * (3 - 2 * flower.now) -- starts and stops softly
	local frames = table.create(#flower.petals)
	for i, petal in flower.petals do
		frames[i] = petal.hinge * CFrame.Angles(petal.shut - (petal.shut + petal.open) * s, 0, 0) * petal.rest
	end
	workspace:BulkMoveTo(flower.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function look(now: number)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position
	local people = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			table.insert(people, root.Position)
		end
	end
	for _, flower in flowers do
		if not eye or (flower.at - eye).Magnitude > SEEN then
			flower.goal = flower.now
			continue
		end
		local nearest = math.huge
		for _, at in people do
			nearest = math.min(nearest, (at - flower.at).Magnitude)
		end
		local goal = StarFlowers.goal(nearest, flower.near, flower.least)
		if goal == 1 and flower.goal < 1 and now - flower.rungAt > CHIME_AGAIN then
			flower.rungAt = now
			Sounds.playAt("tree_chime", flower.at, { speed = flower.pitch })
		end
		flower.goal = goal
	end
end

local function step(dt: number)
	if next(flowers) == nil then
		return
	end
	local now = os.clock()
	if now - lastLook >= LOOK then
		lastLook = now
		look(now)
	end
	for _, flower in flowers do
		if flower.now ~= flower.goal then
			local way = flower.goal - flower.now
			flower.now = if math.abs(way) <= SPEED * dt then flower.goal else flower.now + math.sign(way) * SPEED * dt
			turn(flower)
		end
	end
end

function StarFlowers.start()
	local function add(model: Instance)
		task.defer(function() -- its attributes and all of its parts are there
			if model:IsDescendantOf(workspace) and not flowers[model] then
				flowers[model] = read(model)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("StarFlower"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("StarFlower"):Connect(function(model)
		flowers[model] = nil
	end)
	for _, model in CollectionService:GetTagged("StarFlower") do
		add(model)
	end
	RunService.Heartbeat:Connect(step)
end

return StarFlowers

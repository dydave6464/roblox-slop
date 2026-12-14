-- Walks the robots around their lands. Only for looks, so every device does it alone:
-- two players can see the same robot in different places, and the game doesn't depend on it.
-- It only changes "Home" and "Moving" of a robot; RobotMotion moves its parts.
-- The robot next to its owner stops and gets the attribute "Focus"; RobotMenu shows its buttons.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Roam = require(Shared:WaitForChild("Roam"))
local Moves = Shared:WaitForChild("Moves")

local SEE = 400 -- studs from the camera to the land's middle; robots further away stand still
local NEAR = 14 -- studs between the player and the robot's side
local KEEP = 4 -- studs more before the robot walks on, so it doesn't start and stop
local TURN = 5 -- how fast robots turn round
local FALL, LOOK = 0.7, 4 -- seconds: a robot out of the sky falls, and then stands still to be seen
local OTHERS = 6 -- studs a second, for robots that fly or spin on the spot

local player = Players.LocalPlayer
local random = Random.new()
local lands = {} -- land id -> { model -> robot }
local focus -- the model next to the player

-- The cores that hatch on a land: robots walk around them
local function coresOn(landId)
	local list = {}
	for _, core in CollectionService:GetTagged("Hatching") do
		if core:GetAttribute("LandId") == landId and core:IsDescendantOf(workspace) then
			table.insert(list, { position = core:GetAttribute("Spot"), radius = core:GetAttribute("Radius") })
		end
	end
	return list
end

-- How fast a robot walks, so that its feet don't slide, and which way it walks compared
-- with where it looks: a crab walks sideways
local function gait(model)
	local data = Moves:FindFirstChild((string.match(model:GetAttribute("RobotId"), "^[^:]+"))) -- "thunderam:laser" moves like "thunderam"
	local move = data and HttpService:JSONDecode(data.Value)
	local go = move and move.go or { 0, 0 }
	local length = math.sqrt(go[1] ^ 2 + go[2] ^ 2)
	if length == 0 then
		return OTHERS, 0
	end
	return length * (model:GetAttribute("Scale") or 1) / (move.frames / move.fps), math.atan2(go[1], go[2])
end

local function remove(model)
	for landId, robots in lands do
		robots[model] = nil
		if not next(robots) then
			lands[landId] = nil
		end
	end
	if focus == model then
		focus = nil
	end
end

local function add(model)
	local landId = model:GetAttribute("LandId")
	if not landId or not model:IsDescendantOf(workspace) then
		return
	end
	local robots = lands[landId] or {}
	lands[landId] = robots
	local others = coresOn(landId)
	for _, robot in robots do
		table.insert(others, robot)
	end
	local radius = model:GetAttribute("Radius")
	local speed, sideways = gait(model)
	local at = model:GetAttribute("From") or Roam.place(Roam.Land, others, radius, random) or Vector2.zero
	local robot = Roam.new(at, radius, speed)
	robot.frame, robot.sideways, robot.angle = model:GetAttribute("LandFrame"), sideways, nil
	local drop = model:GetAttribute("Drop")
	if drop then
		robot.drop, robot.born, robot.rest = drop, os.clock(), LOOK
	end
	robots[model] = robot
end

CollectionService:GetInstanceAddedSignal("Roams"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Roams"):Connect(remove)
for _, model in CollectionService:GetTagged("Roams") do
	add(model)
end

-- The robot of the player's own land that is closest, if it is close enough
local function findFocus()
	local robots = lands[player:GetAttribute("LandId")]
	local root = player.Character and player.Character.PrimaryPart
	if not robots or not root or player:GetAttribute("Carrying") then
		return nil
	end
	local best, bestDistance
	for model, robot in robots do
		local here = robot.frame:PointToObjectSpace(root.Position)
		local distance = (Vector2.new(here.X, here.Z) - robot.position).Magnitude - robot.radius
		if model == focus then
			distance -= KEEP
		end
		if math.abs(here.Y) < 30 and distance < NEAR and (not best or distance < bestDistance) then
			best, bestDistance = model, distance
		end
	end
	return best
end

RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local now = findFocus()
	if now ~= focus then
		if focus then
			focus:SetAttribute("Focus", nil)
		end
		focus = now
		if focus then
			focus:SetAttribute("Focus", true)
		end
	end

	local eye = workspace.CurrentCamera.CFrame.Position
	for landId, robots in lands do
		local others = coresOn(landId)
		for _, robot in robots do
			table.insert(others, robot)
		end
		for model, robot in robots do
			if robot.angle and (robot.frame.Position - eye).Magnitude > SEE then
				break
			end
			local want
			if model == focus then
				local root = player.Character and player.Character.PrimaryPart
				local here = root and robot.frame:PointToObjectSpace(root.Position)
				local to = here and Vector2.new(here.X, here.Z) - robot.position
				robot.moving = false
				want = if to and to.Magnitude > 1 then math.atan2(-to.X, -to.Y) else robot.angle
			else
				Roam.step(Roam.Land, robot, others, dt, random)
				want = if robot.moving then math.atan2(-robot.direction.X, -robot.direction.Y) + robot.sideways else robot.angle
			end
			want = want or math.atan2(-robot.direction.X, -robot.direction.Y)
			robot.angle = robot.angle or want
			local turn = (want - robot.angle + math.pi) % (2 * math.pi) - math.pi
			robot.angle += turn * math.min(1, TURN * dt)
			local high = 0
			if robot.drop then
				high = robot.drop * math.max(0, 1 - ((os.clock() - robot.born) / FALL) ^ 2)
				robot.drop = if high > 0 then robot.drop else nil
			end
			model:SetAttribute("Home", robot.frame * CFrame.new(robot.position.X, high, robot.position.Y) * CFrame.Angles(0, robot.angle, 0))
			if model:GetAttribute("Moving") ~= robot.moving then
				model:SetAttribute("Moving", robot.moving)
			end
		end
	end
end)

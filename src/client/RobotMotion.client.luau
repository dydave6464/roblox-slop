-- Moves the parts of the robots near the player. Only for looks, so it runs on each player's
-- own device. It handles every model tagged "Robot" and reads these attributes:
--   RobotId, Home (a CFrame: where its feet are and which way it looks)
--   Style = "fight": jumps at a guard.  Moving = false: rests.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Motion = require(Shared:WaitForChild("Motion"))
local Moves = Shared:WaitForChild("Moves")
local NEAR, SEE = 120, 400 -- studs; robots further than NEAR move less smoothly, after SEE they stand still
local SETTLE = 0.35 -- seconds to stop or start walking

local designs = {} -- robot id and size -> loaded movement
local function design(id, scale)
	local key = id .. scale
	if designs[key] == nil then
		local data = Moves:FindFirstChild(id)
		designs[key] = data and Motion.load(HttpService:JSONDecode(data.Value), scale) or false
	end
	return designs[key]
end

local robots = {} -- model -> { design, meshes, parts, clock, weight }, or false until it has loaded

local function build(model)
	local id = model:GetAttribute("RobotId")
	local movement = id and design(id, model:GetAttribute("Scale") or 1)
	if not movement then
		return false
	end
	local meshes, parts, rests = {}, {}, {}
	for name, rest in movement.rest do
		local mesh = model:FindFirstChild(name)
		if not mesh then
			return false
		end
		table.insert(meshes, mesh)
		table.insert(parts, movement.partOf[name])
		table.insert(rests, rest)
	end
	-- Different starting points, so they don't all move together
	return { design = movement, meshes = meshes, parts = parts, rests = rests, clock = math.random() * 10, weight = 1 }
end

local function add(model)
	if model:IsDescendantOf(workspace) then
		robots[model] = robots[model] or false
	end
end
CollectionService:GetInstanceAddedSignal("Robot"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Robot"):Connect(function(model)
	robots[model] = nil
end)
for _, model in CollectionService:GetTagged("Robot") do
	add(model)
end

local frame = 0
RunService.Heartbeat:Connect(function(dt)
	frame += 1
	local eye, now = workspace.CurrentCamera.CFrame.Position, os.clock()
	local moved, places = {}, {}
	for model, robot in robots do
		local home = model:GetAttribute("Home")
		if not home then
			continue
		end
		local far = (home.Position - eye).Magnitude
		if robot and far > SEE then
			continue
		end
		if not robot then
			robot = build(model)
			robots[model] = robot
			if not robot then
				continue
			end
		end

		local resting = model:GetAttribute("Moving") == false
		local stands = Motion.rests(robot.design.kind)
		robot.weight = math.clamp(robot.weight + (if resting and stands then -dt else dt) / SETTLE, 0, 1)
		robot.clock += if resting and not stands then dt * 0.5 else dt
		if far > NEAR and frame % 3 ~= 0 then
			continue
		end

		local root = if model:GetAttribute("Style") == "fight" then home * Motion.fight(now) else home
		local at = {}
		for i, mesh in robot.meshes do
			local part = robot.parts[i]
			at[part] = at[part] or root * Motion.at(robot.design, part, robot.clock, robot.weight)
			table.insert(moved, mesh)
			table.insert(places, at[part] * robot.rests[i])
		end
		if model.PrimaryPart then
			table.insert(moved, model.PrimaryPart)
			table.insert(places, root)
		end
	end
	workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
end)

-- Moves the parts of the guards. Only for looks, so it runs on each player's own device.
-- The server moves the invisible root of a model tagged "Guard" and sets its attribute State:
--   "sleep", "chase" (runs, as fast as the root moves), "fight" or "down" (knocked out).
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Motion = require(Shared:WaitForChild("Motion"))
local Moves = Shared:WaitForChild("Moves")
local SEE = 900 -- studs
local WAKE = 0.25 -- seconds to get up or lie down

local movements = {} -- name -> loaded movement and how fast it walks
local function movement(name, scale)
	if not movements[name] then
		local value = Moves:FindFirstChild(name)
		if not value then
			return nil
		end
		local data = HttpService:JSONDecode(value.Value)
		local loaded = Motion.load(data, scale)
		loaded.speed = data.go[2] * scale / (data.frames / data.fps)
		movements[name] = loaded
	end
	return movements[name]
end

local guards = {} -- model -> { sleep, chase, meshes, parts, rests, feet, clock, awake, speed, last }, or false

local function build(model)
	local id, scale = model:GetAttribute("GuardId"), model:GetAttribute("Scale")
	local chase, sleep = movement(id, scale), movement(id .. "-sleep", scale)
	if not chase or not sleep or not model.PrimaryPart then
		return false
	end
	local guard = {
		chase = chase, sleep = sleep, meshes = {}, parts = {}, rests = {},
		feet = CFrame.new(0, -model:GetAttribute("RootHeight"), 0),
		clock = 0, awake = 0, speed = 0, last = model.PrimaryPart.Position,
	}
	for name, rest in chase.rest do
		local mesh = model:FindFirstChild(name)
		if not mesh then
			return false
		end
		table.insert(guard.meshes, mesh)
		table.insert(guard.parts, chase.partOf[name])
		table.insert(guard.rests, rest)
	end
	return guard
end

local function add(model)
	guards[model] = guards[model] or false
end
CollectionService:GetInstanceAddedSignal("Guard"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Guard"):Connect(function(model)
	guards[model] = nil
end)
for _, model in CollectionService:GetTagged("Guard") do
	add(model)
end

RunService.Heartbeat:Connect(function(dt)
	local eye = workspace.CurrentCamera.CFrame.Position
	local breath = workspace:GetServerTimeNow() -- the same for a sleeping guard and its chaser
	local moved, places = {}, {}
	for model, guard in guards do
		if not guard then
			guard = build(model)
			guards[model] = guard
			if not guard then
				continue
			end
		end
		local root = model.PrimaryPart
		if not root or (root.Position - eye).Magnitude > SEE then
			continue
		end

		local state = model:GetAttribute("State")
		local up = state == "chase" or state == "fight"
		guard.awake = math.clamp(guard.awake + (if up then dt else -dt) / WAKE, 0, 1)
		local step = ((root.Position - guard.last) * Vector3.new(1, 0, 1)).Magnitude / math.max(dt, 1e-3)
		guard.last = root.Position
		guard.speed += (step - guard.speed) * math.min(dt * 8, 1)
		-- The legs keep up with the ground; in a fight it stamps on the spot
		guard.clock += dt * (if state == "fight" then 0.9 else math.clamp(guard.speed / guard.chase.speed, 0, 2.6))

		local feet, at = root.CFrame * guard.feet, {}
		for i, mesh in guard.meshes do
			local part = guard.parts[i]
			at[part] = at[part] or feet * Motion.mix(guard.sleep, guard.chase, part, breath, guard.clock, guard.awake)
			table.insert(moved, mesh)
			table.insert(places, at[part] * guard.rests[i])
		end
	end
	workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
end)

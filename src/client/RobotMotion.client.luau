-- Moves the parts of the robots near the player. Only for looks, so it runs on each player's
-- own device. It handles every model tagged "Robot" and reads these attributes:
--   RobotId, Home (a CFrame: where its feet are and which way it looks)
--   Mutation: a folder RobotLooks adds. Its meshes have a Part they sit on and a Rest (their place),
--     or lie on one of the robot's own meshes: Of.
--   Sleeping = true: lies in its pose from SleepPoses with its eyes shut, breathes, and Z's rise above its head.
--   Moving = false: rests.  Style = "chase": runs after a thief, ChaseSpeed studs a second.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Motion = require(Shared:WaitForChild("Motion"))
local SleepPoses = require(Shared:WaitForChild("SleepPoses"))
local Moves = Shared:WaitForChild("Moves")
local NEAR, SEE = 120, 400 -- studs; robots further than NEAR move less smoothly, after SEE they stand still
local SETTLE = 0.35 -- seconds to stop or start walking
local WAKE = 0.6 -- seconds to get up or lie down
local SIGN = 5 -- studs high and wide, for a robot of size 1: where the Z's are
local ZZZ_SEE = 150 -- studs

-- The sign with the Z's above a sleeping robot. spot: from SleepPoses. Only this player has it.
local function zzzSign(model, spot, scale)
	local at = Instance.new("Attachment")
	at.Name, at.Position = "Zzz", Vector3.new(table.unpack(spot)) * scale
	local sign = Instance.new("BillboardGui")
	sign.Size, sign.SizeOffset = UDim2.fromScale(SIGN * scale, SIGN * scale), Vector2.new(0.15, 0.5) -- its bottom is on the head
	sign.MaxDistance, sign.LightInfluence, sign.Adornee = ZZZ_SEE, 0, at
	local letters = {}
	for i = 1, 3 do
		local letter = Instance.new("TextLabel")
		letter.BackgroundTransparency, letter.AnchorPoint = 1, Vector2.new(0.5, 1)
		letter.Font, letter.Text, letter.TextScaled, letter.TextColor3 = Enum.Font.FredokaOne, "Z", true, Color3.new(1, 1, 1)
		letter.TextStrokeColor3 = Color3.fromHex("1c2b4a")
		letter.Parent = sign
		letters[i] = letter
	end
	sign.Parent = at
	at.Parent = model.PrimaryPart
	return { at = at, sign = sign, letters = letters }
end

local designs = {} -- robot id and size -> loaded movement
local function design(id, scale)
	local key = id .. scale
	if designs[key] == nil then
		local data = Moves:FindFirstChild((string.match(id, "^[^:]+"))) -- "thunderam:laser" moves like "thunderam"
		designs[key] = data and Motion.load(HttpService:JSONDecode(data.Value), scale, SleepPoses[data.Name]) or false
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
	local meshes, parts, rests, sizes = {}, {}, {}, {}
	for name, rest in movement.rest do
		local mesh = model:FindFirstChild(name)
		if not mesh then
			return false
		end
		table.insert(meshes, mesh)
		table.insert(parts, movement.partOf[name])
		table.insert(rests, rest)
	end
	-- What grew on it moves with the part it sits on
	local grown = model:FindFirstChild("Mutation")
	for _, mesh in if grown then grown:GetChildren() else {} do
		table.insert(meshes, mesh)
		local of = mesh:GetAttribute("Of")
		table.insert(parts, if of then movement.partOf[of] else mesh:GetAttribute("Part"))
		table.insert(rests, if of then movement.rest[of] else mesh:GetAttribute("Rest"))
	end
	for i, mesh in meshes do -- it may be breathing in right now, so its own size is remembered
		sizes[i] = mesh:GetAttribute("OwnSize") or mesh.Size
		mesh:SetAttribute("OwnSize", sizes[i])
	end
	-- Different starting points, so they don't all move together
	return { design = movement, meshes = meshes, parts = parts, rests = rests, sizes = sizes, grown = grown, clock = math.random() * 10, eyes = math.random() * 1000, weight = 1 }
end

local function add(model)
	if model:IsDescendantOf(workspace) then
		robots[model] = robots[model] or false
	end
end
CollectionService:GetInstanceAddedSignal("Robot"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Robot"):Connect(function(model)
	local robot = robots[model]
	robots[model] = nil
	if not robot then
		return
	end
	-- It may only be too far away, and come back awake: nothing of its sleep stays behind
	if robot.zzz then
		robot.zzz.at:Destroy()
	end
	for i, mesh in robot.meshes do
		mesh.Size = robot.sizes[i]
		mesh.Color = mesh:GetAttribute("Bright") or mesh.Color
	end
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

		if model:FindFirstChild("Mutation") ~= robot.grown then
			local new = build(model)
			if new then
				robot.meshes, robot.parts, robot.rests, robot.sizes, robot.grown = new.meshes, new.parts, new.rests, new.sizes, new.grown
			end
		end

		local resting = model:GetAttribute("Moving") == false
		local stands = Motion.rests(robot.design.kind)
		robot.weight = math.clamp(robot.weight + (if resting and stands then -dt else dt) / SETTLE, 0, 1)
		robot.clock += if resting and not stands then dt * 0.5 else dt
		local sleeping = model:GetAttribute("Sleeping") == true
		robot.asleep = if robot.asleep then math.clamp(robot.asleep + (if sleeping then dt else -dt) / WAKE, 0, 1) else (if sleeping then 1 else 0)
		if robot.asleep ~= (robot.dimmed or 0) then -- the lights of its eyes go out
			robot.dimmed = robot.asleep
			local dark = if robot.design.lids then 0.7 else 0.95 -- without eyelids they have to look shut
			for _, mesh in robot.meshes do
				if string.match(mesh.Name, "_Glow$") then
					local bright = mesh:GetAttribute("Bright") or mesh.Color
					mesh:SetAttribute("Bright", bright)
					mesh.Color = bright:Lerp(Color3.new(), dark * robot.asleep)
				end
			end
		end
		if far > NEAR and frame % 3 ~= 0 and model:GetAttribute("Style") ~= "chase" then
			continue
		end

		local root = home
		if model:GetAttribute("Style") == "chase" then
			-- The server sends where it is about 20 times a second. Between that it keeps running.
			if robot.sent ~= home then
				robot.sent, robot.sentAt = home, now
			end
			local ahead = math.min(now - robot.sentAt, 0.2) * (model:GetAttribute("ChaseSpeed") or 0)
			local goal = home * CFrame.new(0, 0, -ahead)
			robot.shown = if robot.shown then robot.shown:Lerp(goal, 1 - math.exp(-18 * dt)) else goal
			root = robot.shown
		elseif robot.shown and robot.asleep < 1 then -- back in its nest: turns round while it lies down
			robot.shown, robot.sent = robot.shown:Lerp(home, 1 - math.exp(-8 * dt)), nil
			root = robot.shown
		else
			robot.shown, robot.sent = nil, nil
		end
		local rhythm = now % 10000 + robot.eyes
		local breath = if robot.asleep > 0 then Motion.breath(rhythm) else 0
		local spot = robot.design.zzz
		if robot.asleep == 1 and spot and far < ZZZ_SEE and model.PrimaryPart then
			robot.zzz = robot.zzz or zzzSign(model, spot, robot.design.scale)
			for i, letter in robot.zzz.letters do
				local x, y, size, clear = Motion.zzz(rhythm, i - 1)
				letter.Position, letter.Size = UDim2.fromScale(x, 1 - y), UDim2.fromScale(size, size)
				letter.TextTransparency, letter.TextStrokeTransparency = clear, clear
			end
		elseif robot.zzz then
			robot.zzz.at:Destroy()
			robot.zzz = nil
		end
		local at, closed = {}, Motion.blink(rhythm)
		for i, mesh in robot.meshes do
			local part = robot.parts[i]
			at[part] = at[part] or root * Motion.at(robot.design, part, robot.clock, robot.weight, math.max(closed, robot.asleep), robot.asleep, breath)
			local place, swell = at[part] * robot.rests[i], Motion.swell(robot.design, part, robot.asleep, breath)
			if robot.design.chest[part] and (robot.asleep > 0 or robot.swollen) then
				mesh.Size = robot.sizes[i] * swell
				place = Motion.grow(robot.design, part, place, at[part], swell)
			end
			table.insert(moved, mesh)
			table.insert(places, place)
		end
		robot.swollen = robot.asleep > 0 -- one more time after waking, for its own size
		if model.PrimaryPart then
			table.insert(moved, model.PrimaryPart)
			table.insert(places, root)
		end
	end
	workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
end)

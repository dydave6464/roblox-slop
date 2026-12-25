-- The moving things of the planets' regions, tagged by the server (RegionBuilder): jump geysers, bouncing
-- caps, lifts, slides, swinging bridges, floating shards and trees that ring. All of them move by the server's clock
-- (MoverRules), on this client only, and only while the player is near. A push acts on the own character
-- alone, never on one who flies, and nothing solid ever closes over somebody.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FlightController = require(script.Parent.FlightController)
local Sounds = require(script.Parent.Sounds)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MoverRules = require(Shared:WaitForChild("MoverRules"))

local NEAR = 260 -- studs from the player at which a thing moves
local LOOK = 0.5 -- seconds between two looks at what is near
local AGAIN = 0.6 -- seconds before the same thing pushes again
local CHIME_ROOM = 9 -- studs from a stem that make it ring
local CHIME_AGAIN = 2.5
local CAGE_ROOM = 7 -- under a sinking lift with somebody below it the floor lets them through

local Movers = {}

type Body = { root: BasePart, humanoid: Humanoid }
type Mover = { inst: any, at: Vector3, step: (body: Body?, now: number, dt: number) -> () }

local movers: { [Instance]: Mover } = {}
local near: { Mover } = {}
local lastLook = -math.huge

local function clock(): number
	return workspace:GetServerTimeNow()
end

local function bodyOf(): Body?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or root.Anchored then
		return nil
	end
	return { root = root, humanoid = humanoid } :: any
end

local function feetOf(body: Body): Vector3
	return body.root.Position - Vector3.new(0, body.root.Size.Y / 2 + body.humanoid.HipHeight, 0)
end

-- Throws the body up; `flat`: the way it is carried meanwhile, in studs a second.
local carried: { flat: Vector3, untilTime: number }? = nil
local function throw(body: Body, height: number, flat: Vector3?, seconds: number)
	body.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	local up = MoverRules.launchSpeed(height, workspace.Gravity)
	body.root.AssemblyLinearVelocity = Vector3.new(0, up, 0) + (flat or body.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1))
	carried = if flat then { flat = flat, untilTime = os.clock() + seconds } else nil
end

---------------------------------------------------------------- one of each kind
local function geyser(pool: any): Mover
	local height, every, lasts = pool:GetAttribute("Height"), pool:GetAttribute("Every"), pool:GetAttribute("Lasts")
	local radius, target = pool:GetAttribute("Radius"), pool:GetAttribute("Target")
	local at = pool.Position
	local jet: any = nil
	local last, thrownAt = "", -math.huge
	return { inst = pool, at = at, step = function(body, now)
		local phase, share = MoverRules.geyser(now, every, lasts)
		if phase ~= last then
			last = phase
			if not jet then
				local holder = pool.Parent and pool.Parent:FindFirstChild("Jet")
				jet = holder and holder:FindFirstChild("Jet")
			end
			if jet then
				jet.Rate = if phase == "on" then 70 elseif phase == "warning" then 7 else 0
			end
			if phase == "on" then
				Sounds.playAt("slipstream_whoosh", at)
			end
		end
		pool.Transparency = if phase == "on" then 0 elseif phase == "warning" then 0.45 - 0.35 * share else 0.45
		if phase ~= "on" or not body or FlightController.isFlying() or os.clock() - thrownAt < AGAIN then
			return
		end
		local feet = feetOf(body)
		local off = feet - at
		if off.Y > -3 and off.Y < 6 and off.X * off.X + off.Z * off.Z <= radius * radius then
			thrownAt = os.clock()
			local flat, seconds = nil, 0
			if target then
				seconds = MoverRules.flightTime(height, target.Y - feet.Y, workspace.Gravity)
				flat = (target - feet) * Vector3.new(1, 0, 1) / seconds
			end
			throw(body, height, flat, seconds)
		end
	end }
end

local function bouncer(cap: any): Mover
	local height, size = cap:GetAttribute("Height"), cap.Size
	local thrownAt = -math.huge
	return { inst = cap, at = cap.Position, step = function(body)
		if not body or FlightController.isFlying() or os.clock() - thrownAt < AGAIN then
			return
		end
		local half = size / 2
		local off = cap.CFrame:PointToObjectSpace(feetOf(body))
		local up = cap.CFrame:VectorToObjectSpace(Vector3.yAxis)
		-- inside the cap's box, grown by a stud, on its upper half
		if math.abs(off.X) < half.X + 1 and math.abs(off.Y) < half.Y + 1 and math.abs(off.Z) < half.Z + 1 and off:Dot(up) > 0 and body.root.AssemblyLinearVelocity.Y < 4 then
			thrownAt = os.clock()
			throw(body, height, nil, 0)
			Sounds.playAt("roll", cap.Position)
		end
	end }
end

local function lift(model: any): Mover
	local rise, travel, rest = model:GetAttribute("Rise"), model:GetAttribute("Travel"), model:GetAttribute("Rest")
	local floor = model.PrimaryPart
	local base = model:GetPivot()
	local solid = true
	return { inst = model, at = base.Position + Vector3.new(0, rise / 2, 0), step = function(body, now)
		local height, speed = MoverRules.lift(now, rise, travel, rest)
		model:PivotTo(base + Vector3.new(0, height, 0))
		floor.AssemblyLinearVelocity = Vector3.new(0, speed, 0) -- an anchored part that carries who stands on it
		local under = false
		if body and speed < 0 then
			local off = body.root.Position - (base.Position + Vector3.new(0, height, 0))
			under = off.Y < 0 and off.Y > -CAGE_ROOM and off.X * off.X + off.Z * off.Z < (floor.Size.Y / 2 + 2) ^ 2
		end
		if solid == under then
			solid = not under
			floor.CanCollide = solid
		end
	end }
end

-- A slab that carries down who stands on it. It has its velocity from the server, but that may be missing once the slab was
-- streamed in.
local function slide(slab: any): Mover
	local velocity = slab.CFrame.LookVector * slab:GetAttribute("Speed")
	return { inst = slab, at = slab.Position, step = function()
		slab.AssemblyLinearVelocity = velocity
	end }
end

local function bridge(model: any): Mover
	local planks, middle, count = {}, Vector3.zero, 0
	for _, plank in model:GetChildren() do
		if plank:IsA("BasePart") then
			table.insert(planks, { part = plank, rest = plank.CFrame, along = plank:GetAttribute("Along") or 0 })
			middle += plank.Position
			count += 1
		end
	end
	return { inst = model, at = middle / math.max(count, 1), step = function(body, now)
		local feet = if body then feetOf(body) else nil
		for _, plank in planks do
			local weight = 0
			if feet then
				local off = feet - plank.rest.Position
				if math.abs(off.Y) < 4 then
					weight = math.clamp(1 - Vector3.new(off.X, 0, off.Z).Magnitude / 10, 0, 1)
				end
			end
			local side, down, roll = MoverRules.sway(now, plank.along, weight)
			plank.part.CFrame = plank.rest * CFrame.new(side, -down, 0) * CFrame.Angles(0, 0, roll)
		end
	end }
end

local function floater(model: any): Mover?
	while not model.PrimaryPart do -- without it the pivot is another
		task.wait(LOOK)
		if not model:IsDescendantOf(workspace) then
			return nil
		end
	end
	local rise, seconds = model:GetAttribute("Rise"), model:GetAttribute("Seconds")
	local base = model:GetPivot()
	return { inst = model, at = base.Position, step = function(_, now)
		local s = now / seconds * math.pi * 2
		model:PivotTo(CFrame.new(0, math.sin(s) * rise, 0) * base * CFrame.Angles(0, math.sin(s * 0.5) * 0.25, 0))
	end }
end

local function chime(stem: any): Mover
	local pitch, rungAt = stem:GetAttribute("Pitch") or 1, -math.huge
	local wide, high = math.min(stem.Size.X, stem.Size.Y, stem.Size.Z), math.max(stem.Size.X, stem.Size.Y, stem.Size.Z)
	return { inst = stem, at = stem.Position, step = function(body)
		if body and os.clock() - rungAt > CHIME_AGAIN then
			local off = (body.root.Position - stem.Position) * Vector3.new(1, 0, 1)
			if off.Magnitude < CHIME_ROOM + wide / 2 and math.abs(body.root.Position.Y - stem.Position.Y) < high / 2 + 10 then
				rungAt = os.clock()
				Sounds.playAt("tree_chime", stem.Position, { speed = pitch })
			end
		end
	end }
end

local KINDS = { Geyser = geyser, Bouncer = bouncer, Lift = lift, Slide = slide, SwingBridge = bridge, Floater = floater, Chime = chime }
Movers.KINDS = KINDS

---------------------------------------------------------------- running
local function step(dt: number)
	local now = os.clock()
	if now - lastLook >= LOOK then
		lastLook = now
		table.clear(near)
		local camera = workspace.CurrentCamera
		local eye = camera and camera.CFrame.Position
		for _, mover in movers do
			if eye and (mover.at - eye).Magnitude < NEAR then
				table.insert(near, mover)
			end
		end
	end
	if #near == 0 and not carried then
		return
	end
	local body, time = bodyOf(), clock()
	for _, mover in near do
		if mover.inst.Parent then
			mover.step(body, time, dt)
		end
	end
	if carried then
		-- until they come down; who starts to fly or was put somewhere else steers themselves
		if not body or now > carried.untilTime or FlightController.isFlying() or body.humanoid.FloorMaterial ~= Enum.Material.Air and now > carried.untilTime - 0.5 then
			carried = nil
		else
			local v = body.root.AssemblyLinearVelocity
			body.root.AssemblyLinearVelocity = Vector3.new(carried.flat.X, v.Y, carried.flat.Z)
		end
	end
end

function Movers.start()
	for tag, make in KINDS do
		local function add(inst: Instance)
			task.defer(function() -- its attributes and, of an atomic model, all of its parts are there
				if inst:IsDescendantOf(workspace) and not movers[inst] then
					local ok, mover = pcall(make, inst)
					if ok then
						movers[inst] = mover
					else
						warn("Movers: " .. tag .. ": " .. tostring(mover))
					end
				end
			end)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			movers[inst] = nil
			lastLook = -math.huge
		end)
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
	end
	RunService.PreSimulation:Connect(step)
end

return Movers

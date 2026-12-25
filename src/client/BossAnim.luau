-- Moves our own boss and merchant models: looks only. The server moves a boss's Root; here its
-- joints (Motor6D C0, on this client only) are posed. The merchant is anchored by the world, so
-- its parts are placed directly. A model without the rig (the hand-built one) is left alone.
-- A guardian off screen is not posed, and on touch devices it idles and walks at half rate.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BossRig = require(Shared:WaitForChild("BossRig"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local LeviathanRules = require(Shared:WaitForChild("LeviathanRules"))

local C = Catalog.constants

local BOSS_SIGHT = 600
local MERCHANT_SIGHT = 120
local SCAN = 0.4
local STAGGER_AT = { 0.5, 0.2 }

local BossAnim = {}

local rigs = {} -- [model] = rig, only the ones in sight
local fights = {} -- [planetId] = { state, fraction, roarAt, staggerAt, attack }
local connection = nil

local function fight(planetId)
	local f = fights[planetId]
	if not f then
		f = {}
		fights[planetId] = f
	end
	return f
end

local function gone(joint)
	return not joint.motor.Parent or not joint.part1.Parent or not joint.part0.Parent
end

-- Picks up the model's joints; called again while some are missing (they may still be arriving).
local function collect(rig)
	for _, d in rig.model:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 and not rig.joints[d.Part1.Name] then
			rig.joints[d.Part1.Name] = { motor = d, c0 = d.C0, c1 = d.C1, part0 = d.Part0, part1 = d.Part1 }
			rig.count += 1
		end
	end
end

local function place(rig, joint, offset)
	if gone(joint) then
		return -- broken apart or streamed out
	end
	if rig.anchored then
		joint.part1.CFrame = joint.part0.CFrame * joint.c0 * offset * joint.c1:Inverse()
	else
		joint.motor.C0 = joint.c0 * offset
	end
end

local function apply(rig, pose)
	local height = rig.data.height
	for _, info in rig.data.joints do -- parents first
		local joint = rig.joints[info.name]
		if joint then
			local p = pose[info.name]
			local offset = CFrame.identity
			if p then
				offset = CFrame.new((p.px or 0) * height, (p.py or 0) * height, (p.pz or 0) * height)
					* CFrame.Angles(math.rad(p.rx or 0), math.rad(p.ry or 0), math.rad(p.rz or 0))
			end
			place(rig, joint, offset)
		end
	end
end

-- Lets go of joints that streamed out. The same ones can come back: left bent, that would be
-- recorded as their rest then.
local function dropGone(rig)
	for name, joint in rig.joints do
		if gone(joint) then
			if not rig.anchored then
				joint.motor.C0 = joint.c0
			end
			rig.joints[name] = nil
			rig.count -= 1
		end
	end
end

local function toRest(rig)
	dropGone(rig)
	apply(rig, {})
end

local function bossPose(rig, dt, clock)
	local root = rig.model.PrimaryPart or rig.model:FindFirstChild("Root")
	local position = root and root.Position or rig.position
	local moved = if rig.position and position then (position - rig.position).Magnitude else 0
	rig.position = position
	-- the Root arrives in network steps: smooth the speed before reading it
	rig.speed += (math.min(moved / math.max(dt, 1 / 240), 30) - rig.speed) * math.min(dt * 5, 1)
	rig.phase += rig.speed * dt / (rig.data.height * 0.33) * 2 * math.pi

	local moves = BossRig.moves(rig.kind)
	local pose = BossRig.blend(
		moves.breathe(clock, rig.data.breath),
		moves.walk(rig.phase, 1, rig.kind),
		math.clamp(rig.speed / 8, 0, 1)
	)
	local f = fights[rig.planetId]
	if not f then
		return BossRig.plant(pose, rig.kind), false
	end
	local busy = false -- an attack, the roar or a stagger is showing
	local attack = f.attack
	if attack then
		local u = workspace:GetServerTimeNow() - attack.landsAt
		local struck, weight = BossRig.attack(attack.kind, u, attack.warning, attack.zones)
		if struck then
			pose = BossRig.blend(pose, struck, weight)
			busy = true
		elseif u > 0 then
			f.attack = nil
		end
	end
	if f.roarAt then
		local roar, weight = moves.roar(clock - f.roarAt)
		if roar then
			pose = BossRig.blend(pose, roar, weight)
			busy = true
		end
	end
	if f.staggerAt then
		local hit, weight = moves.stagger(clock - f.staggerAt)
		if hit then
			pose = BossRig.add(pose, hit, weight)
			busy = true
		end
	end
	return BossRig.plant(pose, rig.kind), busy
end

-- Whether any of the guardian can be in the picture: a generous ball round its body against the
-- camera's view, so that it is posed again before an arm could show.
local function onScreen(rig)
	local camera = workspace.CurrentCamera
	if not camera or not rig.position then
		return true
	end
	local at = camera.CFrame:PointToObjectSpace(rig.position)
	local radius = rig.data.reach or rig.data.height
	local depth = -at.Z
	if depth < -radius then
		return false
	end
	local tall = math.tan(math.rad(camera.FieldOfView) / 2)
	local wide = tall * camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
	return math.abs(at.X) - depth * wide <= radius * math.sqrt(1 + wide * wide)
		and math.abs(at.Y) - depth * tall <= radius * math.sqrt(1 + tall * tall)
end

local frame = 0
local function step(dt)
	local clock = os.clock()
	frame += 1
	-- every other frame is plenty for a slow movement on a phone
	local skip = UserInputService.TouchEnabled and frame % 2 == 1
	for model, rig in rigs do
		if not model.Parent then
			toRest(rig) -- streamed out, perhaps
			rigs[model] = nil
		elseif rig.held then
			continue
		elseif rig.kind == "alien_merchant" then
			if not skip then
				apply(rig, BossRig.plant(BossRig.merchant(clock + rig.seed), rig.kind))
			end
		else
			local pose, busy = bossPose(rig, dt, clock) -- always: it follows the speed and the clocks
			if (busy or not skip) and onScreen(rig) then
				apply(rig, pose)
			end
		end
	end
end

local function candidates()
	local list = {}
	local function guardian(planetId, kind)
		local model = kind and workspace:FindFirstChild("Guardian_" .. planetId)
		-- one that has burst (BossBurst) is only waiting to be removed
		if model and model:IsA("Model") and BossRig.models[kind] and not model:GetAttribute("Burst") then
			table.insert(list, { model = model, kind = kind, planetId = planetId, sight = BOSS_SIGHT })
		end
	end
	for planetId, planet in Catalog.planets do
		guardian(planetId, planet.boss)
	end
	guardian(LeviathanRules.PLACE, LeviathanRules.ID)
	-- "Alien" says only that one of them stands there (the Nomad's ship); a "Merchant" also buys minerals
	for _, tag in { "Merchant", "Alien" } do
		for _, stall in CollectionService:GetTagged(tag) do
			local model = stall:FindFirstChild("alien_merchant")
			if model and model:IsA("Model") then
				table.insert(list, { model = model, kind = "alien_merchant", sight = MERCHANT_SIGHT })
			end
		end
	end
	return list
end

-- Which models are in sight; the per-frame work is connected only while there are any.
local function scan()
	local camera = workspace.CurrentCamera
	local seen = {}
	if camera and not GuiService.ReducedMotionEnabled then
		for _, found in candidates() do
			local model = found.model
			if (model:GetPivot().Position - camera.CFrame.Position).Magnitude <= found.sight then
				local rig = rigs[model] or {
					model = model,
					kind = found.kind,
					planetId = found.planetId,
					data = BossRig.models[found.kind],
					anchored = found.kind == "alien_merchant",
					joints = {},
					count = 0,
					speed = 0,
					phase = 0,
					seed = math.random() * 20,
				}
				dropGone(rig)
				if rig.count < #rig.data.joints then
					collect(rig)
				end
				if rig.count > 0 then
					rigs[model] = rig
					seen[model] = true
				end
			end
		end
	end
	for model, rig in rigs do
		if not seen[model] then
			-- back to rest, but not a defeated one: its burst starts from this pose, and either the
			-- mark or the state may arrive first
			if not rig.held and not model:GetAttribute("Burst") then
				toRest(rig)
			end
			rigs[model] = nil
		end
	end
	if next(rigs) and not connection then
		connection = RunService.PreSimulation:Connect(step)
	elseif not next(rigs) and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function onBossState(s)
	if type(s) ~= "table" or type(s.planetId) ~= "string" then
		return
	end
	local f = fight(s.planetId)
	local active = s.state == "active"
	local fraction = nil
	if active and type(s.health) == "number" and type(s.maxHealth) == "number" and s.maxHealth > 0 then
		fraction = s.health / s.maxHealth
	end
	if active and f.state and f.state ~= "active" then
		f.roarAt = os.clock() -- only one seen arriving, not one already out when this player joins
		f.passed = {}
		scan() -- do not miss the start of the roar
	elseif fraction and f.fraction then
		f.passed = f.passed or {}
		for _, at in STAGGER_AT do
			-- once a fight each: a new contributor raises the maximum and can lift the fraction again
			if not f.passed[at] and f.fraction > at and fraction <= at then
				f.passed[at] = true
				f.staggerAt = os.clock()
			end
		end
	end
	if not active then
		f.attack, f.roarAt, f.staggerAt, f.passed = nil, nil, nil, nil
	end
	f.state, f.fraction = s.state, fraction
	-- defeated or gone: the pose of the moment is kept, for the burst starts from it (BossBurst) and
	-- may be noticed after this
	for _, rig in rigs do
		if rig.planetId == s.planetId then
			rig.held = not active
		end
	end
end

local function onBossAttack(attack)
	if type(attack) ~= "table" or type(attack.planetId) ~= "string" or type(attack.landsAt) ~= "number" then
		return
	end
	fight(attack.planetId).attack = {
		kind = attack.kind,
		landsAt = attack.landsAt,
		zones = attack.zones,
		warning = if type(attack.warning) == "number" then attack.warning else C.telegraphSeconds,
	}
end

function BossAnim.start()
	Remotes.event("BossState").OnClientEvent:Connect(onBossState)
	Remotes.event("BossAttack").OnClientEvent:Connect(onBossAttack)
	task.spawn(function()
		local ok, list = pcall(function()
			return Remotes.ask("GetBossStates") -- BossFx asks at the same moment
		end)
		if ok and type(list) == "table" then
			for _, s in list do
				if type(s) == "table" and type(s.planetId) == "string" and not fight(s.planetId).state then
					onBossState(s)
				end
			end
		end
	end)
	task.spawn(function()
		while Players.LocalPlayer.Parent do
			scan()
			task.wait(SCAN)
		end
	end)
end

return BossAnim

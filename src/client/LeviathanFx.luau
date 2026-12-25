-- What one sees of the Rift Leviathan's attacks besides the marks on the floor (BossFx) and its body (BossAnim): the
-- shards that fall into their circles and the beam from its mouth. It also remembers the attack that is on, for
-- the guns: where a shot can hit moves with it, as on the server.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local LeviathanRig = require(Shared:WaitForChild("LeviathanRig"))
local LeviathanRules = require(Shared:WaitForChild("LeviathanRules"))

local COLOR = Color3.fromRGB(206, 92, 255)
local FALL, HEIGHT = 0.45, 120 -- seconds a shard falls, studs it comes from
local STANDS, FADES = 0.35, 0.3 -- seconds it stays in the floor, and fades
local SHARD = Vector3.new(5, 24, 5)
local MOUTH = { 0, 70, 72 } -- on the Head, at rest
local FLOOR_AT = 0.45 -- the beam meets the floor at this part of the way the light goes

local LeviathanFx = {}

local attack: any = nil
local effects: { { parts: { BasePart }, step: (now: number) -> boolean } } = {}
local connection: RBXScriptConnection? = nil
local ballsAt, balls = -1, {}

-- { { pos, hitRadius, joint } } in the world, as the server has them.
function LeviathanFx.balls(): { { pos: Vector3, hitRadius: number, joint: string } }
	local now = workspace:GetServerTimeNow()
	if now ~= ballsAt then
		ballsAt, balls = now, {}
		for i, ball in LeviathanRig.balls(attack, now) do
			balls[i] = { pos = Vector3.new(ball.x, ball.y, ball.z), hitRadius = ball.radius, joint = ball.joint }
		end
	end
	return balls
end

---------------------------------------------------------------- effects
local function stopAll()
	for _, effect in effects do
		for _, part in effect.parts do
			part:Destroy()
		end
	end
	table.clear(effects)
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

local function step()
	local now = workspace:GetServerTimeNow()
	for i = #effects, 1, -1 do
		local effect = effects[i]
		if effect.step(now) then
			for _, part in effect.parts do
				part:Destroy()
			end
			table.remove(effects, i)
		end
	end
	if #effects == 0 then
		stopAll()
	end
end

local function add(parts: { BasePart }, stepOf: (now: number) -> boolean)
	table.insert(effects, { parts = parts, step = stepOf })
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

local function light(name: string, size: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.Neon
	part.Color = COLOR
	part.Size = size
	part.Transparency = 1
	part.Parent = workspace
	return part
end

-- Down into the middle of its circle just as that lands, leaning a little, each another way.
local function shard(center: Vector3, landsAt: number, i: number)
	local part = light("RiftShard", SHARD)
	local lean = CFrame.Angles(0.25 * math.sin(i * 2.4), i, 0.25 * math.cos(i * 2.4))
	add({ part }, function(now)
		local since = now - landsAt
		if since < -FALL then
			return false
		end
		local up = if since >= 0 or GuiService.ReducedMotionEnabled then 0 else (1 - ((since + FALL) / FALL) ^ 2) * HEIGHT
		if since < 0 and GuiService.ReducedMotionEnabled then
			return false
		end
		part.CFrame = CFrame.new(center + Vector3.new(0, SHARD.Y * 0.35 + up, 0)) * lean
		part.Transparency = 0.1 + 0.9 * math.clamp((since - STANDS) / FADES, 0, 1)
		return since >= STANDS + FADES
	end)
end

-- From the open mouth to the floor, along with the light that sweeps over it.
local function beam(on)
	local zone = on.zones[1]
	local part = light("RiftBreath", Vector3.one)
	add({ part }, function(now)
		local since = now - on.landsAt
		if since < 0 then
			return false
		elseif since >= zone.seconds then
			return true
		end
		local pose = LeviathanRig.attacks.rift_breath(since, on.warning, on.zones)
		local at = LeviathanRig.place(pose or {}, "Head", MOUTH)
		local mouth = Vector3.new(LeviathanRig.toWorld(at[1], at[2] - LeviathanRig.FLOOR, at[3]))
		-- turns to its left while the share of the way grows, as in AttackZones.fanShare
		local turn = CFrame.Angles(0, math.rad((since / zone.seconds - 0.5) * zone.angle), 0)
		local goal = zone.from + turn:VectorToWorldSpace((zone.to - zone.from) * FLOOR_AT)
		local wide = 5 + math.sin(now * 60)
		part.Size = Vector3.new(wide, wide, (goal - mouth).Magnitude)
		part.CFrame = CFrame.lookAt((mouth + goal) / 2, goal)
		part.Transparency = 0.2
		return false
	end)
end

---------------------------------------------------------------- news
local function good(on): boolean
	return type(on) == "table" and on.planetId == LeviathanRules.PLACE and type(on.zones) == "table" and type(on.landsAt) == "number" and type(on.warning) == "number"
end

local function onAttack(on)
	if not good(on) then
		return
	end
	attack = { kind = on.kind, zones = on.zones, landsAt = on.landsAt, warning = on.warning }
	if on.kind == "rift_shards" then
		for i, zone in on.zones do
			shard(zone.center, on.landsAt + (zone.after or 0), i)
		end
	elseif on.kind == "rift_breath" and on.zones[1] then
		beam(attack)
	end
end

function LeviathanFx.start()
	Remotes.event("BossAttack").OnClientEvent:Connect(onAttack)
	Remotes.event("BossState").OnClientEvent:Connect(function(s)
		if type(s) == "table" and s.planetId == LeviathanRules.PLACE and s.state ~= "active" then
			attack = nil
			stopAll()
		end
	end)
end

return LeviathanFx

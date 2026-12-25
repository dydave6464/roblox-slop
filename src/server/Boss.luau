-- Guardian bosses: summoning devices, the boss state machine, the shots of the wing guns
-- (server-simulated projectiles) and rewards. The attacks are in BossAttacks, the bodies in
-- GuardianModels. Who is in a fight is decided in Fights.
-- State per planet: idle -> warning -> active -> cooldown -> idle.
-- A guest is a guardian of no planet, which another module runs (Leviathan): see Boss.addGuest.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BossAttacks = require(script.Parent.BossAttacks)
local Data = require(script.Parent.Data)
local DeviceShares = require(script.Parent.DeviceShares)
local Fights = require(script.Parent.Fights)
local Guard = require(script.Parent.Guard)
local GuardianModels = require(script.Parent.GuardianModels)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Format = require(ReplicatedStorage.Shared.Format)
local GunRules = require(ReplicatedStorage.Shared.GunRules)
local Layout = require(ReplicatedStorage.Shared.Layout)
local Rules = require(ReplicatedStorage.Shared.Rules)

local C = Catalog.constants

local DEPOSIT_RANGE = 20
local BOSS_SPEED = 10
local ATTACK_GAP = 4
local FIRST_ATTACK_DELAY = 3
local BLAST_TOLERANCE = 0.05 -- seconds a shot may come before the gun is ready in the hands
-- seconds a shot may come before it is due: messages arrive unevenly, and an honest one lost is seen.
-- It gains nobody anything for long, see GunRules.mayFire
local RHYTHM_TOLERANCE = 0.15
local HIT_INTERVAL = 0.1 -- seconds between two reports of hits to the shooter
local STATE_INTERVAL = 0.2
local FIGHTS_FOR = 30 -- seconds after their last hit in which somebody still counts as a fighter
-- Somebody becomes one with so much of its health for one dealt, and a hit so many seconds after their first: longer than
-- one shot of any gun takes.
local FIGHTS_SHARE, FIGHTS_FROM = 0.01, 0.5
local GIVEN_BACK = 5 -- seconds that their first hit may be ago then, to count from it on
local PLANET_MARGIN = 100 -- studs beyond a planet's edge in which its guardian still concerns somebody

local Boss = {}

-- planets[planetId] = state table (see registerDevice)
local planets = {}
local projectiles = {}
local nextShot = {} -- [player] = os.clock() from which the next shot is due, whatever gun it comes from
local hits = {} -- [player] = the hits not yet reported, see countHit
local random = Random.new()

-- Boss looks ------------------------------------------------------------------

-- Each client lets the lights of a guardian come up slowly when it loads the model (BossBurst); the
-- strength to end at stands here, so that nobody has to read a light on its way up.
local function markLights(model)
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			d:SetAttribute("FullBrightness", d.Brightness)
		end
	end
end

local BURST_SECONDS = 2.6 -- until the model is removed

-- A rigged guardian is posed on each client only, and here it stands at rest. So the clients burst
-- it, from the pose they see (client BossBurst). The parts are neither anchored nor cut loose: that
-- would send their place at rest. They are hidden here, so one who loads the model now sees none.
local function burstOnClients(model)
	model:SetAttribute("Burst", workspace:GetServerTimeNow())
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d:SetAttribute("Shown", d.Transparency)
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
	task.delay(BURST_SECONDS, function()
		model:Destroy()
	end)
end

local function breakApart(model, rigged)
	if not model or not model.Parent then
		return
	end
	if rigged then
		burstOnClients(model)
		return
	end
	local root = model:FindFirstChild("Root")
	local centre = root and root.Position or model:GetPivot().Position
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			-- no physics: debris must not shove players, and rays see what physics sees
			d.CanCollide = false
			d.CanQuery = false
			local away = (d.Position - centre)
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
			away = Vector3.new(away.X, math.abs(away.Y), away.Z) -- never down through the floor
			local goal = d.CFrame + away * random:NextNumber(15, 35) + Vector3.new(0, random:NextNumber(2, 10), 0)
			local spin = CFrame.Angles(random:NextNumber(-2, 2), random:NextNumber(-2, 2), random:NextNumber(-2, 2))
			TweenService:Create(d, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = goal * spin,
				Transparency = 1,
			}):Play()
		end
	end
	task.delay(BURST_SECONDS, function()
		model:Destroy()
	end)
end

-- World helpers ---------------------------------------------------------------

local function taggedAncestor(instance, tag)
	local current = instance
	while current and current ~= workspace and current ~= game do
		if CollectionService:HasTag(current, tag) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function worldPosition(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	end
	return inst:GetPivot().Position
end

-- World-space half extent of a part along an axis (given as the Vector3 components of the three local axes).
local function halfExtent(part, pick)
	local cf, s = part.CFrame, part.Size
	return (math.abs(pick(cf.RightVector)) * s.X + math.abs(pick(cf.UpVector)) * s.Y + math.abs(pick(cf.LookVector)) * s.Z) / 2
end

local function topY(part)
	return part.Position.Y + halfExtent(part, function(v)
		return v.Y
	end)
end

-- centre (Vector3), radius, groundY of an Arena part; the Arena is an upright cylinder built
-- rotated, so its local X size is its height. Uses the Radius attribute when present.
local function arenaInfo(arena)
	local radius = arena:GetAttribute("Radius")
	local top = arena:GetAttribute("TopY")
	if type(radius) ~= "number" then
		radius = math.max(
			halfExtent(arena, function(v)
				return v.X
			end),
			halfExtent(arena, function(v)
				return v.Z
			end)
		)
	end
	return arena.Position, radius, if type(top) == "number" then top else topY(arena)
end

local function findArena(planetId)
	for _, a in CollectionService:GetTagged("Arena") do
		if a:IsA("BasePart") and a:GetAttribute("PlanetId") == planetId then
			return a
		end
	end
	return nil
end

local function findPad(planetId)
	for _, pad in CollectionService:GetTagged("LandingPad") do
		if pad:GetAttribute("PlanetId") == planetId then
			return pad
		end
	end
	return nil
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- living players: { player, root, humanoid }. root.Position is where the server takes them to be now, or a client
-- could say it is elsewhere whenever a blow lands.
local function livingPlayers()
	-- required here, not at the top: Flight need not be loaded first
	local Flight = require(script.Parent.Flight)
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local position = Flight.position(player) -- nil for the defeated
		if humanoid and position then
			table.insert(list, { player = player, root = { Position = position }, humanoid = humanoid })
		end
	end
	return list
end

local function segmentPointDistance(a, b, point)
	local d = b - a
	local len2 = d:Dot(d)
	if len2 < 1e-9 then
		return (point - a).Magnitude
	end
	local t = math.clamp((point - a):Dot(d) / len2, 0, 1)
	return (point - (a + d * t)).Magnitude
end

-- Broadcasting ----------------------------------------------------------------

local function statePayload(p)
	local active = p.state == "active"
	return {
		planetId = p.planetId,
		bossId = p.bossId,
		state = p.state,
		health = if active then p.health else 0,
		maxHealth = if active then p.maxHealth else 0,
		position = if active then p.pos else nil,
		endsAt = if p.state == "warning" or p.state == "cooldown" then p.endsAtServer else nil,
		progress = p.progress, -- the Energy Crystals in the device
		leavesAt = if active then p.leavesAt else nil, -- while nobody is in its fight
	}
end

local function broadcast(p)
	p.dirty = false
	p.lastSent = os.clock()
	Remotes.event("BossState"):FireAllClients(statePayload(p))
end

local function deviceLabel(p)
	if p.label and p.label.Parent then
		return p.label
	end
	local found = p.device:FindFirstChild("Progress", true)
	if found and found:IsA("TextLabel") then
		p.label = found
	elseif found then
		p.label = found:FindFirstChildWhichIsA("TextLabel", true)
	end
	return p.label
end

local function labelText(p)
	if p.state == "idle" then
		return string.format("%d/%d Energy Crystals", p.progress, C.energyToSummon)
	elseif p.state == "warning" then
		return "The guardian awakens..."
	elseif p.state == "active" then
		return "Guardian active"
	end
	return "Recharging " .. Format.time(p.cooldownEnd - os.clock())
end

local function refreshLabel(p)
	local text = labelText(p)
	if text == p.shownText then
		return
	end
	local label = deviceLabel(p)
	if label then
		p.shownText = text
		label.Text = text
	end
end

local function setState(p, state)
	p.state = state
	refreshLabel(p)
	broadcast(p)
end

-- Damage to players -----------------------------------------------------------

local function hurt(p, entry, amount)
	-- required here, not at the top: Rolls asks Fights, and Fights asks this module
	if entry.humanoid.Health > 0 and not require(script.Parent.Rolls).dodge(entry.player) then
		p.hurtPlayers[entry.player.UserId] = true -- before TakeDamage: Died may run inside it
		entry.humanoid:TakeDamage(amount)
	end
end

-- Attacks ---------------------------------------------------------------------

local function announce(p, kind, zones, landsAt, warning)
	Remotes.event("BossAttack"):FireAllClients({
		planetId = p.planetId,
		bossId = p.bossId,
		kind = kind,
		zones = zones,
		landsAt = landsAt,
		warning = warning, -- seconds from now to landsAt
	})
end

local function canFight(player, planetId)
	local profile = Data.get(player)
	local p = planets[planetId]
	return profile ~= nil and (profile.unlocked[planetId] == true or (p ~= nil and p.guest ~= nil))
end

-- Who the boss follows, aims at and can hurt: the living players in its fight. Bystanders are safe.
local function attackTargets(p)
	local list = {}
	for _, e in livingPlayers() do
		if Fights.planetOf(e.player) == p.planetId then
			table.insert(list, e)
		end
	end
	return list
end

-- Who a notice about this guardian concerns: who is on its planet, fights it or has hit it.
local function concerned(p, player): boolean
	if Fights.planetOf(player) == p.planetId or (p.damage[player.UserId] or 0) > 0 or p.hurtPlayers[player.UserId] then
		return true
	end
	local position = require(script.Parent.Flight).position(player)
	return position ~= nil and Layout.placeNear({ x = position.X, z = position.Z }, PLANET_MARGIN) == p.planetId
end

-- others: what the rest hear of it, if anything. told: who knows already. The kinds are those of Toasts.news: the
-- client drops these notices before those about the player's own things.
local function tellConcerned(p, text: string, kind: string, others: string?, told: { [Player]: boolean }?)
	for _, player in Players:GetPlayers() do
		if told and told[player] then
			continue
		elseif concerned(p, player) then
			Remotes.event("Notify"):FireClient(player, text, kind)
		elseif others then
			Remotes.event("Notify"):FireClient(player, others, "far")
		end
	end
end

-- What the attacks need from here, see BossAttacks.
local fight = {
	announce = announce,
	targets = attackTargets,
	living = livingPlayers,
	hurt = hurt,
	pad = function(planetId)
		local pad = findPad(planetId)
		return pad and worldPosition(pad)
	end,
	random = random,
}

-- Boss lifecycle --------------------------------------------------------------

local function maxHealthFor(p)
	local max = Rules.bossHealth(p.bossId, math.max(p.contributors, 1))
	if RunService:IsStudio() then
		local scale = workspace:GetAttribute("TestBossHealthScale")
		if type(scale) == "number" and scale > 0 then
			max *= scale
			p.tested = true -- who is paid for it stays off the leaderboards
		end
	end
	return max
end

-- Its health goes with those who fight now: who has hit it in the last FIGHTS_FOR seconds, with more than one shot, however
-- strong that was, and not only with a few weak ones. The part of it that is still there stays the same: nobody who comes
-- undoes what others have done. But who begins to fight counts from their first hit on: what was shot away since then is
-- given back as far as they add to its health, or friends who begin together would have much of it down before it grows.
local function fitHealth(p, now)
	local part = p.health / p.maxHealth
	local fighters, new, since = 0, 0, 0
	for userId, at in p.hitAt do
		if now - at.last <= FIGHTS_FOR and at.last - at.first >= FIGHTS_FROM and p.damage[userId] >= p.baseHealth * FIGHTS_SHARE then
			fighters += 1
			if not at.counted then
				at.counted = true
				new += 1
				since += if now - at.first <= GIVEN_BACK then math.max(at.part - part, 0) else 0
			end
		end
	end
	if fighters ~= p.contributors then
		p.contributors = fighters
		local max = maxHealthFor(p)
		p.health = part * max + math.max(max - p.maxHealth, 0) * since / math.max(new, 1)
		p.maxHealth = max
		p.dirty = true
	end
end

local function finish(p)
	p.warned = {}
	p.pending = {}
	p.damage = {}
	p.tested = nil
	p.hitAt = {}
	p.hurtPlayers = {}
	p.contributors = 0
	DeviceShares.empty(p)
	p.cooldownEnd = os.clock() + C.bossCooldown
	p.endsAtServer = workspace:GetServerTimeNow() + C.bossCooldown
	setState(p, "cooldown")
end

local function removeModel(p, explode)
	local model = p.model
	p.model = nil
	if model then
		if explode then
			breakApart(model, p.rigged)
		else
			model:Destroy()
		end
	end
end

-- result: { wing, gone } as Storage.win answers. The Coins for the won wing if that was sold at once; for another one
-- that had to go for it there is a notice.
local function soldFor(player, result): number?
	local gone = result.gone
	if gone and gone.wing ~= result.wing then
		Remotes.event("Notify"):FireClient(
			player,
			`Too many wings wait: {Catalog.wings[gone.wing.wingType].name} sold for {Format.short(gone.coins)} Coins.`,
			"good"
		)
		return nil
	end
	return gone and gone.coins
end

local function giveRewards(p)
	local rewards = Rules.splitRewards(p.damage, p.baseHealth)
	local def = Catalog.bosses[p.bossId]
	local told = {} -- the window of the rewards says it
	for userId, reward in rewards do
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and Data.get(player)
		-- who has ascended since they shot at it cannot be here any more, and must defeat it again
		if player and profile and canFight(player, p.planetId) then
			profile.debugged = if p.tested then true else profile.debugged
			local ok, result = pcall(Rules.grantBossRewards, profile, p.bossId, reward, Random.new():NextNumber(), Random.new():NextNumber())
			if ok and result then
				Data.changed(player)
				if reward.eligible then
					Progress.record(player, "defeat", 1, { bossId = p.bossId, planetId = p.planetId, share = reward.share })
				end
				if result.wing then
					Progress.wing(player, result.wing, "boss")
				end
				told[player] = true
				Remotes.event("BossRewards"):FireClient(player, {
					bossId = p.bossId,
					share = reward.share,
					coins = result.coins,
					material = result.material,
					wing = if result.wing then { wingType = result.wing.wingType, mutation = result.wing.mutation } else nil,
					waits = result.waits, -- the wing storage is full
					sold = soldFor(player, result), -- so are those that wait
				})
			else
				warn("Boss rewards failed for " .. tostring(userId) .. ": " .. tostring(result))
			end
		end
	end
	tellConcerned(p, "The " .. def.name .. " has been defeated!", "defeated", nil, told)
end

-- Once for each fight, at the device or when the guardian comes.
local function warnFull(p, player)
	local profile = Data.get(player)
	if p.warned[player] or not profile or #profile.wings < Rules.wingLimit(profile) then
		return
	end
	p.warned[player] = true
	Remotes.event("Notify"):FireClient(player, "Your wing storage is full: a wing you win now has to wait.", "bad")
end

local function killBoss(p)
	p.health = 0
	removeModel(p, true)
	local ok, err = pcall(giveRewards, p)
	if not ok then
		warn("Boss rewards failed: " .. tostring(err))
	end
	finish(p)
end

local function despawnBoss(p)
	removeModel(p, false)
	tellConcerned(p, "The guardian vanished...", "vanished")
	finish(p)
end

-- Where the fight is; false without an arena.
local function takeArena(p)
	local arena = findArena(p.planetId)
	if not arena then
		p.center = nil
		return false
	end
	p.center, p.radius, p.groundY = arenaInfo(arena)
	return true
end

local function spawnBoss(p)
	assert(takeArena(p), "there is no Arena")
	local center, groundY = p.center, p.groundY
	local model, sizes = GuardianModels.of(p.bossId)
	p.model = model
	p.height, p.hitRadius, p.rigged = sizes.height, sizes.hitRadius, sizes.rigged
	p.pos = Vector3.new(center.X, groundY + p.height / 2, center.Z)
	p.facing = Vector3.new(0, 0, -1)
	p.damage = {}
	p.hitAt = {}
	p.hurtPlayers = {}
	p.contributors = 0
	p.baseHealth = maxHealthFor(p)
	p.maxHealth = p.baseHealth
	p.health = p.maxHealth
	p.pending = {}
	p.heldUntil = nil
	p.attackIndex = 0
	p.nextAttack = os.clock() + FIRST_ATTACK_DELAY
	p.lastNear = os.clock() -- when somebody was in its fight
	p.lastHurt = os.clock()
	p.leavesAt = nil
	model.Name = "Guardian_" .. p.planetId
	model:SetAttribute("PlanetId", p.planetId)
	model:SetAttribute("BossId", p.bossId)
	model:PivotTo(CFrame.lookAt(p.pos, p.pos + p.facing))
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- the joints need all their parts
	markLights(model)
	model.Parent = workspace
	DeviceShares.clear(p)
	setState(p, "active")
	for _, player in Players:GetPlayers() do
		if Fights.planetOf(player) == p.planetId then
			warnFull(p, player)
		end
	end
end

-- The guardian could not come: the device is as before, and everybody has back what they put in.
local function callOff(p)
	removeModel(p, false)
	p.state, p.warned = "idle", {}
	for player in table.clone(p.shares) do
		local count = DeviceShares.takeOut(p, player)
		local profile = Data.get(player)
		if count > 0 and profile then
			Rules.addEnergy(profile, p.planetId, count) -- not mined again: no Progress
			Data.changed(player)
			Remotes.event("Notify"):FireClient(player, "The guardian did not come. You have your Energy Crystals back.", "bad")
		end
	end
	DeviceShares.empty(p)
	setState(p, "idle")
end

-- Answers how much of it counted.
local function dealDamage(p, player, amount)
	-- a locked player is never a contributor
	if p.state ~= "active" or amount <= 0 or not canFight(player, p.planetId) then
		return 0
	end
	if p.guest then
		return p.guest.hit(player, amount)
	end
	local uid, now = player.UserId, os.clock()
	amount = math.min(amount, p.health)
	p.damage[uid] = (p.damage[uid] or 0) + amount
	local at = p.hitAt[uid]
	if not at then
		at = { first = now, last = now, part = p.health / p.maxHealth, counted = false }
		p.hitAt[uid] = at
	end
	at.last, p.lastHurt = now, now
	p.health -= amount
	p.dirty = true
	if p.health <= 0 then
		killBoss(p)
	else
		fitHealth(p, now)
	end
	return amount
end

local function updateActive(p, dt, now)
	local serverNow = workspace:GetServerTimeNow()
	fitHealth(p, now)
	-- pending attack resolutions
	local i = 1
	while i <= #p.pending do
		local att = p.pending[i]
		if serverNow >= att.landsAt and att.update(serverNow) then
			table.remove(p.pending, i)
		else
			i += 1
		end
	end

	-- despawn rule
	local fighters = attackTargets(p)
	if #fighters > 0 then
		p.lastNear = now
		p.dirty = p.dirty or p.leavesAt ~= nil
		p.leavesAt = nil
	elseif not p.leavesAt then
		p.leavesAt = serverNow + math.min(C.bossDespawnSeconds - (now - p.lastNear), C.bossUnhurtSeconds - (now - p.lastHurt))
		p.dirty = true
	end
	if now - p.lastNear >= C.bossDespawnSeconds or now - p.lastHurt >= C.bossUnhurtSeconds then
		despawnBoss(p)
		return
	end

	-- movement toward the nearest fighter inside the arena
	local target, best = nil, math.huge
	for _, e in fighters do
		local fromCenter = (flat(e.root.Position) - flat(p.center)).Magnitude
		if fromCenter <= p.radius then
			local d = (flat(e.root.Position) - flat(p.pos)).Magnitude
			if d < best then
				best, target = d, e
			end
		end
	end
	if target and serverNow >= (p.heldUntil or 0) then
		local to = flat(target.root.Position) - flat(p.pos)
		if to.Magnitude > 0.1 then
			p.facing = to.Unit
		end
		if best > 6 then
			local step = math.min(BOSS_SPEED * dt, best - 6)
			local newPos = p.pos + p.facing * step
			local off = flat(newPos) - flat(p.center)
			local limit = math.max(p.radius - 8, 1)
			if off.Magnitude > limit then
				off = off.Unit * limit
				newPos = Vector3.new(p.center.X + off.X, newPos.Y, p.center.Z + off.Z)
			end
			p.pos = newPos
		end
	end
	if p.model then
		local cf = CFrame.lookAt(p.pos, p.pos + p.facing)
		if p.rigged and p.model.PrimaryPart then
			p.model.PrimaryPart.CFrame = cf -- the joints carry the rest
		else
			p.model:PivotTo(cf)
		end
	end

	-- attacks
	if now >= p.nextAttack then
		if #fighters == 0 then
			p.nextAttack = now + 1
		else
			p.nextAttack = now + ATTACK_GAP
			local list = Catalog.bosses[p.bossId].attacks
			p.attackIndex = p.attackIndex % #list + 1
			BossAttacks.kinds[list[p.attackIndex]](p, fighters, fight)
		end
	end
end

local function step(p, dt, now)
	if p.guest then
		p.guest.step(dt, now)
	elseif p.state == "active" then
		updateActive(p, dt, now)
	elseif p.state == "warning" then
		if now >= p.warningEnd then
			local ok, err = pcall(spawnBoss, p)
			if not ok then
				warn("Boss: the guardian of " .. p.planetId .. " could not come: " .. tostring(err))
			end
			if p.state == "warning" then
				callOff(p)
			end
		end
	elseif p.state == "cooldown" then
		if now >= p.cooldownEnd then
			DeviceShares.empty(p)
			setState(p, "idle")
		else
			refreshLabel(p)
		end
	end
	if p.dirty and now - p.lastSent >= STATE_INTERVAL then
		broadcast(p)
	end
end

-- Shots -----------------------------------------------------------------------

-- Tells the shooter about their hits at most 10 times a second: what comes in between adds up.
local function countHit(player, planetId, amount, position)
	local h = hits[player]
	if not h then
		h = { damage = 0, count = 0, sentAt = -math.huge }
		hits[player] = h
	end
	h.planetId, h.position = planetId, position
	h.damage += amount
	h.count += 1
end

local function reportHit(player, planetId, damage, position, count)
	Remotes.event("BlastHit"):FireClient(player, { planetId = planetId, damage = damage, position = position, count = count })
	local p = planets[planetId]
	if p and not p.guest then -- a hit on a guest is not worth what the wing is
		Progress.record(player, "damage", damage, { bossId = p.bossId, planetId = planetId })
	end
end

local function reportHits(now)
	for player, h in hits do
		if h.count > 0 and now - h.sentAt >= HIT_INTERVAL then
			local damage, count = h.damage, h.count
			h.damage, h.count, h.sentAt = 0, 0, now -- first: what cannot be reported must not come again each frame
			Guard.run("Boss: the report of hits", player, reportHit, player, h.planetId, damage, h.position, count)
		end
	end
end

-- False for a bolt that was fired inside the ball it has to hit, and not at the guardian. p: anything with a
-- `pos` and a `hitRadius`, the guardian or one of a guest's balls.
local function aimedAt(pr, p, reach)
	local toBody = p.pos - pr.origin
	return toBody.Magnitude > reach
		or GunRules.atBody(
			{ x = pr.direction.X, y = pr.direction.Y, z = pr.direction.Z },
			{ x = toBody.X, y = toBody.Y, z = toBody.Z },
			p.hitRadius
		)
end

-- Moves every bolt; each can hit only the guardian of the fight it was fired in.
local function stepProjectiles(dt)
	for i = #projectiles, 1, -1 do
		local pr = projectiles[i]
		local travel = math.min(pr.speed * dt, pr.range - pr.traveled)
		local a = pr.pos
		local b = a + pr.direction * travel
		local p = planets[pr.planetId]
		local hit = nil -- the ball it meets: that round the guardian's middle, or one of a guest's
		if p ~= nil and p.state == "active" and p.model ~= nil then
			for _, ball in if p.guest then p.guest.balls() else { p } do
				local reach = ball.hitRadius + pr.hitRadius
				if segmentPointDistance(a, b, ball.pos) <= reach and aimedAt(pr, ball, reach) then
					hit = ball
					break
				end
			end
		end
		pr.pos = b
		pr.traveled += travel
		if hit or pr.traveled >= pr.range - 1e-6 then
			table.remove(projectiles, i)
		end
		if hit then
			-- where the body begins, for one who stands inside that radius halfway to its middle
			local back = a - hit.pos
			local position = hit.pos + (if back.Magnitude > hit.hitRadius then back.Unit * hit.hitRadius else back / 2)
			local amount = dealDamage(p, pr.player, pr.damage)
			if amount > 0 then
				countHit(pr.player, pr.planetId, amount, position)
			end
		end
	end
end

local function finite(v)
	local function ok(n)
		return n == n and n > -1e9 and n < 1e9
	end
	return ok(v.X) and ok(v.Y) and ok(v.Z)
end

-- What the world has to stop bolts with: everything but characters and bosses.
local function worldOnly()
	local exclude = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	for _, p in planets do
		if p.model then
			table.insert(exclude, p.model)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

-- Lets the bolts of one trigger pull, or of one part of a burst, fly from `origin`.
-- None without a gun in the hands: a change of the weapon also ends a running burst.
local function launch(player, planetId, gun, directions, damage, origin)
	if not Fights.wingOf(player, BLAST_TOLERANCE) then
		return
	end
	local params = worldOnly()
	for _, direction in directions do
		local wall = GunRules.cast(workspace, origin, direction * gun.range, params)
		table.insert(projectiles, {
			player = player,
			planetId = planetId,
			origin = origin,
			pos = origin,
			direction = direction,
			speed = gun.speed,
			range = if wall then (wall.Position - origin).Magnitude else gun.range,
			hitRadius = gun.hitRadius,
			traveled = 0,
			damage = damage,
		})
	end
end

local function handleBlast(player, target)
	if typeof(target) ~= "Vector3" or not finite(target) then
		return
	end
	local planetId = Fights.planetOf(player)
	local wing = Fights.wingOf(player, BLAST_TOLERANCE)
	local profile = Data.get(player)
	-- required here, not at the top: Rolls asks Fights, and Fights asks this module
	local Rolls = require(script.Parent.Rolls)
	if not planetId or not wing or not profile or Rolls.isRolling(player, BLAST_TOLERANCE) then
		return
	end
	local gunId = GunRules.gunOf(wing.wingType)
	local gun = GunRules.guns[gunId]
	local now = os.clock()
	-- One schedule for all guns of a player: each shot costs the interval of the gun that fired it, so
	-- that changing the weapon never shoots faster than staying. It outlives the fight for the same reason.
	local due = nextShot[player]
	local may, scheduled = GunRules.mayFire(due and due - gun.interval, gunId, now, RHYTHM_TOLERANCE)
	if not may then
		return
	end
	-- required here, not at the top: Flight need not be loaded first
	local Flight = require(script.Parent.Flight)
	local origin = Flight.position(player) -- nil for the defeated
	if not origin then
		return
	end
	local offset = target - origin
	if offset.Magnitude < 0.5 then
		return
	end
	local fought = planets[planetId]
	local power = if fought and fought.guest then fought.guest.power else Rules.gunDamage(profile, wing)
	local damage = power * gun.damage
	if damage <= 0 then
		return
	end
	nextShot[player] = scheduled + gun.interval
	local directions = {}
	for _, d in GunRules.directions(gunId, offset.X, offset.Y, offset.Z) do
		table.insert(directions, Vector3.new(d.x, d.y, d.z))
	end
	launch(player, planetId, gun, directions, damage, origin)
	for i = 1, gun.burst - 1 do
		task.delay(i * gun.burstGap, function()
			-- from where the shooter is by then; not after they were defeated or have left, nor out of a roll
			local from = Flight.position(player)
			if from and Fights.planetOf(player) == planetId and not Rolls.isRolling(player) then
				launch(player, planetId, gun, directions, damage, from)
			end
		end)
	end
	-- once for the whole shot: the clients know pellets and bursts themselves
	local fx = { shooter = player.UserId, origin = origin, direction = offset.Unit, gun = gunId }
	for _, other in Players:GetPlayers() do
		local body = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if body and (body.Position - origin).Magnitude <= C.blastSight then
			Remotes.fast("BlastFx"):FireClient(other, fx)
		end
	end
end

local function forgetShooter(player)
	nextShot[player] = nil
	hits[player] = nil
	for i = #projectiles, 1, -1 do
		if projectiles[i].player == player then
			table.remove(projectiles, i)
		end
	end
end

-- Deposit ---------------------------------------------------------------------

local function awaken(p)
	takeArena(p) -- the fight zone is there before the guardian
	p.warningEnd = os.clock() + C.summonWarning
	p.endsAtServer = workspace:GetServerTimeNow() + C.summonWarning
	setState(p, "warning")
	local name = Catalog.bosses[p.bossId].name
	tellConcerned(p, `The {name} is waking up!`, "waking", `The {name} is waking up on the {Catalog.planets[p.planetId].name}`)
end

-- Takes what a player put in out of every device that is still idle. profile: who gets it, nil for nobody.
local function takeOut(player, profile)
	local changed = {}
	for planetId, p in planets do
		local count = DeviceShares.takeOut(p, player)
		if count > 0 then
			if profile then
				Rules.addEnergy(profile, planetId, count) -- not mined again: no Progress
			end
			table.insert(changed, p)
		end
	end
	for _, p in changed do -- once all of it is back
		refreshLabel(p)
		broadcast(p)
	end
end

-- Before the last save, also when the server closes: Data.get is nil by now, `profile` is what is saved.
-- lost: it belongs to another server; then nothing is given, and the crystals stay in the device.
local function giveBack(player, profile, lost: boolean?)
	if not lost then
		takeOut(player, profile)
		return
	end
	for _, p in planets do
		p.shares[player] = nil
	end
end

-- Awakens a planet's guardian without Energy Crystals (Debug, in Studio only).
function Boss.awaken(planetId)
	local p = planets[planetId]
	if not p or p.guest or p.state == "warning" or p.state == "active" then
		return nil, "no guardian to awaken"
	end
	awaken(p)
	return true
end

local function handleDeposit(player, devicePart)
	if typeof(devicePart) ~= "Instance" then
		return nil, "bad_request"
	end
	local device = taggedAncestor(devicePart, "SummonDevice")
	if not device then
		return nil, "bad_request"
	end
	local p = nil
	for _, candidate in planets do
		if candidate.device == device then
			p = candidate
		end
	end
	if not p then
		return nil, "bad_request"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local profile = Data.get(player)
	if not root or not root:IsA("BasePart") or not profile then
		return nil, "bad_request"
	end
	local position = require(script.Parent.Flight).position(player)
	if not position or not ((position - worldPosition(device)).Magnitude <= DEPOSIT_RANGE) then
		return nil, "too_far"
	end
	if p.state ~= "idle" then
		return nil, "busy"
	end
	local needed = C.energyToSummon - p.progress
	local deposited = Rules.depositEnergy(profile, p.planetId, needed)
	if deposited <= 0 then
		return nil, "none"
	end
	DeviceShares.add(p, player, deposited)
	Data.changed(player)
	warnFull(p, player)
	if p.progress >= C.energyToSummon then
		awaken(p)
	else
		refreshLabel(p)
		broadcast(p)
	end
	return { deposited = deposited, progress = p.progress }
end

-- Deaths ----------------------------------------------------------------------

local function watchCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			-- only the fight they were in counts, whatever others they had a part in; everybody else is Flight's
			local id = Fights.defeatedIn(player)
			local p = if id then planets[id] else nil
			if not p then
				return
			elseif p.guest then
				p.guest.defeated(player) -- its module does the rest
			elseif
				p.state == "active"
				and ((p.damage[player.UserId] or 0) > 0 or p.hurtPlayers[player.UserId])
				and canFight(player, id)
			then
				require(script.Parent.Flight).respawnAt(player, id, function()
					-- the pad is outside the arena: give a defeated fighter the full time to fly back
					if planets[id] == p and p.state == "active" then
						p.lastNear, p.leavesAt = os.clock(), nil
					end
				end)
			end
		end)
	end
end

-- Registration and start --------------------------------------------------------

local function registerDevice(device)
	local planetId = device:GetAttribute("PlanetId")
	local def = type(planetId) == "string" and Catalog.planets[planetId]
	if not def or not Catalog.bosses[def.boss] then
		return
	end
	if planets[planetId] then
		return
	end
	local p = {
		planetId = planetId,
		bossId = def.boss,
		device = device,
		state = "idle",
		progress = 0,
		shares = {}, -- see DeviceShares
		pending = {},
		damage = {}, -- [user id] = what they have done to it
		hitAt = {}, -- [user id] = { first, last: os.clock() of these hits; part: of its health, before the first; counted }
		hurtPlayers = {},
		warned = {}, -- players who know that their wing storage is full
		contributors = 0, -- who fights now, see fitHealth
		health = 0,
		maxHealth = 0,
		pos = Vector3.zero,
		dirty = false,
		lastSent = 0,
		cooldownEnd = 0,
		warningEnd = 0,
		endsAtServer = 0,
	}
	planets[planetId] = p
	device.Destroying:Connect(function()
		if planets[planetId] == p then
			removeModel(p, false)
			planets[planetId] = nil
		end
	end)
	refreshLabel(p)
end

-- The fights that are on, for Fights: from the warning until the guardian is gone.
function Boss.fights()
	local list = {}
	for planetId, p in planets do
		if (p.state == "warning" or p.state == "active") and p.center then
			table.insert(list, { planetId = planetId, center = p.center, radius = p.radius, groundY = p.groundY, state = p.state, open = p.guest ~= nil })
		end
	end
	return list
end

-- A guardian that is not summoned at a device: everybody in its arena fights it, and its module does the rest.
-- `p` has planetId (a name of its own), bossId, state ("idle"), pos, center, radius, groundY, model, hurtPlayers,
-- health, maxHealth and `guest`:
--   power               what every shot does, whatever the wing, before the gun's own part
--   balls()             { { pos, hitRadius } }: what a shot has to hit; asked for every bolt after each step
--   hit(player, amount) a shot has hit; answers how much of it counted
--   step(dt, now)       each frame, in every state
--   defeated(player)    somebody in its fight was defeated
function Boss.addGuest(p)
	p.pending, p.damage, p.hitAt, p.contributors, p.progress = {}, {}, {}, 0, 0
	p.dirty, p.lastSent = false, 0
	p.shares, p.warned = {}, {} -- it has no device, but every guardian is asked for its shares
	planets[p.planetId] = p
end

-- For the module of a guest: what its attacks need (BossAttacks), and the parts of a fight all guardians share.
Boss.fight = fight
Boss.broadcast = broadcast
Boss.markLights = markLights
Boss.breakApart = breakApart
Boss.soldFor = soldFor
Boss.warnFull = warnFull

function Boss.start()
	Remotes.event("BossState")
	Remotes.event("BossAttack")
	Remotes.event("BossRewards")
	Remotes.fast("BlastFx")
	Remotes.event("BlastHit")
	Remotes.event("Notify")
	Remotes.on("Blast", handleBlast)
	Remotes.handle("Deposit", Limiter.wrap("Deposit", handleDeposit))
	Remotes.handle("GetBossStates", Limiter.wrap("GetBossStates", function()
		local list = {}
		for _, p in planets do
			table.insert(list, statePayload(p))
		end
		return list
	end))

	for _, device in CollectionService:GetTagged("SummonDevice") do
		registerDevice(device)
	end
	CollectionService:GetInstanceAddedSignal("SummonDevice"):Connect(registerDevice)

	local function watch(player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		forgetShooter(player)
		for _, p in planets do
			p.warned[player] = nil
			p.hitAt[player.UserId] = nil
		end
	end)
	Data.onLeaving(giveBack)
	Progress.on(function(player, kind)
		if kind == "ascend" then -- it takes all Energy Crystals, also those in a device
			takeOut(player, nil)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, p in planets do
			Guard.run("Boss: a step of the guardian of " .. p.planetId, nil, step, p, dt, now)
		end
		if #projectiles > 0 then
			local ok, err = pcall(stepProjectiles, dt)
			if not ok then
				warn("Blast step failed: " .. tostring(err))
				table.clear(projectiles)
			end
		end
		reportHits(now)
	end)
end

return Boss

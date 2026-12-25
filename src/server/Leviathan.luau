-- The fight with the Rift Leviathan in the Star Arena, for everybody on the server together. Arena says when it
-- begins and ends; guns, rolls, hits and falling back to the feet are those of every guardian's fight (Boss,
-- Fights, Rolls), in which it is a guest (Boss.addGuest). Its rules are in LeviathanRules, its attacks in LeviathanAttacks.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(script.Parent.Arena)
local Boss = require(script.Parent.Boss)
local Data = require(script.Parent.Data)
local GuardianModels = require(script.Parent.GuardianModels)
local LeviathanAttacks = require(script.Parent.LeviathanAttacks)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Layout = require(ReplicatedStorage.Shared.Layout)
local LeviathanRig = require(ReplicatedStorage.Shared.LeviathanRig)
local LeviathanRules = require(ReplicatedStorage.Shared.LeviathanRules)
local Spins = require(ReplicatedStorage.Shared.Spins)

local FIRST_ATTACK = LeviathanRig.ARRIVAL + 1 -- seconds after it has come
local SHIELD = 3 -- seconds in which nothing hurts whoever comes into the fight: what they land in was marked before

local Leviathan = {}

local fight: any = nil -- LeviathanRules.begin, while one is on
local event: any = nil -- the arena's
local cameAt: { [Player]: number } = {} -- since when each fighter is in the fight without a break
local attack: any = nil -- the last one: { kind, landsAt, warning, zones }
local attackIndex, nextAttack = 0, 0
local balls: { any }? = nil -- worked out when first asked for in a step
local random = Random.new()

local function place(x: number, y: number, z: number): Vector3
	return Vector3.new(LeviathanRig.toWorld(x, y, z))
end

local arena = Layout.starArena
local p: any = {
	planetId = LeviathanRules.PLACE,
	bossId = LeviathanRules.ID,
	state = "idle",
	center = Vector3.new(arena.center.x, arena.floorY, arena.center.z),
	far = Vector3.new(arena.far.x, 0, arena.far.z),
	radius = arena.radius,
	groundY = arena.floorY,
	pos = place(0, 40, LeviathanRig.MOUTH),
	health = 0,
	maxHealth = 0,
	hurtPlayers = {},
}

---------------------------------------------------------------- what its attacks get
local lent = table.clone(Boss.fight)

function lent.announce(guest, kind: string, zones, landsAt: number, warning: number)
	attack = { kind = kind, zones = zones, landsAt = landsAt, warning = warning }
	Boss.fight.announce(guest, kind, zones, landsAt, warning)
end

function lent.hurt(guest, entry, amount: number)
	local since = cameAt[entry.player]
	if since and os.clock() - since >= SHIELD then
		Boss.fight.hurt(guest, entry, amount)
	end
end

local function watchArrivals(targets, now: number)
	local here = {}
	for _, e in targets do
		here[e.player] = true
		if not cameAt[e.player] then
			cameAt[e.player] = now
			Boss.warnFull(p, e.player)
		end
	end
	for player in cameAt do
		if not here[player] then
			cameAt[player] = nil
		end
	end
end

---------------------------------------------------------------- the end
-- What one player gets, once for each event wherever they have been meanwhile.
local function pay(player: Player, share: number, defeated: boolean, eventId: string): boolean
	local profile = Data.get(player)
	if not profile or not Arena.paid(player, eventId) then
		return false
	end
	profile.debugged = if p.tested then true else profile.debugged
	local given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, defeated, random:NextNumber(), random:NextNumber(), random:NextNumber()))
	local spins = if defeated then Spins.give(profile, LeviathanRules.SPINS, "leviathan") else 0
	Data.changed(player)
	if defeated then
		Progress.record(player, "defeat", 1, { bossId = p.bossId, planetId = p.planetId, share = share })
	end
	if given.wing then
		Progress.wing(player, given.wing, "boss")
	end
	Remotes.event("BossRewards"):FireClient(player, {
		bossId = p.bossId,
		share = share,
		away = not defeated,
		coins = given.coins or 0,
		auraPoints = given.auraPoints,
		spins = if spins > 0 then spins else nil,
		material = next(given.materials or {}),
		waits = given.waits, -- the wing storage is full
		sold = Boss.soldFor(player, given), -- so are those that wait
		wing = if given.wing then { wingType = given.wing.wingType, mutation = given.wing.mutation } else nil,
	})
	return true
end

local function payAll(shares, defeated: boolean, eventId: string)
	local told = {} -- the window of the rewards says it
	for userId, one in shares do
		local player = Players:GetPlayerByUserId(userId)
		if player and one.enough then
			local ok, paid = pcall(pay, player, one.share, defeated, eventId)
			if not ok then
				warn("Leviathan rewards failed for " .. tostring(userId) .. ": " .. tostring(paid))
			end
			told[player] = ok and paid
		end
	end
	for _, player in Arena.players() do
		if not told[player] then
			local text = if defeated then `The {LeviathanRules.NAME} has been defeated!` else `The {LeviathanRules.NAME} is gone...`
			Remotes.event("Notify"):FireClient(player, text, if defeated then "defeated" else "vanished")
		end
	end
end

local function finish(defeated: boolean)
	local shares, eventId, model = LeviathanRules.shares(fight), event.id, p.model
	fight, event, attack = nil, nil, nil
	p.state, p.model = "idle", nil
	p.pending, p.hurtPlayers, p.health = {}, {}, 0
	table.clear(cameAt)
	if model and defeated then
		Boss.breakApart(model, p.rigged)
	elseif model then
		model:Destroy()
	end
	Boss.broadcast(p)
	payAll(shares, defeated, eventId)
	p.tested = nil
end

---------------------------------------------------------------- the fight
local function showHealth(now: number)
	local health, most = LeviathanRules.health(fight, now)
	if health ~= p.health or most ~= p.maxHealth then
		p.health, p.maxHealth, p.dirty = health, most, true
	end
end

-- In Studio its health can be scaled like that of the others, to see the end of a fight.
local function testScale(): number
	local scale = if RunService:IsStudio() then workspace:GetAttribute("TestBossHealthScale") else nil
	return if type(scale) == "number" and scale > 0 then scale else 1
end

local guest = { power = LeviathanRules.POWER }
p.guest = guest

function guest.balls()
	local list = balls
	if not list then
		list = {}
		for i, ball in LeviathanRig.balls(attack, workspace:GetServerTimeNow()) do
			list[i] = { pos = Vector3.new(ball.x, ball.y, ball.z), hitRadius = ball.radius }
		end
		balls = list
	end
	return list
end

function guest.hit(player: Player, amount: number): number
	if not fight then
		return 0
	end
	local scale = testScale()
	p.tested = p.tested or scale ~= 1
	local now = os.clock()
	local counted = LeviathanRules.hit(fight, player.UserId, amount / scale, now)
	if fight.left <= 0 then
		local over = event
		finish(true)
		Arena.finish(over)
	else
		showHealth(now)
	end
	return counted
end

function guest.step(_dt: number, now: number)
	balls = nil
	if not fight then
		return
	end
	local serverNow = workspace:GetServerTimeNow()
	local targets = lent.targets(p)
	watchArrivals(targets, now)
	local i = 1
	while p.pending[i] do
		local blow = p.pending[i]
		if serverNow >= blow.landsAt and blow.update(serverNow) then
			table.remove(p.pending, i)
		else
			i += 1
		end
	end
	showHealth(now)
	if now < nextAttack then
		return
	end
	targets = lent.targets(p) -- somebody may have been defeated just now
	if #targets == 0 then
		nextAttack = now + 1
		return
	end
	if not p.angry and fight.left <= 0.5 then
		p.angry, attackIndex = true, 0
	end
	local list = if p.angry then LeviathanAttacks.angry else LeviathanAttacks.calm
	attackIndex = attackIndex % #list + 1
	local rest = if p.angry then LeviathanAttacks.REST.angry else LeviathanAttacks.REST.calm
	-- set first: an attack that fails must not come again every frame
	nextAttack = now + 4
	nextAttack = now + LeviathanAttacks.kinds[list[attackIndex]](p, targets, lent) + rest
end

-- Arena's own LandingPad brings the defeated back; what they are hurt by then is up to SHIELD.
function guest.defeated(_player: Player) end

local function start(begun)
	if fight then
		return
	end
	local there = {}
	for _, player in Arena.players() do
		table.insert(there, player.UserId)
	end
	local now = os.clock()
	local model, sizes = GuardianModels.of(LeviathanRules.ID)
	fight, event = LeviathanRules.begin(there, now), begun
	p.rigged, p.height, p.angry, p.tested = sizes.rigged, sizes.height, false, nil
	p.pending, p.hurtPlayers, p.warned = {}, {}, {}
	attack, attackIndex, nextAttack, balls = nil, 0, now + FIRST_ATTACK, nil
	p.health, p.maxHealth = LeviathanRules.health(fight, now)
	model.Name = "Guardian_" .. p.planetId
	model:SetAttribute("PlanetId", p.planetId)
	model:SetAttribute("BossId", p.bossId)
	model:PivotTo(CFrame.lookAt(p.center, p.center - p.far) + Vector3.new(0, sizes.height / 2 - LeviathanRig.FLOOR, 0))
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- the joints need all their parts
	Boss.markLights(model)
	model.Parent = workspace
	p.model = model
	p.state = "active"
	Boss.broadcast(p)
end

local function stop()
	if fight then
		finish(false)
	end
end

function Leviathan.start()
	Remotes.event("BossRewards")
	Remotes.event("Notify")
	Boss.addGuest(p)
	Players.PlayerRemoving:Connect(function(player)
		cameAt[player] = nil
		if fight then
			LeviathanRules.gone(fight, player.UserId)
		end
	end)
	Arena.on(LeviathanRules.EVENT, { start = start, stop = stop })
end

return Leviathan

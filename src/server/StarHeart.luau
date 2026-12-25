-- The Star Heart, an event of the Star Arena: a giant crystal that everybody there mines together. The rules are in
-- StarHeartRules, the hits come from Mining, the clients draw it from the node's attributes (StarHeartFx):
-- Left (1 to 0), Stage (pieces that are off), Together (how many mine right now), StartsAt, Broken, Gone.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(script.Parent.Arena)
local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Mining = require(script.Parent.Mining)
local Remotes = require(script.Parent.Remotes)
local StarHeartBuilder = require(script.Parent.StarHeartBuilder)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Format)
local Layout = require(Shared.Layout)
local Spins = require(Shared.Spins)
local StarHeartRules = require(Shared.StarHeartRules)

local KIND = "star_heart"
local TICK = 0.25
local STAYS = 4 -- seconds for the clients to show how it breaks or goes
local KEPT = 3600 -- seconds that an earned reward waits for a player who is not here
local ROOM = 14 -- studs around the middle in which nobody may stand when it grows

local StarHeart = {}

local random = Random.new()
local run: { event: any, node: BasePart, heart: StarHeartRules.Heart }? = nil

local function tell(player: Player, text: string, kind: string)
	Remotes.event("Notify"):FireClient(player, text, kind)
end

-- Rounded, so that it is not sent again for every hit.
local function show(own)
	local node, heart = own.node, own.heart
	node:SetAttribute("Left", math.ceil(StarHeartRules.left(heart) * 200) / 200)
	node:SetAttribute("Stage", heart.stage)
	node:SetAttribute("Together", StarHeartRules.workers(heart, os.clock(), StarHeartRules.NEAR))
end

local function remove(own, how: string)
	Mining.shared(own.node, nil)
	own.node.CanCollide, own.node.CanQuery = false, false
	own.node:SetAttribute(how, true)
	CollectionService:RemoveTag(own.node, "OreNode")
	task.delay(STAYS, function()
		own.node:Destroy()
	end)
end

---------------------------------------------------------------- what it pays
-- What players have earned who were not here with their data just then: [user id] = { [id for Arena.paid] = true for
-- the whole reward, false for a piece }. Each waits for KEPT on this server.
local owed: { [number]: { [string]: boolean } } = {}

local function owe(userId: number, id: string, whole: boolean)
	owed[userId] = owed[userId] or {}
	owed[userId][id] = whole
	task.delay(KEPT, function()
		local list = owed[userId]
		if list then
			list[id] = nil
			owed[userId] = if next(list) then list else nil
		end
	end)
end

local function here(): { [number]: Player }
	local byId = {}
	for _, player in Players:GetPlayers() do
		byId[player.UserId] = player
	end
	return byId
end

-- Both after Arena.paid has said yes.
local function givePiece(player: Player, before: string)
	tell(player, `{before} +{Format.short(StarHeartRules.payPiece(Data.get(player)))} Coins`, "good")
end

local function giveAll(player: Player, lucky: boolean)
	local given: any = StarHeartRules.pay(Data.get(player), lucky)
	given.spins = Spins.give(Data.get(player), StarHeartRules.reward.spins, KIND)
	Remotes.event("StarHeartPaid"):FireClient(player, given)
end

-- For everybody who is at it when a piece breaks off.
local function payPiece(own, piece: number)
	local now, id, players = os.clock(), own.event.id .. "_p" .. piece, here()
	for userId in own.heart.workers do
		local player = players[userId]
		if not StarHeartRules.isWorking(own.heart, userId, now) then
			continue
		elseif not player or not Data.get(player) then
			owe(userId, id, false)
		elseif Arena.paid(player, id) then
			givePiece(player, "A piece broke off!")
		end
	end
end

-- For everybody who has worked enough, wherever they are now.
local function payAll(own)
	local paid, players = {}, here()
	for userId in own.heart.workers do
		local player = players[userId]
		if not StarHeartRules.hasWorked(own.heart, userId) then
			if player then
				tell(player, "Mine a little more next time to get the reward.", "answer")
			end
		elseif not player or not Data.get(player) then
			owe(userId, own.event.id, true)
			if player then
				tell(player, "You get your reward as soon as your data is loaded.", "info")
			end
		elseif Arena.paid(player, own.event.id) then
			table.insert(paid, player)
		else
			tell(player, "You already had the reward of this Star Heart.", "answer")
		end
	end
	local lucky = if #paid > 0 then paid[random:NextInteger(1, #paid)] else nil
	for _, player in paid do
		-- one who cannot be paid must not take it from the others
		Guard.run("StarHeart: the reward", player, giveAll, player, player == lucky)
	end
	if lucky then
		Remotes.event("Notify"):FireAllClients(`{lucky.DisplayName} found a blueprint fragment in the Star Heart!`, "info")
	end
end

-- Their data is here: what is still owed to them. Arena.paid knows what another server has given meanwhile.
local function payOwed(player: Player)
	local list = owed[player.UserId]
	owed[player.UserId] = nil
	for id, whole in list or {} do
		if Arena.paid(player, id) then
			if whole then
				giveAll(player, false)
			else
				givePiece(player, "Your part of the Star Heart:")
			end
		end
	end
end

---------------------------------------------------------------- the crystal
local function broke(own, pieces: number, over: boolean)
	for i = own.heart.stage - pieces + 1, own.heart.stage do
		payPiece(own, i)
	end
	if over then
		run = nil
		show(own)
		remove(own, "Broken")
		payAll(own)
		Arena.finish(own.event)
	end
end

local function onHit(own, player: Player)
	if run ~= own then
		return
	end
	local pieces, over = StarHeartRules.hit(own.heart, player.UserId, os.clock())
	if pieces > 0 or over then
		show(own)
		broke(own, pieces, over)
	end
end

-- Whoever stands where it grows is put beside it.
local function clear()
	local Flight = require(script.Parent.Flight)
	local middle = Vector3.new(Layout.starArena.center.x, Layout.starArena.floorY, Layout.starArena.center.z)
	for _, player in Arena.players() do
		local position = Flight.position(player)
		local away = position and Vector3.new(position.X - middle.X, 0, position.Z - middle.Z)
		if position and away and away.Magnitude < ROOM and position.Y - middle.Y < StarHeartRules.SIZE.y + 6 then
			local out = if away.Magnitude > 0.5 then away.Unit else Vector3.xAxis
			local at = middle + out * ROOM + Vector3.new(0, 4, 0)
			Flight.teleport(player, CFrame.lookAt(at, Vector3.new(middle.X, at.Y, middle.Z)))
		end
	end
end

local function start(event)
	local node = StarHeartBuilder.build()
	local own = { event = event, node = node, heart = StarHeartRules.new(os.clock(), os.clock() + event.endsAt - os.time()) }
	run = own
	node:SetAttribute("StartsAt", event.startsAt)
	show(own)
	Mining.shared(node, function(player)
		onHit(own, player)
	end)
	CollectionService:AddTag(node, "OreNode")
	CollectionService:AddTag(node, "StarHeart")
	clear()
	node.Parent = workspace
	task.spawn(function()
		while run == own do
			task.wait(TICK)
			if run == own then
				Guard.run("StarHeart: a look", nil, show, own)
			end
		end
	end)
end

-- The time is over. After a break there is nothing left to do.
local function stop()
	local own = run
	if own then
		run = nil
		remove(own, "Gone")
		for _, player in Players:GetPlayers() do
			if own.heart.workers[player.UserId] then
				tell(player, "The Star Heart is gone. It needs more of us next time!", "info")
			end
		end
	end
end

function StarHeart.start()
	Remotes.event("StarHeartPaid")
	Remotes.event("Notify")
	Data.onLoaded(payOwed)
	Arena.on(KIND, { start = start, stop = stop })
end

return StarHeart

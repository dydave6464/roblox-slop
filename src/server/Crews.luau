-- Crews: two to four players of this server who chose each other (rules in CrewRules). Kept here only as long as
-- the server runs; a player's save knows the day of the last paid job and "no invitations".
--
-- Clients ask (all through Limiter, answers nil and a reason when it is refused):
--   CrewInvite(userId), CrewAnswer(invitation id, yes), CrewLeave(), CrewGo(userId), CrewQuiet(on)
--   CrewBlocked({ userId }): whom the player has blocked in Roblox; the server cannot know it by itself
-- and hear:
--   CrewState(nil or { members = { { userId, name, slot } }, day, count, shares })
--   CrewInvites({ got = { { id, userId, name, left } }, sent = { userId } })
--   CrewSpots({ { userId, x, y, z, place, fight, health } }), once a second, may get lost
-- Nobody can write anything to anybody: the only words are Roblox's display names.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Fights = require(script.Parent.Fights)
local Flight = require(script.Parent.Flight)
local Guard = require(script.Parent.Guard)
local Limiter = require(script.Parent.Limiter)
local Places = require(script.Parent.Places)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Trade = require(script.Parent.Trade)
local Travel = require(script.Parent.Travel)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local CrewRules = require(ReplicatedStorage.Shared.CrewRules)
local Days = require(ReplicatedStorage.Shared.Days)
local Explore = require(ReplicatedStorage.Shared.Explore)
local FlightRules = require(ReplicatedStorage.Shared.FlightRules)
local Layout = require(ReplicatedStorage.Shared.Layout)
local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Spins = require(ReplicatedStorage.Shared.Spins)

local EVERY = 1 -- seconds between two looks at all crews
local SAME_FIGHT = 10 -- seconds in which a guardian's defeat by several members counts once
local BLOCKS = 60 -- blocked players of this server that are kept for one player

local Crews = {}

type Crew = {
	id: number,
	slots: { [number]: Player }, -- a member keeps the place, and with it the colour
	day: number,
	count: number, -- of the day's job, all together
	shares: { [string]: number }, -- by userId, also of those who left
	defeats: { [string]: number }, -- when each guardian was last counted
	chests: { [any]: boolean }, -- the Drift Chests that are counted
	dirty: boolean, -- the members do not know the count yet
}
type Invitation = { id: number, from: Player, to: Player, untilTime: number }

local crewOf: { [Player]: Crew } = {}
local invitations: { [number]: Invitation } = {}
local lastId = 0
local askedAt: { [Player]: { number } } = {}
local notAgain: { [Player]: { [Player]: number } } = {} -- [asking][asked] = until when
local blockedBy: { [Player]: { [number]: boolean } } = {}
local wentAt: { [Player]: number } = {}
local near: { [Player]: { [Player]: boolean } } = {} -- crewmates beside each other at the last look

local function today(): number
	return Days.day(os.time())
end

local function notify(player: Player, text: string, kind: string?)
	if player.Parent == Players then
		Remotes.event("Notify"):FireClient(player, text, kind)
	end
end

local function nextId(): number
	lastId += 1
	return lastId
end

local function membersOf(crew: Crew): { Player }
	local list = {}
	for slot = 1, CrewRules.MOST do
		if crew.slots[slot] then
			table.insert(list, crew.slots[slot])
		end
	end
	return list
end

---------------------------------------------------------------- telling the clients
local function tellCrew(crew: Crew)
	crew.dirty = false
	local members = {}
	for slot = 1, CrewRules.MOST do
		local player = crew.slots[slot]
		if player then
			table.insert(members, { userId = player.UserId, name = player.DisplayName, slot = slot })
		end
	end
	local state = { members = members, day = crew.day, count = crew.count, shares = crew.shares }
	for _, player in membersOf(crew) do
		Remotes.event("CrewState"):FireClient(player, state)
	end
end

local function tellInvitations(player: Player)
	if player.Parent ~= Players then
		return
	end
	local got, sent = {}, {}
	for _, one in invitations do
		if one.to == player then
			table.insert(got, { id = one.id, userId = one.from.UserId, name = one.from.DisplayName, left = one.untilTime - os.clock() })
		elseif one.from == player then
			table.insert(sent, one.to.UserId)
		end
	end
	table.sort(got, function(a, b)
		return a.id < b.id
	end)
	Remotes.event("CrewInvites"):FireClient(player, { got = got, sent = sent })
end

---------------------------------------------------------------- the job of the day
-- The crew's count begins again with the day.
local function freshJob(crew: Crew)
	local day = today()
	if crew.day ~= day then
		crew.day, crew.count, crew.shares, crew.defeats, crew.chests, crew.dirty = day, 0, {}, {}, {}, true
	end
end

-- Pays every member who has done a share of a finished job, once a day whatever the crew or the server.
local function payAll(crew: Crew)
	local job = CrewRules.job(crew.day)
	if crew.count < job.goal then
		return
	end
	for _, player in membersOf(crew) do
		local profile = Data.get(player)
		local mine = crew.shares[tostring(player.UserId)] or 0
		if profile and mine >= CrewRules.share(job) and profile.crew.paid < crew.day then
			profile.crew.paid = crew.day -- first: whatever fails below, nobody is paid twice
			local text = Rewards.text(Rewards.give(profile, CrewRules.REWARD))
			if Spins.give(profile, 1, "crew") > 0 then
				text ..= " and 1 spin"
			end
			Data.changed(player)
			notify(player, `Crew job done! +{text}`, "good")
		end
	end
end

local function onProgress(player: Player, kind: string, amount: number, detail: any)
	local crew = crewOf[player]
	if not crew then
		return
	end
	local profile = Data.get(player)
	if kind == "mine" and profile and (profile.live.crew or 0) > 0 then -- who is beside now counts, not who is at the sale
		Rules.noteCrew(profile, detail.mineralId, amount, profile.live.crew)
		Data.changed(player)
	end
	freshJob(crew)
	local add = CrewRules.counts(CrewRules.job(crew.day), kind, detail)
	if add == 0 then
		return
	end
	local id = tostring(player.UserId)
	crew.shares[id] = (crew.shares[id] or 0) + add
	-- one guardian that several of them defeated is one guardian, and one chest that several open is one chest
	if kind == "defeat" and type(detail) == "table" and detail.bossId then
		local last = crew.defeats[detail.bossId]
		if last and os.clock() - last < SAME_FIGHT then
			add = 0
		else
			crew.defeats[detail.bossId] = os.clock()
		end
	elseif kind == "chest" and type(detail) == "table" and detail.id then
		add = if crew.chests[detail.id] then 0 else add
		crew.chests[detail.id] = true
	end
	crew.count += add
	crew.dirty = true
	payAll(crew)
end

---------------------------------------------------------------- coming and going
local function setBonus(player: Player, bonus: number?)
	local profile = Data.get(player)
	if profile and profile.live.crew ~= bonus then
		profile.live.crew = bonus
		Data.changed(player)
	end
end

-- Takes a player out of their crew; a crew of one is none.
local function remove(player: Player)
	local crew = crewOf[player]
	if not crew then
		return
	end
	for slot, member in crew.slots do
		if member == player then
			crew.slots[slot] = nil
		end
	end
	local left = membersOf(crew)
	local gone = { player }
	for _, member in left do
		notify(member, if #left > 1 then `{player.DisplayName} left the crew.` else `{player.DisplayName} left. Your crew has ended.`)
	end
	if #left == 1 then
		table.insert(gone, left[1])
		table.clear(crew.slots)
	end
	for _, one in gone do
		crewOf[one] = nil
		near[one] = nil
		one:SetAttribute("Crew", nil)
		setBonus(one, nil)
		if one.Parent == Players then
			Remotes.event("CrewState"):FireClient(one, nil)
		end
	end
	if #left > 1 then
		tellCrew(crew)
	end
end

local function add(crew: Crew, player: Player)
	for slot = 1, CrewRules.MOST do
		if not crew.slots[slot] then
			crew.slots[slot] = player
			crewOf[player] = crew
			player:SetAttribute("Crew", crew.id)
			return
		end
	end
end

-- Closes an invitation; `again`: the seconds until the same player may be asked once more.
local function close(one: Invitation, again: number?)
	invitations[one.id] = nil
	if again and notAgain[one.from] then
		notAgain[one.from][one.to] = os.clock() + again
	end
	tellInvitations(one.from)
	tellInvitations(one.to)
end

local function join(player: Player, inviter: Player)
	local crew = crewOf[inviter]
	if not crew then
		crew = { id = nextId(), slots = {}, day = today(), count = 0, shares = {}, defeats = {}, chests = {}, dirty = false }
		add(crew, inviter)
	end
	add(crew, player)
	for _, one in invitations do
		-- the others who asked this player come too late; and nobody asks for a crew they are no longer free for
		if one.to == player or one.to == inviter then
			close(one)
		end
	end
	for _, member in membersOf(crew) do
		if member ~= player then
			notify(member, `{player.DisplayName} joined your crew!`, "good")
		end
	end
	notify(player, "You are in the crew!", "good")
	tellCrew(crew)
	payAll(crew)
end

---------------------------------------------------------------- invitations
local function isFull(crew: Crew?): boolean
	return crew ~= nil and #membersOf(crew) >= CrewRules.MOST
end

local function answer(player: Player, id: any, yes: any)
	local one = if type(id) == "number" then invitations[id] else nil
	if not one or one.to ~= player or os.clock() >= one.untilTime then
		return nil, "over"
	end
	if yes ~= true then
		close(one, CrewRules.AGAIN)
		return true
	end
	if crewOf[player] then
		return nil, "mine"
	elseif isFull(crewOf[one.from]) then
		close(one)
		return nil, "full"
	end
	close(one)
	join(player, one.from)
	return true
end

-- "quiet" says as little as possible: nobody learns that they are blocked, and nothing else tells the two apart.
local function invite(player: Player, userId: any)
	local other = if type(userId) == "number" and userId == userId then Players:GetPlayerByUserId(userId) else nil
	if not other or other == player then
		return nil, "gone"
	end
	local mine, theirs = Data.get(player), Data.get(other)
	if not mine or not theirs then
		return nil, "loading"
	end
	for _, one in invitations do
		if one.from == other and one.to == player and not crewOf[player] then
			return answer(player, one.id, true) -- they want each other
		elseif one.from == player and one.to == other then
			return nil, "asked"
		end
	end
	if crewOf[other] then
		return nil, if crewOf[other] == crewOf[player] then "mate" else "taken"
	elseif isFull(crewOf[player]) then
		return nil, "full"
	end
	local now = os.clock()
	if theirs.crew.off or blockedBy[other][player.UserId] or blockedBy[player][other.UserId] then
		return nil, "quiet"
	elseif Fights.planetOf(other) then
		return nil, "fight"
	elseif (notAgain[player][other] or 0) > now then
		return nil, "again"
	elseif not CrewRules.mayInvite(askedAt[player], now) then
		return nil, "many"
	end
	table.insert(askedAt[player], now)
	local one = { id = nextId(), from = player, to = other, untilTime = now + CrewRules.INVITE_SECONDS }
	invitations[one.id] = one
	tellInvitations(player)
	tellInvitations(other)
	return true
end

local function quiet(player: Player, on: any)
	local profile = Data.get(player)
	if not profile then
		return nil, "loading"
	end
	local off = on == true
	if profile.crew.off ~= off then
		profile.crew.off = off
		Data.changed(player)
	end
	if off then
		for _, one in invitations do
			if one.to == player then
				close(one, CrewRules.AGAIN)
			end
		end
	end
	return true
end

local function setBlocked(player: Player, userIds: any)
	if type(userIds) ~= "table" or not blockedBy[player] then
		return
	end
	local set, count = {}, 0
	for i = 1, math.min(#userIds, BLOCKS) do
		local id = userIds[i]
		if type(id) == "number" and id == id then
			set[id] = true
			count += 1
		end
	end
	blockedBy[player] = set
	for _, one in invitations do
		if one.to == player and set[one.from.UserId] then
			close(one, CrewRules.AGAIN)
		end
	end
end

---------------------------------------------------------------- to a crewmate
-- What keeps the player where they are, or nil.
local function heldBy(player: Player): string?
	if Fights.planetOf(player) then
		return "fight"
	elseif Trade.isTrading(player) then
		return "trade"
	end
	return if Places.isCarrying(player) then "cell" else nil
end

local function placeOf(player: Player): string?
	local at = Flight.position(player)
	return if at then FlightRules.reachedPad(at.X, at.Z) else nil
end

local function go(player: Player, userId: any)
	local mate = if type(userId) == "number" and userId == userId then Players:GetPlayerByUserId(userId) else nil
	local profile = Data.get(player)
	if not mate or mate == player or not profile or not crewOf[player] or crewOf[mate] ~= crewOf[player] then
		return nil, "gone"
	end
	if Travel.isMoving(player) then
		return nil, "busy"
	end
	local held = heldBy(player)
	if held then
		return nil, held
	end
	local left = CrewRules.GO_GAP - (os.clock() - (wentAt[player] or -math.huge))
	if left > 0 then
		return nil, "wait", math.ceil(left)
	end
	local place = placeOf(mate)
	if not place then
		return nil, "away"
	elseif place == placeOf(player) then
		return nil, "here"
	elseif place ~= "station" and not profile.unlocked[place] then
		return nil, "locked"
	end
	local frame = Flight.padFrame(place)
	if not frame then
		return nil, "away"
	end
	local moved, why = Travel.go(player, frame, {
		label = `Going to {mate.DisplayName}...`,
		turn = true,
		check = function()
			local now = heldBy(player)
			return now == nil, now
		end,
	})
	if not moved then
		return nil, why or "busy"
	end
	wentAt[player] = os.clock()
	return true
end

---------------------------------------------------------------- the look, once a second
type Spot = { player: Player, at: Vector3?, planet: string?, place: string?, fight: boolean, health: number }

local function spotOf(player: Player): Spot
	local at = Flight.position(player)
	local place = if at then Layout.placeNear({ x = at.X, z = at.Z }, FlightRules.OPEN_MARGIN) else nil
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return {
		player = player,
		at = at,
		place = place,
		planet = if place and Catalog.planets[place] then place else nil,
		fight = Fights.planetOf(player) ~= nil,
		health = if humanoid and humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else 0,
	}
end

-- profile.live.crew: how much more each mines beside the others on a planet (Rules.noteCrew takes it at each breaking).
local function giveBonus(spots: { Spot })
	for _, a in spots do
		local before, now, count = near[a.player] or {}, {}, 0
		for _, b in spots do
			if a ~= b and a.at and b.at and a.planet and a.planet == b.planet
				and CrewRules.beside((a.at - b.at).Magnitude, before[b.player]) then
				now[b.player] = true
				count += 1
			end
		end
		near[a.player] = now
		setBonus(a.player, if count > 0 then CrewRules.bonus(count) else nil)
	end
end

local function sendSpots(spots: { Spot })
	for _, viewer in spots do
		local profile = Data.get(viewer.player)
		local list = {}
		for _, spot in spots do
			local at = spot.at
			if spot ~= viewer and at then
				local place = spot.place
				-- a hidden place has no name for those who have not found it
				if place and place ~= "station" and Layout.places[place].kind == "hidden" and not (profile and Explore.isDiscovered(profile, place)) then
					place = "?"
				end
				table.insert(list, {
					userId = spot.player.UserId,
					x = math.round(at.X), y = math.round(at.Y), z = math.round(at.Z),
					place = place,
					fight = spot.fight or nil,
					health = math.round(spot.health * 100) / 100,
				})
			end
		end
		Remotes.fast("CrewSpots"):FireClient(viewer.player, list)
	end
end

local function lookAt(crew: Crew)
	freshJob(crew)
	payAll(crew) -- also those whose profile has come only now
	if crew.dirty then
		tellCrew(crew)
	end
	local spots = {}
	for _, player in membersOf(crew) do
		table.insert(spots, spotOf(player))
	end
	giveBonus(spots)
	sendSpots(spots)
end

local function look()
	local now = os.clock()
	for _, one in invitations do
		if now >= one.untilTime then
			close(one, CrewRules.AGAIN)
		end
	end
	local seen = {}
	for player, crew in crewOf do
		if not seen[crew] then
			seen[crew] = true
			Guard.run("Crews: the look at a crew", player, lookAt, crew)
		end
	end
end

---------------------------------------------------------------- start
local function added(player: Player)
	if player.Parent ~= Players then
		return
	end
	askedAt[player] = askedAt[player] or {}
	notAgain[player] = notAgain[player] or {}
	blockedBy[player] = blockedBy[player] or {}
end

local function removed(player: Player)
	remove(player)
	for _, one in invitations do
		if one.from == player or one.to == player then
			close(one)
		end
	end
	for _, list in { askedAt, notAgain, blockedBy, wentAt, near } :: { any } do
		list[player] = nil
	end
	for _, asked in notAgain do
		asked[player] = nil
	end
end

function Crews.start()
	for _, name in { "CrewState", "CrewInvites" } do
		Remotes.event(name)
	end
	Remotes.fast("CrewSpots")
	local function handle(name: string, callback: (Player, ...any) -> ...any)
		Remotes.handle(name, Limiter.wrap(name, function(player, ...)
			added(player) -- a client may be faster than PlayerAdded
			if not askedAt[player] then
				return nil, "gone"
			end
			return callback(player, ...)
		end))
	end
	handle("CrewInvite", invite)
	handle("CrewAnswer", answer)
	handle("CrewLeave", function(player)
		remove(player)
		return true
	end)
	handle("CrewGo", go)
	handle("CrewQuiet", quiet)
	Remotes.on("CrewBlocked", function(player, userIds)
		if Limiter.allow(player, "CrewBlocked", 1) then
			added(player)
			setBlocked(player, userIds)
		end
	end)

	Progress.on(onProgress)
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(removed)
	for _, player in Players:GetPlayers() do
		added(player)
	end
	task.spawn(function()
		while true do
			task.wait(EVERY)
			Guard.run("Crews: the look", nil, look)
		end
	end)
end

return Crews

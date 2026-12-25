-- What the client knows of its crew: the members, where they are, the open invitations, whom the player has blocked.
-- The server (Crews) says all of it; CrewUi and CrewMarks draw it, the star map shows the dots.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Remotes = require(script.Parent.Remotes)
local Ui = require(script.Parent.Ui)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CrewRules = require(Shared:WaitForChild("CrewRules"))
local Layout = require(Shared:WaitForChild("Layout"))

local OLD = 6 -- seconds after which a place nobody told anew is no longer true
local QUIET = 60 -- seconds for which a player who takes no invitations is not asked again
local BLOCK_GAP = 1.5 -- seconds between two lists of blocked players

local CrewView = {}

export type Mate = { userId: number, name: string, slot: number, color: Color3, plate: string }
export type Spot = { at: Vector3, place: string?, fight: boolean, health: number }
export type Invitation = { id: number, userId: number, name: string, ends: number }

-- By the place in the crew, in the order of CrewRules.COLORS.
CrewView.PLATES = { "gold", "magenta", "green", "sky" }

-- For what the server answers instead of yes.
CrewView.WHY = {
	gone = "That player is not here any more.",
	loading = "Still loading. Try again in a moment.",
	mate = "You are in one crew already.",
	taken = "That player is in another crew.",
	full = "The crew is full.",
	asked = "You have asked already.",
	quiet = "That player takes no invitations now.",
	fight = "Not in a fight.",
	again = "You asked a moment ago. Wait a little.",
	many = "Too many invitations. Wait a minute.",
	over = "That invitation is over.",
	mine = "Leave your crew first.",
	trade = "Finish your trade first.",
	cell = "Not with a power cell in your hands.",
	busy = "You are already on your way.",
	away = "Your crewmate is in open space. Fly there!",
	here = "You are at the same place. Follow the arrow to them!", -- of CrewMarks
	locked = "Unlock that planet first.",
	defeated = "You cannot travel right now.",
	no_ground = "That planet is not ready yet. Try again in a moment.",
	cooldown = "Too fast. Try again.",
}

local state: any = nil -- { members, day, count, shares }
local spots: { [number]: { at: Vector3, place: string?, fight: boolean, health: number, time: number } } = {}
local got: { Invitation } = {}
local sent: { [number]: boolean } = {}
local blocked: { [number]: boolean } = {}
local quietUntil: { [number]: number } = {} -- by userId: the server said "quiet"
local freeAt = 0 -- os.clock() from which the next trip to a crewmate is allowed
local listeners: { () -> () } = {}

local function tell()
	for _, f in listeners do
		task.spawn(f)
	end
end

-- f runs after each change of the members, the job or the invitations; not for each new place.
function CrewView.onChange(f: () -> ())
	table.insert(listeners, f)
end

-- A name that fits into `wide`: a long one ends in dots.
function CrewView.shorten(name: string, font: string, size: number, wide: number): string
	if Ui.textBounds(name, font, size).X <= wide then
		return name
	end
	local ends = {}
	for at in utf8.codes(name) do
		table.insert(ends, at - 1) -- never through the middle of a letter
	end
	for i = #ends, 2, -1 do
		local short = string.gsub(string.sub(name, 1, ends[i]), "%s+$", "") .. "..."
		if Ui.textBounds(short, font, size).X <= wide then
			return short
		end
	end
	return "..."
end

---------------------------------------------------------------- the crew
function CrewView.color(slot: number): Color3
	return Color3.fromRGB(table.unpack(CrewRules.COLORS[slot] or CrewRules.COLORS[1]))
end

-- { members, day, count, shares }, or nil without a crew.
function CrewView.crew(): any
	return state
end

-- The others of the crew.
function CrewView.mates(): { Mate }
	local list = {}
	for _, one in if state then state.members else {} do
		if one.userId ~= Players.LocalPlayer.UserId then
			table.insert(list, { userId = one.userId, name = one.name, slot = one.slot, color = CrewView.color(one.slot), plate = CrewView.PLATES[one.slot] })
		end
	end
	return list
end

-- Where a crewmate is, as fresh as it can be: the body itself where it is loaded, else what the server said last.
-- nil while they are defeated or nothing is known.
function CrewView.spot(userId: number): Spot?
	local spot = spots[userId]
	if not spot or os.clock() - spot.time > OLD then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return {
		at = if root then (root :: BasePart).Position else spot.at,
		place = spot.place,
		fight = spot.fight,
		health = if root and humanoid and humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else spot.health,
	}
end

-- "Crystal Planet", "The station", "Open space".
function CrewView.placeName(place: string?): string
	if place == nil then
		return "Open space"
	elseif place == "station" then
		return "The station"
	end
	local known = Layout.places[place]
	return if known then known.name else "A hidden place"
end

---------------------------------------------------------------- invitations
function CrewView.invitations(): { Invitation }
	local open = {}
	for _, one in got do
		if one.ends > os.clock() then
			table.insert(open, one)
		end
	end
	return open
end

function CrewView.hasAsked(userId: number): boolean
	return sent[userId] == true
end

function CrewView.isBlocked(userId: number): boolean
	return blocked[userId] == true
end

-- Why asking this player makes no sense now, as a key of WHY; nil when it does.
function CrewView.cannotAsk(player: Player): string?
	if sent[player.UserId] then
		return "asked"
	elseif player:GetAttribute("Crew") ~= nil then
		return if player:GetAttribute("Crew") == Players.LocalPlayer:GetAttribute("Crew") then "mate" else "taken"
	elseif blocked[player.UserId] or (quietUntil[player.UserId] or 0) > os.clock() then
		return "quiet"
	end
	return if state and #state.members >= CrewRules.MOST then "full" else nil
end

---------------------------------------------------------------- asking the server
-- Sends it, and says why when the answer is no. Yields. Answers whether it was a yes.
function CrewView.ask(name: string, ...: any): boolean
	local args = table.pack(...)
	local fine, yes, why, left = pcall(function()
		return Remotes.ask(name, table.unpack(args, 1, args.n))
	end)
	if fine and yes then
		if name == "CrewGo" then
			freeAt = os.clock() + CrewRules.GO_GAP
			tell()
		end
		return true
	end
	if fine and why == "wait" then
		freeAt = os.clock() + (tonumber(left) or 0)
		Ui.notify(`You can go again in {left} s.`, "answer")
		tell()
	else
		if fine and why == "quiet" and type(args[1]) == "number" then
			quietUntil[args[1]] = os.clock() + QUIET
			tell()
			task.delay(QUIET + 0.1, tell)
		end
		Ui.notify((if fine then (CrewView.WHY :: any)[why] else nil) or "Something went wrong. Try again.", if fine and why == "here" then "answer" else "bad")
	end
	return false
end

-- Seconds until the next trip to a crewmate.
function CrewView.goLeft(): number
	return math.max(0, math.ceil(freeAt - os.clock()))
end

---------------------------------------------------------------- blocked players
-- Only the client knows them. The server is told of those who are here.
local blocksWait = false
local function tellBlocked()
	if blocksWait then
		return
	end
	blocksWait = true
	task.delay(BLOCK_GAP, function()
		blocksWait = false
		local here = {}
		for _, player in Players:GetPlayers() do
			if blocked[player.UserId] then
				table.insert(here, player.UserId)
			end
		end
		Remotes.event("CrewBlocked"):FireServer(here)
		tell()
	end)
end

local function watchBlocked()
	-- the CoreScripts may need a moment before they answer
	local function core(name: string): any
		for _ = 1, 10 do
			local ok, value = pcall(function()
				return StarterGui:GetCore(name)
			end)
			if ok then
				return value
			end
			task.wait(1)
		end
		return nil
	end
	local list = core("GetBlockedUserIds")
	for _, userId in if type(list) == "table" then list else {} do
		blocked[userId] = true
	end
	if next(blocked) then
		tellBlocked()
	end
	for name, on in { PlayerBlockedEvent = true, PlayerUnblockedEvent = false } do
		local signal = core(name)
		if signal then
			signal.Event:Connect(function(player)
				blocked[player.UserId] = if on then true else nil
				tellBlocked()
			end)
		end
	end
	Players.PlayerAdded:Connect(function(player)
		if blocked[player.UserId] then
			tellBlocked()
		end
	end)
end

---------------------------------------------------------------- start
local function onState(new: any)
	state = if type(new) == "table" and type(new.members) == "table" then new else nil
	if not state then
		table.clear(spots)
	end
	tell()
end

local function onSpots(list: any)
	table.clear(spots) -- who is not in it is defeated
	for _, one in if type(list) == "table" then list else {} do
		spots[one.userId] = { at = Vector3.new(one.x, one.y, one.z), place = one.place, fight = one.fight == true, health = one.health or 0, time = os.clock() }
	end
end

local function onInvitations(new: any)
	got, sent = {}, {}
	for _, one in new.got do
		if not blocked[one.userId] then
			table.insert(got, { id = one.id, userId = one.userId, name = one.name, ends = os.clock() + one.left })
		end
	end
	for _, userId in new.sent do
		sent[userId] = true
	end
	tell()
end

function CrewView.start()
	Remotes.event("CrewState").OnClientEvent:Connect(onState)
	Remotes.event("CrewInvites").OnClientEvent:Connect(onInvitations)
	Remotes.fast("CrewSpots").OnClientEvent:Connect(onSpots)
	task.spawn(watchBlocked)
end

return CrewView

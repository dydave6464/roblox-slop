-- Server side of meditation: the Meditate remote, coin and Aura point timers inside and
-- outside the Aura Zone, aura drops, and the offline pay when a player returns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Storage = require(Shared:WaitForChild("Storage"))

local Meditation = {}

local C = Catalog.constants
local LOOP_STEP = 0.5 -- seconds between timer checks
local MAX_MOVE = 4 -- studs from where meditation started
local START_COOLDOWN = 0.5 -- seconds between starts; stopping is always allowed
local FLOOR_SLACK = 1.5 -- studs of gap under the feet that still counts as standing

type State = {
	character: Model,
	root: BasePart,
	origin: Vector3,
	last: number, -- os.clock at the previous loop step
	inside: boolean,
	coinTime: number,
	pointTime: number,
	rollTime: number,
}

local states: { [Player]: State } = {}
local lastStart: { [Player]: number } = {}
local random = Random.new()
local tickEvent: RemoteEvent? = nil
local awayEvent: RemoteEvent? = nil
local notifyEvent: RemoteEvent? = nil

-- offline pay waits for the client to say its panel is ready
local pendingAway: { [Player]: { coins: number, minutes: number } } = {}
local awayReady: { [Player]: boolean } = {}

local function liveParts(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- Flight runs on the client, so "not flying" is checked as "there is floor under the feet".
local function onFloor(character: Model, root: BasePart, humanoid: Humanoid): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local reach = root.Size.Y / 2 + humanoid.HipHeight + FLOOR_SLACK
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		reach += 2 -- R6 legs are not part of HipHeight
	end
	return workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) ~= nil
end

-- Where the server takes the player to be: the zone pays more than any other place.
local function positionOf(player: Player): Vector3?
	-- required here, not at the top: Flight need not be loaded first
	return require(script.Parent.Flight).position(player)
end

local function inZone(position: Vector3): boolean
	local zone = Layout.station.auraZone
	local dx, dz = position.X - zone.center.x, position.Z - zone.center.z
	return math.sqrt(dx * dx + dz * dz) <= zone.radius
end

local function stop(player: Player)
	local state = states[player]
	if not state then
		return
	end
	states[player] = nil
	if state.character.Parent then
		state.character:SetAttribute("Meditating", nil)
	end
end

Meditation.stop = stop -- Fights: whoever comes into a fight

local function sendTick(player: Player, kind: string, amount: number, auraType: string?)
	if tickEvent then
		tickEvent:FireClient(player, kind, amount, auraType)
	end
end

-- Runs the drop grant with the given rolls (the loop passes real ones; Debug passes chosen ones).
function Meditation.grantRoll(player: Player, tierRoll: number, pickRoll: number)
	local profile = Data.get(player)
	if not profile then
		return nil, "profile not loaded"
	end
	local auraType = Rules.rollAura(tierRoll, pickRoll)
	if not auraType then
		return nil, "no drop"
	end
	local aura, turned = Storage.findAura(profile, auraType, require(script.Parent.Trade).heldAura(player))
	Data.changed(player)
	if turned and notifyEvent then
		notifyEvent:FireClient(player, Storage.turnedText(turned), "good")
	end
	if not aura then
		return nil, "full"
	end
	sendTick(player, "drop", 0, auraType)
	return aura
end

local function resetTimers(state: State, now: number)
	state.last = now
	state.coinTime, state.pointTime, state.rollTime = 0, 0, 0
end

local function step(player: Player, state: State, now: number)
	local character, root, humanoid = liveParts(player)
	if character ~= state.character or not root or not humanoid then
		stop(player)
		return
	end
	local position = positionOf(player)
	if not position or (position - state.origin).Magnitude > MAX_MOVE then
		stop(player)
		return
	end
	local profile = Data.get(player)
	if not profile then
		stop(player)
		return
	end

	local inside = inZone(position)
	if inside ~= state.inside then
		state.inside = inside
		resetTimers(state, now)
		return
	end
	local dt = math.min(now - state.last, 2 * LOOP_STEP) -- a stalled loop must not pay for the gap
	state.last = now

	if not inside then
		state.coinTime += dt
		if state.coinTime >= C.meditationSeconds then
			state.coinTime -= C.meditationSeconds
			local coins = Rules.meditateCoins(profile)
			Data.changed(player)
			Progress.record(player, "meditate", 1)
			sendTick(player, "coins", coins)
		end
	else
		state.pointTime += dt
		state.rollTime += dt
		if state.pointTime >= C.auraPointSeconds then
			state.pointTime -= C.auraPointSeconds
			local points = Rules.auraPointTick(profile)
			Data.changed(player)
			sendTick(player, "aura", points)
		end
		if state.rollTime >= C.auraRollSeconds then
			state.rollTime -= C.auraRollSeconds
			Progress.record(player, "meditate", 1)
			Meditation.grantRoll(player, random:NextNumber(), random:NextNumber())
		end
	end
end

-- false with why not: "soon", "defeated", "floor" (none under the feet) or "fight".
local function start(player: Player): (boolean, string?)
	if states[player] then
		return true
	end
	local now = os.clock()
	if now - (lastStart[player] or -math.huge) < START_COOLDOWN then
		return false, "soon"
	end
	lastStart[player] = now
	local character, root, humanoid = liveParts(player)
	local position = positionOf(player)
	if not character or not root or not humanoid or not position then
		return false, "defeated"
	elseif character:GetAttribute("Fighting") ~= nil then -- see Fights; no income beside the fight
		return false, "fight"
	elseif not onFloor(character, root, humanoid) then
		return false, "floor"
	end
	states[player] = {
		character = character,
		root = root,
		origin = position,
		last = now,
		inside = inZone(position),
		coinTime = 0,
		pointTime = 0,
		rollTime = 0,
	}
	character:SetAttribute("Meditating", true)
	return true
end

-- Pays the offline coins for a player (the same path as on join). Returns the result or nil.
function Meditation.payOffline(player: Player, profile, now: number?)
	local result = Rules.offlinePay(profile, now or os.time())
	if not result then
		return nil
	end
	Data.changed(player)
	pendingAway[player] = result
	if awayReady[player] and awayEvent then
		awayEvent:FireClient(player, result.coins, result.minutes)
		pendingAway[player] = nil
	end
	return result
end

function Meditation.start()
	tickEvent = Remotes.event("MeditateTick")
	awayEvent = Remotes.event("AwayPay")
	notifyEvent = Remotes.event("Notify")

	Remotes.handle("Meditate", function(player, on)
		if type(on) ~= "boolean" then
			return false
		end
		if on then
			return start(player)
		end
		stop(player)
		return true
	end)

	-- Mining and shooting end meditation. These are second listeners beside Mining's and Boss's: any
	-- request counts, accepted or not, so the two incomes can never be stacked.
	Remotes.on("MineHit", stop)
	Remotes.on("Blast", stop)

	Remotes.on("AwayPayReady", function(player)
		awayReady[player] = true
		local pending = pendingAway[player]
		if pending and awayEvent then
			pendingAway[player] = nil
			awayEvent:FireClient(player, pending.coins, pending.minutes)
		end
	end)

	Data.onLoaded(function(player, profile)
		Meditation.payOffline(player, profile, os.time())
	end)
	Data.onLeaving(function(player, profile)
		stop(player)
		Rules.markLeft(profile, os.time())
	end)

	Players.PlayerRemoving:Connect(function(player)
		stop(player)
		pendingAway[player] = nil
		awayReady[player] = nil
		lastStart[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(LOOP_STEP)
			local now = os.clock()
			for player, state in states do
				local ok, err = pcall(step, player, state, now)
				if not ok then
					warn("Meditation step failed: " .. tostring(err))
					pcall(stop, player) -- one bad player must not end the loop for everyone
				end
			end
		end
	end)
end

return Meditation

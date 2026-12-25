-- The dodge roll, decided here: who may roll, how many rolls they have in store, and the moment in which
-- nothing in the fight can hurt them. The client moves its own character. Everybody's client shows the
-- roll from the character attributes set here: RollAt (server time of its start), RollDirection and
-- RollCharges (the rolls in store, only during a fight).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local GunRules = require(ReplicatedStorage.Shared.GunRules)

-- seconds a request may come early, because messages do not arrive evenly: a refused one would let the
-- player see a roll that protects nobody
local TOLERANCE = 0.3
local FLOOR_SLACK = 6 -- studs under the feet that still count as standing: the client has landed before we see it
local R6_LEGS = 2 -- an R6 Humanoid's HipHeight leaves its legs out

local Rolls = {}

-- Kept after the fight: who walks out of the zone and in again finds the store as they left it. The
-- times are absolute, so it is full long before the guardian's next awakening.
type Roller = {
	planetId: string,
	character: Model?, -- nil outside the fight
	fullAt: number, -- the store, see GunRules.rollCharges
	startedAt: number?, -- of the last roll
	dodgedAt: number?, -- startedAt of the last roll that an attack went through
	showing: number, -- grows with every showCharges, so that only the last one goes on
}

local rollers: { [Player]: Roller } = {}

---------------------------------------------------------------- store
-- Shows the rolls in store, now and whenever one comes back.
local function showCharges(r: Roller)
	r.showing += 1
	local mine = r.showing
	local character = r.character
	if not character then
		return
	end
	local charges, progress = GunRules.rollCharges(r.fullAt, os.clock())
	character:SetAttribute("RollCharges", charges)
	if progress < 1 then
		-- a little later than that, so that it is back for certain and not a rounding error away
		task.delay((1 - progress) * GunRules.ROLL.recharge + 0.01, function()
			if r.showing == mine then
				showCharges(r)
			end
		end)
	end
end

local function beginFight(player: Player, character: Model, planetId: string)
	local r = rollers[player]
	if not r or r.planetId ~= planetId then
		r = { planetId = planetId, fullAt = 0, showing = 0 }
		rollers[player] = r
	end
	r.character = character
	showCharges(r)
end

local function endFight(player: Player, character: Model)
	local r = rollers[player]
	if r and r.character == character then
		r.character = nil
		r.showing += 1
		for _, name in { "RollCharges", "RollAt", "RollDirection" } do
			character:SetAttribute(name, nil)
		end
	end
end

---------------------------------------------------------------- roll
-- A flat direction of about length 1; false for NaN too.
local function isFlat(direction: any): boolean
	if typeof(direction) ~= "Vector3" or not (math.abs(direction.Y) < 0.01) then
		return false
	end
	return math.abs(direction.Magnitude - 1) < 0.01
end

local function onFloor(character: Model, root: BasePart, humanoid: Humanoid): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local legs = humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEGS else 0)
	local down = Vector3.new(0, -(root.Size.Y / 2 + legs + FLOOR_SLACK), 0)
	return workspace:Raycast(root.Position, down, params) ~= nil
end

local function handleRoll(player: Player, direction: any)
	local character, r = player.Character, rollers[player]
	if not character or not r or r.character ~= character or not isFlat(direction) then
		return
	end
	-- required here, not at the top: Fights asks Boss, and Boss asks this module
	if not require(script.Parent.Fights).planetOf(player) then
		return
	end
	local now = os.clock()
	local ok, fullAt, start = GunRules.mayRoll(r.fullAt, r.startedAt, now, TOLERANCE)
	if not ok or not start or character:GetAttribute("Meditating") == true then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or not onFloor(character, root, humanoid) then
		return
	end
	r.fullAt, r.startedAt = fullAt, start
	showCharges(r)
	character:SetAttribute("RollDirection", direction)
	character:SetAttribute("RollAt", workspace:GetServerTimeNow() + (start - now)) -- last: it starts the roll
end

local function sinceStart(player: Player): number?
	local r = rollers[player]
	return if r and r.startedAt and r.character == player.Character then os.clock() - r.startedAt else nil
end

-- True in the middle of a roll: then nothing in the fight hurts the player.
function Rolls.isSafe(player: Player): boolean
	local elapsed = sinceStart(player)
	return elapsed ~= nil and GunRules.rollSafe(elapsed)
end

-- An attack reaches the player: true if a roll saves them, which is reported once for each roll.
function Rolls.dodge(player: Player): boolean
	if not Rolls.isSafe(player) then
		return false
	end
	local r = rollers[player]
	if r.dodgedAt ~= r.startedAt then
		r.dodgedAt = r.startedAt
		Progress.record(player, "dodge", 1)
	end
	return true
end

-- True during a roll and the moment after it, in which nobody shoots. `early`: seconds of its end to
-- forgive, because messages do not arrive evenly.
function Rolls.isRolling(player: Player, early: number?): boolean
	local elapsed = sinceStart(player)
	return elapsed ~= nil and elapsed < GunRules.ROLL.seconds + GunRules.ROLL.after - (early or 0)
end

---------------------------------------------------------------- start
local function watch(player: Player)
	local function follow(character: Model)
		local function changed()
			local planetId = character:GetAttribute("Fighting")
			if planetId == nil then
				endFight(player, character)
			elseif player.Character == character then
				beginFight(player, character, planetId)
			end
		end
		character:GetAttributeChangedSignal("Fighting"):Connect(changed)
		if character:GetAttribute("Fighting") ~= nil then
			changed()
		end
	end
	player.CharacterAdded:Connect(follow)
	if player.Character then
		follow(player.Character)
	end
end

function Rolls.start()
	Remotes.on("Roll", handleRoll)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		rollers[player] = nil
	end)
end

return Rolls

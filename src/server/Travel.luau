-- The one way to move a player further than a few studs: portals, plots, respawns and the return
-- from a fall. The area is loaded first, so that nobody arrives in a half-built place; until then the
-- character is held where it is. Short corrections inside a loaded area use Flight.teleport itself.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local FlightRules = require(ReplicatedStorage.Shared.FlightRules)

local LOAD_SECONDS = FlightRules.HOLD_LOAD -- the longest anybody is held while the area loads
local GROUND_SECONDS = FlightRules.HOLD_GROUND -- and before that, while the ground of a planet is written
local SPOT_SECONDS = 5 -- how long an arrival spot belongs to whoever landed on it
local SPOT_GAP = 4
local FLOAT_GAP = 5
local COLUMNS = { 0, -1, 1, -2, 2 } -- the middle first
local ROWS = 3

local Travel = {}

-- via: a spot to pass through in the same step, e.g. a pad that becomes the return point
-- floating: the target hangs in open space, so arrivals stand above each other, not side by side
-- check: asked again after loading; false and a reason stop the trip
-- label: what the player reads while they are held
-- portal: the trip goes through a portal, which can be heard while they are held
-- turn: the camera turns with them on arrival
-- tilt: and looks so many degrees up; without it, as steeply as before
export type Options = {
	via: CFrame?,
	floating: boolean?,
	check: (() -> (boolean, string?))?,
	label: string?,
	portal: boolean?,
	turn: boolean?,
	tilt: number?,
}

local moving: { [Player]: boolean } = {} -- cleared at the end of every trip
local taken: { [string]: { [number]: { player: Player, untilTime: number } } } = {}

function Travel.isMoving(player: Player): boolean
	return moving[player] == true
end

local function bodyOf(player: Player): (Model?, BasePart?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if player.Parent ~= Players or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return character, root
end

-- Waits until the area is there, but not longer than LOAD_SECONDS and not for somebody who is no
-- longer in that body. The engine keeps its own time limit too; this one also covers its failures.
-- Just after the start of a server the ground of a planet may still be being written: that has GROUND_SECONDS of its
-- own. Answers false where there is none yet: nobody is sent there, they would fall.
local function load(player: Player, character: Model, position: Vector3): boolean
	local loaded, stands = false, nil
	task.spawn(function()
		local ok, answer = pcall(function()
			return require(script.Parent.Ground).await(position, GROUND_SECONDS)
		end)
		if not ok then
			warn("Travel: the ground could not be asked for: " .. tostring(answer))
		end
		stands = ok and answer == true
		if not stands then
			return
		end
		pcall(function()
			player:RequestStreamAroundAsync(position, LOAD_SECONDS)
		end)
		loaded = true
	end)
	while stands == nil and bodyOf(player) == character do
		task.wait()
	end
	local waited = 0
	while stands and not loaded and waited < LOAD_SECONDS and bodyOf(player) == character do
		waited += task.wait()
	end
	return stands == true
end

-- The target itself, or a spot beside it while others have just arrived there: characters put into
-- each other are thrown apart. The rows go forward, the way the target looks.
local function spotAt(player: Player, target: CFrame, floating: boolean?): CFrame
	local now = os.clock()
	for key, spots in taken do
		for n, spot in spots do
			if now >= spot.untilTime or spot.player == player then
				spots[n] = nil
			end
		end
		if next(spots) == nil then
			taken[key] = nil
		end
	end
	local p = target.Position
	local key = string.format("%d %d %d", math.round(p.X), math.round(p.Y), math.round(p.Z))
	local spots = taken[key] or {}
	taken[key] = spots
	local n = 0
	while spots[n] and n < #COLUMNS * ROWS - 1 do
		n += 1
	end
	spots[n] = { player = player, untilTime = now + SPOT_SECONDS }
	if floating then
		return target + Vector3.new(0, n * FLOAT_GAP, 0)
	end
	return target * CFrame.new(COLUMNS[n % #COLUMNS + 1] * SPOT_GAP, 0, -(n // #COLUMNS) * SPOT_GAP)
end

-- To TravelView: { label, portal } at the start of a hold, { look, tilt } or {} at its end.
local function tell(player: Player, state: { label: string?, portal: boolean?, look: Vector3?, tilt: number? })
	if player.Parent == Players then
		Remotes.event("TravelState"):FireClient(player, state)
	end
end

-- Moves a living player to `target`; yields for as long as the area loads. Answers true, or false and
-- "busy" (already on a trip), "defeated" (or gone), "no_ground" (the planet is not built yet), "error" or the reason
-- of options.check.
function Travel.go(player: Player, target: CFrame, options: Options?): (boolean, string?)
	local how: Options = options or {}
	if moving[player] then
		return false, "busy"
	end
	local character, root = bodyOf(player)
	if not character or not root then
		return false, "defeated"
	end
	moving[player] = true
	local wasAnchored = root.Anchored
	root.Anchored = true
	local fine, moved, reason = pcall(function(): (boolean, string?)
		tell(player, { label = how.label or "Travelling...", portal = how.portal })
		local stands = load(player, character, target.Position)
		if bodyOf(player) ~= character then
			return false, "defeated"
		end
		if not stands then
			return false, "no_ground"
		end
		if how.check then
			local ok, why = how.check()
			if not ok then
				return false, why
			end
		end
		local Flight = require(script.Parent.Flight) -- Flight uses Travel too
		if how.via then
			Flight.teleport(player, how.via)
		end
		Flight.teleport(player, spotAt(player, target, how.floating))
		return true
	end)
	root.Anchored = wasAnchored
	moving[player] = nil
	tell(player, if fine and moved and how.turn then { look = target.LookVector, tilt = how.tilt } else {})
	pcall(function()
		-- by itself the engine may give the character to whoever stands nearest
		root:SetNetworkOwner(player)
	end)
	if not fine then
		warn("Travel failed: " .. tostring(moved))
		return false, "error"
	end
	return moved, reason
end

function Travel.start()
	Remotes.event("TravelState")
end

return Travel

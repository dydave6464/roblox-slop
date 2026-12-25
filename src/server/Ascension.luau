-- The ascension (rebirth) on the server: only at the gate in the station, and only for somebody who is
-- doing nothing else. The rules are in shared Ascension; the client draws the number over the name
-- (AscensionBadge) from the player's attribute Ascension.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ascension"))

local RANGE = 25 -- studs, as at the shops

local Ascension = {}

local function atGate(position: Vector3?): boolean
	if not position then
		return false -- defeated, or not here yet
	end
	for _, gate in CollectionService:GetTagged("AscensionGate") do
		if gate:IsDescendantOf(workspace) and (gate:GetPivot().Position - position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

-- What the player is in the middle of. The modules are required here, not at the top: they need not be
-- loaded first.
local function busy(player: Player): string?
	if require(script.Parent.Travel).isMoving(player) then
		return "travelling"
	elseif require(script.Parent.Trade).isTrading(player) then
		return "trading"
	elseif require(script.Parent.Fights).planetOf(player) then
		return "fighting"
	elseif require(script.Parent.Rolls).isRolling(player) then
		return "rolling"
	elseif require(script.Parent.Store).isBuying(player) then
		return "buying" -- "Finish your purchase first.": the Coins of a pack would come too late or be lost
	end
	return nil
end

-- `count`: the ascension the player means to reach. Returns { ascension, cube?, trail? }, or nil and
-- "bad_request", "no_profile", "too_far", "travelling", "trading", "fighting", "rolling", "buying" or a
-- reason of the rules. Nothing waits between the first check and the last change.
function Ascension.ascend(player: Player, count: any): (any, string?)
	if type(count) ~= "number" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local Flight = require(script.Parent.Flight)
	local position = Flight.position(player)
	if not atGate(position) then
		return nil, "too_far"
	end
	local doing = busy(player)
	if doing then
		return nil, doing
	end
	local given, reason = Rules.ascend(profile, count, os.time())
	if not given then
		return nil, reason
	end
	-- the last pad may be on a planet that is locked now: a fall would lead there. The next look of
	-- Flight makes the station's pad out of this.
	Flight.setReturnPoint(player, position)
	Data.changed(player)
	Progress.record(player, "ascend", 1, { ascension = given.ascension })
	task.spawn(Data.saveNow, player) -- when it fails, the autosave tries again
	return given
end

local function show(player: Player, profile)
	local count = if profile.ascension > 0 then profile.ascension else nil
	if player:GetAttribute("Ascension") ~= count then
		player:SetAttribute("Ascension", count)
	end
end

function Ascension.start()
	Data.onLoaded(show)
	Data.onChanged(show)
	Remotes.handle("Ascend", Limiter.wrap("Ascend", Ascension.ascend))
end

return Ascension

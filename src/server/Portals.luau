-- Portals between the station and the planets. World marks the middle of every disc with an invisible
-- part (tag Portal: PlaceId = where it leads, At = where it stands, Radius, Height above the ground;
-- its +Z is the side players come from). Entering is seen here, from Flight.position; a client can
-- neither ask for a trip nor report one.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Flight = require(script.Parent.Flight)
local Remotes = require(script.Parent.Remotes)
local Trade = require(script.Parent.Trade)
local Travel = require(script.Parent.Travel)
local Explore = require(ReplicatedStorage.Shared.Explore)
local Layout = require(ReplicatedStorage.Shared.Layout)

local STEP = 0.2
local DEPTH = 7 -- studs before and behind the disc that count as in it
local SWEEP = 80 -- the longest way between two looks that is flight (a boost makes 44)
local QUIET = 3 -- seconds after an arrival without another entry
local MESSAGE_GAP = 3
local HOVER = 4 -- studs above the ground at which somebody arrives
local HOME_MARGIN = 250 -- studs outside a planet from where a way home starts at its own portal
local PAD = CFrame.new(Layout.station.pad.pos.x, Layout.station.pad.pos.y + HOVER, Layout.station.pad.pos.z)
local CANNOT = "You cannot travel right now."

local Portals = {}

-- What the last look saw. `dealt` is the disc the player is still in and that has had its say: one
-- they were put into, or one that has turned them away. It works again once they have left it.
type Watch = { character: Model, moves: number, position: Vector3, dealt: BasePart? }
local watched: { [Player]: Watch } = {}
local quietUntil: { [Player]: number } = {}
local toldAt: { [Player]: number } = {}
local sent: { [Player]: string } = {}

local function discs(): { BasePart }
	local list = {}
	for _, disc in CollectionService:GetTagged("Portal") do
		if disc:IsA("BasePart") and disc:IsDescendantOf(workspace) then
			table.insert(list, disc)
		end
	end
	return list
end

-- True if somebody who flew from `from` to `to` is in the disc or went through it. A fast flyer passes
-- it between two looks.
function Portals.entered(disc: BasePart, from: Vector3, to: Vector3): boolean
	local radius = disc:GetAttribute("Radius") :: number
	local a, b = disc.CFrame:PointToObjectSpace(from), disc.CFrame:PointToObjectSpace(to)
	if math.abs(b.Z) <= DEPTH and b.X * b.X + b.Y * b.Y <= radius * radius then
		return true
	end
	if a.Z * b.Z >= 0 then
		return false
	end
	local x, y = a.X + (b.X - a.X) * a.Z / (a.Z - b.Z), a.Y + (b.Y - a.Y) * a.Z / (a.Z - b.Z)
	return x * x + y * y <= radius * radius
end

---------------------------------------------------------------- travel
-- Where somebody comes out: in front of the portal at the other end, facing away from it. nil when
-- there is no such portal, e.g. on a planet that could not be built.
local function exitTo(placeId: string, position: Vector3): CFrame?
	local at, leadsTo = placeId, "station"
	if placeId == "station" then
		at, leadsTo = "station", Layout.placeNear({ x = position.X, z = position.Z }, HOME_MARGIN) or ""
	end
	for _, disc in discs() do
		if disc:GetAttribute("At") == at and disc:GetAttribute("PlaceId") == leadsTo then
			local down = HOVER - (disc:GetAttribute("Height") :: number)
			return disc.CFrame * CFrame.new(0, down, Layout.portalArrival) * CFrame.Angles(0, math.pi, 0)
		end
	end
	return if placeId == "station" then PAD else nil
end

local function refusal(player: Player, placeId: string): string?
	local profile = Data.get(player)
	if not profile then
		return "Your data is still loading. Try again in a moment."
	end
	if Trade.isTrading(player) then
		return "Finish your trade first."
	end
	return if placeId == "station" then nil else Explore.portalRefusal(profile, placeId)
end

-- Brings a player to a planet or back to the station; yields while the area loads. Answers true, or
-- false and a text for the player. A boss fight or meditation does not stop a trip; a trade does.
function Portals.travel(player: Player, placeId: string): (boolean, string?)
	if Travel.isMoving(player) then
		return false, "You are already on your way."
	end
	local position = Flight.position(player)
	if not position then
		return false, CANNOT
	end
	local why = refusal(player, placeId)
	if why then
		return false, why
	end
	local target = exitTo(placeId, position)
	if not target then
		return false, "That portal does not work right now."
	end
	local closed: string? = nil
	local moved, reason = Travel.go(player, target, {
		-- a fall off the station must not lead back to the planet, see Plots.goTo
		via = if placeId == "station" then PAD else nil,
		label = "Travelling to " .. (if placeId == "station" then "the station" else Layout.places[placeId].name) .. "...",
		portal = true,
		turn = true,
		check = function()
			closed = refusal(player, placeId) -- a trade may have begun, or the state changed
			return closed == nil, closed
		end,
	})
	if not moved then
		return false, closed or (if reason == "no_ground" then "That planet is not ready yet. Try again in a moment." else CANNOT)
	end
	quietUntil[player] = os.clock() + QUIET
	return true
end

---------------------------------------------------------------- entering
local function enter(player: Player, disc: BasePart)
	local moved, why = Portals.travel(player, disc:GetAttribute("PlaceId") :: string)
	local now = os.clock()
	if moved or not Flight.position(player) or now - (toldAt[player] or -math.huge) < MESSAGE_GAP then
		return
	end
	toldAt[player] = now
	Remotes.event("Notify"):FireClient(player, why, "answer")
end

local function look(player: Player, list: { BasePart })
	if Travel.isMoving(player) then
		return
	end
	local position, character = Flight.position(player), player.Character
	if not position or not character then
		watched[player] = nil
		return
	end
	local last, moves = watched[player], Flight.moves(player)
	-- after a move by the server, or in a new body, being in a disc is no entry
	local put = not last or last.moves ~= moves or last.character ~= character
	local from = if put or (position - last.position).Magnitude > SWEEP then position else last.position
	local inside = nil
	for _, disc in list do
		if Portals.entered(disc, from, position) then
			inside = disc
			break
		end
	end
	local dealt = if put then inside elseif last.dealt == inside then inside else nil
	watched[player] = { character = character, moves = moves, position = position, dealt = dealt }
	if inside and inside ~= dealt and os.clock() >= (quietUntil[player] or 0) then
		watched[player].dealt = inside
		task.spawn(enter, player, inside)
	end
end

---------------------------------------------------------------- what the gates show
-- Sent on every change of the profile that changes it, whichever way that came about.
local function sendStates(player: Player, profile)
	local states, reached, key = {}, {}, ""
	for _, gate in Layout.station.gates do
		local id = gate.planetId
		states[id], reached[id] = Explore.portalState(profile, id), Explore.isDiscovered(profile, id)
		key ..= states[id] .. tostring(reached[id]) .. " "
	end
	if sent[player] ~= key then
		sent[player] = key
		Remotes.event("PortalState"):FireClient(player, states, reached)
	end
end

function Portals.start()
	Remotes.event("Notify")
	Remotes.event("PortalState")
	Data.onLoaded(sendStates)
	Data.onLoaded(function(player, profile)
		if profile.portalNews and not Explore.portalNews(profile) then
			profile.portalNews = nil
			Data.changed(player)
		end
	end)
	Remotes.on("PortalNewsSeen", function(player)
		local profile = Data.get(player)
		if profile and profile.portalNews then
			profile.portalNews = nil
			Data.changed(player)
		end
	end)
	Data.onChanged(sendStates)
	Players.PlayerRemoving:Connect(function(player)
		watched[player], quietUntil[player], toldAt[player], sent[player] = nil, nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(STEP)
			local list = discs()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(look, player, list)
				if not ok then
					warn("Portals: " .. tostring(err))
				end
			end
		end
	end)
end

return Portals

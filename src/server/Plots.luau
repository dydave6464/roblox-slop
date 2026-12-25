-- Player plots: one plot per player on the station ring, display cubes for wings.
-- World builds the plots (tag `Plot`, cubes tagged `PlotCube`); this service assigns owners and
-- mirrors the saved cube contents onto the cubes as attributes.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Layout = require(ReplicatedStorage.Shared.Layout)
local Rules = require(ReplicatedStorage.Shared.Rules)

-- "At the plot": over the platform or within this many studs of its edge (PlotUi closes its panel
-- with the same numbers).
local EDGE_MARGIN = 10
local HEIGHT_LIMIT = 40
local TELEPORT_COOLDOWN = 2
local RETRY_SECONDS = 1 -- how often waiting players are tried again (World may still be building)

local Plots = {}

local owners = {} -- plot index -> player
local plotOf = {} -- player -> plot index
local lastTeleport = {} -- player -> os.clock()
local waiting = {} -- players without a plot, in the order they asked
local gone = setmetatable({}, { __mode = "k" }) -- players who left: never given a plot again
local retrying = false

-- plot index -> Model (found through the tag, because World may build after this module starts)
local function plotModel(index)
	for _, model in CollectionService:GetTagged("Plot") do
		if model:GetAttribute("PlotIndex") == index and model:IsDescendantOf(workspace) then
			return model
		end
	end
	return nil
end

local cubeCache = {} -- model -> { [k] = cube part }
local cubesShown = {} -- model -> how many, so the second row is only touched when it changes

local function cubesOf(model)
	if cubeCache[model] then
		return cubeCache[model]
	end
	local cubes = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and CollectionService:HasTag(inst, "PlotCube") then
			local k = inst:GetAttribute("Cube")
			if type(k) == "number" then
				cubes[k] = inst
			end
		end
	end
	if next(cubes) then
		cubeCache[model] = cubes
	end
	return cubes
end

-- Shows the first `count` cubes of the plot; the others can only be of the second row (cube, pedestal
-- and glow parts carry Row2, Cube, ShownT and Solid).
local function showCubes(model, count: number)
	if cubesShown[model] == count then
		return
	end
	cubesShown[model] = count
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") and inst:GetAttribute("Row2") then
			local visible = inst:GetAttribute("Cube") <= count
			inst.Transparency = if visible then inst:GetAttribute("ShownT") or 0 else 1
			inst.CanCollide = visible and inst:GetAttribute("Solid") == true
			inst.CanQuery = inst.CanCollide
		end
	end
end

-- Copies the owner's cubes onto the plot's cube attributes (nil when empty).
local function apply(player, profile)
	local index = plotOf[player]
	local model = index and plotModel(index)
	if not model then
		return
	end
	local shown = Rules.plotCubes(profile)
	showCubes(model, shown)
	for k, cube in cubesOf(model) do
		local wing = nil
		if k <= shown then
			local id = profile.plot[tostring(k)]
			wing = id and Rules.findWing(profile, id)
		end
		cube:SetAttribute("WingType", wing and wing.wingType or nil)
		cube:SetAttribute("Mutation", wing and wing.mutation or nil)
		cube:SetAttribute("Stars", wing and (wing.stars or 0) or nil)
	end
end

local function clearPlot(index)
	local model = plotModel(index)
	if not model then
		return
	end
	model:SetAttribute("OwnerUserId", nil)
	model:SetAttribute("OwnerName", nil)
	for _, cube in cubesOf(model) do
		cube:SetAttribute("WingType", nil)
		cube:SetAttribute("Mutation", nil)
		cube:SetAttribute("Stars", nil)
	end
	showCubes(model, Catalog.constants.plotCubes)
end

local function stopWaiting(player)
	local at = table.find(waiting, player)
	if at then
		table.remove(waiting, at)
	end
end

-- Gives the player the lowest free plot, if there is one now.
local function tryAssign(player)
	if plotOf[player] or gone[player] or player.Parent ~= Players then
		stopWaiting(player)
		return
	end
	for index = 1, Catalog.constants.plotCount do
		if owners[index] == nil then
			local model = plotModel(index)
			if model then
				owners[index] = player
				plotOf[player] = index
				stopWaiting(player)
				model:SetAttribute("OwnerUserId", player.UserId)
				model:SetAttribute("OwnerName", player.Name)
				local profile = Data.get(player)
				if profile then
					apply(player, profile)
				end
				return
			end
		end
	end
end

local function serveWaiting()
	for _, player in table.clone(waiting) do
		-- one player's broken plot must not stop the others or kill the retry loop
		local ok, err = pcall(tryAssign, player)
		if not ok then
			warn("Plots: could not set up a plot for " .. player.Name .. ": " .. tostring(err))
		end
	end
end

-- Queues the player for a plot. Safe to call more than once; each player holds at most one.
local function request(player)
	if plotOf[player] or gone[player] or player.Parent ~= Players or table.find(waiting, player) then
		return
	end
	table.insert(waiting, player)
	serveWaiting()
	if #waiting > 0 and not retrying then
		retrying = true
		task.spawn(function()
			while #waiting > 0 do
				task.wait(RETRY_SECONDS)
				serveWaiting()
			end
			retrying = false
		end)
	end
end

local function release(player)
	gone[player] = true
	stopWaiting(player)
	local index = plotOf[player]
	plotOf[player] = nil
	lastTeleport[player] = nil
	if index and owners[index] == player then
		owners[index] = nil
		clearPlot(index)
		serveWaiting() -- the freed plot goes to whoever has waited longest
	end
end

-- The player's plot model if the player is at it (see EDGE_MARGIN), else nil, reason.
local function nearOwnPlot(player)
	local index = plotOf[player]
	if not index then
		return nil, "no_plot"
	end
	local model = plotModel(index)
	local platform = model and model:FindFirstChild("Platform")
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not platform or not position then
		return nil, "too_far"
	end
	local at = platform.CFrame:PointToObjectSpace(position)
	local outX = math.max(math.abs(at.X) - platform.Size.X / 2, 0)
	local outZ = math.max(math.abs(at.Z) - platform.Size.Z / 2, 0)
	if outX * outX + outZ * outZ > EDGE_MARGIN * EDGE_MARGIN or math.abs(at.Y) > HEIGHT_LIMIT then
		return nil, "too_far"
	end
	return model
end

-- The player's plot and its cubes by number; nil while there is none.
function Plots.of(player)
	local index = plotOf[player]
	local model = index and plotModel(index)
	if not model then
		return nil
	end
	return model, cubesOf(model)
end

function Plots.place(player, cube, wingId)
	if type(cube) ~= "number" or type(wingId) ~= "string" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local model, reason = nearOwnPlot(player)
	if not model then
		return nil, reason
	end
	local ok, why = Rules.placeWing(profile, cube, wingId)
	if not ok then
		return nil, why
	end
	Data.changed(player)
	local wing = Rules.findWing(profile, wingId)
	Progress.record(player, "display", 1, { cube = cube, wingType = wing.wingType, mutation = wing.mutation })
	return true
end

function Plots.clear(player, cube)
	if type(cube) ~= "number" then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local model, reason = nearOwnPlot(player)
	if not model then
		return nil, reason
	end
	local ok, why = Rules.clearCube(profile, cube)
	if not ok then
		return nil, why
	end
	Data.changed(player)
	return true
end

function Plots.goTo(player)
	local index = plotOf[player]
	local model = index and plotModel(index)
	if not model then
		return nil, "no_plot"
	end
	local now = os.clock()
	if lastTeleport[player] and now - lastTeleport[player] < TELEPORT_COOLDOWN then
		return nil, "cooldown"
	end
	lastTeleport[player] = now
	-- at the end of the walkway, facing away from the station: the cubes and beside them the panel. The camera turns
	-- there too, or the panel is behind it for who came from the other side, and shows no prompt.
	local arrival = Layout.plotArrival
	local target = model:GetPivot() * CFrame.new(arrival.x, 4, arrival.z) * CFrame.Angles(0, math.pi + math.rad(arrival.turn), 0)
	-- Flight returns a player who falls into the void to the last landing pad. Passing through the
	-- station pad on the way makes that the station, not the planet the player came from.
	local pad = Layout.station.pad.pos
	local moved, reason = require(script.Parent.Travel).go(player, target, {
		via = CFrame.new(pad.x, pad.y + 4, pad.z),
		label = "Travelling to your plot...",
		turn = true,
		tilt = arrival.tilt,
	})
	if not moved then
		return nil, reason
	end
	return true
end

function Plots.start()
	Remotes.handle("PlaceWing", Limiter.wrap("PlaceWing", Plots.place))
	Remotes.handle("ClearCube", Limiter.wrap("ClearCube", Plots.clear))
	Remotes.handle("GoToPlot", Plots.goTo)
	Players.PlayerAdded:Connect(request)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		request(player)
	end
	Data.onLoaded(function(player, profile)
		request(player)
		if plotOf[player] then
			apply(player, profile)
		end
	end)
	Data.onChanged(function(player, profile)
		if plotOf[player] then
			apply(player, profile)
		end
	end)
end

return Plots

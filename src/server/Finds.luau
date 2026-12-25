-- The small finds of open space in play: Drift Chests, Star Ore, Lost Beacons and Slipstream Rings.
-- They stand only in the cells near players and are built a few at a time. Looks: FindBuilder;
-- bookkeeping: FindRules; mining: Mining.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local FindBuilder = require(script.Parent.FindBuilder)
local Guard = require(script.Parent.Guard)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Explore = require(ReplicatedStorage.Shared.Explore)
local FindRules = require(ReplicatedStorage.Shared.FindRules)
local Format = require(ReplicatedStorage.Shared.Format)

local Finds = {}

local RING_INTERVAL = 0.2
local CELL_INTERVAL = 1
local FRAME_BUDGET = 0.001 -- seconds a frame may spend on building and removing
local PROMPT_SLACK = 12 -- studs beyond the prompt's own range: about 0.1 s of flight
local PROMPT_GAP = 0.5 -- seconds between two prompts of one player
local BOOST_FACTOR, BOOST_SECONDS = 2, 4

local cells = {} -- key -> cell of FindRules.updateCells
local standing = {} -- findId -> { find, model, node? }, the finds that are built
local rings = {} -- findId -> find, the rings among them
local jobs, nextJob = {}, 1 -- { cell, find } to build or { model } to remove, in order
local hiddenOres = {} -- findId -> { cell, find }: mined asteroids whose cell is there

local claims = FindRules.newClaims()
local ores = {}
local passes = {} -- [player] = ring times
local trails = {} -- [player] = { pos, at }: the last trusted position, for the rings
local lastPositions = {} -- [player] = the last known position; a defeated player still sees the finds
local lastPrompt = {} -- [player] = os.clock()
local beacons = {} -- [player] = { id, point }: the beacon that is their return point

local folder: Folder

-- required here, not at the top: these need not be loaded first
local function flight()
	return require(script.Parent.Flight)
end

local function mining()
	return require(script.Parent.Mining)
end

local function plain(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

local function notify(player, text: string, kind: string)
	Remotes.event("Notify"):FireClient(player, text, kind)
end

---------------------------------------------------------------- building and removing
local function build(cell, find)
	-- the cell may have gone, or gone and come back, since this was queued
	if cells[cell.key] ~= cell or standing[find.id] then
		return
	end
	if find.kind == "star_ore" and not FindRules.oreReady(ores, find.id, os.clock()) then
		hiddenOres[find.id] = { cell = cell, find = find }
		return
	end
	local built = FindBuilder.build(find)
	if built.node then
		local node = built.node
		node:SetAttribute("ByVisitor", "uncommon")
		node:SetAttribute("Respawn", FindRules.ORE_SECONDS)
		CollectionService:AddTag(node, "OreNode")
	end
	CollectionService:AddTag(built.model, "Find")
	built.model.Parent = folder
	standing[find.id] = { find = find, model = built.model, node = built.node }
	if find.kind == "slipstream_ring" then
		rings[find.id] = find
	end
end

local function takeAway(find)
	hiddenOres[find.id] = nil
	rings[find.id] = nil
	local entry = standing[find.id]
	if not entry then
		return
	end
	standing[find.id] = nil
	if entry.node then
		local _, readyAt = mining().nodeHealth(entry.node)
		if readyAt then
			FindRules.rememberOre(ores, find.id, readyAt)
		end
	end
	table.insert(jobs, { model = entry.model })
end

-- Works through the queue for at most FRAME_BUDGET seconds.
local function work()
	local started = os.clock()
	while jobs[nextJob] do
		local job = jobs[nextJob]
		nextJob += 1
		local ok, err = pcall(function()
			if job.model then
				job.model:Destroy()
			else
				build(job.cell, job.find)
			end
		end)
		if not ok then
			warn("Finds: could not build or remove one: " .. tostring(err))
		end
		if os.clock() - started >= FRAME_BUDGET then
			break
		end
	end
	if not jobs[nextJob] then
		jobs, nextJob = {}, 1
	end
end

local function lookWhere(player)
	local position = flight().position(player)
	if position then
		lastPositions[player] = plain(position)
	end
end

local function updateCells()
	local positions = {}
	for _, player in Players:GetPlayers() do
		Guard.run("Finds: the cell update", player, lookWhere, player)
		table.insert(positions, lastPositions[player])
	end
	local added, removed = FindRules.updateCells(cells, positions)
	for _, cell in removed do
		for _, find in cell.finds do
			takeAway(find)
		end
	end
	for _, cell in added do
		for _, find in cell.finds do
			table.insert(jobs, { cell = cell, find = find })
		end
	end
	local now = os.clock()
	for id, hidden in hiddenOres do
		if FindRules.oreReady(ores, id, now) then
			hiddenOres[id] = nil
			table.insert(jobs, hidden)
		end
	end
	FindRules.sweepOres(ores, now)
end

---------------------------------------------------------------- Drift Chest
local function openChest(player, find)
	local profile = Data.get(player)
	if not profile then
		return
	end
	-- only this player's client hears which chest it was; it then shows it empty
	if not FindRules.claim(claims, player.UserId, find.id) then
		Remotes.event("FindOpened"):FireClient(player, find.id, false)
		notify(player, "You have already opened this chest", "answer")
		return
	end
	local coins, bonus = Explore.openDriftChest(profile, os.time())
	Data.changed(player)
	Progress.record(player, "chest", 1, { kind = "drift", id = find.id })
	Remotes.event("FindOpened"):FireClient(player, find.id, true)
	local which = if bonus then ` (Daily bonus {bonus}/{Explore.DRIFT_BONUSES})` else " (no daily bonus left today)"
	notify(player, "Drift Chest: +" .. Format.short(coins) .. " Coins" .. which, "good")
end

---------------------------------------------------------------- Lost Beacon
-- Shows the nearest hidden place that is neither found nor shown yet on the player's star map. False
-- if there is none left, or the map's server module is not there.
local function reveal(player, find): boolean
	local module = script.Parent:FindFirstChild("MapServer")
	if not module then
		return false
	end
	local ok, result = pcall(function()
		return require(module).revealNearest(player, find.pos)
	end)
	if not ok then
		warn("Finds: the star map shows no place: " .. tostring(result))
	end
	return ok and type(result) == "string"
end

-- The attribute LitBeacon tells the client which beacon to show lit.
local function setBeacon(player, beacon)
	beacons[player] = beacon
	player:SetAttribute("LitBeacon", beacon and beacon.id)
end

local function lightBeacon(player, find)
	local point = FindRules.beaconPoint(find)
	if not flight().setReturnPoint(player, Vector3.new(point.x, point.y, point.z)) then
		notify(player, "The beacon stays dark. Try again.", "bad")
		return
	end
	setBeacon(player, { id = find.id, point = flight().returnPoint(player) })
	if reveal(player, find) then
		notify(player, "Beacon lit: you return here. Your star map shows a new signal.", "good")
	else
		notify(player, "Beacon lit: you return here if you are defeated.", "good")
	end
end

-- Flight drops a return point by itself, for example at a landing pad. The Star Arena only puts it aside.
local function checkBeacons()
	for player, beacon in beacons do
		Guard.run("Finds: the beacon check", player, function()
			local point = flight().returnPoint(player) or require(script.Parent.Arena).keptBeacon(player)
			if point ~= beacon.point then
				setBeacon(player, nil)
			end
		end)
	end
end

---------------------------------------------------------------- prompts
local USE = { drift_chest = openChest, lost_beacon = lightBeacon }

function Finds.onPrompt(prompt, player)
	local model = prompt:FindFirstAncestorOfClass("Model")
	local entry = model and standing[model:GetAttribute("FindId")]
	if not entry or entry.model ~= model or not USE[entry.find.kind] then
		return
	end
	local now = os.clock()
	if now - (lastPrompt[player] or -math.huge) < PROMPT_GAP then
		return
	end
	local position = flight().position(player)
	if not position then
		return
	end
	local pos = entry.find.pos
	local range = FindBuilder.PROMPT_RANGE[entry.find.kind] + PROMPT_SLACK
	if not ((position - Vector3.new(pos.x, pos.y, pos.z)).Magnitude <= range) then
		return
	end
	lastPrompt[player] = now
	USE[entry.find.kind](player, entry.find)
end

---------------------------------------------------------------- rings
local function checkRingsOf(player, now: number)
	local position = flight().position(player)
	local before = trails[player]
	if not position then
		trails[player] = nil
		return
	end
	local after = { pos = plain(position), at = now }
	trails[player] = after
	if not before then
		return
	end
	for id, ring in rings do
		if
			FindRules.crosses(before.pos, after.pos, ring, now - before.at)
			and FindRules.ringReady(passes, player, id, now)
			and flight().allowBoost(player, BOOST_FACTOR, BOOST_SECONDS)
		then
			FindRules.ringUsed(passes, player, id, now)
			Progress.record(player, "ring", 1)
		end
	end
end

local function checkRings()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		Guard.run("Finds: the ring check", player, checkRingsOf, player, now)
	end
end

---------------------------------------------------------------- start
-- For play tests in Studio: how much is there and remembered.
function Finds.stats()
	local function count(tbl)
		local n = 0
		for _ in tbl do
			n += 1
		end
		return n
	end
	return {
		cells = count(cells),
		standing = count(standing),
		queued = #jobs - nextJob + 1,
		models = #folder:GetChildren(),
		ores = count(ores),
		hiddenOres = count(hiddenOres),
	}
end

function Finds.start()
	Remotes.event("Notify")
	Remotes.event("FindOpened")
	Remotes.event("FindsOpened")
	local old = workspace:FindFirstChild("Finds")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Finds"
	folder.Parent = workspace

	ProximityPromptService.PromptTriggered:Connect(Finds.onPrompt)
	Players.PlayerAdded:Connect(function(player)
		FindRules.claimsBack(claims, player.UserId)
		-- a client that comes back shows its chests empty; the event waits until it listens
		local ids = FindRules.openedChests(claims, player.UserId)
		if #ids > 0 then
			Remotes.event("FindsOpened"):FireClient(player, ids)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		FindRules.claimsLeft(claims, player.UserId)
		for _, byPlayer in { passes, trails, lastPositions, lastPrompt, beacons } do
			byPlayer[player] = nil
		end
	end)

	task.spawn(function()
		local sinceCells = CELL_INTERVAL
		while true do
			sinceCells += task.wait(RING_INTERVAL)
			Guard.run("Finds: the ring check", nil, checkRings)
			if sinceCells >= CELL_INTERVAL then
				sinceCells = 0
				Guard.run("Finds: the cell update", nil, updateCells)
				Guard.run("Finds: the beacon check", nil, checkBeacons)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait()
			if jobs[nextJob] then
				work()
			end
		end
	end)
end

return Finds

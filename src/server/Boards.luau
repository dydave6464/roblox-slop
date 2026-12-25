-- Leaderboards over all servers: writes what the players here have, reads the best and tells every
-- client. Studio reads but never writes. A profile that Debug has changed (profile.debugged) is never
-- written or shown, and rows it had are taken off.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage.Shared.Boards)

local FIRST_SECONDS = 5 -- after the start of a server
local EVERY_SECONDS = 120
local ATTEMPTS = 3
local RETRY_SECONDS = 2 -- longer each time
local BUDGET_WAIT_SECONDS = 300 -- many leaving at once: an empty server may write 30 values a minute
local SHUTDOWN_WAIT_SECONDS = 20
local GONE = 0 -- wanted for a row that must not be there

local Boards = {}

local stored = {} -- [board id] = { rows = { { id, value } }, best first, least }, as read last
local names = {} -- [user id] = display name, of the rows shown
local states = {} -- [user id] = { wanted, written, busy: all by board id, left }
local writing = 0
local ready = false -- after the first reading, good or bad

local function storeOf(boardId: string)
	return DataStoreService:GetOrderedDataStore(Rules.list[boardId].store)
end

-- The test players of Studio have ids below 0.
local function counts(player, profile): boolean
	return player.UserId > 0 and not profile.debugged
end

---------------------------------------------------------------- writing
-- Names of DataStoreRequestType, looked up when they are needed: one that Roblox drops must not stop this module.
local WRITE = { "OrderedWrite", "OrderedRead" } -- UpdateAsync needs both
local REMOVE = { "OrderedRemove" }

local function waitForBudget(kinds): boolean
	local deadline = os.clock() + BUDGET_WAIT_SECONDS
	while true do
		local ok, enough = pcall(function()
			for _, kind in kinds do
				if DataStoreService:GetRequestBudgetForRequestType((Enum.DataStoreRequestType :: any)[kind]) <= 0 then
					return false
				end
			end
			return true
		end)
		if not ok or enough then
			return true
		elseif os.clock() >= deadline then
			return false
		end
		task.wait(1)
	end
end

-- Brings one value into the store, or takes the row off. All values only grow, so a higher one there is
-- newer, from another server, and stays.
local function write(userId: number, boardId: string, state)
	local fails, message = 0, "no budget"
	while state.wanted[boardId] ~= state.written[boardId] and fails < ATTEMPTS do
		if fails > 0 then
			task.wait(RETRY_SECONDS * fails)
		end
		local ok = waitForBudget(if state.wanted[boardId] == GONE then REMOVE else WRITE)
		local value = state.wanted[boardId]
		if ok then
			ok, message = pcall(function()
				local store, key = storeOf(boardId), tostring(userId)
				if value == GONE then
					store:RemoveAsync(key)
					return
				end
				store:UpdateAsync(key, function(old)
					return if type(old) == "number" and old >= value then nil else value
				end)
			end)
		end
		if ok then
			state.written[boardId], fails = value, 0
		else
			fails += 1
		end
	end
	if fails > 0 then
		warn("Boards: could not write " .. boardId .. " of " .. userId .. ": " .. tostring(message))
	end
end

local function save(player, profile)
	if RunService:IsStudio() or player.UserId <= 0 then
		return
	end
	local userId = player.UserId
	local state = states[userId] or { wanted = {}, written = {}, busy = {}, left = false }
	states[userId] = state
	state.left = Data.get(player) == nil
	for _, boardId in Rules.order do
		local value = if counts(player, profile) then Rules.value(boardId, profile) else GONE
		if value <= 0 and not profile.debugged then
			continue -- nothing yet
		end
		state.wanted[boardId] = value
		if state.busy[boardId] or state.written[boardId] == value then
			continue
		end
		state.busy[boardId] = true
		writing += 1
		task.spawn(function()
			write(userId, boardId, state)
			state.busy[boardId] = nil
			writing -= 1
			if state.left and next(state.busy) == nil and states[userId] == state then
				states[userId] = nil
			end
		end)
	end
	if state.left and next(state.busy) == nil then
		states[userId] = nil
	end
end

-- A profile that breaks the count of one player must not stop the boards of the whole server.
local function saveAll()
	for _, player in Players:GetPlayers() do
		local profile = Data.get(player)
		if profile then
			Guard.run("Boards: saving", player, save, player, profile)
		end
	end
end

-- For showing: such a player has nothing to show.
local function valueOf(boardId: string, profile): number
	local ok, value = pcall(Rules.value, boardId, profile)
	return if ok then value else 0
end

---------------------------------------------------------------- reading and telling
local function read(boardId: string)
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			local page = storeOf(boardId):GetSortedAsync(false, Rules.fetched):GetCurrentPage()
			local rows = {}
			for _, entry in page do
				local id = tonumber(entry.key)
				if id then
					table.insert(rows, { id = id, value = entry.value })
				end
			end
			-- behind a full page nobody knows who else there is, also if a row of it is left out
			return { rows = rows, least = if #page >= Rules.fetched then page[#page].value else 0 }
		end)
		if ok then
			stored[boardId] = result
			return
		elseif attempt == ATTEMPTS then
			warn("Boards: could not read " .. boardId .. ": " .. tostring(result))
		else
			task.wait(RETRY_SECONDS * attempt)
		end
	end
end

-- Every board as it is now: { rows, places }. A board that was never read is missing; in Studio it shows
-- the players who are here.
local function current()
	local studio = RunService:IsStudio()
	local boards = {}
	for _, boardId in Rules.order do
		if stored[boardId] or studio then
			local page = stored[boardId] or { rows = {}, least = 0 }
			local present, hidden = {}, {}
			for _, player in Players:GetPlayers() do
				local profile = Data.get(player)
				if profile and (studio or counts(player, profile)) then
					table.insert(present, { id = player.UserId, value = valueOf(boardId, profile) })
				elseif profile then
					hidden[player.UserId] = true -- its row may still have been there when the page was read
				end
			end
			local others = {}
			for _, row in page.rows do
				if not hidden[row.id] then
					table.insert(others, row)
				end
			end
			local rows, places = Rules.merge(others, present, page.least)
			boards[boardId] = { rows = table.move(rows, 1, Rules.shown, 1, {}), places = places }
		end
	end
	return boards
end

local function learnNames(boards)
	local known, missing = {}, {}
	for _, board in boards do
		for _, row in board.rows do
			local player = Players:GetPlayerByUserId(row.id)
			known[row.id] = if player then player.DisplayName else names[row.id]
			if not known[row.id] and not table.find(missing, row.id) then
				table.insert(missing, row.id)
			end
		end
	end
	names = known
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok then
		for _, info in infos do
			known[info.Id] = info.DisplayName
		end
	end -- else they are "Player" until the next round
end

-- Sent to a client: { [board id] = { rows = { { id, name, text } }, place?, text? } }, the last two of
-- the player themself; without a place it is behind the rows that were read.
local function tell(player, boards)
	local profile = Data.get(player)
	local out = {}
	for boardId, board in boards do
		if not board.shown then
			board.shown = {}
			for i, row in board.rows do
				local here = Players:GetPlayerByUserId(row.id)
				local name = if here then here.DisplayName else names[row.id]
				board.shown[i] = { id = row.id, name = name or "Player", text = Rules.text(boardId, row.value) }
			end
		end
		local value = if profile then valueOf(boardId, profile) else 0
		out[boardId] = {
			rows = board.shown,
			place = board.places[player.UserId],
			text = if value > 0 then Rules.text(boardId, value) else nil,
		}
	end
	Remotes.event("Boards"):FireClient(player, out)
end

local function refresh()
	for _, boardId in Rules.order do
		read(boardId)
	end
	learnNames(current())
	ready = true
	local boards = current() -- learning the names took a moment
	for _, player in Players:GetPlayers() do
		tell(player, boards)
	end
end

local function loop()
	task.wait(FIRST_SECONDS)
	while true do
		saveAll()
		local ok, err = pcall(refresh)
		if not ok then
			warn("Boards: " .. tostring(err))
		end
		task.wait(EVERY_SECONDS)
	end
end

local function onShutdown()
	saveAll() -- those Data has not let go yet; for the others onLeaving has run
	local deadline = os.clock() + SHUTDOWN_WAIT_SECONDS
	while writing > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

function Boards.start()
	Remotes.event("Boards")
	Data.onLoaded(function(player)
		if ready then
			tell(player, current())
		end
	end)
	Data.onLeaving(save) -- does not wait: the profile's own save comes first
	game:BindToClose(onShutdown)
	task.spawn(loop)
end

return Boards

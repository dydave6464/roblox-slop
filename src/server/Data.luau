-- Loads, holds and saves player profiles. One DataStore record per player,
-- guarded by a session lock so two servers never hold the same profile.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Profile = require(ReplicatedStorage.Shared.Profile)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Remotes = require(script.Parent.Remotes)

local STORE_NAME = "WingsV1"
-- A lock this old is of a server that has crashed, or cannot reach the store: another one may take it. The first is
-- refused from then on (writeProfile), so a profile never has two servers that write it. AUTOSAVE_SECONDS is short
-- enough for three rounds to fail before that.
local LOCK_STALE_SECONDS = 240
local LOCK_WAIT_SECONDS = 5
local LOCK_ATTEMPTS = 3
local LOAD_ATTEMPTS = 3
local LOAD_RETRY_SECONDS = 2
local SAVE_ATTEMPTS = 3
local RELEASE_ATTEMPTS = 3
-- A final save is never given up: dropping it would undo trades and progress.
local FINAL_SAVE_ATTEMPTS = math.huge
local FINAL_SAVE_WARN_ATTEMPT = 8
local FINAL_SAVE_MAX_WAIT = 8
-- Every profile, also a clean one, for its lock: 12 writes a minute of the 180 that a server with 12 players has.
local AUTOSAVE_SECONDS = 60
local SHUTDOWN_WAIT_SECONDS = 25
local PREVIOUS_SESSION_WAIT_SECONDS = 30
local LEAVING_CALLBACK_WAIT_SECONDS = 2
-- Finished trades whose other side may not be saved yet: how long the other player has to come back.
local TRADE_KEPT_SECONDS = 180 * 24 * 60 * 60
local TRADES_KEPT = 2000 -- only a guard against a huge record
local SEND_INTERVAL = 0.1 -- at most 10 profile sends per second per player

local KICK_LOAD_FAILED = "Could not load your data. Please rejoin."
local KICK_LOCKED = "Your data is still saving from another server. Please rejoin in a moment."
local KICK_TWICE = "You joined this server again."
local KICK_LOST_LOCK = "Your data was opened on another server. Please rejoin."

local Data = {}

local profileEvent = Remotes.event("Profile")

-- Identifies this server in lock records. JobId is empty in Studio.
local OWNER_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

local weak = { __mode = "k" }
local profiles = {} -- [Player] = profile, only while loaded and present
local leaving = setmetatable({}, weak) -- [Player] = true once leave handling has begun
local revoked = setmetatable({}, weak) -- [Player] = true once another server took the lock
local sendScheduled = setmetatable({}, weak)
local lastSent = setmetatable({}, weak) -- [Player] = os.clock() of the last send
local clientHas = setmetatable({}, weak) -- [Player] = a copy of the profile as their client has it
local saving = setmetatable({}, weak) -- [Player] = true while a save is in flight
local loadedCallbacks = {}
local leavingCallbacks = {}
local changedCallbacks = {}
local newest = setmetatable({}, { __mode = "v" }) -- [userId] = the player who joined last with it
local busy = {} -- [userId] = number of loads and leaves in flight for that user
local activeWork = 0
local shuttingDown = false
local shutdownDeadline = 0

-- DataStore access with an in-memory fallback for Studio ----------------------

local store = nil
local useMemory = false
local anyStoreSuccess = false
local memory = {}

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local function memoryUpdate(key, transform)
	local result = transform(deepCopy(memory[key]))
	if result ~= nil then
		memory[key] = deepCopy(result)
	end
	return true, result
end

-- Returns ok, newValue. transform(old) returns the new value, or nil to cancel
-- (a cancelled update still returns ok, so callers record refusals themselves).
local function updateAsync(key, transform)
	if useMemory then
		return memoryUpdate(key, transform)
	end
	local ok, result = pcall(function()
		if store == nil then
			store = DataStoreService:GetDataStore(STORE_NAME)
		end
		return store:UpdateAsync(key, transform)
	end)
	if ok then
		anyStoreSuccess = true
		return true, result
	end
	if RunService:IsStudio() and not anyStoreSuccess then
		warn("DataStore unavailable (" .. tostring(result) .. "). Using in-memory data for this session.")
		useMemory = true
		return memoryUpdate(key, transform)
	end
	return false, result
end

local function keyFor(player: Player): string
	return "p_" .. player.UserId
end

local function lockedByOther(record): boolean
	return type(record) == "table"
		and record.lockedBy ~= nil
		and record.lockedBy ~= OWNER_ID
		and os.time() - (record.lockedAt or 0) < LOCK_STALE_SECONDS
end

local function beginWork(userId: number)
	busy[userId] = (busy[userId] or 0) + 1
	activeWork += 1
end

local function endWork(userId: number)
	local left = (busy[userId] or 1) - 1
	busy[userId] = if left > 0 then left else nil
	activeWork -= 1
end

-- Loading ---------------------------------------------------------------------

-- Returns "ok", profile | "locked" | "error".
local function tryLoad(key: string)
	local outcome = "error"
	local saved = nil
	local ok = updateAsync(key, function(old)
		if lockedByOther(old) then
			outcome = "locked"
			return nil
		end
		outcome = "ok"
		local record = if type(old) == "table" then old else {}
		saved = record.profile
		record.lockedBy = OWNER_ID
		record.lockedAt = os.time()
		return record
	end)
	if not ok then
		return "error"
	end
	if outcome == "ok" then
		return "ok", saved
	end
	return outcome
end

-- Clears our lock on a record without touching its profile. Safe to call when
-- we are unsure whether we hold the lock: it only clears our own. Retried a
-- few times (within the shutdown deadline) so a failed call cannot strand the lock.
local function releaseLock(key: string): boolean
	for attempt = 1, RELEASE_ATTEMPTS do
		local ok = updateAsync(key, function(old)
			if type(old) == "table" and old.lockedBy == OWNER_ID then
				old.lockedBy = nil
				return old
			end
			return nil
		end)
		if ok then
			return true
		end
		if attempt < RELEASE_ATTEMPTS then
			if shuttingDown and os.clock() + attempt >= shutdownDeadline then
				break
			end
			task.wait(attempt)
		end
	end
	warn("Could not release the lock on " .. key)
	return false
end

-- Trades ----------------------------------------------------------------------
--
-- A trade changes two records, and the server can die between the two saves. So both are first saved with
-- `tradePending` = { id, with, server, gave, got }: everything needed to make this side of it. After the swap a
-- profile has the trade's id in `tradesDone` instead. The trade counts from the first save that lands with it: whoever
-- is loaded with a pending trade looks at the other record, and makes his side if it is done there.

-- Is the trade done in the other record? If not it never will be: the server that made it loses that record's lock,
-- so a save of it that is still on its way is refused. Returns nil when the store cannot tell.
local function tradeCounts(pending): boolean?
	local done = false
	local ok = updateAsync("p_" .. pending.with, function(old)
		local other = if type(old) == "table" and type(old.profile) == "table" then old.profile else {}
		done = other.tradesDone ~= nil and other.tradesDone[pending.id] ~= nil
		local theirs = other.tradePending
		if not done and theirs and theirs.id == pending.id and old.lockedBy == pending.server then
			old.lockedBy = nil
			return old
		end
		return nil
	end)
	return if ok then done else nil
end

-- Settles the trade that this player's saved profile was in when its server died. False when the store cannot tell.
local function settleTrade(saved, userId: number): boolean
	local pending = if type(saved) == "table" then saved.tradePending else nil
	if pending == nil then
		return true
	end
	local counts = tradeCounts(pending)
	if counts then
		Rules.finishTrade(saved, pending, userId, pending.with)
	end
	if counts ~= nil then
		saved.tradePending = nil
	end
	return counts ~= nil
end

-- Before the first save of a trade: `sideA` and `sideB` are what each gives and gets. Returns the trade's id.
function Data.tradePending(profileA, userA: number, sideA, profileB, userB: number, sideB): string
	local id = HttpService:GenerateGUID(false)
	profileA.tradePending = { id = id, with = userB, server = OWNER_ID, gave = sideA.gave, got = sideA.got }
	profileB.tradePending = { id = id, with = userA, server = OWNER_ID, gave = sideB.gave, got = sideB.got }
	return id
end

-- With the swap, before anything yields.
function Data.tradeDone(profile, id: string)
	profile.tradePending = nil
	local done, now = profile.tradesDone or {}, os.time()
	done[id] = now
	local ids = {}
	for one, at in done do
		if type(at) ~= "number" then
			done[one] = now -- without a time: kept from now on
		elseif now - at > TRADE_KEPT_SECONDS then
			done[one] = nil
			continue
		end
		table.insert(ids, one)
	end
	if #ids > TRADES_KEPT then
		table.sort(ids, function(a, b)
			return done[a] > done[b]
		end)
		for i = TRADES_KEPT + 1, #ids do
			done[ids[i]] = nil
		end
	end
	profile.tradesDone = done
end

-- The other side is saved: nobody will ask this profile about the trade any more.
function Data.tradeSettled(profile, id: string)
	local done = profile.tradesDone
	if done then
		done[id] = nil
		profile.tradesDone = if next(done) ~= nil then done else nil
	end
end

-- Returns the profile, or nil plus the kick message.
local function loadProfile(player: Player)
	local key = keyFor(player)
	local errors = 0
	local lockWaits = 0
	while player.Parent ~= nil and not shuttingDown do
		local status, saved = tryLoad(key)
		if status == "ok" and settleTrade(saved, player.UserId) then
			return Profile.reconcile(saved)
		elseif status == "locked" then
			if lockWaits >= LOCK_ATTEMPTS then
				return nil, KICK_LOCKED
			end
			lockWaits += 1
			task.wait(LOCK_WAIT_SECONDS)
		else
			errors += 1
			if status == "ok" or errors >= LOAD_ATTEMPTS then
				-- taken by tryLoad, or perhaps by a call that failed only on its way back; he may leave before
				-- the next attempt
				releaseLock(key)
			end
			if errors >= LOAD_ATTEMPTS then
				return nil, KICK_LOAD_FAILED
			end
			task.wait(LOAD_RETRY_SECONDS)
		end
	end
	if errors > 0 then
		releaseLock(key) -- he left between two attempts
	end
	return nil, nil
end

-- Saving ----------------------------------------------------------------------

-- Writes the profile. `release` also clears the session lock. Returns
-- success, refused. A refusal (the stored lock is not ours) is not retried.
local function writeProfile(key: string, profile, release: boolean)
	local attempts = if release then FINAL_SAVE_ATTEMPTS else SAVE_ATTEMPTS
	local warned = false
	for attempt = 1, attempts do
		local refused = false
		local ok = updateAsync(key, function(old)
			-- Only the load path may take a free or stale lock. A save writes
			-- only while the stored lock is still ours.
			if type(old) ~= "table" or old.lockedBy ~= OWNER_ID then
				refused = true
				return nil
			end
			refused = false
			return {
				profile = Profile.toSave(profile),
				lockedBy = if release then nil else OWNER_ID,
				lockedAt = os.time(),
			}
		end)
		if ok and refused then
			warn("Not saving " .. key .. ": the stored lock is not ours")
			return false, true
		elseif ok then
			return true, false
		end
		if release and attempt == FINAL_SAVE_WARN_ATTEMPT then
			warned = true
			warn("Could not save " .. key .. " yet, still trying")
		end
		if attempt < attempts then
			local pause = if release then math.min(2 ^ (attempt - 1), FINAL_SAVE_MAX_WAIT) else attempt
			if shuttingDown and os.clock() + pause >= shutdownDeadline then
				break
			end
			task.wait(pause)
		end
	end
	if not warned then
		warn("Could not save " .. key)
	end
	return false, false
end

local function waitForSave(player: Player)
	while saving[player] do
		task.wait()
	end
end

-- Another server owns this profile now: stop saving this session and kick.
local function revoke(player: Player)
	if revoked[player] then
		return
	end
	revoked[player] = true
	warn("Session lost its lock: " .. keyFor(player))
	if player.Parent ~= nil then
		player:Kick(KICK_LOST_LOCK)
	end
end

-- Returns true only when the write landed.
function Data.saveNow(player: Player): boolean
	local profile = profiles[player]
	if profile == nil or revoked[player] then
		return false
	end
	waitForSave(player)
	-- The session may have ended while we waited.
	if profiles[player] ~= profile or revoked[player] or leaving[player] then
		return false
	end
	saving[player] = true
	local ok, refused = writeProfile(keyFor(player), profile, false)
	saving[player] = nil
	if refused then
		revoke(player)
	end
	return ok
end

-- Runs onLeaving callbacks, each in its own thread, waiting at most a
-- couple of seconds in total so a slow callback cannot delay the save.
local function runLeavingCallbacks(player: Player, profile)
	local pending = 0
	for _, callback in leavingCallbacks do
		pending += 1
		task.spawn(function()
			local ok, err = pcall(callback, player, profile, revoked[player] == true)
			if not ok then
				warn("Data.onLeaving callback failed: " .. tostring(err))
			end
			pending -= 1
		end)
	end
	local deadline = os.clock() + LEAVING_CALLBACK_WAIT_SECONDS
	while pending > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
end

local function leave(player: Player)
	if leaving[player] then
		return
	end
	leaving[player] = true
	local profile = profiles[player]
	if profile == nil then
		return -- never loaded: nothing to save
	end
	local userId = player.UserId
	beginWork(userId)
	profiles[player] = nil
	profile.tradePending = nil -- without him it is not made; the last save must not ask the other record about it
	runLeavingCallbacks(player, profile)
	waitForSave(player)
	if not revoked[player] then
		saving[player] = true
		writeProfile(keyFor(player), profile, true)
		saving[player] = nil
	end
	sendScheduled[player] = nil
	lastSent[player], clientHas[player] = nil, nil
	endWork(userId)
end

-- Public API ------------------------------------------------------------------

function Data.get(player: Player)
	return profiles[player]
end

local function runLoaded(callback, player, profile)
	task.spawn(function()
		local ok, err = pcall(callback, player, profile)
		if not ok then
			warn("Data.onLoaded callback failed: " .. tostring(err))
		end
	end)
end

-- callback(player, profile) runs for each load, including players already loaded.
function Data.onLoaded(callback)
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		runLoaded(callback, player, profile)
	end
end

-- callback(player, profile, lost) runs when a player leaves, before the final save. lost: another server owns the
-- profile by now, and nothing of it is saved here.
-- Use the `profile` argument: Data.get(player) is already nil at that point and
-- Data.changed(player) does nothing, so mutate the table you are given.
function Data.onLeaving(callback)
	table.insert(leavingCallbacks, callback)
end

-- callback(player, profile) runs synchronously on every Data.changed call.
function Data.onChanged(callback)
	table.insert(changedCallbacks, callback)
end

local HIDDEN = { tradePending = true, tradesDone = true, aside = true } -- only for the servers, and it can be long

local function same(a, b): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- The first time the whole profile, then only its fields that have changed, and the names of those that are gone (the
-- client's State puts it together): late in the game it is 24 KB, and mining changes it several times a second.
local function sendProfile(player: Player)
	local profile = profiles[player]
	if profile == nil then
		return
	end
	lastSent[player] = os.clock()
	local before = clientHas[player]
	local now, news, gone = {}, {}, {}
	for field, value in profile do
		if HIDDEN[field] then
			continue
		elseif before and same(before[field], value) then
			now[field] = before[field]
		else
			now[field], news[field] = deepCopy(value), value
		end
	end
	for field in before or {} do
		if now[field] == nil then
			table.insert(gone, field)
		end
	end
	clientHas[player] = now
	profileEvent:FireClient(player, news, if before then gone else nil)
end

-- Mark the profile changed: it will be saved and sent to the client (at most
-- 10 times a second; calls in between are merged into one send).
function Data.changed(player: Player)
	if profiles[player] == nil then
		return
	end
	for _, callback in changedCallbacks do
		local ok, err = pcall(callback, player, profiles[player])
		if not ok then
			warn("Data.onChanged callback failed: " .. tostring(err))
		end
	end
	if sendScheduled[player] then
		return
	end
	sendScheduled[player] = true
	local wait = math.max(0, (lastSent[player] or 0) + SEND_INTERVAL - os.clock())
	task.delay(wait, function()
		sendScheduled[player] = nil
		sendProfile(player)
	end)
end

-- Startup ---------------------------------------------------------------------

-- Loads the profile and starts the session. Errors are handled by the caller.
local function runLoad(player: Player)
	local key = keyFor(player)
	local profile, kickMessage = loadProfile(player)
	if profile == nil then
		if kickMessage and player.Parent ~= nil then
			player:Kick(kickMessage)
		end
		return
	end
	if player.Parent == nil or shuttingDown then
		-- Left (or the server is closing) while loading: release the lock we took.
		releaseLock(key)
		return
	end
	profiles[player] = profile
	sendProfile(player)
	for _, callback in loadedCallbacks do
		runLoaded(callback, player, profile)
	end
end

-- Ends a session of this user that is still open here (its PlayerRemoving may come late, and then does nothing)
-- and waits until his previous loads and leaves on this server are done, so an older save can never land after a
-- newer load. Returns false on timeout, and when he has joined once more meanwhile.
local function waitForPreviousSession(player: Player): boolean
	local userId = player.UserId
	local deadline = os.clock() + PREVIOUS_SESSION_WAIT_SECONDS
	newest[userId] = player
	while newest[userId] == player do
		for other in table.clone(profiles) do
			if other ~= player and other.UserId == userId then
				task.spawn(leave, other)
				if other.Parent ~= nil then
					other:Kick(KICK_TWICE) -- for the other modules: his plot and his trade go with PlayerRemoving
				end
			end
		end
		if (busy[userId] or 0) == 0 then
			return true
		end
		if os.clock() >= deadline then
			return false
		end
		task.wait(0.25)
	end
	return false
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	if not waitForPreviousSession(player) then
		if player.Parent ~= nil then
			player:Kick(KICK_LOCKED)
		end
		return
	end
	if player.Parent == nil or shuttingDown then
		return
	end
	beginWork(userId)
	local ok, err = pcall(runLoad, player)
	if not ok then
		warn("Loading " .. keyFor(player) .. " failed: " .. tostring(err))
		pcall(releaseLock, keyFor(player))
		profiles[player] = nil
		if player.Parent ~= nil then
			player:Kick(KICK_LOAD_FAILED)
		end
	end
	endWork(userId)
end

local function autosaveLoop()
	while true do
		task.wait(AUTOSAVE_SECONDS)
		local due = {}
		for player in profiles do
			if not saving[player] then -- a slow save must not gather others behind it
				table.insert(due, player)
			end
		end
		for _, player in due do
			task.spawn(Data.saveNow, player)
		end
	end
end

local function onShutdown()
	shuttingDown = true
	shutdownDeadline = os.clock() + SHUTDOWN_WAIT_SECONDS
	local loaded = {}
	for player in profiles do
		table.insert(loaded, player)
	end
	for _, player in loaded do
		task.spawn(leave, player)
	end
	while activeWork > 0 and os.clock() < shutdownDeadline do
		task.wait(0.1)
	end
end

function Data.start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(leave, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	task.spawn(autosaveLoop)
	game:BindToClose(onShutdown)
end

return Data

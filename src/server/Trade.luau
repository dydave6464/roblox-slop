-- Server side of two-player trading. One state machine per pair:
-- requested -> open -> countdown -> confirm -> saving -> done | cancelled.
--
-- "saving": both have confirmed and both profiles are being saved. Nothing has
-- moved yet, so cancelling, leaving or walking away still cancels. The swap
-- itself has no yield.
--
-- Every change of either offer raises the trade's revision, which each snapshot
-- carries. Ready and Confirm name the revision the player saw; for any other
-- they do not count, and the player is sent the trade as it is now.
--
-- Every handler works on a "participant", not a Player, so a stand-in partner
-- can later drive the same handlers. A participant is a table:
--   userId: number, name: string
--   present() -> boolean          still in the game
--   profile() -> Profile?         the live profile
--   position() -> Vector3?        nil while the character is missing (respawning)
--   send(snapshot)                deliver a TradeState snapshot
--   notify(text, kind)            a toast
--   changed()                     Data.changed
--   save() -> boolean             Data.saveNow (yields)
--   allowed() -> boolean          optional: may trade paid items (Roblox policy).
--                                 A stand-in without it counts as allowed.
--   fighting() -> boolean         optional: in a guardian's fight, where no
--                                 request can be seen
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Fights = require(script.Parent.Fights)
local Policy = require(script.Parent.Policy)
local Remotes = require(script.Parent.Remotes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Rules = require(ReplicatedStorage.Shared.Rules)

local C = Catalog.constants

local REQUEST_COOLDOWN = 3 -- seconds between trade requests from one player
local TARGET_COOLDOWN = 30 -- before an unaccepted request may go to the same player again
local ACTION_BURST = 10 -- offers and Ready presses a player may make at once
local ACTION_RATE = 4 -- and how many per second after that
local PRE_SAVE_TIMEOUT = 8 -- seconds to wait for both saves before the swap
local PRE_SAVE_SECONDS = 9 -- the same by os.time, which counts whole seconds
local POST_SAVE_RETRY = { 2, 4, 8, 16, 30 } -- the last one repeats
local UNAVAILABLE = "Trading is unavailable right now. Try again in a moment."
local NOT_ALLOWED = "Trading is not available for your account."
local FIGHTING = "You cannot trade in a fight."
local CHANGED = "An offered item changed. Check it and trade again."
local COMPLETED_COOLDOWN = 10 -- seconds between one player's completed trades
local SEND_INTERVAL = 0.1 -- at most one snapshot per trade in this time, except phase changes

local Trade = {}

-- trade tables by participant userId (one trade or pending request each)
local active = {}
-- stand-in participants by userId (set by a debug tool; real players are looked up in Players)
local standIns = {}
local playerParticipants = setmetatable({}, { __mode = "k" })
-- os.clock() of each participant's last trade request
local lastRequest = setmetatable({}, { __mode = "k" })
-- remaining offer/Ready actions of each participant: { left, at }
local budgets = setmetatable({}, { __mode = "k" })
-- [requester userId][target userId] = os.clock() until which a new request is refused
local blocked = {}
-- [userId] = os.clock() of that player's last completed trade
local completed = {}

-- Participants -------------------------------------------------------------------

local function playerParticipant(player)
	local existing = playerParticipants[player]
	if existing then
		return existing
	end
	local p = {
		userId = player.UserId,
		name = player.DisplayName,
		player = player,
	}
	function p.present()
		return player.Parent == Players
	end
	function p.profile()
		return Data.get(player)
	end
	function p.position()
		-- required here, not at the top: Flight need not be loaded first
		return require(script.Parent.Flight).position(player)
	end
	function p.send(snapshot)
		if player.Parent == Players then
			Remotes.event("TradeState"):FireClient(player, snapshot)
		end
	end
	function p.notify(text, kind)
		if player.Parent == Players then
			Remotes.event("Notify"):FireClient(player, text, kind)
		end
	end
	function p.changed()
		Data.changed(player)
	end
	function p.save()
		return Data.saveNow(player)
	end
	function p.allowed()
		return Policy.tradingAllowed(player)
	end
	function p.fighting()
		return Fights.planetOf(player) ~= nil
	end
	playerParticipants[player] = p
	return p
end

function Trade.participantFor(player)
	return playerParticipant(player)
end

-- Used by tests and debug tools. Pass nil to remove.
function Trade.registerStandIn(userId, participant)
	standIns[userId] = participant
end

local function findParticipant(userId)
	if standIns[userId] then
		return standIns[userId]
	end
	local player = Players:GetPlayerByUserId(userId)
	return if player then playerParticipant(player) else nil
end

local function allowed(p)
	return p.allowed == nil or p.allowed()
end

local function fighting(p)
	return p.fighting ~= nil and p.fighting()
end

-- Why an offer was refused.
local OFFER_REFUSALS = {
	equipped = "Unequip it before trading it.",
	displayed = "Take it off its display cube before trading it.",
	exclusive = "That item cannot be traded.",
	not_owned = "You do not own that item.",
	bad_item = "That cannot be traded.",
	auras_stay = "Auras can't be traded.",
}

-- Wording -------------------------------------------------------------------------

local ITEM_REASONS = {
	wings_full = { "Your wing storage is full.", "Their wing storage is full." },
	auras_full = { "Your aura storage is full.", "Their aura storage is full." },
	not_owned = { "You no longer own an item you offered.", "They no longer own an item they offered." },
	equipped = { "You equipped an item you offered.", "They equipped an item they offered." },
	displayed = { "An item you offered is on display.", "An item they offered is on display." },
	exclusive = { "An item you offered cannot be traded.", "An item they offered cannot be traded." },
	bad_item = { "Your offer is not valid.", "Their offer is not valid." },
	auras_stay = { "Auras can't be traded.", "Auras can't be traded." },
	bad_offer = { "Your offer is not valid.", "Their offer is not valid." },
}

local PLAIN_REASONS = {
	empty = "Neither side offered anything.",
	bad_profile = "Trade data was not available.",
}

-- The sentence one participant sees for a cancellation.
local function reasonFor(trade, viewer)
	local reason = trade.reason
	if reason == nil then
		return nil
	end
	if reason.text then
		return reason.text
	end
	if reason.restricted then
		if reason.restricted[viewer.userId] then
			return NOT_ALLOWED
		end
		local them = if viewer == trade.a then trade.b else trade.a
		return them.name .. " cannot trade."
	end
	if reason.fighting then
		if reason.fighting[viewer.userId] then
			return FIGHTING
		end
		local them = if viewer == trade.a then trade.b else trade.a
		return them.name .. " is in a fight."
	end
	if reason.byUserId then
		return if reason.byUserId == viewer.userId then "You cancelled the trade." else trade.names[reason.byUserId] .. " cancelled the trade."
	end
	local mapped = ITEM_REASONS[reason.code]
	if mapped and reason.side then
		local mine = (reason.side == "a") == (viewer == trade.a)
		return if mine then mapped[1] else mapped[2]
	end
	return PLAIN_REASONS[reason.code] or "The trade could not be completed."
end

-- What an offered item looks like now, including whether it may still be traded.
-- nil when the profile no longer has it.
local function signature(profile, kind, id)
	local text
	if kind == "wing" then
		local wing = Rules.findWing(profile, id)
		if wing == nil then
			return nil
		end
		text = wing.wingType .. "|" .. wing.mutation .. "|" .. (wing.stars or 0)
	else
		local aura = Rules.findAura(profile, id)
		if aura == nil then
			return nil
		end
		text = aura.auraType
	end
	local ok, reason = Rules.tradable(profile, kind, id)
	return text .. "|" .. (if ok then "ok" else tostring(reason))
end

-- Snapshots -----------------------------------------------------------------------

local function itemsOf(profile, offer)
	local items = {}
	if profile == nil then
		return items
	end
	for _, entry in offer do
		if entry.kind == "wing" then
			local wing = Rules.findWing(profile, entry.id)
			if wing then
				table.insert(items, {
					kind = "wing",
					id = wing.id,
					wingType = wing.wingType,
					mutation = wing.mutation,
					stars = wing.stars or 0,
				})
			end
		else
			local aura = Rules.findAura(profile, entry.id)
			if aura then
				table.insert(items, { kind = "aura", id = aura.id, auraType = aura.auraType })
			end
		end
	end
	return items
end

local function other(trade, p)
	return if p == trade.a then trade.b else trade.a
end

local function snapshotFor(trade, me)
	local them = other(trade, me)
	return {
		phase = trade.phase,
		revision = trade.revision,
		partnerName = them.name,
		partnerUserId = them.userId,
		incoming = trade.b == me, -- true when I am the one who was asked
		requestEndsAt = trade.requestEndsAt,
		mine = itemsOf(me.profile(), trade.offers[me.userId]),
		theirs = itemsOf(them.profile(), trade.offers[them.userId]),
		myReady = trade.ready[me.userId] == true,
		theirReady = trade.ready[them.userId] == true,
		countdownEndsAt = trade.countdownEndsAt,
		myConfirmed = trade.confirmed[me.userId] ~= nil,
		theirConfirmed = trade.confirmed[them.userId] ~= nil,
		reason = reasonFor(trade, me),
	}
end

-- Sends both windows the trade as it is now.
local function flush(trade)
	trade.pending = false
	trade.sentPhase = trade.phase
	trade.sentAt = os.clock()
	for _, p in { trade.a, trade.b } do
		local ok, err = pcall(function()
			p.send(snapshotFor(trade, p))
		end)
		if not ok then
			warn("Trade snapshot failed: " .. tostring(err))
			-- the window must still close: send the outcome alone
			if trade.phase == "done" or trade.phase == "cancelled" then
				local worded, reason = pcall(reasonFor, trade, p)
				pcall(p.send, { phase = trade.phase, reason = if worded then reason else nil })
			end
		end
	end
end

-- A phase change is sent at once. Other changes are gathered so that a flood of
-- them (any remote that changes an offered item) sends at most one snapshot per
-- SEND_INTERVAL, always of the latest state.
local function broadcast(trade)
	local due = (trade.sentAt or -math.huge) + SEND_INTERVAL - os.clock()
	if trade.phase ~= trade.sentPhase or due <= 0 then
		flush(trade)
	elseif not trade.pending then
		trade.pending = true
		task.delay(due, function()
			-- a phase change in between has already sent everything
			if trade.pending then
				flush(trade)
			end
		end)
	end
end

-- Lifecycle -----------------------------------------------------------------------

local function release(trade)
	if active[trade.a.userId] == trade then
		active[trade.a.userId] = nil
	end
	if active[trade.b.userId] == trade then
		active[trade.b.userId] = nil
	end
end

local function finish(trade, phase, reason)
	if trade.phase == "done" or trade.phase == "cancelled" then
		return
	end
	trade.token += 1
	trade.phase = phase
	trade.reason = reason
	trade.countdownEndsAt = nil
	for _, profile in trade.pendingIn or {} do
		profile.tradePending = nil -- cancelled during the save: never made
	end
	broadcast(trade)
	release(trade)
end

local function cancel(trade, reason)
	finish(trade, "cancelled", reason)
end

-- Clears both Ready marks and any countdown.
local function clearMarks(trade)
	trade.token += 1
	trade.ready = {}
	trade.confirmed = {}
	trade.countdownEndsAt = nil
	if trade.phase == "countdown" or trade.phase == "confirm" then
		trade.phase = "open"
	end
end

-- Any change to an offer: what was agreed to is no longer what is on the table.
local function offersChanged(trade)
	trade.revision += 1
	clearMarks(trade)
end

-- The last known position, so a respawning (dead) player does not cancel.
local function positionOf(trade, p)
	local pos = p.position()
	if pos then
		trade.lastPos[p.userId] = pos
	end
	return trade.lastPos[p.userId]
end

local function apart(trade)
	local pa, pb = positionOf(trade, trade.a), positionOf(trade, trade.b)
	if pa == nil or pb == nil then
		return nil
	end
	return (pa - pb).Magnitude
end

-- Bring a participant's offer up to date with their profile: drop items that are
-- gone and re-read the rest. Returns whether anything changed, and how many left.
local function refreshOffer(trade, p)
	local profile = p.profile()
	if profile == nil then
		return false, 0
	end
	local offer = trade.offers[p.userId]
	local changed, removed = false, 0
	for i = #offer, 1, -1 do
		local entry = offer[i]
		local now = signature(profile, entry.kind, entry.id)
		if now == nil then
			table.remove(offer, i)
			removed += 1
			changed = true
		elseif now ~= entry.seen then
			entry.seen = now
			changed = true
		end
	end
	return changed, removed
end

-- An offered item was evolved, combined, equipped, displayed or removed: both
-- must see what is really on the table and press Ready again.
local function refresh(trade)
	local changedA, removedA = refreshOffer(trade, trade.a)
	local changedB, removedB = refreshOffer(trade, trade.b)
	if not (changedA or changedB) then
		return false
	end
	offersChanged(trade)
	broadcast(trade)
	if removedA + removedB > 0 then
		for _, p in { trade.a, trade.b } do
			p.notify("An offered item is gone. Check the trade again.", "answer")
		end
	end
	return true
end

-- Save both before anything moves. False when either save fails or takes too long.
local function saveBefore(trade)
	local deadline, began = os.clock() + PRE_SAVE_TIMEOUT, os.time()
	local pending, failed = 2, false
	for _, p in { trade.a, trade.b } do
		task.spawn(function()
			local ok, saved = pcall(p.save)
			failed = failed or not (ok and saved == true)
			pending -= 1
		end)
	end
	while pending > 0 and not failed and trade.phase == "saving" and os.clock() < deadline do
		task.wait(0.1)
	end
	-- a server that stood still for minutes finds both saved, and somebody else may have the records by now;
	-- os.clock may have stood still with it, and the locks run out by os.time
	return pending == 0 and not failed and os.clock() < deadline and os.time() - began <= PRE_SAVE_SECONDS
end

-- Every item id a profile holds, with its type.
local function itemTypes(profile)
	local types = {}
	for _, wing in profile.wings do
		types[wing.id] = "wing " .. wing.id .. " " .. wing.wingType
	end
	for _, aura in profile.auras do
		types[aura.id] = "aura " .. aura.id .. " " .. aura.auraType
	end
	return types
end

local function difference(a, b)
	local out = {}
	for id, text in a do
		if b[id] ~= text then
			table.insert(out, text)
		end
	end
	table.sort(out)
	return if #out == 0 then "nothing" else table.concat(out, ", ")
end

-- Save after the swap, retrying with backoff while the player is still here
-- (the final save on leaving and the autosave are Data's). `record` says what
-- moved, so the owner can repair by hand if the save never lands.
-- Then the other side no longer has to vouch for the trade (see Trades in Data.luau).
local function saveAfter(p, profile, other, id, record)
	task.spawn(function()
		local attempt = 0
		while p.present() and p.profile() == profile do
			local ok, saved = pcall(p.save)
			if ok and saved == true then
				Data.tradeSettled(other, id)
				return
			end
			attempt += 1
			if attempt == 1 then
				warn("Trade save failed for user " .. p.userId .. ". " .. record)
			end
			task.wait(POST_SAVE_RETRY[math.min(attempt, #POST_SAVE_RETRY)])
		end
	end)
end

-- Both participants still here and near each other? Returns their profiles,
-- or cancels and returns nil.
local function stillTogether(trade)
	local a, b = trade.a, trade.b
	local profileA, profileB = a.profile(), b.profile()
	if not a.present() or not b.present() or profileA == nil or profileB == nil then
		cancel(trade, { code = "bad_profile" })
		return nil
	end
	local distance = apart(trade)
	if distance and distance > C.tradeCancelRange then
		cancel(trade, { text = "You walked too far apart." })
		return nil
	end
	return profileA, profileB
end

-- After the first save: is every offered item still exactly what was confirmed?
local function offersUnchanged(trade)
	for side, p in { a = trade.a, b = trade.b } do
		local profile = p.profile()
		for _, entry in trade.offers[p.userId] do
			local now = signature(profile, entry.kind, entry.id)
			if now ~= entry.seen then
				local ok, reason = Rules.tradable(profile, entry.kind, entry.id)
				if ok then
					cancel(trade, { text = CHANGED })
				else
					cancel(trade, { code = reason, side = side })
				end
				return false
			end
		end
	end
	return true
end

-- Cancels and returns false when policy no longer lets either of them trade.
local function mayTrade(trade)
	local restricted = {}
	for _, p in { trade.a, trade.b } do
		if not allowed(p) then
			restricted[p.userId] = true
		end
	end
	if next(restricted) == nil then
		return true
	end
	cancel(trade, { restricted = restricted })
	return false
end

-- Everything the exchange needs: both here and allowed to trade, both agreed to these very offers,
-- and every item owned, neither worn nor on a cube (Rules.tradable).
local function check(trade)
	local profileA, profileB = stillTogether(trade)
	if profileA == nil or not mayTrade(trade) then
		return nil
	end
	for _, p in { trade.a, trade.b } do
		if trade.confirmed[p.userId] ~= trade.revision then
			cancel(trade, { text = CHANGED })
			return nil
		end
	end
	local offerA, offerB = trade.offers[trade.a.userId], trade.offers[trade.b.userId]
	local ok, reason, side = Rules.validateTrade(profileA, profileB, offerA, offerB)
	if not ok then
		cancel(trade, { code = reason, side = side })
		return nil
	end
	return profileA, profileB
end

local function commit(trade)
	-- refuse what is already doomed before saving anything
	local profileA, profileB = check(trade)
	if profileA == nil then
		return
	end
	local a, b = trade.a, trade.b
	local offerA, offerB = trade.offers[a.userId], trade.offers[b.userId]
	local sideA, sideB = Rules.tradeSides(profileA, profileB, offerA, offerB)
	trade.pendingIn = { profileA, profileB }
	local id = Data.tradePending(profileA, a.userId, sideA, profileB, b.userId, sideB)
	local saved = saveBefore(trade)
	-- the saves yielded: anyone may have cancelled, left or changed an item
	if trade.phase ~= "saving" then
		return
	end
	if not saved then
		cancel(trade, { text = UNAVAILABLE })
		return
	end
	if stillTogether(trade) == nil or not offersUnchanged(trade) then
		return
	end
	if check(trade) == nil then
		return
	end
	-- no yield from here until both players are told
	local beforeA, beforeB = itemTypes(profileA), itemTypes(profileB)
	local ok, reason, side = Rules.swapTrade(profileA, profileB, offerA, offerB, a.userId, b.userId)
	if not ok then
		cancel(trade, { code = reason, side = side })
		return
	end
	Data.tradeDone(profileA, id)
	Data.tradeDone(profileB, id)
	completed[a.userId] = os.clock()
	completed[b.userId] = os.clock()
	finish(trade, "done", { text = "Trade complete." })
	local afterA, afterB = itemTypes(profileA), itemTypes(profileB)
	local record = string.format(
		"Trade between %d and %d. %d gave %s and got %s; %d gave %s and got %s.",
		a.userId, b.userId,
		a.userId, difference(beforeA, afterA), difference(afterA, beforeA),
		b.userId, difference(beforeB, afterB), difference(afterB, beforeB)
	)
	for p, profile in { [a] = profileA, [b] = profileB } do
		local changed, err = pcall(p.changed)
		if not changed then
			warn("Trade profile update failed: " .. tostring(err))
		end
		saveAfter(p, profile, if p == a then profileB else profileA, id, record)
	end
end

-- Whatever happens inside, the trade ends and both players are released.
local function finalize(trade)
	-- an item that changed under them sends the trade back to open
	local ok, err = pcall(function()
		refresh(trade)
		if trade.phase ~= "confirm" then
			return
		end
		trade.token += 1
		trade.phase = "saving"
		broadcast(trade)
		commit(trade)
	end)
	if not ok then
		warn("Trade failed: " .. tostring(err))
	end
	if not ok or trade.phase == "saving" then
		cancel(trade, { code = "error" })
	end
end

local function startCountdown(trade)
	trade.phase = "countdown"
	trade.token += 1
	local token = trade.token
	trade.countdownEndsAt = workspace:GetServerTimeNow() + C.tradeCountdown
	task.delay(C.tradeCountdown, function()
		if trade.token == token and trade.phase == "countdown" then
			trade.phase = "confirm"
			trade.countdownEndsAt = nil
			broadcast(trade)
		end
	end)
end

local function newTrade(a, b)
	local trade = {
		a = a,
		b = b,
		phase = "requested",
		offers = { [a.userId] = {}, [b.userId] = {} },
		ready = {},
		confirmed = {}, -- by userId: the revision that was confirmed
		revision = 1,
		names = { [a.userId] = a.name, [b.userId] = b.name },
		lastPos = {},
		token = 0,
	}
	active[a.userId] = trade
	active[b.userId] = trade
	return trade
end

-- Handlers (all take a participant; argument types are checked first) --------------

local function isOffered(offer, kind, id)
	for i, entry in offer do
		if entry.kind == kind and entry.id == id then
			return i
		end
	end
	return nil
end

-- Token bucket for offers and Ready presses, which each redraw both windows.
local function mayAct(p)
	local now = os.clock()
	local budget = budgets[p]
	if budget == nil then
		budget = { left = ACTION_BURST, at = now }
		budgets[p] = budget
	end
	budget.left = math.min(ACTION_BURST, budget.left + (now - budget.at) * ACTION_RATE)
	budget.at = now
	if budget.left < 1 then
		return false
	end
	budget.left -= 1
	return true
end

-- For a player who sees another state of the offers than there is: true if so, and they are sent the
-- new one, as often as they may act at all.
local function isStale(trade, p, revision)
	if type(revision) == "number" and revision == trade.revision then
		return false
	end
	if mayAct(p) then
		local ok, err = pcall(p.send, snapshotFor(trade, p))
		if not ok then
			warn("Trade snapshot failed: " .. tostring(err))
		end
	end
	return true
end

-- Ends a request when one of the two is in a fight and cannot see it.
local function endForFight(trade)
	local who = {}
	for _, p in { trade.a, trade.b } do
		if fighting(p) then
			who[p.userId] = true
		end
	end
	if next(who) == nil then
		return false
	end
	cancel(trade, { fighting = who })
	return true
end

-- A request that ended unaccepted may not be sent to the same player for a while, unless they could
-- not see it.
local function block(trade)
	if fighting(trade.b) then
		return
	end
	local from = blocked[trade.a.userId] or {}
	blocked[trade.a.userId] = from
	from[trade.b.userId] = os.clock() + TARGET_COOLDOWN
end

local handlers = {}

function handlers.request(p, targetUserId)
	if typeof(targetUserId) ~= "number" or targetUserId ~= targetUserId or targetUserId % 1 ~= 0 then
		return
	end
	if targetUserId == p.userId then
		return
	end
	local now = os.clock()
	if lastRequest[p] and now - lastRequest[p] < REQUEST_COOLDOWN then
		p.notify("Wait a moment before asking again.", "bad")
		return
	end
	lastRequest[p] = now
	local target = findParticipant(targetUserId)
	if target == nil or not target.present() or not p.present() then
		p.notify("That player is not here.", "bad")
		return
	end
	if not allowed(p) then
		p.notify(NOT_ALLOWED, "bad")
		return
	end
	if not allowed(target) then
		p.notify(target.name .. " cannot trade.", "bad")
		return
	end
	if p.profile() == nil or target.profile() == nil then
		p.notify("Trading is not ready yet. Try again in a moment.", "bad")
		return
	end
	if active[p.userId] then
		p.notify("Finish your current trade first.", "bad")
		return
	end
	if active[target.userId] then
		p.notify(target.name .. " is busy.", "bad")
		return
	end
	if fighting(p) then
		p.notify(FIGHTING, "bad")
		return
	end
	if fighting(target) then
		p.notify(target.name .. " is in a fight.", "bad")
		return
	end
	for _, who in { p, target } do
		local last = completed[who.userId]
		local left = if last then last + COMPLETED_COOLDOWN - now else 0
		if left > 0 then
			local seconds = math.ceil(left) .. (if math.ceil(left) == 1 then " second." else " seconds.")
			p.notify(if who == p then "You can trade again in " .. seconds else who.name .. " can trade again in " .. seconds, "bad")
			return
		end
	end
	local held = blocked[p.userId] and blocked[p.userId][target.userId]
	if held and now < held then
		p.notify("Wait a while before asking " .. target.name .. " again.", "bad")
		return
	end
	local mine, theirs = p.position(), target.position()
	if mine == nil or theirs == nil or not ((mine - theirs).Magnitude <= C.tradeRange) then
		p.notify("You are too far from " .. target.name .. ".", "bad")
		return
	end
	local trade = newTrade(p, target)
	trade.lastPos[p.userId] = mine
	trade.lastPos[target.userId] = theirs
	trade.requestEndsAt = workspace:GetServerTimeNow() + C.tradeRequestSeconds
	broadcast(trade)
	task.delay(C.tradeRequestSeconds, function()
		if trade.phase == "requested" and not endForFight(trade) then
			block(trade)
			cancel(trade, { text = "The trade request timed out." })
		end
	end)
end

function handlers.answer(p, accept)
	if typeof(accept) ~= "boolean" then
		return
	end
	local trade = active[p.userId]
	if trade == nil or trade.phase ~= "requested" or trade.b ~= p then
		return
	end
	if not accept then
		block(trade)
		cancel(trade, { text = p.name .. " declined the trade." })
		return
	end
	if endForFight(trade) or not mayTrade(trade) then
		return
	end
	local distance = apart(trade)
	if distance and distance > C.tradeRange then
		cancel(trade, { text = "You are too far apart to trade." })
		return
	end
	trade.phase = "open"
	trade.requestEndsAt = nil
	broadcast(trade)
end

function handlers.offer(p, kind, id, add)
	if typeof(kind) ~= "string" or typeof(id) ~= "string" or typeof(add) ~= "boolean" then
		return
	end
	local trade = active[p.userId]
	if trade == nil or (trade.phase ~= "open" and trade.phase ~= "countdown" and trade.phase ~= "confirm") then
		return
	end
	local offer = trade.offers[p.userId]
	local index = isOffered(offer, kind, id)
	if add then
		if index or not mayAct(p) then
			return
		end
		local profile = p.profile()
		if profile == nil then
			return
		end
		if #offer >= C.tradeMaxItems then
			p.notify("You can offer at most " .. C.tradeMaxItems .. " items.", "bad")
			return
		end
		local ok, reason = Rules.tradable(profile, kind, id)
		if not ok then
			p.notify(OFFER_REFUSALS[reason] or "That item cannot be traded.", "bad")
			return
		end
		table.insert(offer, { kind = kind, id = id, seen = signature(profile, kind, id) })
	else
		if not index then
			return
		end
		table.remove(offer, index)
	end
	offersChanged(trade)
	broadcast(trade)
end

-- on: with the revision of the offers that the player saw. Taking Ready back needs none.
function handlers.ready(p, on, revision)
	if typeof(on) ~= "boolean" then
		return
	end
	local trade = active[p.userId]
	if trade == nil or (trade.phase ~= "open" and trade.phase ~= "countdown" and trade.phase ~= "confirm") then
		return
	end
	if on then
		if isStale(trade, p, revision) then
			return
		end
		if #trade.offers[trade.a.userId] + #trade.offers[trade.b.userId] == 0 then
			p.notify("Add something to trade first.", "bad")
			return
		end
		if trade.ready[p.userId] or not mayAct(p) then
			return
		end
		trade.ready[p.userId] = true
		if trade.ready[trade.a.userId] and trade.ready[trade.b.userId] then
			startCountdown(trade)
		end
	else
		if not trade.ready[p.userId] then
			return
		end
		clearMarks(trade)
		trade.ready[p.userId] = nil
	end
	broadcast(trade)
end

function handlers.confirm(p, revision)
	local trade = active[p.userId]
	if trade == nil or (trade.phase ~= "open" and trade.phase ~= "countdown" and trade.phase ~= "confirm") then
		return
	end
	if isStale(trade, p, revision) or trade.phase ~= "confirm" or trade.confirmed[p.userId] then
		return
	end
	trade.confirmed[p.userId] = trade.revision
	if trade.confirmed[trade.a.userId] and trade.confirmed[trade.b.userId] then
		broadcast(trade)
		finalize(trade)
		return
	end
	broadcast(trade)
end

function handlers.cancel(p)
	local trade = active[p.userId]
	if trade == nil then
		return
	end
	if trade.phase == "requested" and trade.a == p then
		block(trade)
	end
	cancel(trade, { byUserId = p.userId })
end

-- Entry point for a participant's action. Unknown actions are ignored.
function Trade.handle(p, action, ...)
	if typeof(action) ~= "string" then
		return
	end
	local handler = handlers[action]
	if handler then
		handler(p, ...)
	end
end

-- A participant's profile changed (Data.changed, or a stand-in's own edits).
function Trade.profileChanged(userId)
	local trade = active[userId]
	if trade and (trade.phase == "open" or trade.phase == "countdown" or trade.phase == "confirm") then
		refresh(trade)
	elseif trade and trade.phase == "saving" then
		-- both have confirmed: a change now ends the trade, also one that is taken back before the exchange
		for _, p in { trade.a, trade.b } do
			local profile = p.profile()
			for _, entry in if profile then trade.offers[p.userId] else {} do
				if signature(profile, entry.kind, entry.id) ~= entry.seen then
					trade.revision += 1
				end
			end
		end
	end
end

-- True while a player's trade window is open. A request nobody has answered yet does not count:
-- strangers could hold somebody in place with it.
function Trade.isTrading(player): boolean
	local trade = active[player.UserId]
	return trade ~= nil and trade.phase ~= "requested"
end

-- True while the player's trade has this item in their offer.
function Trade.isOffered(player, kind: string, id: string): boolean
	local trade = active[player.UserId]
	return trade ~= nil and isOffered(trade.offers[player.UserId], kind, id) ~= nil
end

-- For shared Storage.findAura: which auras of this player are in a trade now.
function Trade.heldAura(player): (any) -> boolean
	return function(aura)
		return Trade.isOffered(player, "aura", aura.id)
	end
end

-- Leaving and distance -------------------------------------------------------------

function Trade.participantLeft(userId, name)
	local trade = active[userId]
	if trade then
		cancel(trade, { text = name .. " left the game." })
	end
end

-- Cancel active trades whose players are too far apart, and requests to or from somebody whose fight
-- has begun. Called once a second.
function Trade.checkRanges()
	local seen = {}
	for _, trade in active do
		if not seen[trade] then
			seen[trade] = true
			if trade.phase == "requested" then
				endForFight(trade)
			else
				local distance = apart(trade)
				if distance and distance > C.tradeCancelRange then
					cancel(trade, { text = "You walked too far apart." })
				elseif not trade.a.present() or not trade.b.present() then
					cancel(trade, { text = "The other player left the game." })
				end
			end
		end
	end
end

function Trade.start()
	Remotes.event("Trade")
	Remotes.event("TradeState")
	Remotes.on("Trade", function(player, ...)
		Trade.handle(playerParticipant(player), ...)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local p = playerParticipants[player]
		if p then
			local trade = active[player.UserId]
			if trade and (trade.a == p or trade.b == p) then -- not that of the same player who has joined again
				Trade.participantLeft(player.UserId, player.DisplayName)
			end
			lastRequest[p] = nil
			budgets[p] = nil
			playerParticipants[player] = nil
		end
	end)
	Data.onChanged(function(player)
		Trade.profileChanged(player.UserId)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for from, targets in blocked do
				for to, untilAt in targets do
					if now >= untilAt then
						targets[to] = nil
					end
				end
				if next(targets) == nil then
					blocked[from] = nil
				end
			end
			for userId, at in completed do
				if now - at >= COMPLETED_COOLDOWN then
					completed[userId] = nil
				end
			end
			local ok, err = pcall(Trade.checkRanges)
			if not ok then
				warn("Trade range check failed: " .. tostring(err))
			end
		end
	end)
end

return Trade

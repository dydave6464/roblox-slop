-- The Robux store: coin packs (developer products) and game passes. Product
-- and pass ids live in Monetization and stay 0 until the real ones exist; an
-- id of 0 is never prompted, never checked and never matches a receipt.
-- Nothing bought here has a random result.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Purchases = require(ReplicatedStorage.Shared.Purchases)
local Rules = require(ReplicatedStorage.Shared.Rules)

local PROFILE_WAIT_SECONDS = 30
local PROFILE_POLL_SECONDS = 0.5
local FIRST_RETRY_SECONDS = 5
local MAX_RETRY_SECONDS = 60
-- Waits before each ownership check after a purchase signal; the platform may
-- answer from a cache for a while. For a pass that was prompted here the last one repeats.
local VERIFY_DELAYS = { 0, 2, 5, 10, 20, 30, 60 }
local TELL_FROM = 10 -- the buyer is told that it takes longer before the first wait of so many seconds

local ASK_GAP = 0.2 -- seconds between two presses of Buy that are worked out; a prompt has its own gap
local PROMPT_GAP = 2 -- seconds: the second click of a double click must not touch the prompt of the first
-- The longest that a pack's prompt, and a finished purchase without its receipt, hold up an ascension.
-- The platform tells of both ends, but nobody may be locked for ever when it does not.
local OPEN_SECONDS = 300
local RECEIPT_SECONDS = 60

local Store = {}

-- [Player] = { [passKey] = true } for passes bought during this session and
-- confirmed by the platform.
local bought = setmetatable({}, { __mode = "k" })
-- [Player] = { [passKey] = true } for passes whose prompt was opened here.
local prompted = setmetatable({}, { __mode = "k" })
-- [Player] = { [passKey] = true } while a purchase is being confirmed.
local verifying = setmetatable({}, { __mode = "k" })

-- [Player] = { [packId] = { openedAt = os.clock() of the open prompt or nil, waiting = { os.clock() of each
-- finished purchase without its receipt } } }, of this visit; the amounts are in the profile (Purchases).
local buying = setmetatable({}, { __mode = "k" })

local function packIdForProduct(productId)
	if type(productId) ~= "number" or productId == 0 then
		return nil
	end
	for packId, pack in Monetization.packs do
		if pack.id ~= 0 and pack.id == productId then
			return packId
		end
	end
	return nil
end

local function passKeyForId(passId)
	if type(passId) ~= "number" or passId == 0 then
		return nil
	end
	for key, pass in Monetization.passes do
		if pass.id ~= 0 and pass.id == passId then
			return key
		end
	end
	return nil
end

---------------------------------------------------------------- coin packs
local function buyingOf(player, packId)
	local packs = buying[player] or {}
	buying[player] = packs
	packs[packId] = packs[packId] or { waiting = {} }
	return packs[packId]
end

local function isOpen(one): boolean
	return one ~= nil and one.openedAt ~= nil and os.clock() - one.openedAt < OPEN_SECONDS
end

-- True while a pack's prompt is open, and from "bought" until its receipt has been handled.
function Store.isBuying(player): boolean
	for _, one in buying[player] or {} do
		if isOpen(one) then
			return true
		end
		for _, at in one.waiting do
			if os.clock() - at < RECEIPT_SECONDS then
				return true
			end
		end
	end
	return false
end

-- The Coins that the store shows for a pack. While its prompt is open this is what will be paid at least.
local function shownCoins(player, profile, packId): number
	local coins = Rules.coinPackAmount(profile, packId)
	if isOpen(buying[player] and buying[player][packId]) then
		local grown
		coins, grown = Purchases.raise(profile, packId, coins)
		if grown then
			Data.changed(player)
		end
	end
	return coins
end

-- Fixes the amount and opens the prompt. `shown`: the number on the player's screen; it only ever stops a
-- prompt, for the amount is the server's own. The client is told it (StoreQuote: pack, Coins, reason);
-- with a reason no prompt has opened: "changed" (it showed more than the pack is worth by now), "waiting"
-- (too many purchases whose receipts have not come).
local function buyPack(player, packId, shown)
	local pack, profile = Monetization.packs[packId], Data.get(player)
	if pack == nil or pack.id == 0 or profile == nil then
		return
	elseif not Limiter.allow(player, "StoreAsk", ASK_GAP) then
		return -- first, because the amount costs time; its press before has had its answer
	end
	local coins = shownCoins(player, profile, packId)
	local quote = Remotes.event("StoreQuote")
	if type(shown) == "number" and shown > coins then
		quote:FireClient(player, packId, coins, "changed")
		return
	elseif Purchases.isFull(profile, packId, coins) then
		quote:FireClient(player, packId, coins, "waiting")
		return
	elseif not Limiter.allow(player, "StorePack", PROMPT_GAP) then
		return
	end
	local one = buyingOf(player, packId)
	one.openedAt = os.clock()
	Purchases.open(profile, packId, coins)
	Data.changed(player)
	quote:FireClient(player, packId, coins)
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, pack.id)
	end)
	if not ok then
		one.openedAt = nil
		Purchases.close(profile, packId, false)
		Data.changed(player)
		warn("Could not prompt for a pack: " .. tostring(err))
	end
end

-- The platform's word that a prompt has closed. A client can send it too: it pays nothing by itself.
local function packClosed(userId, productId, wasPurchased)
	local player = game:GetService("Players"):GetPlayerByUserId(userId)
	local packId, profile = packIdForProduct(productId), player and Data.get(player)
	local one = packId and buying[player] and buying[player][packId]
	if not profile or not one or not one.openedAt then
		return -- no prompt of ours, or its receipt was faster
	end
	one.openedAt = nil
	Purchases.close(profile, packId, wasPurchased == true)
	if wasPurchased == true then
		table.insert(one.waiting, os.clock())
	end
	Data.changed(player)
end

-- A receipt has been paid; `from`: see Purchases.take.
local function receiptHandled(player, packId, from: string?)
	local one = buying[player] and buying[player][packId]
	if one and from == "open" then
		one.openedAt = nil
	elseif one then -- also without a fixed amount: the list was full
		table.remove(one.waiting, 1)
	end
end

-- The grant-and-save path behind ProcessReceipt. Yields (saves). It returns
-- PurchaseGranted only after a successful save that holds the receipt. A
-- repeated receipt pays nothing but is saved again before it is acknowledged,
-- because the save that followed its grant may have failed.
function Store.processPack(player, purchaseId, packId): Enum.ProductPurchaseDecision
	if player == nil or player.Parent == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = Data.get(player)
	if profile == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local amount, reason, from = Rules.applyReceipt(profile, purchaseId, packId, os.time())
	if amount ~= nil then
		receiptHandled(player, packId, from)
		Data.changed(player)
	elseif reason ~= "duplicate" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if Data.saveNow(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- A purchase left over from an earlier visit is redelivered as the player
-- joins, before the profile has loaded, and Roblox does not ask again on a
-- timer. Waits for it while the player stays.
local function waitForProfile(player)
	local deadline = os.clock() + PROFILE_WAIT_SECONDS
	while player.Parent ~= nil and Data.get(player) == nil and os.clock() < deadline do
		task.wait(PROFILE_POLL_SECONDS)
	end
end

-- ProcessReceipt. Never throws; yields. `debugPackId` is only passed by the Studio
-- debug op (the platform passes one argument): it names the pack while the
-- product ids are still 0.
function Store.processReceipt(receiptInfo, debugPackId: string?): Enum.ProductPurchaseDecision
	local ok, decision = pcall(function()
		local packId = debugPackId or packIdForProduct(receiptInfo.ProductId)
		local purchaseId = receiptInfo.PurchaseId
		if packId == nil or type(purchaseId) ~= "string" or purchaseId == "" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local player = game:GetService("Players"):GetPlayerByUserId(receiptInfo.PlayerId)
		if player == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		waitForProfile(player)
		return Store.processPack(player, purchaseId, packId)
	end)
	if ok and decision ~= nil then
		return decision
	end
	if not ok then
		warn("ProcessReceipt failed: " .. tostring(decision))
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Sets one pass and grants Nebula. A purchase or a new wing is saved at once.
local function applyPass(player, profile, key, owned, purchased)
	local changed = Rules.setPass(profile, key, owned)
	local wing = Rules.grantNebula(profile)
	local granted = wing ~= nil
	if not (changed or granted) then
		return
	end
	Data.changed(player)
	if granted then
		Progress.wing(player, wing, "robux")
		Remotes.event("Notify"):FireClient(player, "A Nebula wing was added to your wing storage.", "good")
	end
	if granted or purchased then
		task.spawn(Data.saveNow, player)
	end
end

-- Asks the platform about one pass until it answers or the player is gone. A
-- failed call changes nothing. An answer that was asked before a purchase may
-- arrive after it, so a purchase made this session is never taken back.
local function checkPass(player, profile, key, passId)
	local delay = FIRST_RETRY_SECONDS
	while player.Parent ~= nil and Data.get(player) == profile do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if player.Parent == nil or Data.get(player) ~= profile or (bought[player] and bought[player][key]) then
			return
		end
		if ok and type(owns) == "boolean" then
			applyPass(player, profile, key, owns, false)
			return
		end
		task.wait(delay)
		delay = math.min(delay * 2, MAX_RETRY_SECONDS)
	end
end

-- The purchase signal proves nothing: a client can fire it. Grants only when
-- the platform says the pass is owned, and asks for as long as the player is
-- here if the pass was prompted here. Yields.
local function verifyPurchase(player, key, passId)
	-- asked anew each time: a forged signal may have started this run before the prompt
	local function ours(): boolean
		return prompted[player] ~= nil and prompted[player][key] == true
	end
	local told, try = false, 0
	while ours() or try < #VERIFY_DELAYS do
		try += 1
		local pause = VERIFY_DELAYS[math.min(try, #VERIFY_DELAYS)]
		if ours() and pause >= TELL_FROM and not told then
			told = true
			Remotes.event("Notify"):FireClient(player, "Your pass is on its way. This can take a few minutes.", "purchase")
		end
		if pause > 0 then
			task.wait(pause)
		end
		if player.Parent == nil or (bought[player] and bought[player][key]) then
			return
		end
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if player.Parent == nil then
			return
		end
		if ok and owns == true then
			bought[player] = bought[player] or {}
			bought[player][key] = true
			-- nil while loading: checkPasses applies it then
			local profile = Data.get(player)
			if profile ~= nil then
				applyPass(player, profile, key, true, true)
			end
			if told then
				Remotes.event("Notify"):FireClient(player, "Your pass has arrived. Thank you!", "good")
			end
			return
		end
	end
	Remotes.event("Notify"):FireClient(player, "Rejoin to receive your pass", "purchase")
end

local function checkPasses(player, profile)
	-- bought while the profile was still loading
	for key in bought[player] or {} do
		applyPass(player, profile, key, true, true)
	end
	-- a stored Nebula pass whose wing was never granted
	if profile.passes.nebula then
		applyPass(player, profile, "nebula", true, false)
	end
	for key, pass in Monetization.passes do
		if pass.id ~= 0 and not (bought[player] and bought[player][key]) then
			task.spawn(checkPass, player, profile, key, pass.id)
		end
	end
end

local function storeInfo(player)
	local profile = Data.get(player)
	if profile == nil then
		return nil, "no_profile"
	end
	local packs = {}
	for packId, pack in Monetization.packs do
		packs[packId] = { coins = shownCoins(player, profile, packId), available = pack.id ~= 0 }
	end
	local passes = {}
	for key, pass in Monetization.passes do
		passes[key] = { owned = profile.passes[key] == true, available = pass.id ~= 0 }
	end
	return { packs = packs, passes = passes }
end

local function storeBuy(player, kind, key, shown)
	if type(kind) ~= "string" or type(key) ~= "string" then
		return
	end
	if kind == "pack" then
		buyPack(player, key, shown)
	elseif kind == "pass" then
		local pass = Monetization.passes[key]
		if pass ~= nil and pass.id ~= 0 then
			local profile = Data.get(player)
			if profile ~= nil and profile.passes[key] ~= true then
				prompted[player] = prompted[player] or {}
				prompted[player][key] = true
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			end
		end
	end
end

function Store.start()
	-- First: receipts that arrive with no callback set are acknowledged unpaid.
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		return Store.processReceipt(receiptInfo)
	end

	Remotes.handle("StoreInfo", Limiter.wrap("StoreInfo", storeInfo))
	Remotes.on("StoreBuy", storeBuy)
	Remotes.event("Notify")
	Remotes.event("StoreQuote")

	MarketplaceService.PromptProductPurchaseFinished:Connect(packClosed)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		if not wasPurchased then
			return
		end
		local key = passKeyForId(gamePassId)
		if key == nil then
			return
		end
		-- one run per player and pass, however often the signal arrives
		local running = verifying[player] or {}
		verifying[player] = running
		if running[key] then
			return
		end
		running[key] = true
		task.spawn(function()
			verifyPurchase(player, key, gamePassId)
			running[key] = nil
		end)
	end)

	Data.onLoaded(checkPasses)
end

return Store

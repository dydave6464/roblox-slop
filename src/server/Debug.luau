-- Studio-only profile editing for playtests: ServerStorage.DebugProfile (BindableFunction).
-- game.ServerStorage.DebugProfile:Invoke(playerName, op, ...). Does nothing outside Studio.
-- Every command that changes something marks the profile as `debugged`, which keeps it off the
-- leaderboards for good; only "reset" takes the mark away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Debug = {}

local UNMARKED = { get = true, policy = true, reset = true }

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

-- "tradeBot": a stand-in trading partner with its own profile, registered with
-- Trade so the real handlers treat it like a second player.
local bot = nil

local function tradeBot(player, args, Trade, Profile, Rules, Catalog)
	local command = args[1]
	if command == "spawn" then
		if bot then
			Trade.participantLeft(bot.userId, bot.name)
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return nil, "no character"
		end
		local b = {
			userId = -1001,
			name = "TradeBot",
			data = Profile.new(),
			here = true,
			at = root.Position + Vector3.new(args[2] or 6, 0, 0),
			saveOk = true,
			saves = 0,
			changes = 0,
			notes = {},
			last = nil,
		}
		function b.present()
			return b.here
		end
		function b.profile()
			return if b.here then b.data else nil
		end
		function b.position()
			return b.at
		end
		function b.send(snapshot)
			b.last = copy(snapshot)
		end
		function b.notify(text)
			table.insert(b.notes, text)
		end
		function b.changed()
			b.changes += 1
		end
		function b.save()
			b.saves += 1
			task.wait(0.5)
			return b.saveOk
		end
		bot = b
		Trade.registerStandIn(b.userId, b)
		return b.userId
	end
	if command == "stranger" then
		-- a third participant asking args[2] to trade; returns what it was told
		local notes = {}
		local at = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local stranger = { userId = -1002, name = "Stranger" }
		function stranger.present()
			return true
		end
		function stranger.profile()
			return Profile.new()
		end
		function stranger.position()
			return at and at.Position
		end
		function stranger.send() end
		function stranger.notify(text)
			table.insert(notes, text)
		end
		Trade.handle(stranger, "request", args[2])
		return notes
	end
	if not bot then
		return nil, "spawn the bot first"
	end
	if command == "act" then
		-- Ready and Confirm are for the offers the bot was shown last, unless a revision is given
		local at = if args[2] == "ready" then 4 elseif args[2] == "confirm" then 3 else nil
		if at and args[at] == nil and bot.last then
			args[at] = bot.last.revision
		end
		Trade.handle(bot, table.unpack(args, 2, table.maxn(args)))
		return true
	elseif command == "state" then
		return {
			profile = copy(bot.data),
			snapshot = copy(bot.last),
			notes = copy(bot.notes),
			saves = bot.saves,
			changes = bot.changes,
		}
	elseif command == "wing" then
		local wing = { id = "w" .. bot.data.nextItemId, wingType = args[2], mutation = args[3] or "normal", stars = args[4] or 0 }
		if not Catalog.wings[wing.wingType] or not Catalog.mutations[wing.mutation] then
			return nil, "unknown wing or mutation"
		end
		bot.data.nextItemId += 1
		table.insert(bot.data.wings, wing)
		Trade.profileChanged(bot.userId)
		return copy(wing)
	elseif command == "aura" then
		local aura, reason = Rules.addAura(bot.data, args[2])
		if aura then
			Trade.profileChanged(bot.userId)
		end
		return copy(aura), reason
	elseif command == "set" then
		bot.data[args[2]] = args[3]
		Trade.profileChanged(bot.userId)
		return true
	elseif command == "saveFails" then
		bot.saveOk = not args[2]
		return true
	elseif command == "move" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			bot.at = root.Position + Vector3.new(args[2], 0, 0)
		end
		return true
	elseif command == "leave" then
		bot.here = false
		Trade.participantLeft(bot.userId, bot.name)
		return true
	elseif command == "remove" then
		Trade.participantLeft(bot.userId, bot.name)
		Trade.registerStandIn(bot.userId, nil)
		bot = nil
		return true
	end
	return nil, "unknown tradeBot command"
end

function Debug.start()
	if not RunService:IsStudio() then
		return
	end
	local Data = require(script.Parent.Data)
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local Catalog = require(Shared:WaitForChild("Catalog"))
	local Profile = require(Shared:WaitForChild("Profile"))
	local Rules = require(Shared:WaitForChild("Rules"))
	local WingLimit = require(Shared:WaitForChild("WingLimit"))

	local fn = Instance.new("BindableFunction")
	fn.Name = "DebugProfile"
	fn.OnInvoke = function(playerName, op, ...)
		local unmark = nil
		local ok, a, b = pcall(function(...)
			local args = { ... }
			local player = Players:FindFirstChild(playerName)
			if not player then
				return nil, "no such player"
			end
			local profile = Data.get(player)
			if not profile then
				return nil, "profile not loaded"
			end
			local result = nil
			if not UNMARKED[op] and not profile.debugged then
				profile.debugged = true -- first, because some commands save by themselves
				Data.changed(player)
				unmark = function()
					profile.debugged = nil
				end
			end
			if op == "tradeBot" then
				return tradeBot(player, args, require(script.Parent.Trade), Profile, Rules, Catalog)
			elseif op == "fight" then
				-- "fight", planetId: awakens its guardian; see also the workspace attribute TestBossHealthScale
				return require(script.Parent.Boss).awaken(args[1])
			elseif op == "get" then
				return copy(profile)
			elseif op == "coins" then
				profile.coins = args[1]
			elseif op == "mineral" then
				profile.minerals[args[1]] = args[2]
			elseif op == "energy" then
				profile.energy[args[1]] = args[2]
			elseif op == "fragments" then
				profile.fragments[args[1]] = args[2]
			elseif op == "material" then
				profile.materials[args[1]] = args[2]
			elseif op == "wing" then
				local wingType, mutation, stars = args[1], args[2] or "normal", args[3] or 0
				if not Catalog.wings[wingType] then
					return nil, "unknown wing type"
				end
				if not Catalog.mutations[mutation] then
					return nil, "unknown mutation"
				end
				local wing = {
					id = "w" .. profile.nextItemId,
					wingType = wingType,
					mutation = mutation,
					stars = math.clamp(math.floor(tonumber(stars) or 0), 0, 3),
				}
				profile.nextItemId += 1
				table.insert(profile.wings, wing)
				result = copy(wing)
			elseif op == "unlock" then
				profile.unlocked[args[1]] = true
				profile.reached = WingLimit.reached(profile) -- as in Rules.unlockPlanet
			elseif op == "pickaxe" then
				profile.pickaxe = args[1]
			elseif op == "upgrade" then
				profile.upgrades[args[1]] = args[2]
			elseif op == "equip" then
				profile.equippedWing = args[1]
			elseif op == "aurapoints" then
				profile.auraPoints = args[1]
			elseif op == "aura" then
				local aura, reason = Rules.addAura(profile, args[1])
				if not aura then
					return nil, reason
				end
				result = copy(aura)
			elseif op == "auraRoll" then
				-- the same grant path as the meditation loop, with chosen rolls
				local aura, reason = require(script.Parent.Meditation).grantRoll(player, args[1], args[2])
				if not aura then
					return nil, reason
				end
				result = copy(aura)
			elseif op == "left" then
				-- the same path as Data.onLeaving
				local left, reason = Rules.markLeft(profile, os.time() - (tonumber(args[1]) or 0))
				if not left then
					return nil, reason
				end
			elseif op == "offline" then
				-- the same pay path as Data.onLoaded
				local paid = require(script.Parent.Meditation).payOffline(player, profile, os.time())
				if not paid then
					return nil, "nothing to pay"
				end
				return copy(paid)
			elseif op == "receipt" then
				-- "receipt", purchaseId, packId or productId, playerId (default: this player):
				-- a fake receipt through the same function as ProcessReceipt
				local product = args[2]
				local decision = require(script.Parent.Store).processReceipt({
					PurchaseId = args[1],
					ProductId = if type(product) == "number" then product else 0,
					PlayerId = args[3] or player.UserId,
				}, if type(product) == "string" then product else nil)
				-- the store has already saved and published what it changed
				return decision.Name
			elseif op == "pile" then
				-- "pile", minutes: that many minutes of income lie on the plot; none: it is full
				local filled, reason = require(script.Parent.PlotIncome).fill(player, args[1])
				if not filled then
					return nil, reason
				end
				result = filled
			elseif op == "weather" then
				-- "weather", family ("fire"): its weather begins now; none: back to the clock
				local set, reason = require(script.Parent.PlotIncome).forceWeather(args[1])
				if not set then
					return nil, reason
				end
				result = set
			elseif op == "core" then
				-- "core", part (0 to 1): the station's Core is filled so far; none: it is full
				return require(script.Parent.StationCore).fill(args[1])
			elseif op == "policy" then
				-- "policy", true: treat this player as policy restricted; false: stop
				return require(script.Parent.Policy).studioForceRestricted(player, args[1] == true)
			elseif op == "pass" then
				profile.passes[args[1]] = if args[2] then true else nil
			elseif op == "load" then
				-- puts a copy taken with "get" back (to restore a saved test profile after a playtest).
				-- Checked and repaired before anything is cleared: this place saves to a real DataStore.
				if type(args[1]) ~= "table" then
					return nil, "load needs a profile table"
				end
				local loaded = Profile.reconcile(copy(args[1]))
				for k in profile do
					profile[k] = nil
				end
				for k, v in loaded do
					profile[k] = v
				end
				profile.debugged = true
			elseif op == "reset" then
				for k in profile do
					profile[k] = nil
				end
				for k, v in Profile.reconcile(nil) do
					profile[k] = v
				end
			else
				return nil, "unknown op"
			end
			Data.changed(player)
			return result
		end, ...)
		if not ok then
			return nil, tostring(a)
		end
		if a == nil and b ~= nil and unmark then
			unmark() -- refused: nothing was changed
		end
		return a, b
	end
	fn.Parent = ServerStorage
end

return Debug

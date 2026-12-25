-- Fake Roblox world for loading src/server/Data.luau under Lune: a fake clock
-- with a coroutine scheduler (task.*), a controllable DataStore, players,
-- and the services Data reads through game:GetService.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local LeftErrors = require("./left_errors")
local Profile = require("../../src/shared/Profile")
local Rules = require("../../src/shared/Rules")
local Storable = require("./storable")

local BASE_TIME = 1_700_000_000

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

local Fakes = {}

function Fakes.new(options)
	options = options or {}
	local world = {
		now = 0,
		clockLost = 0, -- seconds for which os.clock stood still while os.time went on
		warnings = {},
		errors = {}, -- of background threads; a test fails for those that are left in it (left_errors)
		sent = {}, -- { player, profile, news, gone } for each Profile event; profile: what the client's State has then
		players = {},
		studio = options.studio or false,
		jobId = if options.jobId ~= nil then options.jobId else "job-A",
		closeFn = nil,
	}

	-- Scheduler ---------------------------------------------------------------
	local queue = {}
	local seq = 0

	local function schedule(co, at, args)
		seq += 1
		table.insert(queue, { co = co, at = at, seq = seq, args = args })
	end

	local function step(co, args)
		local ok, res = coroutine.resume(co, table.unpack(args or {}, 1, args and args.n or 0))
		if not ok then
			LeftErrors.add(world.errors, tostring(res))
		elseif coroutine.status(co) ~= "dead" then
			schedule(co, world.now + (res or 0))
		end
	end

	local task = {}
	function task.spawn(f, ...)
		step(coroutine.create(f), table.pack(...))
	end
	function task.delay(n, f, ...)
		schedule(coroutine.create(f), world.now + n, table.pack(...))
	end
	function task.defer(f, ...)
		task.delay(0, f, ...)
	end
	function task.wait(n)
		local seconds = math.max(n or 0, 1 / 60) -- like Roblox, a wait is at least one frame
		coroutine.yield(seconds)
		return seconds
	end

	function world.advance(dt)
		local target = world.now + dt
		while true do
			local best, bestIndex
			for i, e in queue do
				if e.at <= target and (best == nil or e.at < best.at or (e.at == best.at and e.seq < best.seq)) then
					best, bestIndex = e, i
				end
			end
			if not best then
				break
			end
			table.remove(queue, bestIndex)
			world.now = math.max(world.now, best.at)
			step(best.co, best.args)
		end
		world.now = target
	end
	function world.settle()
		world.advance(0)
	end

	-- DataStore ---------------------------------------------------------------
	local records = options.records or {} -- the records of another world: a second server on the same store
	local store = {
		records = records,
		writes = {}, -- { key, value } for every committed UpdateAsync
		failCount = 0, -- next N calls error
		failAll = false,
		failKeys = {}, -- [key] = true: every call for that key errors
		latency = function(_key)
			return 0
		end,
		loseAnswers = 0, -- next N calls write and then error all the same
		calls = 0,
	}
	world.store = store

	-- Always a fault of the game, so it also counts as an error when the caller catches it.
	local function refuse(reason: string?)
		if reason then
			LeftErrors.add(world.errors, "DataStore: " .. reason)
			error("DataStore: " .. reason)
		end
	end

	function store.UpdateAsync(_self, key, transform)
		refuse(Storable.badKey(key))
		store.calls += 1
		if store.failKeys[key] or store.failAll or store.failCount > 0 then
			store.failCount = math.max(0, store.failCount - 1)
			error("503 DataStore unavailable")
		end
		local delay = store.latency(key)
		if delay > 0 then
			task.wait(delay)
		end
		local result = transform(deepCopy(records[key]))
		if result ~= nil then
			refuse(Storable.badValue(result))
			records[key] = deepCopy(result)
			table.insert(store.writes, { key = key, value = deepCopy(result) })
		end
		if store.loseAnswers > 0 then
			store.loseAnswers -= 1
			error("504 The answer was lost")
		end
		return result
	end

	-- Players -----------------------------------------------------------------
	local function signal()
		local s = { handlers = {} }
		function s.Connect(_self, f)
			table.insert(s.handlers, f)
			return { Disconnect = function() end }
		end
		function s.Fire(...)
			for _, f in s.handlers do
				f(...)
			end
		end
		return s
	end

	local Players = { Name = "Players", PlayerAdded = signal(), PlayerRemoving = signal() }
	function Players.GetPlayers(_self)
		local out = {}
		for _, p in world.players do
			if p.Parent ~= nil then
				table.insert(out, p)
			end
		end
		return out
	end

	function world.removePlayer(p)
		if p.Parent == nil then
			return
		end
		Players.PlayerRemoving.Fire(p)
		p.Parent = nil
	end

	function world.newPlayer(userId)
		local p = { UserId = userId, Name = "P" .. userId, Parent = Players, kicks = {} }
		function p.Kick(self, message)
			table.insert(self.kicks, message)
			task.defer(function()
				world.removePlayer(self)
			end)
		end
		table.insert(world.players, p)
		return p
	end

	-- Adds a player and fires PlayerAdded.
	function world.join(userId)
		local p = world.newPlayer(userId)
		Players.PlayerAdded.Fire(p)
		return p
	end
	function world.leave(p)
		world.removePlayer(p)
	end

	-- Services and environment -------------------------------------------------
	local guid = 0
	local services = {
		DataStoreService = {
			GetDataStore = function(_self, _name)
				return store
			end,
		},
		Players = Players,
		RunService = {
			IsStudio = function()
				return world.studio
			end,
		},
		HttpService = {
			GenerateGUID = function()
				guid += 1
				return "guid-" .. guid
			end,
		},
		ReplicatedStorage = { Shared = { Profile = Profile, Rules = Rules } },
	}
	local game = {
		JobId = world.jobId,
		GetService = function(_self, name)
			return services[name]
		end,
		BindToClose = function(_self, f)
			world.closeFn = f
		end,
	}

	local clients = {} -- [player] = the profile there
	local remotes = {
		event = function(_name)
			return {
				FireClient = function(_self, player, news, gone)
					news = deepCopy(news)
					local profile = if gone then table.clone(clients[player]) else {}
					for field, value in news do
						profile[field] = value
					end
					for _, field in gone or {} do
						profile[field] = nil
					end
					clients[player] = profile
					table.insert(world.sent, { player = player, profile = profile, news = news, gone = gone })
				end,
			}
		end,
	}

	local osLib = {
		time = function()
			return BASE_TIME + math.floor(world.now)
		end,
		clock = function()
			return world.now - world.clockLost
		end,
	}

	local environment = {
		game = game,
		task = task,
		os = osLib,
		warn = function(...)
			table.insert(world.warnings, table.concat(table.pack(...), " "))
		end,
		script = { Parent = { Remotes = remotes } },
		require = function(m)
			return m
		end,
	}

	local source = fs.readFile(process.env.DATA_SRC or "src/server/Data.luau") -- DATA_SRC lets mutation checks load a scratch copy
	local chunk = luau.load(luau.compile(source), { environment = environment, debugName = "Data" })
	world.spawn = task.spawn
	world.wait = task.wait
	world.Data = chunk()
	world.Profile = Profile
	local limiter = luau.compile(fs.readFile("src/server/Limiter.luau"))
	world.Limiter = luau.load(limiter, { environment = environment, debugName = "Limiter" })()

	local guard = luau.compile(fs.readFile("src/server/Guard.luau"))
	world.Guard = luau.load(guard, { environment = environment, debugName = "Guard" })()

	-- Takes every player to be where their character stands; a spec that is about trust puts its own `position` here.
	world.Flight = {
		position = function(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character.FindFirstChildOfClass and character:FindFirstChildOfClass("Humanoid")
			return if root and not (humanoid and humanoid.Health <= 0) then root.Position else nil
		end,
	}

	local progress = luau.compile(fs.readFile("src/server/Progress.luau"))
	world.Progress = luau.load(progress, { environment = environment, debugName = "Progress" })()
	world.progress = {} -- everything reported: { player, kind, amount, detail }
	world.Progress.on(function(player, kind, amount, detail)
		table.insert(world.progress, { player = player, kind = kind, amount = amount, detail = detail })
	end)
	-- The reports of one kind.
	function world.reported(kind)
		local out = {}
		for _, r in world.progress do
			if r.kind == kind then
				table.insert(out, r)
			end
		end
		return out
	end

	-- Loads another server module into this world, next to Data. `services` adds to the fake
	-- services, `globals` to the module's environment. `services_.Siblings` are the modules it finds
	-- beside it, next to Data, Progress and Remotes. `inside` names locals of the module to hand out as
	-- Module.inside, for what no remote reaches.
	function world.load(path, services_, globals, inside)
		local env = table.clone(environment)
		env.game = {
			JobId = world.jobId,
			GetService = function(_self, name)
				return services_[name] or services[name]
			end,
		}
		local siblings = services_.Siblings or {}
		siblings.Data, siblings.Remotes, siblings.Limiter = world.Data, services_.Remotes, world.Limiter
		env.script = { Parent = siblings }
		for k, v in globals do
			env[k] = v
		end
		env.script.Parent.Progress = env.script.Parent.Progress or world.Progress
		env.script.Parent.Guard = env.script.Parent.Guard or world.Guard
		env.script.Parent.Limiter = env.script.Parent.Limiter or world.Limiter
		env.script.Parent.Flight = env.script.Parent.Flight or world.Flight
		env.script.Parent.NodeLooks = env.script.Parent.NodeLooks or luau.load(luau.compile(fs.readFile("src/server/NodeLooks.luau")), { debugName = "NodeLooks" })()
		local source = fs.readFile(path)
		if inside then
			local fields = {}
			for _, name in inside do
				table.insert(fields, name .. " = " .. name)
			end
			source = string.gsub(source, "\nreturn (%w+)%s*$", "\n%1.inside = { " .. table.concat(fields, ", ") .. " }\nreturn %1\n")
		end
		local chunk = luau.load(luau.compile(source), { environment = env, debugName = path })
		return chunk()
	end

	-- Calls the BindToClose callback in its own thread.
	function world.close()
		world.finishedClose = false
		task.spawn(function()
			world.closeFn()
			world.finishedClose = true
		end)
	end

	function world.record(userId)
		return records["p_" .. userId]
	end

	function world.seed(userId, profileData, lock)
		records["p_" .. userId] = {
			profile = profileData,
			lockedBy = lock and lock.by or nil,
			lockedAt = lock and lock.at or nil,
		}
	end
	world.time = osLib.time

	return world
end

return Fakes

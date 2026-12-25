-- The Core of the station (rules: CoreRules, look: CoreBuilder, CoreView). Everybody gives minerals to it; when it is
-- full, the Star Heart comes to the arena outside the timetable, as soon as there is room for it. Its state is not
-- saved. Each client gets CoreState({ filled, players, mine, limited, comesAt, best }) when something changes: mine
-- is what they gave to this one while others were here, limited whether it may be only half (others help too),
-- comesAt (os.time) when a full one calls the Star Heart.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(script.Parent.Arena)
local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage.Shared
local CoreRules = require(Shared.CoreRules)
local Format = require(Shared.Format)
local Layout = require(Shared.Layout)

local TICK = 1
local KIND = "star_heart"
local AT = Layout.station.core.pos
local SOON = 5 -- seconds: less to wait is not worth a number

local StationCore = {}

local core = CoreRules.new()
local comesAt: number? = nil -- of a full one
local filler: string? = nil -- who gave the last part of a full one
local sent = "" -- what the clients know

local function tellAll(text: string)
	Remotes.event("Notify"):FireAllClients(text, "info")
end

---------------------------------------------------------------- what the clients know
local function stateFor(player: Player)
	local id, players = player.UserId, #Players:GetPlayers()
	return {
		filled = core.filled, players = players, mine = core.shared[id] or 0, limited = CoreRules.limited(core, id, players, os.time()), comesAt = comesAt,
		best = CoreRules.best(core),
	}
end

local function show()
	local helping, now = 0, os.time() -- one fewer: the limit of another may be over
	for _, at in core.gaveAt do
		helping += if now - at < CoreRules.HELPING then 1 else 0
	end
	local parts = { core.filled, #Players:GetPlayers(), comesAt or 0, helping }
	for _, helper in CoreRules.best(core) do
		table.insert(parts, helper.name .. helper.power)
	end
	local key = table.concat(parts, "|")
	if key == sent then
		return
	end
	sent = key
	for _, player in Players:GetPlayers() do
		Remotes.event("CoreState"):FireClient(player, stateFor(player))
	end
end

---------------------------------------------------------------- full
-- Calls the Star Heart as soon as the arena has room for it.
local function look()
	local now = os.time()
	CoreRules.newDay(core, now)
	if core.filled >= 1 then
		local readyAt = CoreRules.readyAt(core, now)
		if readyAt <= now and Arena.extra(KIND) then
			CoreRules.called(core, now)
			comesAt = nil
			tellAll(if filler then `{filler} filled the Core! The Star Heart is coming.` else "The Core calls the Star Heart!")
			filler = nil
		else
			comesAt = Arena.extraAt(readyAt)
			if filler and comesAt - now > SOON then
				tellAll(`{filler} filled the Core! The Star Heart comes in {Format.time(comesAt - now, true)}.`)
				filler = nil -- said; when it comes, the Core speaks for itself
			end
		end
	end
	show()
end

---------------------------------------------------------------- giving
local function isNear(player: Player): boolean
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	return position ~= nil and (position - Vector3.new(AT.x, AT.y, AT.z)).Magnitude <= CoreRules.RANGE
end

-- mineralId: only that one; nil: all that the Core takes. Answers { count, coins }, or nil and why.
function StationCore.give(player: Player, mineralId: any)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	if mineralId ~= nil and type(mineralId) ~= "string" then
		return nil, "nothing"
	end
	if not isNear(player) then
		return nil, "too_far"
	end
	local given, why = CoreRules.give(core, profile, player.UserId, player.DisplayName, #Players:GetPlayers(), os.time(), mineralId)
	if not given then
		return nil, why
	end
	Data.changed(player)
	if core.filled >= 1 then
		filler = player.DisplayName
	end
	look()
	return { count = given.count, coins = given.coins }
end

-- For Debug, in Studio only: the Core is filled so far, full without a number. The Star Heart is for everybody here,
-- so they all stay off the leaderboards.
local marking = false
function StationCore.fill(part: any): number
	if not marking then
		marking = true
		Data.onLoaded(function(player, profile)
			profile.debugged = true
			Data.changed(player)
		end)
	end
	core.filled = if type(part) == "number" and part == part then math.clamp(part, 0, 1) else 1
	comesAt = nil
	look()
	return core.filled
end

function StationCore.start()
	Remotes.event("CoreState")
	Remotes.event("Notify")
	Remotes.handle("GetCoreState", stateFor)
	Remotes.handle("CoreGive", Limiter.wrap("CoreGive", StationCore.give))
	while true do
		task.wait(TICK)
		Guard.run("StationCore: a look", nil, look)
	end
end

return StationCore

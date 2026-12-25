-- The daily reward's remote. Rules: Daily. The client reads the ladder from its profile (Daily.view).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Daily = require(ReplicatedStorage.Shared.Daily)

local DailyServer = {}

local random = Random.new()
local function rand(): number
	return random:NextNumber()
end

-- Returns what was given (Rewards.give), or nil, reason.
function DailyServer.claim(player)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local given, reason = Daily.claim(profile, os.time(), rand)
	if not given then
		return nil, reason
	end
	Data.changed(player)
	if given.wing then
		Progress.wing(player, given.wing, "daily")
	end
	return given
end

function DailyServer.start()
	Remotes.handle("DailyClaim", Limiter.wrap("DailyClaim", DailyServer.claim))
end

return DailyServer

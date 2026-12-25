-- Quests in play: draws them, counts what players do, pays claims and begins new days. Rules: Quests.
-- The client reads them from its profile (Quests.view).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Rewards = require(ReplicatedStorage.Shared.Rewards)

local INTERVAL = 10 -- seconds between two looks at the clock
local HITS_GAP = 2 -- at most this often a fight sends its progress: the whole profile goes to the client

local QuestServer = {}

local random = Random.new()
local function rand(): number
	return random:NextNumber()
end

local function notify(player, text: string)
	Remotes.event("Notify"):FireClient(player, text, "good")
end

-- The rewards of a reset, up to 8, in one line, and a wing in its own: only 5 notices show at once.
local function tellPaid(player, paid)
	local sum = {}
	for _, given in paid do
		for _, field in { "coins", "auraPoints", "fragments" } do
			if given[field] then
				sum[field] = (sum[field] or 0) + given[field]
			end
		end
		sum.planetId = sum.planetId or given.planetId
	end
	if next(sum) ~= nil then
		notify(player, "Past quests: +" .. Rewards.text(sum))
	end
	for _, given in paid do
		if given.wing then
			notify(player, "Past quests: +" .. Rewards.wingName(given.wing))
			Progress.wing(player, given.wing, "quest")
		end
	end
end

-- The profile with the quests of today, or nil.
local function present(player)
	local profile = Data.get(player)
	if not profile then
		return nil
	end
	local changed, paid = Quests.refresh(profile, player.UserId, os.time(), rand)
	if changed then
		Data.changed(player)
	end
	if #paid > 0 then
		tellPaid(player, paid)
	end
	return profile
end

local sending = setmetatable({}, { __mode = "k" }) -- [player] = true while a send of hits waits

local function sendHits(player)
	if sending[player] then
		return
	end
	sending[player] = true
	task.delay(HITS_GAP, function()
		sending[player] = nil
		Data.changed(player)
	end)
end

-- Returns what was given (Rewards.give), or nil, reason.
function QuestServer.claim(player, id)
	local profile = present(player)
	if not profile then
		return nil, "no_profile"
	end
	local given, reason = Quests.claim(profile, id, rand)
	if not given then
		return nil, reason
	end
	Data.changed(player)
	if given.wing then
		Progress.wing(player, given.wing, "quest")
	end
	return given
end

function QuestServer.start()
	Remotes.event("Notify")
	Remotes.handle("QuestClaim", Limiter.wrap("QuestClaim", QuestServer.claim))
	Data.onLoaded(present)
	Progress.on(function(player, kind, amount, detail)
		local profile = present(player)
		if not profile then
			return
		end
		local changed, finished = Quests.record(profile, kind, amount, detail)
		if changed and kind == "damage" and #finished == 0 then
			sendHits(player)
		elseif changed then
			Data.changed(player)
		end
		for _, text in finished do
			notify(player, "Quest done: " .. text)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(INTERVAL)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(present, player)
				if not ok then
					warn("Quests failed: " .. tostring(err))
				end
			end
		end
	end)
end

return QuestServer

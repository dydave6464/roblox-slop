-- More Coins for each Roblox friend in the same server. Only Roblox is asked, never the client. The
-- answer is kept while both are here: Roblox itself remembers it for as long.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Social = require(ReplicatedStorage.Shared.Social)

local FIRST_RETRY_SECONDS, MAX_RETRY_SECONDS = 2, 60

local Friends = {}

local friendsOf = {} -- [player] = { [friend here] = true }, for every player in the server

local function apply(player)
	local profile, friends = Data.get(player), friendsOf[player]
	if not profile or not friends then
		return -- still loading: onLoaded comes back
	end
	local count = 0
	for _ in friends do
		count += 1
	end
	local bonus = if count > 0 then Social.friendBonus(count) else nil
	if profile.live.friends ~= bonus then
		profile.live.friends = bonus
		Data.changed(player)
	end
end

-- Asks until there is an answer or one of the two is gone.
local function check(a, b)
	local delay = FIRST_RETRY_SECONDS
	while friendsOf[a] and friendsOf[b] do
		local ok, are = pcall(function()
			return a:IsFriendsWithAsync(b.UserId)
		end)
		if ok then
			if are and friendsOf[a] and friendsOf[b] then
				friendsOf[a][b], friendsOf[b][a] = true, true
				apply(a)
				apply(b)
			end
			return
		end
		task.wait(delay)
		delay = math.min(delay * 2, MAX_RETRY_SECONDS)
	end
end

local function added(player)
	if friendsOf[player] or player.Parent ~= Players then
		return
	end
	local others = table.clone(friendsOf)
	friendsOf[player] = {}
	for other in others do
		task.spawn(check, player, other)
	end
end

local function removed(player)
	friendsOf[player] = nil
	for other, friends in friendsOf do
		if friends[player] then
			friends[player] = nil
			apply(other)
		end
	end
end

function Friends.start()
	Data.onLoaded(apply)
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(removed)
	for _, player in Players:GetPlayers() do
		added(player)
	end
end

return Friends

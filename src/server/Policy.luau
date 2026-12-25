-- What Roblox policy allows each player: paid random items (coins can be
-- bought with Robux, so a random roll paid in coins is one) and trading items
-- bought with coins or Robux. The answer is asked once per player, retried
-- until it arrives and forgotten when the player leaves. Until it is known the
-- player is treated as restricted. Both answers are also Player attributes,
-- so interfaces can explain: PaidRandomRestricted, PaidTradingAllowed.
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local RunService = game:GetService("RunService")

local FIRST_RETRY_SECONDS = 2
local MAX_RETRY_SECONDS = 60

local Policy = {}

-- [Player] = { info: { randomRestricted, tradingAllowed }?, forced: boolean? }
local states = {}

local RESTRICTED = { randomRestricted = true, tradingAllowed = false }

-- The answer that counts: nil while unknown.
local function current(state)
	if state.forced then
		return RESTRICTED
	end
	return state.info
end

local function publish(player, info)
	player:SetAttribute("PaidRandomRestricted", info == nil or info.randomRestricted)
	player:SetAttribute("PaidTradingAllowed", info ~= nil and info.tradingAllowed)
end

local function fetch(player, state)
	local delay = FIRST_RETRY_SECONDS
	while states[player] == state and player.Parent ~= nil do
		local ok, result = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if states[player] ~= state or player.Parent == nil then
			return
		end
		if
			ok
			and type(result) == "table"
			and type(result.ArePaidRandomItemsRestricted) == "boolean"
			and type(result.IsPaidItemTradingAllowed) == "boolean"
		then
			state.info = {
				randomRestricted = result.ArePaidRandomItemsRestricted,
				tradingAllowed = result.IsPaidItemTradingAllowed,
			}
			publish(player, current(state))
			return
		end
		task.wait(delay)
		delay = math.min(delay * 2, MAX_RETRY_SECONDS)
	end
end

-- Starts asking about a player, once. Also called by the questions below, so
-- they work whatever order the modules start in.
local function watch(player)
	if states[player] == nil and player.Parent ~= nil then
		local state = {}
		states[player] = state
		publish(player, nil)
		task.spawn(fetch, player, state)
	end
	return states[player]
end

-- True unless Roblox has said this player may have paid random items. Never yields.
function Policy.randomRestricted(player): boolean
	local state = watch(player)
	local info = state and current(state)
	return info == nil or info.randomRestricted
end

-- True only once Roblox has said this player may trade paid items. Never yields.
function Policy.tradingAllowed(player): boolean
	local state = watch(player)
	local info = state and current(state)
	return info ~= nil and info.tradingAllowed
end

-- For Studio playtests (the debug op "policy"): treat a player as restricted,
-- or stop doing so. Does nothing and returns false anywhere else.
function Policy.studioForceRestricted(player, forced: boolean): boolean
	if not RunService:IsStudio() then
		return false
	end
	local state = watch(player)
	if state == nil then
		return false
	end
	state.forced = forced or nil
	publish(player, current(state))
	return true
end

function Policy.start()
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Policy

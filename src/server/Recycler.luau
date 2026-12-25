-- Server side of the Star Recycler: takes spare wings, draws the prize of a spin, saves it, and only then answers. The
-- wheel of the client shows what was drawn here. The rules are in Shared.Recycler.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Policy = require(script.Parent.Policy)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Rules = require(ReplicatedStorage.Shared.Recycler)

local TAG = "Recycler"
local RANGE = 25
local SAVE_WAIT = 2 -- seconds; a slower save goes on behind the answer
local random = Random.new()

local Recycler = {}

local spinning = setmetatable({}, { __mode = "k" }) -- [player] = true, until the last spin is answered

local function near(player): boolean
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player)
	if not position then
		return false
	end
	for _, inst in CollectionService:GetTagged(TAG) do
		if inst:IsDescendantOf(workspace) and (inst:GetPivot().Position - position).Magnitude <= RANGE then
			return true
		end
	end
	return false
end

-- The profile, or nil and why.
local function prepare(player)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	elseif not near(player) then
		return nil, "too_far"
	elseif spinning[player] then
		return nil, "busy"
	end
	return profile
end

-- Returns { count, dust }, or nil and why.
function Recycler.put(player, ids)
	local profile, reason = prepare(player)
	if not profile then
		return nil, reason
	end
	local trade = require(script.Parent.Trade) -- like Flight
	for _, id in if type(ids) == "table" then ids else {} do
		if type(id) == "string" and trade.isOffered(player, "wing", id) then
			return nil, "offered"
		end
	end
	local done, why = Rules.put(profile, ids)
	if not done then
		return nil, why
	end
	Data.changed(player)
	return done
end

local function save(player)
	local saved, limit = false, os.clock() + SAVE_WAIT
	task.spawn(function()
		Data.saveNow(player)
		saved = true
	end)
	while not saved and os.clock() < limit do
		task.wait(0.05)
	end
end

-- shown: what the window offered, "wheel" or "exchange"; if this player gets the other one, nothing happens and the
-- answer is "changed". Returns { prize, given }, for the exchange { given }, or nil and why.
function Recycler.spin(player, shown)
	local profile, reason = prepare(player)
	if not profile then
		return nil, reason
	end
	local kind = if Policy.randomRestricted(player) then "exchange" else "wheel"
	if shown ~= kind then
		return nil, if shown == "wheel" or shown == "exchange" then "changed" else "bad_request"
	end
	local done, why
	if kind == "exchange" then
		done, why = Rules.swap(profile, os.time())
	else
		done, why = Rules.spin(profile, os.time(), random:NextNumber(), random:NextNumber(), random:NextNumber())
	end
	if not done then
		return nil, why
	end
	spinning[player] = true
	local ok, err = pcall(function()
		Data.changed(player)
		if done.given.wing then
			Progress.wing(player, done.given.wing, "recycler")
		end
		save(player)
	end)
	spinning[player] = nil
	if not ok then -- the prize is his all the same
		warn("Recycler: " .. tostring(err))
	end
	return done
end

function Recycler.start()
	Remotes.handle("RecyclerPut", Limiter.wrap("RecyclerPut", Recycler.put))
	Remotes.handle("RecyclerSpin", Limiter.wrap("RecyclerSpin", Recycler.spin))
end

return Recycler

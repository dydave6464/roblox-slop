-- Server side of the collection book: writes down every wing gained by own play or purchase, and
-- gives the gifts of its steps.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Bonus = require(ReplicatedStorage.Shared.Bonus)
local BookRules = require(ReplicatedStorage.Shared.Book)
local Rewards = require(ReplicatedStorage.Shared.Rewards)

local Book = {}

function Book.record(player, kind, _amount, detail)
	if kind ~= "wing" then
		return
	end
	local profile = Data.get(player)
	local before = if profile then Bonus.book(profile) else 0
	if not profile or not BookRules.add(profile, detail.wingType, detail.mutation) then
		return
	end
	Data.changed(player)
	local percent = math.floor((Bonus.book(profile) - before) * 100 + 0.5)
	Remotes.event("Notify"):FireClient(player, `New in your collection: {Rewards.wingName(detail)}, +{percent} % Coins`, "good")
end

-- BookClaim(entries): returns what was given (Rewards.give), or nil, reason.
function Book.claim(player, entries)
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local given, reason = BookRules.claim(profile, entries)
	if not given then
		return nil, reason
	end
	Data.changed(player)
	return given
end

function Book.start()
	Remotes.event("Notify")
	Remotes.handle("BookClaim", Limiter.wrap("BookClaim", Book.claim))
	Progress.on(Book.record)
end

return Book

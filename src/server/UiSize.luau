-- Saves what the player chooses under Settings: how large the interface is ("UI size") and what is heard.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)
local Profile = require(ReplicatedStorage.Shared.Profile)

local UiSize = {}

-- The remote's handler for one field: returns true, or nil, reason.
local function saver(field: string, cleaned: (any) -> any)
	return function(player, value)
		local clean = cleaned(value)
		if not clean then
			return nil, "bad_request"
		end
		local profile = Data.get(player)
		if not profile then
			return nil, "no_profile"
		end
		if profile[field] ~= clean then
			profile[field] = clean
			Data.changed(player)
		end
		return true
	end
end

function UiSize.start()
	-- a size beyond the smallest or largest becomes that one
	Remotes.handle("UiSize", Limiter.wrap("UiSize", saver("uiSize", Profile.cleanUiSize)))
	Remotes.handle("SoundMode", Limiter.wrap("SoundMode", saver("soundMode", Profile.cleanSoundMode)))
end

return UiSize

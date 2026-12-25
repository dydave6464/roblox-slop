-- What the player chooses under Settings, the size of the interface and what is heard: sets the saved choice when the
-- profile comes, and sends a new one.
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.State)
local Ui = require(script.Parent.Ui)

local UiSize = {}

-- One choice: the name of its remote and its field in the profile; set(value, true) shows a saved one, onChoice(f)
-- calls f(value) when the player has chosen.
local function keep(remote: string, field: string, set: (any, boolean) -> (), onChoice: ((any) -> ()) -> any)
	local taken = false -- the saved one is set, or the player was faster
	local wanted: any = nil -- to be sent; before the profile is there the server could not save it
	local sending = false

	-- One after the other, so that the last choice is also the last to arrive.
	local function send()
		if sending or not State.get() then
			return
		end
		sending = true
		while wanted do
			local value = wanted
			wanted = nil
			pcall(Remotes.ask, remote, value)
		end
		sending = false
	end

	onChoice(function(value)
		taken = true
		wanted = value
		send()
	end)
	State.onChange(function(profile)
		if not taken and profile[field] ~= nil then
			taken = true
			set(profile[field], true)
		end
		send()
	end)
end

function UiSize.start()
	keep("UiSize", "uiSize", Ui.setUiSize, Ui.onUiSize)
	keep("SoundMode", "soundMode", Sounds.setMode, Sounds.onMode)
end

return UiSize

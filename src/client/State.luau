-- The client's copy of the player's profile, fed by the Profile remote event: first the whole profile, then only the
-- fields that have changed. Whoever asks here always gets a whole one, a new table after each update.
local Remotes = require(script.Parent.Remotes)

local State = {}

local profile = nil
local listeners = {}

function State.get()
	return profile
end

-- callback(profile) runs on every update, and at once if a profile is present.
function State.onChange(callback)
	table.insert(listeners, callback)
	if profile ~= nil then
		task.spawn(callback, profile)
	end
end

-- gone: the names of fields that are no longer there; nil when `news` is the whole profile.
local function receive(news, gone: { string }?)
	if gone and profile ~= nil then
		local whole = table.clone(profile)
		for field, value in news do
			whole[field] = value
		end
		for _, field in gone do
			whole[field] = nil
		end
		profile = whole
	else
		profile = news
	end
	for _, callback in listeners do
		task.spawn(callback, profile)
	end
end

function State.start()
	Remotes.event("Profile").OnClientEvent:Connect(receive)
end

return State

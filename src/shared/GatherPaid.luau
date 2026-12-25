-- Which events of the Star Arena (Gather) have paid a player: profile.gathered, the ids of the latest ones.
-- Saved, so that an event pays once whatever server the player goes to. Pure Luau, needs no other module.
local GatherPaid = {}

GatherPaid.KEPT = 24 -- an event uses up to four, so this is more than any that can still pay
GatherPaid.LONGEST = 48 -- letters of an id

local function usable(id: any): boolean
	return type(id) == "string" and id ~= "" and #id <= GatherPaid.LONGEST
end

-- The saved list without what does not belong there: the newest last, each once.
function GatherPaid.clean(list: any): { string }
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for i = #list, 1, -1 do
		local id = list[i]
		if usable(id) and not table.find(out, id) and #out < GatherPaid.KEPT then
			table.insert(out, 1, id)
		end
	end
	return out
end

-- True once for each id, and it is written down; false ever after.
function GatherPaid.take(profile, id: string): boolean
	assert(usable(id), "bad id of an event")
	if table.find(profile.gathered, id) then
		return false
	end
	table.insert(profile.gathered, id)
	while #profile.gathered > GatherPaid.KEPT do
		table.remove(profile.gathered, 1)
	end
	return true
end

return GatherPaid

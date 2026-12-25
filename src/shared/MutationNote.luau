-- What a window with a mutation roll says about it: the odds, or that there is no roll.
local Catalog = require("./Catalog")

local MutationNote = {}

-- made: "bought" or "crafted". fixed: this player gets no random items (Policy.randomRestricted).
function MutationNote.text(made: string, fixed: boolean): string
	if fixed then
		return `Wings {made} here are always {Catalog.mutations.normal.name} for your account: no random mutation.`
	end
	local odds = {}
	for _, id in Catalog.mutationOrder do
		local mutation = Catalog.mutations[id]
		table.insert(odds, string.format("%s %g%%", mutation.name, mutation.chance))
	end
	return `Each {made} wing rolls a mutation: {table.concat(odds, ", ")}.`
end

return MutationNote

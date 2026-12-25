-- The errors of background threads in the fake worlds (fakes, map_client). Such an error stops nothing, so a test
-- fails for those that are still in its world's `errors` when it is over (tests/run.luau). A test that expects some
-- takes them out, with table.clear(world.errors) for example.
local LeftErrors = {}

local list = {}

-- Puts an error into a world's `errors`.
function LeftErrors.add(errors: { string }, text: string)
	table.insert(errors, text)
	table.insert(list, { errors = errors, text = text })
end

-- Runs a test, or a whole spec. Answers like pcall; errors that are left count as one of its own.
function LeftErrors.run(f, ...): (boolean, any)
	local ok, result = pcall(f, ...)
	local first, count = nil, 0
	for _, one in list do
		if table.find(one.errors, one.text) then
			first = first or one.text
			count += 1
		end
	end
	table.clear(list)
	if count == 0 then
		return ok, result
	end
	local left = `{count} errors left in background threads, the first: {first}`
	return false, if ok then left else `{result} ({left})`
end

return LeftErrors

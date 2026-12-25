-- What a Roblox DataStore refuses to save, for the fake one (fakes).
local Storable = {}

Storable.KEY_LENGTH = 50
Storable.MOST = 4194304 -- characters of a value, as JSON
local DEEPEST = 100 -- tables in tables: more is one that holds itself

-- Returns the length as JSON, about (nothing is escaped); throws the reason when it cannot be saved.
local function measure(value, path: string, depth: number): number
	local kind = type(value)
	if kind == "boolean" then
		return 5
	elseif kind == "number" then
		if value ~= value or math.abs(value) == math.huge then
			error(`{path} is {value}`, 0)
		end
		return #tostring(value)
	elseif kind == "string" then
		if not utf8.len(value) then
			error(`{path} is no valid UTF-8`, 0)
		end
		return #value + 2
	elseif kind ~= "table" then
		error(`{path} is a {typeof(value)}`, 0)
	elseif depth > DEEPEST then
		error(`{path} holds itself`, 0)
	end
	local size, names, places, last = 2, 0, 0, 0
	for key, one in value do
		if type(key) == "string" then
			names += 1
			size += measure(key, `a key of {path}`, depth) + 1
		elseif type(key) == "number" and key >= 1 and key % 1 == 0 then
			places += 1
			last = math.max(last, key)
		else
			error(`{path} has the key {tostring(key)}`, 0)
		end
		size += measure(one, `{path}.{key}`, depth + 1) + 1
	end
	if names > 0 and places > 0 then
		error(`{path} has names and places as keys`, 0)
	elseif places ~= last then
		error(`{path} has gaps`, 0)
	end
	return size
end

-- Both return the reason why it is refused, or nil.
function Storable.badKey(key): string?
	if type(key) ~= "string" or key == "" or #key > Storable.KEY_LENGTH then
		return `the key {tostring(key)} is not 1 to {Storable.KEY_LENGTH} characters`
	end
	return nil
end

function Storable.badValue(value): string?
	local ok, result = pcall(measure, value, "value", 1)
	if not ok then
		return result
	end
	return if result > Storable.MOST then `the value has {result} characters` else nil
end

return Storable

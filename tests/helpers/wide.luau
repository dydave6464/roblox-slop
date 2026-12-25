-- The shared modules as they are once every planet is a wide land: those that are not yet get a radius of 1,500 and empty
-- wilds, their regions the shift of Crystal's. load(name) gives a module of src/shared that knows only these.
-- edits: { [module name] = (its table) -> () }, for a spec that needs other data; sources: the same for the text of a module.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local RADIUS, SHIFT = 1500, 350

return function(edits: { [string]: (any) -> () }?, sources: { [string]: (string) -> string }?): (string) -> any
	local loaded = {}
	local function load(name: string)
		if loaded[name] ~= nil then
			return loaded[name]
		end
		local source = fs.readFile(`src/shared/{name}.luau`)
		if sources and sources[name] then
			source = sources[name](source)
		end
		local own = luau.load(luau.compile(source), {
			debugName = name,
			environment = setmetatable({
				require = function(path)
					return load(string.match(path, "([%w_]+)$") :: string)
				end,
			}, { __index = getfenv() }),
		})()
		if string.match(name, "^Outlands%u") and not own.wilds then
			own.radius, own.wilds = RADIUS, { changesBefore = 0, changes = {} }
			for _, region in own.regions or {} do
				local middle = math.rad((region.from + region.to) / 2)
				region.shift = { SHIFT * math.sign(math.cos(middle)), SHIFT * math.sign(math.sin(middle)) }
			end
		end
		if edits and edits[name] then
			edits[name](own)
		end
		loaded[name] = own
		return own
	end
	return load
end

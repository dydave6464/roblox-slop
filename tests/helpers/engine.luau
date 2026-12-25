-- What Mining and ShapeKit ask of the engine and Lune's instances do not have. A class can be given it only once in a run of the
-- specs, so those that need it share this.
local roblox = require("@lune/roblox")

local Engine = {}

Engine.destroying = {} -- what waits for the end of an instance: a test runs these once all the nodes so far are destroyed
roblox.implementProperty("Instance", "Destroying", function()
	return {
		Connect = function(_self, f)
			table.insert(Engine.destroying, f)
		end,
	}
end)

-- the fake workspace is a Folder
roblox.implementMethod("Folder", "GetServerTimeNow", function()
	return 0
end)

Engine.within = {} -- what GetPartsInPart answers: a test puts in what stands within every part
roblox.implementMethod("Folder", "GetPartsInPart", function()
	return Engine.within
end)

return Engine

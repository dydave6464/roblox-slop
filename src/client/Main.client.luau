-- Loads every client module next to this script and calls start() if present.
for _, child in script.Parent:GetChildren() do
	if child:IsA("ModuleScript") then
		task.spawn(function()
			local ok, result = pcall(require, child)
			if not ok then
				warn("Could not load client module " .. child.Name .. ": " .. tostring(result))
				return
			end
			if type(result) == "table" and type(result.start) == "function" then
				local started, err = pcall(result.start)
				if not started then
					warn("Client module " .. child.Name .. " failed to start: " .. tostring(err))
				end
			end
		end)
	end
end

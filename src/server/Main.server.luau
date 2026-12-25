-- Starts every server module that has a start() function.
for _, child in script.Parent:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if not ok then
			warn("Failed to load " .. child.Name .. ": " .. tostring(result))
		elseif type(result) == "table" and type(result.start) == "function" then
			task.spawn(function()
				local okStart, err = pcall(result.start)
				if not okStart then
					warn("Failed to start " .. child.Name .. ": " .. tostring(err))
				end
			end)
		end
	end
end

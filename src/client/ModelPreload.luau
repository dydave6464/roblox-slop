-- Loads the meshes and textures of the guardians and the merchant in the background after joining,
-- so that a guardian is complete when it first appears. Without the copies (server ModelPreload),
-- or when loading fails, they load when first seen, as anything else does.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HEAD_START = 6 -- seconds left to the interface, whose pictures show only once loaded
local ARRIVAL = 10 -- seconds to wait for the last of the copies

local ModelPreload = {}

-- Runs in its own thread (Main), so nothing waits for it.
function ModelPreload.start()
	if not game:IsLoaded() then
		game.Loaded:Wait() -- the join itself comes first
	end
	task.wait(HEAD_START)
	local folder = ReplicatedStorage:WaitForChild("ModelPreload", 60)
	if not folder then
		return
	end
	local waited = 0
	while #folder:GetChildren() < (folder:GetAttribute("Count") or 0) and waited < ARRIVAL do
		waited += task.wait(0.25)
	end
	local copies = folder:GetChildren()
	if #copies > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(copies)
		end)
	end
end

return ModelPreload

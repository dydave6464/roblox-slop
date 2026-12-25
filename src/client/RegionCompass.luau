-- In the regions and the wilds of a planet the tracker's sign leads to the nearest landing pad, an unknown region, or to
-- the merchant once the backpack is nearly full (RegionRules.compass), while the player follows nothing else.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local Tracker = require(script.Parent.Tracker)
local RegionRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RegionRules"))

local LOOK = 1 -- seconds

local RegionCompass = {}

local goal = nil

local function look()
	local profile = State.get()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = root and root.Position
	local now = if profile and at then RegionRules.compass(profile, { x = at.X, y = at.Y, z = at.Z }) else nil
	if (now and now.id) ~= (goal and goal.id) then -- the same goal stays the same table
		goal = now
		Tracker.help(goal)
	end
end

function RegionCompass.start()
	task.spawn(function()
		while true do
			local ok, problem = pcall(look)
			if not ok then
				warn("RegionCompass: " .. tostring(problem))
			end
			task.wait(LOOK)
		end
	end)
end

return RegionCompass

-- Moves the robots near the player. Only for looks, so it runs on each player's own device.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Idle = require(ReplicatedStorage:WaitForChild("Game"):WaitForChild("Idle"))
local SEE = 250 -- studs; robots further away stand still

RunService.Heartbeat:Connect(function()
	local eye, now = workspace.CurrentCamera.CFrame.Position, os.clock()
	for _, robot in CollectionService:GetTagged("Robot") do
		local home = robot:GetAttribute("Home")
		if home and robot:IsDescendantOf(workspace) and (home.Position - eye).Magnitude < SEE then
			-- Different starting points, so they don't all move together
			local start = home.X * 0.37 + home.Z * 0.23
			robot:PivotTo(home * Idle.offset(robot:GetAttribute("Style") or Idle.styleOf(robot:GetAttribute("RobotId")), now + start))
		end
	end
end)

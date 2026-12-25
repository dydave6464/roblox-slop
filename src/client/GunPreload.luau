-- Loads the meshes of the player's guns before a fight, so that the first gun does not start as plain
-- parts: when they come near an arena or a guardian is about to appear, and again when the slots change.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FightController = require(script.Parent.FightController)
local GunVisuals = require(script.Parent.GunVisuals)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))

local NEAR = 400 -- studs from the middle of an arena
local STEP = 1

local GunPreload = {}

local guardians: { [string]: boolean } = {} -- planets whose guardian is out or about to be
local loaded: string? = nil -- the guns of the slots they were loaded for

local function nearArena(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	for _, planet in Layout.planets do
		local center = planet.arena.center
		if (Vector3.new(center.x, center.y, center.z) - root.Position).Magnitude <= NEAR then
			return true
		end
	end
	return false
end

local function check()
	if next(guardians) == nil and not nearArena() then
		return
	end
	local guns = {}
	for _, slot in FightController.slots() do
		table.insert(guns, slot.gunId)
	end
	local key = table.concat(guns, " ")
	if key ~= "" and key ~= loaded then
		loaded = key
		GunVisuals.preload(guns)
	end
end

local function onBossState(s: any)
	if type(s) == "table" and type(s.planetId) == "string" then
		guardians[s.planetId] = if s.state == "warning" or s.state == "active" then true else nil
		check()
	end
end

-- Runs in its own thread (Main).
function GunPreload.start()
	FightController.onChange(check)
	task.spawn(function()
		Remotes.event("BossState").OnClientEvent:Connect(onBossState)
	end)
	while true do
		check()
		task.wait(STEP)
	end
end

return GunPreload

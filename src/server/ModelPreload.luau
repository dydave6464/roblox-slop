-- Our own guardian, merchant and Star Heart models live in ServerStorage, which clients never see. This puts
-- a copy of their meshes (with their textures; no rig, no lights) in ReplicatedStorage, so that
-- each client can load them before the first guardian appears (client ModelPreload).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Catalog = require(ReplicatedStorage.Shared.Catalog)

local MODELS = { "alien_merchant", "star_heart", "rift_leviathan" }
for bossId in Catalog.bosses do
	table.insert(MODELS, bossId)
end

local ModelPreload = {}

function ModelPreload.start()
	local folder = Instance.new("Folder")
	folder.Name = "ModelPreload"
	local assets = ServerStorage:FindFirstChild("StoreAssets")
	local count = 0
	for _, name in MODELS do
		local stored = assets and assets:FindFirstChild(name)
		for _, d in if stored then stored:GetDescendants() else {} do
			if d:IsA("MeshPart") then
				local copy = d:Clone()
				for _, child in copy:GetChildren() do
					if not child:IsA("SurfaceAppearance") then
						child:Destroy()
					end
				end
				copy.Parent = folder
				count += 1
			end
		end
	end
	folder:SetAttribute("Count", count) -- tells a client when it has them all
	folder.Parent = ReplicatedStorage
end

return ModelPreload

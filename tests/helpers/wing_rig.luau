-- Loads src/client/WingRig.luau with a stand-in for the meshes. options.meshes: "none" (they do not load), "later"
-- (after half a second), else at once. options.uploaded: wing types that count as uploaded too, with made-up meshes.
local roblox = require("@lune/roblox")

local Assets = require("../../src/shared/Assets")
local Client = require("./client")
local WingModels = require("../../src/shared/WingModels")

local function mesh(id)
	local part = Client.instance("MeshPart")
	part.MeshId = id
	part.Clone = function()
		return mesh(id)
	end
	return part
end

return function(options)
	options = options or {}
	local assets, models = table.clone(Assets), table.clone(WingModels)
	assets.wings = table.clone(Assets.wings)
	for _, wing in options.uploaded or {} do
		if not assets.wings[wing] then
			local ids, places = {}, {}
			for _, slot in models[wing].slots do
				for side, x in { R = 1, L = -1 } do
					ids[`{slot}_{side}`] = `rbxassetid://{wing}{slot}{side}`
					places[`{slot}_{side}`] = { centre = { x, 1, 1 }, size = { 2, 2, 2 } }
				end
			end
			assets.wings[wing] = ids
			models[wing] = table.clone(models[wing])
			models[wing].meshes = places
		end
	end
	local shared = { Assets = assets, WingModels = models }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local s = { asked = {}, Assets = assets, WingModels = models, meshes = options.meshes }
	s.looks = options.looks or Client.load("src/client/WingLooks.luau", { services = {} })
	s.motion = Client.load("src/client/WingMotion.luau", { services = {} })
	s.module, s.world = Client.load("src/client/WingRig.luau", {
		globals = { Content = { fromUri = function(uri)
			return uri
		end } },
		siblings = { WingLooks = s.looks, WingMotion = s.motion },
		services = {
			AssetService = { CreateMeshPartAsync = function(_, id, how)
				s.asked[id] = (s.asked[id] or 0) + 1
				assert(how.CollisionFidelity == roblox.Enum.CollisionFidelity.Box)
				if s.meshes == "later" then
					coroutine.yield(0.5)
				elseif s.meshes == "none" or (type(s.meshes) == "table" and not s.meshes[id]) then
					error("not allowed")
				end
				return mesh(id)
			end },
			ReplicatedStorage = { WaitForChild = function()
				return shared
			end },
		},
	})
	s.auras = Client.load("src/client/WingAuras.luau", { services = {}, siblings = { WingLooks = s.looks, WingRig = s.module } })
	-- an unparented pair, built as WingVisuals does
	function s.build(wingType, mutation, scale)
		local model = Client.instance("Model", "Wings")
		local root = Client.instance("Part", "WingRoot")
		root.CFrame, root.Parent, model.PrimaryPart = roblox.CFrame.new(), model, root
		return s.module.build(model, root, wingType, mutation, scale or 1), model
	end
	return s
end

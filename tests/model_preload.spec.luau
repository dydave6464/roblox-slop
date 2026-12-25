-- The copies the server puts where clients can see them, and the client loading them ahead.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")

local function new(class, name, parent)
	local inst = roblox.Instance.new(class)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function load(path, services, extra)
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
			IsLoaded = function()
				return true
			end,
		},
		Instance = roblox.Instance,
		require = function(module)
			return assert(module.Name == "Catalog" and Catalog, "unexpected module")
		end,
	}
	for k, v in extra or {} do
		env[k] = v
	end
	return luau.load(luau.compile(fs.readFile(path)), {
		debugName = path,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

local function model(name, assets)
	local m = new("Model", name, assets)
	local root = new("Part", "Root", m)
	local torso = new("MeshPart", "Torso", m)
	torso.TextureID = "rbxassetid://1"
	new("SurfaceAppearance", "Skin", torso)
	new("PointLight", "Glow", torso)
	local head = new("MeshPart", "Head", m)
	for part0, part1 in { [root] = torso, [torso] = head } do
		local motor = new("Motor6D", part1.Name, part0)
		motor.Part0, motor.Part1 = part0, part1
	end
	return m
end

local function publish(names)
	local storage, shared = new("Folder", "ServerStorage"), new("Folder", "ReplicatedStorage")
	new("ModuleScript", "Catalog", new("Folder", "Shared", shared))
	if names then
		local assets = new("Folder", "StoreAssets", storage)
		for _, name in names do
			model(name, assets)
		end
	end
	load("src/server/ModelPreload.luau", { ServerStorage = storage, ReplicatedStorage = shared }).start()
	return shared:FindFirstChild("ModelPreload"), storage
end

-- Runs the client module; waits: what each task.wait does.
local function client(folder, preload, onWait)
	local w = { calls = {}, waits = 0, waited = {} }
	load("src/client/ModelPreload.luau", {
		ReplicatedStorage = {
			WaitForChild = function(_, _, timeout)
				assert(timeout, "would wait for ever")
				return folder
			end,
		},
		ContentProvider = {
			PreloadAsync = function(_, list)
				table.insert(w.calls, list)
				if preload then
					preload()
				end
			end,
		},
	}, {
		task = {
			wait = function(seconds)
				w.waits += 1
				table.insert(w.waited, { seconds = seconds, loads = #w.calls })
				if onWait then
					onWait(w.waits)
				end
				return seconds
			end,
		},
	}).start()
	return w
end

return function(t)
	t.describe("model preload", function()
		t.it("puts the meshes of both guardians and the alien where clients see them", function()
			local folder, storage = publish({ "crystal_golem", "lava_titan", "alien_merchant", "other" })
			t.expect(#folder:GetChildren()).toBe(6)
			t.expect(folder:GetAttribute("Count")).toBe(6)
			local skins = 0
			for _, d in folder:GetDescendants() do
				t.expect(d:IsA("MeshPart") or d:IsA("SurfaceAppearance")).toBe(true)
				skins += if d:IsA("SurfaceAppearance") then 1 else 0
			end
			t.expect(skins).toBe(3)
			-- the originals keep their rig
			local golem = storage:FindFirstChild("StoreAssets"):FindFirstChild("crystal_golem")
			t.expect(golem:FindFirstChildWhichIsA("Motor6D", true) ~= nil).toBe(true)
		end)

		t.it("does without missing models", function()
			t.expect(#publish(nil):GetChildren()).toBe(0)
			t.expect(#publish({ "lava_titan" }):GetChildren()).toBe(2)
		end)

		t.it("loads all of them on the client in one go", function()
			local w = client(publish({ "crystal_golem", "alien_merchant" }))
			t.expect(#w.calls).toBe(1)
			t.expect(#w.calls[1]).toBe(4)
			-- after the interface's own pictures
			t.expect(w.waited).toEqual({ { seconds = 6, loads = 0 } })
		end)

		t.it("waits for copies still arriving, but not for ever", function()
			local folder = publish({ "crystal_golem" })
			folder:SetAttribute("Count", 3)
			local w = client(folder, nil, function(n)
				if n == 2 then
					new("MeshPart", "Late", folder)
				end
			end)
			t.expect(#w.calls[1]).toBe(3)
			folder:SetAttribute("Count", 99)
			t.expect(#client(folder).calls[1]).toBe(3)
		end)

		t.it("is harmless without copies or when loading fails", function()
			t.expect(#client(nil).calls).toBe(0)
			t.expect(#client(publish(nil)).calls).toBe(0)
			client(publish({ "crystal_golem" }), function()
				error("no network")
			end)
		end)
	end)
end

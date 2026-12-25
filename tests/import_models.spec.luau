-- The Luau that tools/import_models.py runs in Studio (with the cleaning it takes from
-- import_assets.py), run here on stand-in parts built from the merchant's source files.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local NAME = "alien_merchant"
local V3, CF = roblox.Vector3, roblox.CFrame

local tool = fs.readFile("tools/import_models.py")
local assetsTool = fs.readFile("tools/import_assets.py")

local function cut(source, pattern)
	return assert(string.match(source, pattern), "not found: " .. pattern)
end

local function between(source, start, stop)
	local a = assert(string.find(source, start, 1, true), start)
	local b = assert(string.find(source, stop, 1, true), stop)
	return string.sub(source, a, b - 1)
end

-- { [part] = { centre, size } } from the GLB, in Roblox axes, and the joints from the JSON
local function source(NAME)
	local json = serde.decode("json", fs.readFile(`assets/models/{NAME}/{NAME}.json`))
	local data = fs.readFile(`assets/models/{NAME}/{NAME}.glb`)
	local doc = serde.decode("json", string.sub(data, 21, 20 + string.unpack("<I4", data, 13)))
	local parts = {}
	for _, node in doc.nodes do
		local t = node.translation or { 0, 0, 0 }
		local lo, hi = V3.one * math.huge, -V3.one * math.huge
		for _, prim in doc.meshes[node.mesh + 1].primitives do
			local a = doc.accessors[prim.attributes.POSITION + 1]
			for _, corner in { a.min, a.max } do
				local v = V3.new(-(corner[1] + t[1]), corner[2] + t[2], -(corner[3] + t[3]))
				lo, hi = lo:Min(v), hi:Max(v)
			end
		end
		parts[node.name] = { centre = (lo + hi) / 2, size = hi - lo }
	end
	return json, parts
end

local function luaList(values)
	return "{" .. table.concat(values, ",") .. "}"
end

-- Imports a stand-in upload of a model, changed by `spoil`. Returns the report and ServerStorage.
local function import(spoil, NAME)
	NAME = NAME or "alien_merchant"
	local json, parts = source(NAME)
	local specs = {}
	for name, info in parts do
		local joint = json.joints[name]
		local parent = if type(joint.parent) == "string" then `"{joint.parent}"` else "nil"
		local glow = if name == "Eyes" then "{215,255,60}" else "nil"
		local clear = if name == "Rift" then 0.45 else 0
		table.insert(specs, `{name} = \{ parent = {parent}, joint = {luaList(joint.roblox)}, centre = \{{info.centre}}, size = \{{info.size}}, glow = {glow}, clear = {clear} }`)
	end
	local script = `local IDS = \{ {NAME} = 1 }\n`
		.. `local SPECS = \{ {NAME} = \{ id = 1, height = {json.height}, lights = \{}, parts = {luaList(specs)} } }\n`
		.. cut(tool, "\nHEADER = r'''\n(.-)\n'''")
		.. between(assetsTool, "-- Exact class names", "-- A new model holding")
		.. between(assetsTool, "local function assertClean", "-- Non-colliding meshes")
		.. cut(tool, "\nBODY = r'''\n(.-)\n'''")

	local storage = roblox.Instance.new("Folder")
	local game = {
		GetService = function(_, service)
			if service == "ServerStorage" then
				return storage
			end
			return {
				GetTags = function()
					return {}
				end,
			}
		end,
		GetObjects = function()
			local model = roblox.Instance.new("Model")
			for name, info in parts do
				local p = roblox.Instance.new("MeshPart")
				p.Name = name
				p.Size = info.size
				p.CFrame = CF.new(info.centre)
				p.TextureID = "rbxassetid://2"
				p.Parent = model
			end
			if spoil then
				spoil(model)
			end
			return { model }
		end,
	}
	local report = luau.load(luau.compile(script), {
		debugName = "import_models",
		environment = setmetatable({
			game = game,
			Instance = roblox.Instance,
			Vector3 = V3,
			CFrame = CF,
			Color3 = roblox.Color3,
			Enum = roblox.Enum,
		}, { __index = getfenv() }),
	})()
	return report, storage
end

local function stored(storage, name)
	local folder = storage:FindFirstChild("StoreAssets")
	return folder and folder:FindFirstChild(name or "alien_merchant")
end

-- the whole upload scaled, turned about the vertical and moved, as an insert may leave it
local function displaced(scale, yaw)
	return function(model)
		local move = CF.new(120, 7, -40) * CF.Angles(0, yaw, 0)
		for _, p in model:GetChildren() do
			local at = p.CFrame
			p.Size = p.Size * scale
			p.CFrame = move * (CF.new(at.Position * scale) * at.Rotation)
			p.Anchored = false
		end
	end
end

-- every part where the source has it
local function lineUp(t, storage, name)
	local _, parts = source(name)
	for part, info in parts do
		local p = stored(storage, name):FindFirstChild(part)
		t.expect((p.CFrame.Position - info.centre).Magnitude < 0.01).toBe(true)
	end
end

return function(t)
	local function refused(expected, spoil, name)
		local report, storage = import(spoil, name)
		t.expect(string.find(report, "INCOMPLETE", 1, true) ~= nil).toBe(true)
		t.expect(string.find(report, expected, 1, true) ~= nil).toBe(true)
		t.expect(stored(storage, name)).toBeNil()
	end

	local function accepted(spoil, name)
		local report, storage = import(spoil, name)
		t.expect(string.sub(report, -2)).toBe("OK")
		lineUp(t, storage, name or "alien_merchant")
		return stored(storage, name), report
	end

	t.describe("import_models", function()
		t.it("rigs a good upload", function()
			local model = accepted()
			t.expect(#model:GetChildren()).toBe(15) -- 14 parts and the Root
			t.expect(model.PrimaryPart.Name).toBe("Root")
		end)

		t.it("makes a part as see-through as its spec says, whatever it came with", function()
			local model = accepted(function(spoiled)
				for _, p in spoiled:GetChildren() do
					p.Transparency = 0.2
				end
			end, "rift_leviathan")
			for _, p in model:GetChildren() do
				local want = if p.Name == "Root" then 100 elseif p.Name == "Rift" then 45 else 0
				t.expect(`{p.Name} {math.round(p.Transparency * 100)}`).toBe(`{p.Name} {want}`)
			end
		end)

		t.it("puts right scale, any turn about the vertical and unanchored parts", function()
			for _, name in { "alien_merchant", "crystal_golem", "lava_titan" } do
				local model = accepted(displaced(28, math.rad(47)), name)
				t.expect(model:FindFirstChild("Head").Anchored).toBe(false)
				t.expect(model.PrimaryPart.Anchored).toBe(true)
			end
			accepted(displaced(1 / 3.57, math.rad(-163)))
		end)

		t.it("puts right a model lying on its side", function()
			accepted(function(model)
				for _, p in model:GetChildren() do
					p.CFrame = CF.Angles(math.pi / 2, 0, 0) * p.CFrame
				end
			end)
		end)

		t.it("refuses a mirrored model", function()
			for _, name in { "alien_merchant", "crystal_golem", "lava_titan" } do
				refused("mirrored", function(model)
					for _, p in model:GetChildren() do
						p.CFrame = CF.new(p.CFrame.Position * V3.new(-1, 1, 1))
					end
				end, name)
			end
		end)

		t.it("finds parts by nested and suffixed names", function()
			accepted(function(model)
				local node = roblox.Instance.new("Model")
				node.Name = "Head_Node"
				node.Parent = model
				local head = model:FindFirstChild("Head")
				head.Name, head.Parent = "alien_merchant_mesh", node
				model:FindFirstChild("Eyes").Name = "Eyes_mesh"
				model:FindFirstChild("Torso").Name = "Meshes/Torso.001"
			end)
		end)

		t.it("takes textures from a TextureID, and gives a part that lost its own another's", function()
			local model, report = accepted(function(model)
				model:FindFirstChild("Torso").TextureID = ""
				roblox.Instance.new("SurfaceAppearance").Parent = model:FindFirstChild("Torso")
				model:FindFirstChild("LeftArm").TextureID = ""
			end)
			t.expect(model:FindFirstChild("Torso").TextureID).toBe("rbxassetid://2")
			t.expect(model:FindFirstChild("LeftArm").TextureID).toBe("rbxassetid://2")
			t.expect(string.find(report, "came without a texture", 1, true) ~= nil).toBe(true)
			refused("came without its texture", function(spoiled)
				for _, p in spoiled:GetChildren() do
					p.TextureID = ""
				end
			end)
		end)

		t.it("leaves no link to the package", function()
			local model, report = accepted(function(spoiled)
				roblox.Instance.new("PackageLink").Parent = spoiled
			end)
			t.expect(string.find(report, "removed 1 PackageLink", 1, true) ~= nil).toBe(true)
			t.expect(model:FindFirstChildWhichIsA("PackageLink", true)).toBeNil()
		end)

		t.it("refuses wrong part names and counts", function()
			refused("missing part Head", function(model)
				model:FindFirstChild("Head"):Destroy()
			end)
			refused("unexpected part Horn", function(model)
				local p = roblox.Instance.new("MeshPart")
				p.Name = "Horn"
				p.Parent = model
			end)
			refused("two parts named Head", function(model)
				model:FindFirstChild("Head"):Clone().Parent = model
			end)
		end)

		t.it("refuses a model of the wrong proportions", function()
			refused("line up", function(model)
				for _, p in model:GetChildren() do
					local by = V3.new(1, 1.2, 1)
					p.CFrame = CF.new(p.CFrame.Position * by)
					p.Size = p.Size * by
				end
			end)
		end)

		t.it("lets no class outside the whitelist in", function()
			local report, storage = import(function(model)
				roblox.Instance.new("Script").Parent = model:FindFirstChild("Head")
				roblox.Instance.new("RemoteEvent").Parent = model
				roblox.Instance.new("ProximityPrompt").Parent = model:FindFirstChild("Torso")
			end)
			t.expect(string.find(report, "removed 1 ProximityPrompt, 1 RemoteEvent, 1 Script", 1, true) ~= nil).toBe(true)
			for _, d in stored(storage):GetDescendants() do
				t.expect(d:IsA("BasePart") or d:IsA("Motor6D")).toBe(true)
			end
		end)
	end)
end

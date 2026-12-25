-- Store models: the import tool covers Assets.models, and the held pickaxe falls back to the
-- built one when nothing was imported (the block of src/server/Mining.luau, run as it is).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local WorldLight = require("../src/shared/WorldLight")

local tool = fs.readFile("tools/import_assets.py")
local mining = fs.readFile("src/server/Mining.luau")
local world = fs.readFile("src/server/World.luau")

-- A top level function of `source`, run as it is, with `env` for the names it uses.
local function extract(source, name, env)
	local block = string.match(source, "\nlocal function " .. name .. "%(.-\nend\n")
	assert(block, "no function " .. name)
	return luau.load(luau.compile(block .. "return " .. name), {
		debugName = name,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

local function types(env)
	for _, key in { "Instance", "Vector3", "CFrame", "Color3", "Enum" } do
		env[key] = roblox[key]
	end
	env.C, env.M, env.PI = roblox.Color3.fromRGB, roblox.Enum.Material, math.pi
	return env
end

local function named(class, name, parent)
	local i = roblox.Instance.new(class)
	i.Name = name
	i.Parent = parent
	return i
end

-- World's dressGate over a stand-in store gate with one textured disc.
local function dressed(soon, stored)
	local asked, strips = {}, {}
	local art = roblox.Instance.new("Model")
	local disc = named("Part", "Disc", art)
	local texture = named("Texture", "Texture", disc)
	local env = types({
		place = function(_parent, _cf, name)
			table.insert(asked, name)
			return if table.find(stored, name) then art else nil
		end,
		eachOf = function() end,
		upCyl = function(_parent, _cf, _h, _d, color)
			table.insert(strips, color)
		end,
		arc = function() end,
	})
	local found = extract(fs.readFile("src/server/PortalBuilder.luau"), "dressGate", env)(nil, roblox.CFrame.new(), { soon = soon }, roblox.Color3.fromRGB(150, 110, 255))
	return { found = found, asked = asked, strips = strips, disc = disc, texture = texture }
end

-- storage: what ReplicatedStorage holds (a real Folder)
local function buildPickaxe(storage)
	local block = string.match(mining, "%-%- Pickaxe model %-+\n(.-)local function attachPickaxe")
	assert(block, "Mining.luau has no pickaxe block")
	local env = {
		ReplicatedStorage = storage,
		WorldLight = WorldLight,
		Catalog = Catalog,
		PickaxeLooks = PickaxeLooks,
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
	}
	return luau.load(luau.compile(block .. "\nreturn buildPickaxe"), {
		debugName = "pickaxe",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

local function emptyStorage()
	return roblox.Instance.new("Folder")
end

-- The Luau inside the import tool, run against plain Folders, with a game whose every model
-- fails to load.
local function failedImport()
	local script = string.match(tool, "\nLUA = r'''\n(.-)\n'''")
	assert(script, "import_assets.py has no LUA block")
	local ids = {}
	for name, id in Assets.models do
		table.insert(ids, `{name} = {id},`)
	end
	script = string.gsub(script, "__IDS__", table.concat(ids, " "))

	local server, replicated = roblox.Instance.new("Folder"), roblox.Instance.new("Folder")
	local function folder(name, parent)
		local f = roblox.Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end
	local world = folder("StoreAssets", server)
	folder("gate", world)
	folder("props", world)
	folder("alien_merchant", world) -- our own model, not made by the tool
	local picks = folder("Pickaxes", folder("StoreAssets", replicated))
	folder("iron", picks)
	folder("rusty", picks)
	-- content the tool did not make
	folder("our_icons", picks.Parent)
	folder("our_pickaxe", picks)
	local ours = world:FindFirstChild("alien_merchant")

	local env = {
		game = {
			GetService = function(_self, name)
				return if name == "ServerStorage"
					then server
					elseif name == "ReplicatedStorage" then replicated
					else {}
			end,
			GetObjects = function()
				error("no network")
			end,
		},
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
	}
	local report = luau.load(luau.compile(script), {
		debugName = "import",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	return report, server, replicated, ours
end

return function(t)
	t.describe("Store models", function()
		t.it("keeps the earlier copies, and our own models, when an import fails", function()
			local report, server, replicated, ours = failedImport()
			local world = server:FindFirstChild("StoreAssets")
			for _, name in { "gate", "props", "alien_merchant" } do
				t.expect(world:FindFirstChild(name) ~= nil).toBe(true)
			end
			t.expect(#world:GetChildren()).toBe(3)
			t.expect(world:FindFirstChild("alien_merchant") == ours).toBe(true) -- not even copied
			t.expect(replicated:FindFirstChild("StoreAssets"):FindFirstChild("our_icons") ~= nil).toBe(true)
			local picks = replicated:FindFirstChild("StoreAssets"):FindFirstChild("Pickaxes")
			t.expect(picks:FindFirstChild("iron") ~= nil).toBe(true)
			t.expect(picks:FindFirstChild("rusty") ~= nil).toBe(true)
			t.expect(picks:FindFirstChild("our_pickaxe") ~= nil).toBe(true)
			t.expect(#picks:GetChildren()).toBe(3)
			t.expect(string.find(report, "INCOMPLETE", 1, true) ~= nil).toBe(true)
		end)

		t.it("replaces only what it has made anew", function()
			local script = string.match(tool, "\nLUA = r'''\n(.-)\n'''")
			local takeOver = extract(script, "takeOver", {})
			local target, fresh = named("Folder", "StoreAssets"), named("Folder", "staging")
			local old = named("Folder", "gate", target)
			local ours = named("Folder", "alien_merchant", target)
			local new = named("Folder", "gate", fresh)
			takeOver(fresh, target)
			t.expect(target:FindFirstChild("gate") == new).toBe(true)
			t.expect(old.Parent).toBeNil()
			t.expect(ours.Parent == target).toBe(true)
			t.expect(#target:GetChildren()).toBe(2)
		end)

		t.it("textures only the faces of a gate block that are seen", function()
			local script = string.match(tool, "\nLUA = r'''\n(.-)\n'''")
			local ringTextures = extract(script, "ringTextures", types({}))
			local border, block = named("Part", "PortalBorder"), named("Part", "Border")
			for _, face in roblox.Enum.NormalId:GetEnumItems() do
				named("Texture", face.Name, border).Face = face
			end
			ringTextures(border, block)
			local faces = {}
			for _, texture in block:GetChildren() do
				table.insert(faces, texture.Face.Name)
			end
			table.sort(faces)
			-- the block's X is the ring's axis and its +Y points outwards
			t.expect(faces).toEqual({ "Left", "Right", "Top" })
		end)

		t.it("has an import step for every model in Assets, and no other", function()
			local steps = {}
			for name in string.gmatch(tool, "\nfunction BUILD%.([%w_]+)%(") do
				steps[name] = true
			end
			for name in Assets.models do
				t.expect(steps[name]).toBe(true)
				steps[name] = nil
			end
			t.expect(next(steps)).toBeNil()
		end)

		t.it("makes a held tool for every pickaxe", function()
			for id in Catalog.pickaxes do
				t.expect(string.find(tool, `tool("{PickaxeLooks.model(id)}"`, 1, true) ~= nil).toBe(true)
			end
		end)

		t.it("turns the booth props only a little outward", function()
			local placed = {}
			local env = types({
				BOOTH_PROPS = { wing = { { "props", "cell", -1 }, { "props", "terminal", 1 } } },
				CORNER_ANGLE = 0.8,
				CORNER_RADIUS = 9,
				PROP_YAW = tonumber(string.match(world, "local PROP_YAW = math%.rad%((%d+)%)")) * math.pi / 180,
				place = function(_parent, cf)
					table.insert(placed, cf)
				end,
			})
			extract(world, "dressBooth", env)("wing", nil, roblox.CFrame.new())
			t.expect(#placed).toBe(2)
			for _, cf in placed do
				local yaw = math.deg(math.acos(cf.LookVector:Dot(roblox.Vector3.new(0, 0, -1))))
				t.expect(yaw > 14.9 and yaw < 20.1).toBe(true)
				t.expect(cf.LookVector.X * cf.Position.X > 0).toBe(true) -- outward, not across the counter
			end
		end)

		t.it("lets players see through a live gate, pictures and all", function()
			local gate = dressed(false, { "gate" })
			t.expect(gate.found).toBe(true)
			t.expect(gate.texture.Transparency >= 0.6).toBe(true)
			t.expect(gate.disc.Transparency >= 0.35).toBe(true)
		end)

		t.it("gives a coming soon gate the lighter copy and a dim glow", function()
			local gate = dressed(true, { "gate", "gate_soon" })
			t.expect(gate.asked).toEqual({ "gate_soon" })
			t.expect(gate.disc.Material).toBe(roblox.Enum.Material.Neon)
			for _, color in gate.strips do
				t.expect(color.B > 0.75).toBe(true)
			end
			-- an earlier import has no lighter copy
			t.expect(dressed(true, { "gate" }).found).toBe(true)
		end)

		t.it("lets the alien merchant's body stop the camera, and players only its collider", function()
			local alien = roblox.Instance.new("Model")
			for _, name in { "Root", "Torso", "Head", "Arm_L" } do
				named("Part", name, alien)
			end
			local colliders = 0
			local feet = roblox.CFrame.new()
			local env = types({
				place = function()
					return {
						GetBoundingBox = function()
							return roblox.CFrame.new(), roblox.Vector3.new(4, 7, 3)
						end,
						GetPivot = function()
							return roblox.CFrame.new()
						end,
						PivotTo = function() end,
						GetDescendants = function()
							return alien:GetDescendants()
						end,
					}
				end,
				eachOf = function(inst, _class, fn)
					for _, d in inst:GetDescendants() do
						fn(d)
					end
				end,
				upCyl = function()
					colliders += 1
				end,
			})
			env.MERCHANT_BLOCKERS = { Torso = true, Head = true }
			t.expect(extract(fs.readFile("src/server/PlanetBuilder.luau"), "standMerchant", env)(nil, feet)).toBe(true)
			for _, part in alien:GetChildren() do
				local blocks = part.Name == "Torso" or part.Name == "Head"
				t.expect(part.CanCollide).toBe(blocks)
				t.expect(part.CanQuery).toBe(blocks)
			end
			t.expect(colliders).toBe(1)
		end)

		t.it("builds the plain pickaxe when nothing was imported", function()
			local model, handle = buildPickaxe(emptyStorage())("iron")
			t.expect(model.Name).toBe("Pickaxe")
			t.expect(handle.Name).toBe("Handle")
			t.expect(model:FindFirstChild("HeadBar") ~= nil).toBe(true)
		end)

		t.it("gives a pickaxe without a model of its own the other one's, with its bright parts and its light in its own colour", function()
			local storage, root, folder = emptyStorage(), roblox.Instance.new("Folder"), roblox.Instance.new("Folder")
			root.Name, folder.Name = "StoreAssets", "Pickaxes"
			root.Parent, folder.Parent = storage, root
			local stored = roblox.Instance.new("Model")
			stored.Name, stored.Parent = "star_forge", folder
			local gold, wood = roblox.Color3.fromRGB(255, 215, 100), roblox.Color3.fromRGB(60, 45, 40)
			for name, color in { Handle = wood, Head = gold, Haft = wood } do
				local part = roblox.Instance.new("Part")
				part.Name, part.Color, part.Parent = name, color, stored
			end
			named("PointLight", "Glow", stored:FindFirstChild("Head")).Color = gold

			local own = Catalog.pickaxes.lava_forge.rim -- a head of one piece, which has no inlay
			local function isOwn(color): boolean
				return math.abs(color.R * 255 - own[1]) + math.abs(color.G * 255 - own[2]) + math.abs(color.B * 255 - own[3]) < 1
			end
			local build = buildPickaxe(storage)
			local model = build("lava_forge")
			local head = model:FindFirstChild("Head")
			t.expect(isOwn(head.Color)).toBe(true)
			local light, glow = PickaxeLooks.lights("lava_forge"), head:FindFirstChild("Glow").Color
			t.expect(math.abs(glow.R * 255 - light[1]) + math.abs(glow.G * 255 - light[2]) + math.abs(glow.B * 255 - light[3]) < 2).toBe(true)
			t.expect(head.Material == roblox.Enum.Material.Neon).toBe(true)
			t.expect(isOwn(model:FindFirstChild("Haft").Color)).toBe(false)
			t.expect(isOwn(stored:FindFirstChild("Head").Color)).toBe(false) -- the stored one stays as it is
			t.expect(isOwn((build("star_forge")):FindFirstChild("Head").Color)).toBe(false)
			-- and the plain one when nothing was imported
			local plain = (buildPickaxe(emptyStorage())("lava_forge")):FindFirstChild("HeadBar").Color
			t.expect(math.abs(plain.R * 255 - light[1]) + math.abs(plain.G * 255 - light[2]) + math.abs(plain.B * 255 - light[3]) < 2).toBe(true)
		end)

		t.it("clones the imported pickaxe when it is there", function()
			local storage = emptyStorage()
			local root = roblox.Instance.new("Folder")
			root.Name = "StoreAssets"
			root.Parent = storage
			local folder = roblox.Instance.new("Folder")
			folder.Name = "Pickaxes"
			folder.Parent = root
			local stored = roblox.Instance.new("Model")
			stored.Name = "iron"
			stored.Parent = folder
			local handle = roblox.Instance.new("Part")
			handle.Name = "Handle"
			handle.Parent = stored
			named("PointLight", "Glow", handle).Brightness = 1.5 -- as the tool made it before

			local build = buildPickaxe(storage)
			local model, grip = build("iron")
			t.expect(model.Name).toBe("Pickaxe")
			t.expect(grip.Name).toBe("Handle")
			t.expect(model == stored).toBe(false) -- a copy: the stored one stays
			t.expect(stored.Name).toBe("iron")
			t.expect(grip:FindFirstChild("Glow").Brightness).toBeCloseTo(WorldLight.MAX, 1e-6)
			-- a tier that was not imported still gets the plain one
			t.expect((build("rusty")):FindFirstChild("HeadBar") ~= nil).toBe(true)
		end)
	end)
end

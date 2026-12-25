-- One streamed model per region: World's region list and World.start with stand-in builders, and the
-- HUD's nearest planet, which must not need a loaded landing pad.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")

local world = fs.readFile("src/server/World.luau")
local planets = fs.readFile("src/server/PlanetBuilder.luau") .. fs.readFile("src/server/NodeBuilder.luau") .. fs.readFile("src/server/WorldParts.luau")
local hud = fs.readFile("src/client/Hud.luau")

local function run(chunk, name, env)
	return luau.load(luau.compile(chunk), {
		debugName = name,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

-- options: fail = { [region id] = true }, noPlaces = true (no PlaceBuilder yet), brokenPlaces = true
local function start(options)
	options = options or {}
	local w = { warnings = {}, hidden = {}, tags = {} }
	local block = string.match(world, "\n(%-%-%-+ regions\n.-)\nreturn World")
	assert(block, "World.luau has no regions block")
	w.workspace = roblox.Instance.new("Folder")
	local function named(class, name, parent)
		local i = roblox.Instance.new(class)
		i.Name = name
		i.Parent = parent
		return i
	end
	named("Folder", "World", w.workspace) -- one from an earlier start
	local module = {}
	local env = {
		Workspace = w.workspace,
		Layout = Layout,
		Instance = roblox.Instance,
		Enum = roblox.Enum,
		CollectionService = {
			HasTag = function(_, inst, tag)
				return tag == "PlanetGate" and string.match(inst.Name, "Gate$") ~= nil
			end,
		},
		setupLighting = function() end,
		Parts = { breathe = function() end },
		buildStation = function(region)
			for _, id in { "crystal", "volcanic" } do
				named("Model", id .. "Gate", region):SetAttribute("PlanetId", id)
			end
		end,
		buildPlots = function(region)
			named("Folder", "Plots", region)
		end,
		PlanetBuilder = {
			build = function(region, id)
				named("Part", "Ground", region)
				if options.fail and options.fail[id] then
					error("no ground")
				end
			end,
		},
		script = {
			Parent = {
				FindFirstChild = function(_, name)
					return if (name == "PlaceBuilder" or name == "ArenaBuilder") and not options.noPlaces then module else nil
				end,
			},
		},
		require = function(what)
			assert(what == module)
			if options.brokenPlaces then
				error("syntax error")
			end
			return {
				build = function(id, region)
					if type(id) ~= "string" then -- the arena's builder knows which place it builds
						id, region = "star_arena", id
					end
					w.hidden[id] = region
					named("Part", "Rock", region)
					if options.fail and options.fail[id] then
						error("no rock")
					end
				end,
			}
		end,
		warn = function(text)
			table.insert(w.warnings, text)
		end,
	}
	local built = run("local World = {}\n" .. block .. "\nreturn { World = World, regionList = regionList }", "regions", env)
	w.regions = built.regionList(Layout)
	built.World.start()
	w.root = w.workspace:FindFirstChild("World")
	return w
end

-- The model one of World's own builders makes, with stand-ins for its parts.
local function builtBy(name)
	local atomic = string.match(planets, "\n(local function atomic%(.-\nend\n)") or ""
	local builder = string.match(planets, "\n(local function " .. name .. "%(.-\nend\n)")
	assert(builder, "no function " .. name)
	local function part()
		return roblox.Instance.new("Part")
	end
	local color = roblox.Color3.new()
	local env = {
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Catalog = require("../src/shared/Catalog"),
		C = roblox.Color3.fromRGB,
		M = roblox.Enum.Material,
		CYL = roblox.Enum.PartType.Cylinder,
		PI = math.pi,
		TAU = math.pi * 2,
		V = function(p)
			return roblox.Vector3.new(p.x, p.y, p.z)
		end,
		standMerchant = function()
			return true
		end,
	}
	for _, maker in { "part", "upCyl", "ball", "anchor", "standing" } do
		env[maker] = part
	end
	for _, nothing in { "ring", "arc", "light", "sparkles", "prompt", "sign", "place", "eachOf", "tag" } do
		env[nothing] = function() end
	end
	local build = run(atomic .. builder .. "return " .. name, name, env)
	local parent = roblox.Instance.new("Folder")
	local P = Layout.planets.crystal
	local theme = { accent = color, accent2 = color, signCol = color }
	if name == "makeChest" then
		build(parent, "crystal", "cave", P.spots.cave.chest, theme, P.center)
	else
		build(parent, "crystal", P, theme)
	end
	-- the Atomic mode has to be there before the model joins the world
	return parent:GetChildren()[1]
end

local function names(root)
	local list = {}
	for _, child in root:GetChildren() do
		table.insert(list, child.Name)
	end
	return list
end

local OPEN = { "station", "crystal", "volcanic", "frozen", "toxic", "celestial", "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence", "star_arena" }

return function(t)
	t.describe("World regions", function()
		t.it("lists the station and every open place, not the reserved ones", function()
			local list = {}
			for _, region in start().regions do
				table.insert(list, region.id)
				t.expect(region.kind).toBe(if region.id == "station" then "station" else Layout.places[region.id].kind)
			end
			t.expect(list).toEqual(OPEN)
		end)

		t.it("builds a folder with one model per region, none of them persistent", function()
			local w = start()
			t.expect(#w.workspace:GetChildren()).toBe(1) -- the earlier world is gone
			t.expect(w.root.ClassName).toBe("Folder")
			t.expect(names(w.root)).toEqual(OPEN)
			for _, region in w.root:GetChildren() do
				t.expect(region.ClassName).toBe("Model")
				t.expect(region.ModelStreamingMode == roblox.Enum.ModelStreamingMode.Persistent).toBe(false)
			end
			t.expect(w.root.station:FindFirstChild("Plots") ~= nil).toBe(true)
			t.expect(w.hidden.hollow_moon == w.root.hollow_moon).toBe(true)
			t.expect(#w.warnings).toBe(0)
		end)

		t.it("does without the hidden places while their builder does not exist", function()
			local w = start({ noPlaces = true })
			t.expect(names(w.root)).toEqual({ "station", "crystal", "volcanic", "frozen", "toxic", "celestial" })
			t.expect(#w.warnings).toBe(0)
		end)

		t.it("takes away a region that fails, and a failed planet's gate, and keeps the rest", function()
			local w = start({ fail = { crystal = true, whisper_nebula = true } })
			t.expect(w.root:FindFirstChild("crystal")).toBeNil()
			t.expect(w.root:FindFirstChild("whisper_nebula")).toBeNil()
			t.expect(w.root.station:FindFirstChild("crystalGate")).toBeNil()
			t.expect(w.root.station:FindFirstChild("volcanicGate") ~= nil).toBe(true)
			t.expect(#w.root:GetChildren()).toBe(9)
			t.expect(#w.warnings).toBe(2)
		end)

		t.it("keeps the planets when the place builder cannot be loaded", function()
			local w = start({ brokenPlaces = true })
			t.expect(names(w.root)).toEqual({ "station", "crystal", "volcanic", "frozen", "toxic", "celestial" })
			t.expect(#w.warnings).toBe(5)
		end)

		t.it("sends chests, merchants and devices as a whole", function()
			for name, tag in { makeChest = "Chest", buildMerchant = "Merchant", buildDevice = "SummonDevice" } do
				local model = builtBy(name)
				t.expect(model.ModelStreamingMode).toBe(roblox.Enum.ModelStreamingMode.Atomic)
				t.expect(model.Name).toBe(tag)
			end
		end)

		t.it("tags eight rim rocks all round a planet for SkyView", function()
			local source = string.match(planets, "\n(local function buildLandmass%(.-\nend\n)")
			local P, rocks, parts = Layout.planets.crystal, {}, 0
			local function part(_parent, cf)
				parts += 1
				return { at = cf.Position }
			end
			local color = roblox.Color3.new()
			local function restNow() end
			run(source .. "return buildLandmass", "buildLandmass", {
				C = roblox.Color3.fromRGB,
				M = roblox.Enum.Material,
				PI = math.pi,
				TAU = math.pi * 2,
				V = function(p)
					return roblox.Vector3.new(p.x, p.y, p.z)
				end,
				Vector3 = roblox.Vector3,
				CFrame = roblox.CFrame,
				Layout = Layout,
				Parts = { restNow = restNow },
				Ground = {
					rimBalls = function()
						return 26
					end,
					body = function(_, pause)
						t.expect(pause).toBe(restNow)
						local balls = {}
						for i = 1, 26 do
							balls[i] = { P.center.x + (P.landRadius - 112) * math.cos(i), P.groundY - 70, P.center.z + (P.landRadius - 112) * math.sin(i), 40 }
						end
						return balls, {}
					end,
				},
				ball = part,
				anchor = part,
				sign = function() end,
				tag = function(inst, name, attributes)
					t.expect(name).toBe("PlanetRim")
					t.expect(attributes.PlanetId).toBe("crystal")
					table.insert(rocks, inst)
				end,
			})(nil, "crystal", P, { name = "x", patch = { color }, under = color }, {
				NextNumber = function(_, a, b)
					return if a then (a + b) / 2 else 0.5
				end,
			})
			t.expect(#rocks).toBe(tonumber(string.match(fs.readFile("src/client/SkyView.luau"), "RIM_MARKERS = (%d+)")))
			t.expect(#rocks).toBe(8)
			local sum = roblox.Vector3.new()
			for _, rock in rocks do
				local out = rock.at - roblox.Vector3.new(P.center.x, rock.at.Y, P.center.z)
				t.expect(out.Magnitude > P.landRadius * 0.84 and out.Magnitude < P.landRadius).toBe(true) -- on the edge
				t.expect(Layout.onLand("crystal", rock.at.X, rock.at.Z)).toBe(true)
				sum += out
			end
			t.expect(sum.Magnitude < P.landRadius * 0.12).toBe(true) -- spread evenly
		end)

		t.it("sends a guardian as a whole, the hand-built one too", function()
			local boss = fs.readFile("src/server/Boss.luau")
			local model = roblox.Instance.new("Model")
			local p = { planetId = "crystal", bossId = "crystal_golem" }
			local sent, lights = false, nil
			local V3 = roblox.Vector3
			run(string.match(boss, "\n(local function takeArena%(.-\nend\n\nlocal function spawnBoss%(.-\nend\n)") .. "return spawnBoss", "spawnBoss", {
				findArena = function()
					return {}
				end,
				arenaInfo = function()
					return V3.new(), 70, 500
				end,
				GuardianModels = { of = function()
					return setmetatable({ PivotTo = function() end, SetAttribute = function() end }, {
						__newindex = function(_, key, value)
							if key == "Parent" then
								sent = true
							else
								(model :: any)[key] = value
							end
						end,
					}), { height = 20, hitRadius = 10, rigged = false }
				end },
				maxHealthFor = function()
					return 1
				end,
				DeviceShares = { clear = function() end },
				setState = function() end,
				Players = { GetPlayers = function()
					return {}
				end },
				markLights = function(marked)
					t.expect(sent).toBe(false) -- before anybody can load it
					lights = marked
				end,
				FIRST_ATTACK_DELAY = 3,
				Vector3 = V3,
				CFrame = roblox.CFrame,
				Enum = roblox.Enum,
				workspace = {},
			})(p)
			t.expect(p.model ~= nil).toBe(true)
			t.expect(lights).toBe(p.model)
			t.expect(sent).toBe(true)
			t.expect(model.ModelStreamingMode).toBe(roblox.Enum.ModelStreamingMode.Atomic)
		end)
	end)

	t.describe("Hud planet here", function()
		local function here(position)
			local block = string.match(hud, "\n(local function planetHere%(.-\nend\n)")
			local find = run(block .. "return planetHere", "planetHere", {
				Layout = Layout,
				MARGIN = tonumber(string.match(hud, "\nlocal MARGIN = (%d+)")),
				Vector3 = roblox.Vector3,
				Players = {
					LocalPlayer = {
						Character = position and {
							FindFirstChild = function()
								return { Position = position }
							end,
						},
					},
				},
			})
			return find()
		end
		local function near(p, dx)
			return roblox.Vector3.new(p.x + dx, p.y + 5, p.z)
		end

		t.it("answers from the layout, with nothing loaded", function()
			for _, id in { "crystal", "volcanic" } do
				local center, radius = Layout.places[id].center, Layout.planets[id].landRadius
				t.expect(here(near(Layout.planets[id].pad.pos, 100))).toBe(id)
				t.expect(here(near(center, radius - 20))).toBe(id) -- the whole wide land, far from the pad too
				t.expect(here(near(center, 20 - radius))).toBe(id)
				t.expect(here(near(center, -radius - 100))).toBeNil()
			end
			t.expect(here(near(Layout.station.pad.pos, 0))).toBeNil()
			t.expect(here(nil)).toBeNil()
		end)
	end)
end

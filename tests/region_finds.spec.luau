-- Coming into a region for the first time: the server's Regions with the real Data, and the compass there.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local RegionRules = require("../src/shared/RegionRules")

local V = roblox.Vector3
local REGIONS = Layout.planets.crystal.regions

local function over(pos, up: number)
	return V.new(pos.x, pos.y + up, pos.z)
end

local function setup()
	local s = { sent = {}, at = {}, progress = {} }
	local w = Fakes.new()
	s.w = w
	w.Data.start()
	local shared: any = { Format = Format, Layout = Layout, RegionRules = RegionRules }
	local Regions = w.load("src/server/Regions.luau", {
		Siblings = {
			Flight = { position = function(player)
				return s.at[player]
			end },
			Progress = { record = function(player, kind, n, info)
				table.insert(s.progress, { player = player, kind = kind, n = n, info = info })
			end },
		},
		ReplicatedStorage = { Shared = shared },
		Remotes = { event = function(name)
			return { FireClient = function(_, player, ...)
				table.insert(s.sent, { name = name, player = player, ... })
			end }
		end },
	}, {})
	Regions.start()
	return s
end

local function named(s, name)
	local list = {}
	for _, one in s.sent do
		if one.name == name then
			table.insert(list, one)
		end
	end
	return list
end

return function(t)
	t.describe("Finding a region", function()
		t.it("pays, tells and saves it once, however long one stays", function()
			local s = setup()
			local p = s.w.join(1)
			s.w.advance(3)
			local profile = s.w.Data.get(p)
			local coins = profile.coins
			s.at[p] = over(REGIONS[1].landmark.pos, 3)
			s.w.advance(5)
			t.expect(#s.w.errors).toBe(0)
			t.expect(profile.regions).toEqual({ [REGIONS[1].key] = true })
			t.expect(profile.coins > coins).toBe(true)
			local titles = named(s, "Discovered")
			t.expect(#titles).toBe(1)
			t.expect(titles[1][1]).toEqual({ id = REGIONS[1].key, name = "Geode Canyon", kind = "region" })
			t.expect(#named(s, "Notify")).toBe(1)
			t.expect(#s.progress).toBe(1)
			t.expect(s.progress[1].info.found).toBe(1)
		end)
		t.it("gives the fragment with the fourth", function()
			local s = setup()
			local p = s.w.join(1)
			s.w.advance(3)
			for _, region in REGIONS do
				s.at[p] = over(region.landmark.pos, 3)
				s.w.advance(1)
			end
			t.expect(s.w.Data.get(p).fragments.crystal).toBe(1)
			local told = named(s, "Notify")
			t.expect(#told).toBe(4)
			t.expect(string.find(told[4][1], "All 4 regions of the Crystal Planet", 1, true) ~= nil).toBe(true)
			t.expect(string.find(told[3][1], "All", 1, true)).toBeNil()
		end)
		t.it("asks the server where they are: no place, no pay, and each player for themselves", function()
			local s = setup()
			local a, b = s.w.join(1), s.w.join(2)
			s.w.advance(3)
			s.at[a] = over(REGIONS[2].landmark.pos, 3)
			s.at[b] = over(REGIONS[2].landmark.pos, 300) -- high above it
			s.w.advance(2)
			t.expect(RegionRules.isFound(s.w.Data.get(a), REGIONS[2])).toBe(true)
			t.expect(s.w.Data.get(b).regions).toEqual({})
			s.w.leave(a)
			s.w.advance(2)
			t.expect(#s.w.errors).toBe(0)
		end)
	end)

	t.describe("The compass in a region", function()
		t.it("hands the tracker one goal, and nothing outside", function()
			local profile, position, helps, root = Profile.new(), nil, {}, nil
			root = {}
			local tasks = {}
			local compass = luau.load(luau.compile(fs.readFile("src/client/RegionCompass.luau")), {
				debugName = "RegionCompass",
				environment = setmetatable({
					game = { GetService = function(_, name)
						if name == "Players" then
							return { LocalPlayer = { Character = { FindFirstChild = function()
								root.Position = position
								return root
							end } } }
						end
						return { WaitForChild = function()
							return { WaitForChild = function()
								return RegionRules
							end }
						end }
					end },
					script = { Parent = {
						State = { get = function()
							return profile
						end },
						Tracker = { help = function(goal)
							table.insert(helps, goal or "nothing")
						end },
					} },
					require = function(m)
						return m
					end,
					task = { spawn = function(f)
						tasks[1] = coroutine.create(f)
					end, wait = coroutine.yield },
					warn = error,
				}, { __index = getfenv() }),
			})()
			compass.start()
			local function look(at)
				position = at
				assert(coroutine.resume(tasks[1]))
			end
			local pad = REGIONS[1].pads[1].pos
			look(V.new(0, 503, 0))
			t.expect(#helps).toBe(0)
			look(over(pad, 3))
			look(over(pad, 5))
			t.expect(#helps).toBe(1)
			t.expect(helps[1].name).toBe("Landing pad")
			look(V.new(0, 503, 0))
			t.expect(helps[2]).toBe("nothing")
		end)
	end)

	t.describe("The chest of a region that was opened", function()
		t.it("goes dark and says so, here and when it comes into sight; no other chest does", function()
			local profile, changed, added = Profile.new(), nil, nil
			local function chest(spotId)
				local model = roblox.Instance.new("Model")
				model:SetAttribute("SpotId", spotId)
				local body, glow = roblox.Instance.new("Part"), roblox.Instance.new("Part")
				body.Parent, glow.Parent, glow.Name = model, model, "Glow"
				glow.Material = roblox.Enum.Material.Neon
				local prompt, light = roblox.Instance.new("ProximityPrompt"), roblox.Instance.new("PointLight")
				prompt.ActionText, prompt.ObjectText, prompt.Parent, light.Parent = "Open", "Chest", body, body
				return { model = model, isDark = function()
					local dark = glow.Material == roblox.Enum.Material.Metal
					t.expect(light.Enabled).toBe(not dark)
					t.expect(prompt.ActionText).toBe(if dark then "Empty" else "Open")
					t.expect(prompt.ObjectText).toBe(if dark then "Already opened" else "Chest")
					return dark
				end }
			end
			local first, second, cave = chest(REGIONS[1].key), chest(REGIONS[2].key), chest("crystal_cave")
			luau.load(luau.compile(fs.readFile("src/client/RegionChests.luau")), {
				debugName = "RegionChests",
				environment = setmetatable({
					game = { GetService = function(_, name)
						return if name == "CollectionService" then {
							GetTagged = function()
								return { first.model, second.model, cave.model }
							end,
							GetInstanceAddedSignal = function()
								return { Connect = function(_, f)
									added = f
								end }
							end,
						} else { WaitForChild = function()
							return { WaitForChild = function()
								return Layout
							end }
						end }
					end },
					script = { Parent = { State = {
						get = function()
							return profile
						end,
						onChange = function(f)
							changed = f
							f(profile)
						end,
					} } },
					require = function(m)
						return m
					end,
					Color3 = roblox.Color3, Enum = roblox.Enum,
				}, { __index = getfenv() }),
			})().start()
			t.expect(first.isDark() or second.isDark() or cave.isDark()).toBe(false)
			profile.chests[REGIONS[1].key], profile.chests.crystal_cave = 5, 5
			changed(profile)
			t.expect({ first.isDark(), second.isDark(), cave.isDark() }).toEqual({ true, false, false })
			local again = chest(REGIONS[1].key)
			added(again.model)
			t.expect(again.isDark()).toBe(true)
		end)
	end)
end

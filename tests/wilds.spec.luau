-- The wilds of the wide lands: what the data says (Outlands.wilds) stands on ground that fits, on every planet that has
-- them and on a small example that stays the same whatever the planets become.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Relief = require("../src/shared/Relief")

local PATH_STEEPEST = 0.75 -- studs up per stud, what one walks without thinking of it

-- Crystal with one sight in the north, a pad in each quarter and a path round
local function example(edit)
	return require("./helpers/wide")({
		OutlandsCrystal = function(data)
			data.wilds.stamps = { { ball = { 60, 20, 1100 }, r = 14, mat = "Rock" } }
			data.wilds.sights = {
				{ id = "one", at = { 0, -900 }, radius = 90, flats = { { 0, 0, 20 }, { 50, 30, 8, 30 } }, nodes = { common = 4, uncommon = 2 }, pad = { -60, 30 } },
				{ id = "two", at = { 0, 950 }, radius = 90, flats = { { 0, 0, 12 } }, nodes = { common = 5 } },
			}
			data.wilds.far = { { at = { 0, 40, 950 }, size = { 30, 80, 30 }, color = { 1, 2, 3 } } }
			data.wilds.pads = { { 900, 150 }, { -150, 900 }, { -950, -120 }, { 180, -800 } }
			data.wilds.path = {
				points = { { 612, 612 }, { 0, 1040 }, { -612, 612 }, { -1000, 0 }, { -612, -612 }, { 0, -780 }, { 612, -612 }, { 1000, 0 } },
				mat = "Cobblestone",
			}
			if edit then
				edit(data)
			end
		end,
	})
end

local LANDS = {}
local own = example()
table.insert(LANDS, { name = "the example", id = "crystal", Layout = own("Layout"), Outlands = own("Outlands") })
do
	local Layout, Outlands = require("../src/shared/Layout"), require("../src/shared/Outlands")
	for id, P in Layout.planets do
		if P.wilds and #P.wilds.sights + #P.wilds.pads + #P.wilds.path > 0 then
			table.insert(LANDS, { name = id, id = id, Layout = Layout, Outlands = Outlands })
		end
	end
end

local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

return function(t)
	for _, land in LANDS do
		local Layout, id = land.Layout, land.id
		local P, data = Layout.planets[id], land.Outlands.data(id)
		local c = P.center
		local function height(x, z)
			return P.relief.height(x - c.x, z - c.z)
		end
		t.describe(`The wilds of {land.name}`, function()
			t.it("have their sights out of the heartland, the regions and each other's way, on land", function()
				local keys = {}
				for i, sight in P.wilds.sights do
					t.expect(keys[sight.key]).toBeNil()
					keys[sight.key] = true
					t.expect(flat(sight.pos, c) - sight.radius > P.heartRadius).toBe(true)
					t.expect(P.relief.inside(sight.pos.x - c.x, sight.pos.z - c.z) > 40).toBe(true)
					t.expect(Layout.regionAt(id, sight.pos.x, sight.pos.z)).toBeNil()
					for k = i + 1, #P.wilds.sights do
						t.expect(flat(sight.pos, P.wilds.sights[k].pos) > (sight.radius + P.wilds.sights[k].radius) * 0.8).toBe(true)
					end
				end
			end)
			t.it("have flat ground under all that stands in them", function()
				local function level(pos, radius, what)
					for a = 0, 315, 45 do
						local h = height(pos.x + math.cos(math.rad(a)) * radius, pos.z + math.sin(math.rad(a)) * radius)
						if math.abs(h - (pos.y - c.y)) > 0.6 then
							error(string.format("%s: %.1f studs off at %d, %d", what, h - (pos.y - c.y), pos.x - c.x, pos.z - c.z), 0)
						end
					end
				end
				for _, sight in P.wilds.sights do
					for i, one in sight.flats do
						level(one.pos, one.radius * 0.9, `{sight.id}, flat {i}`)
					end
				end
				for _, pad in P.wilds.pads do
					level(pad.pos, pad.radius, pad.id)
				end
			end)
			t.it("have a pad to rest in every quarter, no two of the same name", function()
				local quarters, ids = {}, {}
				for _, pad in P.wilds.pads do
					t.expect(ids[pad.id]).toBeNil()
					ids[pad.id] = true
					quarters[math.floor(math.deg(math.atan2(pad.pos.z - c.z, pad.pos.x - c.x)) % 360 / 90)] = true
					t.expect(Layout.regionAt(id, pad.pos.x, pad.pos.z)).toBeNil()
				end
				for q = 0, 3 do
					t.expect(quarters[q]).toBe(true)
				end
			end)
			t.it("have a path that goes round through all regions and can be walked all the way", function()
				local path, met = P.wilds.path, {}
				for i, a in path do
					local b = path[i % #path + 1]
					local far, last = flat(a, b), nil
					t.expect(far < 60).toBe(true)
					for s = 0, far, 2 do
						local x, z = a.x + (b.x - a.x) * s / far, a.z + (b.z - a.z) * s / far
						local region = Layout.regionAt(id, x, z)
						local h = height(x, z)
						if region then
							met[region.id] = true
						elseif last and math.abs(h - last) / 2 > PATH_STEEPEST then
							error(string.format("%.2f studs a stud at %d, %d", math.abs(h - last) / 2, x - c.x, z - c.z), 0)
						end
						last = if region then nil else h
					end
				end
				for _, region in P.regions do
					t.expect(met[region.id]).toBe(true)
				end
			end)
			t.it("show their path through the regions too, but for water, steep rock and stones", function()
				local shown, all = 0, 0
				local mats = { [data.wilds.path.mat] = true }
				for _, quarter in data.wilds.quarters or {} do
					if quarter.path then
						mats[quarter.path] = true
					end
				end
				for i, a in P.wilds.path do
					local b = P.wilds.path[i % #P.wilds.path + 1]
					local far = flat(a, b)
					for s = 0, far, 4 do
						local x, z = a.x + (b.x - a.x) * s / far, a.z + (b.z - a.z) * s / far
						if Layout.regionAt(id, x, z) then
							local h = height(x, z)
							local slope = math.max(math.abs(height(x + 4, z) - height(x - 4, z)), math.abs(height(x, z + 4) - height(x, z - 4))) / 8
							all += 1
							shown += if mats[P.relief.material(x - c.x, z - c.z, slope)] then 1 else 0
							for _, lake in land.Outlands.lakes(id) do -- never on the bed of a lake
								if h < lake.level and (x - c.x - lake.at[1]) ^ 2 + (z - c.z - lake.at[2]) ^ 2 < lake.r ^ 2 then
									t.expect(mats[P.relief.material(x - c.x, z - c.z, slope)] == nil or data.wilds.path.mat == data.ground).toBe(true)
								end
							end
						end
					end
				end
				if shown < all * 0.7 then
					error(string.format("seen on %d %% of its way through the regions", shown / all * 100), 0)
				end
			end)
			t.it("grow as many minerals as the data says, on firm ground, clear of path, pads and flat places", function()
				for i, sight in P.wilds.sights do
					for tier, count in data.wilds.sights[i].nodes or {} do
						t.expect(#sight.nodes[tier]).toBe(count)
						for _, p in sight.nodes[tier] do
							t.expect(flat(p, sight.pos) <= sight.radius + 0.01).toBe(true)
							local ground = height(p.x, p.z)
							t.expect(ground - (p.y - c.y) >= -0.01 and ground - (p.y - c.y) < 2).toBe(true)
							for _, pad in P.wilds.pads do
								t.expect(flat(p, pad.pos) > pad.radius + 4).toBe(true)
							end
							for _, one in sight.flats do
								t.expect(flat(p, one.pos) > one.radius).toBe(true)
							end
							for _, q in P.wilds.path do
								t.expect(flat(p, q) > 8).toBe(true)
							end
						end
					end
				end
			end)
			t.it("have 2 or 3 sights in every quarter", function()
				local quarters = { 0, 0, 0, 0 }
				for _, sight in P.wilds.sights do
					local q = math.floor(math.deg(math.atan2(sight.pos.z - c.z, sight.pos.x - c.x)) % 360 / 90) + 1
					quarters[q] += 1
				end
				for _, count in quarters do
					t.expect(land.name == "the example" or (count >= 2 and count <= 3)).toBe(true)
				end
			end)
			t.it("name a function of the planet's builder for every sight", function()
				if land.name == "the example" then
					return
				end
				local source = fs.readFile(`src/server/{data.builder}.luau`)
				for _, sight in P.wilds.sights do
					t.expect(string.find(source, `SIGHTS.{sight.id}`, 1, true) ~= nil or string.find(source, `\t{sight.id} = `, 1, true) ~= nil).toBe(true)
				end
			end)
		end)
	end

	t.describe("The rules of the wilds", function()
		local Layout, Outlands, RegionRules = own("Layout"), own("Outlands"), own("RegionRules")
		local P = Layout.planets.crystal
		t.it("give a sight its own numbers: another one more or less moves none of its minerals", function()
			local other = example(function(data)
				table.remove(data.wilds.sights, 1)
			end)("Layout").planets.crystal
			t.expect(#other.wilds.sights).toBe(1)
			t.expect(other.wilds.sights[1].seed).toBe(P.wilds.sights[2].seed)
			t.expect(other.wilds.sights[1].nodes).toEqual(P.wilds.sights[2].nodes)
		end)
		t.it("give the path the material of the quarter, where that names one", function()
			local Q = example(function(data)
				data.wilds.quarters = { { from = 0, to = 180, path = "Sand", patchFrom = 2, shapes = {} }, { from = 180, to = 360, patchFrom = 2, shapes = {} } }
			end)("Layout").planets.crystal
			local seen = {}
			for _, p in Q.wilds.path do
				local x, z = p.x - Q.center.x, p.z - Q.center.z
				if not Q.relief.at(x, z, 80) and math.abs(z) > 60 then
					local mat = if z > 0 then "Sand" else "Cobblestone"
					t.expect(Q.relief.material(x, z, 0)).toBe(mat)
					seen[mat] = true
				end
			end
			t.expect(seen.Sand and seen.Cobblestone).toBe(true)
		end)
		t.it("take a height from the data where it stands there, and else the ground's own", function()
			t.expect(math.abs(P.wilds.sights[1].flats[2].pos.y - P.center.y - 30) < 0.01).toBe(true)
		end)
		t.it("put the stamps of the wilds where they stand in the data", function()
			local stamps = Outlands.stamps("crystal")
			t.expect(stamps[#stamps].ball).toEqual({ 60, 20, 1100 })
			t.expect(stamps[#stamps].region).toBeNil()
		end)
		t.it("show their great shapes from afar, on the ground as it is there", function()
			local seen = 0
			for _, mark in own("FarShape").marks(P, "crystal") do
				if mark.color[1] == 1 and mark.color[3] == 3 then
					seen += 1
					t.expect(mark.at).toEqual({ 0, P.relief.height(0, 950) + 40, 950 })
				end
			end
			t.expect(seen).toBe(1)
		end)
		t.it("know who is in the wilds: not in a region, the heartland, the sky or space", function()
			local function at(x, z, up)
				return { x = P.center.x + x, y = Layout.groundHeight("crystal", P.center.x + x, P.center.z + z) + (up or 3), z = P.center.z + z }
			end
			t.expect(RegionRules.wildsAt(at(0, 1000))).toBe("crystal")
			t.expect(RegionRules.wildsAt(at(0, 1000, 300))).toBeNil()
			t.expect(RegionRules.wildsAt(at(0, 0))).toBeNil()
			t.expect(RegionRules.wildsAt({ x = 0, y = 500, z = 0 })).toBeNil()
			local middle = P.regions[1].middle
			t.expect(RegionRules.wildsAt({ x = middle.x, y = Layout.groundHeight("crystal", middle.x, middle.z) + 3, z = middle.z })).toBeNil()
		end)
		t.it("let the compass lead to the nearest region not found yet, then to the nearest pad, and to the merchant when full", function()
			local Profile, Rules = own("Profile"), own("Rules")
			local p = Profile.new()
			local pad = P.wilds.pads[1].pos
			local here = { x = pad.x + 30, y = Layout.groundHeight("crystal", pad.x + 30, pad.z) + 3, z = pad.z }
			t.expect(RegionRules.wildsAt(here)).toBe("crystal")
			for _ = 1, #P.regions do
				local goal = RegionRules.compass(p, here)
				t.expect(goal.name).toBe("Unknown region")
				local nearest = math.huge
				for _, region in P.regions do
					nearest = math.min(nearest, if RegionRules.isFound(p, region) then math.huge else flat(region.middle, here))
				end
				t.expect(math.abs(flat(goal.pos, here) - nearest) < 0.01).toBe(true)
				p.regions[goal.id] = true
			end
			t.expect(RegionRules.compass(p, here).pos).toBe(pad)
			p.minerals.quartz = Rules.backpackCapacity(p)
			t.expect(RegionRules.compass(p, here).pos).toBe(P.merchant.pos)
		end)
		t.it("let a quarter have its own ground and cliff", function()
			local spec = {
				ground = "Grass", cliff = "Rock", patch = "Sand", patchLength = 90, patchFrom = 2, seed = 3, radius = 1500,
				quarters = { { from = 0, to = 180, ground = "Snow", cliff = "Ice", patchFrom = 2, shapes = {} }, { from = 180, to = 360, patchFrom = 2, shapes = {} } },
			}
			local relief = Relief.new(spec)
			t.expect(relief.material(0, 900, 0)).toBe("Snow")
			t.expect(relief.material(0, 900, 5)).toBe("Ice")
			t.expect(relief.material(0, -900, 0)).toBe("Grass")
			t.expect(relief.material(0, -900, 5)).toBe("Rock")
			t.expect(relief.cliffAt(0, 900)).toBe("Ice") -- also inside the walls
			t.expect(P.relief.cliffAt(P.regions[1].middle.x - P.center.x, P.regions[1].middle.z - P.center.z)).toBe(Outlands.data("crystal").cliff)
		end)
	end)

	t.describe("NearOnly", function()
		local roblox = require("@lune/roblox")
		local V = roblox.Vector3
		-- a part with a light, as the module sees them
		local function thing(at)
			local part = roblox.Instance.new("Part")
			part.Position = at
			local light = roblox.Instance.new("PointLight")
			light.Parent = part
			return light
		end
		local tagged, added, removed = {}, nil, nil
		local service = {
			GetTagged = function()
				return tagged
			end,
			GetInstanceAddedSignal = function()
				return { Connect = function(_, f) added = f end }
			end,
			GetInstanceRemovedSignal = function()
				return { Connect = function(_, f) removed = f end }
			end,
		}
		local NearOnly = luau.load(luau.compile(fs.readFile("src/client/NearOnly.luau")), {
			debugName = "NearOnly",
			environment = setmetatable({
				game = { GetService = function() return service end },
				task = { spawn = function() end },
			}, { __index = getfenv() }),
		})()
		t.it("lets a light burn near the camera only, without flicker at the border", function()
			local first, later = thing(V.new(0, 0, 0)), thing(V.new(1000, 0, 0))
			tagged = { first }
			NearOnly.start()
			added(later)
			NearOnly.look(V.new(0, 0, 0))
			t.expect({ first.Enabled, later.Enabled }).toEqual({ true, false })
			NearOnly.look(V.new(350, 0, 0)) -- between the two borders all stays
			t.expect(first.Enabled).toBe(true)
			NearOnly.look(V.new(650, 0, 0))
			t.expect({ first.Enabled, later.Enabled }).toEqual({ false, false })
			NearOnly.look(V.new(350, 0, 0))
			t.expect(first.Enabled).toBe(false)
			NearOnly.look(V.new(980, 0, 0))
			t.expect(later.Enabled).toBe(true)
			removed(later)
			NearOnly.look(V.new(0, 0, 0))
			t.expect({ first.Enabled, later.Enabled }).toEqual({ true, true }) -- forgotten
		end)
	end)
end

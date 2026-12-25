-- The outlands of the planets: hills one can walk, a flat heartland, and a flat place on firm ground for
-- everything that stands in the regions.
local roblox = require("@lune/roblox")

local World = require("./helpers/world")

local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local PlanetLooks = require("../src/shared/PlanetLooks")
local Profile = require("../src/shared/Profile")
local RegionRules = require("../src/shared/RegionRules")
local Relief = require("../src/shared/Relief")
local Rules = require("../src/shared/Rules")

local V = roblox.Vector3

local WITH_REGIONS = {}
for _, id in Layout.placeOrder do
	if Layout.planets[id] and #Layout.planets[id].regions > 0 then
		table.insert(WITH_REGIONS, id)
	end
end

local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Studs from a point to a part, 0 inside it.
local function distanceTo(part, point): number
	local at, half = part.CFrame:PointToObjectSpace(point), part.Size / 2
	if part:IsA("Part") and part.Shape == roblox.Enum.PartType.Ball then
		return math.max(0, at.Magnitude - math.min(half.X, half.Y, half.Z))
	end
	local x, y, z = math.max(0, math.abs(at.X) - half.X), math.max(0, math.abs(at.Y) - half.Y), math.max(0, math.abs(at.Z) - half.Z)
	if part:IsA("Part") and part.Shape == roblox.Enum.PartType.Cylinder then
		return math.sqrt(x * x + math.max(0, math.sqrt(at.Y ^ 2 + at.Z ^ 2) - math.min(half.Y, half.Z)) ^ 2)
	end
	return math.sqrt(x * x + y * y + z * z)
end

-- Heights { x, z, height } inside the regions of Crystal as they were made, before the land grew round them.
local AS_MADE = {
	geode_canyon = {
		{ -332, -252, 35.2 }, { -332, -212, 16.0 }, { -332, -172, 0.1 }, { -332, -132, 6.2 }, { -332, -92, -0.2 }, { -292, -292, -8.0 }, { -292, -252, 31.0 }, { -292, -212, -3.3 },
		{ -292, -172, 32.9 }, { -292, -132, -2.6 }, { -292, -92, -3.9 }, { -252, -292, -7.6 }, { -252, -252, -4.0 }, { -252, -212, 39.2 }, { -252, -172, 38.8 }, { -252, -132, 0.8 },
		{ -252, -92, -0.1 }, { -212, -332, 32.2 }, { -212, -292, 25.0 }, { -212, -252, -4.0 }, { -212, -212, -1.0 }, { -212, -172, 7.3 }, { -212, -132, 0.2 }, { -212, -92, 0.0 },
		{ -172, -332, 10.5 }, { -172, -292, 29.7 }, { -172, -252, 33.4 }, { -172, -212, 14.0 }, { -172, -172, 0.0 }, { -172, -132, 0.0 }, { -172, -92, 0.0 }, { -132, -372, -0.6 },
		{ -132, -332, -6.1 }, { -132, -292, -6.8 }, { -132, -252, -4.2 }, { -132, -212, 0.0 }, { -132, -172, 0.0 }, { -132, -132, 0.0 }, { -92, -332, -8.1 }, { -92, -292, -13.8 },
		{ -92, -252, -4.2 }, { -92, -212, 0.0 }, { -92, -172, 0.0 },
	},
	singing_forest = {
		{ 92, -332, 16.8 }, { 92, -292, -1.1 }, { 92, -252, -1.4 }, { 92, -212, 0.0 }, { 92, -172, 0.0 }, { 132, -372, 15.4 }, { 132, -332, 5.2 }, { 132, -292, 9.3 },
		{ 132, -252, -2.8 }, { 132, -212, 0.2 }, { 132, -172, 0.0 }, { 132, -132, 0.0 }, { 172, -332, 19.7 }, { 172, -292, 9.7 }, { 172, -252, -0.9 }, { 172, -212, -0.6 },
		{ 172, -172, 0.0 }, { 172, -132, 0.0 }, { 172, -92, 0.0 }, { 212, -332, 26.2 }, { 212, -292, 6.7 }, { 212, -252, 1.6 }, { 212, -212, 1.6 }, { 212, -172, -2.6 },
		{ 212, -132, 0.6 }, { 212, -92, 0.0 }, { 252, -292, 6.1 }, { 252, -252, 2.8 }, { 252, -212, 16.8 }, { 252, -172, 7.9 }, { 252, -132, 6.9 }, { 252, -92, 3.5 },
		{ 292, -252, 6.3 }, { 292, -212, 8.3 }, { 292, -172, 10.0 }, { 292, -132, 15.4 }, { 292, -92, 15.2 }, { 332, -212, 18.1 }, { 332, -172, 16.4 }, { 332, -132, 7.6 },
		{ 332, -92, 6.4 }, { 372, -132, -4.0 },
	},
	mirror_lake = {
		{ 92, 172, 0.0 }, { 92, 212, 0.0 }, { 92, 252, 0.3 }, { 92, 292, 3.2 }, { 92, 332, 9.7 }, { 132, 132, 0.0 }, { 132, 172, 0.0 }, { 132, 212, 0.2 },
		{ 132, 252, 2.5 }, { 132, 292, 1.8 }, { 132, 332, 5.8 }, { 132, 372, 7.8 }, { 172, 92, 0.0 }, { 172, 132, 0.0 }, { 172, 172, 0.0 }, { 172, 212, -1.4 },
		{ 172, 252, -1.7 }, { 172, 292, 2.2 }, { 172, 332, 5.6 }, { 212, 92, 0.0 }, { 212, 132, 0.3 }, { 212, 172, -2.4 }, { 212, 212, -0.8 }, { 212, 252, -2.9 },
		{ 212, 292, -1.1 }, { 212, 332, 1.0 }, { 252, 92, 5.8 }, { 252, 132, 3.5 }, { 252, 172, -1.2 }, { 252, 212, -5.1 }, { 252, 252, -6.0 }, { 252, 292, -6.0 },
		{ 292, 92, 9.7 }, { 292, 132, 6.0 }, { 292, 172, -1.0 }, { 292, 212, -6.0 }, { 292, 252, -6.0 }, { 332, 92, 3.1 }, { 332, 132, 7.8 }, { 332, 172, 1.5 },
		{ 332, 212, -3.8 }, { 372, 172, 2.0 },
	},
	old_mine = {
		{ -372, 132, 0.6 }, { -332, 92, -4.3 }, { -332, 132, -5.8 }, { -332, 172, -10.1 }, { -332, 212, 8.6 }, { -292, 92, -7.0 }, { -292, 132, 0.0 }, { -292, 172, -3.7 },
		{ -292, 212, 22.2 }, { -292, 252, 56.0 }, { -252, 92, 0.0 }, { -252, 132, 11.9 }, { -252, 172, 1.7 }, { -252, 212, 2.0 }, { -252, 252, 18.5 }, { -252, 292, 42.7 },
		{ -252, 332, 7.4 }, { -212, 92, 0.0 }, { -212, 132, 0.7 }, { -212, 172, 1.2 }, { -212, 212, 0.0 }, { -212, 252, 12.2 }, { -212, 292, 13.0 }, { -212, 332, -6.8 },
		{ -172, 92, 0.0 }, { -172, 132, 0.0 }, { -172, 172, 0.0 }, { -172, 212, 4.1 }, { -172, 252, 1.5 }, { -172, 292, 1.0 }, { -172, 332, -7.0 }, { -132, 132, 0.0 },
		{ -132, 172, 0.0 }, { -132, 212, -0.0 }, { -132, 252, -2.4 }, { -132, 292, -10.8 }, { -132, 332, -10.8 }, { -92, 172, 0.0 }, { -92, 212, 0.0 }, { -92, 252, -3.2 },
		{ -92, 292, -10.8 }, { -92, 332, -10.8 },
	},
}

local world = nil -- built once, when somebody asks for it

return function(t)
	t.describe("The relief of a planet", function()
		for id, P in Layout.planets do
			t.it(`keeps {id}'s heartland flat and its edge broken`, function()
				local c, least, most, highest = P.center, math.huge, -math.huge, -math.huge
				for a = 0, 359, 3 do
					local ux, uz = math.cos(math.rad(a)), math.sin(math.rad(a))
					for d = 0, Relief.HEART - 1, 11 do
						t.expect(P.relief.height(ux * d, uz * d)).toBe(0)
						t.expect(Layout.onLand(id, c.x + ux * d, c.z + uz * d)).toBe(true)
					end
					local edge = P.landRadius - 100 + P.relief.inside(ux * (P.landRadius - 100), uz * (P.landRadius - 100))
					least, most = math.min(least, edge), math.max(most, edge)
					for d = Relief.HEART, edge, 8 do
						highest = math.max(highest, P.relief.height(ux * d, uz * d))
					end
				end
				t.expect(least > P.landRadius * 0.84 and most <= P.relief.outermost and P.relief.outermost <= P.landRadius).toBe(true)
				t.expect(most - least > 20).toBe(true) -- no circle
				t.expect(highest > 12 and highest < 170).toBe(true)
			end)

			t.it(`leads from {id}'s heartland out without a wall most of the way round`, function()
				local open = 0
				for a = 0, 359, 2 do
					local ux, uz, steepest = math.cos(math.rad(a)), math.sin(math.rad(a)), 0
					for d = Relief.HEART, 300, 2 do
						steepest = math.max(steepest, math.abs(P.relief.height(ux * (d + 2), uz * (d + 2)) - P.relief.height(ux * d, uz * d)) / 2)
					end
					open += if steepest <= 1 then 1 else 0
				end
				t.expect(open >= 150).toBe(true) -- of 180
			end)

			t.it(`answers the edge of {id} cheaply, never as nearer than it is`, function()
				for x = -480, 480, 37 do
					for z = -480, 480, 37 do
						local exact, quick = P.relief.inside(x, z), P.relief.atLeast(x, z, 70)
						t.expect(quick <= exact + 1e-9 and (quick == exact or quick > 70)).toBe(true)
						t.expect(P.relief.height(x, z, quick)).toBe(P.relief.height(x, z))
					end
				end
			end)
		end

		t.it("names a colour for each material a planet uses", function()
			-- the client sets Terrain's colours to those of the nearest planet: planets may share a material
			local KEYS = { mat = true, floor = true, ground = true, patch = true, cliff = true, path = true }
			for id in Layout.planets do
				local data, palette = Outlands.data(id), Outlands.palette(id)
				local problems = {}
				local function look(value)
					for key, inner in value do
						if type(inner) == "table" then
							look(inner)
						elseif KEYS[key] and type(inner) == "string" and inner ~= "Air" and not palette[inner] then
							table.insert(problems, `{id}: {key} = {inner}`)
						end
					end
				end
				look(data)
				t.expect(problems).toEqual({})
				t.expect(palette[data.ground] ~= nil).toBe(true)
				for name, rgb in palette do
					t.expect(roblox.Enum.Material[name] ~= nil and name ~= "Air" and name ~= "Water").toBe(true)
					for axis = 1, 3 do
						t.expect(rgb[axis] >= 0 and rgb[axis] <= 255).toBe(true)
					end
				end
			end
		end)

		t.it("reads the colours called top and rock from the planet's look", function()
			local data = Outlands.data("crystal")
			local before = data.colors
			data.colors = { Sandstone = "top", Rock = "rock", Sand = { 1, 2, 3 } } -- made up: the planets change theirs
			local palette = Outlands.palette("crystal")
			data.colors = before
			local look = PlanetLooks.of("crystal")
			t.expect(palette).toEqual({ Sandstone = look.top, Rock = look.rock, Sand = { 1, 2, 3 } })
		end)
	end)

	-- The pits of a wide land that nobody walks out of: { their middle x, z, their square studs }, the largest first. Every
	-- 4 studs a place; the ways are followed backward from the heartland, up at 45 degrees at most. Of the ground alone,
	-- without stamps (tests/stamps.spec) and without what stands on it.
	local function pitsOf(P): { { number } }
		local STEP, ROOM = 4, 500 -- a pit smaller than this one jumps out of, or it is a crack
		local relief, half = P.relief, P.landRadius // STEP + 8
		local n = 2 * half + 1
		local heights, out = table.create(n * n, math.huge), table.create(n * n, true) -- out: known, or no ground at all
		for i = 1, n - 2 do
			local x = (i - half) * STEP + STEP / 2 -- the middle of a voxel
			for k = 1, n - 2 do
				local z = (k - half) * STEP + STEP / 2
				if x * x + z * z < (P.landRadius + 30) ^ 2 and relief.inside(x, z) > 12 then
					local at = i * n + k + 1
					heights[at], out[at] = relief.height(x, z), false
				end
			end
		end
		local ways = {}
		for i = -1, 1 do
			for k = -1, 1 do
				if i ~= 0 or k ~= 0 then
					table.insert(ways, { i * n + k, math.sqrt(i * i + k * k) * STEP + 1e-6 })
				end
			end
		end
		-- all that is joined to `from`; `climb`: only from where one can walk on
		local function spread(from: number, climb: boolean): { number }
			local list, done = { from }, 0
			out[from] = true
			while done < #list do
				done += 1
				local here = list[done]
				for _, way in ways do
					local there = here + way[1]
					if not out[there] and (not climb or heights[here] - heights[there] <= way[2]) then
						out[there] = true
						table.insert(list, there)
					end
				end
			end
			return list
		end
		spread(half * n + half + 1, true)
		local pits = {}
		for at = 1, n * n do
			if not out[at] then
				local list, x, z = spread(at, false), 0, 0
				for _, one in list do
					x += ((one - 1) // n - half) * STEP + STEP / 2
					z += ((one - 1) % n - half) * STEP + STEP / 2
				end
				if #list * STEP * STEP > ROOM then
					table.insert(pits, { math.round(x / #list), math.round(z / #list), #list * STEP * STEP })
				end
			end
		end
		table.sort(pits, function(a, b)
			return a[3] > b[3]
		end)
		return pits
	end

	t.describe("The ground of a wide land", function()
		for id, P in Layout.planets do
			if P.relief.at then
				t.it(`has no pit on {id} that one cannot walk out of`, function()
					local text = ""
					for _, pit in pitsOf(P) do
						text ..= ` ({pit[1]}, {pit[2]}) with {pit[3]} square studs;`
					end
					if text ~= "" then
						error("pits:" .. text, 0)
					end
				end)
			end
		end
		t.it("is looked at rightly: a pit with steep walls is found, a hollow one can leave is not", function()
			local function land(steep)
				return pitsOf({ landRadius = 400, relief = {
					inside = function(x, z)
						return 400 - math.sqrt(x * x + z * z)
					end,
					height = function(x, z)
						local d = math.sqrt((x - 200) ^ 2 + (z + 100) ^ 2)
						return math.clamp((d - 40) * steep, -30, 0)
					end,
				} })
			end
			t.expect(#land(0.9)).toBe(0)
			local pits = land(10)
			t.expect(#pits).toBe(1)
			t.expect(math.abs(pits[1][1] - 200) <= 2 and math.abs(pits[1][2] + 100) <= 2).toBe(true)
		end)
	end)

	t.describe("A region that was moved outward", function()
		t.it("keeps the ground it was made on, within 0.1 stud", function()
			for _, region in Outlands.data("crystal").regions do
				for _, p in AS_MADE[region.id] do
					t.expect(Layout.planets.crystal.relief.height(p[1] + region.shift[1], p[2] + region.shift[2])).toBeCloseTo(p[3], 0.1)
				end
			end
		end)
		-- Beyond the piece lies the ground of the wilds: what was set on the old ground there hangs in the air or is buried.
		t.it("has all that stands in it on its own piece of the old ground", function()
			world = world or World.build()
			local problems = {}
			for id, P in Layout.planets do
				local function look(region, what, x, z, reach)
					local d = math.sqrt((x - region.piece.x) ^ 2 + (z - region.piece.z) ^ 2) + reach
					if d > region.piece.radius then
						table.insert(problems, string.format("%s: %s at %.0f, %.0f reaches %.0f studs too far", region.key, what, x - P.center.x - region.shift.x, z - P.center.z - region.shift.z, d - region.piece.radius))
					end
				end
				for _, region in if P.relief.at then P.regions else {} do
					look(region, "the landmark", region.landmark.pos.x, region.landmark.pos.z, region.landmark.radius)
					look(region, "the chest", region.spot.chest.x, region.spot.chest.z, region.spot.radius)
					for _, pad in region.pads do
						look(region, "a pad", pad.pos.x, pad.pos.z, pad.radius)
					end
					for _, stamp in Outlands.stamps(id) do
						local points = stamp.arch or stamp.tunnel or { stamp.ball or stamp.hall or stamp.shaft }
						for _, p in if stamp.region == region.id then points else {} do
							look(region, "a stamp", P.center.x + p[1], P.center.z + p[3], stamp.r or stamp.width / 2)
						end
					end
					for _, part in world.root:FindFirstChild(id):FindFirstChild("Outlands"):FindFirstChild(region.id):GetDescendants() do
						if part:IsA("BasePart") then
							look(region, part.Name, part.CFrame.Position.X, part.CFrame.Position.Z, 0)
						end
					end
				end
				local water = Outlands.data(id).water
				local ofRegions = if water then #water.areas else 0 -- they come first, then those of the wilds
				-- nothing one arrives at or walks up to stands under water by mistake: a pad is dry, the middle of a
				-- sight and its flat places are at most ankle-deep
				local wilds = P.wilds or { pads = {}, sights = {} }
				local function dry(what, pos, most)
					for _, lake in Outlands.lakes(id) do
						local x, z = pos.x - P.center.x - lake.at[1], pos.z - P.center.z - lake.at[2]
						if x * x + z * z < lake.r * lake.r and lake.level - (pos.y - P.groundY) > most then
							table.insert(problems, string.format("%s: %s at %.0f, %.0f lies %.1f studs under water", id, what, pos.x - P.center.x, pos.z - P.center.z, lake.level - (pos.y - P.groundY)))
						end
					end
				end
				for _, pad in wilds.pads do
					dry(`the pad {pad.id}`, pad.pos, 0)
				end
				for i, sight in wilds.sights do
					if not Outlands.data(id).wilds.sights[i].wet then -- `wet`: it stands in its own shallow pool on purpose
						dry(`the sight {sight.id}`, sight.pos, 1)
					end
					for _, flat in sight.flats do
						dry(`a flat place of {sight.id}`, flat.pos, 1)
					end
				end
				for i, lake in if P.relief.at then Outlands.lakes(id) else {} do
					local x, z = P.center.x + lake.at[1], P.center.z + lake.at[2]
					if i <= ofRegions then
						look(Layout.regionAt(id, x, z), "a lake", x, z, lake.r)
						continue
					end
					for a = 0, 330, 30 do
						if P.relief.inside(lake.at[1] + math.cos(math.rad(a)) * lake.r, lake.at[2] + math.sin(math.rad(a)) * lake.r) <= 0 then
							table.insert(problems, string.format("%s: the lake of the wilds at %.0f, %.0f reaches over the edge", id, lake.at[1], lake.at[2]))
							break
						end
					end
				end
			end
			if #problems > 0 then
				error(table.concat(problems, "\n", 1, math.min(#problems, 20)), 0)
			end
		end)
		-- A planet's file may work out heights from the open ground itself; `quarters` beside it would change that
		-- ground behind its back. They belong into `wilds`. Crystal's regions were made on theirs.
		t.it("has no quarters under it", function()
			for id in Layout.planets do
				t.expect(id == "crystal" or Outlands.data(id).quarters == nil).toBe(true)
			end
		end)
		t.it("goes over into the wilds without a step", function()
			for id, P in Layout.planets do
				for _, region in if P.relief.at then P.regions else {} do
					local x, z = region.middle.x - P.center.x, region.middle.z - P.center.z
					local steep, all = 0, 0
					for a = 0, 358, 2 do
						local ux, uz = math.cos(math.rad(a)), math.sin(math.rad(a))
						for d = 195, 285, 3 do
							local rise = math.abs(P.relief.height(x + ux * (d + 3), z + uz * (d + 3)) - P.relief.height(x + ux * d, z + uz * d)) / 3
							all += 1
							steep += if rise > 1 then 1 else 0
							t.expect(rise < 4).toBe(true)
						end
					end
					t.expect(steep / all < 0.1).toBe(true)
				end
			end
		end)
	end)

	for _, id in WITH_REGIONS do
		local P = Layout.planets[id]
		local function firm(pos, radius, most)
			for a = 0, 330, 30 do
				local x, z = pos.x + math.cos(math.rad(a)) * radius, pos.z + math.sin(math.rad(a)) * radius
				t.expect(Layout.onLand(id, x, z)).toBe(true)
				t.expect(math.abs(Layout.groundHeight(id, x, z) - pos.y) <= most).toBe(true)
			end
			t.expect(math.abs(Layout.groundHeight(id, pos.x, pos.z) - pos.y) <= most).toBe(true)
		end

		t.describe(`The regions of {id}`, function()
			t.it("are four, a quarter each, with keys and names of their own", function()
				local seen, covered = {}, 0
				for _, region in P.regions do
					t.expect(region.key).toBe(id .. "_" .. region.id)
					t.expect(seen[region.key] == nil and seen[region.name] == nil).toBe(true)
					seen[region.key], seen[region.name] = true, true
					covered += region.to - region.from
				end
				t.expect(#P.regions).toBe(4)
				t.expect(covered).toBe(360)
				if P.relief.at then
					t.expect(Layout.regionAt(id, P.center.x + 700, P.center.z)).toBeNil() -- the wilds
					return
				end
				for a = 1, 359, 7 do
					local x, z = P.center.x + 350 * math.cos(math.rad(a)), P.center.z + 350 * math.sin(math.rad(a))
					t.expect(Layout.regionAt(id, x, z) ~= nil).toBe(true)
				end
				t.expect(Layout.regionAt(id, P.center.x + 200, P.center.z)).toBeNil()
				t.expect(Layout.regionAt(id, P.center.x + 510, P.center.z)).toBeNil()
			end)

			t.it("stand on flat, firm ground of their own", function()
				for _, region in P.regions do
					firm(region.landmark.pos, region.landmark.radius - 2, 1.2)
					firm(region.spot.chest, 6, 0.8)
					t.expect(#region.pads >= 1 and #region.pads <= 2).toBe(true)
					for _, pad in region.pads do
						firm(pad.pos, pad.radius, 0.8)
						t.expect(Layout.isClear(id, pad.pos.x, pad.pos.z, 0)).toBe(false)
						t.expect(Layout.regionAt(id, pad.pos.x, pad.pos.z)).toBe(region)
						t.expect(flat(pad.pos, region.spot.chest) > 25).toBe(true)
					end
					t.expect(Layout.regionAt(id, region.landmark.pos.x, region.landmark.pos.z)).toBe(region)
					t.expect(Layout.regionAt(id, region.spot.chest.x, region.spot.chest.z)).toBe(region)
				end
			end)

			t.it("grow every mineral on ground where one can stand", function()
				local all = {}
				for _, region in P.regions do
					t.expect(#region.nodes.outland > 0).toBe(true) -- the one that grows nowhere else
					for tier, list in region.nodes do
						t.expect(tier == "outland" or Catalog.planets[id].minerals[tier] ~= nil).toBe(true)
						for _, p in list do
							t.expect(Layout.regionAt(id, p.x, p.z)).toBe(region)
							t.expect(Layout.onLand(id, p.x, p.z)).toBe(true)
							t.expect(math.abs(Layout.groundHeight(id, p.x, p.z) - p.y) < 2).toBe(true)
							for _, other in all do
								t.expect(flat(p, other) >= 11).toBe(true)
							end
							table.insert(all, p)
						end
					end
				end
				t.expect(#all >= 60).toBe(true)
			end)

			-- The rules that choose their places know the ground, not what the builder of the planet sets on it.
			t.it("leave room round each mineral, and over each chest and pad", function()
				world = world or World.build()
				local problems = {}
				local outlands = world.root:FindFirstChild(id):FindFirstChild("Outlands")
				local places = {}
				for _, region in P.regions do
					table.insert(places, { id = region.id, nodes = region.nodes, pads = region.pads, chest = region.spot.chest, folder = outlands:FindFirstChild(region.id) })
				end
				for _, sight in if P.wilds then P.wilds.sights else {} do
					table.insert(places, { id = sight.id, nodes = sight.nodes, pads = { sight.pad }, folder = outlands:FindFirstChild("Wilds"):FindFirstChild(sight.id) })
				end
				for _, region in places do
					local solid = {}
					for _, child in region.folder:GetChildren() do
						if child.Name ~= "Nodes" and child.Name ~= "Chest" and child.Name ~= "RestPad" then
							local list = child:GetDescendants()
							table.insert(list, child)
							for _, part in list do
								if part:IsA("BasePart") and part.CanCollide then
									table.insert(solid, part)
								end
							end
						end
					end
					local function look(what, pos, up, room)
						for _, part in solid do
							local d = distanceTo(part, V.new(pos.x, pos.y + up, pos.z))
							if d < room then
								local at = part.CFrame.Position - V.new(P.center.x, P.groundY, P.center.z)
								table.insert(problems, string.format("%s: %s at %.0f, %.0f is %.1f studs from %s at %.0f, %.0f", region.id, part.Name, at.X, at.Z, d, what, pos.x - P.center.x, pos.z - P.center.z))
								break
							end
						end
					end
					for tier, list in region.nodes do
						for _, pos in list do
							look(`the {tier} mineral`, pos, 1.5, 3)
						end
					end
					for up = 3, 9, 3 do
						if region.chest then
							look("the chest", region.chest, up, 2)
						end
						for _, pad in region.pads do
							look("the pad", pad.pos, up, 2)
						end
					end
				end
				if #problems > 0 then
					error(table.concat(problems, "\n"), 0)
				end
			end)

			t.it("are reached on ways one can walk", function()
				for _, change in Outlands.data(id).changes do
					for i = 1, if change.path and not change.add then #change.path - 1 else 0 do
						local a, b = change.path[i], change.path[i + 1]
						local long = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
						local last = nil
						local relief = P.relief.inner or P.relief
						for d = 0, long, 3 do
							local x, z = a[1] + (b[1] - a[1]) * d / long, a[2] + (b[2] - a[2]) * d / long
							local h = relief.height(x, z)
							t.expect(last == nil or math.abs(h - last) / 3 <= 1).toBe(true)
							last = h
						end
					end
				end
			end)

			t.it("pay once each, and a fragment for all four", function()
				local p = Profile.new()
				p.unlocked[id] = true
				local points, coins = p.auraPoints, p.coins
				for i, region in P.regions do
					local pos = region.landmark.pos
					local at = RegionRules.at({ x = pos.x, y = pos.y + 3, z = pos.z })
					t.expect(at).toBe(region)
					local reward = RegionRules.discover(p, at)
					t.expect(reward.coins > 0).toBe(true)
					t.expect(reward.fragment).toBe(if i == 4 then id else nil)
					t.expect(RegionRules.discover(p, at)).toBeNil()
					t.expect({ RegionRules.count(p, id) }).toEqual({ i, 4 })
				end
				t.expect(p.auraPoints).toBe(points)
				t.expect(p.coins > coins).toBe(true)
				t.expect(p.fragments[id]).toBe(1)
			end)
		end)
	end

	t.describe("RegionRules", function()
		local P = Layout.planets.crystal
		local region = P.regions[1]
		local mark = region.landmark.pos
		t.it("knows a region by its ground, not from high above, below or beside it", function()
			local function at(x, y, z)
				return RegionRules.at({ x = x, y = y, z = z })
			end
			t.expect(at(mark.x, mark.y + 60, mark.z)).toBe(region)
			t.expect(at(mark.x, mark.y + 150, mark.z)).toBeNil()
			t.expect(at(mark.x, mark.y - 80, mark.z)).toBeNil()
			t.expect(at(P.center.x, P.center.y + 3, P.center.z)).toBeNil()
			t.expect(at(0, 503, 0)).toBeNil()
			t.expect(at(P.center.x - 499, 503, P.center.z)).toBeNil()
		end)
		t.it("pays nothing on a planet that is locked for the player", function()
			local p = Profile.new()
			p.unlocked.crystal = nil
			t.expect(RegionRules.discover(p, region)).toBeNil()
			t.expect(p.regions).toEqual({})
		end)
		t.it("keeps what was found, and its chest, when a save is read again", function()
			local p = Profile.new()
			RegionRules.discover(p, region)
			t.expect(Rules.openChest(p, region.key, "crystal", 1000, 1, 1) ~= nil).toBe(true)
			local again = Profile.reconcile(table.clone(p), 2000)
			t.expect(RegionRules.isFound(again, region)).toBe(true)
			t.expect(again.chests[region.key]).toBe(1000)
			local old = table.clone(Profile.new())
			old.regions = nil
			t.expect(Profile.reconcile(old, 2000).regions).toEqual({})
			old.regions = "all"
			t.expect(Profile.reconcile(old, 2000).regions).toEqual({})
		end)
		t.it("pays a part of a minute for the chest of a region, once", function()
			local p, other = Profile.new(), Profile.new()
			local got = Rules.openChest(p, region.key, "crystal", 1000, 1, 1)
			t.expect(got.first).toBe(true)
			t.expect(got.coins).toBe(math.floor(Catalog.constants.regionChestMinutes * Economy.rewardPerMinute(other, "crystal")))
			t.expect(got.coins * 3 <= Rules.openChest(other, "crystal_cave", "crystal", 1000, 1, 1).coins).toBe(true)
			local coins = p.coins
			for _, later in { 1001, 1600, 1e9 } do
				local again, reason = Rules.openChest(p, region.key, "crystal", later, 0, 0)
				t.expect(again).toBeNil()
				t.expect(reason).toBe("opened")
			end
			t.expect(p.coins).toBe(coins)
			t.expect(p.chests[region.key]).toBe(1000)
		end)
		t.it("counts the halls under a hill as the region, as deep as 30 studs below the heartland", function()
			local hill = nil -- the middle of the highest hill that has a region
			for id, planet in Layout.planets do
				for _, one in planet.regions do
					local pos = one.landmark.pos
					local ground = Layout.groundHeight(id, pos.x, pos.z)
					for _, y in { planet.groundY - 29, planet.groundY + 1, ground, ground + 89 } do
						t.expect(RegionRules.at({ x = pos.x, y = y, z = pos.z })).toBe(one)
					end
					t.expect(RegionRules.at({ x = pos.x, y = planet.groundY - 60, z = pos.z })).toBeNil()
					t.expect(RegionRules.at({ x = pos.x, y = ground + 95, z = pos.z })).toBeNil()
					hill = math.max(hill or 0, ground - planet.groundY)
				end
			end
			t.expect(hill > 26).toBe(true) -- the mine: 25 studs under its top were not enough
		end)
		t.it("leads to the nearest pad, or to the merchant with a full backpack", function()
			local p = Profile.new()
			local pad = region.pads[1].pos
			local here = { x = pad.x + 20, y = Layout.groundHeight("crystal", pad.x + 20, pad.z) + 3, z = pad.z }
			local goal = RegionRules.compass(p, here)
			t.expect(goal.pos).toBe(pad)
			t.expect(goal.name).toBe("Landing pad")
			p.minerals.quartz = Rules.backpackCapacity(p)
			t.expect(RegionRules.compass(p, here).pos).toBe(P.merchant.pos)
			t.expect(RegionRules.compass(p, { x = P.center.x, y = 503, z = P.center.z })).toBeNil()
		end)
	end)
end

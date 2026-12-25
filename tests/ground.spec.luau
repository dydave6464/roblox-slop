-- The ground of the planets: what Ground writes into the Terrain is the ground that Layout.groundHeight
-- tells everybody of, and a player who arrives waits for it.
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local Relief = require("../src/shared/Relief")
local terrain = require("./helpers/terrain")
local wide = require("./helpers/wide")

local load, surfaceOf, columnAt = terrain.load, terrain.surfaceOf, terrain.columnAt
local VOXEL, SLICE = terrain.VOXEL, terrain.SLICE
local V3 = roblox.Vector3
local THIN, TAPER = 10, 0.95 -- how thick the crust is at the edge, and how it grows inward (Ground)
local BLEND = 70 -- studs over which a region's ground goes over into the wide land (Relief)

-- A planet's ground as it is written; of a wide land every third slice, all over it, and each one where something ends or
-- comes together: the heartland, the ground of a region, a stamp, a lake (that each slice is written is looked at with
-- simple ground).
local function written(planetId)
	local g, P = load(), Layout.planets[planetId]
	if not P.relief.at then
		g.Ground.write(g.terrain, planetId, function() end)
		return g, function()
			return true
		end
	end
	local size, reach = SLICE * VOXEL, P.relief.outermost
	local known = {}
	local function look(wx, wz)
		if (wx // size + wz // size) % 3 == 0 then
			return true
		end
		local x0, z0 = wx // size * size - P.center.x, wz // size * size - P.center.z
		-- a circle whose edge, or with `whole` whose inside, lies in the slice or beside it
		local function touches(x, z, r, whole)
			local dx, dz = math.max(x0 - x, 0, x - x0 - size), math.max(z0 - z, 0, z - z0 - size)
			local fx, fz = math.max(math.abs(x0 - x), math.abs(x0 + size - x)), math.max(math.abs(z0 - z), math.abs(z0 + size - z))
			return dx * dx + dz * dz <= (r + VOXEL) ^ 2 and (whole or fx * fx + fz * fz >= (r - VOXEL) ^ 2)
		end
		if touches(0, 0, Relief.HEART) then
			return true
		end
		for _, region in P.regions do
			local piece = region.piece
			for _, r in if piece then { piece.radius, piece.radius + BLEND } else {} do
				if touches(piece.x - P.center.x, piece.z - P.center.z, r) then
					return true
				end
			end
		end
		for _, lake in Outlands.lakes(planetId) do
			if touches(lake.at[1], lake.at[2], lake.r, true) then
				return true
			end
		end
		for _, stamp in Outlands.stamps(planetId) do
			local points = stamp.arch or stamp.tunnel or { stamp.ball or stamp.hall or stamp.shaft }
			for i, p in points do
				local q = points[i + 1] or p
				for part = 0, 1, 0.125 do
					if touches(p[1] + (q[1] - p[1]) * part, p[3] + (q[3] - p[3]) * part, stamp.r or stamp.width, true) then
						return true
					end
				end
			end
		end
		return false
	end
	local function looked(wx, wz)
		local key = `{wx // size} {wz // size}`
		if known[key] == nil then
			known[key] = look(wx, wz)
		end
		return known[key]
	end
	for cx = (P.center.x - reach) // size, (P.center.x + reach) // size do
		for cz = (P.center.z - reach) // size, (P.center.z + reach) // size do
			local slice = looked(cx * size, cz * size) and g.Ground.slice(planetId, cx * SLICE, cz * SLICE)
			if slice then
				g.terrain:WriteVoxels(roblox.Region3.new(slice.min, slice.max), VOXEL, slice.materials, slice.occupancy)
			end
		end
	end
	return g, looked
end

-- The ground round Crystal's lake only: all of a wide land takes long.
local function writtenAtLake(options)
	options = options or {}
	options.only, options.frame, options.keeps = { "crystal" }, 0.009, true
	local g, mark = load(options), Layout.planets.crystal.regions[3].landmark.pos
	local there = nil
	g.w.spawn(g.Ground.start)
	g.w.spawn(function()
		there = g.Ground.await(V3.new(mark.x, mark.y, mark.z), 60)
	end)
	while there == nil do
		g.w.advance(0.05)
	end
	assert(there)
	return g
end

return function(t)
	t.describe("The ground in the Terrain", function()
		for id, P in Layout.planets do
			t.it(`is the ground of Layout on {id}, without a hole`, function()
				local g, looked = written(id)
				local off, far, all, worst = 0, 0, 0, 0
				local reach = P.landRadius
				local step = if P.relief.at then 19 else 11
				for x = -reach, reach, step do
					for z = -reach, reach, step do
						-- the middle of a column: between them the engine's surface is straight, ours curved
						local wx, wz = (P.center.x + x) // VOXEL * VOXEL + 2, (P.center.z + z) // VOXEL * VOXEL + 2
						if not looked(wx, wz) then
							continue
						end
						local lx, lz = wx - P.center.x, wz - P.center.z
						local inside = P.relief.inside(lx, lz)
						local column = columnAt(g, wx, wz)
						if inside < -VOXEL then
							t.expect(column).toBeNil()
						elseif inside > VOXEL then
							local surface = column and surfaceOf(column)
							all += 1
							if not surface then
								off += 1
								continue
							end
							local error_ = math.abs(surface - (P.groundY + P.relief.height(lx, lz)))
							worst = math.max(worst, error_)
							if error_ > 0.05 then
								far += 1
							end
							if lx * lx + lz * lz < Relief.HEART ^ 2 then
								t.expect(surface).toBeCloseTo(P.groundY, 1e-6)
							end
						end
					end
				end
				t.expect(all > 5000).toBe(true)
				t.expect(off).toBe(0)
				t.expect({ far, worst < 0.05 }).toEqual({ 0, true })
			end)
		end

		t.it("leaves no gap in a steep wall of the wilds, 100 studs deep or at the rim", function()
			-- across x: a rift 60 and one 100 deep, and one that runs out over the edge
			local shared = wide({
				OutlandsFrozen = function(own)
					own.wilds.changes = {
						{ path = { { -900, -120 }, { -900, 120 } }, r = 14, edge = 33, add = -60 },
						{ path = { { 900, -120 }, { 900, 120 } }, r = 14, edge = 33, add = -100 },
						{ path = { { 40, 1250 }, { 40, 1600 } }, r = 14, edge = 33, add = -100 },
					}
				end,
			})
			local g, P = load({ shared = shared }), shared("Layout").planets.frozen
			local deepest = 0
			for _, area in { { -900, 0 }, { 900, 0 }, { 40, 1380 } } do
				local columns = {}
				local x0, z0 = (P.center.x + area[1]) // 128 - 1, (P.center.z + area[2]) // 128 - 1
				for cx = x0, x0 + 2 do
					for cz = z0, z0 + 2 do
						local slice = g.Ground.slice("frozen", cx * SLICE, cz * SLICE)
						for i, sheets in slice and slice.occupancy or {} do
							for k = 1, SLICE do
								local low, high = nil, nil
								for j, sheet in sheets do
									if sheet[k] > 0 then
										low, high = low or j, j
									end
								end
								if low then
									local y0 = slice.min.Y / VOXEL
									columns[`{cx * SLICE + i}:{cz * SLICE + k}`] = { y0 + low, y0 + high, cx * SLICE + i, cz * SLICE + k }
								end
							end
						end
					end
				end
				local gaps, pairs_ = 0, 0
				for _, column in columns do
					for _, to in { { 1, 0 }, { 0, 1 } } do
						local other = columns[`{column[3] + to[1]}:{column[4] + to[2]}`]
						if other then
							pairs_ += 1
							deepest = math.max(deepest, math.abs(other[2] - column[2]) * VOXEL)
							gaps += if other[2] < column[1] or column[2] < other[1] then 1 else 0
						end
					end
				end
				t.expect(pairs_ > 5000).toBe(true)
				t.expect(gaps).toBe(0)
			end
			t.expect(deepest > 16).toBe(true) -- steep enough to tell
		end)

		t.it("lays smooth ground under all that stands in a heartland", function()
			local bumpy = { Slate = true, Rock = true, Ice = true, Basalt = true, CrackedLava = true, Brick = true, WoodPlanks = true }
			for id, P in Layout.planets do
				for x = -240, 240, 24 do
					for z = -240, 240, 24 do
						if x * x + z * z < 240 * 240 then
							t.expect(bumpy[P.relief.material(x, z, 0)]).toBeNil()
						end
					end
				end
			end
		end)

		t.it("has water in the lake only, shallow enough to wade", function()
			local g, P = writtenAtLake(), Layout.planets.crystal
			local wet, deepest = 0, 0
			local area = Outlands.lakes("crystal")[1]
			local mx, mz = area.at[1] // 4 * 4 + 2, area.at[2] // 4 * 4 + 2
			for x = mx - 200, mx + 200, 4 do
				for z = mz - 200, mz + 200, 4 do
					for y, cell in columnAt(g, P.center.x + x, P.center.z + z) or {} do
						if cell[3] > 0 then
							wet += 1
							t.expect((x - area.at[1]) ^ 2 + (z - area.at[2]) ^ 2 < area.r ^ 2).toBe(true)
							deepest = math.max(deepest, area.level - P.relief.height(x, z))
							t.expect((y + cell[3]) * VOXEL <= P.groundY + area.level + 1e-6).toBe(true)
						end
					end
				end
			end
			t.expect(wet > 400).toBe(true)
			t.expect(deepest < 3).toBe(true)
		end)

		t.it("has no water on any planet that is deeper than 3 studs where one can walk in, and names its colour", function()
			local STEP, STEEPEST = 4, 1 -- studs between the places looked at; up or down per stud: more is a wall
			for id, P in Layout.planets do
				local water, lakes = Outlands.data(id).water, Outlands.lakes(id)
				t.expect(#lakes == 0 or (water ~= nil and #water.color == 3)).toBe(true) -- also for lakes of the wilds only
				for index, area in lakes do
					local n = math.ceil(area.r / STEP)
					local depth, inLake, reached, queue = {}, {}, {}, {}
					local wet, deepest = 0, 0
					for i = -n, n do
						for k = -n, n do
							local key = i * 10000 + k
							depth[key] = area.level - P.relief.height(area.at[1] + i * STEP, area.at[2] + k * STEP)
							inLake[key] = i * i + k * k < n * n
							if not inLake[key] or depth[key] <= 0 then -- beside the lake, high or low, there is no water
								reached[key] = true
								table.insert(queue, key)
							else
								wet += 1
							end
						end
					end
					while #queue > 0 do
						local key = table.remove(queue) :: number
						for _, side in { 10000, -10000, 1, -1 } do
							local to = key + side
							if inLake[to] and not reached[to] and math.abs(depth[to] - depth[key]) <= STEEPEST * STEP then
								reached[to] = true
								deepest = math.max(deepest, depth[to])
								table.insert(queue, to)
							end
						end
					end
					t.expect({ id, index, wet > 0, deepest <= 3 }).toEqual({ id, index, true, true })
				end
			end
		end)

		t.it("fills every lake of a slice, also where two meet", function()
			local data, P = Outlands.data("crystal"), Layout.planets.crystal
			local lake = data.water
			-- three areas in the slice of the lake's middle: two apart, the third over the first and higher
			local x, z = lake.areas[1].at[1], lake.areas[1].at[2] -- as the data say; there it really lies:
			local sx, sz = Outlands.shiftAt("crystal", x, z)
			data.water = { color = lake.color, areas = {
				{ at = { x - 24, z }, r = 14, level = -4 }, { at = { x + 24, z }, r = 14, level = -3 }, { at = { x - 34, z }, r = 14, level = -2 },
			} }
			local ok, problem = pcall(function()
				local g = writtenAtLake()
				local seen = { 0, 0, 0 }
				for dx = -60, 60, 4 do
					for dz = -20, 20, 4 do
						local level = nil
						local wx, wz = (P.center.x + sx + x + dx) // VOXEL * VOXEL + 2, (P.center.z + sz + z + dz) // VOXEL * VOXEL + 2 -- a column's middle
						local lx, lz = wx - P.center.x, wz - P.center.z
						for i, area in data.water.areas do
							if (lx - sx - area.at[1]) ^ 2 + (lz - sz - area.at[2]) ^ 2 < area.r ^ 2 and P.relief.height(lx, lz) < area.level then
								level = math.max(level or -99, area.level)
								seen[i] += 1
							end
						end
						if level then
							local top = -math.huge
							for y, cell in columnAt(g, wx, wz) do
								if cell[3] > 0 then
									top = math.max(top, (y + cell[3]) * VOXEL)
								end
							end
							t.expect(top).toBeCloseTo(P.groundY + level, 1e-6)
						end
					end
				end
				t.expect(seen[1] > 5 and seen[2] > 5 and seen[3] > 5).toBe(true)
			end)
			data.water = lake
			assert(ok, problem)
		end)

		t.it("does without the water where the engine cannot mix it with ground", function()
			local g = writtenAtLake({ noChannels = true })
			t.expect(#g.warnings > 0).toBe(true)
			local mark = Layout.planets.crystal.regions[3].landmark.pos
			t.expect(surfaceOf(columnAt(g, mark.x, mark.z)) ~= nil).toBe(true)
		end)

		t.it("keeps the rock below under every valley", function()
			for id, P in Layout.planets do
				local lowest = math.huge
				local balls, cylinders = load().Ground.body(id)
				if P.relief.at then -- a wide land has rock under its edge only
					t.expect(#cylinders).toBe(0)
					lowest = 0 -- what stands over the boulders: the next spec
				else
					for x = -480, 480, 6 do
						for z = -480, 480, 6 do
							lowest = math.min(lowest, P.relief.height(x, z))
						end
					end
				end
				local top, bottom = -math.huge, math.huge
				for _, b in balls do
					top, bottom = math.max(top, b[2] + b[4] - P.groundY), math.min(bottom, b[2] - b[4])
				end
				for _, c in cylinders do
					top = math.max(top, c[2] + c[5] / 2 - P.groundY)
				end
				t.expect(top < lowest - VOXEL).toBe(true)
				t.expect(bottom > 30).toBe(true) -- well above where a fall ends
			end
		end)

		t.it("keeps the boulders under the rim of a wide land below its ground, also where a rift goes through it, and on its crust", function()
			for id, P in Layout.planets do
				local data, relief = Outlands.data(id), P.relief
				if not relief.at then
					continue
				end
				local seed, out, loose = data.seed, {}, 0
				for other = 0, 5 do -- the engine's Random lays them elsewhere than the one here
					data.seed = seed + other
					local Ground = load().Ground
					local ok, balls = pcall(Ground.body, id)
					data.seed = seed
					assert(ok, balls)
					t.expect(#balls).toBe(Ground.rimBalls(id))
					for i, b in balls do
						local r, touches = b[4] + Ground.SKIN, false -- as large as the engine makes it
						for dx = -r, r, 3 do
							for dz = -r, r, 3 do
								local x, z = b[1] + dx - P.center.x, b[3] + dz - P.center.z
								local s = relief.inside(x, z)
								if dx * dx + dz * dz >= r * r or s <= 0 then
									continue
								end
								local top, h = b[2] - P.groundY + math.sqrt(r * r - dx * dx - dz * dz), relief.height(x, z, s)
								if top > h - 1 then
									table.insert(out, string.format("%s %d of seed +%d: %.0f studs out at %.0f, %.0f", id, i, other, top - h, x, z))
								end
								touches = touches or top > math.min(-(THIN + TAPER * math.min(s, 54)), h - 3 * VOXEL)
							end
						end
						loose += if touches then 0 else 1
					end
				end
				t.expect(table.concat(out, " | ", 1, math.min(#out, 5))).toBe("")
				t.expect({ id, loose }).toEqual({ id, 0 })
			end
		end)
	end)

	t.describe("The boulders under the rim", function()
		t.it("are looked for once a planet, with a pause after each: both Ground and PlanetBuilder ask for them", function()
			local Ground, pauses = load().Ground, 0
			local function pause()
				pauses += 1
			end
			for id, P in Layout.planets do
				pauses = 0
				local balls, cylinders = Ground.body(id, pause)
				t.expect(pauses).toBe(if P.relief.at then Ground.rimBalls(id) else 0)
				local again, others = Ground.body(id, pause)
				t.expect(again == balls and others == cylinders).toBe(true)
				t.expect(pauses).toBe(if P.relief.at then #balls else 0)
			end
		end)
	end)

	t.describe("Writing it when the server starts", function()
		t.it("writes every planet, in slices that leave the frames free", function()
			local g = load({ frame = 0.003, keeps = true, simple = true })
			g.w.spawn(g.Ground.start)
			t.expect(g.cleared).toBe(1)
			t.expect(g.writes < 6).toBe(true) -- then the next frame
			g.w.advance(60)
			t.expect(#g.w.errors).toBe(0)
			t.expect(#g.warnings).toBe(0)
			for id, P in Layout.planets do
				t.expect(g.Ground.isWritten(id)).toBe(true)
				local missing = 0
				for x = -P.landRadius, P.landRadius, 60 do
					for z = -P.landRadius, P.landRadius, 60 do
						if x * x + z * z < (P.landRadius - 8) ^ 2 and not columnAt(g, P.center.x + x, P.center.z + z) then
							missing += 1
						end
					end
				end
				t.expect(missing).toBe(0)
			end
			for id in Layout.planets do -- its own colours, not those of the engine
				for name in Outlands.data(id).colors do
					t.expect(g.colors[roblox.Enum.Material[name]] ~= nil).toBe(true)
				end
			end
		end)

		t.it("lets somebody who arrives wait for their planet, which then comes first", function()
			local g = load({ frame = 0.003, simple = true })
			g.w.spawn(g.Ground.start)
			local c = Layout.planets.celestial.center
			local since, waited = g.w.now, nil
			g.w.spawn(function()
				t.expect(g.Ground.await(V3.new(c.x + 100, c.y, c.z), 60)).toBe(true)
				waited = g.w.now - since
			end)
			t.expect(waited).toBeNil()
			local before = 0
			while not waited and before < 600 do
				before += 1
				g.w.advance(0.1)
			end
			for id in Layout.planets do -- before the one that was begun, and before the far side of its own planet
				t.expect(g.Ground.isWritten(id)).toBe(false)
			end
		end)

		t.it("does not hold up anybody for long, nor where there is nothing to wait for", function()
			local g = load({ frame = 0.003, simple = true })
			local function wait(at, limit)
				local since, took = g.w.now, nil
				g.w.spawn(function()
					g.Ground.await(at, limit)
					took = g.w.now - since
				end)
				return function()
					return took
				end
			end
			local far = Layout.planets.toxic.center
			t.expect(wait(V3.new(far.x, far.y, far.z), 5)()).toBe(0) -- nobody writes
			g.w.spawn(g.Ground.start)
			t.expect(wait(V3.new(0, 500, 0), 5)()).toBe(0) -- the station
			t.expect(wait(V3.new(1800, 500, 0), 5)()).toBe(0) -- open space
			local short = wait(V3.new(far.x, far.y, far.z), 0.05)
			g.w.advance(0.2)
			t.expect(short() ~= nil).toBe(true)
		end)

		local function around(id)
			local c = Layout.planets[id].center
			return function(region)
				return (region.CFrame.Position - V3.new(c.x, c.y, c.z)).Magnitude < 900
			end
		end
		local function awaited(g, id, limit)
			local c, box = Layout.planets[id].center, {}
			g.w.spawn(function()
				box.answer = g.Ground.await(V3.new(c.x, c.y, c.z), limit)
				box.at = g.w.now
			end)
			return box
		end

		t.it("tries a planet that fails again, after the others, and lets nobody go there before", function()
			local fails, here = 2, around("toxic")
			local g = load({ only = { "toxic", "frozen" }, frame = 0.003, simple = true, breaks = function(region)
				if here(region) and fails > 0 then
					fails -= 1
					return true
				end
				return false
			end })
			g.w.spawn(g.Ground.start)
			local early = awaited(g, "toxic", 0.5)
			g.w.advance(0.6)
			t.expect(early.answer).toBe(false)
			t.expect(g.Ground.isWritten("toxic")).toBe(false)
			local box = awaited(g, "toxic", 60)
			g.w.advance(60)
			t.expect(box.answer).toBe(true)
			t.expect(g.Ground.isWritten("toxic") and g.Ground.isWritten("frozen")).toBe(true)
			t.expect(#g.warnings).toBe(2)
			t.expect(string.find(g.warnings[1], "could not write toxic", 1, true) ~= nil).toBe(true)
			t.expect(g.writes > 60).toBe(true) -- all of it once more
		end)

		t.it("gives a planet up after a few times: the others stand, and nobody waits long for this one", function()
			local g = load({ only = { "toxic", "frozen" }, frame = 0.003, simple = true, breaks = around("toxic") })
			g.w.spawn(g.Ground.start)
			g.w.advance(120)
			t.expect(#g.w.errors).toBe(0)
			t.expect(g.Ground.isWritten("frozen")).toBe(true)
			t.expect(g.Ground.isWritten("toxic")).toBe(false)
			t.expect(#g.warnings).toBe(5)
			t.expect(string.find(g.warnings[5], "gives up", 1, true) ~= nil).toBe(true)
			local box, now = awaited(g, "toxic", 8), g.w.now
			t.expect({ box.answer, box.at }).toEqual({ false, now })
		end)

		t.it("stops in the middle of a planet for one somebody travels to", function()
			local three = { "volcanic", "frozen", "toxic" }
			local g = load({ only = three, frame = 0.003, simple = true })
			g.w.spawn(g.Ground.start)
			g.w.advance(0.1) -- far from done with the first
			local box = awaited(g, "toxic", 60)
			for _ = 1, 600 do
				g.w.advance(0.1)
				if box.at then
					break
				end
			end
			t.expect(box.answer).toBe(true)
			for _, id in three do
				t.expect(g.Ground.isWritten(id)).toBe(false)
			end
			g.w.advance(120)
			for _, id in three do
				t.expect(g.Ground.isWritten(id)).toBe(true)
			end
		end)

		t.it("writes from the place of arrival outward, and what is dug there with it", function()
			local g, P = load({ only = { "crystal" }, frame = 0.009, keeps = true }), Layout.planets.crystal
			g.w.spawn(g.Ground.start)
			local goal, answer = P.regions[1].pads[1].pos, nil
			g.w.spawn(function()
				answer = g.Ground.await(V3.new(goal.x, goal.y, goal.z), 60)
			end)
			t.expect(answer).toBeNil()
			while answer == nil do
				g.w.advance(0.05)
			end
			t.expect(answer).toBe(true)
			local writes = g.writes
			for dx = -320, 320, 40 do
				for dz = -320, 320, 40 do
					if P.relief.inside(goal.x + dx - P.center.x, goal.z + dz - P.center.z) > 8 then
						t.expect(columnAt(g, goal.x + dx, goal.z + dz) ~= nil).toBe(true)
					end
				end
			end
			t.expect(#g.fills >= #Outlands.data("crystal").stamps / 4).toBe(true) -- the stamps of this region
			t.expect(writes < 110).toBe(true) -- of more than 400 slices
			t.expect(g.Ground.isWritten("crystal")).toBe(false)
		end)

		t.it("lets three players on their way to three planets all arrive, before any planet is finished", function()
			local ids = { "crystal", "frozen", "toxic" }
			local g = load({ shared = wide(), only = ids, frame = 0.02, simple = true })
			g.w.spawn(g.Ground.start)
			local boxes = {}
			for i, id in ids do
				local pad, box = g.layout.planets[id].pad.pos, {}
				boxes[i] = box
				g.w.spawn(function()
					box.answer = g.Ground.await(V3.new(pad.x, pad.y, pad.z), 60)
				end)
			end
			local function open()
				for _, box in boxes do
					if box.answer == nil then
						return true
					end
				end
				return false
			end
			for _ = 1, 1200 do
				if not open() then
					break
				end
				g.w.advance(0.05)
			end
			for i, id in ids do
				t.expect(boxes[i].answer).toBe(true)
				t.expect(g.Ground.isWritten(id)).toBe(false)
			end
			g.w.advance(240) -- and then all of them, the first one first
			for _, id in ids do
				t.expect(g.Ground.isWritten(id)).toBe(true)
			end
		end)

		t.it("makes every stamp, also after the engine has failed in one", function()
			local whole = load({ only = { "crystal" }, frame = 0.003, simple = true })
			whole.w.spawn(whole.Ground.start)
			whole.w.advance(60)
			local calls = 0
			local g = load({ only = { "crystal" }, frame = 0.003, simple = true, fillBreaks = function()
				calls += 1
				return calls == 3
			end })
			g.w.spawn(g.Ground.start)
			while #g.warnings == 0 do
				g.w.advance(0.05)
			end
			t.expect(g.Ground.isWritten("crystal")).toBe(false)
			g.w.advance(90)
			t.expect(g.Ground.isWritten("crystal")).toBe(true)
			local function count(list)
				local seen, n = {}, 0
				for _, fill in list do
					local key = fill[1]
					for k = 2, #fill do
						key ..= " " .. tostring(fill[k])
					end
					n += if seen[key] then 0 else 1
					seen[key] = true
				end
				return n
			end
			t.expect(count(g.fills)).toBe(count(whole.fills))
		end)

		t.it("keeps ahead of somebody who flies off from the pad at once at 242 studs a second", function()
			local root = { Position = V3.new(), AssemblyLinearVelocity = V3.new() }
			local player = { Character = { FindFirstChild = function() return root end } }
			local shared = wide()
			-- here a slice a frame, so 450 in 7.5 seconds; in Studio they took 12: the flight is as much faster
			local g = load({ shared = shared, only = { "crystal", "frozen" }, frame = 0.0125, simple = true, keeps = true, players = { player } })
			local P = g.layout.planets.frozen
			local pad = P.pad.pos
			g.w.spawn(g.Ground.start)
			local arrived = false
			g.w.spawn(function()
				arrived = g.Ground.await(V3.new(pad.x, pad.y, pad.z), 60)
			end)
			while not arrived do
				g.w.advance(0.05)
			end
			local dx, dz = pad.x - P.center.x, pad.z - P.center.z
			local long = math.sqrt(dx * dx + dz * dz)
			local way = V3.new(-dx / long, 0, -dz / long) -- over the middle to the other side
			root.AssemblyLinearVelocity = way * 242
			local missing, flown = 0, 0
			while flown < 2 * P.landRadius - 500 do
				root.Position = V3.new(pad.x, pad.y + 60, pad.z) + way * flown
				g.w.advance(0.0625)
				flown += 24.2
				local ahead = root.Position + way * 200
				if P.relief.inside(ahead.X - P.center.x, ahead.Z - P.center.z) > 8 and not columnAt(g, ahead.X, ahead.Z) then
					missing += 1
				end
			end
			t.expect(g.Ground.isWritten("frozen")).toBe(false) -- else this says nothing
			t.expect(missing).toBe(0)
		end)

		t.it("drops a stamp that fails every time, not the planet", function()
			local g = load({ only = { "crystal", "frozen" }, frame = 0.003, simple = true, keeps = true, fillBreaks = function(name)
				return name == "FillBall"
			end })
			local P = Layout.planets.crystal
			g.w.spawn(g.Ground.start)
			local slices = 0
			for _ = 1, 400 do -- all the ground is there long before the last try
				g.w.advance(0.05)
			end
			for _, row in g.slices do
				for _ in row do
					slices += 1
				end
			end
			local size, reach = SLICE * VOXEL, P.relief.outermost
			local across = (P.center.x + reach) // size - (P.center.x - reach) // size + 1
			local along = (P.center.z + reach) // size - (P.center.z - reach) // size + 1
			t.expect(slices >= across * along).toBe(true)
			g.w.advance(120)
			t.expect(g.Ground.isWritten("crystal") and g.Ground.isWritten("frozen")).toBe(true)
			local mark = P.pad.pos
			t.expect(g.Ground.stands(V3.new(mark.x, mark.y, mark.z))).toBe(true)
			local other = false -- what is dug with the other shapes is dug all the same
			for _, fill in g.fills do
				other = other or fill[1] ~= "FillBall"
			end
			t.expect(other).toBe(true)
		end)

		t.it("takes turns between the planets that somebody flies over", function()
			local ids, players, roots = { "crystal", "volcanic", "frozen", "toxic", "celestial" }, {}, {}
			for i in ids do
				local root = { Position = V3.new(0, 500, 0), AssemblyLinearVelocity = V3.new() }
				roots[i] = root
				players[i] = { Character = { FindFirstChild = function() return root end } }
			end
			local g = load({ shared = wide(), only = ids, frame = 0.0125, simple = true, keeps = true, players = players })
			g.w.spawn(g.Ground.start)
			local missing, arrived, ways = {}, 0, {}
			for i, id in ids do
				local P = g.layout.planets[id]
				local pad = P.pad.pos
				local to = V3.new(P.center.x - pad.x, 0, P.center.z - pad.z)
				ways[i], missing[i] = to.Unit, 0
				g.w.spawn(function()
					g.Ground.await(V3.new(pad.x, pad.y, pad.z), 60)
					arrived += 1
				end)
			end
			while arrived < #ids do
				g.w.advance(0.05)
			end
			for flown = 0, 2400, 24.2 do
				for i, id in ids do
					local P = g.layout.planets[id]
					local pad = P.pad.pos
					roots[i].AssemblyLinearVelocity = ways[i] * 242
					roots[i].Position = V3.new(pad.x, pad.y + 60, pad.z) + ways[i] * flown
					local at = roots[i].Position + ways[i] * 100
					missing[i] += if P.relief.inside(at.X - P.center.x, at.Z - P.center.z) > 8 and not columnAt(g, at.X, at.Z) then 1 else 0
				end
				g.w.advance(0.1)
			end
			table.sort(missing)
			t.expect(missing[5] - missing[1] <= 5).toBe(true) -- of 100 places; nobody's planet comes last
		end)

		t.it("writes for somebody who arrives first, however many fly over the other planets", function()
			local over, goal = { "crystal", "volcanic", "frozen", "toxic" }, "celestial"
			-- the seconds until there is ground to arrive on, while `flyers` cross each of the others
			local function wait(flyers: number): number
				local players, flights = {}, {}
				local g = load({ shared = wide(), only = { "crystal", "volcanic", "frozen", "toxic", goal }, frame = 0.0125, simple = true, players = players })
				g.w.spawn(g.Ground.start)
				for n = 1, flyers do
					for _, id in over do
						local P, root = g.layout.planets[id], { Position = V3.new(), AssemblyLinearVelocity = V3.new() }
						local a = n / flyers * math.pi
						table.insert(players, { Character = { FindFirstChild = function() return root end } })
						table.insert(flights, { root = root, from = V3.new(P.center.x, P.groundY + 60, P.center.z), way = V3.new(math.cos(a), 0, math.sin(a)) })
					end
				end
				local flown, waited, there = -1200, 0, nil
				local function on()
					flown += 24.2
					for _, flight in flights do
						flight.root.Position, flight.root.AssemblyLinearVelocity = flight.from + flight.way * flown, flight.way * 242
					end
					g.w.advance(0.1)
				end
				for _ = 1, 10 do
					on()
				end
				local pad = g.layout.planets[goal].pad.pos
				g.w.spawn(function()
					there = g.Ground.await(V3.new(pad.x, pad.y, pad.z), 60)
				end)
				while there == nil do
					on()
					waited += 0.1
				end
				t.expect(there).toBe(true)
				return waited
			end
			t.expect(wait(2) - wait(0) <= 1).toBe(true)
		end)

		t.it("asks for a pause many times within a slice", function()
			local g, P, n = load(), Layout.planets.crystal, 0
			g.Ground.slice("crystal", P.center.x // 128 * SLICE, 0, function()
				n += 1
			end)
			t.expect(n >= SLICE).toBe(true)
		end)
	end)
end

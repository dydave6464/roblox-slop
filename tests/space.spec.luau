local FlightRules = require("../src/shared/FlightRules")
local Layout = require("../src/shared/Layout")
local Space = require("../src/shared/Space")

local KINDS = { drift_chest = true, star_ore = true, lost_beacon = true, slipstream_ring = true }

local function flat(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Every cell around the station as far as the farthest planet that is there.
local function allCells(fn)
	for cx = -18, 13 do
		for cz = -23, 28 do
			fn(cx, cz, Space.finds(cx, cz))
		end
	end
end

return function(t)
	t.describe("Space cells", function()
		t.it("are 1000 studs in x and z", function()
			t.expect(Space.CELL).toBe(1000)
			t.expect({ Space.cellOf({ x = 1500, y = 9000, z = -1 }) }).toEqual({ 1, -1 })
			t.expect({ Space.cellOf({ x = 0, y = 500, z = 999.9 }) }).toEqual({ 0, 0 })
		end)
		t.it("are active within reach of any position", function()
			local cells = Space.activeCells({ { x = 500, y = 500, z = 500 }, { x = 10500, y = 500, z = 500 } }, 600)
			t.expect(cells["0:0"]).toEqual({ 0, 0 })
			t.expect(cells["1:0"]).toEqual({ 1, 0 })
			t.expect(cells["10:0"]).toEqual({ 10, 0 })
			t.expect(cells["1:1"]).toBeNil() -- its corner is 707 studs away
			t.expect(cells["5:0"]).toBeNil()
			t.expect(Space.activeCells({}, 2000)).toEqual({})
			t.expect(Space.activeCells({ { x = 0 / 0, y = 0, z = 0 }, { x = math.huge, y = 0, z = 0 } }, 2000)).toEqual({})
		end)
		t.it("ignore positions no player can be at", function()
			-- from about 9e18 a cell number plus one is the same number, so a loop would never end
			for _, bad in { 1e20, -1e20, 9.3e18, 1e300, 1000001, -1000001, 0 / 0, math.huge, -math.huge } do
				t.expect(Space.activeCells({ { x = bad, y = 0, z = 0 } }, 2000)).toEqual({})
				t.expect(Space.activeCells({ { x = 0, y = 0, z = bad } }, 2000)).toEqual({})
				t.expect(Space.isOpen({ x = bad, y = 0, z = 0 })).toBe(false)
				t.expect(Space.isOpen({ x = 0, y = 0, z = bad })).toBe(false)
			end
			for _, bad in { 1e20, -1e20, 0 / 0, math.huge, -math.huge } do
				t.expect(Space.finds(bad, 0)).toEqual({})
				t.expect(Space.finds(0, bad)).toEqual({})
			end
			-- one bad position does not hide the others
			local cells = Space.activeCells({ { x = 1e20, y = 0, z = 0 }, { x = 500, y = 0, z = 500 } }, 100)
			t.expect(cells).toEqual({ ["0:0"] = { 0, 0 } })
			t.expect(Space.activeCells({ { x = 999500, y = 0, z = 500 } }, 100)).toEqual({ ["999:0"] = { 999, 0 } })
		end)
		t.it("stay few for any reach", function()
			local here = { { x = 500, y = 0, z = 500 } }
			for _, reach in { 1e6, 1e20, math.huge } do
				local n = 0
				for _ in Space.activeCells(here, reach) do
					n += 1
				end
				t.expect(n > 0 and n <= 121).toBe(true)
			end
			for _, reach in { -1, -1e20, -math.huge, 0 / 0 } do
				t.expect(Space.activeCells(here, reach)).toEqual({})
			end
		end)
	end)

	t.describe("Space generator", function()
		t.it("gives unrelated numbers in [0, 1) for neighbouring seeds", function()
			for _, first in { function(i) return Space.generator(i, 7001) end, function(i) return Space.generator(7001, i) end } do
				local counts = table.create(10, 0)
				local steps = {}
				local last = 0
				for i = -1000, 999 do
					local n = first(i)()
					t.expect(n >= 0 and n < 1).toBe(true)
					counts[math.floor(n * 10) + 1] += 1
					steps[math.floor(((n - last) % 1) * 10)] = true
					last = n
				end
				for tenth = 1, 10 do
					t.expect(math.abs(counts[tenth] - 200) < 60).toBe(true)
					t.expect(steps[tenth - 1]).toBe(true) -- a linear seed always steps by the same amount
				end
			end
		end)
	end)

	t.describe("Space finds", function()
		t.it("are the same on every call", function()
			local total = 0
			allCells(function(cx, cz, finds)
				t.expect(Space.finds(cx, cz)).toEqual(finds)
				total += #finds
			end)
			t.expect(total > 100).toBe(true)
		end)
		t.it("are few, well formed, at a flyable height and away from places", function()
			local ids, kinds = {}, {}
			local worst = 0
			allCells(function(cx, cz, finds)
				worst = math.max(worst, #finds)
				for _, f in finds do
					t.expect(KINDS[f.kind]).toBe(true)
					kinds[f.kind] = true
					t.expect(ids[f.id]).toBeNil()
					ids[f.id] = true
					t.expect({ Space.cellOf(f.pos) }).toEqual({ cx, cz })
					t.expect(f.pos.y >= 350 and f.pos.y <= 1100).toBe(true)
					t.expect(f.facing.x ^ 2 + f.facing.z ^ 2).toBeCloseTo(1, 0.001)
					t.expect(flat(f.pos, Layout.station.center) > 620).toBe(true)
					t.expect(FlightRules.inOpenSpace(f.pos.x, f.pos.z)).toBe(true)
					for _, place in Layout.places do
						t.expect(flat(f.pos, place.center) > place.radius + 400).toBe(true)
					end
				end
			end)
			t.expect(worst <= 3).toBe(true)
			for kind in KINDS do
				t.expect(kinds[kind]).toBe(true)
			end
		end)
			t.it("do not lie inside one another", function()
			for cx = -33, 33 do
				for cz = -33, 33 do
					local finds = Space.finds(cx, cz)
					for i, a in finds do
						for j = i + 1, #finds do
							local b = finds[j]
							t.expect(flat(a.pos, b.pos) >= 120 or math.abs(a.pos.y - b.pos.y) >= 120).toBe(true)
						end
					end
				end
			end
		end)
		t.it("are never more than 3 in a cell, those of a route first", function()
			local f = { kind = "star_ore", pos = { x = -8500, y = 500, z = -8500 }, facing = { x = 1, z = 0 } }
			local most = 0
			for cx = -14, 13 do
				for cz = -14, 13 do
					for n = 0, 5 do
						local finds = Space.fillCell(cx, cz, table.create(n, f))
						t.expect(#finds >= math.min(n, 3) and #finds <= 3).toBe(true)
						for i = 1, math.min(n, 3) do
							t.expect(finds[i].pos).toEqual(f.pos)
						end
						most = math.max(most, #finds)
					end
				end
			end
			t.expect(most).toBe(3)
		end)
		local strayRings = 0 -- rings near a route that the cell placed, not the route
	for planetId, P in Layout.planets do
			t.it(`has a find every 30 seconds along the way to {planetId}, rings pointing along it`, function()
				local length = flat(P.center, Layout.station.center)
				local ux, uz = P.center.x / length, P.center.z / length
				local along = { 0, length - Layout.places[planetId].radius } -- to its edge
				allCells(function(_, _, finds)
					for _, f in finds do
						local d = f.pos.x * ux + f.pos.z * uz
						local side = math.abs(f.pos.x * uz - f.pos.z * ux)
						local off = math.sqrt(side ^ 2 + (f.pos.y - 500) ^ 2) -- the flight line is at 500
						if d >= 0 and d <= length and off <= 250 then
							table.insert(along, d)
						end
						-- at any height, also a ring that is not one of the route's own
						if d >= 0 and d <= length and side <= 250 and f.kind == "slipstream_ring" then
							t.expect(f.facing.x * ux + f.facing.z * uz).toBeCloseTo(1, 0.001)
							strayRings += if math.abs(f.pos.y - 500) > 60 then 1 else 0
						end
					end
				end)
				table.sort(along)
				t.expect(#along > 2).toBe(true)
				for i = 2, #along do
					t.expect(along[i] - along[i - 1] <= 30 * Layout.places[planetId].speed).toBe(true)
				end
			end)
		end
		t.it("bring a new player a ring and a chest near the way in the first 25 seconds", function()
			local crystal = Layout.places.crystal
			local seen = {}
			allCells(function(_, _, finds)
				for _, f in finds do
					local off = math.sqrt(f.pos.z ^ 2 + (f.pos.y - 500) ^ 2) -- the way leads along +x at 500
					if f.pos.x > 0 and f.pos.x <= 25 * crystal.speed and off <= 130 then
						seen[f.kind] = true
					end
				end
			end)
			t.expect(crystal.center.z).toBeCloseTo(0, 1e-6)
			t.expect(seen.drift_chest and seen.slipstream_ring).toBe(true)
		end)
		t.it("have a Lost Beacon in the middle of every route longer than 6000 studs", function()
			local long = 0
			for planetId, P in Layout.planets do
				local length = flat(P.center, Layout.station.center)
				if length <= 6000 then
					continue
				end
				long += 1
				local ux, uz = P.center.x / length, P.center.z / length
				local beacons = 0
				allCells(function(_, _, finds)
					for _, f in finds do
						local share = (f.pos.x * ux + f.pos.z * uz) / length
						local side = math.abs(f.pos.x * uz - f.pos.z * ux)
						if f.kind == "lost_beacon" and share >= 0.45 and share <= 0.55 and side <= 150 and math.abs(f.pos.y - 500) <= 60 then
							beacons += 1
							t.expect(f.facing.x * ux + f.facing.z * uz).toBeCloseTo(1, 0.001)
						end
					end
				end)
				t.expect(beacons >= 1).toBe(true) -- chance may put another near it
			end
			t.expect(long > 0).toBe(true)
		end)
		t.it("includes a stray ring near a route, or the check of its direction checks nothing", function()
			t.expect(strayRings > 0).toBe(true)
		end)
	end)
end

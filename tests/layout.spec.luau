local Layout = require("../src/shared/Layout")
local PlanetLooks = require("../src/shared/PlanetLooks")

local function dist(a, b)
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function count(tbl)
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

-- Widest free path (in studs) from a spot's way in to its chest, over a grid in the spot's own
-- frame, with nodes, fixed props and walls as obstacles. Nothing is mined on the way.
local function pathWidth(spot)
	local shape = spot.shape
	local obst = {}
	for _, n in spot.nodes do
		table.insert(obst, { n.a, n.b, Layout.nodeRadius[n.tier] })
	end
	for _, f in shape.fixed do
		table.insert(obst, f)
	end
	local lim = 22
	local function clearance(a, b)
		local c = math.huge
		for _, o in obst do
			c = math.min(c, math.sqrt((a - o[1]) ^ 2 + (b - o[2]) ^ 2) - o[3])
		end
		if shape.halfA then
			c = math.min(c, shape.halfA - math.abs(a), b - shape.bMin, shape.bMax - b)
		else
			c = math.min(c, lim - math.sqrt(a * a + b * b))
		end
		return c
	end
	local step = 0.5
	local function reach(minClear)
		local key = function(i, j)
			return i * 1000 + j
		end
		local si, sj = math.floor(shape.door[1] / step + 0.5), math.floor(shape.door[2] / step + 0.5)
		if shape.halfA then
			sj = math.floor((shape.bMin + minClear + 0.25) / step + 0.5) -- just inside the front wall
		end
		local ci, cj = spot.chestAB[1], spot.chestAB[2]
		local seen = { [key(si, sj)] = true }
		local queue, head = { { si, sj } }, 1
		while head <= #queue do
			local c = queue[head]
			head += 1
			local a, b = c[1] * step, c[2] * step
			if math.sqrt((a - ci) ^ 2 + (b - cj) ^ 2) <= 4 then
				return true
			end
			for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local ni, nj = c[1] + d[1], c[2] + d[2]
				local k = key(ni, nj)
				if not seen[k] and clearance(ni * step, nj * step) >= minClear then
					seen[k] = true
					table.insert(queue, { ni, nj })
				end
			end
		end
		return false
	end
	local best = 0
	for w = 2, 16, 0.5 do
		if reach(w / 2) then
			best = w
		else
			break
		end
	end
	return best
end

return function(t)
	t.describe("Layout planets", function()
		for planetId, P in Layout.planets do
			t.it(`{planetId} has enough nodes and three hidden spots`, function()
				t.expect(#P.nodes.common >= 30).toBe(true)
				t.expect(#P.nodes.uncommon >= 14).toBe(true)
				t.expect(#P.nodes.special >= 6).toBe(true)
				t.expect(#P.nodes.energy >= 9).toBe(true)
				t.expect(count(P.spots)).toBe(3)
			end)

			t.it(`{planetId} is its table distance from the station, at ground height 500`, function()
				local place = Layout.places[planetId]
				t.expect(dist(P.center, Layout.station.center)).toBeCloseTo(place.minutes * 60 * place.speed * Layout.SPACE_SCALE + place.radius - 500, 1)
				t.expect(P.groundY).toBe(500)
				t.expect(P.center).toEqual(place.center)
			end)

			t.it(`{planetId} keeps every node inside the landmass`, function()
				for tier, list in P.nodes do
					for _, p in list do
						t.expect(dist(p, P.center) < P.heartRadius - 5).toBe(true)
					end
				end
				for _, spot in P.spots do
					for _, n in spot.nodes do
						t.expect(dist(n.pos, P.center) < P.heartRadius - 5).toBe(true)
					end
					t.expect(dist(spot.chest, P.center) < P.heartRadius - 5).toBe(true)
				end
			end)

			t.it(`{planetId} hidden spot contents do not overlap and stay inside their walls`, function()
				for _, spot in P.spots do
					local shape = spot.shape
					for i, n in spot.nodes do
						local r = Layout.nodeRadius[n.tier]
						t.expect(dist(n.pos, spot.chest) >= r + 2.5).toBe(true)
						for j = i + 1, #spot.nodes do
							local m = spot.nodes[j]
							t.expect(dist(n.pos, m.pos) >= r + Layout.nodeRadius[m.tier] + 0.5).toBe(true)
						end
						if shape.halfA then
							t.expect(math.abs(n.a) + r <= shape.halfA + 0.1).toBe(true)
							t.expect(n.b - r >= shape.bMin - 0.1).toBe(true)
							t.expect(n.b + r <= shape.bMax + 0.1).toBe(true)
						end
					end
				end
			end)

			t.it(`{planetId} has a 5 stud wide path from the way in to the chest`, function()
				for spotId, spot in P.spots do
					t.expect(pathWidth(spot) >= 5).toBe(true)
				end
			end)
		end
	end)

	t.describe("Layout gates", function()
		t.it("points real gates at their planet", function()
			for _, g in Layout.station.gates do
				local P = Layout.planets[g.planetId]
				t.expect(g.soon).toBe(P == nil)
				if P then
					local want = math.deg(math.atan2(P.center.z - Layout.station.center.z, P.center.x - Layout.station.center.x))
					t.expect(g.angle).toBeCloseTo(want, 0.001)
				end
			end
		end)
	end)

	-- id, minutes, assumed speed, studs, sketch direction (x, z), later
	local TABLE = {
		{ "star_arena", 0.65, 60, 2340, 0.515, -0.857 },
		{ "hollow_moon", 0.75, 60, 2700, -0.53, -0.85 },
		{ "crystal", 1, 60, 3600, 1, 0 },
		{ "wingfall_graveyard", 1.5, 70, 6300, 0.15, 0.99 },
		{ "whisper_nebula", 2, 75, 9000, -0.99, 0.15 },
		{ "long_silence", 2.5, 75, 11250, 0.85, -0.52 },
		{ "volcanic", 3, 75, 13500, -0.6, 0.8 },
		{ "frozen", 3.5, 85, 17850, -0.866, -0.5 },
		{ "stopped_station", 3.5, 85, 17850, 0.94, 0.35, true },
		{ "toxic", 4, 92, 22080, 0.087, -0.996 },
		{ "rifts_edge", 4.5, 95, 25650, -0.88, 0.47, true },
		{ "celestial", 5, 100, 30000, 0.4, 0.92 },
	}

	t.describe("Layout places", function()
		t.it("uses the full scale", function()
			t.expect(Layout.SPACE_SCALE).toBe(1)
		end)
		t.it("has exactly the places of the design", function()
			t.expect(count(Layout.places)).toBe(#TABLE)
			t.expect(Layout.placeOrder).toEqual({ "crystal", "volcanic", "frozen", "toxic", "celestial", "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence", "star_arena" })
		end)
		for _, row in TABLE do
			t.it(`{row[1]} has its distance, direction and height`, function()
				local place = Layout.places[row[1]]
				t.expect(place.id).toBe(row[1])
				t.expect(place.minutes).toBe(row[2])
				t.expect(place.speed).toBe(row[3])
				t.expect(place.soon).toBe(row[7] == true)
				local d = dist(place.center, Layout.station.center)
				-- the middle of a wide planet lies further out, so that its edge does not come nearer
				local further = if place.kind == "planet" then place.radius - 500 else 0
				t.expect(d).toBeCloseTo(row[4] * Layout.SPACE_SCALE + further, 1)
				local len = math.sqrt(row[5] ^ 2 + row[6] ^ 2)
				t.expect(place.center.x / d).toBeCloseTo(row[5] / len, 0.001)
				t.expect(place.center.z / d).toBeCloseTo(row[6] / len, 0.001)
				t.expect(place.center.y >= 350 and place.center.y <= 1100).toBe(true)
				if place.kind == "planet" then
					t.expect(place.center.y).toBe(500)
				end
				t.expect(place.radius > 0 and #place.color == 3 and #place.name > 0).toBe(true)
			end)
		end
		t.it("keeps places 1500 studs apart, edge to edge", function()
			for a, p in Layout.places do
				for b, q in Layout.places do
					if a ~= b then
						t.expect(dist(p.center, q.center) - p.radius - q.radius >= 1500).toBe(true)
					end
				end
			end
		end)
		t.it("has the Star Arena near the station, clear of every way to a gate", function()
			local place, arena = Layout.places.star_arena, Layout.starArena
			t.expect(arena.center).toEqual(place.center)
			t.expect(arena.floorY).toBe(place.center.y)
			t.expect(arena.radius).toBe(100)
			t.expect(place.kind).toBe("arena")
			t.expect(arena.far.x ^ 2 + arena.far.z ^ 2).toBeCloseTo(1, 1e-6)
			local seconds = (dist(place.center, Layout.station.center) - arena.radius) / 60
			t.expect(seconds >= 25 and seconds <= 40).toBe(true)
			for _, planet in Layout.planets do
				local x, z = planet.center.x, planet.center.z
				local length = math.sqrt(x * x + z * z)
				local along = (place.center.x * x + place.center.z * z) / length
				local beside = math.abs(place.center.x * z - place.center.z * x) / length
				t.expect(along < 0 or beside > place.radius + 400).toBe(true)
			end
		end)
		t.it("has all five planets of the design, none of their gates coming soon", function()
			t.expect(count(Layout.planets)).toBe(5)
			for _, g in Layout.station.gates do
				t.expect(g.soon).toBe(false)
			end
		end)
		t.it("names the place near a position", function()
			local crystal = Layout.places.crystal
			t.expect(Layout.placeNear(Layout.station.spawn, 0)).toBe("station")
			t.expect(Layout.placeNear(Layout.planets.volcanic.pad.pos, 0)).toBe("volcanic")
			t.expect(Layout.placeNear({ x = crystal.center.x + crystal.radius + 350, y = 500, z = 0 }, 400)).toBe("crystal")
			t.expect(Layout.placeNear({ x = crystal.center.x + crystal.radius + 350, y = 500, z = 0 }, 300)).toBeNil()
			-- flat: falling off a planet stays near it
			t.expect(Layout.placeNear({ x = crystal.center.x, y = -1500, z = 0 }, 0)).toBe("crystal")
			t.expect(Layout.placeNear({ x = 1800, y = 500, z = 0 }, 400)).toBeNil()
			for _, bad in { 1e20, -1e20, 1e300, 0 / 0, math.huge, -math.huge } do
				t.expect(Layout.placeNear({ x = bad, y = 500, z = 0 }, 400)).toBeNil()
				t.expect(Layout.placeNear({ x = 0, y = 500, z = bad }, 400)).toBeNil()
			end
		end)
		t.it("keeps the approved rock colours of the planets", function()
			local crystal, volcanic = PlanetLooks.of("crystal"), PlanetLooks.of("volcanic")
			t.expect({ crystal.rock, crystal.under }).toEqual({ { 76, 70, 98 }, { 60, 56, 82 } })
			t.expect({ volcanic.rock, volcanic.under }).toEqual({ { 74, 67, 74 }, { 52, 46, 52 } })
		end)
		t.it("moves the sign of a gate out from behind a shop", function()
			for _, gate in Layout.station.gates do
				local shift = gate.signShift
				if gate.planetId == "volcanic" or gate.planetId == "celestial" then
					-- the Wing Laboratory and the Pickaxe Shop stand 12 degrees before them
					t.expect(shift.side > 0 and shift.up > 0).toBe(true)
				else
					t.expect(shift).toEqual({ side = 0, up = 0 })
				end
			end
		end)
		t.it("puts a return portal beside each landing pad", function()
			for planetId, P in Layout.planets do
				local portal = Layout.returnPortal(planetId)
				t.expect(dist(portal.pos, P.pad.pos)).toBeCloseTo(24, 0.001)
				t.expect(portal.pos.y).toBe(P.groundY)
				t.expect(dist(portal.pos, P.center) < P.heartRadius - 5).toBe(true)
				t.expect(portal.facing.x * (P.pad.pos.x - portal.pos.x) + portal.facing.z * (P.pad.pos.z - portal.pos.z)).toBeCloseTo(24, 0.001)
				t.expect(Layout.isClear(planetId, portal.pos.x, portal.pos.z, 1)).toBe(false)
			end
			t.expect(Layout.returnPortal("stopped_station")).toBeNil()
		end)
	end)
end

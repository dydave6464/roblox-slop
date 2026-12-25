-- All five planets as wide lands, by their data alone: everything that counts from their radius still fits.
local wide = require("./helpers/wide")()

local Now = require("../src/shared/Layout")
local Layout = wide("Layout")
local FlightRules = wide("FlightRules")
local MapView = wide("MapView")
local Space = wide("Space")

local MARGIN = FlightRules.OPEN_MARGIN

local function flat(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end
local STATION = Layout.station.center

return function(t)
	t.describe("Five wide planets", function()
		t.it("are all wide here", function()
			for _, P in Layout.planets do
				t.expect(P.landRadius).toBe(1500)
				t.expect(P.wilds ~= nil).toBe(true)
			end
		end)

		t.it("lie apart from each other and from every other place, with open space between them", function()
			for id, place in Layout.places do
				t.expect(flat(place.center, STATION) - place.radius - 220 > 2 * MARGIN).toBe(true)
				for other, one in Layout.places do
					if other ~= id then
						t.expect(flat(place.center, one.center) - place.radius - one.radius > 2 * MARGIN).toBe(true)
					end
				end
			end
		end)

		t.it("lie in the direction in which they lay, their edge no nearer to the station and no further", function()
			for id in Layout.planets do
				local a, b = Now.places[id], Layout.places[id]
				t.expect(math.abs((flat(a.center, STATION) - a.radius) - (flat(b.center, STATION) - b.radius)) < 0.01).toBe(true)
				local cross = a.center.x * b.center.z - a.center.z * b.center.x
				t.expect(math.abs(cross) / flat(a.center, STATION) < 0.01).toBe(true)
			end
		end)

		t.it("are as far as ever from the station's pad to their own, in cruise", function()
			for id, P in Layout.planets do
				local place = Layout.places[id]
				-- where the pad would be on a planet of 500 studs
				local x, z = P.pad.pos.x - place.center.x + place.seed.x, P.pad.pos.z - place.center.z + place.seed.z
				local before, now = math.sqrt(x * x + z * z) / 60, FlightRules.tripSeconds(id, 60)
				t.expect(math.abs(now / before - 1) < 0.01).toBe(true)
			end
		end)

		t.it("pull nobody who flies near the station, a hidden place or another planet", function()
			for _, place in Layout.places do
				if place.kind == "hidden" and not place.soon then
					t.expect(FlightRules.pull(place.center.x, place.center.z, nil)).toBe(1)
				end
			end
			local arena = Layout.places.star_arena -- also over its edge: nobody is faster in the fight
			for a = 0, 359, 5 do
				local x, z = arena.center.x + arena.radius * math.cos(math.rad(a)), arena.center.z + arena.radius * math.sin(math.rad(a))
				t.expect(FlightRules.pull(x, z, nil)).toBe(1)
			end
			for a = 0, 359, 5 do
				t.expect(FlightRules.pull(700 * math.cos(math.rad(a)), 700 * math.sin(math.rad(a)), nil)).toBe(1)
			end
		end)

		t.it("keep their barriers outside the land and inside open space, and let nobody be pulled at them", function()
			for id, P in Layout.planets do
				local c, wall = P.center, FlightRules.wall(id)
				t.expect(FlightRules.barrier(id) > P.relief.outermost and wall < P.landRadius + MARGIN).toBe(true)
				if id ~= "crystal" then
					t.expect(FlightRules.barrierAt(c.x + wall, c.z, {})).toBe(id)
					t.expect(FlightRules.pull(c.x + P.landRadius + 1000, c.z, {})).toBe(1)
				end
				t.expect(FlightRules.pull(c.x + P.landRadius + 1000, c.z, { [id] = true })).toBe(2)
				local x, _, z = FlightRules.floatPoint(c.x + 1000, 0, c.z)
				t.expect(FlightRules.inOpenSpace(x, z)).toBe(true)
			end
		end)

		-- the bodies in the sky and the gates that point at them
		t.it("do not cover each other as seen from the station", function()
			local list = {}
			for _, id in Layout.placeOrder do
				local place = Layout.places[id]
				local d = flat(place.center, STATION)
				table.insert(list, { id = id, angle = math.deg(math.atan2(place.center.z, place.center.x)), half = math.deg(math.asin(place.radius / d)) })
			end
			for i, a in list do
				for k = i + 1, #list do
					local b = list[k]
					local apart = math.abs((a.angle - b.angle + 180) % 360 - 180)
					if Layout.places[a.id].kind ~= "hidden" and Layout.places[b.id].kind ~= "hidden" then
						t.expect(apart > a.half + b.half).toBe(true)
					end
				end
			end
		end)

		t.it("have their gates where they were", function()
			local function gates(layout)
				local out = {}
				for _, gate in layout.station.gates do
					out[gate.planetId or gate.id or #out + 1] = gate.pos
				end
				return out
			end
			local a, b = gates(Now), gates(Layout)
			for id, pos in a do
				t.expect(flat(pos, b[id]) < 0.01).toBe(true)
			end
		end)

		t.it("leave room on a phone's map for a word about every place", function()
			local profile = wide("Profile").new()
			for _, id in Layout.placeOrder do
				profile.places[id] = true
			end
			local markers = MapView.markers(profile, {}, nil)
			t.expect(#(MapView.labels(markers, 484, 220, MapView.LOOKS.phone))).toBe(#markers)
			for _, id in wide("Catalog").planetOrder do
				markers = MapView.markers(profile, {}, id)
				t.expect(#(MapView.labels(markers, 484, 220, MapView.LOOKS.phone))).toBe(#markers)
			end
		end)

		t.it("are on the map, inside its rim and apart", function()
			local points = {}
			for id in Layout.planets do
				local p = MapView.point(Layout.places[id].center)
				t.expect(p.x ^ 2 + p.y ^ 2 <= 1 + 1e-6).toBe(true)
				for _, q in points do
					t.expect((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 > 0.04).toBe(true)
				end
				table.insert(points, p)
			end
		end)

		t.it("have no find of space on or over them", function()
			for id, place in Layout.places do
				for a = 0, 359, 10 do
					for d = 0, place.radius + 390, 130 do
						local at = { x = place.center.x + d * math.cos(math.rad(a)), y = 500, z = place.center.z + d * math.sin(math.rad(a)) }
						t.expect(Space.isOpen(at)).toBe(false)
					end
				end
			end
		end)
	end)
end

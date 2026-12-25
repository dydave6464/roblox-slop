local Catalog = require("../src/shared/Catalog")
local EventRules = require("../src/shared/EventRules")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Profile = require("../src/shared/Profile")
local RegionRules = require("../src/shared/RegionRules")
local wide = require("./helpers/wide")

local DESKTOP, PHONE = MapView.LOOKS.desktop, MapView.LOOKS.phone

local ALL = {}
for id in Layout.places do
	table.insert(ALL, id)
end
table.sort(ALL)

local function byId(list)
	local out = {}
	for _, item in list do
		out[item.id] = item
	end
	return out
end

local function foundEverything()
	local p = Profile.new()
	for _, id in Layout.placeOrder do
		p.places[id] = true
	end
	for _, id in Layout.spotIds do
		p.discovered[id] = true
	end
	return p
end

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return function(t)
	t.describe("MapView and the regions of a planet", function()
		t.it("says how many are found, of planets that have some and are found themselves", function()
			local p = foundEverything()
			local function detail(profile, id)
				return byId(MapView.rows(profile, nil, nil))[id].detail
			end
			local regions = Layout.planets.crystal.regions
			t.expect(#regions).toBe(4)
			t.expect(string.find(detail(p, "crystal"), "Regions 0/4", 1, true) ~= nil).toBe(true)
			p.regions[regions[1].key], p.regions[regions[3].key] = true, true
			t.expect(string.find(detail(p, "crystal"), "Regions 2/4", 1, true) ~= nil).toBe(true)
			t.expect(string.find(detail(Profile.new(), "volcanic"), "Regions", 1, true)).toBeNil()
			t.expect(string.find(detail(p, "hollow_moon"), "Regions", 1, true)).toBeNil()
		end)

		t.it("makes no ground for the list, and still counts what is there", function()
			local load = wide()
			local own, p = load("Layout"), foundEverything()
			load("MapView").rows(p, nil, nil)
			for _, planet in own.planets do
				for _, key in { "relief", "regions", "wilds", "keepOut" } do
					t.expect(rawget(planet, key)).toBeNil()
				end
			end
			for id, planet in Layout.planets do
				for i, region in planet.regions do
					local found, all = RegionRules.count(p, id)
					t.expect(found).toBe(i - 1)
					t.expect(all).toBe(#planet.regions)
					p.regions[region.key] = true
				end
				t.expect((RegionRules.count(p, id))).toBe(#planet.regions)
			end
			t.expect({ RegionRules.count(p, "hollow_moon") }).toEqual({ 0, 0 })
		end)
	end)

	t.describe("MapView positions", function()
		t.it("puts every place at its own minutes, also the reserved ones", function()
			for _, place in Layout.places do
				local c = Layout.station.center
				local d = math.sqrt((place.center.x - c.x) ^ 2 + (place.center.z - c.z) ^ 2)
				-- two of about the same minutes: a wide land lies further out than a small place beside it
				t.expect(MapView.minutesAt(d)).toBeCloseTo(place.minutes * Layout.SPACE_SCALE, 0.2)
			end
		end)
		t.it("grows with the distance and stays finite", function()
			local last = -1
			for d = 0, 60000, 500 do
				local m = MapView.minutesAt(d)
				t.expect(m > last).toBe(true)
				last = m
			end
			t.expect(MapView.minutesAt(0 / 0)).toBe(0)
			t.expect(MapView.minutesAt(-5)).toBe(0)
		end)
		t.it("keeps the true direction", function()
			for _, id in ALL do
				local c = Layout.places[id].center
				local p = MapView.point(c)
				t.expect(math.atan2(p.y, p.x)).toBeCloseTo(math.atan2(c.z, c.x), 1e-6)
			end
			t.expect(MapView.point(Layout.station.center)).toEqual({ x = 0, y = 0 })
		end)
		t.it("puts the places on their rings and nothing outside the map", function()
			local crystal = MapView.point(Layout.places.crystal.center)
			t.expect(crystal.x).toBeCloseTo(MapView.ringRadius(1), 1e-6)
			local v = MapView.point(Layout.places.volcanic.center)
			t.expect(math.sqrt(v.x ^ 2 + v.y ^ 2)).toBeCloseTo(MapView.ringRadius(3), 1e-6)
			local far = MapView.point({ x = 9e9, y = 0, z = 0 })
			t.expect(far.x).toBeCloseTo(1, 1e-9)
			t.expect(MapView.ringRadius(5)).toBeCloseTo(1, 1e-9)
		end)
	end)

	t.describe("MapView times", function()
		t.it("uses the wing's speed", function()
			t.expect(MapView.flightSeconds(3600, 60)).toBe(60)
			t.expect(MapView.flightSeconds(3600, 0)).toBe(0)
		end)
	end)

	t.describe("MapView what is shown", function()
		t.it("shows a new player the first planet by name, the others as ??? and no hidden place", function()
			local m = MapView.markers(Profile.new(), {}, nil)
			t.expect(#m).toBe(6)
			t.expect(m[6].id).toBe("star_arena") -- everybody knows it
			t.expect(m[6].name).toBe("Star Arena")
			t.expect(m[6].state).toBe("found")
			for i = 1, 5 do
				local marker = m[i]
				t.expect(marker.name).toBe(if marker.id == "crystal" then "Crystal Planet" else "???")
				t.expect(marker.state).toBe("unknown")
				t.expect(marker.kind).toBe("planet")
			end
		end)
		t.it("shows a revealed place as ??? with only its direction", function()
			local m = byId(MapView.markers(Profile.new(), { long_silence = true }, nil)).long_silence
			t.expect(m.state).toBe("hint")
			t.expect(m.name).toBe("???")
			t.expect(m.time).toBeNil()
			t.expect(math.sqrt(m.x ^ 2 + m.y ^ 2)).toBeCloseTo(MapView.HINT_RADIUS, 1e-6)
		end)
		t.it("keeps pointing at a tracked place that was revealed in an earlier session", function()
			local m = byId(MapView.markers(Profile.new(), {}, "whisper_nebula")).whisper_nebula
			t.expect(m.state).toBe("hint")
			t.expect(m.tracked).toBe(true)
		end)
		t.it("shows found places by name with their minutes", function()
			local p = foundEverything()
			local m = byId(MapView.markers(p, { hollow_moon = true }, "volcanic_lab"))
			t.expect(m.hollow_moon.name).toBe("Hollow Moon")
			t.expect(m.hollow_moon.state).toBe("found")
			t.expect(m.hollow_moon.time).toBe("45 s")
			t.expect(m.volcanic.tracked).toBe(true) -- its laboratory is tracked
			t.expect(m.crystal.tracked).toBe(false)
			t.expect(m.stopped_station).toBeNil()
		end)
	end)

	t.describe("MapView list", function()
		t.it("has the 24 entries and gives away the first planet only", function()
			local rows = MapView.rows(Profile.new(), {}, nil)
			t.expect(#rows).toBe(25)
			local arena = table.remove(rows) -- no find, but on the map for everybody
			t.expect(arena.id).toBe("star_arena")
			t.expect(arena.title).toBe("Star Arena")
			t.expect(arena.detail).toBe("Meeting place, 39 s from station")
			t.expect(arena.trackable).toBe(true)
			for _, row in rows do
				t.expect(row.title).toBe(if row.id == "crystal" then "Crystal Planet" else "???")
				for _, id in ALL do
					t.expect(string.find(row.detail, Layout.places[id].name, 1, true)).toBeNil()
				end
			end
			t.expect(byId(rows).crystal.trackable).toBe(true)
			t.expect(byId(rows).crystal_lab.trackable).toBe(false)
			t.expect(byId(rows).hollow_moon.trackable).toBe(false)
		end)
		t.it("tells the two laboratories apart", function()
			local rows = byId(MapView.rows(foundEverything(), {}, "crystal_lab"))
			t.expect(rows.crystal_lab.title).toBe("Abandoned Laboratory")
			t.expect(rows.volcanic_lab.title).toBe("Abandoned Laboratory")
			t.expect(string.find(rows.crystal_lab.detail, "Crystal Planet", 1, true) ~= nil).toBe(true)
			t.expect(string.find(rows.volcanic_lab.detail, "Volcanic Planet", 1, true) ~= nil).toBe(true)
			t.expect(rows.crystal_lab.tracked).toBe(true)
			t.expect(rows.volcanic_lab.tracked).toBe(false)
		end)
	end)

	t.describe("MapView tracking", function()
		t.it("allows planets, found places and revealed ones only", function()
			local p = Profile.new()
			t.expect(MapView.canTrack(p, {}, "volcanic")).toBe(true)
			t.expect(MapView.canTrack(p, {}, "hollow_moon")).toBe(false)
			t.expect(MapView.canTrack(p, { hollow_moon = true }, "hollow_moon")).toBe(true)
			t.expect(MapView.canTrack(p, {}, "crystal_cave")).toBe(false)
			p.discovered.crystal_cave = true
			t.expect(MapView.canTrack(p, {}, "crystal_cave")).toBe(true)
			for _, bad in { "station", "stopped_station", "", "bogus", 5, 0 / 0, {}, true } do
				t.expect(MapView.canTrack(p, { stopped_station = true, bogus = true }, bad)).toBe(false)
			end
			t.expect(MapView.canTrack(p, nil, nil)).toBe(false)
			p.tracked = "whisper_nebula"
			t.expect(MapView.canTrack(p, {}, "whisper_nebula")).toBe(true)
		end)
		t.it("names and places the target", function()
			local p = Profile.new()
			-- its portal at the station names a planet from the start; a hidden place stays unnamed
			t.expect(MapView.target(p, "crystal").name).toBe("Crystal Planet")
			t.expect(MapView.target(p, "volcanic").name).toBe("Volcanic Planet")
			t.expect(MapView.target(p, "hollow_moon").name).toBe("???")
			t.expect(MapView.target(p, "volcanic").pos).toEqual(Layout.places.volcanic.center)
			p.discovered.volcanic_lab = true
			local lab = MapView.target(p, "volcanic_lab")
			t.expect(lab.name).toBe("Abandoned Laboratory")
			t.expect(lab.planet).toBe("Volcanic Planet")
			t.expect(lab.pos).toEqual(Layout.planets.volcanic.spots.lab.center)
			t.expect(MapView.target(p, "bogus")).toBeNil()
			t.expect(MapView.target(p, nil)).toBeNil()
		end)
	end)

	t.describe("MapView portal price", function()
		t.it("says what is missing", function()
			local p = Profile.new()
			t.expect(MapView.unlock(p, "volcanic").state).toBe("fly")
			t.expect(MapView.unlock(p, "crystal").state).toBe("fly")
			p.places.crystal = true
			p.places.volcanic = true
			t.expect(MapView.unlock(p, "crystal").state).toBe("open")
			p.coins = 120e6
			local short = MapView.unlock(p, "volcanic")
			t.expect(short.state).toBe("short")
			t.expect(short.price).toBe(Catalog.planets.volcanic.unlockCost)
			t.expect(short.missing).toBe(Format.missing(short.price - p.coins))
			p.coins = Catalog.planets.volcanic.unlockCost
			t.expect(MapView.unlock(p, "volcanic").state).toBe("buy")
		end)
		t.it("asks for a second tap, not too soon and not too late", function()
			t.expect(MapView.confirmTap(nil, 10)).toBe("arm")
			t.expect(MapView.confirmTap(10, 10.1)).toBe("wait")
			t.expect(MapView.confirmTap(10, 11)).toBe("spend")
			t.expect(MapView.confirmTap(10, 10 + MapView.CONFIRM_SECONDS + 0.1)).toBe("arm")
		end)
	end)

	t.describe("MapView rewards", function()
		t.it("follows the count and the claims", function()
			local p = Profile.new()
			for _, r in MapView.rewards(p) do
				t.expect(r.state).toBe("locked")
			end
			for i = 1, 5 do
				p.places[Layout.placeOrder[i]] = true
			end
			local r = MapView.rewards(p)
			t.expect(r[1].step).toBe(4)
			t.expect(r[1].state).toBe("ready")
			t.expect(r[2].state).toBe("locked")
			t.expect(r[2].found).toBe(5)
			p.mapRewards["4"] = true
			t.expect(MapView.rewards(p)[1].state).toBe("claimed")
			t.expect(MapView.rewards(foundEverything())[3].state).toBe("ready")
		end)
	end)

	t.describe("MapView event", function()
		t.it("accepts what the server sends and nothing broken", function()
			t.expect(MapView.event(nil)).toBeNil()
			t.expect(MapView.event("meteor")).toBeNil()
			t.expect(MapView.event({ kind = "meteor", endsAt = 0 / 0, planetId = "crystal" })).toBeNil()
			t.expect(MapView.event({ kind = "meteor", endsAt = 50, planetId = "stopped_station" })).toBeNil()
			t.expect(MapView.event({ kind = "nomad", endsAt = 50 })).toBeNil()
			local m = MapView.event({ kind = "meteor", endsAt = 50, planetId = "crystal" })
			t.expect(m.name).toBe("Meteor Shower")
			t.expect(m.planetId).toBe("crystal")
			local n = MapView.event({ kind = "nomad", endsAt = 50, pos = Layout.places.crystal.center })
			t.expect(n.name).toBe("The Nomad")
			t.expect(n.x).toBeCloseTo(MapView.ringRadius(1), 1e-6)
		end)
	end)

	t.describe("MapView labels", function()
		-- every place found, the reserved ones too: the fullest map there will be
		local function fullMap()
			local markers = {}
			for _, id in ALL do
				local place = Layout.places[id]
				local p = MapView.point(place.center)
				table.insert(markers, { id = id, name = place.name, time = Format.time(place.minutes * 60), kind = place.kind, state = "found", x = p.x, y = p.y })
			end
			return markers
		end
		local function check(markers, width, height, look, ringNames)
			local labels, rings = MapView.labels(markers, width, height, look)
			t.expect(#rings >= (ringNames or 3)).toBe(true)
			local all = table.clone(labels)
			table.move(rings, 1, #rings, #all + 1, all)
			for i, label in all do
				t.expect(label.x >= 0 and label.y >= 0 and label.x + label.w <= width and label.y + label.h <= height).toBe(true)
				for j = i + 1, #all do
					t.expect(overlap(label, all[j])).toBe(false)
				end
			end
			local named = 0
			for _, label in labels do
				if label.named then
					named += 1
				end
			end
			return labels, named
		end
		t.it("names all 12 places on a desktop", function()
			local labels, named = check(fullMap(), 636, 498, DESKTOP, 1)
			t.expect(#labels).toBe(12)
			t.expect(named).toBe(12)
			labels, named = check(MapView.markers(foundEverything(), {}, nil), 636, 498, DESKTOP, 2)
			t.expect(#labels).toBe(10)
			t.expect(named).toBe(10)
			-- the smallest pane: the three places nearest to the station have only their time
			labels, named = check(MapView.markers(foundEverything(), {}, nil), 470, 390, DESKTOP, 1)
			t.expect(#labels).toBe(10)
			t.expect(named).toBe(7)
			for _, label in labels do
				t.expect(label.named).toBe(label.id ~= "hollow_moon" and label.id ~= "wingfall_graveyard" and label.id ~= "star_arena")
			end
		end)
		t.it("says something about each of the ten places of today on a phone, and names nine", function()
			local labels, named = check(MapView.markers(foundEverything(), {}, nil), 484, 220, PHONE, 0)
			t.expect(#labels).toBe(10)
			t.expect(named >= 9).toBe(true) -- the one next to the station has its time; the list names it
		end)
		t.it("still says something about each of 12 places on a phone", function()
			local labels = check(fullMap(), 484, 220, PHONE, 0)
			t.expect(#labels).toBe(12)
		end)
		t.it("always names the tracked place", function()
			for i = 1, 12 do
				local markers = fullMap()
				markers[i].tracked = true
				local labels = byId((MapView.labels(markers, 484, 220, PHONE)))
				t.expect(labels[markers[i].id].named).toBe(true)
			end
		end)
		t.it("keeps the balls apart, and off the station", function()
			for _, case in { { 470, 390, DESKTOP }, { 336, 220, PHONE } } do
				local look = case[3]
				local _, _, radius = MapView.frame(case[1], case[2], look)
				local markers = fullMap()
				for i, a in markers do
					local size = MapView.markerSize(a, look)
					t.expect(math.sqrt(a.x ^ 2 + a.y ^ 2) * radius >= size + look.station).toBe(true)
					t.expect(radius + size <= math.min(case[1], case[2]) / 2).toBe(true)
					for j = i + 1, #markers do
						local b = markers[j]
						t.expect(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) * radius >= size + MapView.markerSize(b, look)).toBe(true)
					end
				end
			end
		end)
		t.it("writes the name of a ring away from every place, so nobody takes it for a flight time", function()
			for _, size in { { 636, 498, DESKTOP }, { 484, 220, PHONE }, { 330, 220, PHONE } } do
				for _, id in Layout.placeOrder do
					local markers = MapView.markers(foundEverything(), {}, id)
					local cx, cy, radius = MapView.frame(size[1], size[2], size[3])
					local _, rings = MapView.labels(markers, size[1], size[2], size[3])
					for _, ring in rings do
						for _, marker in markers do
							local x, y = cx + marker.x * radius, cy + marker.y * radius
							local dx = math.max(ring.x - x, x - ring.x - ring.w, 0)
							local dy = math.max(ring.y - y, y - ring.y - ring.h, 0)
							t.expect(math.max(dx, dy) >= MapView.markerSize(marker, size[3]) + 14 - 1e-6).toBe(true)
						end
					end
				end
			end
		end)
		t.it("writes nothing under the ring of a tracked place or an event", function()
			local function outside(labels, markers, width, height, look)
				local cx, cy, radius = MapView.frame(width, height, look)
				for _, marker in markers do
					local r = MapView.markerReach(marker, look)
					local x, y = cx + marker.x * radius, cy + marker.y * radius
					for _, label in labels do
						local dx = math.max(label.x - x, x - label.x - label.w, 0)
						local dy = math.max(label.y - y, y - label.y - label.h, 0)
						if math.max(dx, dy) < r then
							error(`{label.id} under the ring of {marker.id}`, 0)
						end
					end
				end
			end
			for _, size in { { 636, 498, DESKTOP, 1 }, { 484, 220, PHONE, 0 } } do
				for _, id in { "crystal", "volcanic", "hollow_moon", "whisper_nebula" } do
					local markers = MapView.markers(foundEverything(), {}, id)
					local at = MapView.point(Layout.places.crystal.center)
					table.insert(markers, { id = "event", kind = "event", name = "Meteor Shower", time = "0:00", x = at.x, y = at.y })
					local labels, named = check(markers, size[1], size[2], size[3], size[4])
					outside(labels, markers, size[1], size[2], size[3])
					t.expect(byId(labels).event ~= nil and byId(labels)[id].named).toBe(true)
					t.expect(#labels).toBe(#markers)
					t.expect(named >= 5).toBe(true) -- on a phone one may have only its time
				end
			end
		end)
		t.it("fits a pane of 340x224, the narrow phone", function()
			local labels, named = check(MapView.markers(foundEverything(), {}, nil), 340, 224, PHONE, 0)
			t.expect(#labels).toBe(10)
			t.expect(named >= 5).toBe(true)
			for _, id in Layout.placeOrder do
				t.expect(byId((check(MapView.markers(foundEverything(), {}, id), 340, 224, PHONE, 0)))[id].named).toBe(true)
			end
		end)
		t.it("never drops the name of the Nomad, wherever it stops and whatever is tracked", function()
			local missing = {}
			for _, size in { { 636, 498, DESKTOP }, { 484, 220, PHONE }, { 340, 224, PHONE } } do
				for _, tracked in { false, "crystal", "volcanic", "whisper_nebula", "wingfall_graveyard", MapView.NOMAD } do
					for degree = 0, 345, 15 do
						for _, far in { 1200, 2000, 3000, 4500 } do
							local a = math.rad(degree)
							local at = MapView.point(EventRules.shipPlace({ x = math.cos(a) * far, y = 500, z = math.sin(a) * far }))
							local markers = MapView.markers(foundEverything(), {}, tracked or nil)
							table.insert(markers, { id = MapView.NOMAD, kind = "event", name = "The Nomad", time = "0:00", x = at.x, y = at.y, tracked = tracked == MapView.NOMAD })
							local label = byId((check(markers, size[1], size[2], size[3], 0)))[MapView.NOMAD]
							if not label or not string.find(table.concat(label.lines, " "), "Nomad", 1, true) then
								table.insert(missing, `{size[1]} {tracked} {degree} {far}`)
							end
						end
					end
				end
			end
			t.expect(table.concat(missing, ", ")).toBe("")
		end)
		t.it("survives a pane without a size", function()
			t.expect(#MapView.labels(fullMap(), 0, 0, PHONE)).toBe(0)
		end)
		t.it("a tap takes the nearest place in reach", function()
			local markers = fullMap()
			local crystal = byId(markers).crystal
			local cx, cy, r = MapView.frame(484, 220, PHONE)
			t.expect(MapView.pick(markers, 484, 220, cx + crystal.x * r + 9, cy + crystal.y * r - 9, PHONE)).toBe("crystal")
			t.expect(MapView.pick(markers, 484, 220, cx, cy, PHONE)).toBeNil()
			t.expect(MapView.pick(markers, 484, 220, 0 / 0, 0, PHONE)).toBeNil()
		end)
	end)

	t.describe("MapView.heading", function()
		t.it("turns like a compass: up is ahead, down is behind", function()
			t.expect(MapView.heading({ x = 0, y = 50, z = -900 })).toBeCloseTo(0, 1e-6)
			t.expect(MapView.heading({ x = 900, y = 0, z = 0 })).toBeCloseTo(90, 1e-6)
			t.expect(MapView.heading({ x = -900, y = 0, z = 0 })).toBeCloseTo(-90, 1e-6)
			t.expect(math.abs(MapView.heading({ x = 0, y = 0, z = 900 }))).toBeCloseTo(180, 1e-6)
			t.expect(MapView.heading({ x = 0, y = 7, z = 0 })).toBe(0) -- right above or below
		end)
		t.it("turns evenly all the way round", function()
			local last = nil
			for degree = 0, 360 do
				local a = math.rad(degree)
				local turn = MapView.heading({ x = math.sin(a) * 5000, y = 200, z = -math.cos(a) * 5000 })
				if last then
					t.expect((turn - last) % 360).toBeCloseTo(1, 1e-6)
				end
				last = turn
			end
		end)
	end)

	t.describe("The map of a wide land", function()
		local P = Layout.planets.crystal
		t.it("belongs to the planet one stands on, and to wide ones only", function()
			t.expect(MapView.landAt(P.center)).toBe("crystal")
			t.expect(MapView.landAt(P.regions[2].middle)).toBe("crystal")
			t.expect(MapView.landAt(Layout.station.center)).toBeNil()
			for id, planet in Layout.planets do
				t.expect(MapView.landAt(planet.center)).toBe(if planet.wilds then id else nil)
			end
		end)
		t.it("has the middle in the middle, every place inside the outline, and no point of a broken position", function()
			local at = MapView.landPoint("crystal", P.center)
			t.expect({ at.x, at.y }).toEqual({ 0, 0 })
			local broken = MapView.landPoint("crystal", { x = 0 / 0, y = 0, z = math.huge })
			t.expect(broken.x == broken.x and broken.y == broken.y).toBe(true)
			local land = MapView.land({ regions = {} }, "crystal")
			t.expect(#land.edge).toBe(72)
			for _, p in land.edge do
				t.expect(p.x ^ 2 + p.y ^ 2 <= 1.21 and p.x ^ 2 + p.y ^ 2 > 0.6).toBe(true)
			end
			for _, mark in land.marks do
				t.expect(mark.x ^ 2 + mark.y ^ 2 < 1).toBe(true)
			end
		end)
		t.it("marks regions, pads and the merchant at their true places, each once", function()
			local land, seen, kinds = MapView.land({ regions = {} }, "crystal"), {}, {}
			for _, mark in land.marks do
				t.expect(seen[mark.id]).toBeNil()
				seen[mark.id] = mark
				kinds[mark.kind] = (kinds[mark.kind] or 0) + 1
				local at = MapView.landPoint("crystal", mark.goal.pos)
				t.expect({ at.x, at.y }).toEqual({ mark.x, mark.y })
			end
			t.expect(kinds.region).toBe(#P.regions)
			t.expect(kinds.merchant).toBe(1)
			local pads = 1 + #P.wilds.pads
			for _, region in P.regions do
				pads += #region.pads
			end
			t.expect(kinds.pad).toBe(pads)
			t.expect(seen.land_merchant.goal.pos).toEqual(P.merchant.pos)
		end)
		t.it("keeps the name of a region secret until it is found", function()
			local region = P.regions[1]
			for _, found in { false, true } do
				for _, mark in MapView.land({ regions = if found then { [region.key] = true } else {} }, "crystal").marks do
					if mark.id == "land_" .. region.key then
						t.expect(mark.name).toBe(if found then region.name else nil)
						t.expect(mark.goal.name == region.name).toBe(found)
					end
				end
			end
		end)
	end)
end

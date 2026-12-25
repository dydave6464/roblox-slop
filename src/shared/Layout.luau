-- World layout: plain numbers and tables only (no Roblox services), so it loads anywhere.
-- Positions are {x=, y=, z=} tables in world studs. Node positions are ground contact
-- points; World lifts each node so it rests on the ground.
local Outlands = require("./Outlands")

local Layout = {}

local function v(x, y, z)
	return { x = x, y = y, z = z }
end

-- After a run-up of its own for each seed its numbers go round in a cycle of 10,466. So the first repeat comes after 12,250
-- to 17,657 draws for the seeds of the planets and after 10,530 or more for those of the sights, but for one of them after
-- 481. layout_later.spec keeps every seed clear of that. Another generator would move everything that is laid out with it.
local function rng(seed)
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

---------------------------------------------------------------- places in space
local STATION_CENTER = v(0, 500, 0)
local STATION_RADIUS = 220 -- the deck and the ring of plots

-- One switch for every distance, if far positions turn out to shake.
Layout.SPACE_SCALE = 1

Layout.places = {}
-- The places that are there, planets first. The others are reserved (`soon`).
Layout.placeOrder = { "crystal", "volcanic", "frozen", "toxic", "celestial", "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence", "star_arena" }

-- A place lies `minutes` of flight at `speed` studs/s away, flat from the station, toward (dx, dz). radius: nil for a
-- planet, which has its own (Outlands); the middle of a wide one lies further out, so that the way to its edge
-- stays as long as it was.
local function place(id, name, kind, dx, dz, y, radius, minutes, speed, color)
	local distance, further = minutes * 60 * speed * Layout.SPACE_SCALE, 0
	if not radius then
		radius = Outlands.radius(id)
		further = radius - Outlands.RADIUS
		distance += further
	end
	local length = math.sqrt(dx * dx + dz * dz)
	Layout.places[id] = {
		id = id,
		name = name,
		kind = kind,
		center = v(STATION_CENTER.x + dx / length * distance, y, STATION_CENTER.z + dz / length * distance),
		radius = radius,
		near = math.min(radius, Outlands.RADIUS), -- of a wide land: how far out cruise takes one for arrived
		minutes = minutes,
		speed = speed,
		color = color,
		soon = table.find(Layout.placeOrder, id) == nil,
		-- where its middle would be without its greater radius: seeds are made of this, so that nothing on a planet
		-- changes places when it grows
		seed = { x = STATION_CENTER.x + dx / length * (distance - further), z = STATION_CENTER.z + dz / length * (distance - further) },
	}
end

place("crystal", "Crystal Planet", "planet", 1, 0, 500, nil, 1, 60, { 150, 110, 255 })
place("volcanic", "Volcanic Planet", "planet", -0.6, 0.8, 500, nil, 3, 75, { 255, 120, 30 })
place("hollow_moon", "Hollow Moon", "hidden", -0.53, -0.85, 640, 120, 0.75, 60, { 190, 200, 215 })
place("wingfall_graveyard", "Wingfall Graveyard", "hidden", 0.15, 0.99, 380, 250, 1.5, 70, { 120, 220, 210 })
place("whisper_nebula", "Whisper Nebula", "hidden", -0.99, 0.15, 760, 300, 2, 75, { 220, 130, 235 })
place("long_silence", "The Long Silence", "hidden", 0.85, -0.52, 900, 160, 2.5, 75, { 140, 160, 180 })
-- 210 degrees: like the two before it, its flight line passes between two plots of the ring
place("frozen", "Frozen Planet", "planet", -0.866, -0.5, 500, nil, 3.5, 85, { 150, 215, 255 })
place("stopped_station", "The Stopped Station", "hidden", 0.94, 0.35, 420, 200, 3.5, 85, { 235, 205, 150 })
-- 275 degrees, for the same reason
place("toxic", "Toxic Planet", "planet", 0.087, -0.996, 500, nil, 4, 92, { 120, 255, 90 })
place("rifts_edge", "Rift's Edge", "hidden", -0.88, 0.47, 1050, 200, 4.5, 95, { 255, 70, 120 })
-- 66.5 degrees: between two plots, too, and the way to its gate passes beside the Pickaxe Shop
place("celestial", "Celestial Planet", "planet", 0.4, 0.92, 500, nil, 5, 100, { 255, 225, 140 })
-- Where the whole server meets (Gather): between two gates, in sight of the spawn pad, high enough to be seen
-- over the plots. The radius has room for what lies around the floor.
place("star_arena", "Star Arena", "arena", 0.515, -0.857, 640, 160, 0.65, 60, { 190, 130, 255 })

local function flatDistance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- "station", a place id, or nil in open space: within the place's radius plus `margin`. Flat, so
-- that somebody falling off a place still counts as near it. Reserved places are not there yet.
function Layout.placeNear(position, margin: number): string?
	if flatDistance(position, STATION_CENTER) <= STATION_RADIUS + margin then
		return "station"
	end
	for _, id in Layout.placeOrder do
		local p = Layout.places[id]
		if flatDistance(position, p.center) <= p.radius + margin then
			return id
		end
	end
	return nil
end

---------------------------------------------------------------- Star Arena
-- The floor: a flat disc of `radius` studs around `center`, its top at floorY. `far` is the flat direction
-- away from the station: the giant guardian lies beyond that edge, people arrive at the other one.
do
	local center = Layout.places.star_arena.center
	local dx, dz = center.x - STATION_CENTER.x, center.z - STATION_CENTER.z
	local length = math.sqrt(dx * dx + dz * dz)
	Layout.starArena = {
		center = v(center.x, center.y, center.z),
		floorY = center.y,
		radius = 100,
		far = { x = dx / length, z = dz / length },
		-- What shows it from the station: a great star with a beam, high over the middle, all light and nothing solid.
		-- y: studs over the floor of the middle of each piece; clear: its transparency. The arena itself
		-- (ArenaBuilder) and what stands for it from afar (SkyView) have the same.
		landmark = {
			{ y = 330, size = v(36, 320, 36), color = { 255, 236, 200 }, clear = 0 },
			{ y = 330, size = v(210, 30, 30), color = { 255, 236, 200 }, clear = 0 },
			{ y = 330, size = v(30, 30, 210), color = { 255, 236, 200 }, clear = 0 },
			{ y = 830, size = v(30, 1000, 30), color = { 190, 130, 255 }, clear = 0.45, beam = true },
		},
	}
end

---------------------------------------------------------------- station
-- The planets that are built: a reserved one stays out, so its gate stays "coming soon".
local PLANET_CENTERS = {}
for _, id in Layout.placeOrder do
	if Layout.places[id].kind == "planet" then
		PLANET_CENTERS[id] = Layout.places[id].center
	end
end

local function polar(radius, deg, y)
	local a = math.rad(deg)
	return v(radius * math.cos(a), y, radius * math.sin(a))
end

local function angleTo(p)
	return math.deg(math.atan2(p.z - STATION_CENTER.z, p.x - STATION_CENTER.x))
end

local GATE_RADIUS = 94
local SHOP_RADIUS = 62
local BOARD_RADIUS = 80

Layout.station = {
	center = STATION_CENTER,
	deckRadius = 110,
	deckTopY = 500,
	pad = { pos = v(0, 500, 0), radius = 14 },
	spawn = v(0, 501, 0),
	-- Shops stand on the +Z half of the deck, facing the spawn pad.
	shops = {
		wing = { pos = polar(SHOP_RADIUS, 25, 500), name = "Wing Shop" },
		pickaxe = { pos = polar(SHOP_RADIUS, 55, 500), name = "Pickaxe Shop" },
		upgrade = { pos = polar(SHOP_RADIUS, 85, 500), name = "Upgrade Shop" },
		lab = { pos = polar(SHOP_RADIUS, 115, 500), name = "Wing Lab" },
	},
	-- The Core (StationCore), between the trading area and the gate to Frozen: `light` is the column that fills.
	core = { pos = polar(70, 190, 500), radius = 7, light = { from = 4, height = 44, width = 6 } },
	-- Gates stand on the rim, facing outward. Filled in below from GATE_DEFS.
	gates = {},
	-- The leaderboards stand in an arc between two gates, facing the spawn pad: { id of Boards, pos }.
	boards = {
		{ id = "coins", pos = polar(BOARD_RADIUS, 318, 500) },
		{ id = "guardians", pos = polar(BOARD_RADIUS, 330, 500) },
		{ id = "book", pos = polar(BOARD_RADIUS, 342, 500) },
	},
	-- The ascension gate, free of the gates of all five planets: `radius` around its middle is its own.
	ascension = { pos = polar(76, 230, 500), radius = 7 },
	-- The Star Recycler, between the laboratory and the trading area.
	recycler = { pos = polar(66, 141, 500), radius = 6 },
	boardSize = { width = 13, height = 15, foot = 3 }, -- foot: from the deck to its lower edge
	-- Reserved, left empty on purpose for later tasks.
	auraZone = { center = v(0, 500, -52), radius = 28 },
	plotRing = { radius = 165, count = 12, y = 500 }, -- 12 plots on a ring outside the deck
}
-- In a plot's own axes, as plotPlate: the post that opens it, and where its owner arrives: beside the post, with it to the
-- left of the middle of the view and the cubes behind it. turn, tilt: degrees to the post's side and up.
Layout.plotPanel = { x = 14, z = -12, reach = 16 }
Layout.plotArrival = { x = 3, z = -20, turn = 33, tilt = -8 }
-- The plate on which an owner collects the plot's Coins, from the middle of the plot (z toward the station
-- is negative): beside the way in, across from the panel post. Up to `height` studs above it counts.
Layout.plotPlate = { x = -14, z = -12, radius = 4.5, height = 8 }
-- A gate whose planet has a centre points at that planet; the others (coming soon) take the
-- next free rim slot. When a planet is added to Layout.placeOrder its gate turns real by itself.
local GATE_DEFS = {
	{ planetId = "crystal", name = "Crystal Planet", color = { 150, 110, 255 } },
	{ planetId = "volcanic", name = "Volcanic Planet", color = { 255, 120, 30 } },
	{ planetId = "frozen", name = "Frozen Planet", color = { 150, 215, 255 } },
	{ planetId = "toxic", name = "Toxic Planet", color = { 120, 255, 90 } },
	{ planetId = "celestial", name = "Celestial Planet", color = { 255, 225, 140 } },
}
-- Rim slots for planets without a centre yet (the shops use 25-115 degrees; real gates point at their planet).
local FREE_GATE_ANGLES = { 190, 250, 305, 160, 220, 280, 335, 205 }
local GATE_APART = 21 -- degrees: a gate is 26 studs wide, on a rim of 94
do
	for i = #FREE_GATE_ANGLES, 1, -1 do
		for _, centre in PLANET_CENTERS do
			if math.abs((FREE_GATE_ANGLES[i] - angleTo(centre) + 180) % 360 - 180) < GATE_APART then
				table.remove(FREE_GATE_ANGLES, i)
				break
			end
		end
	end
	local nextFree = 1
	for _, def in GATE_DEFS do
		local centre = PLANET_CENTERS[def.planetId]
		local angle
		if centre then
			angle = angleTo(centre)
		else
			angle = FREE_GATE_ANGLES[nextFree] or (180 + 17 * nextFree) % 360
			nextFree += 1
		end
		table.insert(Layout.station.gates, {
			planetId = def.planetId,
			name = def.name,
			color = def.color,
			angle = angle,
			pos = polar(GATE_RADIUS, angle, 500),
			soon = centre == nil,
		})
	end
end

-- A gate close behind a shop, seen from the middle, has its sign higher and away from that shop.
local SIGN_CROWDED = 15 -- degrees between gate and shop
for _, gate in Layout.station.gates do
	gate.signShift = { side = 0, up = 0 } -- studs; side: toward larger angles
	for _, shop in Layout.station.shops do
		local away = (gate.angle - angleTo(shop.pos) + 180) % 360 - 180
		if math.abs(away) < SIGN_CROWDED then
			gate.signShift = { side = if away > 0 then 9 else -9, up = 5 }
		end
	end
end

---------------------------------------------------------------- planets
-- The heartland: all that this file places on a planet stands inside it, on flat ground. Round it lie the
-- outlands with their hills and regions (Outlands).
local HEART_RADIUS = 250

-- The return portal stands this far to the side of the landing pad.
local PORTAL_GAP = 24

-- Local (dx, dz) offsets from the planet centre, for every planet without a plan of its own.
local PLAN = {
	pad = { -200, 0 },
	merchant = { -175, 30 },
	field = { -60, -20, 110, 100 }, -- cx, cz, rx, rz
	device = { 50, 55 },
	arena = { 130, 70, 70 },
	landmark = { 150, -120, 35 },
	spots = {
		cave = { -90, -185 },
		lab = { 30, -190 },
		deposit = { -130, 150 },
	},
}

-- What a planet has of its own: the seed of its mining field, the names of its hidden spots and, if it
-- needs one, a `plan` like the one above.
local PLANETS = {
	crystal = {
		seed = 1337,
		spotNames = { cave = "Hollow Cave", lab = "Abandoned Laboratory", deposit = "Rare Crystal Deposit" },
	},
	volcanic = {
		seed = 4242,
		spotNames = { cave = "Ember Cave", lab = "Abandoned Laboratory", deposit = "Molten Deposit" },
	},
	-- the mining field is the frozen lake; the landmark, a giant robot, needs more room than most
	frozen = {
		seed = 7351,
		spotNames = { cave = "Blue Ice Cave", lab = "Abandoned Laboratory", deposit = "Ancient Robot Wreck" },
		plan = {
			pad = { -200, 0 },
			merchant = { -175, 30 },
			field = { -55, 10, 105, 95 },
			device = { 50, -60 },
			arena = { 132, -72, 70 },
			landmark = { 138, 122, 48 },
			spots = {
				cave = { -90, 185 },
				lab = { 25, 192 },
				deposit = { -130, -150 },
			},
		},
	},
	-- the mining field is the swamp; the landmark, a mushroom as high as a house, stands beyond the arena
	toxic = {
		seed = 9173,
		spotNames = { cave = "Spore Cave", lab = "Abandoned Laboratory", deposit = "Mutant Nest" },
		plan = {
			pad = { -200, 0 },
			merchant = { -170, -38 },
			field = { 5, 62, 118, 88 },
			device = { -55, -78 },
			arena = { 35, -138, 70 },
			landmark = { 165, -20, 44 },
			spots = {
				cave = { -120, -165 },
				lab = { 165, 118 },
				deposit = { -135, 140 },
			},
		},
	},
	-- the mining field is a mirror of star glass; the landmark, a giant orrery, needs much room
	celestial = {
		seed = 9133,
		spotNames = { cave = "Moonlit Cave", lab = "Abandoned Laboratory", deposit = "Fallen Star" },
		plan = {
			pad = { -200, 0 },
			merchant = { -175, 30 },
			field = { -60, 0, 92, 84 }, -- tighter than the others: its minerals are quick to mine, long ways would show
			device = { 50, 60 },
			arena = { 132, 72, 70 },
			landmark = { 138, -122, 48 },
			spots = {
				cave = { -90, -185 },
				lab = { 25, -192 },
				deposit = { -130, 150 },
			},
		},
	},
}

-- Node offsets inside a hidden spot, in the spot's local frame (a = right, b = away from the
-- open front). Each node's footprint radius is NODE_RADIUS below (Volcanic lava is a 9 stud ball);
-- the spec checks that nodes keep clear of each other, the chest, the walls, and that a 5 stud wide
-- path runs from the way in to the chest without mining anything.
local SPOT_NODES = {
	cave = { { "uncommon", -6.2, -5 }, { "uncommon", 6.2, -5 }, { "special", -5.5, 4 }, { "common", 7.2, 4 } },
	lab = { { "special", -6.7, 2.5 }, { "special", 7.7, 4.5 }, { "uncommon", -9, -5.8 }, { "uncommon", -1.5, -5.5 } },
	deposit = { { "special", -10, -4 }, { "special", 10, -4 }, { "special", -9, 5.5 }, { "uncommon", 9, 8 } },
}
-- Worst-case footprint radius per tier over the planets (lava 4.5, obsidian wedge 3.2, basalt 2.75).
Layout.nodeRadius = { special = 4.5, uncommon = 3.2, common = 2.75 }
-- Inner walls of the closed spots in the same frame (the cave's drawn rock skins are placed so their
-- face meets the 10 stud block wall at node height), the way in, and fixed props that block.
local SPOT_SHAPE = {
	cave = { halfA = 10, bMin = -8.5, bMax = 16, door = { 0, -8.5 }, fixed = {} },
	lab = {
		halfA = 12.25,
		bMin = -9.25,
		bMax = 15.25,
		door = { 7, -9 },
		fixed = { { -11.3, -2.2, 1 }, { 11, -7, 1 }, { -9.5, 12.5, 2.2 }, { 9.5, 12.5, 2.2 }, { -7.5, 8.9, 1.4 } },
	},
	deposit = { door = { 0, 14 }, fixed = {} },
}
local SPOT_CHEST = { cave = { 0, 11 }, lab = { 0, 11 }, deposit = { 0, 0 } }
-- Height of the spot's floor above the planet's ground (the lab stands on a slab).
local SPOT_FLOOR = { lab = 0.8 }
-- The cave's mouth is turned this many radians away from "toward the planet centre" so the mining
-- field does not look into it.
local SPOT_TURN = { cave = math.pi * 0.8 }

local function toWorld(center, dx, dz, y)
	return v(center.x + dx, y or center.y, center.z + dz)
end

--[[ The wide ground of all planets takes half a second, and who joins needs none of it at once. So `relief`, `regions`,
`wilds` and `keepOut` of a planet are made, in this order, when somebody first asks for one of them; Layout.prepare makes
them before that, with pauses. Either goes on where the other stopped, and the numbers are always the same. ]]
local builders: { [string]: (key: string) -> boolean } = {} -- makes one step more; false: there is nothing left to do

local function buildLater(P, seed: number)
	local taken = P.keepOut -- by the heartland, so far
	P.keepOut = nil
	local job = coroutine.create(function()
		local pause: any = coroutine.yield
		local relief = Outlands.relief(P.id, pause)
		P.relief = relief
		pause()
		local regions, circles = Outlands.regions(P.id, P.center, relief, rng(seed), pause)
		P.regions = regions
		pause()
		P.wilds = Outlands.wilds(P.id, P.center, relief, circles, rng, pause) -- nil: a planet that is no wide land
		table.move(circles, 1, #circles, #taken + 1, taken)
		P.keepOut = taken
	end)
	local failed = nil
	local function step(key: string): boolean
		if rawget(P, key) ~= nil then
			return false
		elseif failed then
			error(failed, 0)
		elseif coroutine.status(job) ~= "suspended" then
			return false
		end
		local ok, err = coroutine.resume(job)
		if not ok then
			failed = `Layout: could not build the ground of {P.id}: {err}`
			error(failed, 0)
		end
		return true
	end
	builders[P.id] = step
	return setmetatable(P, {
		__index = function(_, key) -- also of a copy of P
			if key == "relief" or key == "regions" or key == "wilds" or key == "keepOut" then
				while step(key) do
				end
				return rawget(P, key)
			end
			return nil
		end,
	})
end

-- Makes what belongs to the wide ground of a planet, up to and with `key` (all of it unless given), and calls `pause`
-- after each small step.
function Layout.prepare(planetId: string, key: string?, pause: () -> ())
	local step = builders[planetId]
	while step and step(key or "keepOut") do
		pause()
	end
end

local function buildPlanet(id, center)
	local own = PLANETS[id]
	local LOCAL = own.plan or PLAN
	local rand = rng(own.seed)
	local P = { id = id, center = center, landRadius = Outlands.radius(id), heartRadius = HEART_RADIUS, groundY = center.y, seed = Layout.places[id].seed }
	P.pad = { pos = toWorld(center, LOCAL.pad[1], LOCAL.pad[2]), radius = 14 }
	P.merchant = { pos = toWorld(center, LOCAL.merchant[1], LOCAL.merchant[2]) }
	P.field = {
		center = toWorld(center, LOCAL.field[1], LOCAL.field[2]),
		rx = LOCAL.field[3],
		rz = LOCAL.field[4],
	}
	P.device = { pos = toWorld(center, LOCAL.device[1], LOCAL.device[2]) }
	P.arena = { center = toWorld(center, LOCAL.arena[1], LOCAL.arena[2]), radius = LOCAL.arena[3], height = 1 }
	P.landmark = { pos = toWorld(center, LOCAL.landmark[1], LOCAL.landmark[2]), radius = LOCAL.landmark[3] }

	-- Hidden spots. `look` is the direction of the open front (toward the planet centre, turned for the cave).
	P.spots = {}
	for spotId, lp in LOCAL.spots do
		local pos = toWorld(center, lp[1], lp[2])
		local len = math.sqrt(lp[1] ^ 2 + lp[2] ^ 2)
		local lx, lz = -lp[1] / len, -lp[2] / len
		local turn = SPOT_TURN[spotId] or 0
		local look = { x = lx * math.cos(turn) - lz * math.sin(turn), z = lx * math.sin(turn) + lz * math.cos(turn) }
		local right = { x = -look.z, z = look.x }
		local floorY = center.y + (SPOT_FLOOR[spotId] or 0)
		local function pt(a, b) -- a = right, b = away from the open front
			return v(pos.x + right.x * a - look.x * b, floorY, pos.z + right.z * a - look.z * b)
		end
		local spot = {
			id = spotId,
			name = own.spotNames[spotId],
			center = pos,
			look = look,
			right = right,
			floor = SPOT_FLOOR[spotId] or 0,
			nodes = {},
		}
		for _, n in SPOT_NODES[spotId] do
			table.insert(spot.nodes, { tier = n[1], pos = pt(n[2], n[3]), a = n[2], b = n[3] })
		end
		spot.chest = pt(SPOT_CHEST[spotId][1], SPOT_CHEST[spotId][2])
		spot.chestAB = { SPOT_CHEST[spotId][1], SPOT_CHEST[spotId][2] }
		spot.shape = SPOT_SHAPE[spotId]
		P.spots[spotId] = spot
	end

	-- Keep-out circles in local coordinates for decorations.
	P.keepOut = {
		{ LOCAL.pad[1], LOCAL.pad[2], 30 },
		{ LOCAL.pad[1], LOCAL.pad[2] - PORTAL_GAP, 10 },
		{ LOCAL.merchant[1], LOCAL.merchant[2], 20 },
		{ LOCAL.device[1], LOCAL.device[2], 22 },
		{ LOCAL.arena[1], LOCAL.arena[2], LOCAL.arena[3] + 18 },
		{ LOCAL.landmark[1], LOCAL.landmark[2], LOCAL.landmark[3] + 12 },
	}
	for _, lp in LOCAL.spots do
		table.insert(P.keepOut, { lp[1], lp[2], 42 })
	end

	-- Mining field nodes, spread without overlap.
	local f = LOCAL.field
	P.fieldLocal = f
	local placed = {}
	local function scatter(count, minDist)
		local out = {}
		local tries = 0
		while #out < count and tries < 20000 do
			tries += 1
			local ang = rand() * math.pi * 2
			local r = math.sqrt(rand())
			local x = f[1] + f[3] * r * math.cos(ang)
			local z = f[2] + f[4] * r * math.sin(ang)
			local ok = true
			for _, q in placed do
				local dx, dz = q[1] - x, q[2] - z
				local need = math.max(minDist, q[3])
				if dx * dx + dz * dz < need * need then
					ok = false
					break
				end
			end
			if ok then
				table.insert(placed, { x, z, minDist })
				table.insert(out, toWorld(center, x, z))
			end
		end
		assert(#out == count, `Layout: could not place {count} nodes on {id} (placed {#out})`)
		return out
	end
	P.nodes = {
		special = scatter(6, 26),
		energy = scatter(9, 20),
		uncommon = scatter(14, 14),
		common = scatter(30, 11),
	}

	return buildLater(P, own.seed + 77)
end

-- Built from PLANET_CENTERS: a new planet needs its place and its entry in PLANETS above, and its
-- entries in Catalog and PlanetLooks.
Layout.planets = {}
for planetId, centre in PLANET_CENTERS do
	Layout.planets[planetId] = buildPlanet(planetId, centre)
end

-- Every hidden spot of every built planet, planet by planet.
Layout.spotIds = {}
for _, planetId in Layout.placeOrder do
	local P = Layout.planets[planetId]
	if P then
		for _, spotId in { "cave", "lab", "deposit" } do
			table.insert(Layout.spotIds, planetId .. "_" .. spotId)
		end
	end
end

-- A portal's disc: how high its middle is above the ground, and its radius. The store gate has its
-- own disc; World measures that one.
Layout.portalDisc = {
	gate = { height = 10.1, radius = 9.2 },
	home = { height = 8.5, radius = 7.7 },
}
Layout.portalArrival = 12 -- studs in front of the portal at which somebody arrives

-- Where a planet's portal home stands; `facing` is the flat direction from it to the pad.
function Layout.returnPortal(planetId)
	local P = Layout.planets[planetId]
	if not P then
		return nil
	end
	return {
		pos = v(P.pad.pos.x, P.groundY, P.pad.pos.z - PORTAL_GAP),
		facing = { x = 0, z = 1 },
	}
end

-- Height of the walkable surface at a world x, z on a planet: the one truth for everything that stands,
-- lands or grows there, on the server and on every client. Beyond the edge it goes on as it was at the rim.
function Layout.groundHeight(planetId, x, z)
	local P = Layout.planets[planetId]
	local a = P.arena
	local dx, dz = x - a.center.x, z - a.center.z
	if dx * dx + dz * dz <= a.radius * a.radius then
		return P.groundY + a.height
	end
	return P.groundY + P.relief.height(x - P.center.x, z - P.center.z)
end

-- Is there ground of the planet at a world x, z?
function Layout.onLand(planetId, x, z): boolean
	local P = Layout.planets[planetId]
	return P.relief.inside(x - P.center.x, z - P.center.z) > 0
end

-- The region of a planet's outlands at a world x, z, or nil in the heartland, off the planet and on one
-- without regions.
function Layout.regionAt(planetId, x, z)
	local P = Layout.planets[planetId]
	local dx, dz = x - P.center.x, z - P.center.z
	if P.relief.at then -- a wide land: the regions are pieces of it, with the wilds between them
		local piece = P.relief.at(dx, dz)
		return piece and Layout.regionOf(planetId .. "_" .. piece.id)
	end
	local out = dx * dx + dz * dz
	if out < Outlands.INNER ^ 2 or out > P.landRadius ^ 2 then
		return nil
	end
	local angle = math.deg(math.atan2(dz, dx)) % 360
	for _, region in P.regions do
		if angle >= region.from and angle < region.to then
			return region
		end
	end
	return nil
end

-- The region with this key (in saves, and the SpotId of its chest), or nil.
function Layout.regionOf(key: string)
	for id, P in Layout.planets do
		if string.sub(key, 1, #id + 1) == id .. "_" then -- the ground of the others need not be made for this
			for _, region in P.regions do
				if region.key == key then
					return region
				end
			end
		end
	end
	return nil
end

-- True if a circle of `radius` at world x, z clears the pad, merchant, arena, device, landmark,
-- hidden spots, the mining field and all that the regions hold (used to place decorations).
function Layout.isClear(planetId, x, z, radius)
	local P = Layout.planets[planetId]
	local lx, lz = x - P.center.x, z - P.center.z
	for _, k in P.keepOut do
		local dx, dz = lx - k[1], lz - k[2]
		local r = k[3] + radius
		if dx * dx + dz * dz < r * r then
			return false
		end
	end
	local f = P.fieldLocal
	local ex = (lx - f[1]) / (f[3] + radius + 6)
	local ez = (lz - f[2]) / (f[4] + radius + 6)
	return ex * ex + ez * ez > 1
end

---------------------------------------------------------------- the ways of the Star Arena
-- Where people arrive on it: near the edge that looks to the station. `sign`: the middle of the board with the
-- times of its events. A new player looks at it: it floats at the rim of the deck between the gate of the Toxic Planet
-- and the Aura Shop, so far and so high that it hides neither them nor the star of the arena, and stands in no way.
do
	local arena = Layout.starArena
	arena.pad = v(arena.center.x - arena.far.x * 70, arena.floorY, arena.center.z - arena.far.z * 70)
	arena.sign = polar(104, -71, 517)
end

return Layout

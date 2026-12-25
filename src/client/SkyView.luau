-- What is too far away to be loaded: a simple stand-in for every open planet, the Star Arena and the station, the
-- stars and the sky's pictures. Stand-ins and stars are client parts that go along with the camera.
-- Nothing here moves by itself, so ReducedMotion needs no special case.
--
-- A planet's stand-in is its own rough shape, shrunk toward the camera: seen from there it covers
-- the same bit of sky as the real one, so the change from one to the other has no jump in it. The
-- station's is a sign instead: a bright ring that always faces the camera, the way home.
-- Near a planet its far land (FarLand) takes the place of the stand-in; the soft glow stays until one is close.
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Assets = require(Shared:WaitForChild("Assets"))
local FarShape = require(Shared:WaitForChild("FarShape"))
local PlanetLooks = require(Shared:WaitForChild("PlanetLooks"))
local FarLand = require(script.Parent:WaitForChild("FarLand"))
local State = require(script.Parent:WaitForChild("State"))

-- Roblox draws no part beyond 1,600 studs at graphics levels 4 to 10 (1,200 at level 3, 800 at 2, 500
-- at 1), whatever its size, so all of this has to stay nearer than that. Where the player has chosen
-- level 1 or 2, planets and the station come nearer still (SkyView.comeNear); the stars do not show there. Not in
-- Automatic: a strong device would lose sight of all that floats in open space behind them, finds, players, shots.
local DISTANCE = 1000 -- studs from the camera
local STAR_DISTANCE = 1550
local STAR_MIN, STAR_MAX = 3, 12 -- studs across; most are near the lower end
local DEEPEST = 1528 -- how far a stand-in's far rim may reach: in front of every star
local REACH = 1.06 -- the outermost solid piece of a stand-in, in radii, and a little room
-- The fine stars are in the sky's pictures. These few stand in front of them, for depth; they count
-- for the limit of 1,500 parts in open space.
local STARS, STARS_TOUCH = 160, 100
local MIN_ANGLE = math.rad(2.2)
local SIZE_STEP = 0.001 -- share by which a stand-in has to grow or shrink before it is sized again: less is no pixel
local MOVE = 3 -- studs the camera moves before anything is placed again
local MOVE_NEAR = 1.3 -- the same while something is drawn nearer, where one sees it lag sooner
local JUMP = 200 -- a move this long in one frame is a teleport: no fading
local FADE_FAR, FADE_NEAR = 1500, 900 -- studs from the real planet's edge, once it is loaded
local HOLD_FAR, HOLD_NEAR = 160, 20 -- the same while it is not loaded: only from near its edge is all of a planet near enough
local FRONT = 1120 -- how far the far rim of a stand-in in front may reach: behind it there is room for another
local WIDE_FAR, WIDE_NEAR = 400, 180 -- the same on a wide planet once some of it is there: the lowest graphics level draws its ground 500 studs far
local PARTLY = 850 -- studs from the middle of a planet nearer than which enough of it is loaded to hide its stand-in
local FADE_SECONDS = 0.6
local NEAREST = 250 -- so near a stand-in's front may come at the lowest graphics level: beyond the station one stands on
local UNSURE = 1.25 -- of how far parts are surely drawn: beyond that nothing is, at a level the player has chosen
local HIDDEN = 0.02 -- of an angle (radians): so much of the land beyond a body may be covered by it
local FARTHEST = 3200 -- nothing is drawn farther away to get it behind the land
local HILLTOP = 40 -- studs over the heartland: what is lower at a planet's edge hides a star
local ROCK_DEEP = 0.5 -- of a planet's radius: how deep the rock below it goes
local GROUND_BUDGET = 0.004 -- seconds of a frame for working out the ground of the planets (Layout.prepare); FarLand takes its own beside it
local SKY_ATTEMPTS = 4 -- to load the sky's pictures; after that it stays black

local SkyView = {}
SkyView.STAR_DISTANCE = STAR_DISTANCE

-- Where to draw a planet, from the camera, and how big across. `distance` is how far away it is
-- drawn (1,000 studs unless given); the angle it is seen under is the true one, but at least 2.2 degrees.
function SkyView.placement(cameraPos: Vector3, center: Vector3, realRadius: number, distance: number?): (Vector3, number)
	local drawn = distance or DISTANCE
	local toCenter = center - cameraPos
	local away = toCenter.Magnitude
	local offset = if away > 1 then toCenter * (drawn / away) else Vector3.new(0, -drawn, 0)
	local size = 2 * realRadius * drawn / math.max(away, realRadius)
	return offset, math.max(size, 2 * drawn * math.tan(MIN_ANGLE / 2))
end

-- 1,000 studs for what is far. Nearer, parts of the real planet are loaded, and two surfaces in one place
-- flicker: the stand-in goes a little in front of it, which looks the same from the camera and leaves room behind it
-- for farther bodies. From PARTLY on it goes behind instead: the loaded half hides it, and it shows only
-- what is not loaded yet. `half`: see SkyView.half.
function SkyView.drawDistance(away: number, half: number): number
	if away < PARTLY then
		return math.max(math.min(DISTANCE, 1420 / (1 + half)), away * 1.02)
	end
	return math.min(DISTANCE, away * 0.9, FRONT / (1 + half))
end

-- How far a stand-in reaches from its middle, sideways and in depth, per stud it is drawn away.
function SkyView.half(away: number, realRadius: number): number
	return REACH * math.max(realRadius / math.max(away, realRadius), math.tan(MIN_ANGLE / 2))
end

-- On a wide planet the land goes on behind the place where bodies are drawn, and one of them would stand in front of
-- hills that hide it. How far away one has to be drawn at least, for a camera `high` studs over land that ends `out`
-- studs away in that direction: nearly on the ground nothing of that is seen, from the air much.
function SkyView.behindLand(high: number, out: number): number
	if high <= 0 or out <= 0 then
		return 0
	end
	return math.min(1 / (1 / out + HIDDEN / high), FARTHEST)
end

-- Studs from a camera at x, z (from the planet's middle) to the edge of the planet in the flat direction dx, dz; 0 if
-- its land does not lie there.
function SkyView.landAhead(x: number, z: number, dx: number, dz: number, radius: number): number
	local long = math.sqrt(dx * dx + dz * dz)
	if long < 1e-3 then
		return 0
	end
	local along = -(x * dx + z * dz) / long
	local left = radius * radius - (x * x + z * z - along * along)
	return if left <= 0 then 0 else math.max(0, along + math.sqrt(left))
end

-- Does land hide a star in this direction (a unit vector), for a camera `high` studs over the heartland? Land nearer
-- than the stars does it by itself; beyond them they would shine in front of it.
function SkyView.starHidden(toward: Vector3, high: number, out: number): boolean
	local flat = math.sqrt(toward.X ^ 2 + toward.Z ^ 2)
	return high >= 0 and out > STAR_DISTANCE * 0.95 and high + toward.Y / math.max(flat, 1e-3) * out < HILLTOP
end

-- Does a planet cover a star in this direction (a unit vector), for a camera at `from`, counted from the planet's middle?
-- A land is a flat disc with a cone of rock below.
function SkyView.covers(from: Vector3, toward: Vector3, radius: number): boolean
	local flat = math.max(math.sqrt(toward.X ^ 2 + toward.Z ^ 2), 1e-3)
	local dx, dz = toward.X / flat, toward.Z / flat
	local along, aside = -(from.X * dx + from.Z * dz), math.abs(from.X * dz - from.Z * dx)
	if aside >= radius then
		return false
	end
	local half = math.sqrt(radius * radius - aside * aside)
	if along + half <= 0 then
		return false
	end
	local rise = toward.Y / flat
	local first, final = from.Y + rise * math.max(0, along - half), from.Y + rise * (along + half)
	if first >= 0 then
		return final < HILLTOP
	end
	return final > 0 or from.Y + rise * along > -radius * ROCK_DEEP * (1 - aside / radius)
end

type Arranged = { away: number, toward: Vector3, half: number, drawn: number, least: number?, near: number?, id: string? }
type Real = { id: string?, away: number, toward: Vector3, radius: number }

local function nearerFirst(a: Arranged, b: Arranged): boolean
	return a.away < b.away
end

-- Sets `drawn`, how far away to draw each body, for bodies with their true distance `away`, the
-- direction `toward` them and `half`. Where two touch in the sky, the farther one goes wholly behind
-- the nearer. That never shows as a jump: a body looks the same at any depth. `least`: see behindLand.
function SkyView.arrange(list: { Arranged })
	table.sort(list, nearerFirst)
	local deepest = 1 -- by how much too far the farthest rim lies
	for i, body in list do
		local drawn = SkyView.drawDistance(body.away, body.half)
		for j = 1, i - 1 do
			local nearer = list[j]
			if (nearer.toward - body.toward).Magnitude < nearer.half + body.half then
				drawn = math.max(drawn, nearer.drawn * (1 + nearer.half) / (1 - body.half))
			end
		end
		body.drawn = drawn
		deepest = math.max(deepest, drawn * (1 + body.half) / DEEPEST)
	end
	for _, body in list do -- all come nearer together, so their order stays
		body.drawn = if body.away < PARTLY then math.min(body.drawn, DEEPEST / (1 + body.half)) else body.drawn / deepest
		body.drawn = math.max(body.drawn, body.least or 0)
	end
end

-- Does something real lie where it would be covered if a body were drawn at `near` and not at `drawn`?
local function covered(body: Arranged, near: number, real: { Real }, sight: number): boolean
	for _, thing in real do
		local front = thing.away - thing.radius
		if front < body.drawn * (1 + body.half) and front < sight and thing.away + thing.radius > near * (1 - body.half) and thing.id ~= body.id then
			if front <= 0 or (thing.toward - body.toward).Magnitude < thing.radius / thing.away + body.half then
				return true
			end
		end
	end
	return false
end

-- Sets `near`, how far away the solid pieces of each arranged body are drawn: all within `limit`, where parts are surely
-- drawn, still in their order. It looks the same, only smaller and nearer. A body stays at `drawn` where it would cover
-- something real (`sight`: how far that may be drawn at all), its place behind a land, or one that has to stay itself:
-- if parts are not drawn as far as that, only its glow shows. Answers whether any came nearer.
function SkyView.comeNear(list: { Arranged }, limit: number, real: { Real }, sight: number): boolean
	local stays: { [Arranged]: boolean } = {}
	local function touch(a: Arranged, b: Arranged): boolean
		return (a.toward - b.toward).Magnitude < a.half + b.half
	end
	local again
	repeat
		again = false
		for i = #list, 1, -1 do
			local body = list[i]
			if stays[body] then
				continue
			end
			local near = math.min(limit / (1 + body.half), body.drawn)
			local stay = body.away < PARTLY
			for j, other in list do
				if j < i and stays[other] and touch(body, other) then
					stay = true
				elseif j > i and not stays[other] and touch(body, other) then
					near = math.min(near, (other.near :: number) * (1 - other.half) / (1 + body.half))
				end
			end
			if stay or near * (1 - body.half) < NEAREST or near < (body.least or 0) or covered(body, near, real, sight) then
				stays[body], again = true, true
				near = body.drawn
			end
			body.near = near
		end
	until not again
	for _, body in list do
		if body.near < body.drawn then
			return true
		end
	end
	return false
end

local function ramp(value: number, from: number, to: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- How much of the stand-in shows (0 to 1), by the camera's distance from the real planet's edge. It
-- stays until the real one is loaded, however late that is, but never into the arrival itself. A `wide` planet is never
-- loaded as a whole, so there it stays until the ground is near enough to be seen on every device.
function SkyView.strength(edge: number, loaded: boolean, wide: boolean?): number
	if loaded and wide then
		return ramp(edge, WIDE_NEAR, WIDE_FAR)
	elseif loaded then
		return ramp(edge, FADE_NEAR, FADE_FAR)
	end
	return ramp(edge, HOLD_NEAR, HOLD_FAR)
end

-- The tagged pieces that tell whether the real thing is loaded; they lie all over it.
-- The station has its landing pad and the plots.
local PLANET_MARKERS = { "LandingPad", "Merchant", "Arena", "SummonDevice", "HiddenSpot", "PlanetRim" }
local RIM_MARKERS = 8 -- rocks World tags round the edge of each planet
local WHOLE = 512 -- radius up to which all of a planet is loaded at once: half of StreamingTargetRadius
local PLOT_EDGE = 20 -- from a plot's middle to the station's outer edge

-- Everything that gets a stand-in; `expected` is how many tagged pieces have to be there until it goes: all, but on
-- a wide planet, which is never loaded as a whole, the first (its nearest rock comes 1,000 studs ahead of one).
function SkyView.bodies(layout): { { id: string, center: Vector3, radius: number, expected: number } }
	local function vector(p)
		return Vector3.new(p.x, p.y, p.z)
	end
	local ring = layout.station.plotRing
	local list = {
		{ id = "station", center = vector(layout.station.center), radius = ring.radius + PLOT_EDGE, expected = 1 + ring.count },
	}
	for id, planet in layout.planets do -- the open ones only
		local spots = 0 -- besides these and the rim, one each of the first four
		for _ in planet.spots do
			spots += 1
		end
		local place = layout.places[id]
		local expected = if place.radius > WHOLE then 1 else 4 + spots + RIM_MARKERS
		table.insert(list, { id = id, center = vector(place.center), radius = place.radius, expected = expected })
	end
	local arena = layout.starArena -- its pad and its rocks
	table.insert(list, { id = "star_arena", center = vector(arena.center), radius = arena.radius, expected = 1 + RIM_MARKERS })
	return list
end

---------------------------------------------------------------- building
local function skyPart(parent, name, color, material, transparency, shape)
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.Parent = parent
	return p
end

local PLAIN, NEON, ROCK = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Slate
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is its X
local CYLINDER = Enum.PartType.Cylinder

local GLOW = Assets.skin.rarity_glow.image -- white, soft to nothing at its edge
local GLOW_CLEAR = 0.3 -- transparency of a glow at full strength
local HILLS = 8 -- of a planet's stand-in
local LANDMARKS = 12 -- at most, of a planet's stand-in: it is seen from thousands of studs away

-- The largest of a planet's landmarks (FarShape.marks), in their order.
function SkyView.landmarks(marks)
	local function area(mark): number
		return mark.size[2] * math.max(mark.size[1], mark.size[3])
	end
	local sorted, kept = table.clone(marks), {}
	table.sort(sorted, function(a, b)
		return area(a) > area(b)
	end)
	for i = 1, math.min(#sorted, LANDMARKS) do
		kept[sorted[i]] = true
	end
	local out = {}
	for _, mark in marks do
		if kept[mark] then
			table.insert(out, mark)
		end
	end
	return out
end

-- A soft glow behind a body, `size` radii across. It hangs on a part of its own that nobody sees and stays far away when
-- the body comes near. Billboards are also drawn at the lowest graphics levels, where the parts are not: there it
-- still marks the place.
local function addGlow(folder, name, color, size)
	local carrier = skyPart(folder, name .. "Glow", color, PLAIN, 1)
	carrier.Size = Vector3.new(1, 1, 1)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Glow"
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Size = UDim2.fromScale(1, 1)
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = GLOW
	image.ImageColor3 = color
	image.ImageTransparency = GLOW_CLEAR
	image.Size = UDim2.fromScale(1, 1)
	image.Parent = gui
	gui.Parent = carrier
	return { part = carrier, gui = gui, image = image, size = size }
end

-- Answers a function that adds one piece to `pieces`; offset and size (x, height, z) in radii of the
-- real thing. kind: nil (a ball that may be flat), "cylinder" (standing) or "facing" (a disc that
-- shows its round side to the camera; it sits in the middle).
local function pieceMaker(folder, name, pieces)
	return function(offset, size, color, material, transparency, kind)
		local p = skyPart(folder, name, color, material, transparency, if kind then CYLINDER else nil)
		if kind then
			p.CFrame = UPRIGHT
			size = Vector3.new(size.Y, size.X, size.Z)
		else
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		table.insert(pieces, { part = p, offset = offset, size = size, clear = transparency, facing = kind == "facing" })
	end
end

-- A cyan ring: a bright disc with a black one through its middle, a small core and a glow.
local function buildStation(folder)
	local cyan, middle = Color3.fromRGB(70, 225, 255), Vector3.new(0, 0, 0)
	local pieces = {}
	local piece = pieceMaker(folder, "station", pieces)
	piece(middle, Vector3.new(2, 0.04, 2), cyan, NEON, 0, "facing")
	piece(middle, Vector3.new(1.64, 0.08, 1.64), Color3.new(), PLAIN, 0, "facing")
	piece(middle, Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(215, 250, 255), NEON, 0)
	return pieces, addGlow(folder, "station", cyan, 4)
end

-- Read off the real planet: a flat top, hills round it, a cone of rock under it, all in the colours
-- of the real one, so that nothing changes colour on arrival, and what shines on top. The second answer adds the hills
-- and the landmarks: they need the ground of the planet (Layout.prepare), and all the rest shall not wait for that.
local function buildPlanet(folder, place): ({ any }, () -> (), any)
	local look = PlanetLooks.of(place.id)
	local accent = Color3.fromRGB(place.color[1], place.color[2], place.color[3])
	local rim, under = Color3.fromRGB(table.unpack(look.rock)), Color3.fromRGB(table.unpack(look.under))
	local pieces = {}
	local piece = pieceMaker(folder, place.id, pieces)
	piece(Vector3.new(0, -0.03, 0), Vector3.new(1.86, 0.07, 1.86), rim, ROCK, 0, "cylinder")
	piece(Vector3.new(0, -0.13, 0), Vector3.new(1.8, 0.3, 1.8), under, ROCK, 0)
	piece(Vector3.new(0, -0.27, 0), Vector3.new(1.2, 0.5, 1.2), under, ROCK, 0)
	piece(Vector3.new(0, -0.4, 0), Vector3.new(0.5, 0.7, 0.5), under, ROCK, 0)
	local function addGround()
		-- the hills round the heartland, as high as the real ones and each out to where the edge is there
		local planet, radius = Layout.planets[place.id], place.radius
		for i = 1, HILLS do
			local a = (i - 0.5) / HILLS * math.pi * 2
			local x, z = math.cos(a), math.sin(a)
			local edge = planet.relief.inside(x * 0.8 * radius, z * 0.8 * radius) / radius + 0.8
			local high = 0
			for d = 0.6, 0.85, 0.06 do
				high = math.max(high, planet.relief.height(x * d * radius, z * d * radius) / radius)
			end
			piece(Vector3.new(x * (edge - 0.2), 0, z * (edge - 0.2)), Vector3.new(0.4, 2 * high + 0.03, 0.4), rim, ROCK, 0)
		end
		for _, mark in SkyView.landmarks(FarShape.marks(planet, place.id)) do
			local color = if mark.color then Color3.fromRGB(table.unpack(mark.color)) else rim
			piece(Vector3.new(table.unpack(mark.at)) / radius, Vector3.new(table.unpack(mark.size)) / radius, color, if mark.color then NEON else ROCK, 0, mark.kind)
		end
	end
	return pieces, addGround, addGlow(folder, place.id, accent, 5)
end

-- The Star Arena: a flat disc, the two pylons at its near side, and the great star with its beam over the middle.
local function buildArena(folder, arena)
	local stone, violet = Color3.fromRGB(52, 44, 82), Color3.fromRGB(150, 80, 255)
	local pieces = {}
	local piece = pieceMaker(folder, "star_arena", pieces)
	piece(Vector3.new(0, -0.03, 0), Vector3.new(2, 0.06, 2), stone, ROCK, 0, "cylinder")
	piece(Vector3.new(0, 0.005, 0), Vector3.new(1.9, 0.02, 1.9), violet, NEON, 0, "cylinder")
	piece(Vector3.new(0, 0.02, 0), Vector3.new(1.7, 0.02, 1.7), stone, ROCK, 0, "cylinder")
	piece(Vector3.new(0, -0.24, 0), Vector3.new(1.3, 0.8, 1.3), Color3.fromRGB(30, 24, 50), ROCK, 0)
	local turn = math.rad(128) -- as ArenaBuilder has them
	for _, side in { -1, 1 } do
		local x, z = arena.far.x, arena.far.z
		local cos, sin = math.cos(turn), math.sin(turn) * side
		piece(Vector3.new(x * cos - z * sin, 0.24, z * cos + x * sin) * 1.5, Vector3.new(0.12, 0.9, 0.12), violet, NEON, 0)
	end
	for _, one in arena.landmark do
		local size = Vector3.new(one.size.x, one.size.y, one.size.z) / arena.radius
		piece(Vector3.new(0, one.y / arena.radius, 0), size, Color3.fromRGB(table.unpack(one.color)), NEON, one.clear, if one.beam then "cylinder" else nil)
	end
	return pieces, addGlow(folder, "star_arena", violet, 4.5)
end

local starList: { { part: BasePart, toward: Vector3, hidden: boolean } } = {}
local function buildStars()
	local model = Instance.new("Model")
	model.Name = "Stars"
	local white = Color3.fromRGB(255, 255, 255)
	local middle = skyPart(model, "Middle", white, Enum.Material.SmoothPlastic, 1)
	middle.Size = Vector3.new(1, 1, 1)
	middle.CFrame = CFrame.new()
	model.PrimaryPart = middle
	local colors = { white, Color3.fromRGB(150, 190, 255), Color3.fromRGB(255, 205, 150), Color3.fromRGB(195, 150, 255), Color3.fromRGB(130, 225, 255) }
	local rand = Random.new(2024)
	local placed, count = 0, if UserInputService.TouchEnabled then STARS_TOUCH else STARS
	while placed < count do
		local dir = Vector3.new(rand:NextNumber(-1, 1), rand:NextNumber(-1, 1), rand:NextNumber(-1, 1))
		if dir.Magnitude > 0.1 and dir.Magnitude <= 1 then -- inside the ball, so that no direction is fuller
			placed += 1
			local size = STAR_MIN + (STAR_MAX - STAR_MIN) * rand:NextNumber(0, 1) ^ 3
			local star = skyPart(model, "Star", colors[1 + placed % #colors], Enum.Material.Neon, 0, Enum.PartType.Ball)
			star.Size = Vector3.new(size, size, size)
			star.CFrame = CFrame.new(dir.Unit * STAR_DISTANCE)
			star.Massless = true
			star.Anchored = false -- it hangs on the middle: one part to move instead of all
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1, weld.C0 = middle, star, star.CFrame
			weld.Parent = star
			table.insert(starList, { part = star, toward = dir.Unit, hidden = false })
		end
	end
	return model
end

---------------------------------------------------------------- showing
type Body = {
	id: string,
	center: Vector3,
	radius: number,
	pieces: { any },
	shine: any, -- its soft glow
	faces: boolean, -- some pieces turn toward the camera
	away: number, -- these four: see SkyView.arrange
	toward: Vector3,
	half: number,
	drawn: number,
	near: number, -- see SkyView.comeNear
	scale: number?, -- of its parts as they are now
	strength: number,
	glow: number, -- the same for its soft glow
	least: number,
	loaded: boolean,
	there: { [Instance]: boolean }, -- the tagged pieces of the real planet that are loaded
	expected: number, -- how many of those there are in all
}
local bodies: { [string]: Body } = {}
local shown: { Body } = {} -- the ones that are not faded out; filled anew each time
local stars: Model
local last = Vector3.new(1e6, 1e6, 1e6) -- where the camera was when everything was last placed
local dirty = true -- something other than the camera changed, or a fade is running

-- Fades one stand-in for a camera at `at`; true while it is still fading.
local function fade(id: string, body: Body, at: Vector3, dt: number, jumped: boolean): boolean
	local toCenter = body.center - at
	local away = toCenter.Magnitude
	body.away = away
	body.toward = toCenter / math.max(away, 1)
	body.half = SkyView.half(away, body.radius)
	local goal = SkyView.strength(away - body.radius, body.loaded, not body.faces and body.radius > WHOLE)
	if body.faces then -- half faded, the ring's black middle would show the bright disc behind it
		goal = if goal >= 0.5 then 1 else 0
	end
	-- its far land stands in front, so the stand-in can go; the glow stays as long as without it
	local glow = goal
	if not body.faces and FarLand.has(id) then
		goal = 0
		glow = math.min(glow, SkyView.strength(away - body.radius, true))
	end
	local most = if jumped then 1 else dt / FADE_SECONDS
	local strength = body.strength + math.clamp(goal - body.strength, -most, most)
	local shine = body.glow + math.clamp(glow - body.glow, -most, most)
	if strength ~= body.strength then
		body.strength = strength
		for _, piece in body.pieces do
			piece.part.Transparency = 1 - (1 - piece.clear) * strength
		end
	end
	if shine ~= body.glow then
		body.glow = shine
		body.shine.image.ImageTransparency = 1 - (1 - GLOW_CLEAR) * shine
	end
	return strength ~= goal or shine ~= glow
end

-- The scale to give something that has `now`: the same one, unless one could see the difference.
local function resized(now: number?, wanted: number): number
	return if now and math.abs(wanted / now - 1) <= SIZE_STEP then now else wanted
end

-- What is faded out stays where it is; it is placed and sized in the frame in which it comes back.
local function place(body: Body, at: Vector3)
	if body.glow > 0 then
		local offset, size = SkyView.placement(at, body.center, body.radius, body.drawn)
		local shine = body.shine
		shine.part.Position = at + offset
		local scale = resized(shine.scale, size / 2)
		if scale ~= shine.scale then
			shine.scale = scale
			shine.gui.Size = UDim2.fromScale(shine.size * scale, shine.size * scale)
			shine.gui.StudsOffset = Vector3.new(0, 0, -REACH * scale) -- away from the camera
		end
	end
	if body.strength <= 0 then
		return
	end
	local offset, size = SkyView.placement(at, body.center, body.radius, body.near)
	local middle, scale = at + offset, resized(body.scale, size / 2)
	local sized = scale ~= body.scale
	body.scale = scale
	local facing = if body.faces then CFrame.lookAt(middle, at) * CFrame.Angles(0, math.pi / 2, 0) else nil
	for _, piece in body.pieces do
		if sized then
			piece.part.Size = piece.size * scale
		end
		if piece.facing then
			piece.part.CFrame = facing
		else
			piece.part.Position = middle + piece.offset * scale
		end
	end
end

local had: { [string]: boolean } = {} -- planets whose far land was there in the last frame

-- What a camera may not see through a planet's land: bodies go behind it, the stars there are hidden.
local function behindLand(at: Vector3)
	local over: Body?
	local deep: Body?, depth = nil, 0 -- the same for a land seen from space: how far away it ends as it is drawn
	for id, body in bodies do
		if had[id] and FarLand.edge(at, body.center, body.radius) < body.radius then
			over = body
		end
		if had[id] and FarLand.deep(id) > depth then
			deep, depth = body, FarLand.deep(id)
		end
	end
	local x, z, high = 0, 0, 0
	if over then
		x, z, high = at.X - over.center.X, at.Z - over.center.Z, at.Y - over.center.Y
	end
	for id, body in bodies do
		body.least = if had[id] then FarLand.deep(id) else 0 -- its glow goes behind its own land, or the land looks hazy
	end
	for _, body in shown do
		if over and body ~= over then
			local out = SkyView.landAhead(x, z, body.toward.X, body.toward.Z, over.radius)
			body.least = math.max(body.least, SkyView.behindLand(high, out) / (1 - math.min(body.half, 0.5)))
		end
		if deep and body ~= deep and body.away > deep.away and (body.toward - deep.toward).Magnitude < body.half + deep.half then
			body.least = math.max(body.least, depth / (1 - math.min(body.half, 0.5)))
		end
	end
	for _, star in starList do
		local hidden = false
		if over then
			hidden = SkyView.starHidden(star.toward, high, SkyView.landAhead(x, z, star.toward.X, star.toward.Z, over.radius))
		end
		if deep and depth > STAR_DISTANCE * 0.95 then
			hidden = hidden or SkyView.covers(at - deep.center, star.toward, deep.radius)
		end
		if hidden ~= star.hidden then
			star.hidden = hidden
			star.part.Transparency = if hidden then 1 else 0
		end
	end
end

-- What is large and really there: the station and the places. Smaller things in space may be hidden for a moment, but only
-- just before the distance at which this graphics level stops drawing them anyway.
local real: { Real } = {}
local function lookRound(at: Vector3)
	table.clear(real)
	local function add(id: string?, center: Vector3, radius: number)
		local toCenter = center - at
		local away = toCenter.Magnitude
		table.insert(real, { id = id, away = away, toward = toCenter / math.max(away, 1), radius = radius })
	end
	add("station", bodies.station.center, bodies.station.radius)
	for _, id in Layout.placeOrder do
		local place = Layout.places[id]
		add(id, Vector3.new(place.center.x, place.center.y, place.center.z), place.radius)
	end
end

local close = false -- something is drawn nearer than it was arranged
local limit = math.huge -- how far parts are drawn, where the player has chosen that
local starsAt = Vector3.new(1e6, 1e6, 1e6)

-- Most frames end after a few comparisons.
local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local at = camera.CFrame.Position
	FarLand.step(at)
	for id in Layout.planets do
		local has = FarLand.has(id)
		if has ~= (had[id] or false) then
			had[id] = has
			dirty = true
		end
	end
	local reach, chosen = FarLand.reach()
	reach = if chosen then reach else math.huge
	if reach ~= limit then
		limit, dirty = reach, true
	end
	local moved = (at - last).Magnitude
	local still = moved <= (if close then MOVE_NEAR else MOVE)
	if still and not dirty then
		return
	end
	if not still then
		last = at
	end
	if (at - starsAt).Magnitude > MOVE then
		starsAt = at
		local middle = stars.PrimaryPart :: BasePart
		middle.CFrame = CFrame.new(at)
	end
	dirty = false
	table.clear(shown)
	for id, body in bodies do
		if fade(id, body, at, dt, moved > JUMP) then
			dirty = true
		end
		if body.strength > 0 or body.glow > 0 or had[id] then -- its far land counts, too: others go behind it
			table.insert(shown, body)
		end
	end
	behindLand(at)
	SkyView.arrange(shown)
	if limit < math.huge then
		lookRound(at)
	end
	close = limit < math.huge and SkyView.comeNear(shown, limit, real, limit * UNSURE)
	for _, body in shown do
		body.near = if close then body.near else body.drawn
		place(body, at)
	end
end

-- The real thing counts as loaded once all its tagged pieces are there, and until two of them are
-- gone: a single one can come and go at the edge of the loaded area.
local function onMarker(id: string?, inst: Instance, there: boolean)
	local body = id and bodies[id]
	if not body then
		return
	end
	body.there[inst] = there or nil
	local count = 0
	for _ in body.there do
		count += 1
	end
	local loaded = count >= body.expected or (body.loaded and count >= math.max(body.expected - 1, 1))
	if loaded ~= body.loaded then
		body.loaded = loaded
		dirty = true
	end
end

local function watchTag(tag: string)
	local function idOf(inst: Instance): string?
		return if tag == "Plot" then "station" else inst:GetAttribute("PlanetId") :: string?
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
		onMarker(idOf(inst), inst, true)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		onMarker(idOf(inst), inst, false)
	end)
	for _, inst in CollectionService:GetTagged(tag) do
		onMarker(idOf(inst), inst, true)
	end
end

-- The number in a picture's id, which the engine may spell as rbxassetid:// or as a web address.
local function pictureNumber(id: any): string?
	local text = tostring(id)
	return string.match(text, "[?&]id=(%d+)") or string.match(text, "^rbxassetid://(%d+)")
end

-- World's sky is black. The pictures go on it once all six are here, and never some of them only: a
-- sky with a face missing looks broken, a black one does not.
local function hangSky()
	-- the bare ids do not do: PreloadAsync takes those for something else than pictures and fails
	local pictures = Instance.new("Sky")
	pictures.SunTextureId, pictures.MoonTextureId = "", "" -- else they are loaded and reported too
	for face, id in Assets.sky.faces do
		pictures[face] = id
	end
	for attempt = 1, SKY_ATTEMPTS do
		local loaded = {}
		ContentProvider:PreloadAsync({ pictures }, function(id, status)
			local number = pictureNumber(id)
			if number then
				loaded[number] = status == Enum.AssetFetchStatus.Success
			end
		end)
		local complete = true
		for _, id in Assets.sky.faces do
			complete = complete and loaded[pictureNumber(id)] == true
		end
		if complete then
			local sky = Lighting:WaitForChild("SpaceSky")
			for face, id in Assets.sky.faces do
				sky[face] = id
			end
			sky.SkyboxOrientation = Vector3.new(0, Assets.sky.turn, 0)
			return
		end
		task.wait(5 * attempt)
	end
end

-- Works out the ground of all planets, a little in every frame: first what the sky shows of it, then the wilds, for the map
-- and for whoever is out there. Always next the planet nearest to the camera, which may have gone through a gate meanwhile.
local function prepareGround(grounds: { [string]: () -> () })
	local began = 0
	local function rest()
		if os.clock() - began > GROUND_BUDGET then
			task.wait()
			began = os.clock()
		end
	end
	local function round(key: string?, done: (string) -> ())
		local left = {}
		for id in grounds do
			left[id] = true
		end
		while next(left) do
			rest()
			local camera = workspace.CurrentCamera
			local at = if camera then camera.CFrame.Position else Vector3.zero
			local id, least = "", math.huge
			for other in left do
				local away = (bodies[other].center - at).Magnitude
				if away < least then
					id, least = other, away
				end
			end
			left[id] = nil
			local ok, err = pcall(function()
				Layout.prepare(id, key, rest)
				done(id)
			end)
			if not ok then
				warn(`SkyView: no ground for {id}: {err}`)
			end
		end
	end
	task.wait() -- every other module starts before
	round("regions", function(id)
		local body = bodies[id]
		local plain = #body.pieces
		grounds[id]()
		for i = plain + 1, #body.pieces do
			local piece = body.pieces[i]
			piece.part.Transparency = 1 - (1 - piece.clear) * body.strength
		end
		body.scale = nil -- so that all of it is sized
		dirty = true
	end)
	FarLand.prepare(function()
		local profile = State.get()
		return if profile then profile.unlocked else nil
	end)
	round(nil, function() end)
end

function SkyView.start()
	task.spawn(hangSky)
	local folder = Instance.new("Folder")
	folder.Name = "SkyView"
	stars = buildStars()
	stars.Parent = folder
	local grounds = {}
	for _, found in SkyView.bodies(Layout) do
		local home = found.id == "station"
		local pieces, shine
		if home then
			pieces, shine = buildStation(folder)
		elseif found.id == "star_arena" then
			pieces, shine = buildArena(folder, Layout.starArena)
		else
			pieces, grounds[found.id], shine = buildPlanet(folder, Layout.places[found.id])
		end
		bodies[found.id] = {
			id = found.id,
			center = found.center,
			radius = found.radius,
			pieces = pieces,
			shine = shine,
			faces = home,
			away = 0,
			toward = Vector3.new(0, 0, 0),
			half = 0,
			drawn = DISTANCE,
			near = DISTANCE,
			strength = 1,
			glow = 1,
			least = 0,
			loaded = false,
			there = {},
			expected = found.expected,
		}
	end
	for _, tag in PLANET_MARKERS do
		watchTag(tag)
	end
	watchTag("Plot")
	step(0)
	folder.Parent = workspace
	RunService.RenderStepped:Connect(step)
	task.spawn(prepareGround, grounds)
end

return SkyView

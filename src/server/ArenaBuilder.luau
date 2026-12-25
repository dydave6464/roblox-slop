-- Builds the Star Arena (Layout.starArena): a round floor in open space with a low broken rim, two tall
-- crystal pylons beside the way in and rocks around it. Empty between the events; what those need they bring along.
-- The giant guardian lies beyond the side away from the station, and its body goes round the edge on the left as one
-- looks there, 103 to 140 studs from the middle and 17 below to 26 above the floor. Nothing may stand there, nor
-- on the edge before it: shots at the body go close over the floor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.Layout)
local Parts = require(script.Parent.WorldParts)

local ArenaBuilder = {}

local C, M, PI = Color3.fromRGB, Enum.Material, math.pi
local PLACE = "star_arena"

local STONE, STONE_LIGHT, ROCK, DEEP = C(62, 52, 98), C(84, 70, 132), C(66, 54, 102), C(44, 36, 72)
local VIOLET, TEAL, GOLD = C(150, 80, 255), C(50, 190, 220), C(255, 180, 70)
local OPEN = 42 -- degrees to each side of the far direction without a rim
local RIM = { -- degrees from the far direction, to the right; the left is broken away; { from, to, height }
	{ 48, 62, 2.2 },
	{ 65, 88, 3.4 },
	{ 94, 104, 1.8 },
	{ 108, 130, 3 },
	{ 137, 152, 2.4 },
}
local PYLON = { angle = 128, radius = 150 }

-- A clear crystal with a glowing one in it, standing on `cf`.
local function shard(parent, cf, height, width, color)
	Parts.shard(parent, cf, height, width, color, M.Glass, { t = 0.3 }, height > 40)
	Parts.shard(parent, cf, height * 0.93, width * 0.45, color, M.Neon, { deco = true })
end

local function sign(parent, name: string, cf: CFrame, size: Vector3, big: boolean)
	local screen = Parts.part(parent, cf, size, C(12, 10, 26), M.SmoothPlastic, { deco = true, name = name, t = if big then 1 else 0.1 })
	screen:SetAttribute("Big", big)
	Parts.tag(screen, "ArenaSign") -- its text is drawn by each client (ArenaSigns)
	return screen
end

function ArenaBuilder.build(region)
	local spec = Layout.starArena
	local middle = Vector3.new(spec.center.x, spec.floorY, spec.center.z)
	-- its -Z looks away from the station, to the open side
	local base = CFrame.lookAt(middle, middle + Vector3.new(spec.far.x, 0, spec.far.z))
	local r = spec.radius
	-- degrees from the open side, to the right
	local function around(degrees: number, radius: number, y: number): CFrame
		return base * CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(0, y, -radius)
	end

	local floor = Parts.folder(region, "Floor")
	Parts.upCyl(floor, base * CFrame.new(0, -3, 0), 6, r * 2, STONE, M.Slate, { name = "Floor" })
	-- what is on the floor lies in it: nobody should stumble in a fight
	Parts.upCyl(floor, base * CFrame.new(0, 0.05, 0), 0.1, r * 2 - 16, STONE_LIGHT, M.Slate, { deco = true })
	Parts.upCyl(floor, base * CFrame.new(0, 0.1, 0), 0.1, r * 1.24, STONE, M.Slate, { deco = true })
	Parts.upCyl(floor, base * CFrame.new(0, 0.14, 0), 0.1, 36, DEEP, M.Basalt, { deco = true })
	Parts.ring(floor, base * CFrame.new(0, 0.18, 0), 18.4, 28, 4.3, 0.12, 0.7, GOLD, M.Neon, { deco = true })
	Parts.ring(floor, base * CFrame.new(0, 0.16, 0), r * 0.62, 44, 9, 0.12, 0.6, VIOLET, M.Neon, { deco = true })
	Parts.ring(floor, base * CFrame.new(0, 0.06, 0), r - 3, 60, 10.3, 0.4, 0.8, VIOLET, M.Neon, { deco = true })
	-- an eight-pointed star between the two inner rings
	for i = 0, 15 do
		local long = i % 2 == 0
		local a, b = around(i * 22.5, if long then r * 0.61 else 30, 0.17), around((i + 1) * 22.5, if long then 30 else r * 0.61, 0.17)
		Parts.part(floor, CFrame.lookAt((a.Position + b.Position) / 2, b.Position), Vector3.new(0.6, 0.12, (a.Position - b.Position).Magnitude), TEAL, M.Neon, { deco = true })
	end

	local rim = Parts.folder(region, "Rim")
	for _, piece in RIM do
		local from, to, height = piece[1], piece[2], piece[3]
		local count = math.ceil((to - from) / 8)
		for i = 1, count do
			local at = from + (to - from) * (i - 0.5) / count
			local long = 2 * PI * (r - 1) * (to - from) / count / 360 + 0.6
			Parts.part(rim, around(at, r - 1.4, height / 2 - 0.3), Vector3.new(long, height + 0.6, 2.6), ROCK, M.Slate)
			Parts.part(rim, around(at, r - 1.4, height + 0.08), Vector3.new(long, 0.16, 0.7), VIOLET, M.Neon, { deco = true })
		end
	end

	local under = Parts.folder(region, "Under")
	Parts.upCyl(under, base * CFrame.new(0, -11, 0), 10, r * 1.76, ROCK, M.Slate, { collide = false })
	Parts.upCyl(under, base * CFrame.new(0, -22, 0), 14, r * 1.36, DEEP, M.Slate, { collide = false })
	Parts.ball(under, base * CFrame.new(0, -37, 0), Vector3.new(r * 1.05, 66, r * 1.05), DEEP, M.Slate, { collide = false })
	for i = 0, 9 do
		local tall = 26 + (i * 7) % 5 * 5
		local at = around(i * 36 + 12, r * (0.42 + (i % 3) * 0.16), -20)
		Parts.shard(under, at * CFrame.Angles(PI + 0.18, 0, 0), tall, 7 + i % 3 * 2, if i % 2 == 0 then VIOLET else TEAL, M.Glass, { t = 0.15, deco = true })
	end

	-- the two pylons beside the way in: what one sees of the arena from the station
	local pylons = Parts.folder(region, "Pylons")
	for _, side in { -1, 1 } do
		local at = around(side * PYLON.angle, PYLON.radius, -16)
		shard(pylons, at * CFrame.Angles(-0.1, 0, 0), 92, 11, VIOLET)
		shard(pylons, at * CFrame.new(side * 9, 0, 3) * CFrame.Angles(0, 0, -side * 0.24), 50, 7, TEAL)
		shard(pylons, at * CFrame.new(-side * 8, 0, 2) * CFrame.Angles(0, 0, side * 0.3), 38, 6, VIOLET)
		local lamp = Parts.anchor(pylons, at * CFrame.new(0, 60, -8), nil, "PylonLight")
		Parts.light(lamp, VIOLET, 0.8, 60)
	end
	for i = 0, 3 do
		Parts.light(Parts.anchor(floor, around(i * 90 + 45, r * 0.55, 14), nil, "FloorLight"), C(190, 170, 255), 0.7, 60)
	end

	local landmark = Parts.folder(region, "Landmark")
	for _, piece in spec.landmark do
		local at, size, color = CFrame.new(middle + Vector3.new(0, piece.y, 0)), piece.size, C(table.unpack(piece.color))
		if piece.beam then
			Parts.upCyl(landmark, at, size.y, size.x, color, M.Neon, { deco = true, name = "Beam", t = piece.clear })
		else
			Parts.ball(landmark, at, Vector3.new(size.x, size.y, size.z), color, M.Neon, { deco = true, name = "Star", t = piece.clear })
		end
	end

	local rocks = Parts.folder(region, "Rocks")
	for i = 0, 7 do
		local degrees = i * 45 + 22
		local wide = 12 + (i * 5) % 7 * 2
		local rock = Parts.ball(rocks, around(degrees, r + 26 + i % 3 * 8, -34 - i % 4 * 9) * CFrame.Angles(i, i * 2, 0), Vector3.new(wide, wide * 0.7, wide * 1.2), ROCK, M.Slate, { collide = false })
		Parts.tag(rock, "PlanetRim", { PlanetId = PLACE }) -- tells SkyView that the arena is loaded all round
	end

	local at = spec.pad
	local pad = Parts.upCyl(region, CFrame.new(at.x, at.y - 0.4, at.z), 1, 28, STONE_LIGHT, M.Metal, { name = "Pad" })
	Parts.tag(pad, "LandingPad", { PlanetId = PLACE })
	Parts.ring(region, CFrame.new(at.x, at.y + 0.16, at.z), 13.4, 24, 3.6, 0.12, 0.6, TEAL, M.Neon, { deco = true })

	sign(region, "ArenaSign", base * CFrame.new(0, 40, 0), Vector3.new(1, 1, 1), true)
	return region
end

-- The board with the times of the events that floats at the rim of the station's deck, turned to who stands on the spawn pad.
function ArenaBuilder.board(parent)
	local p, to = Layout.starArena.sign, Layout.station.center
	local at = Vector3.new(p.x, p.y, p.z)
	local base = CFrame.lookAt(at, Vector3.new(to.x, p.y, to.z)) * CFrame.Angles(-0.1, 0, 0) -- its front (-Z) looks at the pad
	local model = Instance.new("Model")
	model.Name = "ArenaBoard"
	for _, side in { -1, 1 } do
		Parts.part(model, base * CFrame.new(side * 13.3, 0, 0), Vector3.new(0.7, 13.3, 0.8), VIOLET, M.Neon, { deco = true })
		Parts.part(model, base * CFrame.new(0, side * 6.4, 0), Vector3.new(25.9, 0.7, 0.9), C(36, 42, 58), M.Metal, { deco = true })
	end
	sign(model, "ArenaSign", base, Vector3.new(25.9, 12.24, 0.4), false)
	Parts.atomic(model)
	model.Parent = parent
	return model
end

return ArenaBuilder

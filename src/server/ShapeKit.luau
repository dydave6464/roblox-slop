--[[ Shapes that no single part has: pointed crystals, horns, broken stone. They are put together from wedges and blocks
and then melted into one part per material (GeometryService), once for the whole server; whatever wears such a shape gets a
clone of it, turned and sized its own way. So a crystal of forty faces is one part. MineralShapes and HeartShapes draw
with this. Melting takes the engine a moment: a shape stands in the world some seconds after it was asked for, first on the
first planet, then where somebody is or flies to. ]]
local GeometryService = game:GetService("GeometryService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
local NodeLooks = require(script.Parent.NodeLooks)

local ShapeKit = {}

local PI = math.pi
local V, CF, A = Vector3.new, CFrame.new, CFrame.Angles
local UP = Vector3.yAxis

---------------------------------------------------------------- the pieces
--[[ A body is what one part is melted from: { mat, pieces = { { class, cf, size, color, shape? } }, ... }. o:
refl, t (transparency)
glow: it is light and stops nobody
solid: "hull" (when none is given): as if a cloth were pulled tight round it; "exact": its branches one by one, for what
one walks or flies between; "none"
tint: it wears the colour of the part and not those of its pieces, so that one shape serves in many colours
name: of the part ]]
local function body(mat: Enum.Material, o)
	o = o or {}
	local glow = o.glow == true
	return {
		mat = mat,
		pieces = {},
		refl = o.refl,
		t = o.t,
		glow = glow,
		solid = o.solid or (if glow then "none" else "hull"),
		tint = o.tint == true,
		name = o.name or (if glow then "Glow" else "Shape"),
	}
end

local function add(b, class: string, cf: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?)
	table.insert(b.pieces, { class = class, cf = cf, size = size, color = color, shape = shape })
end

-- A frame at `foot` whose up axis is `dir`, turned by `turn` round it.
local function along(foot: Vector3, dir: Vector3, turn: number): CFrame
	local up = dir.Unit
	local side = if math.abs(up.Y) > 0.99 then Vector3.xAxis else up:Cross(UP).Unit
	return CFrame.fromMatrix(foot, side, up) * A(0, turn, 0)
end

-- A pyramid on cf: w by d at its foot, its point h over the middle. CornerWedges are high at +X, -Z.
local function pyramid(b, cf: CFrame, w: number, d: number, h: number, color: Color3)
	for i = 0, 3 do
		local x, z = if i % 2 == 0 then w / 2 else d / 2, if i % 2 == 0 then d / 2 else w / 2
		add(b, "CornerWedgePart", cf * A(0, i * PI / 2, 0) * CF(-x / 2, h / 2, z / 2), V(x, h, z), color)
	end
end

-- A blade with four edges, widest at `waist` of its length; without a waist it is widest at its foot.
local function blade(b, foot: Vector3, dir: Vector3, h: number, w: number, d: number, color: Color3, turn: number?, waist: number?)
	local cf, at = along(foot, dir, turn or 0), waist or 0
	pyramid(b, cf * CF(0, h * at, 0), w, d, h * (1 - at), color)
	if at > 0 then
		pyramid(b, cf * CF(0, h * at, 0) * A(PI, 0, 0), w, d, h * at, color)
	end
end

-- A six-sided crystal: a straight body w wide and a point that is `tip` of its length.
local ROOT3 = math.sqrt(3)
local function crystal(b, foot: Vector3, dir: Vector3, h: number, w: number, color: Color3, tipColor: Color3?, turn: number?, tip: number?)
	local cf, share = along(foot, dir, turn or 0), tip or 0.36
	local side, straight = w / 2, h * (1 - share)
	for i = 0, 2 do
		local face = cf * A(0, i * PI / 3, 0)
		add(b, "Part", face * CF(0, straight / 2, 0), V(side, straight, side * ROOT3), color)
		pyramid(b, face * CF(0, straight, 0), side, side * ROOT3, h * share, tipColor or color)
	end
end

-- Pointed at both ends, six-sided, as the long crystal in the bag.
local function spindle(b, foot: Vector3, dir: Vector3, h: number, w: number, color: Color3, waist: number, turn: number?, lower: Color3?)
	local cf, side = along(foot, dir, turn or 0) * CF(0, h * waist, 0), w / 2
	for i = 0, 2 do
		local face = cf * A(0, i * PI / 3, 0)
		pyramid(b, face, side, side * ROOT3, h * (1 - waist), color)
		pyramid(b, face * A(PI, 0, 0), side, side * ROOT3, h * waist, lower or color)
	end
end

-- A broken lump: slabs on their corners, stuck into each other, so that no side of it is a large flat square.
local LUMP = {
	{ A(0.62, 0.2, 0.5), V(0.86, 0.5, 0.7), V(0, -0.04, 0) },
	{ A(-0.55, 0.9, 0.4), V(0.62, 0.82, 0.52), V(0.05, 0.06, -0.05) },
	{ A(0.3, 1.7, -0.75), V(0.56, 0.66, 0.8), V(-0.06, 0, 0.05) },
	{ A(-0.9, 2.5, 0.2), V(0.78, 0.46, 0.64), V(0.04, 0.02, 0.07) },
	{ A(0.15, 0.6, 1.1), V(0.6, 0.72, 0.46), V(-0.05, 0.08, -0.04) },
}
local function lump(b, at: Vector3, size: Vector3, color: Color3, turn: number, second: Color3?)
	local base = CF(at) * A(0, turn, 0)
	for i, one in LUMP do
		add(b, "Part", base * CF(size * one[3]) * one[1], size * one[2], if i % 2 == 0 and second then second else color)
	end
end

local function ball(b, at: Vector3, d: number, color: Color3)
	add(b, "Part", CF(at), V(d, d, d), color, Enum.PartType.Ball)
end

-- out from the middle at angle a, `lean` studs aside for one up
local function lean(a: number, by: number): Vector3
	return V(math.cos(a) * by, 1, math.sin(a) * by)
end
local function round(a: number, r: number, y: number): Vector3
	return V(math.cos(a) * r, y, math.sin(a) * r)
end

-- A claw or a horn: blades that overlap along a bow in the plane of angle a, from `foot`, leaning `from` at first and `to`
-- at its tip (radians from upright, outward). Answers where its last blade begins and which way that points.
local function claw(b, foot: Vector3, a: number, from: number, to: number, long: number, w: number, color: Color3, steps: number, tip: Color3?): (Vector3, Vector3)
	local at, h, way = foot, long / (steps + 0.9), UP
	for i = 1, steps do
		local t = (i - 1) / (steps - 1)
		local bow = from + (to - from) * t
		local dir = V(math.cos(a) * math.sin(bow), math.cos(bow), math.sin(a) * math.sin(bow))
		local wide = w * (1.12 - 0.68 * t)
		if i == steps then
			blade(b, at - dir * h * 0.6, dir, h * 2.5, wide * 1.12, wide, tip or color, -a, 0.24)
		else
			blade(b, at - dir * h * 0.9, dir, h * 2.8, wide * 1.12, wide, color, -a, 0.42)
			at += dir * h
		end
		way = dir
	end
	return at, way
end

-- What draw(b) puts on a body then lies in the frame `cf`.
local function within(b, cf: CFrame, draw)
	local first = #b.pieces + 1
	draw(b)
	for i = first, #b.pieces do
		b.pieces[i].cf = cf * b.pieces[i].cf
	end
end

ShapeKit.body, ShapeKit.add, ShapeKit.along, ShapeKit.within = body, add, along, within
ShapeKit.pyramid, ShapeKit.blade, ShapeKit.crystal, ShapeKit.spindle = pyramid, blade, crystal, spindle
ShapeKit.lump, ShapeKit.ball, ShapeKit.claw = lump, ball, claw
ShapeKit.lean, ShapeKit.round = lean, round

---------------------------------------------------------------- melting them
local FIDELITY = { hull = Enum.CollisionFidelity.Hull, exact = Enum.CollisionFidelity.PreciseConvexDecomposition, none = Enum.CollisionFidelity.Box }

local function partOf(piece, b, cf: CFrame): BasePart
	local p = Instance.new(piece.class)
	p.Anchored = true
	p.Size = piece.size
	p.CFrame = cf
	p.Color = piece.color
	p.Material = b.mat
	if piece.shape then
		p.Shape = piece.shape
	end
	return p
end

local function finish(p: BasePart, b)
	p.Anchored = true
	p.Reflectance = b.refl or 0
	p.Transparency = b.t or 0
	p.CanCollide = b.solid ~= "none"
	p.CanQuery = p.CanCollide
	p.CanTouch = false
	p.Name = b.name
end

-- One part out of the pieces of a body, and where it lies. Yields.
local function melt(b): (BasePart, CFrame)
	local first = b.pieces[1].cf
	local parts = {}
	for i, piece in b.pieces do
		parts[i] = partOf(piece, b, first:ToObjectSpace(piece.cf)) -- the answer comes in the axes of the first one
	end
	local made = GeometryService:UnionAsync(table.remove(parts, 1), parts, {
		CollisionFidelity = FIDELITY[b.solid],
		RenderFidelity = Enum.RenderFidelity.Automatic,
		SplitApart = false,
	})[1]
	made.UsePartColor = b.tint
	finish(made, b)
	return made, first * made.CFrame
end

-- What stands for a shape that the engine did not make: the largest pieces of what is solid of it, as parts of their own.
local MOST_PIECES = { 8, 4 } -- of its first body, which is its trunk, and of each other one
local function plainPieces(bodies)
	local parts = {}
	for i, b in bodies do
		if b.solid ~= "none" then
			local pieces = table.clone(b.pieces)
			table.sort(pieces, function(one, other)
				return one.size.X * one.size.Y * one.size.Z > other.size.X * other.size.Y * other.size.Z
			end)
			for k = 1, math.min(MOST_PIECES[math.min(i, 2)], #pieces) do
				local made = partOf(pieces[k], b, CFrame.identity)
				finish(made, b)
				table.insert(parts, { made = made, at = pieces[k].cf, middle = CFrame.identity, body = i, tint = b.tint })
			end
		end
	end
	return parts
end

local melted = {} -- key -> { parts = { { made, at, middle, body, tint } }?, waiting = { function }? }
local line, running = {}, 0 -- what is to be melted, in the order in which the world asked for it
local AT_ONCE = 3 -- more would hold up the server's first frames
local TRIES, PAUSE = 3, 5 -- how often the engine is asked for a shape, and the seconds before it is asked again
local PATIENCE = 30 -- seconds after which an answer counts as none, so that the others get their turn

--[[ Whose turn it is: the first planet's, where everybody begins; then the planet nearest to somebody, or to where he will be
if he flies on as he does. What two planets wear goes by the one whose turn comes sooner. ]]
local FIRST_PLANET = "crystal"
local AHEAD = 10 -- seconds of flight
local function planetAt(position: Vector3): string
	local best, nearest = FIRST_PLANET, math.huge
	for id, planet in Layout.planets do
		local far = (position - Vector3.new(planet.center.x, planet.center.y, planet.center.z)).Magnitude
		if far < nearest then
			best, nearest = id, far
		end
	end
	return best
end
local function takeNext()
	local turns = {} -- planet -> studs to whoever is nearest; the smallest is first
	for id, planet in Layout.planets do
		local centre, nearest = Vector3.new(planet.center.x, planet.center.y, planet.center.z), math.huge
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				nearest = math.min(nearest, (root.Position - centre).Magnitude, (root.Position + root.AssemblyLinearVelocity * AHEAD - centre).Magnitude)
			end
		end
		turns[id] = if id == FIRST_PLANET then -1 else nearest
	end
	local best, soonest = 1, math.huge
	for i, job in line do
		for id in job.entry.planets do
			if turns[id] < soonest then
				best, soonest = i, turns[id]
			end
		end
	end
	return table.remove(line, best)
end

local nextInLine

local function settle(entry, parts)
	local waiting = entry.waiting
	entry.parts, entry.waiting = parts, nil
	for _, put in waiting do
		put(parts)
	end
end

local function start(job)
	running += 1
	job.tries += 1
	local open = true
	local function answer(ok: boolean, result)
		if ok and job.entry.waiting then
			settle(job.entry, result) -- also when it comes after its time
		end
		if not open then
			return
		end
		open = false
		running -= 1
		if job.entry.waiting then
			if job.tries < TRIES then
				task.delay(PAUSE * job.tries, function()
					if job.entry.waiting then
						table.insert(line, job)
						nextInLine()
					end
				end)
			else
				warn(`ShapeKit: {job.key} could not be made: {result}`)
				settle(job.entry, nil)
			end
		end
		nextInLine()
	end
	task.delay(PATIENCE, answer, false, "no answer")
	task.spawn(function()
		answer(pcall(function()
			local parts = {}
			for i, b in job.make() do
				local made, at = melt(b)
				parts[i] = { made = made, at = at, middle = made.CFrame:ToObjectSpace(made.ExtentsCFrame), body = i, tint = b.tint }
			end
			return parts
		end))
	end)
end

function nextInLine()
	while running < AT_ONCE and line[1] do
		start(takeNext())
	end
end

-- Calls put(parts) with the melted parts of a shape, at once or when they are ready; with nil if the engine makes none.
-- `make` answers the bodies; it is asked once for each `key`. at: where it is to stand.
local function whenMelted(key: string, make, at: Vector3, put)
	local entry = melted[key]
	if entry and entry.waiting then
		entry.planets[planetAt(at)] = true
	end
	if not entry then
		entry = { waiting = { put }, planets = { [planetAt(at)] = true } }
		melted[key] = entry
		table.insert(line, { key = key, make = make, entry = entry, tries = 0 })
		nextInLine()
	elseif entry.waiting then
		table.insert(entry.waiting, put)
	else
		put(entry.parts)
	end
end

--[[ A shape may come seconds after somebody has walked to where it is to stand. It is seen at once, but solid only when
nobody is within it any more, so that it shuts nobody in. `middle` is the frame its box lies round; `change` lets one change
the part (NodeLooks). ]]
local AROUND = Vector3.new(6, 8, 6) -- so much is a character larger than its middle, in all
local LOOK_AGAIN = 0.5 -- seconds
local function solidWhenFree(p: BasePart, middle: CFrame, change)
	local met = false
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local at, half = middle:PointToObjectSpace(root.Position), (p.Size + AROUND) / 2
			met = met or (math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z)
		end
	end
	if not met then
		return
	end
	p.CanCollide = false
	local function again()
		if not p.Parent then
			return
		end
		local within = OverlapParams.new()
		within.FilterType = Enum.RaycastFilterType.Include
		local all = {}
		for _, player in Players:GetPlayers() do
			table.insert(all, player.Character)
		end
		within.FilterDescendantsInstances = all
		-- a planet comes into the world when it is whole (World)
		if not p:IsDescendantOf(Workspace) or #Workspace:GetPartsInPart(p, within) > 0 then
			task.delay(LOOK_AGAIN, again)
		else
			change(function()
				p.CanCollide = true
			end)
		end
	end
	task.delay(LOOK_AGAIN, again)
end

local function atOnce(alter)
	alter()
end

local function place(parts, parent: Instance, ground: CFrame, scale: number, o, change)
	for _, one in parts do
		local p = one.made:Clone()
		p.Size = one.made.Size * scale
		p.CFrame = ground * CFrame.new(one.at.Position * scale) * one.at.Rotation
		p.CastShadow = o.shadow == true and p.CanCollide
		if o.colors and one.tint then
			p.Color = o.colors[one.body] or o.colors[1]
		end
		p.Parent = parent
		if p.CanCollide then
			solidWhenFree(p, p.CFrame * (one.middle.Rotation + one.middle.Position * scale), change or atOnce)
		end
	end
end

--[[ Stands a shape under `parent` on `ground` (its up is up), `scale` times as large as it is drawn. o:
shadow: it is large. What is solid of it throws one, and its largest pieces stand there if the engine melts none
colors: of the bodies with a tint, one for each body or one for all ]]
function ShapeKit.stand(parent: Instance, key: string, make, ground: CFrame, scale: number, o)
	o = o or {}
	whenMelted(key, make, ground.Position, function(parts)
		if parts or o.shadow then
			place(parts or plainPieces(make()), parent, ground, scale, o)
		end
	end)
end

-- The same for what one mines: the shape hangs under its node, which is unseen from then on. Until the shape is there, and
-- for good if the engine makes none, the node shows itself.
function ShapeKit.dress(node: BasePart, key: string, make, ground: CFrame, scale: number, o)
	whenMelted(key, make, ground.Position, function(parts)
		if parts then
			NodeLooks.change(node, function()
				node.Transparency = 1
				node.CanCollide = false
				node.CastShadow = false
				place(parts, node, ground, scale, o, function(alter)
					NodeLooks.change(node, alter)
				end)
			end)
		end
	end)
end

return ShapeKit

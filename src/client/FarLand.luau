-- The far land: a near planet's ground as a coarse net (FarShape), made on this client, for all the places where
-- the engine draws no Terrain.
--
-- What the engine does by itself (measured December 2026): of Terrain that is not streamed it draws a coarse picture,
-- on every planet and however far the player is. But like everything else that picture ends at the draw distance: about
-- 600 studs at the lowest graphics level, 1,600 at the fourth. A planet is wider than that: it would end in a jagged
-- edge, and from space not be there at all.
--
-- The draw distance counts to a part's box. So each patch of the net has a box of up to 2,000 studs, made by two
-- specks at its corners, and is drawn from nearly everywhere on the planet. What is beyond the draw distance all the
-- same is drawn smaller and nearer, which looks exactly the same from the camera.
--
-- From space a planet is one single mesh instead: with a scale of its own for each patch a far one would stand in
-- front of a nearer hill (up to 14 % of the picture 800 studs from the edge, 2 % at 300). Nothing of a land is ever drawn
-- nearer than the draw distance, or its own place: it would cover what is really there.
--
-- On the planet the net lies a little below the ground: whatever Terrain is drawn hides it, so there is no hole and
-- nothing to switch. Only near the camera a patch goes, once its real ground is loaded: a coarse triangle that
-- sticks out of a valley would show there. Nothing here is solid, casts a shadow or can be hit by a ray.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FarShape = require(Shared:WaitForChild("FarShape"))
local Layout = require(Shared:WaitForChild("Layout"))
local Outlands = require(Shared:WaitForChild("Outlands"))
local PlanetLooks = require(Shared:WaitForChild("PlanetLooks"))

local BEGIN, FORGET = 4500, 6500 -- studs from a planet's edge at which its land is made, and given up again
local BUDGET, BUDGET_NEAR = 0.002, 0.0035 -- seconds of making in one frame, of all lands together; the second while somebody stands there without it
local BUDGET_AHEAD = 0.001 -- the same while only numbers are worked out that nobody waits for
local LOOK = 5 -- seconds from one look for newly unlocked planets to the next
local AT_ONCE = 3 -- meshes that are finished at the same time: each takes the engine a few frames
local AGAIN, AGAIN_MOST = 15, 5 -- seconds until a land that failed is tried again, each time twice as long, so many times over
local DRAWN = { 480, 780, 1150, 1550 } -- how far the graphics levels 1, 2, 3 and 4 or more draw, and a little room
local WIDE = 2000 -- studs of a patch's box; the engine takes no part over 2,048
local WIDEST = 2040 -- so large the mesh of a whole land is drawn at most,
local HALF = 0.5 -- and it is made in this scale
local LEAVE, ROOM = 400, 60 -- studs from the edge where the patches give way to it at the earliest, and back again so much nearer
local LAST = 200 -- so near it goes even if the patches are not all made: it would lie above the ground one stands on
local HIGH = 400 -- studs over the land from which one counts as away from it
local MARK_TRUE, MARK_LIMIT = 800, 1400 -- landmarks are parts without a wide box: beyond the first they come nearer, up to the second
local BEHIND, STAND_IN = 240, 1120 -- a land is drawn so far behind the middle of the station, which itself is never drawn beyond the second
local KEEP = 0.02 -- a scale that is off by less than this share stays: at any scale a patch looks the same
local LATE = 0.1 -- so far off, a size does not wait for its turn: after a jump
local RESIZE = 24 -- parts that get a new size in one frame: from afar all of them would want one in the same
local JUMP = 200 -- studs in one frame that are no flight
local STILL, STILL_FAR = 0.3, 3 -- studs the camera moves before anything moves, near a planet and far from all
local ASK = 24 -- places a frame at which the ground is looked for,
local ASK_EACH = 6 -- so many of one patch at a time,
local ASK_PATCHES = 12 -- and patches a frame
local SETTLE = 0.6 -- seconds from the ground being loaded until its patch goes: the engine has to draw it first
local SURE = 500 -- a patch goes only if all of it is so near that the lowest level draws the Terrain there

local FarLand = {}

---------------------------------------------------------------- rules
-- How far parts are surely drawn at the graphics level a player has chosen (1 to 10). 0 is Automatic: then nobody can
-- tell, and it counts as the lowest.
function FarLand.limit(level: number): number
	return DRAWN[math.clamp(level, 1, #DRAWN)]
end

-- The scale at which something whose box is so far away is drawn: its own size as long as that is within `reach`.
function FarLand.scale(box: number, reach: number): number
	return math.min(1, reach / math.max(box, 1))
end

-- So far away a land has to begin so as not to cover the station; 0 if that does not lie in front of it.
function FarLand.front(at: Vector3, center: Vector3, radius: number, station: Vector3, reach: number): number
	local toStation, toCenter = station - at, center - at
	local near, away = toStation.Magnitude, toCenter.Magnitude
	if near >= away then
		return 0
	end
	local apart = (toStation / math.max(near, 1) - toCenter / away).Magnitude
	return if apart < reach / math.max(near, reach) + radius / math.max(away, radius) then math.min(near, STAND_IN) + BEHIND else 0
end

-- The scale of a landmark on a planet one is on or near: true up to MARK_TRUE, never drawn beyond MARK_LIMIT.
function FarLand.markScale(away: number): number
	if away <= MARK_TRUE then
		return 1
	end
	local room = MARK_LIMIT - MARK_TRUE
	return (MARK_TRUE + room * (1 - math.exp(-(away - MARK_TRUE) / room))) / away
end

-- The box of a patch along one axis, on a planet that reaches from -reach to reach: up to WIDE studs with the patch
-- in it, its middle as near to the planet's as that allows.
function FarLand.box(low: number, high: number, reach: number): (number, number)
	local wide = math.max(math.min(WIDE, 2 * reach), high - low)
	local from = math.clamp(-wide / 2, high - wide, low)
	return from, from + wide
end

local function outside(value: number, low: number, high: number): number
	return math.max(low - value, 0, value - high)
end

local function farther(value: number, low: number, high: number): number
	return math.max(math.abs(value - low), math.abs(value - high))
end

-- Studs from `at` to the nearest and to the farthest place of a box.
function FarLand.distances(at: Vector3, low: Vector3, high: Vector3): (number, number)
	return Vector3.new(outside(at.X, low.X, high.X), outside(at.Y, low.Y, high.Y), outside(at.Z, low.Z, high.Z)).Magnitude,
		Vector3.new(farther(at.X, low.X, high.X), farther(at.Y, low.Y, high.Y), farther(at.Z, low.Z, high.Z)).Magnitude
end

-- How far a camera is from a planet's land: 0 over it, up to HIGH above.
function FarLand.edge(at: Vector3, center: Vector3, radius: number): number
	local out = math.max(0, Vector3.new(at.X - center.X, 0, at.Z - center.Z).Magnitude - radius)
	local over = math.max(0, math.abs(at.Y - center.Y) - HIGH)
	return math.sqrt(out * out + over * over)
end

---------------------------------------------------------------- making
type Patch = {
	part: BasePart,
	mark: boolean, -- a landmark, no ground
	turn: CFrame, -- of the part
	size: Vector3, -- of the part, along its own axes
	middle: Vector3, -- of the part, from the planet's middle
	boxLow: Vector3, -- the part's box, in the world
	boxHigh: Vector3,
	low: Vector3, -- what is seen of it, in the world
	high: Vector3,
	probes: { Vector3 }, -- places of its ground in the world; none: it always shows
	asked: number, -- the one that is looked at next
	whole: number, -- how many in a row were there
	since: number, -- when all of them were there first
	hidden: boolean,
	scale: number, -- as drawn now
	new: boolean, -- not drawn yet
	on: Patch?, -- of a landmark: the ground it stands on
}
type Land = {
	id: string,
	center: Vector3,
	radius: number,
	patches: { Patch },
	folder: Folder,
	gone: boolean,
	made: boolean,
	whole: { part: BasePart, size: Vector3, middle: Vector3, low: Vector3, high: Vector3, most: number, scale: number }?, -- all of it in one mesh, for space
	space: boolean, -- that one is shown, not the patches
	new: boolean, -- some patches are not drawn yet
	turning: boolean, -- it is about to change between the two
	edge: number,
	deep: number, -- how far away its farthest place is drawn; 0 where all of it is in its place
	asked: boolean, -- some patches may be hidden
}
local lands: { [string]: Land } = {}
local root: Folder?
local able = true -- false once the engine refused to make a mesh at all: the setting is off
local failed: { [string]: { times: number, at: number } } = {} -- lands that broke off: how often, and when they are tried again

local function dress(part: BasePart, name: string, material: Enum.Material)
	part.Name = name
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function vector(p): Vector3
	return Vector3.new(p[1], p[2], p[3])
end

-- All making, of whatever land, is done by jobs, and they have one share of each frame together: a gate may take one
-- away in the middle of the work, and the next land begins at once. The nearest land goes first.
type Job = {
	id: string,
	land: Land?, -- none: only the numbers of a net or a relief are worked out
	from: number, -- since when its time is not counted yet
	idle: boolean, -- it waits for something else than its turn
}
local jobs: { [Job]: boolean } = {}
local working: { [string]: Job } = {} -- who works out a planet's net
local spent = 0 -- seconds of this frame that all jobs have used

-- How far away the land is that a job works for, and how much of a frame may be used up when it goes on. What nobody
-- waits for comes last: a net ahead, or one whose land is gone; but from the moment its land is wanted (again) it counts.
local function rank(job: Job): (number, number)
	local land = lands[job.id]
	if not land or land ~= job.land and working[job.id] ~= job then
		return math.huge, BUDGET_AHEAD
	end
	return land.edge, if land.edge < SURE and not land.made then BUDGET_NEAR else BUDGET
end

local function mayWork(job: Job): boolean
	local away, share = rank(job)
	if spent >= share then
		return false
	end
	for other in jobs do
		if not other.idle and rank(other) < away then
			return false
		end
	end
	return true
end

local function count(job: Job)
	local now = os.clock()
	spent += now - job.from
	job.from = now
end

-- Called between two pieces of work: goes on in the next frame if this one's share is used up.
local function rest(job: Job)
	count(job)
	if not mayWork(job) then
		repeat
			task.wait()
		until mayWork(job)
		job.from = os.clock()
	end
end

-- Round everything that waits for the engine, for time or for another job: meanwhile others may work.
local function pause(job: Job)
	count(job)
	job.idle = true
end

local function resume(job: Job)
	if job.idle then
		job.idle = false
		job.from = os.clock()
	end
end

-- Runs one job to its end. It has to end whatever happens: the others wait for it.
local function work(id: string, land: Land?, run: (Job) -> any): (boolean, any)
	local job: Job = { id = id, land = land, from = os.clock(), idle = false }
	jobs[job] = true
	local ok, result = pcall(run, job)
	resume(job)
	count(job)
	jobs[job] = nil
	if working[id] == job then
		working[id] = nil
	end
	return ok, result
end

-- One MeshPart from corners, normals, colours and triangles (as in FarShape), or nil if this engine makes none now.
-- Yields. The corners count from `middle`: the engine draws a mesh round its own zero, not round its middle. `specks`:
-- two places that make its box as large as wanted; without them it is the land as seen from space.
local function meshOf(job: Job, shapes, middle: Vector3, scale: number, specks: { Vector3 }?): BasePart?
	local mesh
	local ok, part = pcall(function()
		local allowed, made = pcall(function()
			return AssetService:CreateEditableMesh() -- fails without the setting "Allow Mesh / Image APIs", nil without room
		end)
		if not allowed then
			able = false
			error(made, 0)
		end
		mesh = assert(made, "no room for a mesh")
		for i, packed in shapes do
			if i > 1 then
				rest(job)
				if (job.land :: Land).gone then
					return nil
				end
			end
			local shape = FarShape.unpack(packed)
			local corners, normals, colors = {}, {}, {}
			for i = 1, #shape.corners, 3 do
				local k = (i + 2) / 3
				local y = if specks then shape.corners[i + 1] else shape.tops[k]
				corners[k] = mesh:AddVertex((Vector3.new(shape.corners[i], y, shape.corners[i + 2]) - middle) * scale)
				normals[k] = mesh:AddNormal(Vector3.new(shape.normals[i], shape.normals[i + 1], shape.normals[i + 2]))
				colors[k] = mesh:AddColor(Color3.new(shape.colors[i], shape.colors[i + 1], shape.colors[i + 2]), 1)
			end
			for i = 1, #shape.triangles, 3 do
				local a, b, c = shape.triangles[i], shape.triangles[i + 1], shape.triangles[i + 2]
				local face = mesh:AddTriangle(corners[a], corners[b], corners[c])
				mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
				mesh:SetFaceColors(face, { colors[a], colors[b], colors[c] })
			end
		end
		for i, at in specks or {} do -- nobody sees them
			local inward = if i == 1 then 0.02 else -0.02
			at -= middle
			mesh:AddTriangle(mesh:AddVertex(at), mesh:AddVertex(at + Vector3.new(inward, 0, 0)), mesh:AddVertex(at + Vector3.new(0, 0, inward)))
		end
		pause(job)
		-- a finished copy: the one that can be changed takes far more memory, of which a phone has little for this
		local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
		assert(result == Enum.CreateContentResult.Success, tostring(result))
		return AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
	end)
	resume(job)
	if mesh then
		mesh:Destroy()
	end
	if not ok then
		warn("FarLand: a mesh failed, for now only what the engine draws: " .. tostring(part))
	end
	if not ok or not part then
		return nil
	end
	dress(part, "Land", Enum.Material.Slate) -- dull: smooth plastic glares white at the rim
	part.Color = Color3.new(1, 1, 1) -- it multiplies the corners' colours, and a new part is grey
	part.Transparency = 1 -- until it is where it belongs
	return part
end

-- Takes a land out of the world: one is far away again, or it could not be made. Half a land would stay for good.
local function drop(land: Land)
	land.gone = true
	land.folder:Destroy()
	if lands[land.id] == land then
		lands[land.id] = nil
	end
end

-- Not seen yet: `place` shows it.
local function addPatch(land: Land, patch)
	patch.asked, patch.whole, patch.since, patch.hidden, patch.scale, patch.new = 1, 0, 0, false, 1, true
	for i, probe in patch.probes do
		patch.probes[i] = land.center + Vector3.new(probe[1], Layout.planets[land.id].relief.height(probe[1], probe[3]), probe[3])
	end
	patch.part.Transparency = 1
	patch.part.Size = patch.size
	patch.part.CFrame = patch.turn + land.center + patch.middle
	patch.part.Parent = land.folder
	land.new = true
	table.insert(land.patches, patch)
end

local function makePatch(job: Job, land: Land, shape): boolean
	local low, high = vector(shape.min), vector(shape.max)
	local x0, x1 = FarLand.box(low.X, high.X, land.radius)
	local z0, z1 = FarLand.box(low.Z, high.Z, land.radius)
	local boxLow, boxHigh = Vector3.new(x0, low.Y, z0), Vector3.new(x1, high.Y, z1)
	local part = meshOf(job, { shape }, (boxLow + boxHigh) / 2, 1, { boxLow, boxHigh })
	if not part then
		return false
	elseif land.gone then
		part:Destroy()
		return true
	end
	addPatch(land, {
		part = part, mark = false, turn = CFrame.identity, size = boxHigh - boxLow, middle = (boxLow + boxHigh) / 2,
		boxLow = land.center + boxLow, boxHigh = land.center + boxHigh, low = land.center + low, high = land.center + high,
		probes = FarShape.unpack(shape).probes,
	})
	return true
end

-- All of a land in one mesh.
local function makeWhole(job: Job, land: Land, shapes): boolean
	local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, shape in shapes do
		low = low:Min(Vector3.new(shape.min[1], shape.lowest, shape.min[3]))
		high = high:Max(Vector3.new(shape.max[1], shape.highest, shape.max[3]))
	end
	local size, middle = high - low, (low + high) / 2
	local part = meshOf(job, shapes, middle, HALF)
	if not part then
		return land.gone
	elseif land.gone then
		part:Destroy()
		return true
	end
	part.Parent = land.folder
	land.whole = { part = part, size = size, middle = middle, low = land.center + low, high = land.center + high, most = math.min(1, WIDEST / math.max(size.X, size.Z)), scale = -1 }
	land.turning = true
	return true
end

local function makeMarks(land: Land)
	local P, look = Layout.planets[land.id], PlanetLooks.of(land.id)
	for _, mark in FarShape.marks(P, land.id) do
		local part = Instance.new("Part")
		dress(part, "Landmark", if mark.color then Enum.Material.Neon else Enum.Material.Slate)
		part.Color = Color3.fromRGB(table.unpack(mark.color or look.rock))
		local wide, middle = vector(mark.size), vector(mark.at)
		local size, turn = wide, CFrame.identity
		if mark.kind == "cylinder" then -- its axis is its X
			part.Shape = Enum.PartType.Cylinder
			size, turn = Vector3.new(wide.Y, wide.X, wide.Z), CFrame.Angles(0, 0, math.pi / 2)
		else
			local ball = Instance.new("SpecialMesh")
			ball.MeshType = Enum.MeshType.Sphere
			ball.Parent = part
		end
		local low, high = land.center + middle - wide / 2, land.center + middle + wide / 2
		addPatch(land, { part = part, mark = true, turn = turn, size = size, middle = middle, boxLow = low, boxHigh = high, low = low, high = high, probes = { mark.probe } })
	end
end

-- The patch each landmark stands on: the one with the nearest place.
local function standMarks(land: Land)
	for _, mark in land.patches do
		local least = math.huge
		for _, patch in if mark.mark then land.patches else {} do
			for _, probe in if patch.mark then {} else patch.probes do
				local away = (probe - mark.probes[1]).Magnitude
				if away < least then
					least, mark.on = away, patch
				end
			end
		end
	end
end

-- The numbers of each net (FarShape), packed, once they are worked out: that takes 0.3 to 1.6 seconds, on a phone several
-- times as long, and nobody shall wait for it after a gate. All five planets are about 1 MB.
local nets: { [string]: { any } } = {}
-- A relief for a net that is still to be worked out: meanwhile it remembers some 6 MB of what lies where, and that shall
-- go with it. One takes up to 9 ms of work, so for the planets that a gate may lead to they are made at the start.
local reliefs: { [string]: any } = {}

local function calculate(job: Job)
	local id = job.id
	working[id] = job
	local function between()
		rest(job)
	end
	Layout.prepare(id, "regions", between) -- the landmarks need them, and nobody may have asked for them yet
	local P = table.clone(Layout.planets[id])
	P.relief = reliefs[id] or Outlands.relief(id, between)
	reliefs[id] = nil
	local net = {}
	for i, patch in FarShape.build(P, id, between) do
		net[i] = FarShape.pack(patch)
		rest(job)
	end
	nets[id] = net
	working[id] = nil
end

-- The net for a land. Never worked out twice: if somebody is at it, their job now counts as this land's (see rank).
local function netOf(job: Job): { any }
	while working[job.id] do
		pause(job)
		task.wait()
		resume(job)
	end
	if not nets[job.id] then
		calculate(job)
	end
	return nets[job.id]
end

-- Works out the nets of all planets that `unlocked` names, one after the other, a little in every frame. Only the numbers:
-- the meshes are made near a planet.
function FarLand.prepare(unlocked: () -> { [string]: boolean }?)
	local failed: { [string]: boolean } = {}
	task.spawn(function()
		while able do
			local open = unlocked()
			local missing = {}
			for _, id in Layout.placeOrder do
				if Layout.planets[id] and open and open[id] and not nets[id] and not working[id] and not failed[id] then
					table.insert(missing, id)
				end
			end
			for _, id in missing do
				if not reliefs[id] then
					work(id, nil, function(job)
						rest(job)
						if not nets[id] and not working[id] then
							local relief = Outlands.relief(id, function()
								rest(job)
							end)
							reliefs[id] = if nets[id] or working[id] then nil else relief -- somebody may have begun meanwhile
						end
					end)
					task.wait() -- never two in a frame
				end
			end
			local first = missing[1]
			if not first then
				task.wait(if open then LOOK else 1)
			elseif next(working) or nets[first] then
				task.wait() -- one after the other, and those first that somebody waits for
			else
				local ok, err = work(first, nil, calculate)
				if not ok then
					warn(`FarLand: {first} is not worked out ahead: {err}`)
					failed[first] = true
					reliefs[first] = nil
				end
			end
		end
	end)
end

-- Makes one planet's land, first what is needed first; false if it could not. Without the mesh for space the patches do
-- for both, and that one is tried again.
local function make(job: Job, land: Land): boolean
	local shapes = netOf(job)
	rest(job)
	local fromSpace = land.edge > LEAVE
	if land.gone then
		return true
	elseif fromSpace then
		fromSpace = makeWhole(job, land, shapes)
		if land.gone then
			return true
		elseif fromSpace then
			rest(job)
			makeMarks(land)
		elseif not able then
			return false
		end
	end
	local busy, fine = 0, true
	local function finish(most: number) -- waits until so few are left
		while busy > most do
			pause(job)
			task.wait()
			resume(job)
		end
		rest(job)
	end
	for _, shape in shapes do
		finish(AT_ONCE - 1)
		if land.gone or not fine then
			break
		end
		busy += 1
		count(job) -- from here the patch counts for itself
		task.spawn(function()
			local ok, done = work(land.id, land, function(own)
				return makePatch(own, land, shape)
			end)
			if not ok then
				warn(`FarLand: a patch failed: {done}`)
			end
			fine = ok and done and fine
			busy -= 1
		end)
		job.from = os.clock()
	end
	finish(0)
	if not fine or land.gone then
		return fine
	end
	if not fromSpace then
		makeMarks(land)
	end
	standMarks(land)
	land.made = true
	if fromSpace then
		return true
	end
	for n = 1, AGAIN_MOST do
		rest(job)
		if land.gone or makeWhole(job, land, shapes) then
			break
		end
		pause(job)
		task.wait(AGAIN * 2 ^ (n - 1))
		resume(job)
	end
	return true
end

local function begin(id: string, center: Vector3, radius: number, edge: number): Land
	if not root then
		local folder = Instance.new("Folder")
		folder.Name = "FarLand"
		folder.Parent = workspace
		root = folder
	end
	local folder = Instance.new("Folder")
	folder.Name = id
	folder.Parent = root
	local land: Land = { id = id, center = center, radius = radius, patches = {}, folder = folder, gone = false, made = false, space = false, new = false, turning = false, edge = edge, deep = 0, asked = false }
	lands[id] = land
	task.spawn(function()
		local ok, fine = work(id, land, function(job)
			return make(job, land)
		end)
		if not ok then
			warn(`FarLand: {id} failed: {fine}`)
		end
		if ok and fine then
			failed[id] = nil
		else
			local times = if failed[id] then failed[id].times + 1 else 1
			failed[id] = { times = times, at = os.clock() + AGAIN * 2 ^ (math.min(times, AGAIN_MOST) - 1) }
			drop(land)
		end
	end)
	return land
end

---------------------------------------------------------------- is the real ground loaded?
local VOXEL = 4
local DEEP = 80 -- studs under the ground's height that are looked through: there may be a hall below

-- Is there any ground at this place? Read from the voxels: a ray is slower, and the first one into new ground takes up
-- to 4 ms.
local function groundAt(p: Vector3): boolean
	local low = Vector3.new(p.X // VOXEL, (p.Y - DEEP) // VOXEL, p.Z // VOXEL) * VOXEL
	local materials = workspace.Terrain:ReadVoxels(Region3.new(low, low + Vector3.new(VOXEL, DEEP + VOXEL, VOXEL)), VOXEL)
	for _, row in materials[1] do
		if row[1] ~= Enum.Material.Air then
			return true
		end
	end
	return false
end

local function setHidden(patch: Patch, hidden: boolean)
	if patch.hidden ~= hidden then
		patch.hidden = hidden
		patch.part.Transparency = if hidden then 1 else 0
	end
end

-- Looks at some places of a patch and answers how many. One that is missing brings the patch back at once; it goes
-- when all were there, one after the other, some time has passed and it is near (a landmark: wherever the real one is
-- loaded).
local function ask(patch: Patch, at: Vector3, now: number): number
	local _, far = FarLand.distances(at, patch.low, patch.high)
	if not patch.mark and far > SURE then
		patch.whole = 0
		setHidden(patch, false)
		return 0
	end
	local count = #patch.probes
	for i = 1, math.min(ASK_EACH, count) do
		if not groundAt(patch.probes[patch.asked]) then
			patch.whole = 0 -- and the same place is asked again: most likely it is still missing
			setHidden(patch, false)
			return i
		end
		patch.asked = patch.asked % count + 1
		patch.whole += 1
		if patch.whole == count then
			patch.since = now
		end
	end
	if patch.whole >= count and now - patch.since >= SETTLE then
		setHidden(patch, true)
	end
	return ASK_EACH
end

local cursor = 0
local function askSome(land: Land, at: Vector3)
	local now, count, left = os.clock(), #land.patches, ASK
	for _ = 1, math.min(ASK_PATCHES, count) do
		cursor = cursor % count + 1
		local patch = land.patches[cursor]
		if #patch.probes > 0 then
			left -= ask(patch, at, now)
		end
		if left <= 0 then
			break
		end
	end
end

---------------------------------------------------------------- every frame
local parts, frames = {}, {} -- what moves in this frame, and where to

local function move(land: Land, part: BasePart, turn: CFrame, middle: Vector3, scale: number, at: Vector3)
	table.insert(parts, part)
	table.insert(frames, turn + at + (land.center + middle - at) * scale)
end

-- Puts the patches and the landmarks where a camera at `at` has to see them, each within `reach`. From space only the
-- landmarks, all in the scale of the whole. `quietly`: the patches are not seen yet, so all of them may wait for their
-- turn; answers whether none is left.
local function place(land: Land, at: Vector3, reach: number, all: number?, quietly: boolean?): boolean
	local left, waiting = RESIZE, false
	local function own(patch: Patch): number
		return FarLand.scale((FarLand.distances(at, patch.boxLow, patch.boxHigh)), reach)
	end
	for _, patch in land.patches do
		if if quietly then patch.mark else land.space and not patch.mark then
			continue
		end
		local to = all or own(patch.on or patch)
		if patch.mark and not land.space then -- on its ground, or in front of it
			to = math.min(to, FarLand.markScale((FarLand.distances(at, patch.boxLow, patch.boxHigh))))
		end
		local resized = to ~= patch.scale and (to == 1 or math.abs(to - patch.scale) > KEEP * to)
		if resized and left <= 0 and (quietly or not patch.new and math.abs(to - patch.scale) < LATE * to) then
			resized, waiting = false, true -- in one of the next frames; until then it is seen under the same angle all the same
		end
		if resized then
			left -= 1
			patch.scale = to
			patch.part.Size = patch.size * to
		end
		if resized or patch.scale ~= 1 then
			move(land, patch.part, patch.turn, patch.middle, patch.scale, at)
		end
	end
	return not waiting
end

-- Shows what has its place now.
local function show(land: Land)
	for _, patch in land.patches do
		if patch.new and (patch.mark or not land.space) then
			patch.new = false
			patch.part.Transparency = 0
		end
	end
	land.new = false
end

-- From the patches to the single mesh, or back. Both are seen under the same angle, so nobody notices.
local function turn(land: Land, space: boolean)
	land.space = space
	for _, patch in land.patches do
		if not patch.mark then
			patch.whole, patch.hidden, patch.new = 0, false, space
			patch.part.Transparency = if space then 1 else 0
		end
	end
	local whole = land.whole :: any
	whole.part.Transparency = if space then 0 else 1
end

-- One land in one frame, for a camera that has `jumped` or not.
local function draw(land: Land, at: Vector3, limit: number, front: number, jumped: boolean)
	table.clear(parts)
	table.clear(frames)
	local whole, reach = land.whole, math.max(limit, front)
	land.turning = false
	local leave = math.max(LEAVE, limit / (if whole then whole.most else 1) - math.max(0, 2 * land.radius - WIDE))
	if whole then
		if not land.space and land.edge > leave + ROOM then
			turn(land, true)
		elseif land.space and land.edge < leave then
			land.turning = land.made and not jumped and not place(land, at, limit, nil, true)
			if if land.made then not land.turning else land.edge < LAST then
				turn(land, false)
			end
		end
	end
	local all = nil -- the scale of the whole land, where there is one
	if land.space and whole then
		all = math.min(whole.most, FarLand.scale((FarLand.distances(at, whole.low, whole.high)), reach))
		if math.abs(all - whole.scale) > KEEP * all then
			whole.scale = all
			whole.part.Size = whole.size * all
		end
		all = whole.scale
		move(land, whole.part, CFrame.identity, whole.middle, whole.scale, at)
	elseif land.edge > leave then -- without it: the patches all alike, the farthest within reach
		local box = 0
		for _, patch in land.patches do
			box = if patch.mark then box else math.max(box, (FarLand.distances(at, patch.boxLow, patch.boxHigh)))
		end
		all = FarLand.scale(box, reach)
	end
	place(land, at, reach, all)
	land.deep = if all and all < 1 then (land.edge + 2 * land.radius) * all else 0
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	show(land)
end

local STATION = Vector3.new(Layout.station.center.x, Layout.station.center.y, Layout.station.center.z)
local STATION_REACH = Layout.station.plotRing.radius + 20 -- to the outer edge of the plots

local function levelNow(): number
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return if ok then level else 0
end

local last = Vector3.new(1e6, 1e6, 1e6)
local nearest = math.huge -- studs to the nearest land
local level, looked = 0, -math.huge
-- For a camera at `at`, every frame.
function FarLand.step(at: Vector3)
	spent = 0
	local far = (at - last).Magnitude
	local moved = far > (if nearest < SURE then STILL else STILL_FAR)
	if moved then
		last = at
	end
	local now = os.clock()
	if now - looked > 1 then
		looked = now
		local new = levelNow()
		moved = moved or new ~= level
		level = new
	end
	local limit = FarLand.limit(level)
	nearest = math.huge
	for id, P in Layout.planets do
		local land = lands[id]
		local center = if land then land.center else Vector3.new(P.center.x, P.center.y, P.center.z)
		local edge = FarLand.edge(at, center, P.landRadius)
		if not land and able and edge < BEGIN and (not failed[id] or now >= failed[id].at) then
			land = begin(id, center, P.landRadius, edge)
		elseif land and edge > FORGET then
			drop(land)
			land = nil
		end
		if land and not land.gone then
			land.edge = edge
			nearest = math.min(nearest, edge)
			if moved or land.new or land.turning then
				local front = FarLand.front(at, center, P.landRadius, STATION, STATION_REACH)
				if level > 0 and (STATION - at).Magnitude - STATION_REACH > limit then
					front = 0 -- the station is not drawn either
				end
				draw(land, at, limit, front, far > JUMP)
			end
			if edge < SURE and not land.space then
				askSome(land, at)
				land.asked = true
			elseif land.asked then -- gone at once, by a gate: what was hidden would be a hole from here
				land.asked = false
				for _, patch in land.patches do
					patch.whole = 0
					setHidden(patch, false)
				end
			end
		end
	end
end

-- How far parts are surely drawn here, and whether the player has chosen that; if not, it may be much farther.
function FarLand.reach(): (number, boolean)
	return FarLand.limit(level), level > 0
end

-- Is all of a planet's land drawn? From then on it takes the place of SkyView's stand-in.
function FarLand.has(id: string): boolean
	local land = lands[id]
	return land ~= nil and not land.new and (land.space or land.made)
end

-- How far away the farthest place of a land is drawn, where it is drawn nearer than it is; else 0.
function FarLand.deep(id: string): number
	local land = lands[id]
	return if land then land.deep else 0
end

return FarLand

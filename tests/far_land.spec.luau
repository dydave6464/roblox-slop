-- FarLand: where its patches are drawn, when they go, and the module run against stand-ins for the engine.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local FarShape = require("../src/shared/FarShape")
local Layout = require("../src/shared/Layout")
local PlanetLooks = require("../src/shared/PlanetLooks")

local V3, CF = roblox.Vector3, roblox.CFrame
local P = Layout.planets.crystal
local CENTER = V3.new(P.center.x, P.center.y, P.center.z)

-- The real shapes, worked out once for all tests; each asks for as many pauses and gets places of its own.
local builds = {}
local Shape = setmetatable({
	build = function(planet, id, rest)
		local pauses = builds[id] and builds[id].pauses or 0
		if not builds[id] then
			local shapes = FarShape.build(planet, id, function()
				pauses += 1
			end)
			builds[id] = { shapes = shapes, pauses = pauses }
		end
		for _ = 1, pauses do
			rest()
		end
		local out = {}
		for i, shape in builds[id].shapes do
			out[i] = table.clone(shape)
			out[i].probes = table.clone(shape.probes)
		end
		return out
	end,
}, { __index = FarShape })

local function load(options)
	options = options or {}
	local w = { level = options.level or 0, parts = {}, threads = {}, clock = 0, ground = {}, writes = 0, sizes = 0, meshes = 0, freed = 0, warned = 0, open = 0, most = 0 }
	w.built, w.reliefs = {}, {} -- how often each planet's net and relief were worked out
	w.done = {} -- the planets whose nets are ready, in this order
	w.busy, w.busiest = 0, 0 -- seconds of work in a frame: from one step to the next
	local modules = {
		FarShape = setmetatable({
			build = function(planet, id, rest)
				w.built[id] = (w.built[id] or 0) + 1
				local shapes = Shape.build(planet, id, function()
					w.clock += options.cost or 0
					rest()
				end)
				table.insert(w.done, id)
				return shapes
			end,
		}, { __index = Shape }),
		Layout = options.layout or Layout,
		Outlands = {
			relief = function(id)
				w.reliefs[id] = (w.reliefs[id] or 0) + 1
				return Layout.planets[id].relief
			end,
		},
		PlanetLooks = PlanetLooks,
	}
	local function instance(class)
		local values = { ClassName = class, Transparency = 0, children = {} }
		local inst
		function values.Destroy()
			for child in values.children do
				child.Parent = nil
			end
			inst.Parent = nil
		end
		inst = setmetatable({}, {
			__index = values,
			__newindex = function(_, key, value)
				if key == "Parent" then
					if values.Parent and values.Parent.children then
						values.Parent.children[inst] = nil
					end
					if value and value.children then
						value.children[inst] = true
					end
				elseif key == "CFrame" or key == "Size" then
					w.writes += 1
					w.sizes += if key == "Size" then 1 else 0
				end
				values[key] = value
			end,
		})
		if class == "Part" or class == "MeshPart" then
			table.insert(w.parts, inst)
		end
		return inst
	end
	local terrain = {}
	w.workspace = { Terrain = terrain, children = {} }
	-- the real ground: loaded where w.loaded(x, z) says so
	function terrain.ReadVoxels(_, region, size)
		local low, high = region.low, region.high
		assert(size == 4 and low.X % 4 == 0 and low.Y % 4 == 0 and low.Z % 4 == 0, "off the grid")
		local x, z = low.X - CENTER.X, low.Z - CENTER.Z
		local ground = CENTER.Y + P.relief.height(x + 2, z + 2)
		local column = {}
		for i = 1, (high.Y - low.Y) / 4 do
			column[i] = { if w.loaded and w.loaded(x, z) and low.Y + 4 * i <= ground then "Material.Rock" else "Material.Air" }
		end
		return { column }
	end
	function w.workspace.BulkMoveTo(_, parts, frames)
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	local env = {
		game = {
			GetService = function(_, name)
				if name == "AssetService" then
					return {
						CreateEditableMesh = function()
							if options.refused then
								error("Mesh / Image APIs are not allowed")
							elseif options.full then
								return nil
							end
							w.meshes += 1
							w.clock += options.cost or 0
							if options.breaks and options.breaks(w.meshes) then
								return nil
							end
							w.open += 1
							w.most = math.max(w.most, w.open)
							local n, low, high = 0, V3.new(1e9, 1e9, 1e9), V3.new(-1e9, -1e9, -1e9)
							local function add()
								n += 1
								return n
							end
							local function vertex(_, at)
								low, high = low:Min(at), high:Max(at)
								return add()
							end
							local mesh
							mesh = {
								even = function()
									-- the engine draws a mesh round its zero: a box that is not even round it would be shifted
									assert((low + high).Magnitude < 0.01, "the mesh is not round its middle")
									assert(math.max(high.X - low.X, high.Z - low.Z) <= 2048, "too wide for a part")
								end,
								AddVertex = vertex, AddNormal = add, AddColor = add, AddTriangle = add,
								SetFaceNormals = function() end, SetFaceColors = function() end,
								Destroy = function()
									w.freed += 1
									w.open -= 1
								end,
							}
							return mesh
						end,
						CreateDataModelContentAsync = function(_, mesh)
							mesh.even()
							coroutine.yield()
							return "Success", {}
						end,
						CreateMeshPartAsync = function()
							return instance("MeshPart")
						end,
					}
				end
				return {
					WaitForChild = function()
						return {
							WaitForChild = function(_, module)
								return module
							end,
						}
					end,
				}
			end,
		},
		require = function(name)
			return assert(modules[name], "unexpected module " .. tostring(name))
		end,
		workspace = w.workspace,
		Instance = { new = instance },
		Content = { fromObject = function(mesh) return mesh end },
		Region3 = { new = function(low, high) return { low = low, high = high } end },
		Vector3 = V3,
		CFrame = CF,
		Color3 = roblox.Color3,
		Enum = setmetatable({}, {
			__index = function(_, name)
				if name == "CreateContentResult" then
					return { Success = "Success" }
				end
				return setmetatable({}, { __index = function(_, item) return name .. "." .. item end })
			end,
		}),
		UserSettings = function()
			return { GameSettings = { SavedQualityLevel = { Value = w.level } } }
		end,
		os = { clock = function()
			w.clock += if options.cost then 1e-6 else 0.0001 -- everything takes a little while
			return w.clock
		end },
		warn = function()
			w.warned += 1
		end,
		task = {
			spawn = function(f)
				local thread = coroutine.create(f)
				table.insert(w.threads, thread)
				assert(coroutine.resume(thread))
			end,
			wait = function()
				coroutine.yield()
			end,
		},
	}
	w.FarLand = luau.load(luau.compile(fs.readFile("src/client/FarLand.luau")), {
		debugName = "FarLand",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	function w.frames(at, count)
		for _ = 1, count or 1 do
			w.clock += 1 / 60
			local began = w.clock
			for _, thread in w.threads do
				if coroutine.status(thread) == "suspended" then
					local ok, err = coroutine.resume(thread)
					assert(ok, err)
				end
			end
			w.busiest = math.max(w.busiest, w.busy + w.clock - began)
			began = w.clock
			w.FarLand.step(at)
			w.busy = w.clock - began
		end
	end
	-- until crystal's land is made, or another one's
	function w.make(at, id)
		for _ = 1, 3000 do
			w.frames(at)
			if w.FarLand.has(id or "crystal") then
				return w
			end
		end
		error("the far land was never finished", 0)
	end
	function w.shown()
		local list = {}
		for _, part in w.parts do
			if part.Parent and part.Transparency == 0 then
				table.insert(list, part)
			end
		end
		return list
	end
	return w
end

local function vector(p)
	return V3.new(p.x, p.y, p.z)
end

local function named(list, name)
	local n = 0
	for _, part in list do
		n += if part.Name == name then 1 else 0
	end
	return n
end

return function(t)
	local rules = load().FarLand

	t.describe("FarLand's rules", function()
		t.it("leaves in its place what the graphics level draws there, and brings the rest just so near", function()
			for level, drawn in { [0] = 500, 500, 800, 1200, 1600, 1600, [10] = 1600 } do
				local limit = rules.limit(level)
				t.expect(limit <= drawn and limit >= drawn * 0.95).toBe(true)
				for box = 0, 6000, 50 do
					local scale = rules.scale(box, limit)
					t.expect(scale).toBe(if box <= limit then 1 else limit / box)
				end
			end
		end)

		t.it("knows when the station stands before a planet", function()
			local station, radius = vector(Layout.station.center), P.landRadius
			t.expect(rules.front(station - V3.new(800, 0, 0), CENTER, radius, station, 185)).toBeCloseTo(1040, 1e-3)
			t.expect(rules.front(station - V3.new(3000, 0, 0), CENTER, radius, station, 185) <= 1400).toBe(true) -- its sign is drawn nearer
			t.expect(rules.front(station + V3.new(800, 0, 0), CENTER, radius, station, 185)).toBe(0) -- behind one
			t.expect(rules.front(station + V3.new(0, 1500, -2500), CENTER, radius, station, 185)).toBe(0) -- beside it
		end)

		t.it("puts a landmark never beyond 1,400 studs, and keeps their order", function()
			local before = 0
			for away = 10, 6000, 10 do
				local drawn = away * rules.markScale(away)
				t.expect(drawn > before - 1e-6 and drawn <= 1400).toBe(true)
				t.expect(away > 800 or drawn == away).toBe(true)
				before = drawn
			end
		end)

		t.it("gives a patch a box that holds it and lies round the planet's middle", function()
			for _, reach in { 500, 1500 } do
				for low = -reach, reach - 300, 50 do
					local a, b = rules.box(low, low + 300, reach)
					t.expect(a <= low and b >= low + 300).toBe(true)
					t.expect(b - a).toBeCloseTo(math.min(2000, 2 * reach), 1e-6)
					t.expect(a >= -reach - 1e-6 and b <= reach + 1e-6).toBe(true)
					t.expect(a <= math.max(0, reach - 1000) - (reach - 1000) and b >= math.min(0, 1000 - reach) + (reach - 1000)).toBe(true)
				end
			end
		end)

		t.it("counts height far over the land as away from it", function()
			t.expect(rules.edge(CENTER + V3.new(10, 300, 0), CENTER, 500)).toBe(0)
			t.expect(rules.edge(CENTER + V3.new(10, 900, 0), CENTER, 500)).toBeCloseTo(500, 1e-3)
			t.expect(rules.edge(CENTER + V3.new(700, 0, 0), CENTER, 500)).toBeCloseTo(200, 1e-3)
		end)
	end)

	t.describe("FarLand in the world", function()
		t.it("makes the land of a near planet only, over many frames, and gives it up far away", function()
			local w = load()
			w.frames(CENTER + V3.new(0, 0, -6000), 5)
			t.expect(#w.parts).toBe(0)
			local at = CENTER + V3.new(0, 0, -4000)
			w.frames(at, 3)
			t.expect(w.FarLand.has("crystal")).toBe(false)
			w.make(at)
			t.expect(w.FarLand.has("volcanic")).toBe(false)
			t.expect(named(w.shown(), "Land")).toBe(1) -- from space it is one mesh
			w.frames(at, 1500)
			t.expect(named(w.shown(), "Land")).toBe(1)
			t.expect(#w.parts <= 110).toBe(true)
			t.expect(w.most <= 3).toBe(true) -- the costly ones that are there at the same time
			t.expect(w.freed).toBe(w.meshes) -- none of the costly ones stays
			w.frames(CENTER + V3.new(0, 0, -9000), 2)
			t.expect(#w.shown()).toBe(0)
			t.expect(w.FarLand.has("crystal")).toBe(false)
			w.make(at) -- and again
		end)

		t.it("stops making a land one has flown away from", function()
			local w = load()
			w.frames(CENTER + V3.new(0, 0, -4000), 20)
			w.frames(CENTER + V3.new(0, 0, -9000), 400)
			t.expect(#w.shown()).toBe(0)
		end)

		t.it("leaves the corners' colours as they are: the engine multiplies them by the part's", function()
			local w = load().make(V3.new(CENTER.X, CENTER.Y + 100, CENTER.Z))
			for _, part in w.parts do
				if part.Name == "Land" then
					t.expect(part.Color).toBe(roblox.Color3.new(1, 1, 1))
				end
			end
		end)

		t.it("makes parts that nothing can touch, hit or be shaded by", function()
			local w = load().make(CENTER + V3.new(0, 100, 0))
			for _, part in w.parts do
				t.expect(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch and not part.CastShadow).toBe(true)
			end
		end)

		t.it("shows each part under the same angle as the real thing, wherever the camera is", function()
			local w = load()
			local near = CENTER + V3.new(0, 100, 0)
			w.make(near)
			local truth = {}
			for i, part in w.parts do
				-- a landmark far out in the wilds is drawn nearer from here already
				if part.Name ~= "Landmark" or ((part.CFrame.Position - near) * V3.new(1, 0, 1)).Magnitude < 400 then
					truth[i] = { part.CFrame.Position, part.Size.Magnitude }
				end
			end
			for _, offset in { V3.new(-700, 50, 0), V3.new(0, 1200, 300), V3.new(2500, 200, -900) } do
				local at = CENTER + offset
				w.frames(at)
				for i in truth do
					local part = w.parts[i]
					local real, drawn = truth[i][1] - at, part.CFrame.Position - at
					t.expect(real.Unit:Dot(drawn.Unit)).toBeCloseTo(1, 1e-4)
					t.expect(part.Size.Magnitude / drawn.Magnitude).toBeCloseTo(truth[i][2] / real.Magnitude, truth[i][2] / real.Magnitude * 0.01)
				end
			end
		end)

		t.it("resizes fewer than half of the parts in a frame, however fast one flies", function()
			local w = load()
			local from = CENTER + V3.new(-P.landRadius - 3000, 200, 0)
			w.make(from)
			local most, all = 0, 0
			for i = 1, 900 do -- 15 seconds at 242 studs a second, down to the land
				w.sizes = 0
				w.frames(from + V3.new(242 / 60 * i, 0, 0))
				most, all = math.max(most, w.sizes), all + w.sizes
			end
			t.expect(all > 100).toBe(true)
			t.expect(most < #w.parts / 2).toBe(true) -- 24, and those that would be too late
		end)

		t.it("lets a patch go only near the camera, after its ground is loaded, and brings it back at once", function()
			local w = load()
			local at = CENTER + V3.new(0, 20, 0)
			w.make(at)
			w.frames(at, 200)
			local all = #w.shown()
			t.expect(all).toBe(#w.parts - 1) -- nothing is loaded: all of it shows, but for the mesh for space
			w.loaded = function(x, z)
				return x * x + z * z < 300 ^ 2
			end
			w.frames(at, 5)
			t.expect(#w.shown()).toBe(all) -- the engine needs a moment to draw it
			w.frames(at, 400)
			local some = #w.shown()
			t.expect(some < all and some > all / 2).toBe(true)
			w.frames(at, 200)
			t.expect(#w.shown()).toBe(some) -- no flicker
			w.loaded = nil
			w.frames(at, 200)
			t.expect(#w.shown()).toBe(all)
		end)

		t.it("shows all of its land again to somebody who leaves by a gate", function()
			local w = load()
			w.loaded = function()
				return true
			end
			local near = CENTER + V3.new(0, 20, 0)
			w.make(near)
			w.frames(near, 120)
			w.frames(near, 200)
			local marks = named(w.parts, "Landmark")
			t.expect(named(w.shown(), "Landmark")).toBe(0) -- the real ones are there
			w.sizes = 0
			w.frames(CENTER + V3.new(P.landRadius + 2500, 300, 0), 1)
			t.expect(named(w.shown(), "Landmark")).toBe(marks)
			t.expect(named(w.shown(), "Land")).toBe(1)
			t.expect(w.sizes <= marks + 1).toBe(true)
			w.frames(CENTER + V3.new(0, 600, 0), 1) -- and in again
			t.expect(named(w.shown(), "Land")).toBe(named(w.parts, "Land") - 1)
		end)

		t.it("keeps what is far even when it is loaded: a low graphics level does not draw it", function()
			local w = load()
			local at = CENTER + V3.new(-P.landRadius, 20, 0)
			w.loaded = function()
				return true
			end
			w.make(at)
			w.frames(at, 600)
			local far = 0
			for _, part in w.shown() do
				far += if part.Name == "Land" then 1 else 0
				t.expect(part.Name).toBe("Land") -- the real landmarks are there
			end
			t.expect(far > 12).toBe(true) -- more than the rock below
		end)

		t.it("moves nothing while the camera stands still, and nothing on the land that is in its place", function()
			local w = load()
			local at = CENTER + V3.new(0, 20, 0)
			w.make(at)
			w.frames(at, 200)
			w.writes = 0
			w.frames(at, 100)
			t.expect(w.writes).toBe(0)
			w.frames(at + V3.new(30, 0, 0), 1)
			t.expect(w.writes < #w.parts / 5).toBe(true) -- on a wide planet a few, and the landmarks of the wilds, are far enough to be drawn nearer
		end)

		-- how near something of the land is drawn: the mesh for space, or the patches by their boxes
		local function nearestDrawn(w, at)
			local least, farthest = math.huge, 0
			for _, part in w.shown() do
				if part.Name == "Land" then
					local half = part.Size / 2
					local box = rules.distances(at, part.CFrame.Position - half, part.CFrame.Position + half)
					least, farthest = math.min(least, box), math.max(farthest, box)
				end
			end
			return least, farthest
		end

		t.it("never draws the land nearer than 470 studs or than it is, and all of it within the 500 of the lowest level", function()
			local w = load()
			w.make(CENTER + V3.new(-P.landRadius - 3000, 100, 900))
			w.frames(CENTER + V3.new(-P.landRadius - 3000, 100, 900), 1500)
			for edge = 3000, -300, -20 do
				local at = CENTER + V3.new(-math.cos(0.3), 0, math.sin(0.3)) * (P.landRadius + edge) + V3.new(0, 100, 0)
				w.frames(at, 6)
				local near, far = nearestDrawn(w, at)
				t.expect(near >= math.min((edge - 60) * 0.6, 465)).toBe(true)
				t.expect(far <= 500).toBe(true)
				if edge <= 380 then
					t.expect(named(w.shown(), "Land") > 10).toBe(true)
				elseif edge >= 480 then
					t.expect(named(w.shown(), "Land")).toBe(1)
				end
			end
			-- 300 studs from the edge the ground in front is where the real one is
			local at = CENTER + V3.new(-P.landRadius - 300, 100, 0)
			w.frames(at, 10)
			local there = 0
			for _, part in w.shown() do
				there += if part.Name == "Land" and part.Size.X > 1999 then 1 else 0
			end
			t.expect(there > 5).toBe(true)
		end)

		t.it("lets a high graphics level see the true land from farther away", function()
			local w = load({ level = 10 })
			local at = CENTER + V3.new(-P.landRadius - 1000, 100, 0)
			w.make(at)
			w.frames(at, 1500)
			t.expect(named(w.shown(), "Land") > 10).toBe(true)
			local there = 0
			for _, part in w.shown() do
				there += if part.Name == "Land" and part.Size.X > 1999 then 1 else 0
			end
			t.expect(there > 10).toBe(true)
			w.frames(at - V3.new(1500, 0, 0), 10)
			t.expect(named(w.shown(), "Land")).toBe(1)
			t.expect((nearestDrawn(w, at - V3.new(1500, 0, 0))) > 1400).toBe(true)
		end)

		t.it("draws the land behind the station when that stands before it", function()
			local station = vector(Layout.station.center)
			local w = load()
			w.make(station + V3.new(300, 40, 0))
			for away = 300, 1150, 50 do
				local at = station - V3.new(away, -40, 0)
				w.frames(at, 2)
				local near = nearestDrawn(w, at)
				t.expect(near >= away + 185 and near < 1550).toBe(true)
			end
			w.level = 1 -- where the station is not drawn, the land need not go behind it
			local at = station - V3.new(1000, 0, 0)
			w.frames(at, 120)
			t.expect((nearestDrawn(w, at)) < 500).toBe(true)
		end)

		t.it("takes a land away that breaks off halfway, and tries it again later", function()
			for _, at in { CENTER + V3.new(0, 20, 0), CENTER + V3.new(0, 20, -4000) } do
				local w = load({ breaks = function(n)
					return n == 40
				end })
				for _ = 1, 3000 do
					w.frames(at)
					if w.warned > 0 then
						break
					end
				end
				w.frames(at, 5)
				t.expect(w.warned).toBe(1)
				t.expect(#w.shown()).toBe(0)
				t.expect(w.FarLand.has("crystal")).toBe(false)
				w.frames(at, 300)
				t.expect(w.meshes < 45).toBe(true) -- not at once
				w.make(at)
				t.expect(#w.shown() > 0).toBe(true)
			end
		end)

		t.it("works out the nets of the unlocked planets ahead, without a mesh, and makes haste when one is needed", function()
			local far, near = CENTER + V3.new(0, 40000, 0), CENTER + V3.new(0, 20, 0)
			local function wait(ahead)
				local w = load()
				local open = nil
				w.FarLand.prepare(function()
					return open
				end)
				w.frames(far, 3)
				open = { crystal = true }
				w.clock += 10
				w.frames(far, ahead)
				t.expect(w.meshes).toBe(0)
				local frames = 0
				while not w.FarLand.has("crystal") and frames < 3000 do
					w.frames(near)
					frames += 1
				end
				return frames
			end
			local alone, begun, ready = wait(0), wait(200), wait(1500)
			t.expect(ready < alone / 2).toBe(true)
			t.expect(begun < alone and begun > ready).toBe(true)
		end)

		-- the middle of a planet, and what somebody sees who has just come out of its gate
		local function on(id)
			return vector(Layout.places[id].center) + V3.new(0, 20, 0)
		end

		t.it("shares one part of each frame among all lands, however many gates one takes in the middle of the work", function()
			local w = load({ cost = 0.0003 })
			local home = vector(Layout.station.center) + V3.new(0, 20, 0)
			w.FarLand.prepare(function()
				return { crystal = true, volcanic = true, frozen = true }
			end)
			w.frames(home, 25)
			w.frames(on("volcanic"), 25)
			w.frames(on("frozen"), 25)
			t.expect(#w.done).toBe(0) -- all three are in the middle of it
			t.expect(w.built.crystal == 1 and w.built.volcanic == 1 and w.built.frozen == 1).toBe(true)
			w.frames(home) -- the last one of the other gate
			w.busiest = 0
			w.make(home)
			t.expect(w.done[1]).toBe("crystal") -- the one that is waited for
			t.expect(w.built.crystal).toBe(1) -- begun by the land that was given up, and not once more
			t.expect(w.busiest <= 0.002 + 0.0004).toBe(true) -- the share, and the one piece that goes over it
			w.busiest = 0
			w.frames(home, 5000)
			t.expect(#w.done).toBe(3) -- the others go on when nothing else is to do
			t.expect(w.busiest <= 0.002 + 0.0004).toBe(true)
			t.expect(w.built.volcanic == 1 and w.built.frozen == 1).toBe(true)
			t.expect(w.freed).toBe(w.meshes)
			t.expect(w.warned).toBe(0)
			w.busiest = 0
			for _, id in { "frozen", "volcanic", "crystal", "frozen" } do -- among the meshes, too
				w.frames(on(id), 12)
			end
			w.make(on("frozen"), "frozen")
			w.frames(on("frozen"), 300) -- the mesh for space comes last
			t.expect(w.busiest <= 0.0035 + 0.0004).toBe(true)
			t.expect(w.freed).toBe(w.meshes)
			t.expect(named(w.shown(), "Land") > 5).toBe(true)
		end)

		t.it("gives work that nobody waits for a millisecond of a frame", function()
			local w = load({ cost = 0.0003 })
			w.frames(on("volcanic"), 10)
			local far = CENTER + V3.new(0, 40000, 0)
			w.frames(far, 2)
			w.busiest = 0
			w.frames(far, 100)
			t.expect(w.busiest <= 0.001 + 0.0004).toBe(true)
			t.expect(#w.done).toBe(0)
			w.frames(far, 3000)
			t.expect(#w.done).toBe(1) -- but it is not lost
			t.expect(#w.shown()).toBe(0)
		end)

		t.it("leaves out a planet whose regions cannot be made, says so once, and works out the others", function()
			local broken = setmetatable({
				prepare = function(id, key, pause)
					if id == "volcanic" then
						error("no regions", 0)
					end
					Layout.prepare(id, key, pause)
				end,
			}, { __index = Layout })
			local w = load({ layout = broken })
			w.FarLand.prepare(function()
				return { crystal = true, volcanic = true, frozen = true, toxic = true }
			end)
			w.frames(vector(Layout.station.center) + V3.new(0, 20000, 0), 9000)
			t.expect(w.done).toEqual({ "crystal", "frozen", "toxic" })
			t.expect(w.warned).toBe(1)
			t.expect(w.reliefs.volcanic).toBe(1) -- and none is made again and again
		end)

		t.it("makes a relief only for an unlocked planet whose net is still to be worked out, and only one", function()
			local w = load({ cost = 0.0003 })
			local home = vector(Layout.station.center) + V3.new(0, 20, 0)
			local open = nil
			w.FarLand.prepare(function()
				return open
			end)
			w.frames(home, 10) -- crystal's is in work before the profile is here
			open = { crystal = true }
			w.frames(home, 3000)
			t.expect(w.done[1]).toBe("crystal")
			t.expect(w.reliefs.crystal).toBe(1)
			t.expect(w.reliefs.volcanic).toBe(nil)
			open = { crystal = true, volcanic = true }
			w.frames(home, 3000)
			t.expect(w.done[2]).toBe("volcanic")
			t.expect(w.reliefs.crystal == 1 and w.reliefs.volcanic == 1).toBe(true)
			t.expect(w.reliefs.frozen == nil and w.reliefs.toxic == nil and w.reliefs.celestial == nil).toBe(true)
		end)

		t.it("shows the patches from space when only the mesh of the whole land fails, and tries that one again", function()
			local w = load({ breaks = function(n)
				return n == 1 or n == 87
			end })
			local at = CENTER + V3.new(-P.landRadius - 2000, 100, 0)
			w.make(at)
			w.frames(at, 5)
			t.expect(named(w.shown(), "Land")).toBe(85)
			local near, far = nearestDrawn(w, at)
			t.expect(near > 200 and far <= 500).toBe(true)
			t.expect(w.warned).toBe(2) -- at once, and after the patches
			w.frames(at, 60 * 14)
			t.expect(w.warned).toBe(2)
			w.frames(at, 1200)
			t.expect(named(w.shown(), "Land")).toBe(1)
			t.expect(named(w.parts, "Land")).toBe(86) -- no patch was made twice
		end)

		t.it("makes the land under somebody who came by a gate in a few seconds, more of it in a frame than from afar", function()
			local w = load()
			local frames = 0
			while not w.FarLand.has("crystal") and frames < 1000 do
				w.frames(CENTER + V3.new(0, 20, 0))
				frames += 1
			end
			t.expect(frames < 300).toBe(true)
		end)

		t.it("does without where the engine makes no meshes, and says so once", function()
			local w = load({ refused = true })
			w.frames(CENTER, 3000)
			t.expect(w.FarLand.has("crystal")).toBe(false)
			t.expect(#w.shown()).toBe(0)
			t.expect(w.warned).toBe(1)
			w = load({ full = true }) -- no room now: tried again, each time after a longer while
			w.frames(CENTER, 6000) -- 100 seconds
			t.expect(#w.shown()).toBe(0)
			t.expect(w.warned >= 3 and w.warned <= 12).toBe(true)
		end)
	end)
end

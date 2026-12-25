-- A guardian that the player's camera stands in: what is round the camera fades, for this player only
-- (src/client/SeeThrough).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local Layout = require("../src/shared/Layout")
local LeviathanRig = require("../src/shared/LeviathanRig")
local LeviathanRules = require("../src/shared/LeviathanRules")
local LeviathanShape = require("../src/shared/LeviathanShape")
local BossRig = require("../src/shared/BossRig")

local V, CF = roblox.Vector3, roblox.CFrame

-- parts: { name, size, cframe }...
local function setup(place, parts, balls)
	local s = { workspace = Client.instance("Workspace"), camera = { CFrame = CF.new(0, 2000, 0), Focus = CF.new(0, 2000, 0) }, asked = 0 }
	s.workspace.CurrentCamera = s.camera
	s.model = Client.instance("Model", "Guardian_" .. place)
	s.model.GetPivot = function()
		return CF.new(s.at or V.zero)
	end
	s.model.Parent = s.workspace
	for _, info in parts do
		local part = Client.instance("MeshPart", info[1])
		part.Size, part.CFrame, part.Transparency, part.LocalTransparencyModifier = info[2], info[3], 0, 0
		part.CanCollide, part.CanQuery = false, true
		part.Parent = s.model
		s[info[1]] = part
	end
	local shared = { BossRig = BossRig, Catalog = Catalog, LeviathanRules = LeviathanRules, LeviathanShape = LeviathanShape }
	s.module, s.world = Client.load("src/client/SeeThrough.luau", {
		workspace = s.workspace,
		services = { ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function(_, name)
				return shared[name]
			end }
		end } },
		siblings = { LeviathanFx = { balls = function()
			s.asked += 1
			return balls or {}
		end } },
	})
	s.world.spawn(s.module.start)
	-- focus: what the camera turns round, the player; without one it is just before the camera
	function s.look(x, y, z, focus)
		s.camera.CFrame = CF.new(x, y, z)
		s.camera.Focus = CF.new(focus or V.new(x, y, z))
		s.world.advance(0.3)
	end
	function s.faded(name)
		return s[name].LocalTransparencyModifier > 0.5
	end
	return s
end

local function golem()
	return setup("crystal", {
		{ "Torso", V.new(12, 14, 8), CF.new(0, 20, 0) },
		{ "Head", V.new(8, 8, 8), CF.new(0, 32, 0) },
		{ "LeftArm", V.new(4, 20, 4), CF.new(-14, 20, 0) * CF.Angles(0, 0, math.rad(90)) },
	})
end

---------------------------------------------------------------- the Rift Leviathan's own model
-- { [piece] = { triangles = { { a, a to b, a to c, middle, radius } }, points, low, high, joint } } from the GLB, in model space, feet at y = 0
local function readMesh()
	local folder = "assets/models/rift_leviathan/rift_leviathan"
	local data, joints = fs.readFile(folder .. ".glb"), serde.decode("json", fs.readFile(folder .. ".json")).joints
	local long = string.unpack("<I4", data, 13)
	local doc, bin = serde.decode("json", string.sub(data, 21, 20 + long)), 20 + long + 8
	local pieces = {}
	for _, node in doc.nodes do
		if node.mesh then
			local move = node.translation or { 0, 0, 0 }
			local piece = { triangles = {}, points = {}, low = V.one * math.huge, high = -V.one * math.huge, joint = V.new(table.unpack(joints[node.name].roblox)) }
			for _, primitive in doc.meshes[node.mesh + 1].primitives do
				local function where(index)
					local accessor = doc.accessors[index + 1]
					local view = doc.bufferViews[accessor.bufferView + 1]
					return accessor, bin + (view.byteOffset or 0) + (accessor.byteOffset or 0), view.byteStride
				end
				local places, from, stride = where(primitive.attributes.POSITION)
				local points = {}
				for i = 0, places.count - 1 do
					local x, y, z = string.unpack("<fff", data, from + i * (stride or 12) + 1)
					local point = V.new(-(x + move[1]), y + move[2], -(z + move[3]))
					points[i] = point
					table.insert(piece.points, point)
					piece.low, piece.high = piece.low:Min(point), piece.high:Max(point)
				end
				local list, start = where(primitive.indices)
				local kind, size = if list.componentType == 5125 then "<I4I4I4" else "<I2I2I2", if list.componentType == 5125 then 12 else 6
				for i = 0, list.count / 3 - 1 do
					local a, b, c = string.unpack(kind, data, start + i * size + 1)
					a, b, c = points[a], points[b], points[c]
					local middle = (a + b + c) / 3
					table.insert(piece.points, middle)
					local radius = math.max((a - middle).Magnitude, (b - middle).Magnitude, (c - middle).Magnitude)
					table.insert(piece.triangles, { a, b - a, c - a, middle, radius })
				end
			end
			pieces[node.name] = piece
		end
	end
	return pieces
end

local MESH = readMesh()
local SPOT = Layout.starArena
-- model space, as the server places it; its lowest point is FLOOR under the arena's floor
local WORLD = CF.lookAt(
	V.new(SPOT.center.x, SPOT.floorY - LeviathanRig.FLOOR, SPOT.center.z),
	V.new(SPOT.center.x - SPOT.far.x, SPOT.floorY - LeviathanRig.FLOOR, SPOT.center.z - SPOT.far.z)
)

-- The model in its rig, as tools/import_models.py leaves it. turned: how the importer has turned the pieces in themselves.
local function leviathan(turned)
	local parts = {}
	for name, piece in MESH do
		table.insert(parts, { name, piece.high - piece.low, WORLD * CF.new((piece.low + piece.high) / 2) * (turned or CF.new()) })
	end
	local balls = {} -- where a shot can hit
	for i, ball in LeviathanRig.balls(nil, 0) do
		balls[i] = { pos = V.new(ball.x, ball.y, ball.z), hitRadius = ball.radius, joint = ball.joint }
	end
	local s = setup(LeviathanRules.PLACE, parts, balls)
	s.at = WORLD:PointToWorldSpace(V.new(0, LeviathanRig.model.height / 2, 0))
	for name, piece in MESH do
		local motor = Client.instance("Motor6D", name)
		motor.C1 = s[name].CFrame:ToObjectSpace(WORLD * CF.new(piece.joint))
		motor.Part1 = s[name]
		motor.Parent = s.model
	end
	-- from and to in model space
	function s.watch(from, to)
		local at, focus = WORLD:PointToWorldSpace(from), WORLD:PointToWorldSpace(to)
		s.look(at.X, at.Y, at.Z, focus)
	end
	return s
end

-- Studs along the ray to the first of the triangles, or math.huge.
local function ray(from, way, triangles)
	local first = math.huge
	for _, triangle in triangles do
		local a = triangle[1]
		local e, f = triangle[2], triangle[3]
		local p = way:Cross(f)
		local k = e:Dot(p)
		if math.abs(k) > 1e-9 then
			local s = from - a
			local u = s:Dot(p) / k
			if u >= 0 and u <= 1 then
				local q = s:Cross(e)
				local v = way:Dot(q) / k
				if v >= 0 and u + v <= 1 then
					local far = f:Dot(q) / k
					first = if far > 0.1 then math.min(first, far) else first
				end
			end
		end
	end
	return first
end

local CLOSE = 30 -- studs from the camera
local HALF_HIGH = math.tan(math.rad(35))
-- What this player sees of the pieces that are not faded: the share of the picture (70 degrees, 16:9) that they fill
-- from close by, and which of them stand before the player. All in model space.
local function picture(s, from, to): (number, string)
	local forward = (to - from).Unit
	local right = forward:Cross(V.yAxis).Unit
	local up = right:Cross(forward)
	local near, hides, long = {}, {}, (to - from).Magnitude
	for name, piece in MESH do
		if not s.faded(name) then
			local along = {} -- the triangles that the line to the player can meet
			for _, triangle in piece.triangles do
				local off, radius = triangle[4] - from, triangle[5]
				local ahead, far = off:Dot(forward), off.Magnitude
				if ahead > -radius and far - radius < CLOSE then
					table.insert(near, triangle)
				end
				if ahead > -radius and ahead - radius < long and far * far - ahead * ahead <= radius * radius + 1 then
					table.insert(along, triangle)
				end
			end
			if ray(from, forward, along) < long - 1 then
				table.insert(hides, name)
			end
		end
	end
	local filled = 0
	if #near > 0 then
		for i = 1, 8 do
			for j = 1, 5 do
				local way = forward + right * (HALF_HIGH * 16 / 9 * ((i - 0.5) / 4 - 1)) + up * (HALF_HIGH * ((j - 0.5) / 2.5 - 1))
				filled += if ray(from, way.Unit, near) < CLOSE then 1 / 40 else 0
			end
		end
	end
	return filled, table.concat(hides, " ")
end

-- The camera `zoom` studs from a player at x, z on the floor who looks `yaw` degrees beside the middle, from above by `down`.
local function behind(x, z, yaw, zoom, down)
	local to = V.new(x, LeviathanRig.FLOOR + 4.5, z)
	local a, d = math.atan2(-x, -z) + math.rad(yaw), math.rad(down)
	return to - V.new(math.sin(a) * math.cos(d), -math.sin(d), math.cos(a) * math.cos(d)) * zoom, to
end

return function(t)
	t.describe("SeeThrough and the Rift Leviathan", function()
		local function clear(s, x, z, yaws, zooms)
			for _, yaw in yaws do
				for _, zoom in zooms do
					for _, down in { -5, 15 } do
						local from, to = behind(x, z, yaw, zoom, down)
						if from.Y > 2 then
							s.watch(from, to)
							local filled, hides = picture(s, from, to)
							local what = `{x} {z}, {yaw} degrees, {zoom} studs, {down} down`
							t.expect(`{what}: before the player: {hides}`).toBe(`{what}: before the player: `)
							t.expect(`{what}: {filled <= 0.36 or filled}`).toBe(`{what}: true`)
						end
					end
				end
			end
		end

		t.it("does not stand in the picture of who comes back to the landing pad, where its tail is behind them", function()
			clear(leviathan(), 0, -70, { 0, -30, 30 }, { 12.5, 30, 45, 60, 80 })
		end)

		t.it("does not stand in the picture of who is at the rim, all the way round", function()
			local s = leviathan()
			for degrees = 0, 315, 45 do
				clear(s, 92 * math.sin(math.rad(degrees)), 92 * math.cos(math.rad(degrees)), { 0, 60 }, { 12.5, 30, 60 })
			end
			t.expect(s.world.warnings).toEqual({})
		end)

		t.it("is all there for who fights it", function()
			local s = leviathan()
			for _, x in { -50, 0, 50 } do
				for _, z in { -60, 0, 60 } do
					local to = V.new(x, LeviathanRig.FLOOR + 4.5, z)
					local way = (V.new(0, LeviathanRig.FLOOR + 4.5, 124) - to).Unit
					s.watch(to - way * 12.5 + V.new(0, 3, 0), to)
					for _, name in { "Torso", "Core", "Neck1", "Head", "Eyes", "Jaw" } do
						t.expect(`{name} from {x} {z}: {s.faded(name)}`).toBe(`{name} from {x} {z}: false`)
					end
				end
			end
		end)

		t.it("fades a coil and the tail as a whole, and only them", function()
			local s = leviathan()
			s.watch(V.new(119, 20, -10), V.new(100, 24, -10))
			for name in MESH do
				t.expect(`{name} {s.faded(name)}`).toBe(`{name} {string.match(name, "^Coil") ~= nil}`)
			end
			s.watch(V.new(0, 45, -146), V.new(0, 45, -200)) -- in a spike of the tail
			for _, name in { "Tail1", "Tail2", "Tail3", "Tail4", "Tail5", "Tail_Rift" } do
				t.expect(`{name} {s.faded(name)}`).toBe(`{name} true`)
			end
			t.expect(s.faded("Torso") or s.faded("Head")).toBe(false)
		end)

		t.it("does not flicker when a piece is just beside the way to the player", function()
			-- from far out past the outermost point of the head, so that the way alone decides
			local s = leviathan()
			local balls, right = LeviathanShape.Head, -math.huge
			local at
			for i = 1, #balls, 4 do
				if balls[i] + balls[i + 3] > right then
					right, at = balls[i] + balls[i + 3], MESH.Head.joint + V.new(balls[i], balls[i + 1], balls[i + 2])
				end
			end
			local edge = MESH.Head.joint.X + right
			local function pass(beside) -- so many studs beside it
				local x = edge + beside
				s.watch(V.new(x, at.Y, at.Z - 60), V.new(x, at.Y, at.Z + 60))
				return s.faded("Head")
			end
			t.expect(pass(2)).toBe(false)
			t.expect(pass(0.5)).toBe(true)
			t.expect(pass(2)).toBe(true) -- it is faded, and stays so
			t.expect(pass(3.5)).toBe(false)
			t.expect(pass(2)).toBe(false)
		end)

		t.it("goes with the pieces as they move, and however the importer has turned them in themselves", function()
			for _, turned in { CF.new(), CF.Angles(math.rad(-90), 0, 0), CF.Angles(0, math.pi, 0) } do
				local s = leviathan(turned)
				local horn = V.new(26, 105, 146)
				s.watch(horn, horn + V.new(0, 0, 20))
				t.expect(s.faded("Head")).toBe(true)
				s.Head.CFrame = CF.new(0, 60, 0) * s.Head.CFrame
				s.watch(horn, horn + V.new(0, 0, 20))
				t.expect(s.faded("Head")).toBe(false)
				s.watch(horn + V.new(0, 60, 0), horn + V.new(0, 60, 20))
				t.expect(s.faded("Head")).toBe(true)
			end
		end)

		t.it("goes on fading while it bursts apart after a win", function()
			local s = leviathan()
			local from, to = behind(0, -70, 0, 60, 5)
			s.watch(from, to)
			t.expect(s.faded("Tail1")).toBe(true)
			-- as BossBurst does it: copies in a folder, without their joints
			local folder = Client.instance("Folder", "BossBurst")
			for name in MESH do
				local copy = Client.instance("MeshPart", name)
				copy.Size, copy.CFrame, copy.Transparency, copy.LocalTransparencyModifier = s[name].Size, s[name].CFrame, 0, 0
				copy.Parent = folder
				s[name].Transparency = 1
				s[name] = copy
			end
			s.model:SetAttribute("Burst", 1)
			folder.Parent = s.workspace
			s.watch(from, to)
			local filled, hides = picture(s, from, to)
			t.expect(hides).toBe("")
			t.expect(filled <= 0.36).toBe(true)
			t.expect(s.faded("Head")).toBe(false)
			s.Head.CFrame = CF.new(WORLD:PointToWorldSpace(from)) -- a piece that flies against the camera
			s.world.advance(0.3)
			t.expect(s.faded("Head")).toBe(true)
			folder.Parent = nil
			s.world.advance(0.3)
			t.expect(s.world.warnings).toEqual({})
		end)

		t.it("has a shape that covers its whole model", function()
			local least = 0
			for name, piece in MESH do
				local shape = LeviathanShape[name]
				t.expect(`{name} {shape ~= nil}`).toBe(`{name} true`)
				local balls = {}
				for i = 1, #shape, 4 do
					table.insert(balls, { piece.joint + V.new(shape[i], shape[i + 1], shape[i + 2]), shape[i + 3] })
				end
				for _, point in piece.points do
					local over = math.huge
					for _, ball in balls do
						over = math.min(over, (point - ball[1]).Magnitude - ball[2])
						if over <= 0 then
							break
						end
					end
					least = math.max(least, over)
				end
			end
			t.expect(least <= 0.5).toBe(true)
		end)
	end)

	t.describe("SeeThrough", function()
		t.it("fades the piece the camera is in, and nothing else", function()
			local s = golem()
			s.look(0, 20, 30)
			t.expect(s.faded("Torso")).toBe(false)
			s.look(0, 20, 3)
			t.expect(s.faded("Torso")).toBe(true)
			t.expect(s.faded("Head")).toBe(false)
			t.expect(s.faded("LeftArm")).toBe(false)
			s.look(0, 32, 0)
			t.expect(s.faded("Torso")).toBe(false)
			t.expect(s.faded("Head")).toBe(true)
			t.expect(s.world.warnings).toEqual({})
		end)

		t.it("fades what sits on a piece along with it, and that alone without it", function()
			local s = setup("crystal", {
				{ "Torso_Crystals", V.new(6, 6, 6), CF.new(0, 30, 0) }, -- before its piece in the list
				{ "Torso", V.new(12, 14, 8), CF.new(0, 20, 0) },
				{ "Core", V.new(4, 4, 4), CF.new(0, 24, -5) },
				{ "Head", V.new(8, 8, 8), CF.new(0, 42, 0) },
			})
			s.look(0, 15, 0)
			t.expect(s.faded("Torso") and s.faded("Torso_Crystals") and s.faded("Core")).toBe(true)
			t.expect(s.faded("Head")).toBe(false)
			s.look(0, 32, 0)
			t.expect(s.faded("Torso_Crystals")).toBe(true)
			t.expect(s.faded("Torso")).toBe(false)
			s.look(0, 15, 40)
			t.expect(s.faded("Torso") or s.faded("Torso_Crystals")).toBe(false)
		end)

		t.it("fades the eyes and the jaws along with the head", function()
			local s = setup("crystal", {
				{ "Eyes", V.new(4, 1, 1), CF.new(0, 34, -8) }, { "Jaw", V.new(4, 1, 4), CF.new(0, 25, -8) },
				{ "LeftJaw", V.new(1, 1, 4), CF.new(-3, 24, -10) }, { "RightJaw", V.new(1, 1, 4), CF.new(3, 24, -10) },
				{ "Jaw_Crystals", V.new(2, 1, 1), CF.new(0, 24, -11) },
				{ "Head", V.new(8, 8, 8), CF.new(0, 32, 0) }, { "Torso", V.new(12, 14, 8), CF.new(0, 15, 0) },
			})
			s.look(0, 32, 0)
			for _, name in { "Head", "Eyes", "Jaw", "LeftJaw", "RightJaw", "Jaw_Crystals" } do
				t.expect(`{name} {s.faded(name)}`).toBe(`{name} true`)
			end
			t.expect(s.faded("Torso")).toBe(false)
			s.look(0, 15, 0)
			for _, name in { "Head", "Eyes", "Jaw", "LeftJaw", "RightJaw", "Jaw_Crystals" } do
				t.expect(`{name} {s.faded(name)}`).toBe(`{name} false`)
			end
		end)

		t.it("goes on after an error, and warns of the same one only once", function()
			local s = golem()
			local pivot = s.model.GetPivot
			s.model.GetPivot = function()
				error("no pivot")
			end
			s.look(0, 20, 0)
			s.world.advance(1)
			t.expect(#s.world.warnings).toBe(1)
			t.expect(string.find(s.world.warnings[1], "SeeThrough: .*no pivot") ~= nil).toBe(true)
			s.model.GetPivot = pivot
			s.world.advance(0.3)
			t.expect(s.faded("Torso")).toBe(true)
			t.expect(#s.world.warnings).toBe(1)
		end)

		t.it("goes by the piece as it is turned", function()
			local s = golem()
			s.look(-22, 20, 0) -- along the arm that is held out
			t.expect(s.faded("LeftArm")).toBe(true)
			s.look(-14, 28, 0) -- where it would be hanging
			t.expect(s.faded("LeftArm")).toBe(false)
		end)

		t.it("does not flicker on the edge of a piece", function()
			local s = golem()
			s.look(0, 20, 4.5)
			t.expect(s.faded("Torso")).toBe(true)
			s.look(0, 20, 5.5)
			t.expect(s.faded("Torso")).toBe(true)
			s.look(0, 20, 8)
			t.expect(s.faded("Torso")).toBe(false)
			s.look(0, 20, 5.5)
			t.expect(s.faded("Torso")).toBe(false)
		end)

		t.it("changes only what this player sees", function()
			local s = golem()
			s.look(0, 20, 0)
			t.expect(s.Torso.Transparency).toBe(0)
			t.expect(s.Torso.CanQuery).toBe(true)
			t.expect(s.Torso.CanCollide).toBe(false)
		end)

		t.it("leaves one that bursts and one that is far away alone, and lets go of one that is gone", function()
			local s = golem()
			s.look(0, 20, 0)
			t.expect(s.faded("Torso")).toBe(true)
			s.model:SetAttribute("Burst", 1)
			s.world.advance(0.3)
			t.expect(s.faded("Torso")).toBe(false)
			s = golem()
			s.at = V.new(0, 0, 900)
			s.look(0, 20, 0)
			t.expect(s.faded("Torso")).toBe(false)
			s = golem()
			s.look(0, 20, 0)
			s.model.Parent = nil
			s.world.advance(0.3)
			t.expect(s.faded("Torso")).toBe(false)
			t.expect(s.world.warnings).toEqual({})
		end)

		t.it("fades a piece that flies past the camera or between it and the player when the guardian bursts", function()
			local s = golem()
			s.look(0, 6, 60, V.new(0, 5, 47))
			s.model:SetAttribute("Burst", 1)
			local folder = Client.instance("Folder", "BossBurst")
			for _, info in { { "Torso", V.new(12, 14, 8), V.new(0, 9, 54) }, { "Head", V.new(8, 8, 8), V.new(0, 8, 30) }, { "LeftArm", V.new(4, 20, 4), V.new(9, 9, 54) }, { "Core", V.new(4, 4, 4), V.new(0, 6, 61) } } do
				local copy = Client.instance("MeshPart", info[1])
				copy.Size, copy.CFrame, copy.Transparency, copy.LocalTransparencyModifier = info[2], CF.new(info[3]) * CF.Angles(0.2, 0.3, 0.1), 0, 0
				copy.Parent = folder
				s[info[1]] = copy
			end
			folder.Parent = s.workspace
			s.world.advance(0.3)
			t.expect(s.faded("Torso")).toBe(true) -- between them
			t.expect(s.faded("Core")).toBe(true) -- round the camera
			t.expect(s.faded("Head")).toBe(false) -- behind the player
			t.expect(s.faded("LeftArm")).toBe(false) -- beside them
			s.Torso.CFrame = CF.new(0, 30, 54)
			s.world.advance(0.3)
			t.expect(s.faded("Torso")).toBe(false)
			folder.Parent = nil
			s.world.advance(0.3)
			t.expect(s.world.warnings).toEqual({})
		end)

		t.it("asks nothing of the Leviathan while it is not there", function()
			local s = golem()
			s.look(0, 20, 0)
			t.expect(s.asked).toBe(0)
		end)
	end)
end

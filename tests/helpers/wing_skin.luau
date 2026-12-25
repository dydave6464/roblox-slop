-- How much of the head one sees past the real skin of the wings: the triangles of the exported files, bent by the bones
-- as WingRig sets them, and rays to a grid on the back of the head. Reads assets/models/wing_<name>/wing_<name>.fbx
-- itself (as tools/blender/wings/outline.py does), so there are no numbers to keep up to date.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Skin = {}

---------------------------------------------------------------- the file
local WIDTH = { Y = 2, C = 1, I = 4, F = 4, D = 8, L = 8 }

-- its nodes as { name, values, children }
local function nodesOf(path)
	local data = buffer.fromstring(fs.readFile(path))
	assert(buffer.readstring(data, 0, 18) == "Kaydara FBX Binary", path)
	local wide = buffer.readu32(data, 23) >= 7500 -- whole numbers of 8 bytes instead of 4
	local step = if wide then 8 else 4
	local function values(at, count)
		local found = {}
		for _ = 1, count do
			local kind = buffer.readstring(data, at, 1)
			at += 1
			if WIDTH[kind] then
				-- of these only the numbers of the objects are of interest, and only to tell them apart
				table.insert(found, buffer.readstring(data, at, WIDTH[kind]))
				at += WIDTH[kind]
			elseif kind == "S" or kind == "R" then
				local size = buffer.readu32(data, at)
				table.insert(found, buffer.readstring(data, at + 4, size))
				at += 4 + size
			else
				local n, packed, size = buffer.readu32(data, at), buffer.readu32(data, at + 4), buffer.readu32(data, at + 8)
				table.insert(found, { kind = kind, n = n, packed = packed == 1, at = at + 12, size = size })
				at += 12 + size
			end
		end
		return found
	end
	local function nodes(at, stop)
		local found = {}
		while at < stop do
			local ending = buffer.readu32(data, at)
			if ending == 0 then
				break
			end
			local count, size = buffer.readu32(data, at + step), buffer.readu32(data, at + 2 * step)
			local letters = buffer.readu8(data, at + 3 * step)
			local from = at + 3 * step + 1 + letters
			table.insert(found, { buffer.readstring(data, at + 3 * step + 1, letters), values(from, count), nodes(from + size, ending) })
			at = ending
		end
		return found
	end
	local function list(value) -- an array of the file as numbers
		local raw = buffer.readstring(data, value.at, value.size)
		local b = buffer.fromstring(if value.packed then serde.decompress("zlib", raw) else raw)
		local out = table.create(value.n)
		for i = 1, value.n do
			out[i] = if value.kind == "d" then buffer.readf64(b, 8 * (i - 1)) elseif value.kind == "f" then buffer.readf32(b, 4 * (i - 1)) else buffer.readi32(b, 4 * (i - 1))
		end
		return out
	end
	return nodes(27, buffer.len(data)), list
end

local function child(node, name)
	for _, k in node[3] do
		if k[1] == name then
			return k
		end
	end
	return nil
end

local function plain(name) -- "arm1_R\0\1SubDeformer" -> "arm1_R"
	return string.match(name, "^[^%z]*")
end

-- { points: { x, y, z ... }, held: { { bone, weight ... } }, corners: { a, b, c ... } } of each mesh
local read = {}
function Skin.meshes(wing)
	if read[wing] then
		return read[wing]
	end
	local top, list = nodesOf(`assets/models/wing_{wing}/wing_{wing}.fbx`)
	local objects, links = nil, nil
	for _, node in top do
		if node[1] == "Objects" then
			objects = node[3]
		elseif node[1] == "Connections" then
			links = node[3]
		end
	end
	local above, found = {}, {}
	for _, link in links do
		if link[2][1] == "OO" then
			above[link[2][2]] = above[link[2][2]] or link[2][3]
		end
	end
	for _, node in objects do
		if node[1] == "Geometry" then
			local points, corners, face = list(child(node, "Vertices")[2][1]), {}, {}
			for _, i in list(child(node, "PolygonVertexIndex")[2][1]) do
				table.insert(face, if i < 0 then -i else i + 1)
				if i < 0 then -- the last corner of a face
					for k = 2, #face - 1 do
						table.insert(corners, face[1])
						table.insert(corners, face[k])
						table.insert(corners, face[k + 1])
					end
					table.clear(face)
				end
			end
			local held = table.create(#points / 3)
			for i = 1, #points / 3 do
				held[i] = {}
			end
			found[node[2][1]] = { points = points, held = held, corners = corners }
		end
	end
	for _, node in objects do
		if node[1] == "Deformer" and node[2][3] == "Cluster" and child(node, "Indexes") then
			local mesh, bone = found[above[above[node[2][1]]]], plain(node[2][2])
			local weights = list(child(node, "Weights")[2][1])
			for k, i in list(child(node, "Indexes")[2][1]) do
				table.insert(mesh.held[i + 1], bone)
				table.insert(mesh.held[i + 1], weights[k])
			end
		end
	end
	read[wing] = {}
	for _, mesh in found do
		table.insert(read[wing], mesh)
	end
	return read[wing]
end

---------------------------------------------------------------- the pose
local function bent(module, rig, mesh)
	local moves = {}
	for _, side in rig.sides do
		for _, joint in side.byName do
			moves[joint.bone.Name] = { (module.place(joint, "now") * module.place(joint, "rest"):Inverse()):GetComponents() }
		end
	end
	local still = { 0, -rig.sunk, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	local out = table.create(#mesh.points)
	for i, held in mesh.held do
		local x, y, z = mesh.points[3 * i - 2], mesh.points[3 * i - 1], mesh.points[3 * i]
		local a, b, c, all = 0, 0, 0, 0
		for k = 1, #held, 2 do
			local m, weight = moves[held[k]] or still, held[k + 1]
			a += weight * (m[1] + m[4] * x + m[5] * y + m[6] * z)
			b += weight * (m[2] + m[7] * x + m[8] * y + m[9] * z)
			c += weight * (m[3] + m[10] * x + m[11] * y + m[12] * z)
			all += weight
		end
		out[3 * i - 2], out[3 * i - 1], out[3 * i] = a / all, b / all, c / all
	end
	return out
end

-- The back of the head, 1.2 studs wide and high, and the two eyes that look at it: the player's own camera, and
-- somebody straight behind.
local MIDDLE, HALF, BACK, GRID = 1.4, 0.6, 0, 10
local EYES = { own = { 4.35, 11.6 }, behind = { 1.4, 20 } }

-- shares 0..1 of the head that one sees: { own =, behind = }
function Skin.head(module, rig)
	local free = {}
	local meshes = {}
	for i, mesh in Skin.meshes(rig.wingType) do
		meshes[i] = { bent(module, rig, mesh), mesh.corners }
	end
	for name, eye in EYES do
		local covered, count = {}, 0
		for _, mesh in meshes do
			local points, corners = mesh[1], mesh[2]
			local u, v = {}, {} -- where the line from the eye through a point meets the back of the head
			for i = 1, #points / 3 do
				local z = points[3 * i]
				if z > BACK and z < eye[2] - 0.5 then
					local k = (eye[2] - BACK) / (eye[2] - z)
					u[i], v[i] = points[3 * i - 2] * k, eye[1] + (points[3 * i - 1] - eye[1]) * k - MIDDLE
				end
			end
			for t = 1, #corners, 3 do
				local a, b, c = corners[t], corners[t + 1], corners[t + 2]
				local ua, ub, uc = u[a], u[b], u[c]
				if not ua or not ub or not uc then
					continue
				end
				local va, vb, vc = v[a], v[b], v[c]
				if math.min(ua, ub, uc) > HALF or math.max(ua, ub, uc) < -HALF or math.min(va, vb, vc) > HALF or math.max(va, vb, vc) < -HALF then
					continue
				end
				for row = 1, GRID do
					local y = ((row - 0.5) / GRID * 2 - 1) * HALF
					for column = 1, GRID do
						local x, key = ((column - 0.5) / GRID * 2 - 1) * HALF, row * GRID + column
						if not covered[key] then
							local d1 = (ub - ua) * (y - va) - (vb - va) * (x - ua)
							local d2 = (uc - ub) * (y - vb) - (vc - vb) * (x - ub)
							local d3 = (ua - uc) * (y - vc) - (va - vc) * (x - uc)
							if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0) then
								covered[key] = true
								count += 1
							end
						end
					end
				end
			end
		end
		free[name] = 1 - count / (GRID * GRID)
	end
	return free
end

return Skin

-- Looks for hollows between solid parts that somebody could be shut in. Space is cut into cells of STEP
-- studs; `inside(part, { X, Y, Z })` says what is solid, `from` and `to` ({ x, y, z }) are the corners of the
-- box that is searched. What is over it and round it is open.
local Hollow = {}

local STEP = 1
-- Bodies, as the cells they take from their feet: a character is two studs wide and five high.
local CHARACTER, PEBBLE = {}, {}
for _, at in { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
	for y = 0, 5 do
		table.insert(CHARACTER, { at[1], y, at[2] })
	end
	table.insert(PEBBLE, { at[1], 0, at[2] })
end
table.insert(PEBBLE, { 0, 1, 0 })
table.insert(PEBBLE, { 0, -1, 0 })

function Hollow.new(inside, from, to)
	local step = STEP
	local nx, ny, nz = math.floor((to[1] - from[1]) / step) + 1, math.floor((to[2] - from[2]) / step) + 1, math.floor((to[3] - from[3]) / step) + 1
	local size = nx * ny * nz
	local function index(x, y, z)
		return x + nx * (z + nz * y)
	end
	local self = {}

	-- the cells that these parts fill: buffer of 0 and 1
	function self.filled(parts)
		local cells = buffer.create(size)
		for _, part in parts do
			local cf, half = part.CFrame, part.Size / 2
			local r, u, l, p = cf.RightVector, cf.UpVector, cf.LookVector, cf.Position
			local function span(axis, i, n)
				local reach = math.abs(r[axis]) * half.X + math.abs(u[axis]) * half.Y + math.abs(l[axis]) * half.Z
				return math.max(0, math.ceil((p[axis] - reach - from[i]) / step)), math.min(n - 1, math.floor((p[axis] + reach - from[i]) / step))
			end
			local x0, x1 = span("X", 1, nx)
			local y0, y1 = span("Y", 2, ny)
			local z0, z1 = span("Z", 3, nz)
			local at = { X = 0, Y = 0, Z = 0 }
			for y = y0, y1 do
				at.Y = from[2] + y * step
				for z = z0, z1 do
					at.Z = from[3] + z * step
					for x = x0, x1 do
						local i = index(x, y, z)
						if buffer.readu8(cells, i) == 0 then
							at.X = from[1] + x * step
							if inside(part, at) then
								buffer.writeu8(cells, i, 1)
							end
						end
					end
				end
			end
		end
		return cells
	end

	-- 0: the cells in which a body's feet can be; a character's, if none is given
	function self.fits(cells, body)
		local blocked = buffer.create(size)
		for y = 0, ny - 1 do
			for z = 0, nz - 1 do
				for x = 0, nx - 1 do
					if buffer.readu8(cells, index(x, y, z)) == 1 then
						for _, b in body or CHARACTER do
							local bx, by, bz = x - b[1], y - b[2], z - b[3]
							if bx >= 0 and bx < nx and by >= 0 and by < ny and bz >= 0 and bz < nz then
								buffer.writeu8(blocked, index(bx, by, bz), 1)
							end
						end
					end
				end
			end
		end
		return blocked
	end

	-- 2 is written into every free cell that is reached from outside
	function self.open(cells)
		local queue, first = {}, 1
		local function try(x, y, z)
			if x >= 0 and x < nx and y >= 0 and y < ny and z >= 0 and z < nz then
				local i = index(x, y, z)
				if buffer.readu8(cells, i) == 0 then
					buffer.writeu8(cells, i, 2)
					table.insert(queue, i)
				end
			end
		end
		for x = 0, nx - 1 do
			for z = 0, nz - 1 do
				try(x, ny - 1, z)
			end
		end
		while queue[first] do
			local i = queue[first]
			first += 1
			local x, z, y = i % nx, i // nx % nz, i // (nx * nz)
			try(x + 1, y, z)
			try(x - 1, y, z)
			try(x, y + 1, z)
			try(x, y - 1, z)
			try(x, y, z + 1)
			try(x, y, z - 1)
		end
		return cells
	end

	-- the cells with this value, { x, y, z } from 0 on
	function self.cells(cells, value: number)
		local list = {}
		for i = 0, size - 1 do
			if buffer.readu8(cells, i) == value then
				table.insert(list, { i % nx, i // (nx * nz), i // nx % nz })
			end
		end
		return list
	end

	-- The cells of `hidden` that stick out of the rock: 1. A pebble from outside touches them; the seams between
	-- two parts of the rock, which have no width, do not let it through.
	function self.sticksOut(rock, hidden)
		local free, out = self.open(self.fits(rock, PEBBLE)), buffer.create(size)
		for _, at in self.cells(free, 2) do
			for _, b in PEBBLE do
				local x, y, z = at[1] + b[1], at[2] + b[2], at[3] + b[3]
				if x >= 0 and x < nx and y >= 0 and y < ny and z >= 0 and z < nz and buffer.readu8(hidden, index(x, y, z)) == 1 then
					buffer.writeu8(out, index(x, y, z), 1)
				end
			end
		end
		return out
	end
	--[[ Where somebody who walks and jumps `jump` studs is held: { { x, y, z } } in studs, the feet of each place one can stand
	on, or fall onto, and not get away from. `cells` is what `fits` answers for a grid whose lowest layer is the ground; who reaches the rim of
	the grid is out. In the air one steers, so from a place one gets to all that is open up to `jump` over it. ]]
	function self.pits(cells, jump: number)
		local reached = buffer.create(size)
		buffer.copy(reached, 0, cells)
		self.open(reached)
		local stands, out = {}, buffer.create(size)
		for y = 0, ny - 1 do
			for z = 0, nz - 1 do
				for x = 0, nx - 1 do
					local i = index(x, y, z)
					if buffer.readu8(reached, i) == 2 and (y == 0 or buffer.readu8(cells, index(x, y - 1, z)) == 1) then
						table.insert(stands, { x, y, z, i })
					end
				end
			end
		end
		local seen, round = buffer.create(size * 4), 0
		local function getsOut(from): boolean
			round += 1
			local queue, first, highest = { from[4] }, 1, from[2] + jump / step
			buffer.writeu32(seen, from[4] * 4, round)
			while queue[first] do
				local i = queue[first]
				first += 1
				if buffer.readu8(out, i) == 1 then
					return true
				end
				local x, z, y = i % nx, i // nx % nz, i // (nx * nz)
				if x == 0 or z == 0 or x == nx - 1 or z == nz - 1 then
					return true
				end
				for _, to in { i + 1, i - 1, i + nx, i - nx, if y > 0 then i - nx * nz else i, if y < highest and y < ny - 1 then i + nx * nz else i } do
					if buffer.readu32(seen, to * 4) ~= round and buffer.readu8(cells, to) == 0 then
						buffer.writeu32(seen, to * 4, round)
						table.insert(queue, to)
					end
				end
			end
			return false
		end
		repeat
			local left, before = {}, #stands
			for _, from in stands do
				if getsOut(from) then
					buffer.writeu8(out, from[4], 1)
				else
					table.insert(left, from)
				end
			end
			stands = left
		until #stands == before
		local list = {}
		for i, at in stands do
			list[i] = { from[1] + at[1] * step, from[2] + at[2] * step, from[3] + at[3] * step }
		end
		return list
	end
	return self
end

-- `inside` for parts and for the pieces of a melted one (World.piecesOf), in plain numbers: it is asked a million times.
local frames = setmetatable({}, { __mode = "k" })
function Hollow.inside(part, at): boolean
	local f = frames[part]
	if not f then
		local size = part.Size
		f = { { part.CFrame:GetComponents() }, size.X, size.Y, size.Z, part.kind, size.Magnitude / 2 }
		frames[part] = f
	end
	local m, kind = f[1], f[5]
	local dx, dy, dz = at.X - m[1], at.Y - m[2], at.Z - m[3]
	if math.abs(dx) > f[6] or math.abs(dy) > f[6] or math.abs(dz) > f[6] then
		return false
	end
	local x = (m[4] * dx + m[7] * dy + m[10] * dz) / f[2]
	local y = (m[5] * dx + m[8] * dy + m[11] * dz) / f[3]
	local z = (m[6] * dx + m[9] * dy + m[12] * dz) / f[4]
	if kind == "Ball" then
		return x * x + y * y + z * z < 0.25
	elseif math.abs(x) > 0.5 or math.abs(y) > 0.5 or math.abs(z) > 0.5 then
		return false
	elseif kind == "WedgePart" then
		return y < z -- solid at its bottom and its back (+Z)
	elseif kind == "CornerWedgePart" then
		return y < x and y < -z -- high at +X, -Z
	elseif kind == "Cylinder" then
		return y * y + z * z < 0.25
	end
	return true
end

return Hollow

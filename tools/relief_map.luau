-- Draws the ground of the planets as pictures from above, lit from the north-west, with the pads, landmarks,
-- chests and minerals of the regions, and says how steep the ways are:
--   lune run tools/relief_map.luau <folder> [planet ...]
local fs = require("@lune/fs")
local process = require("@lune/process")

local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local PlanetLooks = require("../src/shared/PlanetLooks")

local folder = process.args[1]
local STEP = 2 -- studs a pixel, more for a wide land, so that no picture gets much over 1,000 pixels
local ids = { table.unpack(process.args, 2) }
if #ids == 0 then
	for id in Layout.planets do
		table.insert(ids, id)
	end
end

for _, id in ids do
	local P, data, look = Layout.planets[id], Outlands.data(id), PlanetLooks.of(id)
	STEP = if P.landRadius > 500 then 3 else 2
	local SIZE = math.ceil(P.landRadius * 1.024 * 2 / STEP / 2) * 2
	local lakes = Outlands.lakes(id)
	local began = os.clock()
	local heights, lowest, highest = {}, math.huge, -math.huge
	for j = 0, SIZE do
		for i = 0, SIZE do
			local x, z = (i - SIZE / 2) * STEP, (j - SIZE / 2) * STEP
			local h = if P.relief.inside(x, z) > 0 then P.relief.height(x, z) else -1000
			heights[j * (SIZE + 1) + i] = h
			if h > -1000 then
				lowest, highest = math.min(lowest, h), math.max(highest, h)
			end
		end
	end
	local seconds = os.clock() - began
	local picture = buffer.create(SIZE * SIZE * 3)
	local function dot(i, j, r, g, b)
		if i >= 0 and i < SIZE and j >= 0 and j < SIZE then
			local at = (j * SIZE + i) * 3
			buffer.writeu8(picture, at, math.clamp(r, 0, 255))
			buffer.writeu8(picture, at + 1, math.clamp(g, 0, 255))
			buffer.writeu8(picture, at + 2, math.clamp(b, 0, 255))
		end
	end
	for j = 0, SIZE - 1 do
		for i = 0, SIZE - 1 do
			local h = heights[j * (SIZE + 1) + i]
			local right, down = heights[j * (SIZE + 1) + i + 1], heights[(j + 1) * (SIZE + 1) + i]
			if h <= -1000 or right <= -1000 or down <= -1000 then
				dot(i, j, 8, 6, 20)
				continue
			end
			local x, z = (i - SIZE / 2) * STEP, (j - SIZE / 2) * STEP
			local sx, sz = (right - h) / STEP, (down - h) / STEP
			local color = data.colors[P.relief.material(x, z, math.sqrt(sx * sx + sz * sz))]
			color = if type(color) == "string" then look[color] else color
			local light = 1.35 * math.max(0.15, (0.72 + 0.6 * sx + 0.6 * sz) / math.sqrt(1 + sx * sx + sz * sz))
			local wet = false
			for _, area in lakes do
				wet = wet or (h < area.level and (x - area.at[1]) ^ 2 + (z - area.at[2]) ^ 2 < area.r ^ 2)
			end
			if wet then
				dot(i, j, 58, 96, 168)
			else
				dot(i, j, color[1] * light, color[2] * light, color[3] * light)
			end
		end
	end
	local function mark(pos, size, r, g, b)
		local i, j = (pos.x - P.center.x) // STEP + SIZE // 2, (pos.z - P.center.z) // STEP + SIZE // 2
		for a = -size, size do
			for c = -size, size do
				dot(i + a, j + c, r, g, b)
			end
		end
	end
	for _, list in P.nodes do
		for _, p in list do
			mark(p, 1, 200, 200, 210)
		end
	end
	mark(P.pad.pos, 4, 70, 225, 255)
	mark(P.arena.center, 3, 255, 60, 60)
	for _, region in P.regions do
		for tier, list in region.nodes do
			for _, p in list do
				mark(p, 1, 255, if tier == "special" then 60 elseif tier == "uncommon" then 140 else 240, 220)
			end
		end
		mark(region.landmark.pos, 3, 255, 210, 60)
		mark(region.spot.chest, 3, 60, 255, 90)
		for _, pad in region.pads do
			mark(pad.pos, 3, 70, 225, 255)
		end
	end
	local steep, where = 0, ""
	if P.wilds then
		for i, a in P.wilds.path do
			local b = P.wilds.path[i % #P.wilds.path + 1]
			local far = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
			local last = nil
			for t = 0, far, 3 do
				local x, z = a.x + (b.x - a.x) * t / far, a.z + (b.z - a.z) * t / far
				local h = Layout.groundHeight(id, x, z)
				mark({ x = x, z = z }, 0, 255, 255, 255)
				if last and math.abs(h - last) / 3 > steep then
					steep, where = math.abs(h - last) / 3, string.format("%d, %d", x - P.center.x, z - P.center.z)
				end
				last = h
			end
		end
		for _, sight in P.wilds.sights do
			for a = 0, 359, 3 do
				mark({ x = sight.pos.x + math.cos(math.rad(a)) * sight.radius, z = sight.pos.z + math.sin(math.rad(a)) * sight.radius }, 0, 255, 90, 200)
			end
			for _, flat in sight.flats do
				mark(flat.pos, 3, 255, 210, 60)
			end
			for _, list in sight.nodes do
				for _, p in list do
					mark(p, 1, 255, 160, 220)
				end
			end
		end
		for _, pad in P.wilds.pads do
			mark(pad.pos, 3, 70, 225, 255)
		end
		print(string.format("  the path round: %d places, steepest %.2f at %s", #P.wilds.path, steep, where))
	end
	fs.writeFile(`{folder}/{id}.ppm`, `P6 {SIZE} {SIZE} 255\n` .. buffer.tostring(picture))
	print(string.format("%s: heights %.0f to %.0f, %d points in %.2f s", id, lowest, highest, (SIZE + 1) ^ 2, seconds))
	-- the ways inside the regions as they were made, then those of the wilds
	local relief = P.relief.inner or P.relief
	local all = table.clone(data.changes or {})
	for _, change in if data.wilds then data.wilds.changes else {} do
		table.insert(all, change)
	end
	for n, change in all do
		if n > #(data.changes or {}) then
			relief = P.relief
		end
		if change.path and not change.add then
			local steepest = 0
			for k = 1, #change.path - 1 do
				local a, b = change.path[k], change.path[k + 1]
				local length = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
				for t = 0, length - 4, 4 do
					local function at(s)
						return relief.height(a[1] + (b[1] - a[1]) * s / length, a[2] + (b[2] - a[2]) * s / length)
					end
					steepest = math.max(steepest, math.abs(at(t + 4) - at(t)) / 4)
				end
			end
			print(string.format("  way from %d, %d: at most %.0f degrees", change.path[1][1], change.path[1][2], math.deg(math.atan(steepest))))
		end
	end
end

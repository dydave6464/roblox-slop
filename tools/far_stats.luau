-- Says what the far land of each planet costs: lune run tools/far_stats.luau [planet ...]
local process = require("@lune/process")
local FarShape = require("../src/shared/FarShape")
local Layout = require("../src/shared/Layout")
for id, P in Layout.planets do
	if #process.args > 0 and not table.find(process.args, id) then
		continue
	end
	local began, pauses = os.clock(), 0
	local patches = FarShape.build(P, id, function()
		pauses += 1
	end)
	local ms = (os.clock() - began) * 1000
	local corners, triangles, widest, unders = 0, 0, 0, 0
	for _, p in patches do
		corners += #p.corners / 3
		triangles += #p.triangles / 3
		unders += if p.under then 1 else 0
		for a = 1, 3 do
			widest = math.max(widest, p.max[a] - p.min[a])
		end
	end
	-- how the net lies to the real ground: studs above it
	local over, n, sum, worst = 0, 0, 0, 0
	for _, p in patches do
		if not p.under then
			for i = 1, #p.triangles, 3 do
				local function at(k)
					local c = (p.triangles[i + k] - 1) * 3
					return p.corners[c + 1], p.corners[c + 2], p.corners[c + 3]
				end
				local ax, ay, az = at(0)
				local bx, by, bz = at(1)
				local cx, cy, cz = at(2)
				for _, w in { { 1 / 3, 1 / 3 }, { 0.6, 0.2 }, { 0.2, 0.6 }, { 0.2, 0.2 } } do
					local u, v, q = w[1], w[2], 1 - w[1] - w[2]
					local x, y, z = ax * u + bx * v + cx * q, ay * u + by * v + cy * q, az * u + bz * v + cz * q
					local d = y - P.relief.height(x, z)
					n += 1
					sum += d
					if d > 0 then
						over += 1
						worst = math.max(worst, d)
					end
				end
			end
		end
	end
	print(`{id}: radius {P.landRadius}, {#patches} patches ({unders} below), {corners} corners, {triangles} triangles, widest {math.round(widest)}, {math.round(ms)} ms in {pauses} pieces; above the ground {math.round(over / n * 1000) / 10} %, at most {math.round(worst)}, on average {math.round(sum / n * 10) / 10}`)
end

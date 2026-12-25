-- How often the pictures of the Whisper Nebula lie over one another on a screen. A cloud is a whole
-- square of its size that faces the camera, turned by `turn`; it counts as soon as it is drawn at all,
-- also where the picture is clear, for the graphics chip blends that too.
local roblox = require("@lune/roblox")

local NebulaClouds = require("../../src/shared/NebulaClouds")

local V = roblox.Vector3
local Overdraw = {}

local HALF = math.tan(math.rad(35)) -- the camera's 70 degrees from top to bottom
local WIDE = 16 / 9

-- For a camera at `eye` that looks along `look`: the most pictures at one point of the screen, and
-- all of them together in full screens. The screen is sampled at columns x rows points.
function Overdraw.view(eye, look, light: boolean, columns: number, rows: number): (number, number)
	local right = look:Cross(if math.abs(look.Y) > 0.99 then V.xAxis else V.yAxis).Unit
	local up = right:Cross(look)
	local quads = {}
	for _, cloud in NebulaClouds.list do
		if not (light and cloud.extra) then
			local to = V.new(cloud.at[1], cloud.at[2], cloud.at[3]) - eye
			local depth = to:Dot(look)
			if depth > 1 and NebulaClouds.presence(eye.Magnitude) * NebulaClouds.nearness(to.Magnitude, cloud.size, light) > NebulaClouds.LEAST then
				local turn = math.rad(cloud.turn)
				table.insert(quads, { x = to:Dot(right) / depth / HALF, y = to:Dot(up) / depth / HALF, half = cloud.size / 2 / depth / HALF, cos = math.cos(turn), sin = math.sin(turn) })
			end
		end
	end
	local most, sum = 0, 0
	for column = 1, columns do
		local px = ((column - 0.5) / columns * 2 - 1) * WIDE
		for row = 1, rows do
			local py = (row - 0.5) / rows * 2 - 1
			local count = 0
			for _, q in quads do
				local dx, dy = px - q.x, py - q.y
				if math.abs(dx * q.cos + dy * q.sin) <= q.half and math.abs(dy * q.cos - dx * q.sin) <= q.half then
					count += 1
				end
			end
			most = math.max(most, count)
			sum += count
		end
	end
	return most, sum / (columns * rows)
end

-- The worst of every camera on a grid of `spacing` studs within `reach`, looking at the middle and
-- along the axes: most pictures, most full screens, and where.
function Overdraw.worst(light: boolean, reach: number, spacing: number, columns: number, rows: number)
	local worst = { layers = 0, screens = 0 }
	local looks = { V.xAxis, -V.xAxis, V.zAxis, -V.zAxis, V.yAxis, -V.yAxis, V.new(1, 0, 1).Unit, V.new(-1, 0, 1).Unit, V.new(1, 0, -1).Unit, V.new(-1, 0, -1).Unit }
	local steps = math.ceil(reach / spacing)
	for x = -steps, steps do
		for y = -steps, steps do
			for z = -steps, steps do
				local eye = V.new(x, y, z) * spacing
				if eye.Magnitude <= reach then
					local function try(look)
						local layers, screens = Overdraw.view(eye, look, light, columns, rows)
						if layers > worst.layers then
							worst.layers, worst.layersAt, worst.layersLook = layers, eye, look
						end
						if screens > worst.screens then
							worst.screens, worst.screensAt, worst.screensLook = screens, eye, look
						end
					end
					if eye.Magnitude > 1 then
						try(-eye.Unit)
					end
					if eye.Magnitude < 420 then -- further out the clouds are only in the middle
						for _, look in looks do
							try(look)
						end
					end
				end
			end
		end
	end
	return worst
end

return Overdraw

-- The clouds of the Whisper Nebula: where each one hangs in the place's frame, how it looks and how
-- much of it shows. Plain numbers; client NebulaView draws them as soft pictures that face the camera.
local PlaceRules = require("./PlaceRules")

local NebulaClouds = {}

NebulaClouds.APPEAR = 1500 -- studs from the middle at which the first shimmer shows
NebulaClouds.FULL = 950

-- A cloud thins out as the camera comes near and is gone before the camera is in it: a flat picture
-- close by would show that it is flat and cost a full screen of blending. Both in sizes of the cloud:
-- gone at GONE, whole BAND further out. At boosted speed the smallest cloud changes by about a tenth
-- a frame. Light devices, for which those near pictures cost the most, let them go sooner.
local GONE, LIGHT_GONE, BAND = 0.22, 0.54, 0.53
NebulaClouds.LEAST = 0.02 -- a smaller share is not drawn at all

local ROSE, VIOLET, BLUE, PALE = { 235, 50, 165 }, { 112, 48, 215 }, { 34, 84, 215 }, { 255, 150, 225 }
local DUST = { 22, 8, 40 } -- dark clouds in front of the bright ones give them depth

local function mix(a, b, t)
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- The same clouds for everybody: a small generator of its own.
local function dice(seed)
	return function(a, b)
		seed = (seed * 48271) % 2147483647
		return a + (b - a) * seed / 2147483647
	end
end

--[[ { at = { x, y, z }, size, color = { r, g, b }, soft (which picture), clear (transparency when it shows
wholly), turn (degrees), spin (degrees a second), extra (left out on light devices) } ]]
NebulaClouds.list = {}
do
	local between = dice(77)
	local function add(at, size, color, soft, clear, extra)
		table.insert(NebulaClouds.list, {
			at = at,
			size = size,
			color = color,
			soft = soft,
			clear = clear,
			turn = between(0, 360),
			spin = between(0.25, 0.7) * (if #NebulaClouds.list % 2 == 0 then 1 else -1),
			extra = extra,
		})
	end
	-- two arms wind out from the middle, rose to violet to blue
	for arm = 0, 1 do
		for i = 0, 8 do
			local u = i / 8
			local a = arm * math.pi + u * 3.7
			local r = 64 + u * 146
			local color = if u < 0.45 then mix(ROSE, VIOLET, u / 0.45) else mix(VIOLET, BLUE, (u - 0.45) / 0.55)
			local at = {
				math.cos(a) * r + between(-18, 18),
				math.sin(u * 5 + arm * 2) * 52 + between(-16, 16),
				math.sin(a) * r + between(-18, 18),
			}
			local soft = i % 4 >= 2
			add(at, between(155, 205) * (1 - 0.25 * u), color, soft, if soft then 0.18 else 0.3, i % 2 == 1)
		end
	end
	-- dust before and behind them
	for i = 0, 3 do
		local a = i / 4 * 2 * math.pi + 0.5
		add({ math.cos(a) * 165, between(-60, 60), math.sin(a) * 165 }, between(105, 150), DUST, false, 0.25, true)
	end
	-- the light round the heart
	local heart = PlaceRules.nebula.heart
	add({ heart[1], heart[2] + 8, heart[3] }, 150, PALE, true, 0.45)
end

local function ramp(value: number, from: number, to: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- 0 to 1: the share of all clouds for a camera this far from the nebula's middle.
function NebulaClouds.presence(distance: number): number
	return 1 - ramp(distance, NebulaClouds.FULL, NebulaClouds.APPEAR)
end

-- 0 to 1: the share of one cloud for a camera this far from it. `light`: fewer pictures close by.
function NebulaClouds.nearness(distance: number, size: number, light: boolean?): number
	local gone = if light then LIGHT_GONE else GONE
	return ramp(distance / size, gone, gone + BAND)
end

return NebulaClouds

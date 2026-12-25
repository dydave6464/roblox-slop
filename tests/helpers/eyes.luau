-- How far apart two colours look: CIEDE2000, for eyes that see all colours and for those blind to red or to
-- green (Machado, Oliveira and Fernandes 2009, complete). Below about 10 a mark is hard to see on its ground.
local Eyes = {}

Eyes.kinds = {
	normal = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } },
	redBlind = { { 0.152286, 1.052583, -0.204868 }, { 0.114503, 0.786281, 0.099216 }, { -0.003882, -0.048116, 1.051998 } },
	greenBlind = { { 0.367322, 0.860646, -0.227968 }, { 0.280085, 0.672501, 0.047413 }, { -0.01182, 0.04294, 0.968881 } },
}

-- `over` seen through its transparency on `ground`; colours are { r, g, b } to 255
function Eyes.mix(ground, over, transparency: number)
	local mixed = {}
	for i = 1, 3 do
		mixed[i] = over[i] + (ground[i] - over[i]) * transparency
	end
	return mixed
end

local function times(matrix, v)
	local out = {}
	for i, row in matrix do
		out[i] = row[1] * v[1] + row[2] * v[2] + row[3] * v[3]
	end
	return out
end

local TO_XYZ = { { 0.4339, 0.3762, 0.1899 }, { 0.2126, 0.7152, 0.0722 }, { 0.0177, 0.1095, 0.8729 } } -- white is 1, 1, 1

local function lab(color, kind: string)
	local light = {}
	for i, c in color do
		c /= 255
		light[i] = if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	light = times(Eyes.kinds[kind], light)
	for i, c in light do
		light[i] = math.clamp(c, 0, 1)
	end
	local f = {}
	for i, c in times(TO_XYZ, light) do
		f[i] = if c > 0.008856 then c ^ (1 / 3) else 7.787 * c + 16 / 116
	end
	return 116 * f[2] - 16, 500 * (f[1] - f[2]), 200 * (f[2] - f[3])
end

function Eyes.apart(one, two, kind: string): number
	local l1, a1, b1 = lab(one, kind)
	local l2, a2, b2 = lab(two, kind)
	local function grey(c)
		return math.sqrt(c ^ 7 / (c ^ 7 + 25 ^ 7))
	end
	local stretch = 1.5 - 0.5 * grey((math.sqrt(a1 * a1 + b1 * b1) + math.sqrt(a2 * a2 + b2 * b2)) / 2)
	a1 *= stretch
	a2 *= stretch
	local c1, c2 = math.sqrt(a1 * a1 + b1 * b1), math.sqrt(a2 * a2 + b2 * b2)
	local h1, h2 = math.deg(math.atan2(b1, a1)) % 360, math.deg(math.atan2(b2, a2)) % 360
	local turn = if c1 * c2 == 0 then 0 else (h2 - h1 + 180) % 360 - 180
	local l, c = (l1 + l2) / 2, (c1 + c2) / 2
	local h = if c1 * c2 == 0 then h1 + h2 else (h1 + turn / 2) % 360
	local function wave(times_, off)
		return math.cos(math.rad(times_ * h + off))
	end
	local t = 1 - 0.17 * wave(1, -30) + 0.24 * wave(2, 0) + 0.32 * wave(3, 6) - 0.2 * wave(4, -63)
	local dl = (l2 - l1) / (1 + 0.015 * (l - 50) ^ 2 / math.sqrt(20 + (l - 50) ^ 2))
	local dc = (c2 - c1) / (1 + 0.045 * c)
	local dh = 2 * math.sqrt(c1 * c2) * math.sin(math.rad(turn / 2)) / (1 + 0.015 * c * t)
	local blue = -2 * grey(c) * math.sin(math.rad(60 * math.exp(-((h - 275) / 25) ^ 2)))
	return math.sqrt(dl * dl + dc * dc + dh * dh + blue * dc * dh)
end

return Eyes

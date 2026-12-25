local Format = {}

local SUFFIXES = {
	{ 1e3, "K" },
	{ 1e6, "M" },
	{ 1e9, "B" },
	{ 1e12, "T" },
	{ 1e15, "Qa" },
	{ 1e18, "Qi" },
	{ 1e21, "Sx" },
	{ 1e24, "Sp" },
	{ 1e27, "Oc" },
	{ 1e30, "No" },
	{ 1e33, "Dc" },
	{ 1e36, "Ud" },
	{ 1e39, "Dd" },
	{ 1e42, "Td" },
	{ 1e45, "Qad" },
	{ 1e48, "Qid" },
	{ 1e51, "Sxd" },
	{ 1e54, "Spd" },
	{ 1e57, "Ocd" },
	{ 1e60, "Nod" },
	{ 1e63, "Vg" },
}
local LIMIT = 1e66 -- far more than anybody can have

-- "1.23e+66", also rounded down.
local function beyond(n: number): string
	local text = string.format("%.2e", n)
	if n < math.huge and tonumber(text) :: number > n then
		return string.format("%.2e", n - 5 * 10 ^ (math.floor(math.log10(n)) - 3))
	end
	return text
end

-- Round down, never up, so a player never sees more than they have.
function Format.short(n: number): string
	if n ~= n or n <= 0 then
		return "0"
	end
	if n < 1000 then
		return string.format("%d", math.floor(n))
	end
	if n >= LIMIT then
		return beyond(n)
	end
	local index = 1
	while index < #SUFFIXES and n >= SUFFIXES[index + 1][1] do
		index += 1
	end
	local suffix = SUFFIXES[index][2]
	local exp = 3 * index
	-- Thresholds come from decimal text, never from float products, so they
	-- are the exact doubles nearest the decimal values (1e29 stays 1e29).
	local decimals = if n < tonumber("1e" .. (exp + 1)) then 2 elseif n < tonumber("1e" .. (exp + 2)) then 1 else 0
	local factor = 10 ^ decimals
	local unitExp = exp - decimals
	local function step(k)
		return tonumber(k .. "e" .. unitExp)
	end
	-- Settle on the largest digits (100..999) with step(digits) <= n, so the
	-- shown value is never above the real one.
	local digits = math.clamp(math.floor(n / 10 ^ unitExp), 100, 999)
	while digits < 999 and step(digits + 1) <= n do
		digits += 1
	end
	while digits > 100 and step(digits) > n do
		digits -= 1
	end
	local text = string.format("%." .. decimals .. "f", digits / factor)
	if decimals > 0 then
		text = string.gsub(text, "0+$", "")
		text = string.gsub(text, "%.$", "")
	end
	return text .. suffix
end

-- What is still missing of something, in three digits: rounded up, never down, so that who gets that much has enough.
function Format.missing(n: number): string
	if n ~= n or n <= 0 then
		return "0"
	elseif n < 1000 then
		return Format.short(math.ceil(n))
	elseif n >= LIMIT then
		return string.format("%.2e", n)
	end
	-- steps of decimal text, as above: 10 ^ 23 and 65e24 / 1e23 are not what they look like
	local exp = tonumber(string.match(string.format("%.17e", n), "e%+?(%d+)$")) :: number
	local function step(k: number): number
		return tonumber(k .. "e" .. exp - 2) :: number
	end
	local digits = math.ceil(n / step(1))
	while step(digits - 1) >= n do
		digits -= 1
	end
	while step(digits) < n do
		digits += 1
	end
	return Format.short(step(digits))
end

-- Coin multipliers: "x1.5", "x400", "x1.5M".
function Format.multiplier(n: number): string
	if type(n) ~= "number" or n ~= n or n < 0 then
		return "x0"
	end
	if n < 1000 then
		-- floor to hundredths, never up; the +0.5 snap absorbs float noise (2.3 stays 2.3)
		local cents = math.floor(n * 100 + 0.5)
		if cents / 100 > n then
			cents -= 1
		end
		local text = string.format("%.2f", cents / 100)
		text = string.gsub(text, "0+$", "")
		text = string.gsub(text, "%.$", "")
		return "x" .. text
	end
	return "x" .. Format.short(n)
end

-- A time for the map, the tracker and every sign, rounded up: "12 s", "3:06". inWords: "12 s", "3 min",
-- "3 min 30 s".
function Format.time(seconds: number, inWords: boolean?): string
	local finite = type(seconds) == "number" and seconds == seconds and math.abs(seconds) ~= math.huge
	-- the small step keeps float noise from adding a second
	local whole = if finite then math.max(math.ceil(seconds - 1e-6), 0) else 0
	local minutes, rest = whole // 60, whole % 60
	if minutes == 0 then
		return string.format("%d s", rest)
	elseif not inWords then
		return string.format("%d:%02d", minutes, rest)
	end
	return minutes .. " min" .. (if rest > 0 then " " .. rest .. " s" else "")
end

return Format

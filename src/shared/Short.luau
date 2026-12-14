-- Writes a big number in a short way: 1234 becomes 1.2K, and 50000 becomes 50K
local UNITS = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" } -- each is 1000 times the one before
return function(n)
	for i = #UNITS, 1, -1 do
		local size = 1000 ^ i
		if n >= size then
			local part = n / size
			return string.format("%g%s", if part >= 100 then math.floor(part) else math.floor(part * 10) / 10, UNITS[i])
		end
	end
	return tostring(if n >= 100 then math.floor(n) else n)
end

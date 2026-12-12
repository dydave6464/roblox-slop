-- Writes a big number in a short way: 1234 becomes 1.2K
return function(n)
	for _, unit in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= unit[1] then
			return string.format("%.1f%s", math.floor(n / unit[1] * 10) / 10, unit[2])
		end
	end
	return tostring(n)
end

local Format = require("../src/shared/Format")

return function(t)
	t.describe("Format.time", function()
		for _, case in {
			{ 0, "0 s", "0 s" }, { -4, "0 s", "0 s" }, { 0 / 0, "0 s", "0 s" }, { math.huge, "0 s", "0 s" },
			{ 0.2, "1 s", "1 s" }, { 12, "12 s", "12 s" }, { 12 + 1e-9, "12 s", "12 s" }, { 59, "59 s", "59 s" },
			{ 59.7, "1:00", "1 min" }, { 60, "1:00", "1 min" }, { 185.2, "3:06", "3 min 6 s" }, { 210, "3:30", "3 min 30 s" },
		} do
			t.it(`writes {case[1]} seconds as {case[2]} and {case[3]}`, function()
				t.expect(Format.time(case[1])).toBe(case[2])
				t.expect(Format.time(case[1], true)).toBe(case[3])
			end)
		end
	end)

	t.describe("Format.missing", function()
		t.it("rounds up in three digits, also where floats are coarse", function()
			for _, case in {
				{ 0, "0" }, { -5, "0" }, { 0 / 0, "0" }, { 0.2, "1" }, { 999.2, "1K" }, { 1000, "1K" }, { 1001, "1.01K" }, { 379000001, "380M" },
				{ 500e6, "500M" }, { 63.766e24, "63.8Sp" }, { 65e24, "65Sp" }, { 64.999e24, "65Sp" }, { 65e24 - 1e21, "65Sp" }, { 1e23, "100Sx" },
				{ 99.91e24, "100Sp" }, { 1e30, "1No" },
			} do
				t.expect(Format.missing(case[1])).toBe(case[2])
			end
		end)
		t.it("never says too little, nor a step too much, up to 1e66", function()
			local EXP = { K = 3, M = 6, B = 9, T = 12, Qa = 15, Qi = 18, Sx = 21, Sp = 24, Oc = 27, No = 30, Dc = 33, Ud = 36, Dd = 39, Td = 42, Qad = 45, Qid = 48, Sxd = 51, Spd = 54, Ocd = 57, Nod = 60, Vg = 63 }
			local wrong, seed = {}, 7
			for exp = 3, 65 do
				for i = 1, 400 do
					seed = (seed * 16807) % 2147483647
					-- every second one is a whole number of steps: that must stay as it is
					local n = if i % 2 == 0 then tonumber(100 + seed % 900 .. "e" .. exp - 2) else (1 + seed / 2147483647 * 9) * 10 ^ exp
					local said = Format.missing(n)
					local number, suffix = string.match(said, "^([%d%.]+)(%a+)$")
					local value = tonumber(number .. "e" .. EXP[suffix])
					if value < n or value > n * 1.0101 or (i % 2 == 0 and value ~= n) then
						table.insert(wrong, `{n}: {said}`)
					end
				end
			end
			t.expect(table.concat(wrong, ", ")).toBe("")
		end)
	end)

	t.describe("Format.short", function()
		local cases = {
			{ 0, "0" },
			{ 999, "999" },
			{ 1000, "1K" },
			{ 1250, "1.25K" },
			{ 12500, "12.5K" },
			{ 125000, "125K" },
			{ 999999, "999K" },
			{ 1e6, "1M" },
			{ 2.5e9, "2.5B" },
			{ 5e12, "5T" },
			{ 7.02e15, "7.02Qa" },
			{ 1e18, "1Qi" },
			{ 1e21, "1Sx" },
			{ 1e24, "1Sp" },
			{ 1e27, "1Oc" },
			{ 1e30, "1No" },
			{ 1e33, "1Dc" },
			{ 999.9e33, "999Dc" },
			{ 1e36, "1Ud" },
			{ 1.2399e36, "1.23Ud" },
			{ 1e39, "1Dd" },
			{ 1e42, "1Td" },
			{ 1e45, "1Qad" },
			{ 1e48, "1Qid" },
			{ 1e51, "1Sxd" },
			{ 1e54, "1Spd" },
			{ 1e57, "1Ocd" },
			{ 88.88e60, "88.8Nod" },
			{ 1e63, "1Vg" },
			{ 999.99e63, "999Vg" },
			{ 1999, "1.99K" },
			{ 999.9, "999" },
			{ 500e6, "500M" },
			{ 2e15, "2Qa" },
			{ 999999999999, "999B" },
			{ 4999999999999, "4.99T" },
			{ 999999999999999, "999T" },
			{ 4999999999999999, "4.99Qa" },
			{ 999999.999999, "999K" },
			{ 1009999999999, "1T" },
			{ 9999999999999, "9.99T" },
			{ 1150, "1.15K" },
			{ 9009999999999998, "9Qa" },
			{ 9.01e15 - 8000, "9Qa" },
			{ 5e18 - 1024, "4.99Qi" },
			{ 5e18 - 4e6, "4.99Qi" },
			{ 1e29, "100Oc" },
			{ 1e18 - 1024, "999Qa" },
			{ 1e21 - 1e6, "999Qi" },
			{ 9007199254740992, "9Qa" },
			{ 9007199254740993, "9Qa" },
		}
		for _, c in cases do
			t.it("formats " .. tostring(c[1]), function()
				t.expect(Format.short(c[1])).toBe(c[2])
			end)
		end

		t.it("returns 0 for negative numbers", function()
			t.expect(Format.short(-5)).toBe("0")
		end)
		t.it("returns 0 for NaN", function()
			t.expect(Format.short(0 / 0)).toBe("0")
		end)
		t.it("uses scientific notation above the last suffix, rounded down too", function()
			for _, case in { { 1e66, "1.00e+66" }, { 1.23e70, "1.23e+70" }, { 1.2399e70, "1.23e+70" }, { 9.999e70, "9.99e+70" }, { 1.7e308, "1.70e+308" } } do
				t.expect(Format.short(case[1])).toBe(case[2])
			end
		end)
	end)

	t.describe("Format.multiplier", function()
		local cases = {
			{ 1, "x1" }, { 1.5, "x1.5" }, { 1.25, "x1.25" }, { 2, "x2" }, { 2.3, "x2.3" },
			{ 6.75, "x6.75" }, { 100, "x100" }, { 400, "x400" }, { 999.5, "x999.5" }, { 0, "x0" },
			{ 999.999, "x999.99" }, { 3.375, "x3.37" }, { 10.125, "x10.12" }, { 1000, "x1K" }, { 2000, "x2K" }, { 33750, "x33.7K" },
			{ 1.5e6, "x1.5M" }, { 1e15, "x1Qa" },
			{ -1, "x0" }, { 0 / 0, "x0" },
		}
		for _, c in cases do
			t.it("formats " .. tostring(c[1]), function()
				t.expect(Format.multiplier(c[1])).toBe(c[2])
			end)
		end
		t.it("handles non-numbers", function()
			t.expect(Format.multiplier("5" :: any)).toBe("x0")
			t.expect(Format.multiplier(nil :: any)).toBe("x0")
		end)
		t.it("handles infinity", function()
			t.expect(Format.multiplier(math.huge)).toBe("x" .. Format.short(math.huge))
		end)
	end)
end

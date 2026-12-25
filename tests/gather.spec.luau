local Gather = require("../src/shared/Gather")

local DAY = 20811 * 86400 -- a midnight, UTC

return function(t)
	t.describe("Gather", function()
		t.it("starts the Rift Leviathan every hour at :15 and the Star Heart every even hour at :45", function()
			for hour = 0, 47 do
				local from = DAY + hour * 3600
				t.expect(Gather.next(from, "leviathan").startsAt).toBe(from + 900)
				local heart = Gather.next(from, "star_heart").startsAt
				t.expect(heart).toBe(from + 2700 + if hour % 2 == 0 then 0 else 3600)
			end
		end)
		t.it("names an event by its kind and start, with its way in and its end", function()
			t.expect(Gather.next(DAY)).toEqual({
				kind = "leviathan",
				id = "leviathan_" .. (DAY + 900),
				opensAt = DAY + 720,
				startsAt = DAY + 900,
				endsAt = DAY + 900 + 360,
			})
			local heart = Gather.next(DAY, "star_heart")
			t.expect(heart.endsAt - heart.startsAt).toBe(240)
			t.expect(heart.startsAt - heart.opensAt).toBe(180)
		end)
		t.it("knows at every second of two hours what is next, running and open", function()
			local seen = {}
			for now = DAY, DAY + 7199 do
				local nextOne, running, open = Gather.next(now), Gather.at(now), Gather.open(now)
				t.expect(nextOne.startsAt > now).toBe(true)
				if running then
					seen[running.id] = (seen[running.id] or 0) + 1
					t.expect(running.startsAt <= now and now < running.endsAt).toBe(true)
					t.expect(open).toEqual(running)
				elseif now >= nextOne.opensAt then
					t.expect(open).toEqual(nextOne)
				else
					t.expect(open).toBeNil()
				end
			end
			t.expect(seen).toEqual({
				["leviathan_" .. (DAY + 900)] = 360,
				["star_heart_" .. (DAY + 2700)] = 240,
				["leviathan_" .. (DAY + 4500)] = 360,
			})
		end)
		t.it("gives an event the same name with fractions of a second", function()
			t.expect(Gather.at(DAY + 900.7).id).toBe(Gather.next(DAY + 899.3).id)
		end)
		t.it("does not fail with a clock that makes no sense", function()
			for _, bad in { 0 / 0, math.huge, -math.huge, -5, 1e300, "x" } do
				t.expect(Gather.next(bad :: any).startsAt).toBe(900)
				t.expect(Gather.at(bad :: any)).toBeNil()
			end
			t.expect(Gather.at(3)).toBeNil()
		end)

		t.it("finds room for one outside the timetable that never meets another one", function()
			local day = 1_700_000_000 // 86400 * 86400
			for now = day, day + 86400, 7 do
				local at = Gather.extraAt(now)
				t.expect(at >= now and at <= now + 1000).toBe(true)
				t.expect(Gather.extraAt(at)).toBe(at)
				local extra = Gather.extra("star_heart", at)
				t.expect(extra.opensAt).toBe(at)
				t.expect(extra.startsAt - at).toBe(Gather.WAY_IN)
				t.expect(extra.endsAt <= Gather.next(at).opensAt).toBe(true)
				if at > now then -- right after the one that was coming
					t.expect(Gather.at(at - 1) ~= nil).toBe(true)
				end
			end
		end)

		t.it("names one outside the timetable by its hour, other than those of the timetable", function()
			local now = 1_700_000_000
			local a, b, later = Gather.extra("star_heart", now), Gather.extra("star_heart", now + 5), Gather.extra("star_heart", now + 3600)
			t.expect(a.id).toBe(b.id)
			t.expect(a.id == later.id).toBe(false)
			t.expect(string.match(a.id, "^star_heart_x%d+$") ~= nil).toBe(true)
		end)
	end)
end

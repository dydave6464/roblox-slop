-- Wing families and the weather that follows from the clock.
local Catalog = require("../src/shared/Catalog")
local Families = require("../src/shared/Families")
local SpaceWeather = require("../src/shared/SpaceWeather")

local PERIOD, LENGTH = SpaceWeather.PERIOD, SpaceWeather.LENGTH
local START = 1_766_534_400 -- 24 December 2025, 00:00 UTC

return function(t)
	t.describe("Wing families", function()
		t.it("have every wing of the game exactly once", function()
			local seen = {}
			for family, def in Families.list do
				t.expect(table.find(Families.order, family) ~= nil).toBe(true)
				for _, wingType in def.wings do
					t.expect(seen[wingType]).toBeNil()
					seen[wingType] = family
				end
			end
			for _, wingType in Families.special.wings do -- a page in the book, but no family
				t.expect(seen[wingType]).toBeNil()
				t.expect(Families.of(wingType)).toBeNil()
				t.expect(Catalog.wings[wingType] ~= nil).toBe(true)
				seen[wingType] = "special"
			end
			for wingType in Catalog.wings do
				if seen[wingType] == "special" then
					continue
				end
				if not seen[wingType] then
					error(wingType .. " has no family", 0)
				end
				t.expect(Families.of(wingType)).toBe(seen[wingType])
			end
			t.expect(Families.of("nonsense")).toBeNil()
		end)

		t.it("have weather only when their planet is built", function()
			for _, family in Families.order do
				local planet = Families.list[family].planet
				t.expect(table.find(Families.built(), family) ~= nil).toBe(planet == nil or Catalog.planets[planet] ~= nil)
			end
		end)
	end)

	t.describe("Space weather", function()
		t.it("lasts ten minutes from every half hour", function()
			local family, ends = SpaceWeather.at(START)
			t.expect(Families.isBuilt(family :: string)).toBe(true)
			t.expect(ends).toBe(START + LENGTH)
			t.expect((SpaceWeather.at(START + LENGTH - 1))).toBe(family)
			t.expect((SpaceWeather.at(START + LENGTH))).toBeNil()
			t.expect((SpaceWeather.at(START + PERIOD - 1))).toBeNil()
			local nextFamily, begins = SpaceWeather.next(START + 5)
			t.expect(begins).toBe(START + PERIOD)
			t.expect((SpaceWeather.at(begins))).toBe(nextFamily)
		end)

		t.it("gives every family the same share and never the same twice in a row", function()
			local built, counts, before = Families.built(), {}, nil
			local first = START // PERIOD // #built * #built * PERIOD -- where a round begins
			for i = 0, 200 * #built - 1 do
				local family = SpaceWeather.at(first + i * PERIOD) :: string
				t.expect(family ~= before).toBe(true)
				counts[family], before = (counts[family] or 0) + 1, family
			end
			for _, family in built do
				t.expect(counts[family]).toBe(200)
			end
		end)

		t.it("does not always come in the same order", function()
			local list, orders, n = { "a", "b", "c", "d", "e" }, {}, 0
			for round = 78000, 78099 do
				local order = table.concat(SpaceWeather.round(round, list))
				n += if orders[order] then 0 else 1
				orders[order] = true
			end
			t.expect(n > 40).toBe(true)
		end)

		t.it("counts the seconds between two times, whole or in pieces", function()
			local from, to = START - 777, START + 5 * PERIOD + 123
			local whole, pieces = SpaceWeather.between(from, to), {}
			local at = from
			while at < to do
				local till = math.min(at + 37, to)
				for family, seconds in SpaceWeather.between(at, till) do
					pieces[family] = (pieces[family] or 0) + seconds
				end
				at = till
			end
			t.expect(pieces).toEqual(whole)
			local sum = 0
			for _, seconds in whole do
				sum += seconds
			end
			t.expect(sum).toBe(5 * LENGTH + 123)
			t.expect(next(SpaceWeather.between(START + LENGTH, START + PERIOD))).toBeNil()
			t.expect(next(SpaceWeather.between(START + 5, START + 5))).toBeNil()
		end)
	end)
end

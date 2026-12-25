-- The daily ladder: order, days, full storage and clocks.
local Catalog = require("../src/shared/Catalog")
local Daily = require("../src/shared/Daily")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local DAY = 86400
local START = 20000 * DAY

local function half()
	return 0.5
end

return function(t)
	t.describe("Daily", function()
		t.it("goes up the ladder, one step a day, and begins again after day 7", function()
			local p = Profile.new()
			local minute = Rewards.perMinute(p)
			local given = {}
			for day = 0, 7 do
				local now = START + day * DAY + 5
				t.expect(Daily.next(p)).toBe(day % 7 + 1)
				given[day + 1] = Daily.claim(p, now, half)
				t.expect(given[day + 1] ~= nil).toBe(true)
				t.expect(select(2, Daily.claim(p, now + DAY - 10, half))).toBe("claimed")
			end
			t.expect(given[1].coins).toBe(math.floor(10 * minute))
			t.expect(given[2].auraPoints).toBe(60)
			t.expect(given[3].energy).toBe(5)
			t.expect(given[4].coins).toBe(math.floor(20 * minute))
			t.expect(given[5].fragments).toBe(1)
			t.expect(given[6].coins).toBe(math.floor(30 * minute))
			t.expect(given[7].wing.mutation ~= "normal").toBe(true)
			t.expect(Catalog.wings[given[7].wing.wingType].source).toBe("boss")
			t.expect(given[8].coins).toBe(math.floor(10 * minute))
			t.expect(p.daily).toEqual({ day = 20007, step = 1 })
		end)
		t.it("waits after missed days", function()
			local p = Profile.new()
			Daily.claim(p, START, half)
			t.expect(Daily.next(p)).toBe(2)
			t.expect(Daily.claim(p, START + 50 * DAY, half).auraPoints).toBe(60)
		end)
		t.it("pays nothing to a clock that runs back, or twice around midnight", function()
			local p = Profile.new()
			Daily.claim(p, START, half)
			for _, now in { START - 1, START - 30 * DAY, 0, START + DAY - 1 } do
				t.expect(Daily.canClaim(p, now)).toBe(false)
				t.expect(Daily.readyAt(p, now)).toBe(START + DAY)
			end
			t.expect(Daily.canClaim(p, START + DAY)).toBe(true)
			t.expect(Daily.readyAt(p, START + DAY)).toBe(START + DAY)
		end)
		t.it("keeps the wing of day 7 until there is room", function()
			local p = Profile.new()
			p.daily = { day = 5, step = 6 }
			while #p.wings < Rules.wingLimit(p) do
				Rules.addWing(p, "shard", 0)
			end
			t.expect(select(2, Daily.claim(p, START, half))).toBe("inventory_full")
			t.expect(p.daily).toEqual({ day = 5, step = 6 })
			table.remove(p.wings)
			t.expect(Daily.claim(p, START + 3 * DAY, half).wing ~= nil).toBe(true)
			t.expect(Daily.next(p)).toBe(1)
		end)
		t.it("is offered to a new player only after the pickaxe step, also while its wings wait for room", function()
			local p = Profile.new()
			p.firstFlight = { fly = true, sell = true }
			t.expect(Daily.isOffered(p, START)).toBe(false)
			for _, value in { 1, true } do
				p.firstFlight.pickaxe = value
				t.expect(Daily.isOffered(p, START)).toBe(true)
			end
			Daily.claim(p, START, half)
			t.expect(Daily.isOffered(p, START)).toBe(false)
			t.expect(Daily.isOffered(p, START + DAY)).toBe(true)
		end)
		t.it("survives saving", function()
			local p = Profile.new()
			Daily.claim(p, START, half)
			p = Profile.reconcile(Profile.toSave(p), START + 60)
			t.expect(Daily.canClaim(p, START + 60)).toBe(false)
			t.expect(Daily.next(p)).toBe(2)
		end)
		t.it("shows the ladder", function()
			local p = Profile.new()
			local function states(now)
				local out = {}
				for i, row in Daily.view(p, now) do
					t.expect(row.text ~= "").toBe(true)
					out[i] = string.sub(row.state, 1, 1)
				end
				return table.concat(out)
			end
			t.expect(states(START)).toBe("nllllll")
			Daily.claim(p, START, half)
			t.expect(states(START)).toBe("tllllll")
			t.expect(states(START + DAY)).toBe("tnlllll")
			p.daily.step = 7
			t.expect(states(START)).toBe("ttttttt")
			t.expect(states(START + DAY)).toBe("nllllll")
			t.expect(Daily.view(p, START)[7].text).toBe("Mutated Shard Wings or Crystal Wings")
		end)
	end)
end

-- The rules of the Star Heart played through: alone, with twelve, with some who stop, come late or do little.
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local StarHeartRules = require("../src/shared/StarHeartRules")

local SECONDS, SWING = 240, 0.43

-- workers: { from, to, pace } in seconds, and the part of the fastest pace at which they hit. Answers the heart, when it
-- broke (nil if it did not), when each piece broke off, and what was left at each fifth of a second.
local function play(workers)
	local heart = StarHeartRules.new(0, SECONDS)
	local nextAt, stages, lefts, brokeAt = {}, {}, {}, nil
	for i, worker in workers do
		nextAt[i] = worker[1]
	end
	for t = 0, SECONDS * 20 - 1 do
		local now = t / 20
		for i, worker in workers do
			if not brokeAt and now >= nextAt[i] and now < worker[2] then
				nextAt[i] += SWING / (worker[3] or 0.85)
				local pieces, over = StarHeartRules.hit(heart, i, now)
				for _ = 1, pieces do
					table.insert(stages, now)
				end
				brokeAt = if over then now else nil
			end
		end
		if t % 4 == 0 then
			table.insert(lefts, StarHeartRules.left(heart))
		end
	end
	return heart, brokeAt, stages, lefts
end

local function many(count, from, to, pace)
	local out = {}
	for i = 1, count do
		out[i] = { from or 0, to or SECONDS, pace }
	end
	return out
end

local function both(a, b)
	local out = table.clone(a)
	for _, worker in b do
		table.insert(out, worker)
	end
	return out
end

return function(t)
	t.describe("StarHeartRules", function()
		t.it("takes one good player under two minutes, and gets faster with everybody who helps, but never quick", function()
			local wanted = { [1] = { 105, 115 }, [2] = { 85, 95 }, [3] = { 75, 85 }, [6] = { 60, 70 }, [12] = { 50, 58 } }
			local last = math.huge
			for count = 1, 12 do
				local _, at, stages = play(many(count, 0, SECONDS, 1))
				local range = wanted[count] or { 50, 115 }
				t.expect(`{count}: {at >= range[1] and at <= range[2]}`).toBe(`{count}: true`)
				t.expect(`{count}: {at < last}`).toBe(`{count}: true`)
				last = at
				t.expect(#stages).toBe(3)
				t.expect(stages[1] < stages[2] and stages[2] < stages[3] and stages[3] < at).toBe(true)
				t.expect(stages[2] / at).toBeCloseTo(0.5, 0.05)
			end
		end)

		t.it("gets faster with more players at every pace, by a tenth at least from one to two to three", function()
			for _, pace in { 0.25, 0.55, 0.75, 1 } do
				local last = nil
				for _, count in { 1, 2, 3, 6, 12 } do
					local _, at = play(many(count, 0, SECONDS, pace))
					local time = at or SECONDS + 1
					t.expect(`{count} at {pace}: {last == nil or time < last * (if count <= 3 then 0.91 else 0.95)}`).toBe(`{count} at {pace}: true`)
					last = time
				end
			end
		end)

		t.it("counts every hit in full as long as all together are no faster than one good player", function()
			local slow = {}
			for i = 1, 12 do -- one hit each 7 s, one after the other
				slow[i] = { i * 0.58, 100, SWING / 7 }
			end
			for _, workers in { many(1, 0, 100, 0.25), many(1, 0, 100, 0.9), many(3, 0, 100, 0.25), many(3, 0, 100, 0.3), slow } do
				local heart = play(workers)
				local hits = 0
				for _, worker in heart.workers do
					hits += worker.hits
				end
				t.expect(StarHeartRules.left(heart)).toBeCloseTo(1 - hits / StarHeartRules.HITS, 1e-6)
			end
		end)

		t.it("can still be done by one at full pace who begins as late as one may come, but not by one who hardly hits", function()
			for from = 0, 220, 10 do
				local _, at = play(many(1, from, SECONDS, 1))
				t.expect(`from {from}: {at ~= nil and at <= SECONDS - 5}`).toBe(`from {from}: true`)
			end
			for from = 0, 220, 20 do
				local _, at = play(many(1, from, SECONDS, 0.25))
				t.expect(`slow from {from}: {at}`).toBe(`slow from {from}: nil`)
			end
		end)

		t.it("does not take longer by one more hit, whenever it comes (played at random)", function()
			math.randomseed(7)
			local function between(a, b)
				return a + math.random() * (b - a)
			end
			for round = 1, 300 do
				local hits, now = {}, between(0, 200)
				local mean = between(0.03, 1.2)
				while now < SECONDS do
					table.insert(hits, now)
					-- often several in the same instant, now and then a break
					now += if math.random() < 0.3 then 0 elseif math.random() < 0.02 then between(3, 30) else between(0, 2 * mean)
				end
				local function broken(extra)
					local heart, given = StarHeartRules.new(0, SECONDS), false
					for i, at in hits do
						if not given and extra and extra <= at then
							given = true
							local _, over = StarHeartRules.hit(heart, "more", extra)
							if over then
								return extra
							end
						end
						local _, over = StarHeartRules.hit(heart, i % 5, at)
						if over then
							return at
						end
					end
					return math.huge
				end
				local alone = broken()
				for _ = 1, 10 do
					local extra = between(0, SECONDS)
					local with = broken(extra)
					if with > alone then
						t.expect(`round {round}, {extra}: {with}`).toBe(`at most {alone}`)
					end
				end
			end
		end)

		t.it("is never harder with a helper, at any pace, whenever they come and go", function()
			local helpers = {}
			for _, every in { 7, 15 } do
				for _, count in { 1, 3, 11 } do
					helpers[`{count} who hit once each {every} s`] = many(count, 0, SECONDS, SWING / every)
				end
			end
			for _, from in { 30, 90, 130, 170 } do
				for _, pace in { 0.25, 1 } do
					helpers[`3 more at {pace} from {from} s`] = many(3, from, SECONDS, pace)
				end
				helpers[`3 more for 20 s from {from} s`] = many(3, from, from + 20, 1)
			end
			for _, count in { 1, 3 } do
				for _, pace in { 0.25, 0.55, 0.75, 1 } do
					local own = many(count, 0, SECONDS, pace)
					local _, alone, _, before = play(own)
					for name, more in helpers do
						local _, at, _, lefts = play(both(own, more))
						local worse = 0
						for i, left in lefts do
							worse = math.max(worse, left - before[i])
						end
						t.expect(`{count} at {pace} with {name}: {worse < 1e-9 and (alone == nil or at ~= nil and at <= alone)}`).toBe(`{count} at {pace} with {name}: true`)
					end
				end
			end
		end)

		t.it("shows less every few seconds while people mine, also when many come at once", function()
			for _, workers in { both(many(1), many(8, 90)), both(many(1, 0, SECONDS, 0.55), many(11, 130, SECONDS, 0.55)), many(12), many(1, 0, SECONDS, 0.25) } do
				local _, _, _, lefts = play(workers)
				for i = 11, #lefts do -- two seconds
					t.expect(lefts[i] < lefts[i - 10] or lefts[i] == 0).toBe(true)
				end
			end
		end)

		t.it("does not wait for those who go", function()
			local _, at = play(both(many(11, 0, 30), many(1)))
			t.expect(at ~= nil and at < 130).toBe(true)
		end)

		t.it("does not break when everybody stops, and nothing is saved up meanwhile", function()
			local heart, at = play(many(12, 0, 25))
			t.expect(at).toBeNil()
			t.expect(StarHeartRules.left(heart) > 0.4).toBe(true)
			local alone, never = play(many(1, 0, 5))
			t.expect(never).toBeNil()
			t.expect(StarHeartRules.left(alone) > 0.9).toBe(true)
			local left = StarHeartRules.left(heart)
			for i = 1, 200 do
				StarHeartRules.hit(heart, i, 100)
			end
			t.expect(StarHeartRules.left(heart) > left - 0.05).toBe(true)
		end)

		t.it("counts who works on it, and who is at it right now", function()
			local heart = StarHeartRules.new(0, SECONDS)
			for id, at in { a = 0, b = 10, c = 18 } do
				StarHeartRules.hit(heart, id, at)
			end
			t.expect(StarHeartRules.workers(heart, 20)).toBe(3)
			t.expect(StarHeartRules.workers(heart, 20, StarHeartRules.NEAR)).toBe(1)
			t.expect(StarHeartRules.workers(heart, 25)).toBe(2)
			t.expect(StarHeartRules.isWorking(heart, "a", 25)).toBe(false)
			t.expect(StarHeartRules.isWorking(heart, "nobody", 25)).toBe(false)
		end)

		t.it("asks three hundredths of an equal share for the reward", function()
			local heart = StarHeartRules.new(0, SECONDS)
			for i = 1, 12 do
				StarHeartRules.hit(heart, i, 1)
			end
			t.expect(StarHeartRules.hasWorked(heart, 1)).toBe(false)
			for _ = 1, 7 do
				StarHeartRules.hit(heart, 1, 1)
			end
			t.expect(StarHeartRules.hasWorked(heart, 1)).toBe(true)
			t.expect(StarHeartRules.hasWorked(heart, 2)).toBe(false)
			t.expect(StarHeartRules.hasWorked(heart, "nobody")).toBe(false)
			-- the same eight hits, however many others there are and however much they do
			for i = 1, 500 do
				StarHeartRules.hit(heart, "busy", 1 + i * SWING)
			end
			t.expect(StarHeartRules.hasWorked(heart, 1)).toBe(true)
		end)
	end)

	t.describe("The pay of the Star Heart", function()
		t.it("is four minutes, five of the best special mineral and three of its crystals", function()
			local p = Profile.new()
			p.unlocked.volcanic = true
			local minute = Economy.activePerMinute(p)
			local before = p.energy.volcanic or 0
			local given = StarHeartRules.pay(p, false)
			t.expect(given.coins).toBe(math.floor(4 * minute))
			t.expect(p.coins).toBe(given.coins)
			t.expect(p.minerals).toEqual({ [Catalog.planets.volcanic.minerals.special] = 5 })
			t.expect(p.energy.volcanic - before).toBe(3)
			t.expect(given.fragments).toBeNil()
			t.expect(p.fragments.volcanic or 0).toBe(0)
			t.expect(StarHeartRules.payPiece(p)).toBe(math.floor(minute))
		end)

		t.it("gives the lucky one a fragment on top", function()
			local p = Profile.new()
			t.expect(StarHeartRules.pay(p, true).fragments).toBe(1)
			t.expect(p.fragments.crystal).toBe(1)
		end)

		t.it("pays minerals that do not fit as the merchant would", function()
			local special = Catalog.minerals[Catalog.planets.crystal.minerals.special]
			for free, kept in { [0] = 0, [2] = 2, [5] = 5 } do
				local p = Profile.new()
				p.minerals.quartz = Rules.backpackCapacity(p) - free
				local minute = Economy.activePerMinute(p)
				local given = StarHeartRules.pay(p, false)
				t.expect(given.minerals).toBe(kept)
				t.expect(given.coins).toBe(math.floor(4 * minute + (5 - kept) * special.value))
				t.expect(Rules.backpackCount(p) <= Rules.backpackCapacity(p)).toBe(true)
			end
		end)

		t.it("counts without what a friend has lent", function()
			local p = Profile.new()
			t.expect(StarHeartRules.perMinute(p)).toBe(Economy.rewardPerMinute(p))
		end)
	end)
end

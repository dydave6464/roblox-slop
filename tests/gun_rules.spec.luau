-- The six guns, the fight zone, the rhythm of the shots and the three weapon slots.
local fs = require("@lune/fs")

local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local WINGS = require("./helpers/coming_wings").all

local NAN = 0 / 0
local GUNS = { "carbine", "gatling", "lance", "launcher", "rifle", "scatter" }

local function length(v)
	return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

local function degreesBetween(a, b)
	local dot = (a.x * b.x + a.y * b.y + a.z * b.z) / (length(a) * length(b))
	return math.deg(math.acos(math.clamp(dot, -1, 1)))
end

-- The style of every wing as the client draws it, read from the source of its looks.
local function drawnStyles()
	local path = "src/client/WingLooks.luau"
	if not fs.isFile(path) then
		path = "src/client/WingVisuals.luau"
	end
	local styles = {}
	for wingType, style in string.gmatch(fs.readFile(path), '\n\t([%w_]+) = { style = "(%a+)"') do
		styles[wingType] = style
	end
	return styles
end

return function(t)
	t.describe("guns", function()
		t.it("are six, with the numbers of the design", function()
			local ids = {}
			for id in GunRules.guns do
				table.insert(ids, id)
			end
			table.sort(ids)
			t.expect(ids).toEqual(GUNS)
			local function row(id)
				local g = GunRules.guns[id]
				return { g.name, g.style, g.interval, g.damage, g.speed, g.range }
			end
			t.expect(row("rifle")).toEqual({ "Blade Rifle", "blade", 0.16, 0.457, 300, 300 })
			t.expect(row("gatling")).toEqual({ "Plate Gatling", "plate", 0.10, 0.286, 320, 260 })
			t.expect(row("scatter")).toEqual({ "Flame Scatter", "flame", 0.70, 0.40, 220, 140 })
			t.expect(row("lance")).toEqual({ "Crystal Lance", "crystal", 0.90, 2.571, 600, 300 })
			t.expect(row("launcher")).toEqual({ "Void Launcher", "void", 1.10, 3.143, 130, 260 })
			t.expect(row("carbine")).toEqual({ "Star Carbine", "star", 0.75, 0.714, 260, 300 })
		end)

		t.it("differ in pellets, burst and hit radius only where the design says so", function()
			for id, g in GunRules.guns do
				t.expect(g.pellets).toBe(if id == "scatter" then 5 else 1)
				t.expect(g.spread).toBe(if id == "scatter" then 12 else 0)
				t.expect(g.burst).toBe(if id == "carbine" then 3 else 1)
				t.expect(g.burstGap).toBe(if id == "carbine" then 0.09 else 0)
				t.expect(g.hitRadius).toBe(if id == "launcher" then 5 else 0)
			end
		end)

		t.it("all do the same damage in a second, the power of the wing / 0.35, within 1 percent", function()
			local wanted = 1 / 0.35
			for _, g in GunRules.guns do
				local perSecond = g.damage * g.pellets * g.burst / g.interval
				t.expect(perSecond).toBeCloseTo(wanted, wanted * 0.01)
			end
		end)

		t.it("finish a burst before the next shot", function()
			for _, g in GunRules.guns do
				t.expect((g.burst - 1) * g.burstGap < g.interval).toBe(true)
			end
		end)
	end)

	t.describe("gunOf", function()
		t.it("knows the style of every wing, and no other", function()
			for wingType in WINGS do
				t.expect(type(GunRules.STYLES[wingType])).toBe("string")
			end
			for wingType in GunRules.STYLES do
				t.expect(WINGS[wingType] ~= nil).toBe(true)
			end
		end)

		t.it("uses the styles the wings are drawn in", function()
			t.expect(drawnStyles()).toEqual(GunRules.STYLES)
		end)

		t.it("gives the gun of the wing's style", function()
			for wingType, style in GunRules.STYLES do
				t.expect(GunRules.guns[GunRules.gunOf(wingType)].style).toBe(style)
			end
			t.expect(GunRules.gunOf("starter")).toBe("rifle")
			t.expect(GunRules.gunOf("mechanical")).toBe("gatling")
			t.expect(GunRules.gunOf("phoenix")).toBe("scatter")
			t.expect(GunRules.gunOf("diamond")).toBe("lance")
			t.expect(GunRules.gunOf("galaxy")).toBe("launcher")
			t.expect(GunRules.gunOf("pathfinder")).toBe("carbine")
		end)

		t.it("keeps the gun when a wing evolves", function()
			for from, evo in Catalog.evolutions do
				t.expect(GunRules.gunOf(evo.to)).toBe(GunRules.gunOf(from))
			end
			for from, to in { frozen = "absolute_zero", venom = "pandemic", starlight = "supernova" } do -- of planets to come
				t.expect(GunRules.gunOf(to)).toBe(GunRules.gunOf(from))
			end
		end)

		t.it("answers the rifle for an unknown wing", function()
			t.expect(GunRules.gunOf("nope")).toBe("rifle")
			t.expect(GunRules.gunOf(nil)).toBe("rifle")
			t.expect(GunRules.gunOf(NAN)).toBe("rifle")
		end)
	end)

	t.describe("movement", function()
		t.it("has the numbers of the design", function()
			t.expect(GunRules.SWITCH).toBe(0.45)
			t.expect(GunRules.RUN).toBe(26)
			t.expect(GunRules.JUMP).toBe(14)
			t.expect(GunRules.ROLL).toEqual({ distance = 22, seconds = 0.5, safeFrom = 0.05, safeTo = 0.40, charges = 2, recharge = 4, after = 0.1 })
			t.expect(GunRules.GLIDE).toBe(35)
			t.expect(GunRules.FORM).toBe(0.9)
			t.expect(GunRules.UNFORM).toBe(0.7)
		end)
	end)

	t.describe("rolls in store", function()
		local EARLY = 0.1
		local function charges(fullAt, now)
			return (GunRules.rollCharges(fullAt, now))
		end

		t.it("are two, and come back one at a time, 4 s each", function()
			t.expect({ GunRules.rollCharges(0, 100) }).toEqual({ 2, 1 })
			local ok, fullAt, start = GunRules.mayRoll(0, nil, 100, 0)
			t.expect({ ok, start }).toEqual({ true, 100 })
			t.expect(charges(fullAt, 100)).toBe(1)
			ok, fullAt, start = GunRules.mayRoll(fullAt, start, 101, 0)
			t.expect({ ok, start }).toEqual({ true, 101 })
			t.expect(charges(fullAt, 101)).toBe(0)
			t.expect(charges(fullAt, 103.99)).toBe(0)
			t.expect(charges(fullAt, 104)).toBe(1) -- 4 s after the first
			t.expect(charges(fullAt, 107.99)).toBe(1)
			t.expect(charges(fullAt, 108)).toBe(2) -- and 4 s after that one, not after the second roll
			t.expect(charges(fullAt, 1000)).toBe(2)
		end)

		t.it("say how far the next one is", function()
			local _, fullAt = GunRules.mayRoll(0, nil, 100, 0)
			for _, case in { { 100, 0 }, { 101, 0.25 }, { 103, 0.75 }, { 104, 1 } } do
				local _, progress = GunRules.rollCharges(fullAt, case[1])
				t.expect(progress).toBeCloseTo(case[2], 1e-6)
			end
			_, fullAt = GunRules.mayRoll(fullAt, 100, 101, 0)
			local _, progress = GunRules.rollCharges(fullAt, 103)
			t.expect(progress).toBeCloseTo(0.75, 1e-6)
		end)

		t.it("refuse with none left and leave the store as it is", function()
			local fullAt, last = 8, 0.6 -- both used at the start
			local ok, after, start = GunRules.mayRoll(fullAt, last, 3.8, EARLY)
			t.expect({ ok, after, start }).toEqual({ false, 8, 0.6 })
			t.expect((GunRules.mayRoll(fullAt, last, 3.95, EARLY))).toBe(true) -- a jittered one
			t.expect((GunRules.mayRoll(fullAt, last, NAN, EARLY))).toBe(false)
		end)

		t.it("give nobody more by asking early or often", function()
			local fullAt, last, count, now = 0, nil, 0, 0
			while now < 60 do
				local ok
				ok, fullAt, last = GunRules.mayRoll(fullAt, last, now, EARLY)
				count += if ok then 1 else 0
				now += 1 / 60
			end
			t.expect(count).toBe(2 + 15) -- 60 s / 4 s, the last one early by the tolerance
		end)

		t.it("start one roll only after the last one is over", function()
			local _, fullAt, last = GunRules.mayRoll(0, nil, 10, EARLY)
			t.expect((GunRules.mayRoll(fullAt, last, 10.49, EARLY))).toBe(false)
			local ok, _, start = GunRules.mayRoll(fullAt, last, 10.52, EARLY)
			t.expect(ok).toBe(true)
			t.expect(start).toBeCloseTo(10.6, 1e-9)
		end)

		t.it("are corrected to the server's number, with as little change as possible", function()
			-- the same number: nothing changes
			t.expect(GunRules.correctRolls(103, 100, 1)).toBe(103)
			t.expect(GunRules.correctRolls(107, 100, 0)).toBe(107)
			t.expect(GunRules.correctRolls(50, 100, 2)).toBe(50)
			-- a refused roll comes back; one the client did not know of is taken away
			t.expect(charges(GunRules.correctRolls(104, 100, 2), 100)).toBe(2)
			t.expect(charges(GunRules.correctRolls(107, 100, 1), 100)).toBe(1)
			t.expect(charges(GunRules.correctRolls(0, 100, 1), 100)).toBe(1)
			t.expect(charges(GunRules.correctRolls(0, 100, 0), 100)).toBe(0)
			for _, bad in { "2", NAN, 1.5, -1, 3 } do
				t.expect(GunRules.correctRolls(104, 100, bad)).toBe(104)
			end
			t.expect(GunRules.correctRolls(104, 100, nil)).toBe(104)
		end)
	end)

	t.describe("a roll", function()
		t.it("is safe from 0.05 to 0.40 s after its start", function()
			for _, case in { { -1, false }, { 0, false }, { 0.049, false }, { 0.051, true }, { 0.2, true }, { 0.399, true }, { 0.401, false }, { 5, false }, { NAN, false } } do
				t.expect(GunRules.rollSafe(case[1])).toBe(case[2])
			end
		end)

		t.it("goes 22 studs in 0.5 s, fast at first and at running speed in the end", function()
			t.expect(GunRules.rollWay(-1)).toBe(0)
			t.expect(GunRules.rollWay(0)).toBe(0)
			t.expect(GunRules.rollWay(0.5)).toBeCloseTo(22, 1e-9)
			t.expect(GunRules.rollWay(3)).toBeCloseTo(22, 1e-9)
			t.expect(GunRules.rollWay(0.25) > 11).toBe(true)
			local dt, last = 0.01, math.huge
			for i = 0, 49 do
				local speed = (GunRules.rollWay((i + 1) * dt) - GunRules.rollWay(i * dt)) / dt
				t.expect(speed < last).toBe(true)
				last = speed
			end
			t.expect(last).toBeCloseTo(GunRules.RUN, 0.5)
		end)
	end)

	t.describe("inZone", function()
		t.it("lets in at radius + 10 and at most 100 studs up", function()
			t.expect(GunRules.inZone(80, 100, 70, false)).toBe(true)
			t.expect(GunRules.inZone(80.1, 0, 70, false)).toBe(false)
			t.expect(GunRules.inZone(0, 100.1, 70, false)).toBe(false)
			t.expect(GunRules.inZone(0, -5, 70, false)).toBe(true)
		end)

		t.it("lets in from 20 studs below the ground on and out below 40", function()
			t.expect(GunRules.inZone(0, -20, 70, false)).toBe(true)
			t.expect(GunRules.inZone(0, -20.1, 70, false)).toBe(false)
			t.expect(GunRules.inZone(0, -40, 70, true)).toBe(true)
			t.expect(GunRules.inZone(0, -40.1, 70, true)).toBe(false)
		end)

		t.it("lets out only beyond radius + 20, however high", function()
			t.expect(GunRules.inZone(85, 0, 70, true)).toBe(true)
			t.expect(GunRules.inZone(90, 5000, 70, true)).toBe(true)
			t.expect(GunRules.inZone(90.1, 0, 70, true)).toBe(false)
		end)

		t.it("does not flicker between the two edges", function()
			local was, changes = false, 0
			for _, distance in { 95, 85, 79, 81, 79, 89, 81, 91, 89, 81 } do
				local now = GunRules.inZone(distance, 10, 70, was)
				changes += if now ~= was then 1 else 0
				was = now
			end
			t.expect(changes).toBe(2)
			t.expect(was).toBe(false)
		end)

		t.it("is outside for NaN", function()
			for _, was in { true, false } do
				t.expect(GunRules.inZone(NAN, 0, 70, was)).toBe(false)
				t.expect(GunRules.inZone(0, NAN, 70, was)).toBe(false)
				t.expect(GunRules.inZone(0, 0, NAN, was)).toBe(false)
			end
		end)
	end)

	t.describe("directions", function()
		t.it("is the aim as a unit vector", function()
			for id, g in GunRules.guns do
				local list = GunRules.directions(id, 3, 4, 0)
				t.expect(#list).toBe(g.pellets)
				t.expect(list[1].x).toBeCloseTo(0.6)
				t.expect(list[1].y).toBeCloseTo(0.8)
				t.expect(list[1].z).toBeCloseTo(0)
			end
		end)

		t.it("spreads the flames evenly over a cone of 6 degrees to each side, whatever the aim", function()
			for _, aim in { { 0, 0, -1 }, { 1, 0.2, 5 }, { 0, 1, 0 }, { 0, -7, 0 }, { 1e-3, 9, 0 }, { 1e200, 1e200, 0 } } do
				local list = GunRules.directions("scatter", aim[1], aim[2], aim[3])
				t.expect(#list).toBe(5)
				local sum = { x = 0, y = 0, z = 0 }
				for i, d in list do
					t.expect(length(d)).toBeCloseTo(1)
					sum = { x = sum.x + d.x, y = sum.y + d.y, z = sum.z + d.z }
					if i > 1 then
						t.expect(degreesBetween(list[1], d)).toBeCloseTo(6, 1e-6)
					end
					for j = i + 1, #list do
						t.expect(degreesBetween(d, list[j]) > 5.9).toBe(true)
						t.expect(degreesBetween(d, list[j]) < 12.001).toBe(true)
					end
				end
				t.expect(degreesBetween(list[1], sum)).toBeCloseTo(0, 1e-5)
			end
		end)

		t.it("is the same pattern every time", function()
			t.expect(GunRules.directions("scatter", 1, 2, 3)).toEqual(GunRules.directions("scatter", 1, 2, 3))
		end)

		t.it("is empty without an aim or a gun", function()
			t.expect(GunRules.directions("rifle", 0, 0, 0)).toEqual({})
			t.expect(GunRules.directions("scatter", NAN, 0, 1)).toEqual({})
			t.expect(GunRules.directions("scatter", 0, math.huge, 1)).toEqual({})
			t.expect(GunRules.directions("rifle", "1", 0, 1)).toEqual({})
			t.expect(GunRules.directions("nope", 0, 0, 1)).toEqual({})
		end)
	end)

	t.describe("mayFire", function()
		t.it("lets the first shot go at once", function()
			local ok, scheduled = GunRules.mayFire(nil, "lance", 50, 0.05)
			t.expect(ok).toBe(true)
			t.expect(scheduled).toBe(50)
		end)

		t.it("refuses a shot that is too early and keeps the schedule", function()
			local ok, scheduled = GunRules.mayFire(50, "lance", 50.8, 0.05)
			t.expect(ok).toBe(false)
			t.expect(scheduled).toBe(50)
		end)

		t.it("accepts a slightly early shot, but schedules it at its full interval", function()
			local ok, scheduled = GunRules.mayFire(50, "lance", 50.86, 0.05)
			t.expect(ok).toBe(true)
			t.expect(scheduled).toBeCloseTo(50.9)
		end)

		t.it("starts anew after a pause", function()
			local ok, scheduled = GunRules.mayFire(50, "lance", 60, 0.05)
			t.expect(ok).toBe(true)
			t.expect(scheduled).toBe(60)
		end)

		t.it("gives every shot of a jittered line, and no more to one who fires all the time", function()
			for id, g in GunRules.guns do
				local jitter = { 0, 0.02, -0.02, 0.015, -0.01, 0.024, -0.024 }
				local last, shots = nil, 0
				for i = 0, 99 do
					local ok, scheduled = GunRules.mayFire(last, id, 10 + i * g.interval + jitter[i % #jitter + 1], 0.05)
					last = scheduled
					shots += if ok then 1 else 0
				end
				t.expect(shots).toBe(100)

				last, shots = nil, 0
				local seconds, step = 20, 0.005
				for i = 0, seconds / step do
					local ok, scheduled = GunRules.mayFire(last, id, 10 + i * step, 0.05)
					last = scheduled
					shots += if ok then 1 else 0
				end
				t.expect(shots <= (seconds + 0.05) / g.interval + 1 + 1e-6).toBe(true)
			end
		end)

		t.it("refuses NaN and unknown guns without spoiling the schedule", function()
			local ok, scheduled = GunRules.mayFire(50, "rifle", NAN, 0.05)
			t.expect(ok).toBe(false)
			t.expect(scheduled).toBe(50)
			ok, scheduled = GunRules.mayFire(nil, "rifle", NAN, 0.05)
			t.expect(ok).toBe(false)
			t.expect(scheduled == scheduled).toBe(true)
			ok, scheduled = GunRules.mayFire(NAN, "rifle", 60, 0.05)
			t.expect(ok).toBe(true)
			t.expect(scheduled).toBe(60)
			t.expect((GunRules.mayFire(50, "rifle", 50.13, NAN))).toBe(false)
			t.expect((GunRules.mayFire(50, "nope", 60, 0.05))).toBe(false)
		end)
	end)

	t.describe("assist", function()
		local ahead = { x = 0, y = 0, z = -10 }
		local function off(degrees)
			return { x = 200 * math.sin(math.rad(degrees)), y = 0, z = -200 * math.cos(math.rad(degrees)) }
		end

		t.it("helps within the angle, whatever the lengths", function()
			t.expect(GunRules.assist(ahead, off(0), 12)).toBe(true)
			t.expect(GunRules.assist(ahead, off(11.9), 12)).toBe(true)
			t.expect(GunRules.assist(ahead, off(-11.9), 12)).toBe(true)
			t.expect(GunRules.assist(ahead, off(12.1), 12)).toBe(false)
			t.expect(GunRules.assist(ahead, off(180), 12)).toBe(false)
		end)

		t.it("does not help without a direction or with NaN", function()
			t.expect(GunRules.assist({ x = 0, y = 0, z = 0 }, ahead, 12)).toBe(false)
			t.expect(GunRules.assist(ahead, { x = 0, y = 0, z = 0 }, 12)).toBe(false)
			t.expect(GunRules.assist({ x = NAN, y = 0, z = 1 }, ahead, 12)).toBe(false)
			t.expect(GunRules.assist(ahead, ahead, NAN)).toBe(false)
		end)
	end)

	-- a profile that owns these wings; the first is worn
	local function owning(...)
		local p = Profile.new()
		p.wings = {}
		for i, wingType in { ... } do
			table.insert(p.wings, { id = "w" .. i, wingType = wingType, mutation = "normal", stars = 0 })
		end
		p.nextItemId = #p.wings + 1
		p.equippedWing = "w1"
		return p
	end

	local function slotIds(p)
		local ids = {}
		for i, wing in Rules.gunSlots(p) do
			ids[i] = wing.id
		end
		return ids
	end

	t.describe("gunSlots", function()
		t.it("has as many slots as wings, up to three", function()
			t.expect(slotIds(owning("starter"))).toEqual({ "w1" })
			t.expect(slotIds(owning("starter", "fire"))).toEqual({ "w1", "w2" })
			t.expect(slotIds(owning("starter", "fire", "void", "geode"))).toEqual({ "w1", "w3", "w4" })
		end)

		t.it("keeps the wing that is held in its slot and fills the others round it", function()
			local p = owning("starter", "void", "crystal_wings", "galaxy", "phoenix")
			local function ids(held)
				local list = {}
				for i, wing in Rules.gunSlots(p, held) do
					list[i] = wing.id
				end
				return list
			end
			t.expect(ids({ slot = 2, id = "w2" })[2]).toBe("w2")
			t.expect(ids({ slot = 3, id = "w3" })[3]).toBe("w3")
			t.expect(ids({ slot = 1, id = "w1" })).toEqual(slotIds(p))
			-- gone, worn, or nothing at all: as without it
			for _, held in { { slot = 2, id = "gone" }, { slot = 2, id = "w1" }, {} } do
				t.expect(ids(held)).toEqual(slotIds(p))
			end
			p.gunSlots = { ["2"] = "w5" }
			t.expect(ids({ slot = 3, id = "w3" })).toEqual({ "w1", "w5", "w3" })
		end)

		t.it("answers the wings themselves", function()
			local p = owning("starter", "fire")
			t.expect(Rules.gunSlots(p)[2]).toBe(p.wings[2])
		end)

		t.it("fills with the strongest wing of each gun type not there yet", function()
			-- magma (50) and inferno (28) are rifles like the worn starter
			t.expect(slotIds(owning("starter", "magma", "inferno", "mechanical", "fire"))).toEqual({ "w1", "w5", "w4" })
			-- diamond (60) beats void (45), and the second crystal wing is not taken
			t.expect(slotIds(owning("starter", "geode", "diamond", "void"))).toEqual({ "w1", "w3", "w4" })
		end)

		t.it("takes the strongest one left when no other type is there", function()
			t.expect(slotIds(owning("starter", "ember", "magma", "inferno"))).toEqual({ "w1", "w3", "w4" })
			t.expect(slotIds(owning("starter", "ember", "magma", "mechanical"))).toEqual({ "w1", "w4", "w3" })
		end)

		t.it("counts stars and mutation, and takes the earlier one of two equals", function()
			local p = owning("starter", "geode", "ancient_shard", "geode")
			p.wings[4].stars = 1 -- 46, the ancient shard has 42
			t.expect(slotIds(p)).toEqual({ "w1", "w4", "w3" })
			t.expect(slotIds(owning("starter", "fire", "fire", "fire"))).toEqual({ "w1", "w2", "w3" })
		end)

		t.it("keeps the chosen wings in their slots", function()
			local p = owning("starter", "fire", "void", "geode", "ember")
			p.gunSlots = { ["2"] = "w5", ["3"] = "w2" }
			t.expect(slotIds(p)).toEqual({ "w1", "w5", "w2" })
		end)

		t.it("fills slot 2 with another type than the one chosen for slot 3", function()
			local p = owning("starter", "diamond", "void", "geode")
			p.gunSlots = { ["3"] = "w4" }
			t.expect(slotIds(p)).toEqual({ "w1", "w3", "w4" })
		end)

		t.it("leaves no gap with two wings", function()
			local p = owning("starter", "fire")
			p.gunSlots = { ["3"] = "w2" }
			t.expect(slotIds(p)).toEqual({ "w1", "w2" })
		end)

		t.it("does not show the worn wing twice, and brings the choice back when another is worn", function()
			local p = owning("starter", "fire", "void", "geode")
			p.gunSlots = { ["2"] = "w2" }
			Rules.equipWing(p, "w2")
			t.expect(slotIds(p)).toEqual({ "w2", "w3", "w4" })
			Rules.equipWing(p, "w1")
			t.expect(slotIds(p)).toEqual({ "w1", "w2", "w3" })
		end)

		t.it("skips broken choices", function()
			local p = owning("starter", "fire", "void")
			for _, broken in { { ["2"] = "gone", ["3"] = 5 }, { ["2"] = NAN }, { ["2"] = "w3", ["3"] = "w3" }, {} } do
				p.gunSlots = broken
				t.expect(slotIds(p)).toEqual({ "w1", "w3", "w2" })
			end
			p.gunSlots = nil
			t.expect(slotIds(p)).toEqual({ "w1", "w3", "w2" })
		end)

		t.it("has none without a worn wing", function()
			local p = owning("starter", "fire")
			p.equippedWing = "gone"
			t.expect(Rules.gunSlots(p)).toEqual({})
		end)

		t.it("changes nothing in the profile", function()
			local p = owning("starter", "fire", "void")
			p.gunSlots = { ["2"] = "gone", ["3"] = "w1" }
			Rules.gunSlots(p)
			t.expect(p.gunSlots).toEqual({ ["2"] = "gone", ["3"] = "w1" })
			t.expect(#p.wings).toBe(3)
		end)
	end)

	t.describe("slots of wings that go or change", function()
		t.it("lets a traded wing go, and does not take it back into the slot", function()
			local a, b = owning("starter", "fire", "void", "geode"), owning("starter", "ember")
			t.expect(Rules.setGunSlot(a, 2, "w2")).toBe(true)
			t.expect(Rules.swapTrade(a, b, { { kind = "wing", id = "w2" } }, {})).toBe(true)
			t.expect(slotIds(a)).toEqual({ "w1", "w3", "w4" })
			t.expect(slotIds(b)).toEqual({ "w1", "w3", "w2" })
			t.expect(Rules.swapTrade(a, b, {}, { { kind = "wing", id = "w3" } })).toBe(true)
			t.expect(slotIds(a)).toEqual({ "w1", "w3", "w4" })
		end)

		t.it("lets combined wings go and keeps the one that stays", function()
			local p = owning("starter", "fire", "fire", "fire", "void")
			p.gunSlots = { ["2"] = "w2", ["3"] = "w3" }
			t.expect(Rules.combine(p, { "w2", "w3", "w4" }, "w3").id).toBe("w3")
			t.expect(slotIds(p)).toEqual({ "w1", "w5", "w3" })
		end)

		t.it("keeps an evolved wing in its slot, because it keeps its id", function()
			local p = owning("starter", "fire", "void", "geode")
			p.gunSlots = { ["3"] = "w2" }
			p.materials.titan_ember = 3
			p.minerals.lava_mineral = 10
			t.expect(Rules.evolve(p, "w2").id).toBe("w2")
			t.expect(slotIds(p)[3]).toBe("w2")
			t.expect(Rules.gunSlots(p)[3].wingType).toBe("solar")
		end)
	end)

	t.describe("setGunSlot", function()
		t.it("puts an owned wing into slot 2 or 3 and takes it out again", function()
			local p = owning("starter", "fire", "void", "geode", "ember")
			t.expect(Rules.setGunSlot(p, 2, "w5")).toBe(true)
			t.expect(Rules.setGunSlot(p, 3, "w2")).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["2"] = "w5", ["3"] = "w2" })
			t.expect(Rules.setGunSlot(p, 2, nil)).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["3"] = "w2" })
			t.expect(slotIds(p)).toEqual({ "w1", "w3", "w2" })
		end)

		t.it("changes the places of two chosen wings", function()
			local p = owning("starter", "fire", "void", "geode")
			p.gunSlots = { ["2"] = "w2", ["3"] = "w3" }
			t.expect(Rules.setGunSlot(p, 2, "w3")).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["2"] = "w3", ["3"] = "w2" })
		end)

		t.it("changes places with a wing that filled the other slot by itself", function()
			local p = owning("starter", "ember", "void", "geode")
			p.gunSlots = { ["2"] = "w2" }
			t.expect(slotIds(p)).toEqual({ "w1", "w2", "w3" })
			t.expect(Rules.setGunSlot(p, 2, "w3")).toBe(true)
			t.expect(slotIds(p)).toEqual({ "w1", "w3", "w2" })
		end)

		t.it("frees the other slot when there is nothing to put there", function()
			local p = owning("starter", "fire", "void", "geode")
			p.gunSlots = { ["2"] = "gone", ["3"] = "w2" }
			t.expect(Rules.setGunSlot(p, 2, "w2")).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["2"] = "w2" })
		end)

		t.it("keeps the choice of the other slot that waits because its wing is worn", function()
			local p = owning("starter", "fire", "void", "geode")
			p.gunSlots = { ["3"] = "w1" }
			t.expect(slotIds(p)).toEqual({ "w1", "w3", "w4" })
			t.expect(Rules.setGunSlot(p, 2, "w4")).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["2"] = "w4", ["3"] = "w1" })
			t.expect(slotIds(p)).toEqual({ "w1", "w4", "w3" })
			Rules.equipWing(p, "w2")
			t.expect(slotIds(p)).toEqual({ "w2", "w4", "w1" })
		end)

		t.it("leaves a wing that is there already", function()
			local p = owning("starter", "fire", "void")
			p.gunSlots = { ["2"] = "w2", ["3"] = "w3" }
			t.expect(Rules.setGunSlot(p, 3, "w3")).toBe(true)
			t.expect(p.gunSlots).toEqual({ ["2"] = "w2", ["3"] = "w3" })
		end)

		t.it("refuses what is wrong and changes nothing", function()
			local p = owning("starter", "fire", "void")
			p.gunSlots = { ["2"] = "w2" }
			local function refused(slot, wingId, reason)
				local ok, why = Rules.setGunSlot(p, slot, wingId)
				t.expect(ok).toBeNil()
				t.expect(why).toBe(reason)
				t.expect(p.gunSlots).toEqual({ ["2"] = "w2" })
			end
			for _, slot in { 1, 4, 2.5, NAN, "2", {} } do
				refused(slot, "w3", "bad_slot")
			end
			refused(nil, "w3", "bad_slot")
			for _, id in { "gone", 5, NAN, true, {} } do
				refused(3, id, "not_owned")
			end
			refused(3, "w1", "equipped")
		end)
	end)

	t.describe("gunDamage", function()
		t.it("is the blast power of the given wing, with stars, mutation and upgrade", function()
			local p = owning("starter", "void")
			t.expect(Rules.gunDamage(p, p.wings[1])).toBe(Rules.blastDamage(p))
			t.expect(Rules.gunDamage(p, p.wings[2])).toBe(45)
			p.upgrades.blast = 2
			p.wings[2].stars = 2
			p.wings[2].mutation = "corrupted"
			t.expect(Rules.gunDamage(p, p.wings[2])).toBeCloseTo(45 * 1.15 * 1.3 * 1.45)
			t.expect(Rules.blastDamage(p)).toBeCloseTo(14.5)
		end)

		t.it("is 0 without a wing", function()
			t.expect(Rules.gunDamage(owning("starter"), nil)).toBe(0)
		end)
	end)
end

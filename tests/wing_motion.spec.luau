-- WingMotion moves the bones as the approved previews of Blender do, and answers to how a player moves.
local WingModels = require("../src/shared/WingModels")
local WingMotion = require("../src/client/WingMotion")
local numbers = require("./helpers/wing_numbers")

---------------------------------------------------------------- turns, as in motion.py
local function times(a, b)
	return {
		a[1] * b[1] - a[2] * b[2] - a[3] * b[3] - a[4] * b[4], a[1] * b[2] + a[2] * b[1] + a[3] * b[4] - a[4] * b[3],
		a[1] * b[3] - a[2] * b[4] + a[3] * b[1] + a[4] * b[2], a[1] * b[4] + a[2] * b[3] - a[3] * b[2] + a[4] * b[1],
	}
end

local function turn(x, y, z)
	local q = { 1, 0, 0, 0 }
	for axis, a in { x, y, z } do
		local r = { math.cos(math.rad(a) / 2), 0, 0, 0 }
		r[1 + axis] = math.sin(math.rad(a) / 2)
		q = times(q, r)
	end
	return q
end

local function part(q, share)
	local sign = if q[1] < 0 then -1 else 1
	local s = math.sqrt(math.max(0, 1 - q[1] ^ 2))
	if s < 1e-6 then
		return { 1, 0, 0, 0 }
	end
	local half = math.atan2(s, sign * q[1]) * share
	local k = sign * math.sin(half) / s
	return { math.cos(half), q[2] * k, q[3] * k, q[4] * k }
end

local bones = {}
local function boneOf(wing, name)
	bones[wing] = bones[wing] or {}
	if not bones[wing][name] then
		for _, b in WingModels[wing].bones do
			bones[wing][b.name] = b
		end
	end
	return bones[wing][name]
end

local function moment(given)
	local m = WingMotion.moment()
	for k, v in given do
		m[k] = v
	end
	return m
end

return function(t)
	t.describe("WingMotion.pose", function()
		t.it("gives the angles of the previews, in every style", function()
			local wrong, styles = {}, {}
			for _, n in numbers do
				local b, m = boneOf(n.wing, n.bone), moment(n.moment)
				m.gesture, m.one = n.gesture, if n.gesture == "" then 0 else 1
				local kind = WingMotion.kindOf(n.wing, n.style)
				styles[kind] = true
				local settle, fold, beat, x, y, z, mx, my, mz = WingMotion.pose(kind, b, m, n.now, n.side, 1)
				local q, move = { 1, 0, 0, 0 }, { mx, my, mz }
				for _, share in { { "fold", fold }, { "settle", settle }, { if beat > 0 then "up" else "down", math.abs(beat) } } do
					local pose = b.poses[share[1]]
					if pose then
						q = times(q, part(turn(pose[1], pose[2], pose[3]), share[2]))
						for i = 1, 3 do
							move[i] += share[2] * (pose[3 + i] or 0)
						end
					end
				end
				q = times(q, turn(x, y, z))
				local want = turn(n.angles[1], n.angles[2], n.angles[3])
				local same = math.abs(q[1] * want[1] + q[2] * want[2] + q[3] * want[3] + q[4] * want[4])
				local off = 0
				for i = 1, 3 do
					off = math.max(off, math.abs(move[i] - (n.angles[3 + i] or 0)))
				end
				if same < 1 - 1e-6 or off > 1e-3 then
					table.insert(wrong, `{n.wing} {n.style} {n.bone} {n.gesture} {same} {off}`)
				end
			end
			t.expect(table.concat(wrong, "\n", 1, math.min(12, #wrong))).toBe("")
			for kind in WingMotion.HOW do
				t.expect(if styles[kind] then kind else "not tried: " .. kind).toBe(kind)
			end
			t.expect(#numbers > 200).toBe(true)
		end)
	end)

	t.describe("WingMotion live", function()
		local FRAME = 1 / 60
		local STAND = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = false, fold = 0 }
		local function like(changes)
			local input = table.clone(STAND)
			for k, v in changes do
				input[k] = v
			end
			return input
		end
		local function run(live, seconds, input, watch)
			for _ = 1, math.round(seconds / FRAME) do
				WingMotion.advance(live, FRAME, input)
				if watch then
					watch()
				end
			end
		end
		local function now(live, delay)
			local m = WingMotion.moment()
			WingMotion.remember(live, delay or 0, 0, m)
			return m
		end

		t.it("knows standing, walking, running, jumping, falling and flying apart", function()
			local live = WingMotion.new("bird", 4)
			run(live, 1, STAND)
			t.expect(live.idle).toBe(1)
			run(live, 1, like({ speed = 16 }))
			t.expect(live.walk).toBe(1)
			run(live, 1, like({ speed = 28 }))
			t.expect(live.run).toBe(1)
			run(live, 1, like({ speed = 19 })) -- not back and forth at the border
			t.expect(live.run).toBe(1)
			run(live, 0.3, like({ speed = 16, rise = 40, grounded = false }))
			t.expect(live.fly > 0.9).toBe(true)
			run(live, 1.6, like({ speed = 16, rise = -40, grounded = false }))
			t.expect(live.glide).toBe(1)
			run(live, 1, STAND)
			t.expect(live.idle).toBe(1)
			run(live, 1, like({ speed = 5, flying = true, grounded = false }))
			t.expect(live.fly).toBe(1)
		end)
		t.it("goes over within a quarter to four tenths of a second, a machine in 0.2", function()
			for kind, most in { bird = 0.4, robot = 0.25 } do
				local live, took = WingMotion.new(kind, 4), 0
				run(live, 1, like({ speed = 16 }))
				run(live, 0.5, like({ speed = 30 }), function()
					took += if live.run < 0.95 then FRAME else 0
				end)
				t.expect(took > 0.1 and took <= most).toBe(true)
			end
		end)
		t.it("beats in groups and glides between them at speed, but always beats when it hovers", function()
			local live = WingMotion.new("bird", 9)
			local glides, gliding, fast = 0, false, like({ speed = 100, flying = true, grounded = false })
			run(live, 40, fast, function()
				local on = live.glide > 0.9
				glides += if on and not gliding then 1 else 0
				gliding = on
			end)
			t.expect(glides >= 3 and glides <= 8).toBe(true)
			run(live, 1, like({ speed = 3, flying = true, grounded = false }))
			run(live, 20, like({ speed = 3, flying = true, grounded = false }), function()
				t.expect(live.fly).toBe(1)
			end)
		end)
		t.it("dips with the feet, whose steps come from the way walked", function()
			local live = WingMotion.new("bird", 2)
			run(live, 1, like({ speed = 16 }))
			local before = live.steps
			run(live, 2, like({ speed = 16 }))
			t.expect(live.steps - before > 4 and live.steps - before < 8).toBe(true)
			run(live, 1, STAND)
			before = live.steps
			run(live, 1, STAND)
			t.expect(live.steps).toBe(before)
		end)
		t.it("spreads wider than wide when it lands, and not after a step down", function()
			for seconds, wide in { [1] = true, [0.1] = false } do
				local live, most, late = WingMotion.new("bird", 2), 0, 0
				run(live, 1, STAND)
				run(live, seconds, like({ grounded = false, rise = -30 }))
				run(live, 1, STAND, function()
					if live.open > most then
						most, late = live.open, live.landed
					end
				end)
				t.expect(most > 1.05).toBe(wide)
				if wide then
					t.expect(late < 0.2 and live.open == 0).toBe(true)
				end
			end
		end)
		t.it("makes a gesture every 7 to 14 seconds, never the same twice, and none when it is busy", function()
			local live, times_, names = WingMotion.new("bird", 5), {}, {}
			local last = ""
			local function watch()
				if live.gesture ~= last then
					last = live.gesture
					if last ~= "" then
						table.insert(times_, live.clock)
						table.insert(names, last)
					end
				end
			end
			run(live, 120, STAND, watch)
			t.expect(#names >= 8 and #names <= 17).toBe(true)
			for i = 2, #names do
				t.expect(names[i] ~= names[i - 1]).toBe(true)
				t.expect(times_[i] - times_[i - 1] > 6.9 and times_[i] - times_[i - 1] < 14.1).toBe(true)
			end
			for _, not_ in { { busy = true }, { speed = 16 }, { calm = true }, { meditating = true } } do
				live = WingMotion.new("bird", 5)
				run(live, 40, like(not_), function()
					t.expect(live.gesture).toBe("")
				end)
			end
		end)
		t.it("only breathes under ReducedMotion, half as much", function()
			local live = WingMotion.new("bird", 5)
			run(live, 1, like({ calm = true, speed = 16 }))
			t.expect(live.idle == 1 and live.walk == 0 and live.steps == 0 and now(live).amount == 0.5).toBe(true)
			run(live, 1, like({ calm = true, speed = 90, flying = true, grounded = false, turning = 3 }))
			t.expect(live.glide == 1 and live.fly == 0 and live.turn == 0 and live.push == 0).toBe(true)
		end)
		t.it("remembers what the shoulder did a moment ago", function()
			local live, seen = WingMotion.new("bird", 7), {}
			run(live, 3, like({ speed = 5, flying = true, grounded = false }), function()
				seen[math.round(live.clock * 60)] = now(live).h
			end)
			for _, delay in { 0.05, 0.15, 0.3, 0.65 } do
				local want = seen[math.round((live.clock - delay) * 60)]
				t.expect(math.abs(now(live, delay).h - want) < 0.06).toBe(true)
			end
		end)
		t.it("turns every rotor, whatever its number", function()
			local live, m = WingMotion.new("robot", 3), WingMotion.moment()
			run(live, 0.1, STAND)
			WingMotion.remember(live, 0, 0, m)
			local rotors = 0
			for _, wing in { "mechanical", "advanced_mechanical" } do
				for _, b in WingModels[wing].bones do
					if string.find(b.name, "rotor") then
						rotors += 1
						local _, _, _, _, before = WingMotion.pose("robot", b, m, 1, 1, 3)
						local _, _, _, _, after = WingMotion.pose("robot", b, m, 1.1, 1, 3)
						t.expect(math.abs(after - before) > 30).toBe(true)
					end
				end
			end
			t.expect(rotors).toBe(3)
		end)
		t.it("never jumps, whatever the player does", function()
			local parts = {
				{ 1, STAND }, { 0.7, like({ speed = 16 }) }, { 0.2, like({ speed = 16, turning = -5 }) }, { 0.1, STAND }, { 0.6, like({ speed = 30, turning = 4 }) },
				{ 0.4, like({ speed = 30, rise = 40, grounded = false }) }, { 0.5, like({ speed = 30, rise = -40, grounded = false }) }, { 0.3, like({ speed = 10 }) },
				{ 2, like({ speed = 60, flying = true, grounded = false }) }, { 3, like({ speed = 104, flying = true, grounded = false, turning = 2 }) }, { 14, STAND },
			}
			for _, wing in { "phoenix", "mechanical", "hellfire", "crystal_wings", "prismatic", "geode", "advanced_mechanical", "nebula", "galaxy" } do
				local kind = WingMotion.kindOf(wing, WingModels[wing].style)
				local live, m = WingMotion.new(kind, 3), WingMotion.moment()
				local last, worst, where = {}, 0, ""
				for i, part_ in parts do
					run(live, part_[1], part_[2], function()
						for _, b in WingModels[wing].bones do
							if string.sub(b.name, 1, 5) == "rotor" or b.kind == "piston" then
								continue
							end
							WingMotion.remember(live, b.delay, b.delay - b.before, m)
							local settle, fold, height, x, y, z = WingMotion.pose(kind, b, m, live.clock, 1, live.seed)
							-- about how far the bone has turned since the last frame
							local size = 0
							for _, p in { "settle", "fold", "up" } do
								local pose = b.poses[p]
								size = math.max(size, if pose then math.abs(pose[1]) + math.abs(pose[2]) + math.abs(pose[3]) else 0)
							end
							local values, before = { settle * size, fold * size, height * size, x, y, z }, last[b.name]
							last[b.name] = values
							if before then
								for k = 1, 6 do
									if math.abs(values[k] - before[k]) > worst then
										worst, where = math.abs(values[k] - before[k]), `{wing} {b.name} part {i} value {k}`
									end
								end
							end
						end
					end)
				end
				t.expect(if worst < (if kind == "robot" then 45 else 30) then "" else `{where} {worst}`).toBe("")
			end
		end)
	end)
end

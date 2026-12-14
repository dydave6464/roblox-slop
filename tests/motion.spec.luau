return function(_Config, _Session, _Guard, _Store, Motion, _CoreEffects, _Roam, _Clock, _Traits, _Admin, _Events, _Looks, _Hatch, SleepPoses)
	local function near(a, b, what)
		local d = (a.Position - b.Position).Magnitude + (a.LookVector - b.LookVector).Magnitude + (a.UpVector - b.UpVector).Magnitude
		assert(d < 0.01, string.format("%s: expected %s, got %s", what, tostring(b), tostring(a)))
	end
	-- Four frames a second, one second long. The arm turns a quarter round a joint at (0, 5, 0).
	local S = 7071 -- sin and cos of 45 degrees, x 10000
	local function robot()
		return Motion.load({
			kind = "Walk", fps = 4, frames = 4,
			meshes = { a_arm_Primary = { part = "arm", center = { 2, 5, 0 } }, a_pad_Dark = { part = "pad", center = { 0, 0, 0 } } },
			pivots = { arm = { 0, 5, 0 }, pad = { 0, 0, 0 } },
			jumps = { "pad" },
			moves = {
				arm = { 0, 5000, 0, 0, 0, 0, 10000, 0, 5000, 0, 0, 0, S, S, 0, 5000, 0, 0, 0, 0, 10000, 0, 6000, 0, 0, 0, 0, 10000 },
				pad = { 0, 0, 0, 0, 0, 0, 10000, 0, 0, 500, 0, 0, 0, 10000, 0, 0, 1000, 0, 0, 0, 10000, 0, 0, 1500, 0, 0, 0, 10000 },
			},
		}, 2)
	end
	return {
		{ "a standing robot is built as designed, at the right size", function()
			near(Motion.at(robot(), "arm", 0) * robot().rest.a_arm_Primary, CFrame.new(4, 10, 0), "arm")
		end },
		{ "a part turns round its own joint", function()
			near(Motion.at(robot(), "arm", 0.25) * CFrame.new(4, 10, 0), CFrame.new(0, 14, 0) * CFrame.Angles(0, 0, math.pi / 2), "arm")
		end },
		{ "movement is smooth between frames", function()
			near(Motion.at(robot(), "arm", 0.125) * CFrame.new(0, 10, 0), CFrame.new(0, 10, 0) * CFrame.Angles(0, 0, math.pi / 4), "joint")
		end },
		{ "the last frame runs on into the first", function()
			near(Motion.at(robot(), "arm", 0.875), CFrame.new(0, 1, 0), "halfway back")
			near(Motion.at(robot(), "arm", 1), Motion.at(robot(), "arm", 0), "next loop")
			near(Motion.at(robot(), "arm", 7.25), Motion.at(robot(), "arm", 0.25), "later loop")
		end },
		{ "treads jump back instead of sliding back", function()
			near(Motion.at(robot(), "pad", 0.9), CFrame.new(0, 0, 3), "pad")
		end },
		{ "an eye folds shut round its own joint, also on a resting robot", function()
			local data = robot()
			data.parts.arm.shut = CFrame.new(0, 0, 1) * CFrame.Angles(math.pi / 2, 0, 0)
			near(Motion.at(data, "arm", 0, 1, 0), Motion.at(data, "arm", 0), "open")
			near(Motion.at(data, "arm", 0.25, 0, 1) * CFrame.new(0, 10, 0), CFrame.new(0, 10, 1) * CFrame.Angles(math.pi / 2, 0, 0), "shut")
			near(Motion.at(data, "pad", 0, 1, 1), Motion.at(data, "pad", 0), "a part that is no eye")
		end },
		{ "the numbers of a shut eye grow with the robot", function()
			local data = Motion.load({ kind = "Walk", fps = 1, frames = 1, meshes = {}, pivots = { eye = { 0, 0, 0 } }, blinks = { eye = { 0, 0, 500, 0, 0, 0, 10000 } }, moves = { eye = { 0, 0, 0, 0, 0, 0, 10000 } } }, 2)
			near(data.parts.eye.shut, CFrame.new(0, 0, 1), "shut")
		end },
		{ "eyes are open most of the time, and shut for a moment every few seconds", function()
			local open, blinks, last = 0, 0, 0
			for i = 0, 5999 do
				local now = Motion.blink(i / 100)
				assert(now >= 0 and now <= 1, "between open and shut")
				open += if now == 0 then 1 else 0
				blinks += if now > 0 and last == 0 then 1 else 0
				last = now
			end
			assert(open / 6000 > 0.9, "open " .. open / 6000)
			assert(blinks >= 12 and blinks <= 30, "blinks in a minute: " .. blinks)
		end },
		{ "a resting robot stands as designed", function()
			near(Motion.at(robot(), "arm", 0.25, 0), CFrame.identity, "still")
		end },
		{ "going from one movement to another turns round the same joint", function()
			local a, b = robot(), robot()
			near(Motion.mix(a, b, "arm", 0.25, 0.25, 0), Motion.at(a, "arm", 0.25), "only the first")
			near(Motion.mix(a, b, "arm", 0, 0.25, 1), Motion.at(b, "arm", 0.25), "only the second")
			-- Halfway between level and a quarter turn, the joint at (0, 10, 0) stays where it is
			near(Motion.mix(a, b, "arm", 0, 0.25, 0.5) * CFrame.new(0, 10, 0), CFrame.new(0, 10, 0) * CFrame.Angles(0, 0, math.pi / 4), "joint")
		end },
		{ "walkers stand still at rest, fliers keep flying", function()
			assert(Motion.rests("Walk") and Motion.rests("Hop") and Motion.rests("Slither") and Motion.rests("Roll") and Motion.rests("Crawl"))
			assert(not Motion.rests("Fly") and not Motion.rests("Swim") and not Motion.rests("Spin"))
		end },
		{ "asleep, a robot lies in its own pose, and wakes smoothly", function()
			local data = { kind = "Walk", fps = 1, frames = 1, meshes = { m = { part = "head", center = { 0, 2, 0 } } },
				pivots = { head = { 0, 2, 0 } }, moves = { head = { 0, 2000, 0, 0, 0, 0, 10000 } } }
			local robot = Motion.load(data, 2, { bed = { head = { 0, 0.5, 0, 0, 0, 0, 1 } } })
			local function height(asleep)
				return (Motion.at(robot, "head", 0, 1, 0, asleep) * CFrame.new(0, 4, 0)).Y
			end
			assert(math.abs(height(0) - 4) < 0.001, "awake")
			assert(math.abs(height(1) - 1) < 0.001, "asleep")
			assert(math.abs(height(0.5) - 2.5) < 0.001, "between")
			local plain = Motion.load(data, 2)
			assert(math.abs((Motion.at(plain, "head", 0, 1, 0, 1) * CFrame.new(0, 4, 0)).Y - 4) < 0.001, "without a pose it stands still")
		end },
		{ "asleep it breathes in and out, slowly, with a rest in between", function()
			local rest, low, high, steepest, last = 0, 1, 0, 0, Motion.breath(0)
			for i = 1, 4200 do
				local now = Motion.breath(i / 1000)
				low, high = math.min(low, now), math.max(high, now)
				rest += if now == 0 then 1 else 0
				steepest, last = math.max(steepest, math.abs(now - last)), now
			end
			assert(low == 0 and high > 0.999, "all the way out and in")
			assert(rest > 400 and rest < 900, "rests " .. rest .. " ms")
			assert(steepest < 0.002, "never jumps: " .. steepest)
			assert(math.abs(Motion.breath(1) - Motion.breath(1 + 4.2 * 5)) < 0.001, "goes on the same way")
		end },
		{ "breathing in moves a part to its full place and swells only the chest, only asleep", function()
			local data = { kind = "Walk", fps = 1, frames = 1, meshes = { m = { part = "body", center = { 0, 3, 0 } } },
				pivots = { body = { 0, 2, 0 }, head = { 0, 2, 0 } }, moves = { body = { 0, 2000, 0, 0, 0, 0, 10000 }, head = { 0, 2000, 0, 0, 0, 0, 10000 } } }
			local robot = Motion.load(data, 2, { by = 0.1, chest = { body = true },
				bed = { body = { 0, 1, 0, 0, 0, 0, 1 }, head = { 0, 1, 0, 0, 0, 0, 1 } }, full = { body = { 0, 1.5, 0, 0, 0, 0, 1 }, head = { 0, 2, 0, 0, 0, 0, 1 } } })
			local function joint(part, asleep, breath)
				return (Motion.at(robot, part, 0, 1, 0, asleep, breath) * CFrame.new(0, 4, 0)).Y
			end
			assert(math.abs(joint("head", 1, 0) - 2) < 0.001, "out")
			assert(math.abs(joint("head", 1, 0.5) - 3) < 0.001, "halfway")
			assert(math.abs(joint("head", 1, 1) - 4) < 0.001, "in")
			assert(math.abs(joint("head", 0, 1) - 4) < 0.001, "awake")
			assert(math.abs(Motion.swell(robot, "body", 1, 1) - 1.1) < 0.001, "chest")
			assert(Motion.swell(robot, "body", 0, 1) == 1 and Motion.swell(robot, "body", 1, 0) == 1, "awake or out")
			assert(Motion.swell(robot, "head", 1, 1) == 1, "not the head")
			assert(Motion.swell(Motion.load(data, 2), "body", 1, 1) == 1, "a robot without a pose")
			-- The mesh is 2 above the joint. Swollen by a tenth that is 2.2, and the joint is at 3
			local at = Motion.at(robot, "body", 0, 1, 0, 1, 1)
			assert(math.abs(Motion.grow(robot, "body", at * robot.rest.m, at, 1.1).Y - 5.2) < 0.001, "grows round its joint")
		end },
		{ "Z's rise one after the other, grow, and fade in and out", function()
			for i = 0, 2 do
				for step = 0, 420 do
					local x, y, size, clear = Motion.zzz(step / 100, i)
					assert(x - size / 2 >= 0 and x + size / 2 <= 1 and y >= 0 and y + size <= 1.1, "stays on its sign")
					assert(clear >= 0 and clear <= 1, "clear " .. clear)
				end
			end
			local _, low, small, new = Motion.zzz(0, 0)
			local _, high, big, old = Motion.zzz(4.19, 0)
			assert(high > low and big > small, "rises and grows")
			assert(new > 0.99 and old > 0.95, "can't be seen at the start and the end")
			local _, a = Motion.zzz(1, 0)
			local _, b = Motion.zzz(1, 1)
			assert(math.abs(a - b) > 0.2, "not all at the same height")
		end },
		{ "every guard has a whole sleeping pose", function()
			local count = 0
			for id, sleep in SleepPoses do
				count += 1
				for part in sleep.bed do
					assert(sleep.full[part], id .. " " .. part)
				end
				assert(next(sleep.chest) and sleep.by > 0 and sleep.by < 0.15 and #sleep.zzz == 3, id)
			end
			assert(count == 10, "guards: " .. count)
		end },
	}
end

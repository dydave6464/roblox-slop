return function(_Config, _Session, _Chase, _Store, Motion)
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
	}
end

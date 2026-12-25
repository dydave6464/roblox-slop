-- The body of a dodge roll on the blocky R15 body of tests/helpers/rig: once around, never through the
-- floor, never a jump from one frame to the next, and the gun held along the axis of the turn.
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")
local Rig = require("./helpers/rig")
local GunRules = require("../src/shared/GunRules")

local V, CF = roblox.Vector3, roblox.CFrame
local FLOOR = -3 -- under the middle of the root part
local AHEAD, BACK = V.new(0, 0, -1), V.new(0, 0, 1)
local SIZES = {
	LowerTorso = V.new(2, 0.4, 1), UpperTorso = V.new(2, 1.6, 1), Head = V.new(1.2, 1.2, 1.2),
	UpperArm = V.new(1, 1.17, 1), LowerArm = V.new(1, 1.05, 1), Hand = V.new(1, 0.3, 1),
	UpperLeg = V.new(1, 1.22, 1), LowerLeg = V.new(1, 1.19, 1), Foot = V.new(1, 0.3, 1),
}

local shared = { WaitForChild = function()
	return GunRules
end }
local Pose = Client.load("src/client/RollPose.luau", { services = { ReplicatedStorage = { WaitForChild = function()
	return shared
end } } })

local function body(scale)
	local character = Rig.character("Motor6D", nil, scale)
	local skeleton = {}
	for _, link in Pose.CHAIN do
		local joint = character:FindFirstChild(link[1], true)
		local part = joint.Part1
		part.Size = (SIZES[part.Name] or SIZES[string.gsub(string.gsub(part.Name, "^Left", ""), "^Right", "")]) * scale
		skeleton[link[1]] = { c0 = joint.C0, c1 = joint.C1, size = part.Size }
	end
	return character, skeleton
end

-- Puts the body as it is `t` seconds into a roll. Answers a function for a part's frame.
local function pose(character, skeleton, t, options)
	local moment = Pose.at(t, options.still == true)
	local transforms = Pose.solve(skeleton, moment, options.angle or 0, FLOOR * (options.scale or 1))
	for _, link in Pose.CHAIN do
		character:FindFirstChild(link[1], true).Transform = transforms[link[1]]
	end
	Rig.solve(character)
	return function(name)
		return character:FindFirstChild(name).CFrame
	end, moment
end

local function lowest(character)
	local least, name = math.huge, nil
	for _, p in character:GetChildren() do
		if p.ClassName == "MeshPart" then
			for i = 0, 7 do
				local corner = V.new(if i % 2 == 0 then 1 else -1, if i % 4 < 2 then 1 else -1, if i < 4 then 1 else -1) * p.Size / 2
				local y = (p.CFrame * corner).Y
				if y < least then
					least, name = y, p.Name
				end
			end
		end
	end
	return least, name
end

return function(t)
	t.describe("RollPose", function()
		t.it("rests on the floor at every moment and goes through it at none", function()
			for _, scale in { 0.7, 1, 1.4 } do
				for _, still in { false, true } do
					local character, skeleton = body(scale)
					for i = 0, 60 do
						pose(character, skeleton, i / 100, { still = still, scale = scale })
						local above = lowest(character) - FLOOR * scale
						t.expect(above > -1e-3).toBe(true)
						t.expect(above < 0.15).toBe(true)
					end
				end
			end
		end)

		t.it("stands as it is before and after", function()
			local character, skeleton = body(1)
			for _, at in { 0, Pose.SECONDS } do
				local frame, moment = pose(character, skeleton, at, { angle = 2 })
				t.expect(moment.weight).toBeCloseTo(0, 1e-6)
				t.expect(frame("UpperTorso").Position.Y).toBeCloseTo(0.2, 0.05)
				t.expect(frame("UpperTorso").UpVector.Y > 0.999).toBe(true)
				t.expect(frame("UpperTorso").LookVector.Z < -0.999).toBe(true)
			end
		end)

		t.it("turns forward once, head first, over the back and onto the feet", function()
			local character, skeleton = body(1)
			local total, before, touched = 0, nil, {}
			for i = 0, 600 do
				local frame = pose(character, skeleton, i / 1000, {})
				local up = frame("LowerTorso").UpVector
				local angle = math.atan2(-up.Z, up.Y) -- forward is positive
				if before then
					total += (angle - before + math.pi) % (2 * math.pi) - math.pi
				end
				before = angle
				local _, name = lowest(character)
				touched[#touched + 1] = if name == "UpperTorso" or name == "LowerTorso" then "back" elseif string.find(name, "Foot") or string.find(name, "LowerLeg") then "foot" else name
			end
			t.expect(math.deg(total)).toBeCloseTo(360, 0.5)
			t.expect(touched[1]).toBe("foot")
			t.expect(table.find(touched, "back") ~= nil).toBe(true)
			for i = 460, 601 do
				t.expect(touched[i]).toBe("foot")
			end
		end)

		t.it("is small while it turns, and crouched when it lands", function()
			local character, skeleton = body(1)
			local frame = pose(character, skeleton, 0.23, {})
			for _, name in { "Head", "LeftFoot", "RightFoot", "LeftHand", "RightHand" } do
				t.expect((frame(name).Position - V.new(0, FLOOR + 1.4, 0)).Magnitude < 2.3).toBe(true)
			end
			frame = pose(character, skeleton, 0.48, {})
			t.expect(frame("Head").Position.Y > frame("UpperTorso").Position.Y).toBe(true)
			t.expect(frame("Head").Position.Y < 1).toBe(true) -- 1.5 when standing
			t.expect(frame("LeftFoot").UpVector.Y > 0.95 and frame("RightFoot").UpVector.Y > 0.95).toBe(true)
		end)

		t.it("holds the gun along the axis of the roll and never lets it hang", function()
			local character, skeleton = body(1)
			for i = 0, 60 do
				local frame = pose(character, skeleton, i / 100, {})
				local along = -frame("RightHand").UpVector -- where the forearm, and with it the gun, points
				if i >= 11 and i <= 33 then
					t.expect(along.X < -0.99).toBe(true)
				else
					t.expect(along.Y > -0.45).toBe(true)
				end
			end
		end)

		t.it("rolls where one moves, not where one looks", function()
			local character, skeleton = body(1)
			for _, direction in { AHEAD, BACK, V.new(1, 0, 0), V.new(-0.6, 0, 0.8) } do
				local angle = Pose.angleTo(AHEAD, direction)
				local frame = pose(character, skeleton, 0.13, { angle = angle })
				local up = frame("LowerTorso").UpVector
				t.expect(V.new(up.X, 0, up.Z).Unit:Dot(direction) > 0.999).toBe(true) -- falls forward that way
			end
			-- the same for a character that looks elsewhere
			local look = V.new(0.8, 0, -0.6)
			local toward = CF.lookAt(V.zero, look) * CF.Angles(0, Pose.angleTo(look, BACK), 0)
			t.expect(toward.LookVector:Dot(BACK) > 0.999).toBe(true)
		end)

		t.it("does not jump from one side to the other for a roll straight back", function()
			local angle = Pose.angleTo(AHEAD, BACK)
			for i = 1, 200 do
				local shake = 0.05 * (if i % 2 == 0 then 1 else -1)
				local new = Pose.angleTo(V.new(shake, 0, -1).Unit, BACK, angle)
				t.expect(math.abs(new - angle) < 0.2).toBe(true)
				angle = new
			end
		end)

		t.it("moves evenly, without a jump between two frames", function()
			local character, skeleton = body(1)
			for _, still in { false, true } do
				local before = nil
				for i = 0, 600 do
					local frame = pose(character, skeleton, i / 1000, { still = still, angle = 1.5 })
					local now = { frame("Head").Position, frame("LeftFoot").Position, frame("RightHand").Position }
					for j, position in now do
						t.expect(before == nil or (position - before[j]).Magnitude < 0.12).toBe(true)
					end
					before = now
				end
			end
		end)

		t.it("slides crouched and unturned with ReducedMotion", function()
			local character, skeleton = body(1)
			for i = 0, 60 do
				local frame = pose(character, skeleton, i / 100, { still = true, angle = 2 })
				t.expect(frame("LowerTorso").UpVector.Y > 0.999).toBe(true)
				t.expect(frame("LowerTorso").LookVector.Z < -0.999).toBe(true)
			end
		end)

		t.it("does without a joint that is missing", function()
			local character, skeleton = body(1)
			skeleton.Neck, skeleton.LeftWrist = nil, nil
			local moment = Pose.at(0.2, false)
			local out = Pose.solve(skeleton, moment, 0, FLOOR)
			t.expect(out.Root ~= nil).toBe(true)
		end)
	end)
end

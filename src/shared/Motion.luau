-- How the parts of a robot move. The numbers come from robots/build/export_roblox.py.
local Motion = {}

local BLINK = { Every = 3.5, Long = 0.22 } -- seconds
local SLEEP = 4.2 -- seconds for one breath, and for a Z to rise
local RESTS = { Walk = true, Crawl = true, Roll = true, Slither = true, Hop = true }

-- Whether a robot that stops walking stands still. The others carry on slowly.
function Motion.rests(kind)
	return RESTS[kind] == true
end

-- data: the exported numbers. scale: how much bigger the robot is than its design.
-- sleep: how it sleeps (SleepPoses), or nil
function Motion.load(data, scale, sleep)
	local robot = { kind = data.kind, fps = data.fps, frames = data.frames, rest = {}, partOf = {}, parts = {}, scale = scale, chest = sleep and sleep.chest or {}, by = sleep and sleep.by or 0,
		zzz = sleep and sleep.zzz, lids = data.blinks ~= nil and next(data.blinks) ~= nil }
	local jumps = {}
	local function lying(n)
		return n and CFrame.new(n[1] * scale, n[2] * scale, n[3] * scale, n[4], n[5], n[6], n[7])
	end
	for _, name in data.jumps or {} do
		jumps[name] = true
	end
	for name, mesh in data.meshes do
		robot.rest[name] = CFrame.new(Vector3.new(table.unpack(mesh.center)) * scale)
		robot.partOf[name] = mesh.part
	end
	for name, n in data.moves do
		local frames = table.create(data.frames)
		for i = 0, data.frames - 1 do
			local k = i * 7
			local at = Vector3.new(n[k + 1], n[k + 2], n[k + 3]) / 1000 * scale
			frames[i + 1] = CFrame.new(at.X, at.Y, at.Z, n[k + 4] / 10000, n[k + 5] / 10000, n[k + 6] / 10000, n[k + 7] / 10000)
		end
		local shut = data.blinks and data.blinks[name] -- only the light of an eye has this
		if shut then
			shut = CFrame.new(Vector3.new(shut[1], shut[2], shut[3]) / 1000 * scale) * CFrame.new(0, 0, 0, shut[4] / 10000, shut[5] / 10000, shut[6] / 10000, shut[7] / 10000)
		end
		local bed, full = lying(sleep and sleep.bed and sleep.bed[name]), lying(sleep and sleep.full and sleep.full[name])
		robot.parts[name] = { shut = shut, bed = bed, full = full, frames = frames, back = CFrame.new(Vector3.new(table.unpack(data.pivots[name])) * -scale), jumps = jumps[name] }
	end
	return robot
end

-- Where the joint of a part is after t seconds
local function joint(robot, part, t)
	local f = t * robot.fps % robot.frames
	local i = math.floor(f)
	local now = part.frames[i + 1]
	if not part.jumps then
		now = now:Lerp(part.frames[(i + 1) % robot.frames + 1], f - i)
	end
	return now
end

-- Where a part is after t seconds, compared with where it is in the design.
-- weight: 1 is the full movement, 0 is standing still. closed: how far its eyes are shut, 0 to 1.
-- asleep: 1 lies in its sleeping pose, 0 is awake. breath: how full its chest is then, 0 to 1.
function Motion.at(robot, name, t, weight, closed, asleep, breath)
	local part = robot.parts[name]
	local now = joint(robot, part, t)
	if weight and weight < 1 then
		now = part.back:Inverse():Lerp(now, weight)
	end
	if asleep and asleep > 0 then
		local bed = part.bed or part.back:Inverse()
		if part.full and breath and breath > 0 then
			bed = bed:Lerp(part.full, breath)
		end
		now = now:Lerp(bed, asleep)
	end
	if part.shut and closed and closed > 0 then
		now *= CFrame.identity:Lerp(part.shut, closed)
	end
	return now * part.back
end

-- How full the chest of a sleeping robot is after t seconds: in, slower out, and a short rest
function Motion.breath(t)
	local u = t / SLEEP % 1
	local function smooth(x)
		return x * x * (3 - 2 * x)
	end
	return if u < 0.4 then smooth(u / 0.4) elseif u < 0.85 then 1 - smooth((u - 0.4) / 0.45) else 0
end

-- How many times bigger the meshes of a part are while it sleeps
function Motion.swell(robot, name, asleep, breath)
	return if robot.chest[name] then 1 + robot.by * asleep * breath else 1
end

-- The place of a mesh that is `swell` times bigger: it grows round the joint of its part.
-- place: where the mesh is at its own size. at: where its part is (Motion.at).
function Motion.grow(robot, name, place, at, swell)
	local joint = at * robot.parts[name].back:Inverse().Position
	return place + (place.Position - joint) * (swell - 1)
end

-- The Z's above a sleeping robot: i is 0, 1 or 2. Returns how far to the right and how high the middle and the bottom of
-- the letter are, its height, all as a share of the sign they are on, and how transparent it is.
function Motion.zzz(t, i)
	local u = (t / SLEEP + i / 3) % 1
	return 0.35 + 0.3 * u + 0.06 * math.sin(u * 9 + i * 2), 0.8 * u, 0.09 + 0.2 * u, 1 - math.min(1, u / 0.15, (1 - u) / 0.3)
end

-- How far eyes are shut after t seconds: one blink in every few seconds, at a moment that keeps changing
function Motion.blink(t)
	local round = math.floor(t / BLINK.Every)
	local start = (round * 0.618034 % 1) * (BLINK.Every - BLINK.Long)
	local part = (t - round * BLINK.Every - start) / BLINK.Long
	return if part <= 0 or part >= 1 then 0 else math.min(1, 3 * math.min(part, 1 - part))
end

-- Between two movements of the same model: a for weight 0, b for weight 1
function Motion.mix(a, b, name, timeA, timeB, weight)
	local part = a.parts[name]
	if weight <= 0 then
		return joint(a, part, timeA) * part.back
	elseif weight >= 1 then
		return joint(b, b.parts[name], timeB) * part.back
	end
	return joint(a, part, timeA):Lerp(joint(b, b.parts[name], timeB), weight) * part.back
end

return Motion

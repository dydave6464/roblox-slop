-- How the parts of a robot move. The numbers come from robots/build/export_roblox.py.
local Motion = {}

local BLINK = { Every = 3.5, Long = 0.22 } -- seconds
local RESTS = { Walk = true, Crawl = true, Roll = true, Slither = true, Hop = true }

-- Whether a robot that stops walking stands still. The others carry on slowly.
function Motion.rests(kind)
	return RESTS[kind] == true
end

-- data: the exported numbers. scale: how much bigger the robot is than its design.
function Motion.load(data, scale)
	local robot = { kind = data.kind, fps = data.fps, frames = data.frames, rest = {}, partOf = {}, parts = {} }
	local jumps = {}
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
		robot.parts[name] = { shut = shut, frames = frames, back = CFrame.new(Vector3.new(table.unpack(data.pivots[name])) * -scale), jumps = jumps[name] }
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
function Motion.at(robot, name, t, weight, closed)
	local part = robot.parts[name]
	local now = joint(robot, part, t)
	if weight and weight < 1 then
		now = part.back:Inverse():Lerp(now, weight)
	end
	if part.shut and closed and closed > 0 then
		now *= CFrame.identity:Lerp(part.shut, closed)
	end
	return now * part.back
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

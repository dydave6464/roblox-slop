-- How the parts of a robot move. The numbers come from robots/build/export_roblox.py.
local Motion = {}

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
		robot.parts[name] = { frames = frames, back = CFrame.new(Vector3.new(table.unpack(data.pivots[name])) * -scale), jumps = jumps[name] }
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
-- weight: 1 is the full movement, 0 is standing still.
function Motion.at(robot, name, t, weight)
	local part = robot.parts[name]
	local now = joint(robot, part, t)
	if weight and weight < 1 then
		now = part.back:Inverse():Lerp(now, weight)
	end
	return now * part.back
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

-- The jumps a robot makes at the guard it fights
function Motion.fight(t)
	local jump = math.abs(math.sin(t * 5))
	return CFrame.new(0, 3 * jump * (1 - jump) * 4, -6 * jump) * CFrame.Angles(-0.3 * jump, 0, 0)
end

return Motion

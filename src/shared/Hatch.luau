-- The last part of a core's life on a land: what the time looks like, and how it shakes.
-- Only maths and text: it knows nothing about the map.
local Hatch = {}

Hatch.Shake = 10 -- it shakes for the last seconds

-- 272 becomes 4:32, 3910 becomes 1:05:10
function Hatch.clock(seconds)
	seconds = math.max(0, math.ceil(seconds))
	local hours, minutes = seconds // 3600, seconds // 60 % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds % 60)
	end
	return string.format("%d:%02d", minutes, seconds % 60)
end

-- For a sentence: "2 minutes"
function Hatch.words(seconds)
	for _, unit in { { 3600, "hour" }, { 60, "minute" }, { 1, "second" } } do
		if seconds >= unit[1] then
			local n = math.floor(seconds / unit[1] * 10 + 0.5) / 10
			return string.format("%g %s%s", n, unit[2], if n == 1 then "" else "s")
		end
	end
	return "a moment"
end

-- How far a core leans at this moment, with so many seconds left
function Hatch.shake(left, t)
	if left >= Hatch.Shake then
		return CFrame.identity
	end
	local hard = 1 - math.max(left, 0) / Hatch.Shake
	-- Short fits of shaking, which grow into one
	local fit = math.max(0, math.sin(t * 4)) * (1 - hard) + hard
	local lean = 0.3 * hard * fit
	return CFrame.Angles(lean * math.sin(t * 31), 0, lean * math.sin(t * 37 + 1))
end

-- Into the sky: a rare core rises, grows in steps while its odds climb, shrinks to a dot and explodes.

local SIZES = { 3.2, 5.2, 7.8, 11, 14 } -- studs tall, for each step
local INTRO, HOLD, QUIET = 1.1, 1.45, 0.75 -- seconds: going up, each step, silence before the burst

function Hatch.plan(steps)
	local last = INTRO + steps * HOLD
	return { intro = INTRO, hold = HOLD, last = last, boom = last + QUIET }
end

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Past 1 and back again, like a spring
local function spring(u)
	u = math.clamp(u, 0, 1) - 1
	return 1 + 2.4 * u ^ 3 + 1.4 * u ^ 2
end

-- The core, so many seconds after it was opened: which step it is in, how far into it (0 to 1), its height in
-- studs, how far it is up, how it leans, and how wild everything is (0 to 1)
function Hatch.show(t, steps)
	local plan = Hatch.plan(steps)
	local since = t - plan.intro
	local step = math.clamp(math.floor(since / plan.hold) + 1, 1, steps)
	local into = since - (step - 1) * plan.hold
	local part = math.clamp(into / plan.hold, 0, 1)
	local size = SIZES[math.min(step, #SIZES)]
	if step > 1 then
		local before = SIZES[math.min(step - 1, #SIZES)]
		size = before + (size - before) * spring(into / 0.35)
	end
	local wild = if t < plan.intro then 0 else (step - 1 + part) / steps
	local fit = math.max(0, math.sin(t * 5)) * (1 - part) + part
	local lean = if t < plan.intro or t > plan.last then 0 else 0.26 * (0.25 + 0.75 * wild) * fit
	if t > plan.last then
		size *= 1 + (0.04 - 1) * smooth((t - plan.last) / (QUIET * 0.7))
	end
	return {
		step = step,
		part = part,
		into = into,
		size = size,
		up = (10 + 2 * steps) * smooth((t - 0.4) / (plan.last - 0.4)),
		lean = CFrame.Angles(lean * math.sin(t * 31), t * 0.35, lean * math.sin(t * 37 + 1)),
		wild = wild,
		quiet = t > plan.last,
	}
end

-- The odds for each step: from 1 in 2 to the real ones, with round numbers between them
function Hatch.ladder(odds, steps)
	local list = {}
	local last = math.max(2, math.floor(odds + 0.5))
	for step = 1, steps - 1 do
		local exact = 2 * (odds / 2) ^ ((step - 1) / (steps - 1))
		local ten = 10 ^ math.floor(math.log10(exact))
		local best = ten
		for _, round in { 2, 5, 10 } do
			if math.abs(math.log(exact / (ten * round))) < math.abs(math.log(exact / best)) then
				best = ten * round
			end
		end
		list[step] = math.min(best, last)
	end
	list[steps] = last
	return list
end

-- 4167 becomes 4,167
function Hatch.number(n)
	local text = string.format("%d", n)
	local found
	repeat
		text, found = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	until found == 0
	return text
end

return Hatch

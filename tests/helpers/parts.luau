-- How tests/run.luau splits the specs into parts that run at the same time, and adds up what they say.
-- Plain Luau: nothing here starts a process.
local Parts = {}

Parts.MOST = 4
local UNKNOWN = 0.5 -- seconds for a spec without a known duration

-- A part says this for each spec that it has gone through; anything else it prints is for people.
local LINE = "^@spec ([%w_]+) (%d+) (%d+) ([%d%.]+)$"

function Parts.line(spec: string, passed: number, failed: number, seconds: number): string
	return string.format("@spec %s %d %d %.2f", spec, passed, failed, seconds)
end

-- 2 to 4 parts. load: what the computer does already (of the last minute), cores: how much it can do at once.
-- 4 while more than half of it is idle, 3 until it is full, 2 when more is waiting: even then 2 are faster than 1.
function Parts.count(load: number?, cores: number?): number
	if not load or not cores then
		return 2
	end
	return if load < cores / 2 then Parts.MOST elseif load <= cores then 3 else 2
end

-- "trade_ui", "trade_ui.spec" and "tests/trade_ui.spec.luau" are the same spec.
function Parts.name(text: string): string
	local file = string.match(text, "([^/]+)$") or text
	return (string.gsub(string.gsub(file, "%.luau$", ""), "%.spec$", ""))
end

-- The longest first, each into the part that has the least to do. No part is empty.
function Parts.split(specs: { string }, seconds: { [string]: number }, count: number): { { string } }
	local order, parts, sums = table.clone(specs), {}, {}
	table.sort(order, function(a, b)
		local x, y = seconds[a] or UNKNOWN, seconds[b] or UNKNOWN
		return if x ~= y then x > y else a < b
	end)
	for i = 1, math.clamp(count, 1, math.max(#specs, 1)) do
		parts[i], sums[i] = {}, 0
	end
	for _, spec in order do
		local least = 1
		for i, sum in sums do
			least = if sum < sums[least] then i else least
		end
		table.insert(parts[least], spec)
		sums[least] += seconds[spec] or UNKNOWN
	end
	for _, part in parts do
		table.sort(part)
	end
	return parts
end

-- The seconds after which a part hangs: five times what is known, and a minute for a computer that has much to do.
function Parts.limit(part: { string }, seconds: { [string]: number }): number
	local sum = 0
	for _, spec in part do
		sum += seconds[spec] or UNKNOWN
	end
	return math.ceil(60 + 5 * sum)
end

-- of the process of one part; late: it was stopped after so many seconds
export type Result = { ok: boolean, stdout: string, stderr: string, late: number? }
export type Sum = { passed: number, failed: number, ok: boolean, words: { string }, bad: { string } }

-- Adds up. `results` has one entry for each part; a part without one, one that ended badly without a failed test,
-- and a spec that nobody, or more than one, has reported count as failures.
function Parts.sum(parts: { { string } }, results: { [number]: Result }): Sum
	local sum: Sum = { passed = 0, failed = 0, ok = true, words = {}, bad = {} }
	local function wrong(spec: string, text: string)
		sum.failed += 1
		table.insert(sum.words, `FAIL {spec}: {text}`)
		if not table.find(sum.bad, spec) then
			table.insert(sum.bad, spec)
		end
	end
	for i, part in parts do
		local result, seen, failedHere = results[i], {}, 0
		for _, line in string.split(if result then result.stdout else "", "\n") do
			local spec, passed, failed = string.match(line, LINE)
			if not spec then
				if line ~= "" then
					table.insert(sum.words, line)
				end
				continue
			end
			local a, b = tonumber(passed) :: number, tonumber(failed) :: number
			sum.passed += a
			sum.failed += b
			failedHere += b
			seen[spec] = (seen[spec] or 0) + 1
			if b > 0 then
				table.insert(sum.bad, spec)
			end
		end
		local whole = true
		for _, spec in part do
			if seen[spec] ~= 1 then
				whole = false
				local why = if not result
					then "never ran"
					elseif result.late then `was stopped after {result.late} seconds`
					else "stopped before its end"
				wrong(spec, if seen[spec] then "ran more than once" else `did not finish: part {i} of {#parts} {why}`)
			end
			seen[spec] = nil
		end
		for spec in seen do
			wrong(spec, `ran in part {i}, where it does not belong`)
		end
		if result and result.stderr ~= "" then
			table.insert(sum.words, result.stderr)
		end
		if whole and result and not result.ok and failedHere == 0 then
			wrong(`part {i}`, "ended with an error after its last spec")
		end
	end
	table.sort(sum.bad)
	sum.ok = sum.failed == 0
	return sum
end

return Parts

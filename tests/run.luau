local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local Durations = require("./helpers/durations")
local LeftErrors = require("./helpers/left_errors")
local Parts = require("./helpers/parts")

local passed, failed = 0, 0
local currentSpec = ""
local currentDescribe = ""

local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function fmt(v)
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function expect(actual)
	local m = {}
	function m.toBe(expected)
		if actual ~= expected then
			error(`expected {fmt(expected)}, got {fmt(actual)}`, 0)
		end
	end
	function m.toEqual(expected)
		if not deepEqual(actual, expected) then
			error(`expected deep-equal to {fmt(expected)}, got {fmt(actual)}`, 0)
		end
	end
	function m.toBeCloseTo(n, eps)
		eps = eps or 1e-9
		if not (type(actual) == "number" and type(n) == "number" and math.abs(actual - n) <= eps) then
			error(`expected {fmt(actual)} to be within {eps} of {fmt(n)}`, 0)
		end
	end
	function m.toBeTruthy()
		if not actual then
			error(`expected truthy, got {fmt(actual)}`, 0)
		end
	end
	function m.toBeNil()
		if actual ~= nil then
			error(`expected nil, got {fmt(actual)}`, 0)
		end
	end
	function m.toThrow()
		if type(actual) ~= "function" then
			error("toThrow needs a function", 0)
		end
		if pcall(actual) then
			error("expected function to throw", 0)
		end
	end
	return m
end

local t = {}
t.expect = expect
function t.describe(name, fn)
	local prev = currentDescribe
	currentDescribe = name
	fn()
	currentDescribe = prev
end
function t.it(name, fn)
	local ok, err = LeftErrors.run(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL {currentSpec} > {currentDescribe} > {name}: {tostring(err)}`)
	end
end

local all = {}
for _, name in fs.readDir("tests") do
	local base = string.match(name, "^(.+)%.spec%.luau$")
	if base then
		table.insert(all, base)
	end
end
table.sort(all)

-- What was asked for: names of specs (all without any), and one of
--   --parts auto | 1 to 4   runs the specs in so many processes at the same time and adds up
--   --part                  this is one of them: it reports each spec to the one that started it
local names, count, isPart = {}, nil :: (string | number)?, false
do
	local args, i = process.args, 1
	while i <= #args do
		if args[i] == "--part" then
			isPart = true
		elseif args[i] == "--parts" then
			i += 1
			count = if args[i] == "auto" then "auto" else tonumber(args[i])
			if not count then
				print("--parts needs auto or a number")
				process.exit(1)
			end
		else
			local name = Parts.name(args[i])
			if not table.find(all, name) then
				print(`There is no spec "{name}" (tests/{name}.spec.luau)`)
				process.exit(1)
			end
			if not table.find(names, name) then
				table.insert(names, name)
			end
		end
		i += 1
	end
end
local specs = if #names > 0 then names else all

if count then
	local n = count
	if n == "auto" then
		-- the load of the last minute and the cores; where that cannot be told (not a Mac) 2 parts
		local ok, told = pcall(process.exec, "sysctl", { "-n", "vm.loadavg", "hw.ncpu" })
		local load, cores = string.match(if ok and told.ok then told.stdout else "", "([%d%.]+)[^\n]*\n(%d+)")
		n = Parts.count(tonumber(load), tonumber(cores))
	end
	local parts = Parts.split(specs, Durations, math.min(n :: number, Parts.MOST))
	local results, running, me = {}, #parts, coroutine.running()
	-- Runs a part, for so many seconds at most, and returns what it has said, also when it was stopped.
	local function run(part)
		local limit = tonumber(process.env.TEST_LIMIT) or Parts.limit(part, Durations)
		local began = os.clock()
		local child = process.create("bash", { "tests/helpers/part.sh", tostring(limit), table.unpack(part) })
		local said, reading = { stdout = "", stderr = "" }, 2
		for name in table.clone(said) do
			task.spawn(function()
				local chunk = child[name]:read()
				while chunk do
					said[name] ..= chunk
					chunk = child[name]:read()
				end
				reading -= 1
			end)
		end
		local ok = child:status().ok
		local ended = os.clock()
		while reading > 0 and os.clock() - ended < 5 do -- something that a spec started may still hold the pipes
			task.wait(0.02)
		end
		child.stdin:close() -- open until here: when it closes the part is stopped
		return { ok = ok, stdout = said.stdout, stderr = said.stderr, late = if not ok and ended - began >= limit then limit else nil }
	end
	for i, part in parts do
		task.spawn(function()
			local ok, result = pcall(run, part)
			if ok then
				results[i] = result
			else
				print(`Part {i}: {result}`)
			end
			running -= 1
			if running == 0 then
				task.defer(me)
			end
		end)
	end
	if running > 0 then
		coroutine.yield()
	end
	local sum = Parts.sum(parts, results)
	for _, line in sum.words do
		print(line)
	end
	if #sum.bad > 0 then
		print("Failing specs: " .. table.concat(sum.bad, " "))
	end
	print(`{#specs} specs in {#parts} {if #parts == 1 then "part" else "parts at the same time"}`)
	print(`{sum.passed} passed, {sum.failed} failed`)
	process.exit(if sum.ok then 0 else 1)
end

for _, base in specs do
	currentSpec = base
	local passedBefore, failedBefore, began = passed, failed, os.clock()
	local ok, spec = pcall(require, `./{base}.spec`)
	if not ok then
		failed += 1
		print(`FAIL {base}: could not load spec: {tostring(spec)}`)
	elseif type(spec) ~= "function" then
		failed += 1
		print(`FAIL {base}: spec must return a function`)
	else
		local ok2, err = LeftErrors.run(spec, t) -- also what is left outside its tests
		if not ok2 then
			failed += 1
			print(`FAIL {base}: spec errored: {tostring(err)}`)
		end
	end
	if isPart then
		print(Parts.line(base, passed - passedBefore, failed - failedBefore, os.clock() - began))
	end
end

if not isPart then
	print(`{passed} passed, {failed} failed`)
end
process.exit(if failed == 0 then 0 else 1)

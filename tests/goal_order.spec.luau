-- The goal line over whole simulated players who buy what it says (tools/economy.luau goals): it goes from one goal to
-- the next, never back, and does not stand on one of them for too long.
local process = require("@lune/process")

local LONGEST = 150 -- minutes of play on one goal; it was up to 430 while the line only named the planets
local MOMENT = 2 -- minutes: as long may a goal come back in a later round, where one sale pays for several at once

return function(t)
	t.describe("The goals of a whole player in order", function()
		for _, who in { { "normal", "1" }, { "casual", "2" }, { "keen", "3" } } do
			t.it(`{who[1]}: one after the other, none for too long, in the first round and the next`, function()
				local run = process.exec("lune", { "run", "tools/economy.luau", "goals", who[1], who[2] })
				if not run.ok then
					error("tools/economy.luau failed: " .. run.stderr, 0)
				end
				local round, last, seen, stood, count = 1, nil, {}, {}, { 0, 0 }
				for line in string.gmatch(run.stdout, "[^\n]+") do
					local minutes, goal = string.match(line, "for%s+([%d%.]+)  (.+)$")
					stood[goal] = (stood[goal] or 0) + (tonumber(minutes) :: number)
					if stood[goal] > LONGEST then
						error(`round {round}: {stood[goal]} min on "{goal}"`, 0)
					end
					if string.find(goal, "Coins$") and goal ~= last then -- something to save for
						if seen[goal] and (round == 1 or (tonumber(minutes) :: number) > MOMENT) then
							error(`round {round}: back to "{goal}" for {minutes} min`, 0)
						end
						seen[goal], last = true, goal
						count[round] += 1
					elseif string.find(goal, "^You can ascend") and round == 1 then
						round, last, seen, stood = 2, nil, {}, {}
					end
				end
				t.expect(round).toBe(2)
				t.expect(count[1] > 25 and count[2] > 10).toBe(true)
			end)
		end
	end)
end

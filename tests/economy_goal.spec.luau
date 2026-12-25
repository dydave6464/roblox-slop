-- The goal of the economy over all that the game offers: who uses everything is ahead, but nobody has to.
local process = require("@lune/process")
local serde = require("@lune/serde")

-- Hours of play in which a normal player who only mines, flies and fights gets to each step, and how far (a part of it)
-- the simulated ones may be from that. The ascension has less room: at half its price they are only 6 % from the plan.
local PLAN = {
	volcanic = { 1.81, 0.08 }, frozen = { 4.27, 0.08 }, toxic = { 9.04, 0.08 }, celestial = { 15.85, 0.08 }, ascension = { 21.60, 0.045 },
}

return function(t)
	t.describe("A player who uses everything", function()
		-- The seeds are fixed, so the same rules give the same numbers; the width is for rules that change by a little.
		local run = process.exec("lune", { "run", "tools/economy.luau", "goal", "40" })
		local result = if run.ok then serde.decode("json", run.stdout) else error("tools/economy.luau failed: " .. run.stderr, 0)
		local function within(name, value, least, most)
			t.expect(if value >= least and value <= most then "within" else `{name}: {value} is not in {least} to {most}`).toBe("within")
		end
		t.it("is about 12 % sooner at each planet and at the ascension than one who only mines, flies and fights", function()
			t.expect(#result.steps).toBe(5)
			for _, step in result.steps do
				-- Of 40 players: chance alone is about 0.015 either way. Frozen is the tight one, at 0.068: the
				-- day's chests help mostly before it, to Volcanic, and the Fortune Wings mostly after it, from Toxic on.
				within(step.name, step.sooner, 0.05, 0.19)
			end
		end)
		t.it("takes without all that the time that was planned", function()
			for _, step in result.steps do
				local hours, room = PLAN[step.name][1], PLAN[step.name][2]
				within(step.name .. " in hours", step.hours, hours * (1 - room), hours * (1 + room))
			end
		end)
		t.it("gets more from an event than from mining in that time", function()
			for name, minutes in result.paid do -- in minutes of mining for each minute of the event
				within(name, minutes, 1.5, 4.5)
			end
		end)
	end)
end

-- The rules of a crew: invitations, the bonus side by side, the job of the day and what is saved.
local Ascension = require("../src/shared/Ascension")
local Assets = require("../src/shared/Assets")
local Bonus = require("../src/shared/Bonus")
local CrewRules = require("../src/shared/CrewRules")
local Profile = require("../src/shared/Profile")

local DAY = 20_000

return function(t)
	t.describe("CrewRules", function()
		t.it("lets out five invitations a minute", function()
			local times = {}
			for i = 1, 5 do
				t.expect(CrewRules.mayInvite(times, i)).toBe(true)
				table.insert(times, i)
			end
			t.expect(CrewRules.mayInvite(times, 60)).toBe(false)
			t.expect(CrewRules.mayInvite(times, 61)).toBe(true)
			t.expect(#times).toBe(4)
		end)
		t.it("gives 5 % for each crewmate beside, at most 15 %, and does not flicker at the edge", function()
			t.expect(CrewRules.bonus(0)).toBe(0)
			t.expect(CrewRules.bonus(2)).toBeCloseTo(0.1)
			t.expect(CrewRules.bonus(9)).toBeCloseTo(0.15)
			t.expect(CrewRules.beside(150)).toBe(true)
			t.expect(CrewRules.beside(151)).toBe(false)
			t.expect(CrewRules.beside(165, true)).toBe(true)
			t.expect(CrewRules.beside(171, true)).toBe(false)
			t.expect(CrewRules.beside(0 / 0)).toBe(false)
			t.expect(Bonus.live({ live = { friends = 0.3, crew = 0.15, group = 0.1 } })).toBeCloseTo(0.4) -- not for all Coins
		end)
		t.it("has one job a day, the same everywhere, and all three come up", function()
			local seen = {}
			for day = DAY, DAY + 299 do
				local job = CrewRules.job(day)
				t.expect(job).toBe(CrewRules.job(day))
				seen[job.id] = (seen[job.id] or 0) + 1
				t.expect((Assets.art[job.art] or Assets.icons[job.art]) ~= nil).toBe(true)
			end
			for _, job in CrewRules.JOBS do
				t.expect((seen[job.id] or 0) > 60).toBe(true)
			end
		end)
		t.it("wants a tenth of the job from each, at least one", function()
			local least = {}
			for _, job in CrewRules.JOBS do
				least[job.id] = CrewRules.share(job)
			end
			t.expect(least).toEqual({ mine = 20, defeat = 1, chest = 1 })
		end)
		t.it("counts broken minerals, defeats and Drift Chests, nothing else", function()
			local mine, defeat, chest = table.unpack(CrewRules.JOBS)
			t.expect(CrewRules.counts(mine, "mine", { mineralId = "quartz" })).toBe(1)
			t.expect(CrewRules.counts(mine, "mine", { planetId = "crystal" })).toBe(0)
			t.expect(CrewRules.counts(mine, "mine", nil)).toBe(0)
			t.expect(CrewRules.counts(mine, "defeat", {})).toBe(0)
			t.expect(CrewRules.counts(defeat, "defeat", {})).toBe(1)
			t.expect(CrewRules.counts(chest, "chest", { kind = "drift" })).toBe(1)
			t.expect(CrewRules.counts(chest, "chest", { kind = "vault" })).toBe(0)
		end)
	end)

	t.describe("What a crew leaves in the save", function()
		t.it("repairs what is broken, and an old save starts without any", function()
			local none = { paid = 0, off = false }
			for _, bad in { "x", 5, { paid = "1" }, { paid = 0 / 0 }, { paid = -3 }, { paid = math.huge, off = 1 } } do
				t.expect(CrewRules.clean(bad, DAY)).toEqual(none)
			end
			t.expect(CrewRules.clean(nil, DAY)).toEqual(none)
			t.expect(CrewRules.clean({ paid = DAY + 1, off = true, more = 1 }, DAY)).toEqual({ paid = DAY + 1, off = true })
			t.expect(CrewRules.clean({ paid = DAY + 2 }, DAY).paid).toBe(DAY)
			t.expect(Profile.reconcile({ version = 1, coins = 5 }, DAY * 86400).crew).toEqual(none)
			t.expect(Profile.reconcile({ crew = { paid = 1e9, off = true } }, DAY * 86400).crew).toEqual({ paid = DAY, off = true })
			t.expect(Ascension.fields.crew).toBe("kept")
		end)
	end)
end

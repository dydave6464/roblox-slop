-- The Studio switch TestBossHealthScale: who is paid for such a fight stays off the leaderboards. The
-- functions of src/server/Boss.luau, run as they are.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local source = fs.readFile("src/server/Boss.luau")

-- options: studio, scale. Returns the functions, and the profile that is paid.
local function setup(options)
	local profile = {}
	local player = { UserId = 7 }
	local chunk = "local setState = function() end\n"
	for _, name in { "maxHealthFor", "finish", "soldFor", "giveRewards" } do
		chunk ..= assert(string.match(source, `\n(local function {name}%(.-\nend)\n`), name) .. "\n"
	end
	local env = {
		math = math, type = type, pcall = pcall, tostring = tostring,
		os = os,
		warn = function(text)
			error(text)
		end,
		C = { bossCooldown = 60 },
		Rules = {
			bossHealth = function()
				return 1000
			end,
			splitRewards = function()
				return { [7] = { share = 1, eligible = true } }
			end,
			grantBossRewards = function(paid)
				options.debuggedWhenPaid = paid.debugged
				return { coins = 5 }
			end,
		},
		RunService = { IsStudio = function()
			return options.studio
		end },
		workspace = {
			GetAttribute = function(_, name)
				return if name == "TestBossHealthScale" then options.scale else nil
			end,
			GetServerTimeNow = function()
				return 0
			end,
		},
		Players = { GetPlayerByUserId = function()
			return player
		end },
		Data = { get = function()
			return profile
		end, changed = function() end },
		Catalog = { bosses = { golem = { name = "Golem" } } },
		canFight = function()
			return true
		end,
		Progress = { record = function() end, wing = function() end },
		tellConcerned = function() end,
		DeviceShares = { empty = function(p)
			p.progress, p.shares = 0, {}
		end },
		Remotes = { event = function()
			return { FireClient = function() end }
		end },
		Random = { new = function()
			return { NextNumber = function()
				return 0.5
			end }
		end },
	}
	local fns = luau.load(luau.compile(chunk .. "return { maxHealthFor = maxHealthFor, finish = finish, giveRewards = giveRewards }"), { environment = env, debugName = "Boss" })()
	return fns, profile, { bossId = "golem", planetId = "crystal", contributors = 1, damage = {} }
end

return function(t)
	t.describe("The end of a fight", function()
		t.it("empties the device, and nobody has a share in it any more", function()
			local fns, _, p = setup({ studio = false })
			p.progress, p.shares = 10, { somebody = 4 }
			fns.finish(p)
			t.expect({ p.progress, next(p.shares) }).toEqual({ 0, nil })
		end)
	end)

	t.describe("A guardian with test health", function()
		t.it("keeps who is paid for it off the leaderboards, in Studio only", function()
			for _, case in { { true, 0.1, true }, { true, nil, false }, { true, 0, false }, { false, 0.1, false } } do
				local options = { studio = case[1], scale = case[2] }
				local fns, profile, p = setup(options)
				t.expect(fns.maxHealthFor(p)).toBe(if case[3] then 100 else 1000)
				fns.giveRewards(p)
				t.expect(profile.debugged == true).toBe(case[3])
				t.expect(options.debuggedWhenPaid == true).toBe(case[3])
			end
		end)
		t.it("counts for that fight only, and never takes the mark off", function()
			local options = { studio = true, scale = 0.1 }
			local fns, profile, p = setup(options)
			fns.maxHealthFor(p)
			fns.finish(p)
			options.scale = nil
			fns.maxHealthFor(p)
			fns.giveRewards(p)
			t.expect(profile.debugged).toBeNil()
			profile.debugged = true
			fns.giveRewards(p)
			t.expect(profile.debugged).toBe(true)
		end)
	end)
end

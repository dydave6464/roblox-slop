-- What Boss tells Flight about a defeated fighter: its own function from src/server/Boss.luau, run
-- with fakes. Where Flight then puts them is in travel.spec.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Catalog = require("../src/shared/Catalog")

-- Somebody dies in this fight on Crystal, or in that of `within` (nil: in none) while there are `fights` ([id] = fight);
-- answers what Flight was told and the fights.
local function defeat(fight, mayFight, fights, within)
	local source = fs.readFile("src/server/Boss.luau")
	local from = assert(string.find(source, "local function watchCharacter", 1, true))
	local to = assert(string.find(source, "-- Registration and start", from, true))
	local told, died = {}, nil
	local planets = fights or { crystal = fight }
	local environment = {
		planets = planets,
		Fights = { defeatedIn = function()
			return if fights then within else "crystal"
		end },
		canFight = function()
			return mayFight ~= false
		end,
		os = {
			clock = function()
				return 77
			end,
		},
		script = {
			Parent = {
				Flight = {
					respawnAt = function(_player, planetId, arrived)
						table.insert(told, { planetId = planetId, arrived = arrived })
					end,
				},
			},
		},
		require = function(module)
			return module
		end,
	}
	local chunk = string.sub(source, from, to - 1) .. "\nreturn watchCharacter"
	local watchCharacter = luau.load(luau.compile(chunk), { environment = environment, debugName = "Boss" })()
	local humanoid = {
		IsA = function()
			return true
		end,
		Died = {
			Connect = function(_self, f)
				died = f
			end,
		},
	}
	watchCharacter({ UserId = 1 }, {
		WaitForChild = function()
			return humanoid
		end,
	})
	died()
	return told, planets
end

return function(t)
	t.describe("Boss respawn", function()
		t.it("sends a defeated fighter to the planet's pad", function()
			for _, fight in {
				{ state = "active", damage = { [1] = 50 }, hurtPlayers = {} },
				{ state = "active", damage = {}, hurtPlayers = { [1] = true } },
			} do
				local told = defeat(fight)
				t.expect(#told).toBe(1)
				t.expect(told[1].planetId).toBe("crystal")
			end
		end)

		t.it("leaves everybody else to Flight", function()
			t.expect(#defeat({ state = "active", damage = {}, hurtPlayers = {} })).toBe(0)
			t.expect(#defeat({ state = "idle", damage = { [1] = 50 }, hurtPlayers = {} })).toBe(0)
			t.expect(#defeat({ state = "active", damage = { [1] = 50 }, hurtPlayers = {} }, false)).toBe(0)
		end)

		-- two guardians are out, or the Leviathan has hurt them before
		t.it("sends them to the pad of the fight they were in, whichever others they had a part in", function()
			local ids = { "star_arena" }
			for _, id in Catalog.planetOrder do
				if Catalog.bosses[Catalog.planets[id].boss] then
					table.insert(ids, id)
				end
			end
			t.expect(#ids).toBe(6)
			local function fights()
				local list = {}
				for _, id in ids do
					list[id] = { state = "active", damage = { [1] = 50 }, hurtPlayers = { [1] = true } }
				end
				list.star_arena.guest = { defeated = function()
					error("not in its fight")
				end }
				return list
			end
			for i = 2, #ids do
				local told = defeat(nil, true, fights(), ids[i])
				t.expect(#told).toBe(1)
				t.expect(told[1].planetId).toBe(ids[i])
			end
			t.expect(#defeat(nil, true, fights(), nil)).toBe(0) -- mining, say: Flight knows where they were
		end)

		t.it("leaves those in a guest's fight to the guest, also when a planet's guardian had hurt them before", function()
			for _, id in Catalog.planetOrder do
				local asked = 0
				local told = defeat(nil, true, {
					star_arena = { state = "active", damage = {}, hurtPlayers = {}, guest = { defeated = function()
						asked += 1
					end } },
					[id] = { state = "active", damage = { [1] = 50 }, hurtPlayers = {} },
				}, "star_arena")
				t.expect(#told).toBe(0)
				t.expect(asked).toBe(1)
			end
		end)

		t.it("gives the full time to fly back from the arrival on, in the same fight only", function()
			local fight = { state = "active", damage = { [1] = 50 }, hurtPlayers = {}, lastNear = 1 }
			local told = defeat(fight)
			told[1].arrived()
			t.expect(fight.lastNear).toBe(77)
			fight.lastNear, fight.state = 1, "idle"
			told[1].arrived()
			t.expect(fight.lastNear).toBe(1)
		end)
	end)
end

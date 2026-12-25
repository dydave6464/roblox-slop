-- Shop, Lab, Aura, Merchant and Discovery judge distance from Flight.position, not from where
-- the client says the character is.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local GunRules = require("../src/shared/GunRules")

local V = roblox.Vector3

-- Every tagged instance stands at the origin, and so does the character's root. `trusted` is
-- what the Flight stub answers.
local function load(name, extra)
	local w = Fakes.new()
	local s = { w = w, trusted = V.zero }
	local at = {
		GetPivot = function()
			return { Position = V.zero }
		end,
		IsDescendantOf = function()
			return true
		end,
		GetAttribute = function()
			return nil
		end,
	}
	local root = {
		Position = V.zero,
		IsA = function()
			return true
		end,
	}
	s.player = {
		Character = {
			FindFirstChild = function()
				return root
			end,
		},
	}
	local services = {
		CollectionService = {
			GetTagged = function()
				return { at }
			end,
			HasTag = function()
				return true
			end,
		},
		ReplicatedStorage = { Shared = { Rules = extra, Catalog = { planetOrder = { "crystal" } } } },
		Players = {
			GetPlayers = function()
				return {}
			end,
			PlayerAdded = { Connect = function() end },
			PlayerRemoving = { Connect = function() end },
		},
		Remotes = {},
	}
	local handlers = {}
	local remotes = {
		handle = function(name, f)
			handlers[name] = f
		end,
		on = function() end,
		event = function()
			return { FireClient = function() end }
		end,
	}
	function s.handlers(name)
		if not handlers[name] then
			s.module.start()
		end
		return handlers[name]
	end
	s.module = w.load("src/server/" .. name .. ".luau", services, {
		workspace = {},
		typeof = function()
			return "Instance"
		end,
		Random = {
			new = function()
				return {
					NextNumber = function()
						return 0
					end,
				}
			end,
		},
		script = {
			Parent = {
				Trade = { heldAura = function() end },
				Data = {
					get = function()
						return { coins = 0 }
					end,
					changed = function() end,
					onLoaded = function() end,
					onChanged = function() end,
				},
				Remotes = remotes,
				Limiter = w.Limiter,
				Policy = {},
				Flight = {
					position = function()
						return s.trusted
					end,
				},
			},
		},
	})
	s.at = at
	return s
end

local FAR, NOWHERE = V.new(500, 0, 0), V.new(0 / 0, 0, 0)

return function(t)
	local rules = {
		sellAll = function()
			return 0
		end,
		buyUpgrade = function()
			return true
		end,
		buyAura = function()
			return nil, "not_enough"
		end,
		evolve = function()
			return nil, "no_wing"
		end,
		openChest = function()
			return { coins = 1, first = true }
		end,
	}
	local cases = {
		{ "Shop", function(s)
			return s.module.buy(s.player, "upgrade", "x")
		end },
		{ "Merchant", function(s)
			return s.module.sellAll(s.player)
		end },
		{ "Discovery", function(s)
			return s.module.openChest(s.player, s.at)
		end },
	}

	t.describe("Trusted positions", function()
		for _, case in cases do
			local name, act = case[1], case[2]
			t.it(name .. " refuses a player whose trusted position is elsewhere", function()
				local s = load(name, rules)
				local _, reason = act(s)
				t.expect(reason == "too_far").toBe(false)
				for _, position in { FAR, NOWHERE } do
					s.trusted = position
					local result, why = act(s)
					t.expect(result).toBeNil()
					t.expect(why).toBe("too_far")
				end
				s.trusted = nil
				local result, why = act(s)
				t.expect(result).toBeNil()
				t.expect(why).toBe("too_far")
			end)
		end

		-- Lab and Aura keep their checks local, so they are run through their remote handlers.
		for _, case in { { "Lab", "Evolve" }, { "Aura", "BuyAura" } } do
			local name, remote = case[1], case[2]
			t.it(name .. " refuses a player whose trusted position is elsewhere", function()
				local s = load(name, rules)
				local handlers = s.handlers(remote)
				t.expect(select(2, handlers(s.player, "x")) == "too_far").toBe(false)
				s.trusted = FAR
				s.w.advance(1) -- past the limiter
				t.expect(select(2, handlers(s.player, "x"))).toBe("too_far")
				s.trusted = nil
				s.w.advance(1)
				t.expect(select(2, handlers(s.player, "x"))).toBe("too_far")
			end)
		end
	end)

	t.describe("Boss attacks", function()
		local source = require("@lune/fs").readFile("src/server/BossAttacks.luau")
		local luau = require("@lune/luau")

		-- Runs an attack with a boss at the origin on flat ground.
		-- players: { { at = Vector3, target = boolean } }; returns the pending attack, the damage and the zones.
		-- random: instead of the one that leaves everything in its order.
		-- at: where the guardian stands, if not in the middle
		local function attack(kind, players, random, at)
			local damage, shown = {}, nil
			local function living()
				local out = {}
				for i, one in players do
					table.insert(out, { player = i, root = { Position = one.at } })
				end
				return out
			end
			local fight = {
				announce = function(p, _kind, zones, landsAt, warning)
					shown = zones
					p.landsAt, p.warning = landsAt, warning
				end,
				living = living,
				targets = function()
					local out = {}
					for _, e in living() do
						if players[e.player].target ~= false then
							table.insert(out, e)
						end
					end
					return out
				end,
				pad = function()
					return V.new(-100, 0, 0)
				end,
				hurt = function(_p, e, amount)
					damage[e.player] = (damage[e.player] or 0) + amount
				end,
				random = random or {
					NextInteger = function(_self, _low, high) -- leaves the order as it is
						return high
					end,
					NextNumber = function(_self, low)
						return low
					end,
				},
			}
			local env = {
				game = {
					GetService = function()
						return { Shared = { AttackZones = require("../src/shared/AttackZones"), BossRig = require("../src/shared/BossRig"), Catalog = require("../src/shared/Catalog") } }
					end,
				},
				require = function(module)
					return module
				end,
				workspace = {
					GetServerTimeNow = function()
						return -1.5 -- so that everything lands at 0
					end,
				},
				Vector3 = V,
				CFrame = roblox.CFrame,
			}
			local BossAttacks = luau.load(luau.compile(source), {
				debugName = "BossAttacks",
				environment = setmetatable(env, { __index = getfenv() }),
			})()
			local p = { pos = at or V.zero, facing = V.new(1, 0, 0), nextAttack = 0, center = V.zero, planetId = "crystal", pending = {}, radius = 70, groundY = 0 }
			BossAttacks.kinds[kind](p, fight.targets(), fight)
			return p.pending[1], damage, shown, p
		end

		t.it("lets one jump over the lava from 8 studs up", function()
			local wave, damage = attack("lava_wave", { { at = V.new(60, 7.9, 0) }, { at = V.new(60, 8, 0) } })
			wave.update(1.1)
			t.expect(damage[1]).toBe(40)
			t.expect(damage[2]).toBeNil()
		end)

		t.it("never hurts a player the lava ring has already gone past", function()
			local players = { { at = V.new(100, 2, 0), target = false }, { at = V.new(120, 2, 0) } }
			local wave, damage = attack("lava_wave", players)
			wave.update(1.9) -- radius 114: player 1, not yet in the fight, is behind the ring
			players[1].target = true
			wave.update(2.1)
			t.expect(damage[1]).toBeNil()
			t.expect(damage[2]).toBe(40)
		end)

		t.it("keeps shard volleys off the landing pad", function()
			-- all three in lanes of their own
			local volley, damage, lanes = attack("shard_volley", {
				{ at = V.new(-100, 6, 29) }, -- beside the pad, 30 studs measured flat
				{ at = V.new(-100, 6, 31) },
				{ at = V.new(-71, 80, 0) },
			})
			volley.update(0)
			t.expect(damage[1]).toBeNil()
			t.expect(damage[2]).toBe(20)
			t.expect(damage[3]).toBeNil()
			for _, lane in lanes do
				-- as long as from a guardian at its limit (62) to a fighter on the far side (90)
				t.expect((lane.to - lane.from).Magnitude >= 62 + 90).toBe(true)
			end
		end)

		-- Where one may stand and where not, all from a guardian at the origin.
		local function hits(kind, targetAt, list)
			local zones, p
			for _, one in list do
				local players = { { at = targetAt } }
				local blow, damage, shown, guardian = attack(kind, players)
				zones, p = shown, guardian
				players[1].at = one[1]
				t.expect(blow.update(guardian.landsAt)).toBe(true)
				t.expect(`{one[1]}: {damage[1] or 0}`).toBe(`{one[1]}: {one[2]}`)
			end
			return zones, p
		end

		t.it("lets one roll sideways out of the glacier cleave", function()
			local _, p = hits("glacier_cleave", V.new(0, 2, 60), {
				{ V.new(0, 2, 60), 45 },
				{ V.new(9, 80, 20), 45 }, -- height does not save anybody
				{ V.new(GunRules.ROLL.distance, 2, 60), 0 },
				{ V.new(0, 2, -20), 0 },
				{ V.new(0, 2, -8), 0 }, -- behind it, however close
				{ V.new(4, 2, -1), 0 },
			})
			-- it looks where it strikes, and stands still until it has
			t.expect(p.facing).toBe(V.new(0, 0, 1))
			t.expect(p.heldUntil).toBeCloseTo(0.35, 0.001)
		end)

		t.it("leaves room close to the guardian and far out in the winter ring", function()
			local zones, p = hits("winter_ring", V.new(50, 2, 0), {
				{ V.new(29, 2, 0), 0 },
				{ V.new(0, 2, -31), 35 },
				{ V.new(-50, 2, 0), 35 },
				{ V.new(0, 2, 71), 35 },
				{ V.new(73, 2, 0), 0 },
			})
			-- from its middle a run in the time of the warning reaches either side, without a roll
			-- and half a second is left to see it
			t.expect((zones[1].outer - zones[1].inner) / 2 <= GunRules.RUN * (p.warning - 0.5)).toBe(true)
		end)

		t.it("leaves the sides and the back free of the white breath", function()
			local zones, p = hits("white_breath", V.new(60, 2, 0), {
				{ V.new(60, 2, 0), 40 },
				{ V.new(60, 2, 30), 40 },
				{ V.new(60, 2, 38), 0 },
				{ V.new(-5, 2, 0), 0 },
				{ V.new(106, 2, 0), 0 },
				{ V.new(-100, 6, 0), 0 },
			})
			t.expect(p.facing).toBe(V.new(1, 0, 0))
			-- 2 s of warning: half a second to see it, and then a run leads out from anywhere, to the side
			-- or over its far edge
			t.expect(p.warning).toBe(2)
			t.expect(p.landsAt).toBeCloseTo(0.5, 0.001)
			t.expect(p.heldUntil).toBeCloseTo(0.85, 0.001)
			local farthest = 0
			for d = 0, 105 do
				farthest = math.max(farthest, math.min(math.sin(math.rad(zones[1].angle / 2)) * d, 105 - d))
			end
			t.expect(farthest / GunRules.RUN + 0.5 <= p.warning).toBe(true)
		end)

		local function dice(seed)
			local state = seed * 7919 + 17
			local r = {}
			function r.NextNumber(_self, low, high)
				state = (state * 1103515245 + 12345) % 2147483648
				return (low or 0) + state / 2147483648 * ((high or 1) - (low or 0))
			end
			function r.NextInteger(self, low, high)
				return math.floor(self:NextNumber(low, high + 1))
			end
			return r
		end
		-- A crowd anywhere in the arena.
		local function crowd(seed, count)
			local r, list = dice(seed + 1000), {}
			for i = 1, count do
				local a, d = r:NextNumber(0, 2 * math.pi), math.sqrt(r:NextNumber()) * 70
				list[i] = { at = V.new(math.cos(a) * d, 3, math.sin(a) * d) }
			end
			return list
		end
		local function apart(a, b)
			return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
		end

		t.it("bites five places one after another, each player once", function()
			-- the nearest stands at +X, so the hydra looks there and its right is +Z
			local players = { { at = V.new(37.5, 2, 0) }, { at = V.new(47, 2, -1) }, { at = V.new(29, 2, 31) }, { at = V.new(30, 2, 23) }, { at = V.new(-45, 2, 0) } }
			local row, damage, zones, p = attack("hydra_bites", players)
			t.expect(p.facing).toBe(V.new(1, 0, 0))
			t.expect(#zones).toBe(5)
			for i, zone in zones do
				t.expect(zone.radius).toBe(10)
				t.expect(zone.after).toBeCloseTo(0.3 * (i - 1), 1e-6)
			end
			t.expect(apart(zones[1].center, V.new(29, 0, 31)) < 0.01).toBe(true)
			t.expect(p.heldUntil >= 1.2 + 0.3).toBe(true) -- until the last one
			t.expect(row.update(0)).toBe(false)
			t.expect(damage).toEqual({ [3] = 45, [4] = 45 })
			players[2].at = V.new(29, 2, 31) -- into the one just bitten
			row.update(0.3)
			t.expect(damage[4]).toBe(45) -- not twice, though it stands in both
			row.update(0.6)
			t.expect(damage[1]).toBe(45)
			t.expect(damage[2]).toBeNil()
			t.expect(row.update(1.2)).toBe(true)
			t.expect(damage[5]).toBeNil() -- behind it
		end)

		t.it("bites nobody out of reach", function()
			local row = attack("hydra_bites", { { at = V.new(75, 2, 0) } })
			t.expect(row).toBeNil()
		end)

		t.it("leaves pools that grow, hurt who stays, and dry up", function()
			local players = { { at = V.new(20, 2, 0) }, { at = V.new(31, 2, 0) }, { at = V.new(20, 2, 60), target = false } }
			local acid, damage, zones, p = attack("acid_pools", players)
			t.expect(apart(zones[1].center, players[1].at)).toBeCloseTo(0, 1e-6)
			t.expect(zones[1].outer / GunRules.RUN + 0.5 <= p.warning).toBe(true) -- out of all it will cover
			acid.update(0)
			t.expect(damage).toEqual({ [1] = 30 })
			acid.update(0.3)
			t.expect(damage[1]).toBe(30) -- not in every frame
			acid.update(0.6)
			t.expect(damage[1]).toBe(38)
			acid.update(2) -- it has reached the second
			t.expect(damage).toEqual({ [1] = 46, [2] = 8 })
			players[1].at = V.new(-40, 2, 0)
			acid.update(4)
			t.expect(damage[1]).toBe(46)
			t.expect(acid.update(6.1)).toBe(true)
			t.expect(damage[2]).toBe(16)
		end)

		t.it("sweeps its venom over each player once, except close by, behind it or where it has passed", function()
			-- it looks at the first, along +X; its right is +Z
			local function at(degrees, d)
				local a = math.rad(degrees)
				return V.new(math.cos(a) * d, 2, math.sin(a) * d)
			end
			local players = { { at = at(0, 60) }, { at = at(60, 60) }, { at = at(60, 20) }, { at = at(170, 60) }, { at = at(-60, 60) }, { at = at(0, 104) } }
			local spray, damage, zones, p = attack("venom_sweep", players)
			t.expect(#zones).toBe(1)
			t.expect(p.facing).toBe(V.new(1, 0, 0))
			spray.update(p.landsAt + 0.02)
			t.expect(damage).toEqual({})
			spray.update(p.landsAt + 0.15)
			t.expect(damage).toEqual({ [2] = 40 })
			players[3].at = at(60, 60) -- out from under it, behind the spray
			spray.update(p.landsAt + 0.61)
			t.expect(damage).toEqual({ [1] = 40, [2] = 40 })
			t.expect(spray.update(p.landsAt + 1.21)).toBe(true)
			t.expect(damage).toEqual({ [1] = 40, [2] = 40, [5] = 40 })
		end)

		-- The rule for the hydra: half a second to see it, and then a run gets one out, without a roll.
		t.it("lets one run out of the venom from anywhere", function()
			local _, _, zones, p = attack("venom_sweep", { { at = V.new(60, 2, 0) } })
			local fan = zones[1]
			local reach = apart(fan.from, fan.to)
			for degrees = 0, fan.angle, 2 do
				for d = fan.inner, reach do
					-- toward it or away the spray comes when it comes; to the side where it starts, before it starts
					local time = p.warning + degrees / fan.angle * fan.seconds
					local straight = math.min(d - fan.inner, reach - d) / GunRules.RUN + 0.5 <= time
					local aside = degrees < 90 and d * math.sin(math.rad(degrees)) / GunRules.RUN + 0.5 <= p.warning
					t.expect(if straight or aside then "out" else `caught at {degrees}, {d}`).toBe("out")
				end
			end
		end)

		t.it("keeps its pools apart, so that there is ground between them, for one player as for twelve", function()
			for seed = 1, 60 do
				local count = 1 + seed % 12
				local _, _, zones = attack("acid_pools", crowd(seed, count), dice(seed))
				t.expect(#zones >= math.min(count, 1) and #zones <= 5).toBe(true)
				local area = 0
				for i, a in zones do
					area += a.outer ^ 2 / 70 ^ 2
					for k = i + 1, #zones do
						t.expect(apart(a.center, zones[k].center) >= a.outer + zones[k].outer + 6).toBe(true)
					end
				end
				t.expect(area <= 0.25).toBe(true)
			end
		end)

		t.it("gives a single player more than one pool to walk round", function()
			local most = 0
			for seed = 1, 20 do
				local _, _, zones = attack("acid_pools", crowd(seed, 1), dice(seed))
				most += #zones
			end
			t.expect(most >= 50).toBe(true)
		end)

		t.it("lets one run out of the bites while the pools still stand", function()
			local AttackZones = require("../src/shared/AttackZones")
			for seed = 1, 25 do
				local players = crowd(seed, 1 + seed % 12)
				local _, _, pools = attack("acid_pools", players, dice(seed))
				local _, _, bites, p = attack("hydra_bites", players, dice(seed))
				local function free(at)
					for _, pool in pools do
						if AttackZones.inside(pool, at, 3) then
							return false
						end
					end
					return true
				end
				local function safe(at)
					for _, bite in bites or {} do
						if AttackZones.inside(bite, at) then
							return false
						end
					end
					return true
				end
				local function escapes(from)
					for step = 1, math.floor((p.warning - 0.5) * GunRules.RUN) do
						for turn = 1, 24 do
							local a = turn / 24 * 2 * math.pi
							local ahead = V.new(math.cos(a), 0, math.sin(a))
							if safe(from + ahead * step) then
								local open = true
								for k = 1, step do
									open = open and free(from + ahead * k)
								end
								if open then
									return true
								end
							end
						end
					end
					return false
				end
				for x = -68, 68, 4 do
					for z = -68, 68, 4 do
						local from = V.new(x, 0, z)
						if x * x + z * z <= 70 ^ 2 and not safe(from) and free(from) then
							t.expect(if escapes(from) then "out" else `caught at {x}, {z}, seed {seed}`).toBe("out")
						end
					end
				end
			end
		end)

		---------------------------------------------------------------- the Star Warden
		local WARDEN = { "star_clock", "eclipse", "halo_saw" }
		local GAP = tonumber(string.match(require("@lune/fs").readFile("src/server/Boss.luau"), "\nlocal ATTACK_GAP = (%d+)"))
		-- at `degrees` from its front (+X) to its right (+Z)
		local function round(degrees, d)
			local a = math.rad(degrees)
			return V.new(math.cos(a) * d, 3, math.sin(a) * d)
		end
		local AttackZones = require("../src/shared/AttackZones") -- not in hurtBy: a require takes longer than all else there
		local function hurtBy(zones, at)
			for _, zone in zones do
				if AttackZones.inside(zone, at) then
					return true
				end
			end
			return false
		end

		t.it("stabs the ground twice, each player once, and leaves room between the lanes", function()
			local players = { { at = round(0, 60) }, { at = round(30, 60) }, { at = round(15, 60) }, { at = round(30, 150) }, { at = round(-90, 40) } }
			local clock, damage, zones, p = attack("star_clock", players)
			t.expect(#zones).toBe(12)
			t.expect(clock.update(p.landsAt)).toBe(false)
			t.expect(damage).toEqual({ [2] = 35, [4] = 35, [5] = 35 })
			players[2].at = round(0, 60) -- into the second stroke
			t.expect(clock.update(p.landsAt + 1)).toBe(false)
			t.expect(clock.update(p.landsAt + 1.1)).toBe(true)
			t.expect(damage).toEqual({ [1] = 35, [2] = 35, [4] = 35, [5] = 35 })
			-- somebody on a post at the far side of the arena, whichever way it looks
			local far = { { at = V.new(-88, 21, 5) } }
			clock, damage, zones, p = attack("star_clock", far, nil, V.new(62, 0, 0))
			clock.update(p.landsAt + 1.1)
			t.expect(damage).toEqual({ [1] = 35 })
			t.expect(p.facing.X < -0.9).toBe(true)
		end)

		t.it("hits everybody round it with its light but those behind a sword or far away", function()
			local players = { { at = round(0, 60) }, { at = round(30, 60) }, { at = round(30, 28) }, { at = round(110, 34) }, { at = round(0, 111) }, { at = round(-137, 90) } }
			local light, damage, zones, p = attack("eclipse", players)
			t.expect(p.warning).toBe(2.5)
			t.expect(light.update(p.landsAt)).toBe(true)
			t.expect(damage).toEqual({ [1] = 45, [3] = 45, [4] = 45 })
			-- blue is true: nobody is hurt anywhere in a shelter
			local shelters = 0
			for _, zone in zones do
				if zone.safe then
					shelters += 1
					local bare = table.clone(zone)
					bare.safe = nil
					for x = -84, 84, 3 do
						for z = -84, 84, 3 do
							if hurtBy({ bare }, V.new(x, 3, z)) then
								t.expect(hurtBy(zones, V.new(x, 3, z))).toBe(false)
							end
						end
					end
				end
			end
			t.expect(shelters).toBe(6)
		end)

		t.it("has room for twelve players in several shadows, wherever it stands in the arena", function()
			for turn = 0, 11 do
				for _, off in { 0, 30, 62 } do
					local at = round(turn * 30, off)
					local _, _, zones = attack("eclipse", { { at = V.new(0, 3, 0) } }, nil, V.new(at.X, 0, at.Z))
					local roomy = 0
					for _, zone in zones do
						if zone.safe then
							local bare, places = table.clone(zone), 0
							bare.safe = nil
							for x = -68, 68, 4 do -- a character is 4 wide
								for z = -68, 68, 4 do
									if x * x + z * z <= 68 ^ 2 and hurtBy({ bare }, V.new(x, 3, z)) then
										places += 1
									end
								end
							end
							roomy += if places >= 12 then 1 else 0
						end
					end
					t.expect(if roomy >= 2 then "enough" else `{roomy} at {turn * 30} degrees, {off}`).toBe("enough")
				end
			end
		end)

		t.it("rolls its halo out, across and home, and hurts each player once", function()
			local players = { { at = round(0, 60) }, { at = round(-40, 60) }, { at = round(-20, 60) }, { at = round(0, 20) }, { at = round(90, 40) } }
			local first = { NextInteger = function() return 1 end, NextNumber = function(_self, low) return low end }
			local saw, damage, zones, p = attack("halo_saw", { players[1] }, first)
			t.expect(p.facing).toBe(V.new(1, 0, 0))
			local last = 0
			for _, zone in zones do
				t.expect((zone.to - zone.from).Magnitude < 20).toBe(true)
				t.expect(zone.after > last).toBe(true)
				last = zone.after
			end
			saw.update(p.landsAt + 0.2)
			t.expect(damage[1]).toBeNil()
			saw.update(p.landsAt + 0.45)
			t.expect(damage[1]).toBe(40)
			players[1].at = players[2].at -- into its way home
			t.expect(saw.update(p.landsAt + last)).toBe(true)
			t.expect(damage[1]).toBe(40)
			for i, hit in { true, true, false, false, false } do
				t.expect(hurtBy(zones, players[i].at)).toBe(hit)
			end
		end)

		t.it("has the halo over each piece of its way when it hurts there, and the swords by the edge of the shadows", function()
			local BossRig = require("../src/shared/BossRig")
			local data, home = BossRig.models.star_warden, {}
			for _, joint in data.joints do
				home[joint.name] = joint.pos
			end
			-- from its middle: to its front, to its right
			local function place(name, pose)
				local at, own = home[name], pose[name]
				return -(at[3] + (own.pz or 0) * data.height), at[1] + (own.px or 0) * data.height
			end
			local _, _, zones, p = attack("halo_saw", { { at = V.new(60, 3, 0) } })
			for _, zone in zones do
				local pose, weight = BossRig.attack("halo_saw", zone.after, p.warning)
				local x, z = place("Halo", pose)
				local middle = (zone.from + zone.to) / 2
				t.expect(weight).toBeCloseTo(1, 1e-6)
				t.expect(math.sqrt((x - middle.X) ^ 2 + (z - middle.Z) ^ 2) <= 1).toBe(true)
			end
			_, _, zones, p = attack("eclipse", { { at = V.new(60, 3, 0) } })
			local pose = BossRig.attack("eclipse", 0, p.warning)
			local shelter = 0
			for i = 1, 6 do
				local x, z = place("Sword" .. i, pose)
				t.expect(math.sqrt(x * x + z * z)).toBeCloseTo(32, 0.01)
				-- a step further out from its blade is a shadow, a step nearer is not
				t.expect(hurtBy(zones, V.new(x * 1.05, 3, z * 1.05))).toBe(false)
				t.expect(hurtBy(zones, V.new(x * 0.95, 3, z * 0.95))).toBe(true)
				shelter += 1
			end
			t.expect(shelter).toBe(6)
			_, _, zones, p = attack("star_clock", { { at = V.new(60, 3, 0) } })
			for beat = 0, 1 do
				pose = BossRig.attack("star_clock", beat * BossRig.CLOCK_GAP, p.warning)
				for i = 1, 6 do
					local x, z = place("Sword" .. i, pose)
					local own = {}
					for _, zone in zones do
						if zone.after == beat * BossRig.CLOCK_GAP then
							table.insert(own, zone)
						end
					end
					t.expect(hurtBy(own, V.new(x, 3, z))).toBe(true)
				end
			end
		end)

		-- The rule: half a second to see it, and then a run gets one out, without a roll, from every place of
		-- the arena and beyond its edge, wherever the guardian stands. There one is safe until it is all over,
		-- or, between the two strokes of the clock, half a second and another run away from such a place.
		t.it("lets one run out of all three from anywhere", function()
			for _, kind in WARDEN do
				for _, stands in { V.new(0, 0, 0), V.new(62, 0, 0), V.new(-31, 0, 53) } do
					for _, target in { V.new(0, 3, 10), V.new(-60, 3, -20) } do
						local _, _, zones, p = attack(kind, { { at = target } }, nil, stands)
						local strokes = { zones }
						if kind == "star_clock" then
							strokes = { table.move(zones, 1, 6, 1, {}), table.move(zones, 7, 12, 1, {}) }
							t.expect(strokes[1][6].after == 0 and strokes[2][1].after == 1.1).toBe(true)
						end
						local function escapes(from, stroke)
							local far = ((if stroke == 1 then p.warning else 1.1) - 0.5) * GunRules.RUN
							local limit = math.max(70, from.Magnitude) -- not by leaving the arena
							for step = 0, math.floor(far) do
								for turn = 1, 24 do
									local a = turn / 24 * 2 * math.pi
									local to = from + V.new(math.cos(a), 0, math.sin(a)) * step
									if to.Magnitude <= limit + 0.01 and not hurtBy(strokes[stroke], to) and (not strokes[stroke + 1] or escapes(to, stroke + 1)) then
										return true
									end
								end
							end
							return false
						end
						for x = -90, 90, 6 do
							for z = -90, 90, 6 do
								local from = V.new(x, 0, z)
								if from.Magnitude <= 90 and hurtBy(zones, from) and not escapes(from, 1) then
									t.expect(`{kind}: caught at {x}, {z}, guardian at {stands}`).toBe("out")
								end
							end
						end
					end
				end
			end
		end)

		t.it("marks the same ground for one player as for eight, and only one of its attacks at a time", function()
			t.expect(require("../src/shared/Catalog").bosses.star_warden.attacks).toEqual(WARDEN)
			local BossRig = require("../src/shared/BossRig")
			for _, kind in WARDEN do
				local _, _, one = attack(kind, crowd(3, 1))
				local _, _, eight, p = attack(kind, crowd(3, 8))
				t.expect(#eight).toBe(#one)
				local last = 0
				for _, zone in eight do
					last = math.max(last, zone.after or 0)
				end
				-- it stands still until the last blow, and everything is over and at home before the next warning
				t.expect(p.heldUntil >= p.landsAt + last + 0.3).toBe(true)
				t.expect(p.warning + last < GAP).toBe(p.nextAttack == 0 or kind == "eclipse")
				t.expect(p.warning + last <= GAP + p.nextAttack).toBe(true)
				t.expect((BossRig.attack(kind, GAP + p.nextAttack - p.warning + 0.01, p.warning))).toBeNil()
			end
		end)

		---------------------------------------------------------------- jumping
		-- How high the feet are above the ground from which each attack is cleared; false: from nowhere.
		local CLEAR = {
			ground_slam = 9, shard_volley = false,
			lava_wave = 5, meteor_rain = false,
			glacier_cleave = false, winter_ring = false, white_breath = false,
			acid_pools = 2, hydra_bites = false, venom_sweep = 5,
			-- blades up to their hilts, light from high above, a wheel of 30 studs
			star_clock = false, eclipse = false, halo_saw = false,
		}
		local STANDS = 3 -- the middle of a character above its feet
		-- Somebody it hits, the moment at which it does, and the attack with them `feet` above the ground then.
		local WHERE = { winter_ring = V.new(50, 0, 0) }
		local function hitAt(kind, feet)
			local at = WHERE[kind] or V.new(37.5, 0, 0)
			local players = { { at = at + V.new(0, STANDS + feet, 0) } }
			local blow, damage, zones, p = attack(kind, players)
			for step = 0, 200 do
				if blow.update(p.landsAt + step / 60) or damage[1] then
					break
				end
			end
			return damage[1] ~= nil, zones
		end

		t.it("clears by a jump what is drawn low, and nothing that is drawn tall", function()
			for _, boss in require("../src/shared/Catalog").bosses do
				for _, kind in boss.attacks do
					local clear = CLEAR[kind]
					t.expect(`{kind} {clear ~= nil}`).toBe(`{kind} true`)
					local hit, zones = hitAt(kind, 0)
					t.expect(hit).toBe(true)
					for _, zone in zones do
						-- the picture is as high as the blow
						t.expect(`{kind} {zone.height}`).toBe(`{kind} {clear or AttackZones.TALL}`)
					end
					t.expect(`{kind} {hitAt(kind, (clear or 34) - 0.1)}`).toBe(`{kind} true`)
					t.expect(`{kind} {hitAt(kind, clear or 60)}`).toBe(`{kind} {clear == false}`)
				end
			end
			-- from a post of the arena (18 studs) and a jump on top of it one is still inside the picture
			t.expect(AttackZones.TALL > 19 + GunRules.JUMP).toBe(true)
		end)

		-- Feet above the ground, `since` seconds after a jump in a fight.
		local GRAVITY = 196.2
		local function jumped(since)
			local speed = math.sqrt(2 * GRAVITY * GunRules.JUMP)
			return if since <= 0 then 0 else math.max(0, speed * since - GRAVITY / 2 * since * since)
		end

		t.it("leaves time to jump over the wave, the spray and the slam, and hurts who comes down too early", function()
			for _, kind in { "lava_wave", "venom_sweep", "ground_slam" } do
				local function hurt(jumpAt)
					local at = V.new(37.5, STANDS, 0)
					local players = { { at = at } }
					local blow, damage, _, p = attack(kind, players)
					for step = 0, 200 do
						local since = step / 60
						players[1].at = at + V.new(0, jumped(since - jumpAt), 0)
						if blow.update(p.landsAt + since) then
							break
						end
					end
					return damage[1] ~= nil
				end
				local good, first, last = 0, nil, nil
				for step = -60, 90 do
					if not hurt(step / 60) then
						good += 1
						first, last = first or step, step
					end
				end
				t.expect(good / 60 >= 0.4).toBe(true) -- seconds in which the jump may begin
				t.expect(last - first + 1).toBe(good) -- one stretch
				t.expect(hurt((first - 3) / 60)).toBe(true) -- down again before it came
				t.expect(hurt((last + 3) / 60)).toBe(true) -- not up yet
			end
		end)

		t.it("does not reach from a pool to somebody over it, but hurts them when they come down", function()
			local players = { { at = V.new(20, STANDS + 14, 0) } }
			local acid, damage, _, p = attack("acid_pools", players)
			acid.update(p.landsAt)
			acid.update(p.landsAt + 0.7)
			t.expect(damage[1]).toBeNil()
			players[1].at = V.new(20, STANDS + 1.9, 0)
			acid.update(p.landsAt + 0.72)
			t.expect(damage[1]).toBe(8)
			players[1].at = V.new(20, STANDS + 2, 0)
			acid.update(p.landsAt + 1.4)
			t.expect(damage[1]).toBe(8)
			players[1].at = V.new(20, STANDS, 0)
			acid.update(p.landsAt + 1.42)
			t.expect(damage[1]).toBe(16)
		end)

		t.it("raises only the pool under somebody higher than a jump, and never leaves that one out", function()
			local TALL = require("../src/shared/AttackZones").TALL
			-- at the top of a jump one is not up on anything, nor is a tall avatar
			for _, middle in { STANDS, 3.6, 4.2 } do
				local _, _, zones = attack("acid_pools", { { at = V.new(20, middle + GunRules.JUMP, 0) } })
				for _, zone in zones do
					t.expect(zone.height).toBe(2)
				end
			end
			-- on a post, with others so near that their pools would touch the one there
			local players = {
				{ at = V.new(50, STANDS, 0) },
				{ at = V.new(73, STANDS + 18, 20) },
				{ at = V.new(-40, STANDS, 0) },
				{ at = V.new(60, STANDS, 30) },
			}
			for seed = 1, 20 do
				local acid, damage, pools, p = attack("acid_pools", players, dice(seed))
				for _, pool in pools do
					local under = apart(pool.center, players[2].at) < 1e-6
					t.expect(pool.height).toBe(if under then TALL else 2)
				end
				acid.update(p.landsAt)
				t.expect(damage[2]).toBe(30)
				t.expect(damage[3]).toBe(30)
			end
		end)

		t.it("lets the pools dry before the venom comes, and the venom end before the next pools", function()
			local order = require("../src/shared/Catalog").bosses.blight_hydra
			if order then -- once it has a planet
				t.expect(order.attacks).toEqual({ "acid_pools", "hydra_bites", "venom_sweep" })
			end
			local gap = tonumber(string.match(require("@lune/fs").readFile("src/server/Boss.luau"), "\nlocal ATTACK_GAP = (%d+)"))
			local one = { { at = V.new(40, 2, 0) } }
			local _, _, pools, acid = attack("acid_pools", one)
			local _, _, fan, sweep = attack("venom_sweep", one)
			t.expect(acid.warning + pools[1].grows + pools[1].stays <= 2 * gap).toBe(true)
			t.expect(sweep.warning + fan[1].seconds <= gap).toBe(true)
		end)
	end)
end

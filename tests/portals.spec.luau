-- Entering portals, travelling and discovering planets: the real Portals, Discovery, Travel and Flight.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Layout = require("../src/shared/Layout")
local reserved = require("./helpers/reserved")
local Rules = require("../src/shared/Rules")
local Space = require("./helpers/space")

local V, CF = roblox.Vector3, roblox.CFrame

return function(t)
	-- `along` studs in front of a portal (negative: behind it), `up` and `side` from its middle.
	local function by(disc, along, up, side)
		return (disc.CFrame * CF.new(side or 0, up or 0, along)).Position
	end
	-- Starts 30 studs in front of a portal and flies up to 6 in front of its disc: just inside.
	local function approach(s, p, disc)
		s.Flight.teleport(p, CF.new(by(disc, 30)))
		s.w.advance(0.5)
		local toward = by(disc, 0) - by(disc, 1)
		s.fly(p, toward * 40, 24 / 40)
	end
	local function setup(visited, unlocked, options)
		local s = Space.new(options).start()
		local p = s.join(nil, Space.profile(visited or {}, unlocked))
		return s, p, s.portal("station", "crystal"), s.portal("crystal", "station")
	end
	local function notes(s, p)
		return s.told(p, "Notify")
	end

	t.describe("Portal entry", function()
		t.it("counts 7 studs before and behind the disc, inside its radius", function()
			local s, _, gate = setup()
			local r = Layout.portalDisc.gate.radius
			local function at(...)
				local spot = by(gate, ...)
				return s.Portals.entered(gate, spot, spot)
			end
			t.expect(at(6.9)).toBe(true)
			t.expect(at(-6.9)).toBe(true)
			t.expect(at(7.1)).toBe(false)
			t.expect(at(0, r - 0.1)).toBe(true)
			t.expect(at(0, r + 0.1)).toBe(false)
			t.expect(at(0, 0, r + 0.1)).toBe(false)
			-- somebody walking through on the dais, whose middle is about 4 studs up
			t.expect(at(0, 4.4 - Layout.portalDisc.gate.height, 3)).toBe(true)
		end)

		t.it("sees a flight through the disc between two looks, not one past it", function()
			local s, _, gate = setup()
			t.expect(s.Portals.entered(gate, by(gate, 20), by(gate, -20))).toBe(true)
			t.expect(s.Portals.entered(gate, by(gate, 20, 12), by(gate, -20, 12))).toBe(false)
			t.expect(s.Portals.entered(gate, by(gate, 40), by(gate, 20))).toBe(false)
			t.expect(s.Portals.entered(gate, V.new(0 / 0, 0, 0), V.new(0 / 0, 0, 0))).toBe(false)
		end)

		t.it("brings a player to the planet and back, in front of the portal and facing away", function()
			for _, planetId in { "crystal", "volcanic" } do
				local s, p = setup({ "crystal", "volcanic" }, true)
				local gate, home = s.portal("station", planetId), s.portal(planetId, "station")
				approach(s, p, gate)
				s.w.advance(0.3)
				t.expect((s.at(p) - by(home, 12, 4 - Layout.portalDisc.home.height)).Magnitude < 0.01).toBe(true)
				local look = s.root(p).CFrame.LookVector
				local heard = s.told(p, "TravelState")
				t.expect(heard[1].portal).toBe(true)
				t.expect(heard[1].label).toBe("Travelling to " .. Layout.places[planetId].name .. "...")
				t.expect((heard[2].look - look).Magnitude < 1e-3).toBe(true)
				t.expect(look:Dot(by(home, 1) - by(home, 0)) > 0.99).toBe(true)
				s.w.advance(4)
				approach(s, p, home)
				s.w.advance(0.3)
				t.expect((s.at(p) - by(gate, 12, 4 - Layout.portalDisc.gate.height)).Magnitude < 0.01).toBe(true)
				t.expect(#notes(s, p)).toBe(0)
				t.expect(s.told(p, "TravelState")[3].label).toBe("Travelling to the station...")
			end
		end)

		t.it("does not believe a client that puts itself into the disc", function()
			local s, p, gate = setup({ "crystal" })
			s.Flight.teleport(p, CF.new(1800, 600, 0))
			s.w.advance(2.5)
			s.moveTo(p, by(gate, 0))
			s.w.advance(3)
			t.expect(#s.asked).toBe(0)
			t.expect(s.at(p).X).toBe(1800)
		end)

		t.it("leaves a player alone for 3 seconds after arriving", function()
			local s, p, gate, home = setup({ "crystal" })
			approach(s, p, gate)
			s.w.advance(0.3)
			t.expect(#s.asked).toBe(1)
			-- straight back into the portal home, and waiting there
			s.fly(p, (by(home, 0) - by(home, 1)) * 40, 0.3)
			s.w.advance(1.5)
			t.expect(#s.asked).toBe(1)
			s.w.advance(1.5)
			t.expect(#s.asked).toBe(2)
			t.expect(s.at(p).X < 200).toBe(true)
		end)

		t.it("starts one trip for two entries during the loading", function()
			local s, p, gate = setup({ "crystal" })
			s.loading = 4
			approach(s, p, gate)
			s.w.advance(1)
			local moved, why = s.Portals.travel(p, "crystal")
			t.expect(moved).toBe(false)
			t.expect(why).toBe("You are already on your way.")
			s.w.advance(4)
			t.expect(#s.asked).toBe(1)
		end)

		t.it("does not send on somebody who is put into another disc", function()
			local s, p, gate = setup({ "crystal" })
			s.Flight.teleport(p, CF.new(by(gate, 0)))
			s.w.advance(5)
			t.expect(#s.asked).toBe(0)
			s.fly(p, (by(gate, 1) - by(gate, 0)) * 40, 0.5)
			s.fly(p, (by(gate, 0) - by(gate, 1)) * 40, 0.5)
			s.w.advance(0.3)
			t.expect(#s.asked).toBe(1)
		end)
	end)

	t.describe("Portals that stay closed", function()
		local function tryGate(planetId, visited, unlocked, options)
			local s, p = setup(visited, unlocked, options)
			local before = #s.asked
			approach(s, p, s.portal("station", planetId))
			s.w.advance(3)
			t.expect(#s.asked).toBe(before)
			t.expect(#notes(s, p)).toBe(1) -- said once, not at every look
			return notes(s, p)[1], s, p
		end

		t.it("say the way, the price or that they come later", function()
			t.expect(tryGate("crystal")).toBe("Fly there first: Crystal Planet, 1 min east")
			t.expect(tryGate("volcanic")).toBe("Volcanic Planet: 11B Coins to unlock")
			t.expect(tryGate("volcanic", { "volcanic" })).toBe("Volcanic Planet: 11B Coins to unlock")
			t.expect(tryGate("volcanic", {}, true)).toBe("Fly there first: Volcanic Planet, 3 min south-west")
			t.expect(tryGate("celestial")).toBe("Celestial Planet: 110Sp Coins to unlock")
			reserved("celestial", function()
				t.expect(tryGate("celestial")).toBe("Celestial Planet: coming soon")
			end)
		end)

		t.it("do not lead to a planet that could not be built", function()
			t.expect((tryGate("crystal", { "crystal" }, nil, { missing = { crystal = true } }))).toBe("That portal does not work right now.")
		end)

		t.it("open under somebody only when they come again", function()
			local _, s, p = tryGate("volcanic", { "volcanic" })
			local profile = s.profiles[p]
			profile.coins = 11e9
			Rules.unlockPlanet(profile, "volcanic")
			s.w.Data.changed(p)
			s.w.advance(3)
			t.expect(#s.asked).toBe(0)
			approach(s, p, s.portal("station", "volcanic"))
			s.w.advance(0.3)
			t.expect(#s.asked).toBe(1)
		end)

		t.it("refuse during a trade, also one that began while the area loaded", function()
			local s, p, gate = setup({ "crystal" })
			s.trading[p] = true
			approach(s, p, gate)
			s.w.advance(0.3)
			t.expect(notes(s, p)).toEqual({ "Finish your trade first." })
			t.expect(#s.asked).toBe(0)
			s.trading[p] = nil
			s.loading = 2
			approach(s, p, gate)
			s.w.advance(0.5)
			t.expect(#s.asked).toBe(1)
			s.trading[p] = true
			s.w.advance(4)
			t.expect(notes(s, p)[2]).toBe("Finish your trade first.")
			t.expect(s.at(p).X < 200).toBe(true)
			t.expect(s.root(p).Anchored).toBe(false)
		end)

		t.it("refuse when the state changes while the area loads", function()
			local s, p, gate = setup({ "crystal" })
			s.loading = 2
			approach(s, p, gate)
			s.w.advance(0.5)
			s.profiles[p].places.crystal = nil
			s.w.advance(3)
			t.expect(notes(s, p)).toEqual({ "Fly there first: Crystal Planet, 1 min east" })
			t.expect(s.at(p).X < 200).toBe(true)
		end)

		t.it("refuse a defeated player, before and during the loading", function()
			local s, p, gate = setup({ "crystal" })
			s.defeat(p)
			t.expect(s.Portals.travel(p, "crystal")).toBe(false)
			s.spawn(p, V.new(0, 504, 0))
			s.w.advance(1)
			s.loading = 3
			approach(s, p, gate)
			s.w.advance(1)
			s.defeat(p)
			s.w.advance(4)
			t.expect(s.at(p).X < 200).toBe(true)
			t.expect(#notes(s, p)).toBe(0)
		end)

		t.it("forget a player who leaves while the area loads", function()
			local s, p, gate = setup({ "crystal" })
			s.loading = 3
			approach(s, p, gate)
			s.w.advance(1)
			s.w.leave(p)
			s.w.advance(4)
			t.expect(s.at(p).X < 200).toBe(true)
			t.expect(#s.w.warnings).toBe(0)
			t.expect(#s.w.errors).toBe(0)
		end)
	end)

	t.describe("Portals and what else a player does", function()
		t.it("end meditation, without pay for the way", function()
			local s, p = setup({ "crystal" })
			local anything = setmetatable({}, {
				__index = function()
					return {}
				end,
			})
			local Meditation = s.load("Meditation", {
				RaycastParams = {
					new = function()
						return {}
					end,
				},
				Enum = { RaycastFilterType = anything, HumanoidRigType = anything },
				workspace = {
					Raycast = function()
						return {}
					end,
				},
				Random = Random,
			})
			local root, humanoid = s.root(p), p.Character:FindFirstChildOfClass("Humanoid")
			root.Size, humanoid.HipHeight = V.new(2, 2, 1), 2
			Meditation.start()
			t.expect(s.handlers.Meditate(p, true)).toBe(true)
			t.expect(p.Character.attributes.Meditating).toBe(true)
			local coins = s.profiles[p].coins
			s.w.spawn(s.Portals.travel, p, "crystal")
			s.w.advance(1)
			t.expect(s.at(p).X > 3000).toBe(true)
			t.expect(p.Character.attributes.Meditating).toBeNil()
			s.w.advance(120)
			t.expect(s.profiles[p].coins).toBe(coins)
		end)

		t.it("make the place somebody arrives at the one they fall back to", function()
			local s, p, gate, home = setup({ "crystal" })
			approach(s, p, gate)
			s.w.advance(5)
			s.moveTo(p, V.new(Layout.planets.crystal.pad.pos.x, -5, 0))
			s.w.advance(0.5)
			t.expect(s.at(p)).toBe(V.new(Layout.planets.crystal.pad.pos.x, 507, 0))
			approach(s, p, home)
			s.w.advance(5)
			s.moveTo(p, V.new(100, -5, 0))
			s.w.advance(0.5)
			t.expect(s.at(p)).toBe(V.new(0, 507, 0))
		end)

		-- The real Boss with a running fight on Crystal; `hit` is a player's share of its health.
		local function fight(s)
			local function inCrystal()
				return "crystal"
			end
			s.siblings.Fights = { planetOf = inCrystal, defeatedIn = inCrystal }
			local Boss = s.load("Boss", {
				Random = {
					new = function()
						return {
							NextNumber = function()
								return 0.999
							end,
						}
					end,
				},
			}, { "planets", "dealDamage", "watchCharacter" })
			local p = {
				planetId = "crystal",
				bossId = "crystal_golem",
				device = { FindFirstChild = function() end },
				state = "active",
				damage = {},
				hurtPlayers = {},
				pending = {},
				contributors = 0,
				hitAt = {},
				health = Catalog.bosses.crystal_golem.health,
				maxHealth = Catalog.bosses.crystal_golem.health,
				baseHealth = Catalog.bosses.crystal_golem.health,
				progress = 0,
				lastNear = 0,
				pos = V.zero,
			}
			Boss.inside.planets.crystal = p
			function p.hit(player, share)
				Boss.inside.dealDamage(p, player, Catalog.bosses.crystal_golem.health * share)
			end
			p.watch = Boss.inside.watchCharacter
			return p
		end

		t.it("let a fighter leave, who still gets a share of the reward", function()
			local s, p = setup({ "crystal" })
			local other = s.join(nil, Space.profile({ "crystal" }))
			local boss = fight(s)
			s.Flight.teleport(p, CF.new(by(s.portal("crystal", "station"), 12)))
			s.w.advance(0.5)
			boss.hit(p, 0.5)
			approach(s, p, s.portal("crystal", "station"))
			s.w.advance(0.5)
			t.expect(s.at(p).X < 200).toBe(true)
			t.expect(#s.told(p, "BossRewards")).toBe(0)
			local coins = s.profiles[p].coins
			boss.hit(other, 10)
			t.expect(boss.state).toBe("cooldown")
			local reward = s.told(p, "BossRewards")[1]
			t.expect(reward.share > 0.1 and reward.share < 1).toBe(true)
			t.expect(reward.material).toBe(Catalog.bosses.crystal_golem.material)
			t.expect(reward.coins > 0).toBe(true)
			t.expect(s.profiles[p].coins).toBe(coins + reward.coins)
		end)

		t.it("bring a fighter who is defeated during the hold back to the fight's pad", function()
			local s, p = setup({ "crystal" })
			local boss = fight(s)
			s.Flight.teleport(p, CF.new(by(s.portal("crystal", "station"), 12)))
			s.w.advance(0.5)
			boss.watch(p, p.Character)
			boss.hit(p, 0.5)
			s.loading = 3
			approach(s, p, s.portal("crystal", "station"))
			s.w.advance(1)
			local body = s.root(p)
			t.expect(body.Anchored).toBe(true)
			s.defeat(p)
			s.w.advance(4)
			t.expect(body.Anchored).toBe(false)
			t.expect(body.Position.X > 3000).toBe(true)
			boss.lastNear = 0
			s.spawn(p, V.new(0, 504, 0))
			s.w.advance(1)
			t.expect(boss.lastNear).toBe(0) -- still held at the station
			s.w.advance(3)
			t.expect(s.at(p)).toBe(V.new(Layout.planets.crystal.pad.pos.x, 507, 0))
			t.expect(boss.lastNear > 0).toBe(true) -- the boss waits from the arrival on
		end)

		t.it("close the plot editor, and its changes are refused from then on", function()
			local s, p = setup({ "crystal" })
			local attributes = { PlotIndex = 1 }
			local platform = { CFrame = CF.new(165, 500, 0), Size = V.new(56, 2, 36) }
			local plot = {
				GetAttribute = function(_, name)
					return attributes[name]
				end,
				SetAttribute = function(_, name, value)
					attributes[name] = value
				end,
				IsDescendantOf = function()
					return true
				end,
				GetDescendants = function()
					return {}
				end,
				FindFirstChild = function()
					return platform
				end,
			}
			s.tagged.Plot = { plot }
			local Plots = s.load("Plots")
			Plots.start()
			s.Flight.teleport(p, CF.new(165, 505, 0))

			-- the client's own check, as PlotUi runs it every frame
			local source = fs.readFile("src/client/PlotUi.luau")
			local atPlot = string.match(source, "\n(local function atPlot%(.-\nend\n)")
			local close = string.match(source, "\n(\t\tif panel%.isOpen%(%) and openPlot and not atPlot.-\n\t\tend\n)")
			assert(atPlot and close, "PlotUi.luau blocks not found")
			local open = true
			local frame = luau.load(luau.compile(atPlot .. "return function()\n" .. close .. "end"), {
				environment = setmetatable({
					Players = { LocalPlayer = p },
					EDGE_MARGIN = tonumber(string.match(source, "EDGE_MARGIN = (%d+)")),
					HEIGHT_LIMIT = tonumber(string.match(source, "HEIGHT_LIMIT = (%d+)")),
					openPlot = plot,
					panel = {
						isOpen = function()
							return open
						end,
						close = function()
							open = false
						end,
					},
				}, { __index = getfenv() }),
			})()

			local wing = Rules.addWing(s.profiles[p], "shard", 0).id
			t.expect(Plots.place(p, 1, wing)).toBe(true)
			t.expect(s.w.reported("display")[1].detail).toEqual({ cube = 1, wingType = "shard", mutation = "normal" })
			frame()
			t.expect(open).toBe(true)
			t.expect(s.Portals.travel(p, "crystal")).toBe(true)
			frame()
			t.expect(open).toBe(false)
			t.expect(select(2, Plots.clear(p, 1))).toBe("too_far")
			t.expect(s.profiles[p].plot["1"]).toBe(wing)
		end)

		t.it("forget the planet once somebody has left it through the portal", function()
			local s, p = setup({ "crystal" })
			s.Flight.teleport(p, CF.new(by(s.portal("crystal", "station"), 12)))
			s.w.advance(0.5)
			t.expect(s.Portals.travel(p, "station")).toBe(true)
			t.expect(s.at(p).X < 200).toBe(true)
			s.w.advance(3)
			s.defeat(p)
			s.spawn(p, V.new(0, 504, 0))
			s.w.advance(1)
			t.expect(s.at(p)).toBe(V.new(0, 504, 0))
		end)
	end)

	t.describe("Portals and many players", function()
		t.it("bring 12 at once to spots of their own, none of them in a portal", function()
			local s = Space.new().start()
			s.loading = 1
			local gate, home = s.portal("station", "crystal"), s.portal("crystal", "station")
			local players = {}
			for i = 1, 12 do
				players[i] = s.join(nil, Space.profile({ "crystal" }))
				s.Flight.teleport(players[i], CF.new(by(gate, 12)))
			end
			s.w.advance(0.5)
			for _, p in players do
				s.moveTo(p, by(gate, 0))
			end
			s.w.advance(1.5)
			for i, p in players do
				t.expect(s.at(p).X > 3000).toBe(true)
				t.expect(s.Portals.entered(home, s.at(p), s.at(p))).toBe(false)
				for j = 1, i - 1 do
					t.expect((s.at(p) - s.at(players[j])).Magnitude >= 3.9).toBe(true)
				end
			end
			s.w.advance(5)
			t.expect(#s.asked).toBe(12)
		end)

		t.it("keep every arrival spot on the ground and clear of the shops", function()
			local s = setup()
			for _, disc in s.portals do
				for _, side in { -10, 0, 10 } do -- the outer spots and a character's half width
					for _, along in { 12, 20 } do
						local spot = by(disc, along, 0, side)
						if disc:GetAttribute("At") == "station" then
							t.expect(V.new(spot.X, 0, spot.Z).Magnitude < Layout.station.deckRadius).toBe(true)
							if Layout.planets[disc:GetAttribute("PlaceId")] then
								for _, shop in Layout.station.shops do
									t.expect((V.new(spot.X, 0, spot.Z) - V.new(shop.pos.x, 0, shop.pos.z)).Magnitude > 11).toBe(true)
								end
							end
						else
							local c = Layout.planets[disc:GetAttribute("At")].center
							t.expect((V.new(spot.X, 0, spot.Z) - V.new(c.x, 0, c.z)).Magnitude < 240).toBe(true)
						end
					end
				end
			end
		end)
	end)

	t.describe("Forward from a landing pad", function()
		-- 12 players come back to the pad of `placeId` together, by a defeat or by a fall.
		local function comeBack(placeId, how)
			local s = Space.new().start()
			local pad = if placeId == "station" then Layout.station.pad.pos else Layout.planets[placeId].pad.pos
			local players = {}
			for i = 1, 12 do
				players[i] = s.join(nil, Space.profile({ "crystal", "volcanic" }, true))
				s.Flight.teleport(players[i], CF.new(pad.x, pad.y + 5, pad.z))
			end
			s.w.advance(4)
			for _, p in players do
				if how == "fall" then
					s.moveTo(p, V.new(pad.x, -5, pad.z))
				else
					s.defeat(p)
					s.spawn(p, V.new(0, 504, 0))
				end
			end
			s.w.advance(0.5)
			return s, players, V.new(pad.x, 0, pad.z)
		end
		local function flat(v)
			return V.new(v.X, 0, v.Z)
		end
		local cases = { { "crystal", "defeat" }, { "crystal", "fall" }, { "volcanic", "defeat" }, { "volcanic", "fall" }, { "station", "fall" } }

		t.it("looks away from the portal home, toward the planet's middle", function()
			for _, case in cases do
				if case[1] ~= "station" then
					local s, players, pad = comeBack(case[1], case[2])
					local c = Layout.planets[case[1]].center
					local home = flat(s.portal(case[1], "station").CFrame.Position)
					for _, p in players do
						local look = s.root(p).CFrame.LookVector
						t.expect(look:Dot((V.new(c.x, 0, c.z) - pad).Unit) > 0.999).toBe(true)
						t.expect(look:Dot((home - pad).Unit) < 0.01).toBe(true)
					end
				end
			end
		end)

		t.it("keeps all 12 on the pad, and starts no trip in 5 seconds, walking or flying", function()
			for _, case in cases do
				for _, speed in { 16, 60 } do
					local s, players, pad = comeBack(case[1], case[2])
					local before, looks = #s.asked, {}
					for i, p in players do
						t.expect((flat(s.at(p)) - pad).Magnitude < Layout.station.pad.radius).toBe(true)
						looks[i] = s.root(p).CFrame.LookVector
						for j = 1, i - 1 do
							t.expect((s.at(p) - s.at(players[j])).Magnitude >= 3.9).toBe(true)
						end
					end
					for _ = 1, 100 do
						for i, p in players do
							s.moveTo(p, s.at(p) + looks[i] * speed * 0.05)
						end
						s.w.advance(0.05)
					end
					t.expect(#s.asked).toBe(before)
					t.expect((flat(s.at(players[1])) - pad).Magnitude > speed * 4.9).toBe(true)
				end
			end
		end)
	end)

	t.describe("PortalState", function()
		t.it("is sent at the start and whenever a state changes, however that came about", function()
			local s, p = setup()
			local function last()
				local list = s.told(p, "PortalState")
				return list[#list], #list
			end
			local states, count = last()
			t.expect(count).toBe(1)
			t.expect(states).toEqual({ crystal = "unknown", volcanic = "locked", frozen = "locked", toxic = "locked", celestial = "locked" })
			s.w.Data.changed(p)
			t.expect(select(2, last())).toBe(1)
			-- paid for at the gate (Shop) or on the star map (MapServer): both change the profile
			s.profiles[p].unlocked.volcanic = true
			s.w.Data.changed(p)
			t.expect(last().volcanic).toBe("unknown")
			s.Flight.teleport(p, CF.new(by(s.portal("volcanic", "station"), 12)))
			s.w.advance(0.5)
			t.expect(last().volcanic).toBe("open")
		end)

		t.it("says which planets were reached, also when only that changes", function()
			local s, p = setup({ "crystal" })
			local function known()
				local last
				for _, f in s.fired do
					last = if f.name == "PortalState" then f.args[2] else last
				end
				return last
			end
			t.expect(known()).toEqual({ crystal = true, volcanic = false, frozen = false, toxic = false, celestial = false })
			s.profiles[p].places.volcanic = true
			s.w.Data.changed(p)
			t.expect(known().volcanic).toBe(true)
			t.expect(#s.told(p, "PortalState")).toBe(2)
		end)
	end)

	t.describe("Discovering planets", function()
		local crystal, volcanic = Layout.places.crystal.center, Layout.places.volcanic.center

		t.it("happens once, within 200 studs of the edge", function()
			local s, p = setup()
			s.Flight.teleport(p, CF.new(crystal.x - Layout.places.crystal.radius - 210, 500, 0))
			s.w.advance(1)
			t.expect(s.profiles[p].places.crystal).toBeNil()
			s.fly(p, V.new(40, 0, 0), 0.5)
			s.w.advance(0.3)
			t.expect(s.profiles[p].places.crystal).toBe(true)
			s.fly(p, V.new(-40, 0, 0), 1)
			s.fly(p, V.new(40, 0, 0), 1.5)
			t.expect(s.told(p, "Discovered")).toEqual({ { id = "crystal", name = "Crystal Planet", kind = "planet" } })
			local visits = s.w.reported("visit")
			t.expect(#visits).toBe(2) -- it left and came back
			t.expect(visits[1].detail).toEqual({ placeId = "crystal", kind = "planet", first = true })
			t.expect(visits[2].detail).toEqual({ placeId = "crystal", kind = "planet", first = false })
		end)

		t.it("takes the arrow to that planet away, and no other", function()
			local s, p = setup()
			local profile = s.profiles[p]
			t.expect(profile.tracked).toBe("crystal")
			s.Flight.teleport(p, CF.new(crystal.x - 430, 500, 0))
			s.w.advance(1)
			t.expect(profile.tracked).toBeNil()
			profile.places.crystal, profile.tracked = nil, "volcanic"
			s.w.advance(1)
			t.expect(profile.places.crystal).toBe(true)
			t.expect(profile.tracked).toBe("volcanic")
		end)

		t.it("leaves the arrow to a planet one may enter until its middle is near: the land is wide", function()
			local s, p = setup()
			local profile = s.profiles[p]
			profile.unlocked.volcanic, profile.tracked = true, "volcanic"
			for _, out in { 1600, 1000, 400 } do
				s.Flight.teleport(p, CF.new(volcanic.x + out, 560, volcanic.z))
				s.w.advance(1)
				t.expect(profile.places.volcanic).toBe(true)
				t.expect(profile.tracked).toBe("volcanic")
			end
			s.Flight.teleport(p, CF.new(volcanic.x + 200, 520, volcanic.z))
			s.w.advance(1)
			t.expect(profile.tracked).toBeNil()
			profile.tracked = "volcanic" -- chosen again: theirs, as ever
			s.w.advance(1)
			t.expect(profile.tracked).toBe("volcanic")
		end)

		t.it("takes the arrow to a locked planet away at its barrier: it leads no further", function()
			local s, p = setup()
			local profile = s.profiles[p]
			profile.tracked = "volcanic"
			s.Flight.teleport(p, CF.new(volcanic.x + Layout.places.volcanic.radius + 220, 500, volcanic.z))
			s.w.advance(1)
			t.expect(profile.places.volcanic).toBe(true)
			t.expect(profile.tracked).toBeNil()
		end)

		t.it("gives the arrow back to one who pays at the barrier, until the middle is near", function()
			local s, p = setup()
			local profile = s.profiles[p]
			profile.tracked = "volcanic"
			local barrier = CF.new(volcanic.x + Layout.places.volcanic.radius + 220, 500, volcanic.z)
			s.Flight.teleport(p, barrier)
			s.w.advance(1)
			t.expect(profile.tracked).toBeNil()
			profile.unlocked.volcanic = true
			s.w.advance(1)
			t.expect(profile.tracked).toBe("volcanic")
			s.Flight.teleport(p, CF.new(volcanic.x + 200, 520, volcanic.z))
			s.w.advance(1)
			t.expect(profile.tracked).toBeNil()
			-- also to one who drifted back a little before paying; not to one who was away in between
			local edge = volcanic.x + Layout.places.volcanic.radius
			for _, case in { { 232, true }, { 300, true }, { 395, true }, { 420, false } } do
				s, p = setup()
				profile = s.profiles[p]
				profile.tracked = "volcanic"
				s.Flight.teleport(p, barrier)
				s.w.advance(1)
				s.Flight.teleport(p, CF.new(edge + case[1], 500, volcanic.z))
				s.w.advance(1)
				t.expect(profile.tracked).toBeNil()
				profile.unlocked.volcanic = true
				s.w.advance(3)
				t.expect({ case[1], profile.tracked }).toEqual({ case[1], if case[2] then "volcanic" else nil })
			end
			-- not to one who follows something else by then, or never followed it
			for _, tracked in { "frozen", false } do
				s, p = setup()
				profile = s.profiles[p]
				profile.tracked = if tracked then "volcanic" else nil
				s.Flight.teleport(p, barrier)
				s.w.advance(1)
				profile.tracked, profile.unlocked.volcanic = tracked or nil, true
				s.w.advance(1)
				t.expect(profile.tracked).toBe(tracked or nil)
			end
		end)

		t.it("happens at Volcanic's barrier before it is paid for", function()
			local s, p = setup()
			s.Flight.teleport(p, CF.new(volcanic.x + 500, 500, volcanic.z))
			s.w.advance(0.5)
			s.fly(p, V.new(-60, 0, 0), 2)
			t.expect((s.at(p) - V.new(volcanic.x, 500, volcanic.z)).Magnitude >= 445).toBe(true)
			t.expect(s.profiles[p].places.volcanic).toBe(true)
			t.expect(#s.told(p, "Discovered")).toBe(1)
			t.expect(s.told(p, "PortalState")[1].volcanic).toBe("locked")
		end)

		t.it("does not happen for a client that only claims to be there, nor at a reserved place", function()
			local s, p = setup()
			s.moveTo(p, V.new(crystal.x, 520, 0))
			s.w.advance(3)
			t.expect(next(s.profiles[p].places)).toBeNil()
			local later = Layout.places.stopped_station.center
			s.Flight.teleport(p, CF.new(later.x, later.y, later.z))
			s.w.advance(1)
			t.expect(next(s.profiles[p].places)).toBeNil()
			t.expect(#s.told(p, "Discovered")).toBe(0)
		end)

		t.it("shows no title for a planet known from an old save", function()
			local s, p = setup()
			s.profiles[p].discovered.crystal_cave = true
			s.Flight.teleport(p, CF.new(crystal.x, 520, 0))
			s.w.advance(1)
			t.expect(#s.told(p, "Discovered")).toBe(0)
		end)
	end)

	t.describe("The news about portals", function()
		t.it("is kept until it was seen, and dropped at once where nothing is shut", function()
			local s = Space.new().start()
			local old, been = Space.profile({}, true), Space.profile({ "crystal" })
			old.portalNews, been.portalNews = true, true
			local p, q = s.join(nil, old), s.join(nil, been)
			t.expect(old.portalNews).toBe(true)
			t.expect(been.portalNews).toBeNil()
			s.handlers.PortalNewsSeen(p)
			t.expect(old.portalNews).toBeNil()
			s.handlers.PortalNewsSeen(p)
			s.handlers.PortalNewsSeen(q)
			t.expect(old.portalNews).toBeNil()
		end)
	end)

	t.describe("Shots", function()
		local function shooting()
			local s, p = setup()
			local any = setmetatable({}, {
				__index = function()
					return {}
				end,
			})
			s.siblings.Rolls = { isRolling = function()
				return false
			end }
			s.siblings.Fights = {
				planetOf = function()
					return "crystal"
				end,
				wingOf = function(player)
					return s.profiles[player].wings[1]
				end,
			}
			local Boss = s.load("Boss", {
				Random = Random,
				Enum = { RaycastFilterType = any },
				RaycastParams = {
					new = function()
						return {}
					end,
				},
				workspace = {
					Raycast = function() end,
				},
			}, { "handleBlast" })
			return s, p, Boss.inside.handleBlast
		end
		t.it("are told to players within 600 studs of where they start, and to nobody without a body", function()
			local s, p, blast = shooting()
			local near, far, gone = s.join(V.new(590, 504, 0)), s.join(V.new(610, 504, 0)), s.join()
			gone.Character = nil
			local origin = s.at(p)
			blast(p, origin + V.new(0, 0, 100))
			local shot = s.told(near, "BlastFx")
			t.expect(#shot).toBe(1)
			t.expect(shot[1].shooter).toBe(p.UserId)
			t.expect(shot[1].origin).toBe(origin)
			t.expect(shot[1].direction).toBe(V.new(0, 0, 1))
			t.expect(shot[1].gun).toBe("rifle")
			t.expect(#s.told(p, "BlastFx")).toBe(0) -- the client draws its own at once
			t.expect(#s.told(far, "BlastFx")).toBe(0)
			t.expect(#s.told(gone, "BlastFx")).toBe(0)
		end)
	end)
end

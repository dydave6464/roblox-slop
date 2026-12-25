-- src/server/Events.luau on a fake clock: one event at a time, impacts, the Nomad's trade, cleaning up.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local EventRules = require("../src/shared/EventRules")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Space = require("../src/shared/Space")

local V, CF = roblox.Vector3, roblox.CFrame
local BASE = 1_700_000_000

local function signal()
	local s = { handlers = {} }
	function s.Connect(_, f)
		table.insert(s.handlers, f)
		return { Disconnect = function() end }
	end
	function s.Fire(...)
		for _, f in s.handlers do
			f(...)
		end
	end
	return s
end

local function setup(options)
	options = options or {}
	local w = Fakes.new({ studio = options.studio ~= false })
	local s = { w = w, events = {}, strikes = {}, notices = {}, nodes = {}, ships = {}, lights = {}, moved = {}, private = {}, position = {}, handlers = {}, profiles = {} }

	local attributes = {}
	local changed = signal()
	local workspace = {}
	function workspace.GetAttribute(_, name)
		return attributes[name]
	end
	function workspace.SetAttribute(_, name, value)
		attributes[name] = value
		changed.Fire()
	end
	function workspace.GetAttributeChangedSignal()
		return changed
	end
	workspace.Terrain = {}
	function workspace.GetServerTimeNow()
		return BASE + w.now
	end
	function workspace.FindFirstChild()
		return nil
	end
	function workspace.GetPartBoundsInBox(_, cframe)
		return if s.stands and s.stands(cframe.Position) then { {} } else {}
	end
	s.workspace = workspace

	-- a thing in the world that can be destroyed and told that it was mined
	local function thing(list)
		local inst = { alive = true, attributes = {}, changed = signal(), CanCollide = true }
		function inst.Destroy()
			inst.alive = false
		end
		function inst.GetDescendants()
			return {}
		end
		function inst.GetAttribute(_, name)
			return inst.attributes[name]
		end
		function inst.GetAttributeChangedSignal()
			return inst.changed
		end
		table.insert(list, inst)
		return inst
	end

	local flight = {
		position = function(player)
			return s.position[player]
		end,
		teleport = function(player, cframe)
			s.moved[player] = cframe
		end,
	}
	local remotes = {
		event = function(name)
			return {
				FireAllClients = function(_, a, b)
					if name == "SpaceEvent" then
						table.insert(s.events, a or "none")
					elseif name == "MeteorImpact" then
						table.insert(s.strikes, a)
					elseif name == "Notify" then
						table.insert(s.notices, a)
					end
				end,
				FireClient = function(_, player, a)
					table.insert(s.private, { name = name, player = player, value = a })
				end,
			}
		end,
		handle = function(name, f)
			s.handlers[name] = if name == "NomadBuy" then function(...)
				w.advance(0.25) -- past the limiter
				return f(...)
			end else f
			s.limited = if name == "NomadBuy" then f else s.limited
		end,
	}
	s.module = w.load("src/server/Events.luau", {
		ReplicatedStorage = {
			Shared = { Assets = Assets, Catalog = Catalog, EventRules = EventRules, Explore = Explore, Layout = Layout, Space = Space },
		},
		CollectionService = {
			GetTagged = function(_, tag)
				return if tag == "LavaPool" then s.pools or {} else {}
			end,
		},
		Debris = {
			AddItem = function(_, inst, seconds)
				inst.lifetime = seconds
				w.spawn(function()
					w.wait(seconds)
					inst.Destroy()
				end)
			end,
		},
	}, {
		workspace = workspace,
		print = function() end,
		Vector3 = V,
		CFrame = CF,
		Instance = {
			new = function()
				return { Destroy = function() end }
			end,
		},
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		Enum = roblox.Enum,
		Random = {
			new = function()
				return {
					NextNumber = function()
						return 0.999999
					end,
				}
			end,
		},
		script = {
			Parent = {
				Data = {
					get = function(player)
						return s.profiles[player]
					end,
					changed = function(player)
						s.saved = player
					end,
					onLoaded = function(callback)
						s.onLoaded = callback
						for player, profile in s.profiles do
							callback(player, profile)
						end
					end,
				},
				EventBuilder = {
					COUNTER = V.new(0, 3, 9.5),
					LANDING = V.new(0, 4, -12),
					ship = function(cframe, visitId)
						if s.breakShip then
							error("no ship today")
						end
						local ship = thing(s.ships)
						ship.cframe, ship.visitId = cframe, visitId
						return ship
					end,
					farLight = function(cframe, image)
						s.lightAt, s.lightImage = cframe, image
						return { thing(s.lights), thing(s.lights) }
					end,
					meteorNode = function(planetId, mineralId, point)
						local node = thing(s.nodes)
						node.planetId, node.mineralId, node.point, node.bornAt = planetId, mineralId, point, w.now
						return node
					end,
				},
				Flight = flight,
				Policy = {
					randomRestricted = function()
						return s.restricted == true
					end,
				},
				Remotes = remotes,
			},
		},
	})
	function s.join(id, position)
		local player = w.join(id)
		player.Character = {
			FindFirstChildOfClass = function()
				return player.humanoid
			end,
		}
		player.humanoid = {
			Health = 100,
			TakeDamage = function(self, amount)
				self.Health -= amount
			end,
		}
		s.profiles[player] = Profile.new()
		if s.onLoaded then
			s.onLoaded(player, s.profiles[player])
		end
		s.position[player] = position
		return player
	end
	function s.test(kind)
		workspace.SetAttribute(nil, "TestEvent", kind)
	end
	function s.last()
		return s.events[#s.events]
	end
	function s.living(list)
		local n = 0
		for _, inst in list do
			n += if inst.alive then 1 else 0
		end
		return n
	end
	function s.clean()
		if #w.errors > 0 then
			error(w.errors[1])
		end
		if #w.warnings > 0 then
			error(w.warnings[1])
		end
	end
	return s
end

local function atCounter(ship)
	return (ship.cframe * CF.new(0, 3, 6)).Position
end

return function(t)
	t.describe("Events: the timetable", function()
		t.it("runs the clock's events one at a time and announces each once", function()
			local s = setup({ studio = false })
			s.join(1, V.new(0, 505, 0))
			s.module.start()
			s.w.advance(2 * 3600)
			local running = false
			local kinds = { meteor = 0, nomad = 0 }
			for _, event in s.events do
				if event == "none" then
					t.expect(running).toBe(true)
					running = false
				else
					t.expect(running).toBe(false)
					running = true
					kinds[event.kind] += 1
				end
			end
			t.expect(kinds.meteor >= 5 and kinds.meteor <= 7).toBe(true)
			t.expect(kinds.nomad >= 3 and kinds.nomad <= 5).toBe(true)
			t.expect(#s.notices).toBe(kinds.meteor + kinds.nomad)
			for _, text in s.notices do
				t.expect(EventRules.isNotice(text)).toBe(true) -- the client shows its banner instead
			end
			s.clean()
		end)
		t.it("ignores the test switch outside Studio", function()
			local s = setup({ studio = false })
			s.module.start()
			local before = #s.events
			local player = s.join(1)
			s.test("nomad")
			s.w.advance(1)
			t.expect(#s.events).toBe(before)
			t.expect(s.profiles[player].debugged).toBeNil()
		end)
		t.it("keeps everybody of a test event off the leaderboards, and nobody before it", function()
			local s = setup()
			local here = s.join(1)
			s.module.start()
			s.w.advance(1)
			t.expect(s.profiles[here].debugged).toBeNil()
			s.test("nomad")
			s.w.advance(1)
			t.expect(s.profiles[here].debugged).toBe(true)
			t.expect(s.profiles[s.join(2)].debugged).toBe(true)
			s.clean()
		end)
		t.it("tells a player who joins during an event", function()
			local s = setup()
			s.module.start()
			s.test("nomad")
			s.w.advance(5)
			local player = s.join(7)
			local told = s.private[#s.private]
			t.expect({ told.name, told.player == player, told.value.kind }).toEqual({ "SpaceEvent", true, "nomad" })
			t.expect(s.handlers.GetSpaceEvent(player).visitId).toBe(told.value.visitId)
			s.clean()
		end)
		t.it("replaces the running event when the switch is used again", function()
			local s = setup()
			s.module.start()
			s.test("nomad")
			s.w.advance(1)
			t.expect(s.workspace:GetAttribute("TestEvent")).toBeNil()
			s.test("meteor")
			s.w.advance(1)
			t.expect(s.living(s.ships)).toBe(0)
			t.expect(s.last().kind).toBe("meteor")
			t.expect(s.events[#s.events - 1]).toBe("none")
			s.clean()
		end)
		t.it("gives up an event that fails and goes on", function()
			local s = setup()
			s.breakShip = true
			s.module.start()
			s.test("nomad")
			s.w.advance(30)
			t.expect(#s.w.warnings).toBe(1)
			t.expect(s.last()).toBe("none")
			t.expect(#s.notices).toBe(0)
			s.breakShip = false
			s.test("nomad")
			s.w.advance(1)
			t.expect(s.last().kind).toBe("nomad")
		end)
	end)

	t.describe("Events: a failing event of the timetable", function()
		t.it("is not started again and again", function()
			local s = setup({ studio = false })
			s.breakShip = true
			s.module.start()
			s.w.advance(3600)
			t.expect(#s.w.warnings >= 1 and #s.w.warnings <= 3).toBe(true)
			t.expect(#s.notices >= 2).toBe(true) -- the meteors still come
		end)
	end)

	t.describe("Events: the Meteor Shower", function()
		t.it("drops 15 warned meteors with special minerals that vanish 2 minutes after it", function()
			local s = setup()
			s.join(1, V.new(0, 505, 0))
			s.module.start()
			s.test("meteor")
			s.w.advance(1)
			t.expect(s.last().planetId).toBe("crystal")
			t.expect(s.last().endsAt).toBe(BASE + 180)
			s.w.advance(178)
			t.expect(#s.strikes).toBe(15)
			t.expect(#s.nodes).toBe(15)
			for i, node in s.nodes do
				t.expect(node.mineralId).toBe("glowing_crystal")
				t.expect(s.strikes[i].landsAt).toBeCloseTo(BASE + node.bornAt, 0.05)
			end
			t.expect(s.living(s.nodes)).toBe(15)
			s.w.advance(119)
			t.expect(s.living(s.nodes)).toBe(15)
			s.w.advance(3)
			t.expect(s.living(s.nodes)).toBe(0)
			s.clean()
		end)
		t.it("lands on Volcanic only if somebody here has unlocked it", function()
			local s = setup()
			local player = s.join(1)
			s.module.start()
			local seen = {}
			for _ = 1, 30 do
				s.test("meteor")
				s.w.advance(1)
				seen[s.last().planetId] = true
				s.w.advance(1300)
			end
			t.expect(seen).toEqual({ crystal = true })
			s.profiles[player].unlocked.volcanic = true
			for _ = 1, 30 do
				s.test("meteor")
				s.w.advance(1)
				seen[s.last().planetId] = true
				s.w.advance(1300)
			end
			t.expect(seen).toEqual({ crystal = true, volcanic = true })
		end)
		t.it("hurts only those in the circle when it lands", function()
			local s = setup()
			local near, far, gone = s.join(1), s.join(2), s.join(3)
			s.module.start()
			s.test("meteor")
			while #s.strikes == 0 do
				s.w.advance(0.1)
			end
			local at = s.strikes[1].pos
			s.position[near] = at + V.new(3, 3, 0)
			s.position[far] = at + V.new(9, 3, 0)
			s.position[gone] = at + V.new(3, 3, 0)
			s.w.advance(1.2)
			t.expect(near.humanoid.Health).toBe(100)
			s.position[gone] = at + V.new(30, 3, 0)
			s.w.advance(0.4)
			t.expect({ near.humanoid.Health, far.humanoid.Health, gone.humanoid.Health }).toEqual({ 80, 100, 100 })
			-- nobody is caught inside the rock that is there now
			t.expect(s.nodes[1].CanCollide).toBe(false)
			s.clean()
		end)
		t.it("leaves the rock solid for somebody high above it", function()
			local s = setup()
			local flyer = s.join(1)
			s.module.start()
			s.test("meteor")
			while #s.strikes == 0 do
				s.w.advance(0.1)
			end
			s.position[flyer] = s.strikes[1].pos + V.new(2, 100, 0)
			s.w.advance(2)
			t.expect(flyer.humanoid.Health).toBe(100)
			t.expect(s.nodes[1].CanCollide).toBe(true)
			s.clean()
		end)
		t.it("strikes neither where something stands nor in the lava", function()
			local s = setup()
			local crystal = Layout.planets.crystal.center
			-- everything west of the middle is built over, and a pool covers much of the rest
			s.stands = function(at)
				return at.X < crystal.x
			end
			local pool = V.new(crystal.x + 60, crystal.y + 0.5, crystal.z - 60)
			s.pools = { { CFrame = CF.new(pool), Position = pool, Size = V.new(0.4, 80, 80) } }
			s.module.start()
			s.test("meteor")
			s.w.advance(178)
			t.expect(#s.strikes > 5).toBe(true)
			for _, strike in s.strikes do
				t.expect(strike.pos.X >= crystal.x).toBe(true)
				local flat = V.new(strike.pos.X - pool.X, 0, strike.pos.Z - pool.Z).Magnitude
				t.expect(flat >= 42 + EventRules.RADIUS).toBe(true)
			end
			s.clean()
		end)
		t.it("drops nothing when there is no room at all", function()
			local s = setup()
			s.stands = function()
				return true
			end
			s.module.start()
			s.test("meteor")
			s.w.advance(178)
			t.expect(#s.strikes).toBe(0)
			s.clean()
		end)
		t.it("removes a node once it was mined", function()
			local s = setup()
			s.module.start()
			s.test("meteor")
			s.w.advance(30)
			local node = s.nodes[1]
			node.attributes.Depleted = true
			node.changed.Fire()
			-- "+N" floats over it for 1.3 s (MiningController.floatText)
			s.w.advance(1.35)
			t.expect(node.alive).toBe(true)
			s.w.advance(0.4)
			t.expect(node.alive).toBe(false)
			s.clean()
		end)
	end)

	t.describe("Events: the Nomad", function()
		local function visit()
			local s = setup()
			local player = s.join(1)
			s.module.start()
			s.test("nomad")
			s.w.advance(1)
			s.ship = s.ships[#s.ships]
			s.id = s.last().visitId
			s.offer = s.last().offer
			local p = s.profiles[player]
			p.coins, p.auraPoints = 1e15, 1e6
			s.position[player] = atCounter(s.ship)
			s.player, s.profile = player, p
			return s
		end
		t.it("stands at the announced place for 5 minutes", function()
			local s = visit()
			t.expect(s.last().endsAt).toBe(BASE + 300)
			t.expect((s.ship.cframe.Position - s.last().pos).Magnitude < 1).toBe(true)
			t.expect(s.ship.visitId).toBe(s.id)
			-- its light hangs in the Terrain, which every client has from anywhere
			t.expect(s.lightAt).toBe(s.ship.cframe)
			t.expect(s.lightImage).toBe(Assets.skin.rarity_glow.image)
			for _, light in s.lights do
				t.expect(light.Parent).toBe(s.workspace.Terrain)
			end
			s.w.advance(298)
			t.expect(s.ship.alive).toBe(true)
			s.w.advance(2)
			t.expect(s.ship.alive).toBe(false)
			t.expect(#s.lights > 0 and s.living(s.lights) == 0).toBe(true)
			t.expect(s.last()).toBe("none")
			s.clean()
		end)
		t.it("sells once per player and visit, at the server's price", function()
			local s = visit()
			local buy = s.handlers.NomadBuy
			local purse = if s.offer.currency == "coins" then "coins" else "auraPoints"
			local before = s.profile[purse]
			t.expect(buy(s.player, s.id)).toBe(true)
			t.expect(s.saved).toBe(s.player)
			t.expect(before - s.profile[purse]).toBe(s.offer.price)
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "already" })
			t.expect(before - s.profile[purse]).toBe(s.offer.price)
			-- another player can still buy
			local other = s.join(2, atCounter(s.ship))
			t.expect({ buy(other, s.id) }).toEqual({ false, "not_enough" })
			s.profiles[other].coins, s.profiles[other].auraPoints = 1e15, 1e6
			t.expect(buy(other, s.id)).toBe(true)
			s.clean()
		end)
		t.it("lets nobody ask more than five times a second", function()
			local s = visit()
			t.expect({ s.limited(s.player, "other") }).toEqual({ false, "gone" })
			t.expect({ s.limited(s.player, s.id) }).toEqual({ nil, "cooldown" })
			t.expect(s.handlers.NomadBuy(s.player, s.id)).toBe(true)
		end)
		t.it("refuses from far away, with another id, without data and after leaving", function()
			local s = visit()
			local buy = s.handlers.NomadBuy
			local before = s.profile.coins + s.profile.auraPoints
			for _, id in { "other", 5, { s.id }, 0 / 0 } do
				t.expect({ buy(s.player, id) }).toEqual({ false, "gone" })
			end
			t.expect({ buy(s.player, nil) }).toEqual({ false, "gone" })
			s.position[s.player] = atCounter(s.ship) + V.new(0, 60, 0)
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "too_far" })
			s.position[s.player] = V.new(0 / 0, 0, 0)
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "too_far" })
			s.position[s.player] = nil
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "too_far" })
			s.position[s.player] = atCounter(s.ship)
			s.profiles[s.player] = nil
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "no_profile" })
			s.profiles[s.player] = s.profile
			s.w.advance(301)
			t.expect({ buy(s.player, s.id) }).toEqual({ false, "gone" })
			t.expect(s.profile.coins + s.profile.auraPoints).toBe(before)
		end)
		t.it("gives the fixed mutation where random items may not be sold", function()
			for _, restricted in { true, false } do
				local s = visit()
				local tries = 0
				while s.offer.kind ~= "wing" do
					tries += 1
					assert(tries < 100, "no wing offered")
					s.w.advance(1)
					s.test("nomad")
					s.w.advance(1)
					s.ship, s.id, s.offer = s.ships[#s.ships], s.last().visitId, s.last().offer
				end
				s.position[s.player] = atCounter(s.ship)
				s.restricted = restricted
				s.profile.coins = 1e30 -- for the wing of the farthest planet, too
				t.expect(s.handlers.NomadBuy(s.player, s.id)).toBe(true)
				local got = s.w.reported("wing")
				t.expect(#got).toBe(1)
				t.expect({ got[1].detail.wingType, got[1].detail.how }).toEqual({ s.offer.wingType, "nomad" })
				t.expect(got[1].detail.mutation == "normal").toBe(false)
				t.expect(s.profile.wings[2].mutation).toBe(if restricted then "shiny" else "corrupted")
			end
		end)
		t.it("puts a player who floats where the hull appears on the deck", function()
			local s = setup()
			local inside, outside = s.join(1), s.join(2)
			s.module.start()
			s.test("nomad")
			s.w.advance(1)
			-- the same test event again: the place is the timetable's next one
			local place = s.last().pos
			s.position[inside] = place + V.new(2, -4, 1)
			s.position[outside] = place + V.new(0, 90, 0)
			s.test("nomad")
			s.w.advance(1)
			t.expect((s.moved[inside].Position - place).Magnitude < 20).toBe(true)
			t.expect(s.moved[outside]).toBeNil()
			s.clean()
		end)
	end)
end

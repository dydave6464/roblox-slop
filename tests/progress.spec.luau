-- The progress channel itself, and the reports of the services at the shops and the lab, of the star
-- map and of meditation. The others are checked in the specs of their services.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Rules = require("../src/shared/Rules")

local V = roblox.Vector3

-- The service `name` for one loaded player who stands beside everything. options: studio, offset (the test
-- clock), position(player), spotId (of the chest)
local function setup(name, options)
	options = options or {}
	local w = Fakes.new({ studio = options.studio })
	w.Data.start()
	local handlers = {}
	local spot = {
		IsDescendantOf = function()
			return true
		end,
		GetPivot = function()
			return { Position = V.zero }
		end,
		GetAttribute = function(_self, name)
			return ({ SpotId = options.spotId or "crystal_cave", PlanetId = "crystal" })[name]
		end,
		IsA = function()
			return false
		end,
	}
	local shared: any = { Catalog = Catalog, Explore = Explore, Layout = Layout, MapView = MapView, Rules = Rules }
	shared.WaitForChild = function(_self, key)
		return shared[key]
	end
	local service = w.load(`src/server/{name}.luau`, {
		Siblings = {
			Flight = { position = options.position or function()
				return V.zero
			end },
			Trade = { heldAura = function() end },
			Policy = { randomRestricted = function()
				return true
			end },
		},
		CollectionService = { GetTagged = function()
			return { spot }
		end, HasTag = function(_self, inst)
			return inst == spot
		end },
		ReplicatedStorage = { Shared = shared, WaitForChild = function()
			return shared
		end },
		Remotes = {
			handle = function(remote, f)
				handlers[remote] = function(...)
					w.advance(0.25) -- past the limiter
					return f(...)
				end
			end,
			on = function(remote, f)
				handlers[remote] = f
			end,
			event = function()
				return { FireClient = function() end }
			end,
		},
	}, {
		workspace = { Raycast = function()
			return {}
		end, GetAttribute = function(_self, attribute)
			return if attribute == "TestTimeOffset" then options.offset else nil
		end },
		typeof = function(v)
			return if v == spot then "Instance" else typeof(v)
		end,
		Vector3 = V,
		Enum = roblox.Enum,
		RaycastParams = { new = function()
			return {}
		end },
		Random = { new = function()
			return { NextNumber = function()
				return 0.999
			end }
		end },
	})
	service.start()
	local player = w.join(1)
	w.settle()
	return w, handlers, player, w.Data.get(player), spot
end

local function kinds(w)
	local out = {}
	for _, r in w.progress do
		table.insert(out, r.kind)
	end
	return table.concat(out, " ")
end

return function(t)
	t.describe("Progress", function()
		t.it("tells every listener, with the player, the amount and the details", function()
			local w = Fakes.new()
			local heard = {}
			for i = 1, 2 do
				w.Progress.on(function(...)
					table.insert(heard, { i, ... })
				end)
			end
			local detail = { mineralId = "quartz" }
			w.Progress.record("someone", "mine", 3, detail)
			t.expect(heard).toEqual({ { 1, "someone", "mine", 3, detail }, { 2, "someone", "mine", 3, detail } })
		end)

		t.it("goes on when a listener fails or waits", function()
			local w = Fakes.new()
			local heard = 0
			w.Progress.on(function()
				error("broken listener")
			end)
			w.Progress.on(function()
				w.wait(60)
			end)
			w.Progress.on(function()
				heard += 1
			end)
			local came = false
			w.Progress.record("someone", "ring", 1)
			came = true
			t.expect({ heard, came }).toEqual({ 1, true })
			t.expect(#w.warnings).toBe(1)
			t.expect(string.find(w.warnings[1], "broken listener", 1, true) ~= nil).toBe(true)
			t.expect(#w.errors).toBe(0)
		end)

		t.it("ignores amounts that say nothing", function()
			local w = Fakes.new()
			for _, amount in { 0, -1, 0 / 0, math.huge } do
				w.Progress.record("someone", "sell", amount)
			end
			t.expect(#w.progress).toBe(0)
		end)
	end)

	t.describe("Progress reports", function()
		t.it("a sale with its Coins, and none for an empty backpack", function()
			local w, handlers, player, profile = setup("Merchant")
			handlers.SellAll(player)
			t.expect(#w.progress).toBe(0)
			profile.minerals.quartz = 5
			local gained = handlers.SellAll(player)
			t.expect(gained).toBe(505) -- one entry in the book
			t.expect(w.progress).toEqual({ { player = player, kind = "sell", amount = gained } })
			t.expect(profile.earned).toBe(gained)
		end)

		t.it("a sale answers all its Coins, and what of them the crew has added", function()
			local _, handlers, player, profile = setup("Merchant")
			profile.minerals.quartz = 5
			profile.crewNote = 100
			t.expect({ handlers.SellAll(player) }).toEqual({ 606, 101 })
			t.expect(profile.coins).toBe(606)
		end)

		t.it("a sale answers its own Coins, not those of a reward it brings", function()
			local w, handlers, player, profile = setup("Merchant")
			w.Progress.on(function(_, kind)
				if kind == "sell" then
					Rules.earn(profile, 1000)
				end
			end)
			profile.minerals.quartz = 5
			t.expect(handlers.SellAll(player)).toBe(505)
			t.expect(profile.coins).toBe(1505)
		end)

		t.it("a chest of a planet, the first time and again", function()
			local w, handlers, player, _, chest = setup("Discovery")
			t.expect(handlers.OpenChest(player, chest).first).toBe(true)
			t.expect(select(2, handlers.OpenChest(player, chest))).toBe("cooldown")
			w.advance(Catalog.constants.chestRepeatSeconds)
			t.expect(handlers.OpenChest(player, chest).first).toBe(false)
			local function report(first)
				return { player = player, kind = "chest", amount = 1, detail = { kind = "planet", first = first } }
			end
			t.expect(w.reported("chest")).toEqual({ report(true), report(false) })
		end)

		t.it("the chest of a region once, and says so afterwards", function()
			local w, handlers, player, _, chest = setup("Discovery", { spotId = Layout.planets.crystal.regions[1].key })
			t.expect(handlers.OpenChest(player, chest).first).toBe(true)
			w.advance(Catalog.constants.chestRepeatSeconds)
			t.expect(select(2, handlers.OpenChest(player, chest))).toBe("opened")
			t.expect(#w.reported("chest")).toBe(1)
		end)

		t.it("what is bought, only when it was", function()
			local w, handlers, player, profile = setup("Shop")
			handlers.Buy(player, "pickaxe", "iron")
			handlers.Buy(player, "wing", "mechanical")
			t.expect(#w.progress).toBe(0)
			profile.coins = 1e6
			handlers.Buy(player, "pickaxe", "iron")
			handlers.Buy(player, "upgrade", "backpack")
			handlers.Buy(player, "wing", "mechanical")
			t.expect(w.progress).toEqual({
				{ player = player, kind = "pickaxe", amount = 1, detail = { pickaxe = "iron" } },
				{ player = player, kind = "wing", amount = 1, detail = { wingType = "mechanical", mutation = "normal", how = "shop" } },
			})
		end)

		t.it("evolving, combining and crafting", function()
			local w, handlers, player, profile = setup("Lab")
			profile.coins, profile.materials.golem_core = 1e6, 3
			local wing = Rules.addWing(profile, "mechanical", 0.85) -- shiny
			t.expect(handlers.Evolve(player, "nope")).toBeNil()
			t.expect(#w.progress).toBe(0)
			handlers.Evolve(player, wing.id)
			t.expect(kinds(w)).toBe("evolve wing")
			t.expect(w.progress[1].detail).toEqual({ wingType = "advanced_mechanical", mutation = "shiny", stars = 0 })
			t.expect(w.progress[2].detail).toEqual({ wingType = "advanced_mechanical", mutation = "shiny", how = "evolve" })

			table.clear(w.progress)
			local ids = {}
			for i = 1, 3 do
				ids[i] = Rules.addWing(profile, "shard", 0).id
			end
			handlers.Combine(player, ids, ids[2])
			t.expect(kinds(w)).toBe("combine") -- not a new wing for the book
			t.expect(w.progress[1].detail).toEqual({ wingType = "shard", mutation = "normal", stars = 1 })

			table.clear(w.progress)
			profile.fragments.crystal = Catalog.constants.fragmentsPerCraft
			handlers.Craft(player, "crystal")
			t.expect(kinds(w)).toBe("craft wing")
			t.expect(w.progress[2].detail).toEqual({ wingType = "ancient_shard", mutation = "normal", how = "craft" })
		end)

		t.it("the wing of the star map, once", function()
			local w, handlers, player, profile = setup("MapServer")
			for _, id in Layout.placeOrder do
				profile.places[id] = true
			end
			for _, id in Layout.spotIds do
				profile.discovered[id] = true
			end
			handlers.ClaimMapReward(player, 12)
			w.advance(1)
			handlers.ClaimMapReward(player, 12)
			t.expect(#w.progress).toBe(1)
			t.expect(w.progress[1].detail).toEqual({ wingType = "pathfinder", mutation = "normal", how = "map" })
		end)

		t.it("each full minute of meditation, in the Aura Zone and outside", function()
			local zone = Layout.station.auraZone.center
			for _, at in { V.new(5000, 10, 0), V.new(zone.x, 10, zone.z) } do
				local w, handlers, player = setup("Meditation")
				local parts = {
					HumanoidRootPart = { Position = at, Size = V.new(2, 2, 1), IsA = function()
						return true
					end },
				}
				local fighting: boolean? = nil
				player.Character = {
					Parent = "world",
					FindFirstChild = function(_self, name)
						return parts[name]
					end,
					FindFirstChildOfClass = function()
						return { Health = 100, HipHeight = 2, RigType = roblox.Enum.HumanoidRigType.R15 }
					end,
					SetAttribute = function() end,
					GetAttribute = function(_self, name)
						return if name == "Fighting" then fighting else nil
					end,
				}
				w.advance(1)
				fighting = true
				t.expect(handlers.Meditate(player, true)).toBe(false) -- no income beside a fight
				fighting = nil
				w.advance(2)
				t.expect(handlers.Meditate(player, true)).toBe(true)
				w.advance(58)
				t.expect(#w.progress).toBe(0)
				w.advance(123)
				t.expect(kinds(w)).toBe("meditate meditate meditate")
				t.expect(#w.warnings + #w.errors).toBe(0)
			end
		end)
	end)

	t.describe("Live bonuses", function()
		t.it("reach the client but not the store", function()
			local w = Fakes.new()
			w.Data.start()
			local player = w.join(1)
			w.settle()
			w.Data.get(player).live.friends = 0.2
			w.Data.changed(player)
			w.advance(1)
			t.expect(w.sent[#w.sent].profile.live.friends).toBe(0.2)
			w.spawn(w.Data.saveNow, player)
			w.settle()
			t.expect(w.record(1).profile.coins).toBe(0)
			t.expect(w.record(1).profile.live).toBeNil()
			t.expect(w.Data.get(player).live.friends).toBe(0.2)
			w.leave(player)
			w.advance(5)
			t.expect(w.record(1).profile.live).toBeNil()
			t.expect(w.record(1).lockedBy).toBeNil()
		end)
	end)

	t.describe("Discovery guards", function()
		t.it("go on for everybody else when one player's scan fails, and tell of it once", function()
			local place = Layout.places.crystal.center
			local w = setup("Discovery", { position = function(player)
				if player.UserId == 1 then
					error("no position today")
				end
				return V.new(place.x, place.y, place.z)
			end })
			local good = w.join(2)
			w.advance(10)
			local visits = w.reported("visit")
			t.expect(#visits).toBe(1)
			t.expect(visits[1].player).toBe(good)
			t.expect(visits[1].detail.placeId).toBe("crystal")
			t.expect(#w.warnings).toBe(1)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("keep who opens a chest with the test clock off the leaderboards, in Studio only", function()
			for _, case in { { true, 600, true }, { true, nil, false }, { false, 600, false } } do
				local _, handlers, player, profile, chest = setup("Discovery", { studio = case[1], offset = case[2] })
				t.expect(handlers.OpenChest(player, chest).first).toBe(true)
				t.expect(profile.debugged == true).toBe(case[3])
			end
		end)
	end)
end

local Catalog = require("../src/shared/Catalog")
local EventRules = require("../src/shared/EventRules")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Space = require("../src/shared/Space")

local function flat(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

local function none()
	return false
end

return function(t)
	t.describe("EventRules: which event", function()
		t.it("gives every server its own seed and visit ids that can be saved", function()
			local a = EventRules.seed("0f9b2c1e-1111-4222-8333-944445555666")
			local b = EventRules.seed("0f9b2c1e-1111-4222-8333-944445555667")
			t.expect(a).toBe(EventRules.seed("0f9b2c1e-1111-4222-8333-944445555666"))
			t.expect(a ~= b).toBe(true)
			t.expect(a == math.floor(a) and a >= 0 and a < 1000003).toBe(true)
			t.expect(EventRules.seed("") >= 0).toBe(true)
			local id = EventRules.visitId("0f9b2c1e-1111-4222-8333-944445555666", 1798000000)
			t.expect(#id <= Catalog.nomadVisitIdLength).toBe(true)
			t.expect(id ~= EventRules.visitId("other", 1798000000)).toBe(true)
			t.expect(id ~= EventRules.visitId("0f9b2c1e-1111-4222-8333-944445555666", 1798001800)).toBe(true)
			t.expect(#EventRules.visitId("", 5) > 0).toBe(true)
			t.expect(#EventRules.visitId(string.rep("x", 300), 1798000000) <= Catalog.nomadVisitIdLength).toBe(true)
		end)
		t.it("starts an event once, while enough of it is left", function()
			local event = { kind = "nomad", startsAt = 1000, endsAt = 1300 }
			t.expect(EventRules.due(event, 999, nil)).toBe(false)
			t.expect(EventRules.due(event, 1000, nil)).toBe(true)
			t.expect(EventRules.due(event, 1100, 400)).toBe(true)
			t.expect(EventRules.due(event, 1100, 1000)).toBe(false)
			t.expect(EventRules.due(event, 1290, nil)).toBe(false)
		end)
		t.it("finds the next event of a kind for the test switch", function()
			for _, kind in { "meteor", "nomad" } do
				local event = EventRules.nextOfKind(kind, 1798000000, 42)
				t.expect(event.kind).toBe(kind)
				t.expect(event.endsAt > 1798000000).toBe(true)
			end
			t.expect(EventRules.nextOfKind("comet", 1798000000, 42)).toBeNil()
		end)
		t.it("sends the meteors to Crystal unless somebody has unlocked the planned planet", function()
			local function volcanic(id)
				return id == "volcanic"
			end
			t.expect(EventRules.meteorPlanet("volcanic", none)).toBe("crystal")
			t.expect(EventRules.meteorPlanet("volcanic", volcanic)).toBe("volcanic")
			t.expect(EventRules.meteorPlanet("crystal", none)).toBe("crystal")
			t.expect(EventRules.meteorPlanet("stopped_station", function()
				return true
			end)).toBe("crystal")
		end)
	end)

	t.describe("EventRules: impacts", function()
		t.it("spreads 15 impacts over the shower, each with room for its warning", function()
			local times = EventRules.impactTimes(1000, 1180)
			t.expect(#times).toBe(15)
			t.expect(times[1] - EventRules.WARNING > 1000).toBe(true)
			t.expect(times[15] < 1180).toBe(true)
			for i = 2, 15 do
				t.expect(times[i] - times[i - 1] >= 5).toBe(true)
			end
		end)
		for id, P in Layout.planets do
			t.it("keeps clear of everything on " .. id .. " that must stay safe", function()
				for seed = 1, 60 do
					local rand = Space.generator(seed, 5)
					local taken = {}
					for i = 1, 15 do
						local at = EventRules.pickImpact(id, taken, rand)
						assert(at, `no place for impact {i} of seed {seed}`)
						local reach = EventRules.RADIUS
						t.expect(flat(at, P.pad.pos) >= P.pad.radius + reach).toBe(true)
						t.expect(flat(at, Layout.returnPortal(id).pos) >= reach + 4).toBe(true)
						t.expect(flat(at, P.merchant.pos) >= 8.5 + reach).toBe(true)
						t.expect(flat(at, P.device.pos) >= 12 + reach).toBe(true)
						t.expect(flat(at, P.arena.center) >= P.arena.radius + reach).toBe(true)
						t.expect(flat(at, P.center) <= P.heartRadius - 10).toBe(true)
						for _, spot in P.spots do
							t.expect(flat(at, spot.center) >= 25).toBe(true)
						end
						for _, nodes in P.nodes do
							for _, node in nodes do
								t.expect(flat(at, node) >= 10).toBe(true)
							end
						end
						for _, other in taken do
							t.expect(flat(at, other) >= 14).toBe(true)
						end
						t.expect(at.y).toBe(P.groundY)
						table.insert(taken, at)
					end
				end
			end)
		end
		t.it("takes no place the caller calls blocked and gives up in the end", function()
			local rand = Space.generator(3, 5)
			local calls = 0
			t.expect(EventRules.pickImpact("crystal", {}, rand, function()
				calls += 1
				return true
			end)).toBeNil()
			t.expect(calls > 20).toBe(true)
			t.expect(EventRules.pickImpact("stopped_station", {}, rand)).toBeNil()
			local left = Layout.planets.crystal.center.x
			for _ = 1, 20 do
				local at = EventRules.pickImpact("crystal", {}, rand, function(p)
					return p.x > left
				end)
				t.expect(at.x <= left).toBe(true)
			end
		end)
		t.it("hits within 8 studs on the ground, not those flying over or on the pad", function()
			local P = Layout.planets.crystal
			local at = { x = P.center.x - 60, y = P.groundY, z = P.center.z }
			local function hit(dx, dy, dz)
				return EventRules.hits("crystal", at, { x = at.x + dx, y = at.y + dy, z = at.z + dz })
			end
			t.expect(hit(0, 3, 0)).toBe(true)
			t.expect(hit(7.9, 3, 0)).toBe(true)
			t.expect(hit(6, 3, 6)).toBe(false)
			t.expect(hit(0, 40, 0)).toBe(false)
			t.expect(hit(0, -30, 0)).toBe(false)
			t.expect(hit(0 / 0, 3, 0)).toBe(false)
			-- even for a point that should never be chosen
			local pad = P.pad.pos
			t.expect(EventRules.hits("crystal", pad, { x = pad.x, y = pad.y + 4, z = pad.z })).toBe(false)
		end)
	end)

	t.describe("EventRules: the Nomad's stop", function()
		t.it("lies where players float, also at the edge of the ship", function()
			for seed = 1, 400 do
				local event = EventRules.nextOfKind("nomad", 3600 * seed, seed)
				local at = EventRules.shipPlace(event.pos)
				t.expect(Layout.placeNear(at, 400 + EventRules.SHIP_REACH)).toBeNil()
				t.expect(at.y).toBe(event.pos.y)
				t.expect(flat(at, Layout.station.center) <= 5400 * Layout.SPACE_SCALE + 1).toBe(true)
			end
			local open = { x = 1800, y = 500, z = 0 }
			t.expect(EventRules.shipPlace(open)).toEqual(open)
			local crystal = Layout.places.crystal.center
			t.expect(Layout.placeNear(EventRules.shipPlace(crystal), 400 + EventRules.SHIP_REACH)).toBeNil()
		end)
	end)

	t.describe("EventRules: the offer's window", function()
		local function offerOf(id)
			for seed = 0, 200 do
				local offer = Explore.nomadStock(seed)
				if offer.id == id then
					return offer
				end
			end
			error("no offer " .. id)
		end
		t.it("can be bought with enough in the right purse", function()
			local p = Profile.new()
			p.coins = 10e6
			local view = EventRules.offerView(p, offerOf("crystal_fragment"), "v", false)
			t.expect(view.canBuy).toBe(true)
			t.expect(view.problem).toBeNil()
			p.coins, p.auraPoints = 1e30, 299
			view = EventRules.offerView(p, offerOf("golem_core"), "v", false)
			t.expect(view.canBuy).toBe(false)
			t.expect(view.problem).toBe("You need 1 more Aura points.")
		end)
		t.it("says why it cannot be bought, as the server would", function()
			local p = Profile.new()
			local offer = offerOf("fire")
			t.expect(EventRules.offerView(nil, offer, "v", false).canBuy).toBe(false)
			p.auraPoints = 5000
			t.expect(EventRules.offerView(p, offer, "v", false).canBuy).toBe(true)
			for i = #p.wings + 1, Catalog.constants.wingLimit do
				p.wings[i] = { id = "x" .. i, wingType = "starter", mutation = "normal", stars = 0 }
			end
			local view = EventRules.offerView(p, offer, "v", false)
			t.expect(view.canBuy).toBe(false)
			t.expect(view.problem).toBe("Your wing storage is full.")
			t.expect({ Explore.nomadBuy(p, offer, "v", 0) }).toEqual({ false, "inventory_full" })
			p.nomadVisits = { "v" }
			view = EventRules.offerView(p, offer, "v", false)
			t.expect(view.bought).toBe(true)
			t.expect(view.canBuy).toBe(false)
			t.expect(EventRules.offerView(p, offerOf("golem_core"), "w", false).canBuy).toBe(true)
		end)
		t.it("tells the odds of the mutation, and the fixed one where luck may not be sold", function()
			local offer = offerOf("crystal_wings")
			local p = Profile.new()
			local open = EventRules.offerView(p, offer, "v", false).what
			t.expect(string.find(open, "Shiny 60%%, Charged 25%%, Celestial 12.5%%, Corrupted 2.5%%") ~= nil).toBe(true)
			t.expect(EventRules.offerView(p, offer, "v", true).what).toBe("Always Shiny.")
		end)
		t.it("says in short what a crafted wing's mutation will be, in the two lines there are", function()
			for _, id in { "crystal_fragment", "volcanic_fragment" } do
				for _, fixed in { false, true } do
					local text = EventRules.offerView(Profile.new(), offerOf(id), "v", fixed).what
					t.expect(string.find(text, if fixed then "always Normal" else "20% mutated", 1, true) ~= nil).toBe(true)
					t.expect(#text <= 70).toBe(true) -- 37 characters a line on a phone
				end
			end
		end)
		t.it("has a sentence for every reason", function()
			for _, reason in { "gone", "too_far", "no_profile", "already", "not_enough", "inventory_full", "unknown", "error" } do
				t.expect(#EventRules.reasonText(reason) > 5).toBe(true)
			end
			t.expect(#EventRules.reasonText(nil) > 5).toBe(true)
		end)
	end)
end

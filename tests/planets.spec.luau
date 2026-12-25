-- What a planet needs to be whole: every list that goes by planet, guardian, mineral or wing has its
-- entry, so that a new planet cannot be left half done. Then what only the Frozen Planet has.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")
local World = require("./helpers/world")

local Assets = require("../src/shared/Assets")
local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local Families = require("../src/shared/Families")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local PlanetLooks = require("../src/shared/PlanetLooks")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local SoundRules = require("../src/shared/SoundRules")

local V3 = roblox.Vector3

return function(t)
	local w = World.build()
	local attackSource = fs.readFile("src/server/BossAttacks.luau")
	local guardianSource = fs.readFile("src/server/GuardianModels.luau")

	for id in Layout.planets do
		t.describe(`The {id} planet`, function()
			local planet = Catalog.planets[id]
			local boss = planet and Catalog.bosses[planet.boss]

			t.it("has its numbers, its minerals and a look for each", function()
				t.expect(planet.name).toBe(Layout.places[id].name)
				for tier, mineralId in planet.minerals do
					local mineral = Catalog.minerals[mineralId]
					t.expect({ mineral.planet, mineral.tier }).toEqual({ id, tier })
					local look = PlanetLooks.minerals[mineralId]
					t.expect(look ~= nil).toBe(true)
					t.expect(look.meteor ~= nil).toBe(tier == "special")
				end
				local own = PlanetLooks.minerals[planet.outland]
				t.expect(own ~= nil and own.meteor == nil).toBe(true)
				t.expect((if own.shape then own.size[2] / 2 else math.sqrt(own.size[1] ^ 2 + own.size[3] ^ 2) / 2) <= 4).toBe(true) -- the room Outlands leaves
				t.expect(PlanetLooks.planets[id] ~= nil).toBe(true)
				t.expect(fs.isFile(`src/server/{PlanetLooks.planets[id].decor}.luau`)).toBe(true)
			end)

			t.it("keeps its ore within the room the layout leaves it", function()
				for tier, mineralId in planet.minerals do
					local look = PlanetLooks.minerals[mineralId]
					local x, y, z = table.unpack(look.size)
					-- half of what it covers on the ground: a cylinder stands on its end
					local half = if look.shape == "Cylinder" then y / 2 elseif look.shape == "Ball" then x / 2 else math.sqrt(x * x + z * z) / 2
					t.expect(half <= Layout.nodeRadius[tier] + 0.35).toBe(true) -- a wedge is empty at its corners
				end
			end)

			t.it("turns the chest of each hidden spot to the way in", function()
				for spotId, spot in Layout.planets[id].spots do
					local chest = w.root:FindFirstChild(id):FindFirstChild("Spot_" .. spotId, true):FindFirstChild("Chest")
					local front = chest.PrimaryPart.CFrame.LookVector
					t.expect({ spotId, front.X * spot.look.x + front.Z * spot.look.z > 0.999 }).toEqual({ spotId, true })
				end
			end)

			t.it("has a guardian with a body, attacks and four drops", function()
				t.expect(boss.planet).toBe(id)
				t.expect(Catalog.materials[boss.material] ~= nil).toBe(true)
				t.expect(string.find(guardianSource, "\n\t" .. planet.boss .. " = { build", 1, true) ~= nil).toBe(true)
				t.expect(#boss.attacks >= 2).toBe(true)
				for _, kind in boss.attacks do
					t.expect(string.find(attackSource, `\n\t{kind} = `, 1, true) ~= nil).toBe(true)
					t.expect(BossRig.attack(kind, 0, Catalog.constants.telegraphSeconds) ~= nil).toBe(true)
				end
				local rarities = {}
				for i, drop in boss.drops do
					rarities[i] = drop.rarity
					t.expect(Catalog.wings[drop.wing].rarity).toBe(drop.rarity)
					t.expect(Catalog.wings[drop.wing].source).toBe("boss")
				end
				t.expect(rarities).toEqual({ "common", "rare", "legendary", "mythical" })
				t.expect(Catalog.wings[planet.ancientWing].source).toBe("craft")
			end)

			t.it("has music and is sold nothing for Robux by the Nomad", function()
				t.expect(Assets.sounds[SoundRules.tracks[id]] ~= nil).toBe(true)
				for _, offer in planet.nomad.wings do
					t.expect(Catalog.wings[offer.wingType].source == "boss" or Catalog.wings[offer.wingType].source == "shop").toBe(true)
				end
			end)
		end)
	end

	t.describe("The wings of a planet", function()
		-- what its guardian drops, its Ancient Wing and what its Nomad sells, with what those evolve into
		local function wingsOf(id)
			local planet, found = Catalog.planets[id], {}
			local function add(wingType)
				found[wingType] = true
				if Catalog.evolutions[wingType] then
					found[Catalog.evolutions[wingType].to] = true
				end
			end
			for _, drop in Catalog.bosses[planet.boss].drops do
				add(drop.wing)
			end
			add(planet.ancientWing)
			for _, offer in planet.nomad.wings do
				add(offer.wingType)
			end
			return found
		end

		t.it("are found from the planet, and each belongs to one planet only", function()
			local owner = {}
			for id in Layout.planets do
				for wingType in wingsOf(id) do
					t.expect(Catalog.wings[wingType] ~= nil).toBe(true)
					t.expect(`{wingType} {owner[wingType] or id}`).toBe(`{wingType} {id}`)
					owner[wingType] = id
				end
			end
			for wingType, wing in Catalog.wings do
				if wing.source == "boss" or wing.source == "craft" then
					t.expect(`{wingType} {owner[wingType] ~= nil}`).toBe(`{wingType} true`)
				end
			end
		end)

		local function sixOf(id)
			local list, best = {}, nil
			for wingType in wingsOf(id) do
				table.insert(list, wingType)
				if not best or Catalog.wings[wingType].coinMult > Catalog.wings[best].coinMult then
					best = wingType
				end
			end
			table.sort(list)
			return list, best
		end
		t.it("are six on each of the later planets, the mythical one the best", function()
			local list, best = sixOf("frozen")
			t.expect(list).toEqual({ "absolute_zero", "ancient_frost", "aurora", "frost", "frozen", "glacier" })
			t.expect(best).toBe("aurora")
			list, best = sixOf("toxic")
			t.expect(list).toEqual({ "ancient_toxic", "blight", "hydra", "pandemic", "spore", "venom" })
			t.expect(best).toBe("hydra")
			list, best = sixOf("celestial")
			t.expect(list).toEqual({ "ancient_star", "comet", "eclipse", "seraph", "starlight", "supernova" })
			t.expect(best).toBe("seraph")
		end)
	end)

	t.describe("Every wing", function()
		local looks = Client.load("src/client/WingLooks.luau", { services = {} })
		t.it("has a look of its own, and the gun of its style", function()
			for wingType in Catalog.wings do
				t.expect(if looks.of(wingType) == looks.of("starter") then wingType else "starter").toBe("starter")
				t.expect(`{wingType} {GunRules.STYLES[wingType]}`).toBe(`{wingType} {looks.of(wingType).style}`)
			end
		end)
	end)

	t.describe("The Frozen Planet", function()
		local P = Layout.planets.frozen
		local region = w.root:FindFirstChild("frozen")
		local decor = region.Decor

		t.it("is reached, paid for and mined like the others", function()
			local p = Profile.new()
			t.expect(Explore.portalState(p, "frozen")).toBe("locked")
			p.coins = Catalog.planets.frozen.unlockCost
			t.expect({ Explore.unlockFromMap(p, "frozen") }).toEqual({ false, "not_discovered" })
			t.expect(Explore.reachedPlanet(Layout.places.frozen.center)).toBe("frozen")
			Explore.discover(p, "frozen")
			t.expect(Explore.unlockFromMap(p, "frozen")).toBe(true)
			t.expect(p.coins).toBe(0)
			t.expect(Explore.portalState(p, "frozen")).toBe("open")
			t.expect(Explore.highestPlanet(p)).toBe("frozen")
		end)

		t.it("evolves its rare wing into Absolute Zero", function()
			local p = Profile.new()
			local wing = Rules.addWing(p, "frozen", 0)
			p.materials.frozen_heart = 5
			p.minerals.ancient_robot_part = 20
			t.expect((Rules.evolve(p, wing.id))).toBeTruthy()
			t.expect(wing.wingType).toBe("absolute_zero")
			t.expect(Catalog.wings.absolute_zero.name).toBe("Absolute Zero Wings")
		end)

		t.it("has a lake one can walk on under the whole mining field", function()
			local discs = {}
			for _, inst in decor:GetChildren() do
				if inst.Name == "Lake" then
					t.expect(inst.CanCollide).toBe(true)
					local top = inst.CFrame.Position.Y + inst.Size.X / 2 - P.groundY
					-- a step nobody notices, and no obstacle for a meteor (Events looks from 0.6 up)
					t.expect(top > 0.3 and top < 0.55).toBe(true)
					t.expect(inst.CustomPhysicalProperties.Friction >= 0.3).toBe(true) -- nobody slides while mining
					table.insert(discs, inst)
				end
			end
			t.expect(#discs >= 1).toBe(true)
			local wet, all = 0, 0
			for _, list in P.nodes do
				for _, node in list do
					all += 1
					for _, disc in discs do
						if (V3.new(node.x, 0, node.z) - V3.new(disc.CFrame.Position.X, 0, disc.CFrame.Position.Z)).Magnitude < disc.Size.Y / 2 then
							wet += 1
							break
						end
					end
				end
			end
			t.expect(wet / all > 0.95).toBe(true)
		end)

		t.it("puts nothing solid where people walk, mine or fight", function()
			local mark = P.landmark
			for _, inst in decor:GetChildren() do
				if not inst:IsA("BasePart") or not inst.CanCollide or inst.Name == "Lake" then
					continue
				end
				for _, at in World.placesOf(inst) do
					local fromMark = math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
					local ok = fromMark <= mark.radius + 4 or Layout.isClear("frozen", at.X, at.Z, -1)
					t.expect(if ok then "free" else `{inst.Name} {inst.Size} at {at.X - P.center.x}, {at.Z - P.center.z}`).toBe("free")
					t.expect((V3.new(at.X, 0, at.Z) - V3.new(P.center.x, 0, P.center.z)).Magnitude < P.heartRadius).toBe(true)
				end
			end
		end)

		t.it("has the giant robot, snow in the air and an aurora", function()
			local snow, curtains, lamps, highest = 0, 0, 0, 0
			for _, inst in decor:GetDescendants() do
				snow += if inst:IsA("ParticleEmitter") then 1 else 0
				curtains += if inst:IsA("Beam") then 1 else 0
				lamps += if inst:IsA("PointLight") then 1 else 0
				if inst.Name == "Arm" then
					for _, at in World.placesOf(inst) do
						highest = math.max(highest, at.Y - P.groundY)
					end
				end
			end
			t.expect(snow >= 3 and curtains >= 3).toBe(true)
			t.expect(lamps <= 12).toBe(true)
			t.expect(highest >= 50).toBe(true) -- its raised hand shows over the glaciers
		end)
	end)

	t.describe("The Toxic Planet", function()
		local P = Layout.planets.toxic
		local region = w.root:FindFirstChild("toxic")
		local decor = region.Decor

		t.it("costs 1.2Sx and is reached, paid for and mined like the others", function()
			local p = Profile.new()
			t.expect(Catalog.planets.toxic.unlockCost).toBe(1.2e21)
			t.expect(Explore.portalState(p, "toxic")).toBe("locked")
			p.coins = Catalog.planets.toxic.unlockCost
			t.expect({ Explore.unlockFromMap(p, "toxic") }).toEqual({ false, "not_discovered" })
			t.expect(Explore.reachedPlanet(Layout.places.toxic.center)).toBe("toxic")
			Explore.discover(p, "toxic")
			t.expect(Explore.unlockFromMap(p, "toxic")).toBe(true)
			t.expect(p.coins).toBe(0)
			t.expect(Explore.portalState(p, "toxic")).toBe("open")
			t.expect(Explore.highestPlanet(p)).toBe("toxic")
		end)

		t.it("evolves its rare wing into Pandemic", function()
			local p = Profile.new()
			local wing = Rules.addWing(p, "venom", 0)
			p.materials.hydra_fang = 5
			p.minerals.mutated_energy_stone = 20
			t.expect((Rules.evolve(p, wing.id))).toBeTruthy()
			t.expect(wing.wingType).toBe("pandemic")
			t.expect(Catalog.wings.pandemic.name).toBe("Pandemic Wings")
		end)

		t.it("brings the weather of its family", function()
			t.expect(table.find(Families.built(), "toxic") ~= nil).toBe(true)
		end)

		t.it("has murky water over most of the mining field, through which one wades", function()
			local waters = {}
			for _, inst in decor:GetChildren() do
				if inst.Name == "Water" then
					t.expect(inst.CanCollide).toBe(false)
					local top = inst.CFrame.Position.Y + inst.Size.X / 2 - P.groundY
					-- above the ground's patches (0.38), below the circles of a Meteor Shower
					t.expect(top > 0.38 and top < 0.55).toBe(true)
					table.insert(waters, inst)
				end
			end
			local wet, all = 0, 0
			for _, list in P.nodes do
				for _, node in list do
					all += 1
					for _, disc in waters do
						if (V3.new(node.x, 0, node.z) - V3.new(disc.CFrame.Position.X, 0, disc.CFrame.Position.Z)).Magnitude < disc.Size.Y / 2 then
							wet += 1
							break
						end
					end
				end
			end
			t.expect(wet / all > 0.6).toBe(true)
		end)

		t.it("has glowing pools off the paths, into which no meteor falls", function()
			local pools = 0
			for _, inst in decor:GetChildren() do
				if table.find(w.tagsOf[inst] or {}, "LavaPool") then
					pools += 1
					local at = inst.CFrame.Position
					t.expect(inst.CanCollide).toBe(false)
					t.expect(Layout.isClear("toxic", at.X, at.Z, inst.Size.Y / 2)).toBe(true)
				end
			end
			t.expect(pools >= 5).toBe(true)
		end)

		t.it("puts nothing solid where people walk, mine or fight, and nothing over the rim", function()
			local mark = P.landmark
			for _, inst in decor:GetChildren() do
				if not inst:IsA("BasePart") or not inst.CanCollide then
					continue
				end
				for _, at in World.placesOf(inst) do
					t.expect((V3.new(at.X, 0, at.Z) - V3.new(P.center.x, 0, P.center.z)).Magnitude < P.heartRadius).toBe(true)
					if at.Y > P.groundY + 14 then
						continue -- the caps are high enough to walk under
					end
					local fromMark = math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
					local ok = fromMark <= mark.radius + 4 or Layout.isClear("toxic", at.X, at.Z, -1)
					t.expect(if ok then "free" else `{inst.Name} {inst.Size} at {at.X - P.center.x}, {at.Z - P.center.z}`).toBe("free")
				end
			end
		end)

		t.it("has giant mushrooms, one far above the others, fog and spores", function()
			local fog, spores, lamps, caps, highest = 0, 0, 0, 0, 0
			for _, inst in decor:GetDescendants() do
				if inst:IsA("ParticleEmitter") then
					if inst.Name == "Fog" then
						fog += 1
						t.expect(inst.Rate * inst.Lifetime.Max <= 24).toBe(true) -- they are large: a phone fills its screen with them
					else
						spores += 1
					end
				end
				lamps += if inst:IsA("PointLight") then 1 else 0
				if inst.Name == "Cap" then
					caps += 1
					for _, at in World.placesOf(inst) do
						highest = math.max(highest, at.Y - P.groundY)
					end
				end
			end
			t.expect(fog >= 3 and spores >= 3).toBe(true)
			t.expect(caps >= 12).toBe(true)
			t.expect(highest >= 60).toBe(true)
			t.expect(lamps <= 12).toBe(true)
		end)

		t.it("has no more parts than the Volcanic Planet", function() -- its heartland; world.spec counts the regions
			local outlands = region:FindFirstChild("Outlands")
			t.expect(World.partCount(region) - (if outlands then World.partCount(outlands) else 0) <= 974).toBe(true)
		end)
	end)

	t.describe("The Celestial Planet", function()
		local P = Layout.planets.celestial
		local region = w.root:FindFirstChild("celestial")
		local decor = region.Decor

		t.it("costs 110Sp and is reached, paid for and mined like the others", function()
			local p = Profile.new()
			t.expect(Catalog.planets.celestial.unlockCost).toBe(110e24)
			t.expect(Explore.portalState(p, "celestial")).toBe("locked")
			p.coins = Catalog.planets.celestial.unlockCost
			t.expect({ Explore.unlockFromMap(p, "celestial") }).toEqual({ false, "not_discovered" })
			t.expect(Explore.reachedPlanet(Layout.places.celestial.center)).toBe("celestial")
			Explore.discover(p, "celestial")
			t.expect(Explore.unlockFromMap(p, "celestial")).toBe(true)
			t.expect(p.coins).toBe(0)
			t.expect(Explore.portalState(p, "celestial")).toBe("open")
			t.expect(Explore.highestPlanet(p)).toBe("celestial")
		end)

		t.it("evolves its rare wing into Supernova", function()
			local p = Profile.new()
			local wing = Rules.addWing(p, "starlight", 0)
			p.materials.wardens_light = 5
			p.minerals.meteor_fragment = 20
			t.expect((Rules.evolve(p, wing.id))).toBeTruthy()
			t.expect(wing.wingType).toBe("supernova")
			t.expect(Catalog.wings.supernova.name).toBe("Supernova Wings")
		end)

		t.it("brings the weather of its family, the last of all", function()
			t.expect(Families.built()).toEqual(Families.order)
		end)

		t.it("has a mirror one can walk on under the whole mining field", function()
			local mirror = decor:FindFirstChild("Mirror")
			t.expect(mirror.CanCollide).toBe(true)
			local top = mirror.CFrame.Position.Y + mirror.Size.X / 2 - P.groundY
			t.expect(top > 0.38 and top < 0.55).toBe(true) -- above the ground's patches, below a meteor's circle
			t.expect(mirror.CustomPhysicalProperties.Friction >= 0.3).toBe(true)
			for _, list in P.nodes do
				for _, node in list do
					local at = mirror.CFrame.Position
					t.expect((V3.new(node.x, 0, node.z) - V3.new(at.X, 0, at.Z)).Magnitude < mirror.Size.Y / 2).toBe(true)
				end
			end
		end)

		t.it("puts nothing solid where people walk, mine or fight, and nothing over the rim", function()
			local mark = P.landmark
			for _, inst in decor:GetChildren() do
				if not inst:IsA("BasePart") or not inst.CanCollide or inst.Name == "Mirror" then
					continue
				end
				for _, at in World.placesOf(inst) do
					local fromMark = math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
					local ok = fromMark <= mark.radius + 4 or Layout.isClear("celestial", at.X, at.Z, -1)
					t.expect(if ok then "free" else `{inst.Name} {inst.Size} at {at.X - P.center.x}, {at.Z - P.center.z}`).toBe("free")
					t.expect((V3.new(at.X, 0, at.Z) - V3.new(P.center.x, 0, P.center.z)).Magnitude < P.heartRadius).toBe(true)
				end
			end
		end)

		t.it("has the orrery, falling stars and two comets", function()
			local rings, stars, tails, lamps, highest = 0, 0, 0, 0, 0
			for _, inst in decor:GetDescendants() do
				stars += if inst:IsA("ParticleEmitter") then 1 else 0
				tails += if inst:IsA("Beam") then 1 else 0
				lamps += if inst:IsA("PointLight") then 1 else 0
				if inst.Name == "Ring" then
					rings += 1
					for _, at in World.placesOf(inst) do
						highest = math.max(highest, at.Y - P.groundY)
					end
				end
			end
			t.expect(rings == 3 and stars >= 3).toBe(true)
			t.expect(tails).toBe(2)
			t.expect(highest >= 55).toBe(true) -- it shows over the columns
			t.expect(lamps <= 12).toBe(true)
		end)
	end)
end

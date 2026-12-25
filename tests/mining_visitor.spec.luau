-- Nodes that pay by visitor (attribute ByVisitor), in src/server/Mining.luau as it is.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local MineRules = require("../src/shared/MineRules")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local V = roblox.Vector3

local function setup(given, studio, chance, kind)
	local w = Fakes.new({ studio = studio })
	local s = { profiles = {}, at = {}, results = {}, health = {}, notices = {}, w = w }
	local attributes = given or { ByVisitor = true, Hidden = true }
	s.attributes = attributes
	s.node = {
		Size = V.new(4, 10, 4),
		CFrame = roblox.CFrame.new(),
		Destroying = { Connect = function() end },
		IsA = function(_, class)
			return class == "BasePart"
		end,
		IsDescendantOf = function()
			return true
		end,
		GetDescendants = function()
			return {}
		end,
		FindFirstChild = function() end,
		GetAttribute = function(_, name)
			return attributes[name]
		end,
		SetAttribute = function(_, name, value)
			attributes[name] = value
		end,
	}
	local hit
	local Mining = w.load("src/server/Mining.luau", {
		CollectionService = {
			HasTag = function(_, _, tag)
				return tag == (kind or "OreNode")
			end,
			GetTagged = function()
				return {}
			end,
			GetInstanceAddedSignal = function()
				return { Connect = function() end }
			end,
		},
		ReplicatedStorage = { Shared = { Catalog = Catalog, Rules = Rules, MineRules = MineRules, PickaxeLooks = PickaxeLooks } },
	}, {
		workspace = { GetAttribute = function(_, name)
			return if name == "TestFragmentChance" then chance else nil
		end, GetServerTimeNow = function()
			return w.now
		end },
		CFrame = roblox.CFrame,
		typeof = function()
			return "Instance"
		end,
		Vector3 = V,
		Random = { new = function()
			return { NextNumber = function()
				return 0.99
			end }
		end },
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		script = {
			Parent = {
				Data = {
					get = function(player)
						return s.profiles[player]
					end,
					changed = function() end,
					onLoaded = function() end,
					onChanged = function() end,
				},
				Remotes = {
					on = function(_, f)
						hit = f
					end,
					event = function(name)
						return { FireClient = function(_, player, ...)
							if name == "MineResult" then
								table.insert(s.results, { player = player, result = ... })
							elseif name == "MineHealth" then
								table.insert(s.health, { player, ... })
							elseif name == "Notify" then
								table.insert(s.notices, { player, ... })
							end
						end }
					end,
				},
				Flight = { position = function(player)
					return s.at[player]
				end },
			},
		},
	}, { "gripFrames" })
	Mining.start()
	s.Mining = Mining
	function s.join(volcanic, pickaxe)
		local shown = {}
		local player = { shown = shown, Character = {
			FindFirstChildOfClass = function() end,
			SetAttribute = function(_, name, value)
				shown[name] = value
			end,
			GetAttribute = function(_, name)
				return shown[name]
			end,
		} }
		local profile = Profile.new()
		profile.unlocked.volcanic = volcanic or nil
		profile.pickaxe = pickaxe
		s.profiles[player], s.at[player] = profile, V.new(0, 0, 0)
		return player, profile
	end
	function s.hit(player, times)
		for _ = 1, times or 1 do
			w.advance(0.5)
			hit(player, s.node)
		end
	end
	return s
end

-- hits of a pickaxe that break a mineral
local function hits(mineralId, pickaxe)
	return math.ceil(Catalog.minerals[mineralId].health / Catalog.pickaxes[pickaxe].power)
end

return function(t)
	t.describe("Mining a node that pays by visitor", function()
		t.it("pays the special mineral of the highest planet the visitor has", function()
			local s = setup()
			local player, profile = s.join(false, "steel")
			s.hit(player, hits("glowing_crystal", "steel") - 1)
			t.expect(#s.results).toBe(0)
			s.hit(player)
			t.expect(profile.minerals.glowing_crystal).toBe(3)
			t.expect(profile.minerals.lava_mineral).toBeNil()
			t.expect(s.results[1].result.mineralId).toBe("glowing_crystal")
			t.expect(s.results[1].result.planetId).toBe("crystal")
			t.expect(s.w.progress).toEqual({ { player = player, kind = "mine", amount = 3, detail = { mineralId = "glowing_crystal", planetId = "crystal" } } })
		end)
		t.it("reports an Energy Crystal as one, not as a mineral", function()
			local s = setup({ PlanetId = "crystal" }, nil, nil, "EnergyNode")
			local player, profile = s.join(false, "steel")
			s.hit(player, 40)
			t.expect(profile.energy.crystal).toBe(1)
			t.expect(s.w.progress).toEqual({ { player = player, kind = "energy", amount = 1, detail = { planetId = "crystal" } } })
		end)
		t.it("asks the volcanic health from a volcanic visitor", function()
			local s = setup()
			local player, profile = s.join(true, "magma_drill")
			s.hit(player, hits("lava_mineral", "magma_drill") - 1)
			t.expect(#s.results).toBe(0)
			s.hit(player)
			t.expect(profile.minerals.lava_mineral).toBe(8)
		end)
		t.it("counts each visitor's own work", function()
			local s = setup()
			local low, lowProfile = s.join(false, "steel")
			local high, highProfile = s.join(true, "rusty")
			s.hit(low, hits("glowing_crystal", "steel") - 1)
			s.hit(high) -- a rusty pickaxe does not finish the other's node
			t.expect(#s.results).toBe(0)
			t.expect(highProfile.minerals.lava_mineral).toBeNil()
			s.hit(low)
			t.expect(lowProfile.minerals.glowing_crystal).toBe(3)
			-- broken for both, until it is back
			s.hit(high)
			t.expect(#s.results).toBe(1)
		end)
		t.it("uses up only the breaker's work: both finish", function()
			local s = setup()
			local low, lowProfile = s.join(false, "steel")
			local high, highProfile = s.join(true, "plasma")
			lowProfile.upgrades.backpack = 2
			for _ = 1, hits("lava_mineral", "plasma") + 5 do
				s.hit(high)
				s.hit(low)
				if s.attributes.Depleted then
					s.w.advance(61)
				end
			end
			t.expect(highProfile.minerals.lava_mineral).toBe(5)
			t.expect(lowProfile.minerals.glowing_crystal >= 4 * 3).toBe(true)
			-- the breaker starts from the full health again
			local before = #s.results
			s.w.advance(61)
			s.hit(high, 5)
			t.expect(#s.results).toBe(before)
		end)
		t.it("takes the tier and the respawn time from the node", function()
			local s = setup({ ByVisitor = "uncommon", Respawn = 200 })
			local player, profile = s.join(true, "star_forge")
			s.hit(player, 2)
			t.expect(profile.minerals.obsidian).toBe(15)
			s.w.advance(100)
			t.expect(s.attributes.Depleted).toBe(true)
			s.w.advance(100)
			t.expect(s.attributes.Depleted).toBe(false)
		end)
		t.it("says when a mined node is back", function()
			local s = setup({ ByVisitor = "uncommon", Respawn = 200 })
			local player = s.join(false, "steel")
			s.hit(player)
			t.expect({ s.Mining.nodeHealth(s.node) }).toEqual({ 1 })
			s.hit(player, hits("amethyst", "steel") - 1)
			t.expect({ s.Mining.nodeHealth(s.node) }).toEqual({ 0, s.w.now + 200 })
			s.w.advance(200)
			t.expect({ s.Mining.nodeHealth(s.node) }).toEqual({ 1 })
		end)
		t.it("ignores a tier that does not exist", function()
			local s = setup({ ByVisitor = "best" })
			s.hit((s.join(true, "star_forge")), 5)
			t.expect(#s.results).toBe(0)
		end)
		t.it("keeps the range and cooldown checks", function()
			local s = setup()
			local player = s.join(false, "star_forge")
			s.at[player] = V.new(40, 0, 0)
			s.hit(player, 3)
			t.expect(#s.results).toBe(0)
		end)
	end)

	t.describe("How much is left of a node", function()
		t.it("is told to its visitor alone after each hit, until it breaks", function()
			local s = setup({ ByVisitor = "uncommon" })
			local a, b = s.join(false, "steel"), s.join(false, "iron")
			s.hit(a)
			s.hit(b)
			s.hit(a)
			t.expect(s.health).toEqual({ { a, s.node, 210 / 350 }, { b, s.node, 330 / 350 }, { a, s.node, 70 / 350 } })
			s.hit(a)
			t.expect(#s.health).toBe(3)
			t.expect(#s.results).toBe(1)
			t.expect(s.attributes.HealthFraction).toBe(0)
		end)
		t.it("is an attribute of an ordinary node, and no message", function()
			local s = setup({ MineralId = "amethyst", PlanetId = "crystal" })
			s.hit((s.join(false, "iron")))
			t.expect(s.health).toEqual({})
			t.expect(s.attributes.HealthFraction).toBeCloseTo(330 / 350, 1e-9)
		end)
	end)

	t.describe("What mining tells", function()
		t.it("once, that a mineral for the evolutions is kept", function()
			local s = setup({ MineralId = "glowing_crystal", PlanetId = "crystal" })
			local player, profile = s.join(false, "star_forge")
			s.hit(player)
			t.expect(s.notices).toEqual({ { player, "\"Sell all\" keeps 20 Glowing Crystal to evolve wings" } })
			t.expect(profile.locks).toEqual({ glowing_crystal = "auto" })
			s.w.advance(61)
			profile.minerals = {}
			s.hit(player)
			t.expect(#s.results).toBe(2)
			t.expect(#s.notices).toBe(1)
		end)
		t.it("nothing of a mineral that is only for selling", function()
			local s = setup({ MineralId = "amethyst", PlanetId = "crystal" })
			local player, profile = s.join(false, "star_forge")
			s.hit(player)
			t.expect(#s.results).toBe(1)
			t.expect(s.notices).toEqual({})
			t.expect(profile.locks).toEqual({})
		end)
		t.it("where to go with a full backpack, and when locked minerals fill it", function()
			for _, case in {
				{ { quartz = 20 }, "Backpack full. Sell at the Merchant" },
				{ { quartz = 6, glowing_crystal = 14 }, "Backpack full. Sell at the Merchant" },
				{ { quartz = 5, glowing_crystal = 15 }, "Backpack full. Get a bigger one at the Upgrade Shop or sell what you keep" },
				{ { glowing_crystal = Catalog.backpack.levels[#Catalog.backpack.levels].capacity }, "Backpack full. Sell what you keep at the Merchant", #Catalog.backpack.levels, true },
			} do
				local s = setup({ MineralId = "quartz", PlanetId = "crystal" })
				local player, profile = s.join(false, "rusty")
				profile.minerals, profile.upgrades.backpack = case[1], case[3] or 0
				profile.locks.glowing_crystal = case[4]
				s.hit(player, 3)
				t.expect(s.notices).toEqual({ { player, case[2], "bad" } })
			end
		end)
	end)

	t.describe("What the others see of a hit", function()
		t.it("is its time and its spot, of accepted hits only", function()
			local s = setup()
			local player = s.join(false, "rusty")
			s.at[player] = V.new(9.3, 1.2, 0)
			s.hit(player)
			local first = player.shown.MineAt
			t.expect(first).toBe(s.w.now)
			t.expect(player.shown.MineSpot).toBe(V.new(2, 1, 0))
			-- too soon, then too far
			s.w.advance(-0.4)
			s.hit(player)
			t.expect(player.shown.MineAt).toBe(first)
			s.at[player] = V.new(40, 0, 0)
			s.hit(player, 3)
			t.expect(player.shown.MineAt).toBe(first)
		end)
	end)

	t.describe("A hit in a fight", function()
		t.it("does nothing until the fight is over", function()
			local s = setup({ MineralId = "amethyst", PlanetId = "crystal" })
			local player, profile = s.join(false, "star_forge")
			player.shown.Fighting = "crystal"
			s.hit(player, 3)
			t.expect(#s.results).toBe(0)
			t.expect(player.shown.MineAt).toBeNil()
			t.expect(s.attributes.HealthFraction).toBeNil()
			player.shown.Fighting = nil
			s.hit(player)
			t.expect(profile.minerals.amethyst ~= nil).toBe(true)
		end)
	end)

	t.describe("The grip of the pickaxe", function()
		local function hand(name, place)
			return { Name = name, FindFirstChild = function()
				return place and { IsA = function()
					return true
				end, CFrame = roblox.CFrame.new(place) }
			end }
		end
		t.it("carries it level, the head in front, at the hand's own grip", function()
			local grip = setup().Mining.inside.gripFrames
			for _, case in {
				{ hand("RightHand", V.new(-0.05, -0.05, -0.06)), V.new(-0.05, -0.05, -0.06) },
				{ hand("RightHand"), V.new(0, -0.15, 0) },
				{ hand("Right Arm"), V.new(0, -1, 0) },
			} do
				local c0, c1 = grip(case[1], { Size = V.new(0.3, 0.6, 0.3) })
				t.expect((c0.Position - case[2]).Magnitude < 1e-5).toBe(true)
				t.expect(c0.UpVector.Z < -0.95 and c0.UpVector.Y > 0).toBe(true)
				t.expect(c1 == roblox.CFrame.new()).toBe(true)
			end
			-- our own haft is held below its middle, as the store's tools are
			local _, c1 = grip(hand("RightHand"), { Size = V.new(0.3, 3, 0.3) })
			t.expect(c1.Position.Y).toBeCloseTo(-0.42, 1e-5)
		end)
	end)

	t.describe("Mining an ordinary node", function()
		t.it("still shares its health and pays its own mineral", function()
			local s = setup({ MineralId = "amethyst", PlanetId = "crystal" }) -- 350 health
			local a, aProfile = s.join(false, "iron") -- 20 a hit
			local b, bProfile = s.join(true, "steel") -- 140 a hit
			s.hit(a)
			t.expect(s.attributes.HealthFraction).toBeCloseTo(330 / 350, 1e-9)
			s.hit(b, 2)
			t.expect(#s.results).toBe(0)
			s.hit(a, 3)
			t.expect(aProfile.minerals.amethyst).toBe(2)
			t.expect(bProfile.minerals.amethyst).toBeNil()
			t.expect(s.attributes.Depleted).toBe(true)
			s.w.advance(25)
			t.expect(s.attributes.Depleted).toBe(false)
			t.expect(s.attributes.HealthFraction).toBe(1)
		end)
		t.it("stays shut to a player without its planet", function()
			local s = setup({ MineralId = "basalt", PlanetId = "volcanic" })
			s.hit((s.join(false, "star_forge")), 3)
			t.expect(#s.results).toBe(0)
		end)
	end)

	t.describe("The test switch for fragments", function()
		t.it("keeps who mines with it off the leaderboards, in Studio only", function()
			for _, case in { { true, 1, true }, { true, 0, true }, { true, nil, false }, { false, 1, false } } do
				local s = setup({ MineralId = "amethyst", PlanetId = "crystal" }, case[1], case[2])
				local player, profile = s.join(false, "star_forge")
				s.hit(player)
				t.expect(#s.results).toBe(1)
				t.expect(profile.debugged == true).toBe(case[3])
			end
		end)
	end)
end

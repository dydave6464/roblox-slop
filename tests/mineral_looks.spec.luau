-- What the minerals look like (MineralShapes) and what stays of them for mining (NodeBuilder).
local roblox = require("@lune/roblox")

require("./helpers/engine")
local Fakes = require("./helpers/fakes")
local World = require("./helpers/world")

local Catalog = require("../src/shared/Catalog")
local Layout = require("../src/shared/Layout")
local MineRules = require("../src/shared/MineRules")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local PlanetLooks = require("../src/shared/PlanetLooks")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local Vector3 = roblox.Vector3
local TAU = math.pi * 2
-- seen parts and height in studs by tier; somebody is 5 studs high
local PARTS = { common = { 1, 1 }, uncommon = { 1, 2 }, special = { 2, 3 }, outland = { 2, 3 } }
local HIGH = { common = { 1.7, 3.6 }, uncommon = { 4.5, 7 }, special = { 8, 11 }, outland = { 5.8, 8 } }
local ROOM = { common = Layout.nodeRadius.common, uncommon = Layout.nodeRadius.uncommon, special = Layout.nodeRadius.special, outland = 4 }
local HEAD = 5
local LARGEST = 1.12

-- the corners of a piece that are part of its shape
local function corners(piece)
	local list = {}
	for _, x in { -0.5, 0.5 } do
		for _, z in { -0.5, 0.5 } do
			table.insert(list, Vector3.new(x, -0.5, z))
			if piece.class ~= "CornerWedgePart" or (x > 0 and z < 0) then
				table.insert(list, Vector3.new(x, 0.5, z))
			end
		end
	end
	for i, corner in list do
		if piece.shape then
			corner = corner.Unit * 0.5
		end
		list[i] = piece.cf * (piece.size * corner)
	end
	return list
end

return function(t)
	local w = World.build()
	local Shapes = w.load("MineralShapes")

	t.describe("The shape of a mineral", function()
		for id, mineral in Catalog.minerals do
			t.it(`{id} has two to four varieties of its own, sized by its rarity`, function()
				local varieties = Shapes.minerals[id]
				t.expect(#varieties >= 2 and #varieties <= 4).toBe(true)
				local tallest, seen = 0, {}
				for _, make in varieties do
					local bodies = make()
					local least, most = table.unpack(PARTS[mineral.tier])
					t.expect(#bodies >= least and #bodies <= most).toBe(true)
					t.expect(bodies[1].glow).toBe(false) -- the first one is solid
					local high, low, glows, digest = 0, 0, false, {}
					for _, body in bodies do
						glows = glows or body.glow
						t.expect(body.glow).toBe(body.mat.Name == "Neon")
						for _, piece in body.pieces do
							for _, at in corners(piece) do
								high, low = math.max(high, at.Y), math.min(low, at.Y)
								local out = math.sqrt(at.X ^ 2 + at.Z ^ 2) * LARGEST -- on the largest node
								if at.Y > 0 and at.Y * LARGEST < HEAD and out > ROOM[mineral.tier] + 1e-3 then
									error(`{id} reaches {out} studs out at {at.Y * LARGEST}`, 0)
								end
								table.insert(digest, string.format("%.1f %.1f %.1f", at.X, at.Y, at.Z))
							end
						end
					end
					t.expect(glows).toBe(mineral.tier == "special" or mineral.tier == "outland")
					t.expect(low < -0.4 or id == "meteor_fragment" or id == "lava_mineral").toBe(true) -- nothing stands on its tips
					t.expect(high >= HIGH[mineral.tier][1]).toBe(true)
					t.expect(high <= HIGH[mineral.tier][2]).toBe(true)
					tallest = math.max(tallest, high)
					local key = table.concat(digest)
					t.expect(seen[key]).toBeNil()
					seen[key] = true
				end
				if mineral.tier == "common" then
					t.expect(tallest >= 2.6).toBe(true)
				end
			end)
		end

		t.it("turns up in every variety, in several sizes, by the node's own turn", function()
			local found, sizes = {}, {}
			for i = 0, 199 do
				local variety, scale = Shapes.pick("quartz", i / 200 * TAU)
				found[variety] = (found[variety] or 0) + 1
				sizes[scale] = true
				t.expect(scale >= 0.88 - 1e-9 and scale <= 1.12 + 1e-9).toBe(true)
			end
			t.expect(#found).toBe(#Shapes.minerals.quartz)
			for _, count in found do
				t.expect(count > 30).toBe(true)
			end
			local n = 0
			for _ in sizes do
				n += 1
			end
			t.expect(n > 5).toBe(true)
			t.expect({ Shapes.pick("quartz", TAU) }).toEqual({ Shapes.pick("quartz", TAU) })
		end)
	end)

	t.describe("A mineral on a planet", function()
		t.it("is clicked, measured and lit as before, and seen in its new shape", function()
			local met = {}
			for _, node in w.tags.OreNode do
				local id = node:GetAttribute("MineralId")
				local look, tier = PlanetLooks.minerals[id], Catalog.minerals[id].tier
				met[id] = true
				t.expect(node.ClassName).toBe(look.class)
				t.expect((node.Size - Vector3.new(table.unpack(look.size))).Magnitude < 1e-3).toBe(true)
				t.expect({ node.Transparency, node.CanQuery, node.CanCollide, node.CastShadow }).toEqual({ 1, true, false, false })
				local parts, lights = {}, 0
				for _, d in node:GetDescendants() do
					if d:IsA("BasePart") then
						t.expect(d.Parent == node).toBe(true) -- hidden and shown with it by Mining
						table.insert(parts, d)
					elseif d:IsA("Light") then
						lights += 1
					end
				end
				t.expect(lights).toBe(if look.light then 1 else 0)
				t.expect(#parts >= PARTS[tier][1] and #parts <= PARTS[tier][2]).toBe(true)
				local shape = node:FindFirstChild("Shape")
				t.expect({ shape.CanCollide, shape.CanQuery, shape.Anchored, shape.Transparency }).toEqual({ true, true, true, 0 })
				for _, one in parts do
					t.expect(one.CastShadow).toBe(tier == "special" and one == shape)
					if one ~= shape then
						t.expect({ one.Name, one.CanCollide, one.CanQuery }).toEqual({ "Glow", false, false })
						t.expect(one.Material.Name).toBe("Neon")
					end
				end
				-- it stands where the node stands
				t.expect(math.abs(shape.CFrame.X - node.CFrame.X) < 3 and math.abs(shape.CFrame.Z - node.CFrame.Z) < 3).toBe(true)
			end
			for id, planet in Layout.planets do
				for _, mineral in Catalog.planets[id].minerals do
					t.expect(met[mineral]).toBe(true)
				end
				t.expect(met[Catalog.planets[id].outland] == true).toBe(#planet.regions > 0)
			end
		end)
	end)

	t.describe("The shadows of minerals", function()
		-- how many cast one, by planet and tier: { [planet] = { [tier] = { how many nodes, how many of them cast } } }
		local function count(world)
			local out = {}
			for _, node in world.tags.OreNode do
				local planet, tier = node:GetAttribute("PlanetId"), Catalog.minerals[node:GetAttribute("MineralId")].tier
				local casts = node.CastShadow
				for _, d in node:GetDescendants() do
					casts = casts or (d:IsA("BasePart") and d.CastShadow)
				end
				out[planet] = out[planet] or {}
				out[planet][tier] = out[planet][tier] or { 0, 0 }
				out[planet][tier][1] += 1
				out[planet][tier][2] += if casts then 1 else 0
			end
			return out
		end
		local function check(world)
			local found = count(world)
			for _, id in Catalog.planetOrder do
				for _, tier in { "common", "uncommon", "special" } do
					t.expect(found[id][tier][1] > 0).toBe(true)
				end
				for tier, one in found[id] do
					t.expect(`{id} {tier} {one[2]}`).toBe(`{id} {tier} {if tier == "special" then one[1] else 0}`)
				end
			end
		end
		t.it("are cast by the special ones only, on all five planets", function()
			check(w)
		end)
		t.it("are the same for the plain look, where no shape is made", function()
			check(World.build({ UnionAsync = function()
				error("not here")
			end }))
		end)
	end)

	-- The world with an engine that melts by `UnionAsync`, and Mining as it is, on that world's own quartz.
	local function mineWith(UnionAsync)
		local late = World.build({ UnionAsync = UnionAsync })
		local s = { world = late, node = nil }
		for _, node in late.tags.OreNode do
			if node:GetAttribute("MineralId") == "quartz" then
				s.node = node
			end
		end
		local fakes, hit = Fakes.new(), nil
		local player = { Character = { FindFirstChildOfClass = function() end, GetAttribute = function() end, SetAttribute = function() end } }
		local profile = Profile.new()
		local none = function() end
		local Mining = fakes.load("src/server/Mining.luau", {
			CollectionService = {
				HasTag = function(_, _, tag)
					return tag == "OreNode"
				end,
				GetTagged = function()
					return {}
				end,
				GetInstanceAddedSignal = function()
					return { Connect = none }
				end,
			},
			ReplicatedStorage = { Shared = { Catalog = Catalog, Rules = Rules, MineRules = MineRules, PickaxeLooks = PickaxeLooks } },
		}, {
			workspace = late.workspace,
			CFrame = roblox.CFrame,
			Vector3 = Vector3,
			Color3 = roblox.Color3,
			Enum = roblox.Enum,
			typeof = function()
				return "Instance"
			end,
			Random = { new = function()
				return { NextNumber = function()
					return 0.99
				end }
			end },
			script = { Parent = {
				NodeLooks = late.load("NodeLooks"),
				Data = { get = function()
					return profile
				end, changed = none, onLoaded = none, onChanged = none },
				Remotes = {
					on = function(_, f)
						hit = f
					end,
					event = function()
						return { FireClient = none }
					end,
				},
				Flight = { position = function()
					return s.node.CFrame.Position
				end },
			} },
		})
		Mining.start()
		function s.breakIt()
			for _ = 1, 100 do
				fakes.advance(0.5)
				hit(player, s.node)
				if s.node:GetAttribute("Depleted") == true then
					return
				end
			end
			error("it does not break", 0)
		end
		function s.comeBack()
			fakes.advance(Catalog.minerals.quartz.respawn + 1)
			t.expect(s.node:GetAttribute("Depleted")).toBe(false)
		end
		-- what one sees and bumps into: { the node, its shape }
		function s.look()
			local shape = s.node:FindFirstChild("Shape")
			local function of(part)
				return if part then { part.Transparency, part.CanCollide, part.CanQuery } else "none"
			end
			return { of(s.node), of(shape) }
		end
		return s
	end
	local PLAIN = { { 0, true, true }, "none" }
	local SHAPED = { { 1, false, true }, { 0, true, true } }

	t.describe("A shape that is made late", function()
		local function lateWorld()
			local threads = {}
			local s
			s = mineWith(function(...)
				table.insert(threads, coroutine.running())
				local answer = coroutine.yield()
				return if answer then answer(...) else error("not here")
			end)
			-- everybody who waits gets this answer, and who asks then as well
			function s.answer(with)
				while threads[1] do
					coroutine.resume(table.remove(threads, 1), with)
				end
			end
			return s
		end

		t.it("leaves the plain mineral to be seen and mined until then", function()
			local s = lateWorld()
			t.expect(s.look()).toEqual(PLAIN)
			s.breakIt()
			t.expect(s.look()).toEqual({ { 1, false, false }, "none" })
			s.comeBack()
			t.expect(s.look()).toEqual(PLAIN)
			s.answer(World.geometry.UnionAsync)
			t.expect(s.look()).toEqual(SHAPED)
		end)

		t.it("stays hidden with a mineral that is mined out, and comes back with it", function()
			local s = lateWorld()
			s.breakIt()
			s.answer(World.geometry.UnionAsync)
			t.expect(s.look()).toEqual({ { 1, false, false }, { 1, false, false } })
			s.comeBack()
			t.expect(s.look()).toEqual(SHAPED)
			s.breakIt()
			t.expect(s.look()).toEqual({ { 1, false, false }, { 1, false, false } })
		end)

		t.it("may fail while the mineral is mined out: the plain one comes back", function()
			local s = lateWorld()
			s.breakIt()
			for _ = 1, 4 do
				s.answer(nil)
				s.world.later(20)
			end
			t.expect(s.look()).toEqual({ { 1, false, false }, "none" })
			s.comeBack()
			t.expect(s.look()).toEqual(PLAIN)
		end)

		t.it("holds nobody up if it never comes: the others get their turn", function()
			local asked = 0
			local s = mineWith(function(...)
				asked += 1
				if asked <= 3 then
					coroutine.yield()
				end
				return World.geometry.UnionAsync(...)
			end)
			t.expect(asked).toBe(3)
			t.expect(s.look()).toEqual(PLAIN)
			s.world.later(60) -- their time is over
			t.expect(asked > 40).toBe(true)
			t.expect(s.look()).toEqual(SHAPED)
		end)
	end)

	t.describe("An engine that melts no parts", function()
		t.it("is asked twice more, and then the plain node stays, whole and solid", function()
			local asked = 0
			local s = mineWith(function()
				asked += 1
				error("not here")
			end)
			local first = asked
			t.expect(#s.world.warnings).toBe(0)
			s.world.later(20)
			s.world.later(20)
			t.expect(asked).toBe(first * 3)
			s.world.later(1e6)
			t.expect(asked).toBe(first * 3)
			for _, node in s.world.tags.OreNode do
				t.expect({ node.Transparency, node.CanCollide, node:FindFirstChildWhichIsA("BasePart") == nil }).toEqual({ 0, true, true })
			end
			t.expect(#s.world.warnings).toBe(first)
		end)

		t.it("may have failed once only", function()
			local asked = 0
			local s = mineWith(function(...)
				asked += 1
				if asked == 1 then
					error("busy")
				end
				return World.geometry.UnionAsync(...)
			end)
			s.world.later(20)
			t.expect(#s.world.warnings).toBe(0)
			for _, node in s.world.tags.OreNode do
				t.expect({ node.Transparency, node:FindFirstChild("Shape") ~= nil }).toEqual({ 1, true })
			end
		end)
	end)
end

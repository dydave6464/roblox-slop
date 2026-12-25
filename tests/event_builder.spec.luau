-- The Nomad's ship and a meteor's minerals, built with Lune's own Instances.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local EventRules = require("../src/shared/EventRules")
local Layout = require("../src/shared/Layout")
local PlanetLooks = require("../src/shared/PlanetLooks")
local World = require("./helpers/world")

local V, CF = roblox.Vector3, roblox.CFrame

local tags = {}
local env = {
	game = {
		GetService = function(_, name)
			if name == "CollectionService" then
				return {
					AddTag = function(_, inst, tag)
						tags[tag] = inst
					end,
				}
			elseif name == "ReplicatedStorage" then
				return { Shared = { PlanetLooks = PlanetLooks, WorldLight = require("../src/shared/WorldLight") } }
			end
			return roblox.Instance.new("Folder")
		end,
	},
	require = function(module)
		return module
	end,
}
for _, name in {
	"Instance", "Vector3", "Vector2", "CFrame", "Color3", "ColorSequence", "NumberRange", "NumberSequence",
	"NumberSequenceKeypoint", "Enum", "UDim2",
} do
	env[name] = roblox[name]
end
local EventBuilder = luau.load(luau.compile(fs.readFile("src/server/EventBuilder.luau")), {
	debugName = "EventBuilder",
	environment = setmetatable(env, { __index = getfenv() }),
})()

local function partsOf(root)
	local list = if root:IsA("BasePart") then { root } else {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

return function(t)
	t.describe("EventBuilder.ship", function()
		local base = CF.new(1800, 500, -900) * CF.Angles(0, 0.7, 0)
		local ship = EventBuilder.ship(base, "visit")
		local parts = partsOf(ship)

		t.it("is one atomic model of at most 250 anchored parts, tagged with its visit", function()
			t.expect(#parts <= EventBuilder.MAX_PARTS and EventBuilder.MAX_PARTS <= 250).toBe(true)
			t.expect(#parts > 100).toBe(true)
			for _, p in parts do
				t.expect(p.Anchored).toBe(true)
				t.expect(p.Size.X >= 0.05 and p.Size.Y >= 0.05 and p.Size.Z >= 0.05).toBe(true)
			end
			t.expect(ship.ModelStreamingMode).toBe(roblox.Enum.ModelStreamingMode.Atomic)
			t.expect(tags.NomadShip).toBe(ship)
			t.expect(ship:GetAttribute("VisitId")).toBe("visit")
		end)
		t.it("stays within the reach the rules count with", function()
			for _, p in parts do
				local at = base:PointToObjectSpace(p.CFrame.Position)
				t.expect(math.sqrt(at.X ^ 2 + at.Z ^ 2) <= EventRules.SHIP_REACH).toBe(true)
			end
		end)
		t.it("has a flat deck to land on, with nothing solid over the landing mark", function()
			local deck = ship:FindFirstChild("Deck")
			t.expect(deck.CanCollide and deck.CanQuery).toBe(true)
			t.expect(base:PointToObjectSpace(deck.CFrame.Position).Y + deck.Size.Y / 2).toBeCloseTo(0, 1e-3)
			for _, p in parts do
				if p.CanCollide then
					local at = base:PointToObjectSpace(p.CFrame.Position) - EventBuilder.LANDING
					local over = math.sqrt(at.X ^ 2 + at.Z ^ 2) < 8 and at.Y > -3.5
					t.expect(over).toBe(false)
				end
			end
		end)
		t.it("has a prompt within reach of the deck", function()
			local prompt = ship:FindFirstChild("Prompt", true)
			t.expect(prompt.ClassName).toBe("ProximityPrompt")
			local at = base:PointToObjectSpace(prompt.Parent.CFrame.Position)
			t.expect((at - EventBuilder.COUNTER).Magnitude < 0.01).toBe(true)
			t.expect(prompt.MaxActivationDistance < EventRules.TRADE_RANGE).toBe(true)
		end)
		t.it("does not burn out the white clothes of whoever stands on the deck", function()
			local lights = {}
			for _, d in ship:GetDescendants() do
				if d:IsA("Light") then
					table.insert(lights, { at = base:PointToObjectSpace(d.Parent.CFrame.Position), brightness = d.Brightness, range = d.Range })
				end
			end
			-- summed as WorldLight does; at about 0.3 the folds still showed, at 0.6 they were gone (pictures in Studio)
			local most, where = 0, ""
			for z = -28, 18, 2 do
				for x = -14, 14, 2 do
					for _, y in { 1, 4 } do
						local sum = 0
						for _, l in lights do
							sum += l.brightness * math.max(0, 1 - (l.at - V.new(x, y, z)).Magnitude / l.range) ^ 2
						end
						if sum > most then
							most, where = sum, `{x}, {y}, {z}`
						end
					end
				end
			end
			t.expect(if most <= 0.35 then "fine" else string.format("%.2f at %s", most, where)).toBe("fine")
			t.expect(most > 0.1).toBe(true) -- yet the deck is lit
		end)
	end)

	t.describe("EventBuilder.farLight", function()
		t.it("hangs a glow of at least some pixels on the lantern, and a ray over it", function()
			local base = CF.new(1800, 500, -900) * CF.Angles(0, 0.7, 0)
			local low, high = table.unpack(EventBuilder.farLight(base, "rbxassetid://1"))
			local lantern = EventBuilder.ship(base, "visit"):FindFirstChild("Lantern")
			t.expect((low.CFrame.Position - lantern.CFrame.Position).Magnitude < 0.01).toBe(true)
			t.expect(high.CFrame.Position.Y > low.CFrame.Position.Y + 100).toBe(true)
			local glow = low:FindFirstChild("Glow")
			t.expect(glow.Size.X.Offset >= 16 and glow.MaxDistance > 1e5).toBe(true)
			t.expect(low:FindFirstChildOfClass("Beam").Attachment1).toBe(high)
		end)
	end)

	t.describe("EventBuilder.ship with the imported alien", function()
		t.it("is tagged for its animation, but is no merchant to sell to", function()
			local ship = EventBuilder.ship(CF.new(), "visit")
			t.expect(tags.Alien).toBe(ship)
			t.expect(tags.Merchant).toBeNil()
		end)
	end)

	t.describe("Volcanic's lava pools", function()
		t.it("are tagged with their size and end below the warning circle", function()
			local P, w = Layout.planets.volcanic, World.build()
			t.expect(#w.tags.LavaPool >= 7).toBe(true)
			local pools = 0
			for _, pool in w.tags.LavaPool do
				if pool.Parent ~= w.root.volcanic.Decor then
					continue -- the Toxic Planet's
				end
				pools += 1
				local at = pool.CFrame.Position
				t.expect(pool.Size.Y >= 20 and pool.Size.Y <= 40).toBe(true)
				t.expect(at.Y + pool.Size.X / 2 - P.groundY <= 0.75).toBe(true)
			end
			t.expect(pools).toBe(7)
		end)
	end)

	t.describe("EventBuilder.meteorNode", function()
		t.it("is a node Mining knows, resting on the ground, within its clearance", function()
			for _, id in { "glowing_crystal", "lava_mineral", "something_new" } do
				tags.OreNode = nil
				local node = EventBuilder.meteorNode("crystal", id, { x = 10, y = 500, z = -20 }, function()
					return 0.9
				end)
				t.expect(tags.OreNode).toBe(node)
				t.expect(node:IsA("BasePart")).toBe(true)
				t.expect(node:GetAttribute("MineralId")).toBe(id)
				t.expect(node:GetAttribute("PlanetId")).toBe("crystal")
				t.expect(node:GetAttribute("Hidden")).toBe(false)
				t.expect(node.CFrame.Position.Y - node.Size.Y / 2 < 500).toBe(true)
				for _, p in partsOf(node) do
					t.expect(p.Anchored).toBe(true)
					t.expect((p.CFrame.Position - V.new(10, 500, -20)).Magnitude < 7).toBe(true)
				end
			end
		end)
		t.it("glows in the colour of the planet's own node, too deep to burn out to white", function()
			for _, id in { "glowing_crystal", "lava_mineral" } do
				local color = EventBuilder.meteorNode("crystal", id, { x = 0, y = 500, z = 0 }, function()
					return 0.5
				end).Color
				t.expect({ math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255) }).toEqual(PlanetLooks.minerals[id].color)
				t.expect(math.min(color.R, color.G, color.B) < 0.2).toBe(true)
			end
		end)
	end)
end

-- Builds every find with Lune's own Instances and measures what came out.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local FindRules = require("../src/shared/FindRules")
local Space = require("../src/shared/Space")

local V = roblox.Vector3
local MINE_RANGE = require("../src/shared/Catalog").constants.mineRange

local shared = { FindRules = FindRules, Space = Space, WorldLight = require("../src/shared/WorldLight") }
local environment = {
	require = function(m)
		return m
	end,
	game = {
		GetService = function()
			return { Shared = shared }
		end,
	},
}
for _, name in { "Instance", "Vector3", "CFrame", "Color3", "Enum", "ColorSequence", "NumberSequence" } do
	environment[name] = roblox[name]
end
local FindBuilder = luau.load(luau.compile(fs.readFile("src/server/FindBuilder.luau")), { environment = environment, debugName = "FindBuilder" })()

local function partsOf(model)
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- Some finds of every kind from open space.
local samples = {}
for cx = -14, 13 do
	for cz = -14, 13 do
		for _, find in Space.finds(cx, cz) do
			samples[find.kind] = samples[find.kind] or {}
			if #samples[find.kind] < 12 then
				table.insert(samples[find.kind], find)
			end
		end
	end
end

local function each(kind, fn)
	for _, find in samples[kind] do
		fn(FindBuilder.build(find), find)
	end
end

return function(t)
	t.describe("The chest of the first flight", function()
		t.it("can be opened from the straight way to Crystal, and does not block it", function()
			local nearest = math.huge
			for cx = 0, 1 do
				for cz = -1, 0 do
					for _, find in Space.finds(cx, cz) do
						if find.kind == "drift_chest" and find.pos.x <= 1500 then -- 25 s at 60 studs/s
							nearest = math.min(nearest, math.sqrt(find.pos.z ^ 2 + (find.pos.y - 500) ^ 2))
						end
					end
				end
			end
			t.expect(nearest < FindBuilder.PROMPT_RANGE.drift_chest - 2).toBe(true)
			t.expect(nearest > 15).toBe(true)
		end)
	end)

	t.describe("Building a find", function()
		for _, kind in { "drift_chest", "star_ore", "lost_beacon", "slipstream_ring" } do
			t.it(`keeps a {kind} within {FindRules.MAX_PARTS} anchored parts, near its position`, function()
				each(kind, function(built, find)
					local parts = partsOf(built.model)
					t.expect(#parts > 0 and #parts <= FindRules.MAX_PARTS).toBe(true)
					t.expect(built.model:GetAttribute("Parts")).toBe(#parts)
					t.expect(built.model:GetAttribute("FindId")).toBe(find.id)
					local centre = V.new(find.pos.x, find.pos.y, find.pos.z)
					for _, p in parts do
						t.expect(p.Anchored).toBe(true)
						t.expect((p.CFrame.Position - centre).Magnitude < 60).toBe(true)
						t.expect(p.CFrame.X == p.CFrame.X).toBe(true)
						if p:GetAttribute("Moves") or p:GetAttribute("Sways") then
							-- what turns on the client must not carry or block anybody
							t.expect(p.CanCollide or p.CanQuery).toBe(false)
							local back = built.model:GetAttribute("Base") * (p:GetAttribute("Moves") or p:GetAttribute("Sways"))
							t.expect((back.Position - p.CFrame.Position).Magnitude < 0.01).toBe(true)
						end
					end
				end)
			end)
		end
		t.it("gives chests and beacons a prompt and Star Ore a node", function()
			each("drift_chest", function(built)
				t.expect(built.prompt.MaxActivationDistance).toBe(FindBuilder.PROMPT_RANGE.drift_chest)
				t.expect(built.node).toBeNil()
			end)
			each("lost_beacon", function(built)
				t.expect(built.prompt.MaxActivationDistance).toBe(FindBuilder.PROMPT_RANGE.lost_beacon)
			end)
			each("star_ore", function(built)
				t.expect(built.prompt).toBeNil()
				-- Mining hides and shows the node with what is inside it
				t.expect(#partsOf(built.node) + 1).toBe(#partsOf(built.model))
			end)
		end)
		t.it("lets a tap hit the crystals of Star Ore, which carry nobody", function()
			each("star_ore", function(built)
				local crystals = 0
				for _, p in partsOf(built.model) do
					t.expect(p.CanQuery).toBe(true)
					if p.Material == roblox.Enum.Material.Neon then
						crystals += 1
						t.expect(p.CanCollide).toBe(false) -- the landing ray respects this
						t.expect(p:IsDescendantOf(built.node)).toBe(true) -- so a hit finds the node
					end
				end
				t.expect(crystals > 0).toBe(true)
			end)
		end)
		t.it("lets a player mine Star Ore from wherever its rock can be touched", function()
			local worst = 0
			each("star_ore", function(built)
				local half = built.node.Size / 2
				for _, p in partsOf(built.model) do
					if p.CanCollide then
						for i = 0, 7 do
							local corner = V.new(if i % 2 == 0 then 1 else -1, if i % 4 < 2 then 1 else -1, if i < 4 then 1 else -1)
							local at = built.node.CFrame:PointToObjectSpace(p.CFrame * (corner * p.Size / 2))
							local d = V.new(math.max(math.abs(at.X) - half.X, 0), math.max(math.abs(at.Y) - half.Y, 0), math.max(math.abs(at.Z) - half.Z, 0))
							worst = math.max(worst, d.Magnitude)
						end
					end
				end
			end)
			t.expect(worst + 3 <= MINE_RANGE).toBe(true) -- a character's middle is 3 studs over its feet
		end)
		t.it("points a ring's blades the way it leads and leaves the passage free", function()
			each("slipstream_ring", function(built, find)
				local pivot = built.model:GetAttribute("Base")
				t.expect(pivot.LookVector.X).toBeCloseTo(find.facing.x, 0.001)
				t.expect(pivot.LookVector.Z).toBeCloseTo(find.facing.z, 0.001)
				for _, p in partsOf(built.model) do
					-- a wedge runs out to its edge at -Z
					t.expect(p.CFrame.LookVector:Dot(pivot.LookVector) > 0.7).toBe(true)
					local at = pivot:PointToObjectSpace(p.CFrame.Position)
					t.expect(math.sqrt(at.X ^ 2 + at.Y ^ 2) - p.Size.Y / 2 >= FindRules.RING_RADIUS - 1).toBe(true)
					t.expect(p.CanCollide).toBe(false)
				end
			end)
		end)
		t.it("leaves the place where a beacon brings players back free", function()
			each("lost_beacon", function(built, find)
				local back = FindRules.beaconPoint(find)
				for _, p in partsOf(built.model) do
					if p.CanCollide then
						local at = p.CFrame:PointToObjectSpace(V.new(back.x, back.y, back.z))
						local d = math.max(math.abs(at.X) - p.Size.X / 2, math.abs(at.Y) - p.Size.Y / 2, math.abs(at.Z) - p.Size.Z / 2)
						t.expect(d > 12).toBe(true)
					end
				end
			end)
		end)
	end)
end

-- The pickaxes tell themselves apart: by the colours of blade and bands as Neon shows them, by the light about them,
-- more with each step of a planet, and by a larger blade with spikes on the last one.
local Catalog = require("../src/shared/Catalog")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local roblox = require("@lune/roblox")

local V, CF, rgb = roblox.Vector3, roblox.CFrame, roblox.Color3.fromRGB
local NEON = roblox.Enum.Material.Neon
local TYPES = { CFrame = CF, Vector3 = V, rgb = rgb, neon = NEON }

-- What Neon makes of a colour's channel, measured in pictures from Studio: in the shop's picture and in the hand, where
-- the glow comes on top. { channel, shown }
local CURVES = {
	shop = { { 0, 0 }, { 40, 23 }, { 70, 71 }, { 90, 116 }, { 120, 206 }, { 134, 255 }, { 255, 255 } },
	hand = { { 0, 0 }, { 40, 13 }, { 60, 57 }, { 70, 95 }, { 90, 171 }, { 125, 245 }, { 134, 255 }, { 255, 255 } },
}
-- Those with colours of their model (tools/import_assets.py): head, its edge and haft as they show.
local PLAIN = {
	rusty = { { 139, 94, 60 }, { 139, 94, 60 }, { 100, 70, 45 } },
	iron = { { 163, 162, 165 }, { 163, 162, 165 }, { 117, 115, 117 } },
	steel = { { 100, 160, 225 }, { 100, 160, 225 }, { 44, 56, 92 } },
	plasma = { { 0, 255, 255 }, { 255, 80, 255 }, { 46, 40, 46 } }, -- each half has its own
	magma_drill = { { 255, 165, 8 }, { 255, 165, 8 }, { 46, 40, 46 } },
}

local function shown(curve, color)
	local out = {}
	for i, x in color do
		for k = 2, #curve do
			local a, b = curve[k - 1], curve[k]
			if x <= b[1] then
				out[i] = a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
				break
			end
		end
	end
	return out
end

local function apart(a, b): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- A tool as the import makes it: the haft along the Y of the Handle, bands on it, the blade across its end.
-- whole: with as many parts as the Nova Hammer has, 36, eight of them in the rim.
local function tool(whole: boolean?)
	local model = roblox.Instance.new("Model")
	local function part(name, at, size, color, class)
		local p = roblox.Instance.new(class or "Part")
		p.Name, p.Size, p.Color, p.CFrame, p.Parent = name, size, color, CF.new(5, 7, 9) * CF.Angles(0.4, 0.2, 0) * CF.new(at), model
		if name ~= "Handle" then
			local weld = roblox.Instance.new("Weld")
			weld.C0, weld.Parent = CF.new(at), p
		end
		return p
	end
	local bright, dark = rgb(255, 215, 100), rgb(46, 40, 46)
	part("Handle", V.new(0, 0, 0), V.new(0.3, 0.6, 0.3), dark)
	part("Pommel", V.new(0, -1.2, 0), V.new(0.4, 0.4, 0.4), rgb(100, 20, 20))
	part("Haft", V.new(0, 0.4, 0), V.new(0.2, 3, 0.2), dark)
	part("Band1", V.new(0, 0.35, 0), V.new(0.3, 0.1, 0.3), bright)
	part("Band2", V.new(0, 1.2, 0), V.new(0.3, 0.1, 0.3), bright)
	part("Middle", V.new(0, 1.9, 0), V.new(0.3, 0.5, 1), bright)
	part("Tip1", V.new(0, 1.4, 1.3), V.new(0.2, 0.4, 1), bright, "WedgePart") -- it hangs lower than the middle
	part("Tip2", V.new(0, 1.4, -1.3), V.new(0.2, 0.4, 1), bright, "WedgePart")
	part("Panel1", V.new(0.04, 1.9, 0), V.new(0.25, 0.4, 0.9), bright)
	part("Panel2", V.new(-0.04, 1.9, 0), V.new(0.25, 0.4, 0.9), bright)
	for i = 1, if whole then 5 else 0 do
		part("Edge", V.new(0, 1.7, i * 0.4 - 1.2), V.new(0.2, 0.3, 0.4), bright, "WedgePart")
	end
	for i = 1, if whole then 21 else 0 do
		part("Ring", V.new(0, i * 0.1 - 1.1, 0), V.new(0.25, 0.05, 0.25), dark)
	end
	local light = roblox.Instance.new("PointLight")
	light.Parent = model:FindFirstChild("Middle")
	return model
end

local function is(color, want): boolean
	return apart({ color.R * 255, color.G * 255, color.B * 255 }, want) < 1.5
end

return function(t)
	t.describe("The colours of the pickaxes", function()
		for name, curve in CURVES do
			local looks = {}
			for id, def in Catalog.pickaxes do
				looks[id] = PLAIN[id] or { shown(curve, def.color), shown(curve, def.rim), shown(curve, def.bands) }
			end
			local function unlike(a, b, parts: number): number
				local most = 0
				for i = 1, parts do
					most = math.max(most, apart(looks[a][i], looks[b][i]))
				end
				return most
			end
			t.it(`{name}: no two of them look alike`, function()
				local alike = {}
				for a in looks do
					for b in looks do
						if a < b and unlike(a, b, 3) < 95 then
							table.insert(alike, `{a} {b}`)
						end
					end
				end
				t.expect(table.concat(alike, ", ")).toBe("")
			end)
			t.it(`{name}: the next one to buy has another head, also beside those with colours of their model`, function()
				local alike = {}
				for i = 2, #Catalog.pickaxeOrder do
					local a, b = Catalog.pickaxeOrder[i - 1], Catalog.pickaxeOrder[i]
					if unlike(a, b, 2) < (if a == "iron" or b == "iron" then 80 else 140) then -- grey metal is near to all metal
						table.insert(alike, `{a} {b}`)
					end
				end
				t.expect(table.concat(alike, ", ")).toBe("")
			end)
			t.it(`{name}: none of them burns out to white, and the rim is not the blade's colour`, function()
				for id, def in Catalog.pickaxes do
					if def.color then
						for _, color in looks[id] do
							t.expect(math.min(color[1], color[2], color[3]) < 160).toBe(true)
						end
						t.expect(apart(looks[id][1], looks[id][2]) > 95).toBe(true)
					end
				end
			end)
		end
	end)

	t.describe("The steps of a planet", function()
		-- by the planet's own tool, which is the first of its make; the Crystal Planet's are those before the Magma Drill
		local FIRST = { "rusty", "magma_drill", "frost_cutter", "acid_drill", "nova_hammer" }
		t.it("get more light with each step, and the last one particles, a trail and a larger blade", function()
			for i, first in FIRST do
				local from = Catalog.pickaxes[first].order
				local to = if FIRST[i + 1] then Catalog.pickaxes[FIRST[i + 1]].order - 1 else #Catalog.pickaxeOrder
				local before = nil
				for order = from, to do
					local shine = PickaxeLooks.shine(Catalog.pickaxeOrder[order])
					if before and before.halo > 0 then
						t.expect(shine.halo > before.halo and shine.rate > before.rate and shine.trail >= before.trail).toBe(true)
					elseif before and Catalog.pickaxeOrder[order] ~= "iron" then -- iron is another model
						t.expect(shine.halo > 0).toBe(true)
					end
					t.expect(shine.blade > 1.2).toBe(order == to)
					before = shine
				end
				t.expect(before.rate <= 14 and before.trail > 0).toBe(true)
			end
		end)
	end)

	t.describe("PickaxeLooks.dress", function()
		local function named(model, name)
			local list = {}
			for _, part in model:GetChildren() do
				if part.Name == name then
					table.insert(list, part)
				end
			end
			return list
		end
		t.it("paints the panels, the rim and the bands in their own colours and leaves the haft", function()
			local def = Catalog.pickaxes.frost_cutter
			local model = PickaxeLooks.dress(tool(), "frost_cutter", TYPES)
			for name, color in { Panel1 = def.color, Panel2 = def.color, Middle = def.rim, Tip1 = def.rim, Tip2 = def.rim, Band1 = def.bands, Band2 = def.bands } do
				t.expect(is(model:FindFirstChild(name).Color, color)).toBe(true)
				t.expect(model:FindFirstChild(name).Material == NEON).toBe(true)
			end
			for _, name in { "Haft", "Pommel" } do
				t.expect(model:FindFirstChild(name).Material == NEON).toBe(false)
			end
			t.expect(model:FindFirstChild("Middle").Size.Z).toBeCloseTo(1, 1e-4)
			t.expect(model:FindFirstChild("PointLight", true).Color.B > 0.99).toBe(true) -- a light is not Neon
			t.expect(#named(model, "Shell") + #named(model, "Spike")).toBe(0) -- the first step of its planet
		end)
		t.it("lets the rim stand out over the panels, and more with each step", function()
			local last = 0
			for _, id in { "acid_drill", "slime_drill", "venom_drill", "plague_drill", "mutant_drill" } do
				local model = PickaxeLooks.dress(tool(), id, TYPES)
				local high = model:FindFirstChild("Middle").Size.Y
				t.expect(high > 1.2 * 0.5 and high > last).toBe(true)
				t.expect(#named(model, "Shell") > 0).toBe(id ~= "acid_drill")
				last = high
			end
		end)
		t.it("gives the last one of each planet spikes and a larger blade, all where their welds hold them", function()
			t.expect(#tool(true):GetChildren()).toBe(36)
			for _, id in { "lava_forge", "aurora_cutter", "mutant_drill", "supernova_hammer" } do
				local model = PickaxeLooks.dress(tool(true), id, TYPES)
				local handle = model:FindFirstChild("Handle")
				t.expect(model:FindFirstChild("Middle").Size.Z).toBeCloseTo(1.3, 1e-4)
				t.expect(model:FindFirstChild("Band1").Size.Y).toBeCloseTo(0.1, 1e-4)
				t.expect(#named(model, "Spike") >= 12).toBe(true)
				local parts, widest = 0, 0
				for _, part in model:GetChildren() do
					parts += 1
					if part ~= handle then
						local offset = handle.CFrame:ToObjectSpace(part.CFrame).Position
						t.expect((offset - part:FindFirstChild("Weld").C0.Position).Magnitude < 1e-3).toBe(true)
						widest = math.max(widest, math.abs(offset.Z))
						t.expect(math.abs(offset.X) < 0.1).toBe(true)
					end
				end
				t.expect(parts <= 66 and widest < 2.6).toBe(true)
				if id == "supernova_hammer" then
					t.expect(parts).toBe(66) -- as in the game: it has the most
				end
			end
		end)
		t.it("keeps the head's middle, whatever was added", function()
			local _, before = PickaxeLooks.head(PickaxeLooks.dress(tool(), "nova_hammer", TYPES))
			local _, after = PickaxeLooks.head(PickaxeLooks.dress(tool(), "supernova_hammer", TYPES))
			t.expect((before - after).Magnitude < 0.2).toBe(true)
		end)
	end)
end

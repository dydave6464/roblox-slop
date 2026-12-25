-- The hidden places as they are really built: part budgets, ways in, floors and prompts.
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")
local PlaceRules = require("../src/shared/PlaceRules")
local Places = require("./helpers/places")

local V = roblox.Vector3

local function world(placeId, p)
	local w = PlaceRules.toWorld(placeId, p)
	return V.new(w.x, w.y, w.z)
end

-- Distance from a point to a part's box (a wedge counts as its full box, a cylinder too).
local function distanceTo(part, point)
	local at = part.CFrame:PointToObjectSpace(point)
	local h = part.Size / 2
	return V.new(math.max(math.abs(at.X) - h.X, 0), math.max(math.abs(at.Y) - h.Y, 0), math.max(math.abs(at.Z) - h.Z, 0)).Magnitude
end

local function solids(placeId)
	local out = {}
	for _, p in Places.parts(placeId) do
		if p.CanCollide then
			table.insert(out, p)
		end
	end
	return out
end

-- The narrowest free radius along a path of points in the place's frame.
local function clearance(placeId, points, ignore)
	local parts = solids(placeId)
	local least, where = math.huge, nil
	for i = 1, #points - 1 do
		local a, b = world(placeId, points[i]), world(placeId, points[i + 1])
		local steps = math.ceil((b - a).Magnitude / 2)
		for k = 0, steps do
			local at = a:Lerp(b, k / steps)
			for _, p in parts do
				if not (ignore and p.Name == ignore) then
					local d = distanceTo(p, at)
					if d < least then
						local c = PlaceRules.toLocal(placeId, { x = at.X, y = at.Y, z = at.Z })
						least, where = d, `{p.Name} in {p.Parent.Name} at {c[1] // 1}, {c[2] // 1}, {c[3] // 1}`
					end
				end
			end
		end
	end
	return least, where
end

local function tagged(placeId, name)
	local out = {}
	for _, p in Places.parts(placeId) do
		if p:HasTag(name) then
			table.insert(out, p)
		end
	end
	return out
end

-- The flat faces of a block or wedge: { normal, corners }. Round parts have none here but the
-- cylinder's two ends, taken as squares.
local function facesOf(part)
	local cf, h = part.CFrame, part.Size / 2
	local x, y, z = cf.RightVector, cf.UpVector, -cf.LookVector
	local function at(a, b, c)
		return cf.Position + x * (a * h.X) + y * (b * h.Y) + z * (c * h.Z)
	end
	if part.ClassName == "WedgePart" then
		return {
			{ -y, { at(-1, -1, -1), at(1, -1, -1), at(1, -1, 1), at(-1, -1, 1) } },
			{ z, { at(-1, -1, 1), at(1, -1, 1), at(1, 1, 1), at(-1, 1, 1) } },
			{ x, { at(1, -1, -1), at(1, -1, 1), at(1, 1, 1) } },
			{ -x, { at(-1, -1, -1), at(-1, -1, 1), at(-1, 1, 1) } },
			{ (y * h.Z - z * h.Y).Unit, { at(-1, -1, -1), at(1, -1, -1), at(1, 1, 1), at(-1, 1, 1) } },
		}
	end
	local out = {
		{ x, { at(1, -1, -1), at(1, 1, -1), at(1, 1, 1), at(1, -1, 1) } },
		{ -x, { at(-1, -1, -1), at(-1, 1, -1), at(-1, 1, 1), at(-1, -1, 1) } },
	}
	if part.Shape.Name == "Block" then
		table.insert(out, { y, { at(-1, 1, -1), at(1, 1, -1), at(1, 1, 1), at(-1, 1, 1) } })
		table.insert(out, { -y, { at(-1, -1, -1), at(1, -1, -1), at(1, -1, 1), at(-1, -1, 1) } })
		table.insert(out, { z, { at(-1, -1, 1), at(1, -1, 1), at(1, 1, 1), at(-1, 1, 1) } })
		table.insert(out, { -z, { at(-1, -1, -1), at(1, -1, -1), at(1, 1, -1), at(-1, 1, -1) } })
	end
	return out
end

-- Area shared by two convex faces in one plane: the first is clipped by the edges of the second.
local function sharedArea(a, b, normal)
	local centre = V.zero
	for _, p in b do
		centre += p / #b
	end
	local shape = a
	for i, p in b do
		local q = b[i % #b + 1]
		local inward = normal:Cross(q - p)
		if inward:Dot(centre - p) < 0 then
			inward = -inward
		end
		local cut = {}
		for k, s in shape do
			local e = shape[k % #shape + 1]
			local ds, de = inward:Dot(s - p), inward:Dot(e - p)
			if ds >= 0 then
				table.insert(cut, s)
			end
			if (ds >= 0) ~= (de >= 0) then
				table.insert(cut, s:Lerp(e, ds / (ds - de)))
			end
		end
		shape = cut
		if #shape < 3 then
			return 0, shape
		end
	end
	local sum = V.zero
	for i = 2, #shape - 1 do
		sum += (shape[i] - shape[1]):Cross(shape[i + 1] - shape[1])
	end
	return sum.Magnitude / 2, shape
end

local function holds(part, point)
	local at, h = part.CFrame:PointToObjectSpace(point), part.Size / 2
	if math.abs(at.X) > h.X or math.abs(at.Y) > h.Y or math.abs(at.Z) > h.Z then
		return false
	end
	if part.ClassName == "WedgePart" then
		return at.Y / h.Y <= at.Z / h.Z
	end
	return part.Shape.Name ~= "Cylinder" or at.Y * at.Y + at.Z * at.Z <= h.Y * h.Y
end

-- Pairs of faces in one plane that look the same way, overlap and can be seen: they flicker.
local FLICKER_GAP, FLICKER_AREA = 0.03, 3
local function flickering(placeId)
	local c = Layout.places[placeId].center
	local centre = V.new(c.x, c.y, c.z)
	local opaque, faces = {}, {}
	for _, p in Places.parts(placeId) do
		if p.Transparency < 1 and not p:FindFirstChildOfClass("SpecialMesh") then
			table.insert(opaque, p)
			for _, f in facesOf(p) do
				local n = f[1]
				local depth = n:Dot(f[2][1] - centre)
				table.insert(faces, { part = p, normal = n, x = n.X, y = n.Y, z = n.Z, depth = depth, corners = f[2] })
			end
		end
	end
	table.sort(faces, function(a, b)
		return a.depth < b.depth
	end)
	-- can any of the shared area be seen from outside, or is it buried in other parts?
	local function seen(shape, normal)
		local middle = V.zero
		for _, p in shape do
			middle += p / #shape
		end
		local points = { middle }
		for _, p in shape do
			table.insert(points, middle:Lerp(p, 0.8))
		end
		for _, p in points do
			local free = true
			for _, other in opaque do
				if holds(other, p + normal * 0.06) then
					free = false
					break
				end
			end
			if free then
				return true
			end
		end
		return false
	end
	local out = {}
	for i, a in faces do
		for k = i + 1, #faces do
			local b = faces[k]
			if b.depth - a.depth > 0.5 then
				break
			end
			if
				a.x * b.x + a.y * b.y + a.z * b.z > 0.99999
				and a.part ~= b.part
				and math.abs(a.normal:Dot(b.corners[1] - a.corners[1])) < FLICKER_GAP
			then
				local area, shape = sharedArea(a.corners, b.corners, a.normal)
				if area > FLICKER_AREA and seen(shape, a.normal) then
					local at = PlaceRules.toLocal(placeId, { x = shape[1].X, y = shape[1].Y, z = shape[1].Z })
					table.insert(out, `{a.part.Parent.Name}.{a.part.Name} and {b.part.Parent.Name}.{b.part.Name}, {area // 1} sq studs near {at[1] // 1}, {at[2] // 1}, {at[3] // 1}`)
				end
			end
		end
	end
	return out
end

return function(t)
	local function wide(placeId, radius, points, ignore)
		local least, where = clearance(placeId, points, ignore)
		if least < radius then
			error(`only {least} studs free, wanted {radius}: {where}`, 0)
		end
	end

	-- a floor within `reach` studs under the point, and room for a body above it
	local function standable(placeId, p)
		local parts = solids(placeId)
		local floor = false
		for _, s in parts do
			for down = 0, 2, 0.5 do
				floor = floor or distanceTo(s, world(placeId, { p[1], p[2] - down, p[3] })) == 0
			end
		end
		t.expect(floor).toBe(true)
		wide(placeId, 1.5, { { p[1], p[2] + 3.2, p[3] }, { p[1], p[2] + 4.5, p[3] } })
	end

	for _, id in PlaceRules.ids do
		t.describe("PlaceBuilder " .. id, function()
			t.it("stays inside the part budget", function()
				local count = #Places.parts(id)
				t.expect(count > 150 and count <= Places.PlaceBuilder.MAX_PARTS).toBe(true)
			end)
			t.it("anchors everything and lets drawn-only parts answer nothing", function()
				for _, p in Places.parts(id) do
					t.expect(p.Anchored and not p.CanTouch).toBe(true)
					t.expect(p.CanQuery).toBe(p.CanCollide)
					local s = p.Size
					t.expect(s.X > 0 and s.Y > 0 and s.Z > 0 and s.X < 260 and s.Y < 260 and s.Z < 260).toBe(true)
					t.expect(p.CFrame.Position.X == p.CFrame.Position.X).toBe(true)
				end
			end)
			t.it("lies inside the place's radius", function()
				local c = Layout.places[id].center
				for _, p in Places.parts(id) do
					local d = (p.CFrame.Position - V.new(c.x, c.y, c.z)).Magnitude
					if d > Layout.places[id].radius then
						error(`{p.Name} in {p.Parent.Name} is {d} away`, 0)
					end
				end
			end)
			t.it("has no large faces that flicker in one plane", function()
				local pairsFound = flickering(id)
				if #pairsFound > 0 then
					error(table.concat(pairsFound, "\n"), 0)
				end
			end)
			t.it("keeps every prompt with its parts in an atomic model", function()
				for _, d in Places.build(id):GetDescendants() do
					if d:IsA("ProximityPrompt") then
						local model = d:FindFirstAncestorOfClass("Model")
						t.expect(model.ModelStreamingMode.Name).toBe("Atomic")
					end
				end
			end)
		end)
	end

	t.describe("Hollow Moon", function()
		t.it("can be entered through a crack more than 14 studs wide", function()
			wide("hollow_moon", 7.5, { { 0, 2, -150 }, { 0, 0, -60 }, { 0, -12, -20 } })
		end)
		t.it("has a ledge and a floor to walk on up to the chest", function()
			wide("hollow_moon", 1.5, { { 0, -26, -92 }, { 0, -26, -20 }, { 0, -26, 36 } })
			for _, p in { { 0, -32, -88 }, { 0, -32, -60 }, { 0, -32, 0 }, { 0, -32, 38 }, { -28, -32, 4 }, { 28, -32, 4 } } do
				standable("hollow_moon", p)
			end
		end)
		t.it("has four nodes that pay by visitor, standing free", function()
			local nodes = tagged("hollow_moon", "OreNode")
			t.expect(#nodes).toBe(4)
			for _, node in nodes do
				t.expect(node:GetAttribute("ByVisitor")).toBe(true)
				t.expect(node:GetAttribute("Hidden")).toBe(true)
				t.expect(node.CanQuery).toBe(true)
			end
			t.expect(#tagged("hollow_moon", "MoonChest")).toBe(1)
		end)
		t.it("glows in colour: the big crystals and the nodes do not burn out to white", function()
			for _, p in Places.parts("hollow_moon") do
				local s = p.Size
				if p.Material.Name == "Neon" and p.CanCollide and math.max(s.X, s.Y, s.Z) > 4 then
					local c = p.Color
					if math.min(c.R, c.G, c.B) > 0.5 then
						error(`{p.Name} in {p.Parent.Name} is {c}`, 0)
					end
				end
			end
		end)
		t.it("is about 160 studs across", function()
			local top, low = -math.huge, math.huge
			for _, p in Places.build("hollow_moon").Shell:GetChildren() do
				if p.CanCollide then
					top, low = math.max(top, p.CFrame.Position.Y), math.min(low, p.CFrame.Position.Y)
				end
			end
			t.expect(top - low > 140 and top - low < 170).toBe(true)
		end)
	end)

	t.describe("Wingfall Graveyard", function()
		t.it("has seven wings of 60 to 140 studs", function()
			local spans = {}
			for i = 1, 7 do
				local wing = Places.build("wingfall_graveyard")["BrokenWing" .. i]
				local far = 0
				local parts = wing:GetChildren()
				for _, a in parts do
					for _, b in parts do
						for _, e in { -0.5, 0.5 } do
							local tip = (a.CFrame * roblox.CFrame.new(0, 0, e * a.Size.Z)).Position
							far = math.max(far, (tip - b.CFrame.Position).Magnitude)
						end
					end
				end
				table.insert(spans, far)
				t.expect(far >= 58 and far < 143).toBe(true)
			end
			t.expect(spans[1] > 125).toBe(true)
		end)
		t.it("has three wrecks to stand at and search", function()
			t.expect(#tagged("wingfall_graveyard", "PlaceWreck")).toBe(3)
			for i, p in PlaceRules.graveyard.wrecks do
				standable("wingfall_graveyard", { p[1], p[2], p[3] })
				wide("wingfall_graveyard", 7, { { p[1], p[2] + 60, p[3] - 60 }, { p[1], p[2] + 10, p[3] - 12 } }, "Core")
				local core = Places.build("wingfall_graveyard")["Wreck" .. i].Core
				t.expect((core.CFrame.Position - world("wingfall_graveyard", { p[1], p[2] + 3, p[3] })).Magnitude < 10).toBe(true)
			end
		end)
	end)

	t.describe("The Long Silence", function()
		t.it("can be entered at the break and through the hole in its side", function()
			wide("long_silence", 7.5, { { -50, 14, -110 }, { -8, 8.5, -58 }, { 0, 8.5, -44 }, { 0, 8.5, 22 } })
			wide("long_silence", 7.5, { { 90, 10, 41 }, { 18, 10, 41 } })
		end)
		t.it("lets a walker reach the cabin, the sockets and the vault", function()
			wide("long_silence", 1.5, { { 0, 4, -44 }, { 0, 4, -10 }, { -15, 4, -10 } })
			wide("long_silence", 1.5, { { 0, 4, 10 }, { 0, 4, 26 }, { 14, 4, 30 }, { 14, 4, 54 }, { 6, 4, 58 }, { 6, 4, 72 } }, "Door")
		end)
		t.it("has room for players put out of the vault", function()
			for i = 1, 12 do
				local p = PlaceRules.vaultExit(i)
				standable("long_silence", { p[1], 0, p[3] })
			end
		end)
		t.it("has three cells on ground, three sockets, a door and a claim", function()
			t.expect(#tagged("long_silence", "PowerCell")).toBe(3)
			t.expect(#tagged("long_silence", "CellSocket")).toBe(3)
			t.expect(#tagged("long_silence", "VaultDoor")).toBe(2)
			t.expect(#tagged("long_silence", "VaultClaim")).toBe(1)
			for _, p in PlaceRules.ship.cells do
				standable("long_silence", { p[1] + 5.8, p[2], p[3] })
			end
		end)
		t.it("bars the door with teeth from both sides, which only are drawn", function()
			local sides = { [-1] = 0, [1] = 0 }
			for _, tooth in tagged("long_silence", "VaultTooth") do
				t.expect(tooth.CanCollide).toBe(false)
				t.expect(tooth:GetAttribute("Slide")).toBe(PlaceRules.ship.door.halfWidth)
				sides[tooth:GetAttribute("Side")] += 1
			end
			t.expect(sides[1] >= 3 and sides[-1] >= 3).toBe(true)
		end)
		t.it("lights the cables from the sockets with the reactor", function()
			local cables = 0
			for _, p in tagged("long_silence", "ShipPower") do
				if p.Name == "Cable" then
					cables += 1
					t.expect(p:GetAttribute("Need")).toBe(3)
				end
			end
			t.expect(cables).toBe(3)
		end)
		t.it("shuts the whole doorway", function()
			for _, x in { -7.9, -4, 0, 4, 7.9 } do
				local at = world("long_silence", { x, 8, 61 })
				local shut = false
				for _, leaf in tagged("long_silence", "VaultDoor") do
					shut = shut or distanceTo(leaf, at) < 0.01
				end
				t.expect(shut).toBe(true)
			end
		end)
		t.it("keeps the reactor's sign small on the screen close up", function()
			local sign = tagged("long_silence", "ShipSign")[1]:FindFirstChildOfClass("BillboardGui")
			local limit = sign.Label:FindFirstChildOfClass("UISizeConstraint")
			t.expect(limit.MaxSize.X <= 320 and limit.MaxSize.Y <= 60).toBe(true)
			t.expect(sign.Label.AnchorPoint.X).toBe(0.5) -- it shrinks around the middle
		end)
		t.it("has no outside of metal or glass, which flash white in the sun", function()
			for _, name in { "Hull", "Prow" } do
				for _, p in Places.build("long_silence")[name]:GetChildren() do
					t.expect(p.Material.Name == "Metal" or p.Material.Name == "Glass").toBe(false)
				end
			end
		end)
		t.it("is about 220 studs long", function()
			local near, far = math.huge, -math.huge
			for _, p in Places.parts("long_silence") do
				if p.CanCollide then
					for _, s in { -0.5, 0.5 } do
						local e = (p.CFrame * roblox.CFrame.new(0, 0, s * p.Size.Z)).Position
						local z = PlaceRules.toLocal("long_silence", { x = e.X, y = e.Y, z = e.Z })[3]
						near, far = math.min(near, z), math.max(far, z)
					end
				end
			end
			t.expect(far - near > 195 and far - near < 245).toBe(true)
		end)
	end)

	t.describe("Whisper Nebula", function()
		t.it("has its shards where they were looked at", function()
			local shards = Places.build("whisper_nebula").Gas:GetChildren()
			t.expect(#shards).toBe(68)
			t.expect((shards[1].CFrame.Position - V.new(-9064, 616, 1393)).Magnitude < 1).toBe(true)
		end)
		t.it("keeps thorns and shards well away from the heart", function()
			local heart = world("whisper_nebula", PlaceRules.nebula.heart)
			local region = Places.build("whisper_nebula")
			for _, name in { "Thorns", "Gas" } do
				for _, p in region[name]:GetChildren() do
					if distanceTo(p, heart) < 38 then
						error(`{p.Name} in {name} is {distanceTo(p, heart)} from the heart`, 0)
					end
				end
			end
		end)
		t.it("has a heart to fly into and stand in", function()
			local h = PlaceRules.nebula.heart
			wide("whisper_nebula", 7, { { h[1], h[2] + 4, h[3] - 70 }, { h[1], h[2] + 4, h[3] } })
			standable("whisper_nebula", { h[1], h[2] - 8.5, h[3] })
			t.expect(PlaceRules.inHeart(PlaceRules.toWorld("whisper_nebula", { h[1], h[2] - 5, h[3] }))).toBe(true)
		end)
	end)
end

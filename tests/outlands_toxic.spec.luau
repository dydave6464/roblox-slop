-- The Toxic Planet's outlands: its acid lies in hollows one can wade through and walk out of, its colours are
-- none of the Hydra's, and what throws or carries somebody ends on firm ground.
local roblox = require("@lune/roblox")

local World = require("./helpers/world")

local Data = require("../src/shared/OutlandsToxic")
local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local MoverRules = require("../src/shared/MoverRules")
local Relief = require("../src/shared/Relief")

local GRAVITY = 196.2 -- of the workspace
local V = roblox.Vector3
local WIDE = Layout.planets.toxic
-- The regions lie further out than their numbers say: the planet as each of them sees it (RegionBuilder).
local function own(regionId: string)
	for _, region in WIDE.regions do
		if region.id == regionId then
			local P = table.clone(WIDE)
			P.center = { x = WIDE.center.x + region.shift.x, y = WIDE.center.y, z = WIDE.center.z + region.shift.z }
			P.relief = WIDE.relief.inner
			return P, region
		end
	end
	error(regionId)
end
local height = WIDE.relief.inner.height

-- Walks from x, z outward in one direction until it stands above `level`: the steepest step up on the way.
local function wayOut(x: number, z: number, angle: number, level: number): (number?, number)
	local ux, uz, steepest, last = math.cos(angle), math.sin(angle), 0, height(x, z)
	for d = 2, 120, 2 do
		local h = height(x + ux * d, z + uz * d)
		steepest = math.max(steepest, (h - last) / 2)
		if h > level + 0.4 then
			return d, steepest
		end
		last = h
	end
	return nil, steepest
end

return function(t)
	local sheets = { { x = Data.marsh.x, z = Data.marsh.z, level = Data.marsh.level, sheet = Data.marsh.sheet }, { x = Data.lab.x, z = Data.lab.z, level = Data.lab.level, sheet = Data.lab.sheet } }
	for _, pool in Data.pools do
		table.insert(sheets, pool)
	end

	t.describe("The acid of the Toxic Planet", function()
		t.it("is at most three studs deep, everywhere", function()
			for _, s in sheets do
				local deepest = 0
				for x = -s.sheet, s.sheet, 3 do
					for z = -s.sheet, s.sheet, 3 do
						if x * x + z * z < s.sheet ^ 2 then
							deepest = math.max(deepest, s.level - height(s.x + x, s.z + z))
						end
					end
				end
				t.expect(deepest > 1 and deepest <= 3).toBe(true)
			end
		end)

		t.it("ends in the ground all round: no rim of a sheet hangs in the air", function()
			for _, s in sheets do
				for a = 0, 355, 5 do
					local x, z = s.x + math.cos(math.rad(a)) * s.sheet, s.z + math.sin(math.rad(a)) * s.sheet
					t.expect(height(x, z) > s.level).toBe(true)
					local dx, dz = Outlands.shiftAt("toxic", s.x, s.z)
					t.expect(WIDE.relief.at(x + dx, z + dz) ~= nil).toBe(true) -- on the region's own ground
				end
			end
		end)

		t.it("holds nobody: one walks out of it on every side", function()
			for _, s in sheets do
				for a = 0, 345, 15 do
					local d, steepest = wayOut(s.x + 1, s.z + 1, math.rad(a), s.level)
					t.expect(d ~= nil and steepest <= 1).toBe(true)
				end
			end
		end)

		t.it("lies outside the heartland and its arena", function()
			for _, s in sheets do
				t.expect(math.sqrt(s.x ^ 2 + s.z ^ 2) - s.sheet > Relief.HEART - 12).toBe(true)
			end
		end)
	end)

	t.describe("What stands in the Toxic Planet's outlands", function()
		local w = World.build()
		local all = w.root:FindFirstChild("toxic"):FindFirstChild("Outlands")

		t.it("lets everybody wade through the acid, and none of it looks like the Hydra's", function()
			local count = 0
			for _, d in all:GetDescendants() do
				if d.Name == "Acid" then
					count += 1
					t.expect(d.CanCollide).toBe(false)
					t.expect(d.CanQuery).toBe(false)
					t.expect((d.Color.G < 0.6 or d.Color.R > d.Color.G) and d.Material.Name == "Glass").toBe(true) -- the marks of the fight: 150, 255, 40, Neon
				end
			end
			t.expect(count).toBe(#sheets + #Data.wildPools)
		end)

		t.it("lays every pool of the wilds into ground that covers its rim, shallow and with a way out", function()
			local wide, problems = WIDE.relief.height, {}
			for _, s in Data.wildPools do
				local deepest = 0
				for x = -s.sheet, s.sheet, 3 do
					for z = -s.sheet, s.sheet, 3 do
						if x * x + z * z < s.sheet ^ 2 then
							deepest = math.max(deepest, s.level - wide(s.x + x, s.z + z))
						end
					end
				end
				local open, steepest = 0, 0
				for a = 0, 355, 5 do
					local ux, uz = math.cos(math.rad(a)), math.sin(math.rad(a))
					open += if wide(s.x + ux * s.sheet, s.z + uz * s.sheet) > s.level then 0 else 1
					for d = 0, s.sheet - 2, 2 do
						steepest = math.max(steepest, (wide(s.x + ux * (d + 2), s.z + uz * (d + 2)) - wide(s.x + ux * d, s.z + uz * d)) / 2)
					end
				end
				if deepest < 1 or deepest > 3 or open > 0 or steepest > 1.8 then
					table.insert(problems, string.format("%s at %.0f, %.0f: %.1f deep, %d open, steepest %.2f", s.kind, s.x, s.z, deepest, open, steepest))
				end
			end
			if #problems > 0 then
				error(table.concat(problems, "\n"), 0)
			end
		end)

		t.it("fills the gorge from sill to sill, no deeper than one can wade", function()
			local wide = WIDE.relief.height
			for i, one in Data.gorge do
				local dx, dz = one.to[1] - one.from[1], one.to[2] - one.from[2]
				local wet, deepest = 0, 0
				for s = 0.2, 0.85, 0.05 do
					local depth = one.level - wide(one.from[1] + dx * s, one.from[2] + dz * s)
					wet += if depth > 0.5 then 1 else 0
					deepest = math.max(deepest, depth)
				end
				t.expect(wet >= 12 and deepest <= 3.2).toBe(true)
				-- the sill stands over the acid, and one steps down into the next stretch and up again
				t.expect(wide(one.to[1], one.to[2]) > one.level + 0.5).toBe(true)
				local next = Data.gorge[i + 1]
				if next then
					local nx, nz = next.to[1] - next.from[1], next.to[2] - next.from[2]
					local long, last = math.sqrt(nx * nx + nz * nz), nil
					for d = 0, 40, 2 do
						local h = wide(next.from[1] + nx * d / long, next.from[2] + nz * d / long)
						t.expect(last == nil or math.abs(h - last) / 2 < 1.4).toBe(true)
						last = h
					end
				end
			end
		end)

		t.it("throws one up from the ground onto a cap, and from there onto the giant's", function()
			local P = own("giant_mushrooms")
			local drums = {}
			for _, inst in w.tags.Bouncer do
				if inst:IsDescendantOf(all) then
					table.insert(drums, inst)
				end
			end
			t.expect(#drums).toBe(2)
			table.sort(drums, function(a, b)
				return a.CFrame.Y < b.CFrame.Y
			end)
			local low, high = drums[1], drums[2]
			t.expect(low.CFrame.Y + low:GetAttribute("Height") > high.CFrame.Y + 6).toBe(true)
			local giant = Data.mushrooms[1]
			local top = P.groundY + giant.y + giant.h
			t.expect(high.CFrame.Y + high:GetAttribute("Height") > top + 12).toBe(true)
			-- near enough to walk over in the air, and not under the giant's rim
			local dx, dz = high.CFrame.X - P.center.x - giant.x - giant.lean[1], high.CFrame.Z - P.center.z - giant.z - giant.lean[2]
			local gap = math.sqrt(dx * dx + dz * dz) - giant.r * 1.1
			t.expect(gap > 2 and gap < 14).toBe(true)
			-- walking on in the air one comes down on a cap: the way up is free, a slab lies under the way down
			local first = Data.mushrooms[2]
			for _, hop in { { low, high.CFrame.Position, P.groundY + first.y + first.h - first.r * 0.5 }, { high, V.new(high.CFrame.X - dx, 0, high.CFrame.Z - dz), top - giant.r * 0.5 } } do
				local from, throw = hop[1].CFrame.Position, hop[1]:GetAttribute("Height")
				local flat = ((hop[2] - from) * V.new(1, 0, 1)).Unit
				local speed = MoverRules.launchSpeed(throw, GRAVITY)
				for _, walk in { 13, 14.5, 16 } do
					local landed = nil
					for s = 0.02, 2 * speed / GRAVITY, 0.005 do
						local feet = from + flat * walk * s + V.new(0, speed * s - GRAVITY / 2 * s * s, 0)
						for _, d in all:FindFirstChild("giant_mushrooms"):GetChildren() do
							if landed == nil and d ~= hop[1] and d:IsA("BasePart") and d.CanCollide then
								local rising = s < speed / GRAVITY
								local p, half = d.CFrame:PointToObjectSpace(feet + V.new(0, if rising then 5 else 0, 0)), d.Size / 2
								local slope = d.ClassName ~= "WedgePart" or p.Y / half.Y <= p.Z / half.Z
								if slope and math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
									landed = if rising then -math.huge else feet.Y
								end
							end
						end
					end
					t.expect(landed ~= nil and landed > hop[3]).toBe(true)
				end
			end
		end)

		t.it("leaves the air over both skins free, as high as they throw the tallest avatar", function()
			for _, skin in w.tags.Bouncer do
				if skin:IsDescendantOf(all) then
					local at = skin.CFrame.Position
					for _, d in all:GetDescendants() do
						if d:IsA("BasePart") and d ~= skin and d.CFrame.Y > at.Y + 3 then
							-- the nearest the part comes to the column over the skin
							local reach = d.Size.Magnitude / 2
							local far = math.sqrt((d.CFrame.X - at.X) ^ 2 + (d.CFrame.Z - at.Z) ^ 2)
							if far < reach + 7.5 and d.CFrame.Y - reach < at.Y + skin:GetAttribute("Height") + 9 then
								for up = 3, skin:GetAttribute("Height") + 9, 1.5 do
									for _, r in { 0, 3.5, 7 } do
										for a = 0, 330, 30 do
											local p = d.CFrame:PointToObjectSpace(at + V.new(math.cos(math.rad(a)) * r, up, math.sin(math.rad(a)) * r))
											local half = d.Size / 2 + V.new(0.5, 0.5, 0.5)
											if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
												error(`{d.ClassName} at {d.CFrame.Position - at} stands over the skin`, 0)
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end)

		t.it("breathes out of the hive without a touch: small and tall, from everywhere on the vent", function()
			local P = own("hive_hills")
			local vent = nil
			for _, inst in w.tags.Geyser do
				if inst:IsDescendantOf(all:FindFirstChild("hive_hills")) then
					vent = inst
				end
			end
			local hive, holes = Data.hive, {}
			for _, stamp in Data.stamps do
				if stamp.shaft or stamp.hall or stamp.ball and stamp.mat == "Air" then
					table.insert(holes, stamp)
				end
			end
			-- is this point of the air dug out, or above the hill?
			local function open(x: number, y: number, z: number): boolean
				if y > height(x, z) then
					return true
				end
				for _, h in holes do
					if h.shaft and y >= h.shaft[2] + 4 and y <= h.top and (x - h.shaft[1]) ^ 2 + (z - h.shaft[3]) ^ 2 < h.r ^ 2 then
						return true
					elseif h.ball and (x - h.ball[1]) ^ 2 + (y - h.ball[2]) ^ 2 + (z - h.ball[3]) ^ 2 < h.r ^ 2 then
						return true
					elseif h.hall and y >= h.hall[2] and y <= h.height / 2 and (x - h.hall[1]) ^ 2 + (z - h.hall[3]) ^ 2 < h.r ^ 2 then
						return true
					end
				end
				return false
			end
			local up, to = vent:GetAttribute("Height"), vent:GetAttribute("Target")
			local tx, ty, tz = to.X - P.center.x, to.Y - P.groundY, to.Z - P.center.z
			t.expect(math.abs(ty - height(tx, tz)) < 0.5).toBe(true)
			for _, body in { { 5.5, 1.2 }, { 9, 2 } } do -- how tall, and half as wide
				for r = 0, vent:GetAttribute("Radius"), 1 do
					for a = 0, 345, 15 do
						local x0, z0 = hive.shaft[1] + math.cos(math.rad(a)) * r, hive.shaft[3] + math.sin(math.rad(a)) * r
						local seconds = MoverRules.flightTime(up, ty, GRAVITY)
						local speed = MoverRules.launchSpeed(up, GRAVITY)
						for s = 0, seconds - 0.02, 0.01 do
							local x, y, z = x0 + (tx - x0) * s / seconds, speed * s - GRAVITY / 2 * s * s, z0 + (tz - z0) * s / seconds
							for b = 0, 315, 45 do
								local bx, bz = x + math.cos(math.rad(b)) * body[2], z + math.sin(math.rad(b)) * body[2]
								for _, high in { 0.3, body[1] / 2, body[1] } do
									-- the hall's floor runs under the shaft's foot, its wall gives way to the shaft 4 studs up
									if y + high > 4 and not open(bx, y + high, bz) then
										error(string.format("%.1f tall, from %.0f studs at %d degrees: rock at %.1f, %.1f, %.1f", body[1], r, a, bx, y + high, bz), 0)
									end
								end
							end
						end
					end
				end
			end
			-- and it puts one down beside the hole, not over it
			for a = 0, 330, 30 do
				local x, z = tx + math.cos(math.rad(a)) * 2, tz + math.sin(math.rad(a)) * 2
				for _, h in holes do
					local at = h.shaft or h.ball
					t.expect(at == nil or at[2] > ty + 20 or (x - at[1]) ^ 2 + (z - at[3]) ^ 2 > h.r ^ 2).toBe(true)
				end
			end
		end)

		t.it("builds a region alone just as it does beside the others", function()
			local Kit, Regions = w.load("RegionBuilder"), w.load("RegionsToxic")
			for _, region in WIDE.regions do
				local P = own(region.id)
				local alone, beside = roblox.Instance.new("Folder"), all:FindFirstChild(region.id)
				Regions.build({ [region.id] = { region = region, folder = alone } }, P, nil, nil, Kit)
				local count = 0
				for _, child in alone:GetChildren() do
					count += 1
					local twin = false
					for _, other in beside:GetChildren() do
						-- the tag of lights that sleep far away is set afterwards, for all regions together
						twin = twin or string.gsub(World.lines(w, other), " #NearOnly", "") == World.lines(w, child)
					end
					t.expect(twin).toBe(true)
				end
				t.expect(count > 40).toBe(true)
			end
		end)

		-- The parts that make the look of a body, by the sight they stand in and what they are.
		local function bodies(sight: string, wanted)
			local found = {}
			for _, d in all:FindFirstChild(sight, true):GetDescendants() do
				if d:IsA("BasePart") and wanted(d) then
					table.insert(found, d)
				end
			end
			return found
		end
		-- Does something solid lie at this point? (Balls and slices of round bodies: their inside is enough.)
		local function firm(sight: string, p): boolean
			return #bodies(sight, function(d)
				local o = d.CFrame:PointToObjectSpace(p)
				return d.CanCollide and math.abs(o.X) < d.Size.X / 2 and math.abs(o.Y) < d.Size.Y / 2 and math.abs(o.Z) < d.Size.Z / 2
			end) > 0
		end

		t.it("lets nobody walk into a body that looks solid", function()
			local function mesh(d)
				return d:FindFirstChildOfClass("SpecialMesh") ~= nil
			end
			local head = bodies("shed_skin", function(d)
				return mesh(d) and d.Material.Name == "Glass" and d.Transparency < 0.5
			end)
			local domes = bodies("burst_tanks", function(d)
				return mesh(d) and d.Material.Name == "Metal"
			end)
			local slime = bodies("cage_fungus", function(d)
				return mesh(d) and d.Material.Name == "Neon"
			end)
			t.expect(#head).toBe(1)
			t.expect(#domes).toBe(2)
			t.expect(#slime).toBe(1)
			for _, one in { { "shed_skin", head[1] }, { "burst_tanks", domes[1] }, { "burst_tanks", domes[2] }, { "cage_fungus", slime[1] } } do
				local sight, body = one[1], one[2]
				local half = body.Size / 2
				for _, axis in { "X", "Y", "Z" } do
					for _, side in { -0.7, 0, 0.7 } do -- from its middle out toward every side
						local o = V.new(if axis == "X" then side * half.X else 0, if axis == "Y" then side * half.Y else 0, if axis == "Z" then side * half.Z else 0)
						t.expect(firm(sight, body.CFrame * o)).toBe(true)
					end
				end
			end
			-- the shells of the skin stay open: one sees that nothing is in the way
			local shells = bodies("shed_skin", function(d)
				return mesh(d) and d.Material.Name == "Glass" and not (d == head[1])
			end)
			t.expect(#shells > 3).toBe(true)
			for _, d in shells do
				t.expect(d.Transparency >= 0.65).toBe(true)
			end
		end)

		-- shapes of many slabs that cast as a whole, small slabs too: how many parts each has
		local WHOLE = { CapSlab = 88, JawSlab = 28, Crown = 4, Slide = 3, WalkerLeg = 30, WalkerHead = 1, Snout = 1 }

		t.it("lets a shape of many slabs cast a whole shadow or none, never a torn one", function()
			local count = {}
			for _, d in all:GetDescendants() do
				if d:IsA("BasePart") and WHOLE[d.Name] then
					count[d.Name] = (count[d.Name] or 0) + 1
					t.expect(d.CastShadow).toBe(true)
				end
			end
			t.expect(count).toEqual(WHOLE)
			-- the small caps: their slabs are the other solid wedges among the mushrooms
			local small = bodies("giant_mushrooms", function(d)
				return d.ClassName == "WedgePart" and d.CanCollide and d.Name ~= "CapSlab" and not d:FindFirstAncestor("Nodes")
			end)
			t.expect(#small >= 36).toBe(true)
			for _, list in { small, bodies("shed_skin", function(d)
				return not d:FindFirstAncestor("Nodes")
			end), bodies("spore_chimneys", function(d)
				return d.Name == "Shelf"
			end), bodies("rotten_stump", function(d)
				return d.Name == "Shelf"
			end) } do
				t.expect(#list > 0).toBe(true)
				for _, d in list do
					t.expect(d.CastShadow and d.Transparency < 1).toBe(false)
				end
			end
		end)

		t.it("lets only large shapes cast a shadow", function()
			local count, folders = 0, {}
			for _, region in WIDE.regions do
				table.insert(folders, all:FindFirstChild(region.id))
			end
			for _, sight in WIDE.wilds.sights do
				table.insert(folders, (all:FindFirstChild(sight.id, true)))
			end
			t.expect(#folders).toBe(16)
			for _, folder in folders do
				for _, d in folder:GetDescendants() do -- minerals, chests and landing pads are built elsewhere
					if d:IsA("BasePart") and d.CastShadow and d.Transparency < 1 and not d:FindFirstAncestor("Nodes") and not d:FindFirstAncestor("Chest") and d.Name ~= "RestPad" then
						count += 1
						local long = math.max(d.Size.X, d.Size.Y, d.Size.Z)
						local wide = d.Size.X + d.Size.Y + d.Size.Z - long - math.min(d.Size.X, d.Size.Y, d.Size.Z)
						if not (long >= 20 and wide >= 6 or WHOLE[d.Name]) then
							error(`{d:GetFullName()} {d.Size}`, 0)
						end
					end
				end
			end
			t.expect(count > 150 and count <= 200).toBe(true)
		end)

		t.it("leads its path past every chest, 8 studs or more from its middle line", function()
			local path = WIDE.wilds.path
			t.expect(#path > 30).toBe(true)
			for _, region in WIDE.regions do
				local chest, least = region.spot.chest, math.huge
				local x, z = chest.x, chest.z
				for i, a in path do
					local b = path[i % #path + 1]
					local ax, az, bx, bz = a.x, a.z, b.x, b.z
					local dx, dz = bx - ax, bz - az
					local s = math.clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
					least = math.min(least, math.sqrt((x - ax - dx * s) ^ 2 + (z - az - dz * s) ^ 2))
				end
				-- not so far either that the two are not in the same numbers
				if least < 8 or least > 150 then
					error(`{region.id}: {least}`, 0)
				end
			end
		end)

		t.it("holds the beast's tail on its back", function()
			local first, starts = Data.bones.tail[1], {}
			for _, stamp in Data.wilds.stamps do
				if stamp.arch and stamp.arch[2][1] == first[1] and stamp.arch[2][3] == first[3] then
					table.insert(starts, stamp)
				end
			end
			t.expect(#starts).toBe(1)
			local from, r = starts[1].arch[1], starts[1].r
			local least = math.huge
			for _, stamp in Data.wilds.stamps do
				if stamp.ball and stamp.mat == starts[1].mat then
					local b = stamp.ball -- an arch hangs its own thickness under its points
					least = math.min(least, math.sqrt((from[1] - b[1]) ^ 2 + (from[2] - r - b[2]) ^ 2 + (from[3] - b[3]) ^ 2))
				end
			end
			t.expect(least < 2).toBe(true) -- its end sits inside the first knob of the back
		end)

		t.it("lets the slide end on the ground, clear of the acid", function()
			local slabs = {}
			for _, d in all:GetDescendants() do
				if d.Name == "Slide" then
					table.insert(slabs, d)
				end
			end
			t.expect(#slabs).toBe(3)
			local last = slabs[1]
			for _, slab in slabs do
				last = if slab.CFrame.Y < last.CFrame.Y then slab else last
			end
			local foot = last.CFrame.Position + last.CFrame.LookVector * (last.Size.Z / 2)
			local ground = Layout.groundHeight("toxic", foot.X, foot.Z)
			t.expect(math.abs(foot.Y - ground) < 3).toBe(true)
			t.expect(ground > WIDE.groundY + Data.lab.level + 1).toBe(true)
		end)

		t.it("gives every mouth of a hive its comb inside the planet", function()
			for _, m in Data.mouths do
				local dx, dz = Outlands.shiftAt("toxic", m.x, m.z)
				t.expect(WIDE.relief.at(m.x + dx, m.z + dz) ~= nil).toBe(true)
				t.expect(m.y > height(m.x, m.z) + m.r * 0.5).toBe(true)
			end
		end)
	end)
end

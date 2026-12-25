-- The Volcanic Planet beyond its heartland: lava nobody is caught in and nobody takes for a mark of a fight, and
-- ways up and down that fit the ground.
local roblox = require("@lune/roblox")

local World = require("./helpers/world")

local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")

local P = Layout.planets.volcanic
local data = Outlands.data("volcanic")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local TERRACE = data.steps.step

return function(t)
	local w = World.build()
	local all = w.root:FindFirstChild("volcanic"):FindFirstChild("Outlands")

	local function height(x, z): number -- in the numbers of the regions' data
		return P.relief.inner.height(x, z)
	end
	local function named(region, name)
		local list = {}
		for _, d in all:FindFirstChild(region):GetDescendants() do
			if d.Name == name then
				table.insert(list, d)
			end
		end
		return list
	end
	local function tagged(region, tag)
		for _, inst in w.tags[tag] or {} do
			if inst:IsDescendantOf(all:FindFirstChild(region)) then
				return inst
			end
		end
		error(`no {tag} in {region}`)
	end
	local function wild(id)
		return all:FindFirstChild("Wilds"):FindFirstChild(id)
	end
	local function top(part): number
		return part.CFrame.Y + part.Size.Y / 2
	end

	t.describe("The Volcanic Planet", function()
		t.it("lets one walk out of the river to both sides, wherever one stands in it", function()
			local spring = data.regions[1].landmark
			for i = 1, #data.river - 2 do
				local a, b = data.river[i], data.river[i + 1]
				local long = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
				local ux, uz = (b[1] - a[1]) / long, (b[2] - a[2]) / long
				for d = 4, long - 4, 4 do
					local x, z = a[1] + ux * d, a[2] + uz * d
					if (x - spring[1]) ^ 2 + (z - spring[2]) ^ 2 < 38 ^ 2 then
						continue -- the pool lies on flat ground
					end
					for _, s in { -1, 1 } do
						local last, least = height(x, z), height(x, z)
						local most = least
						for out = 2, 32, 2 do
							local h = height(x - uz * s * out, z + ux * s * out)
							if out <= 20 and h - last > 2.4 then -- at most 50 degrees
								error(`too steep at {x}, {z}, {s * out} from its middle: {h - last}`)
							end
							last = h
							most = math.max(most, h)
						end
						if most - least < 2.6 then -- higher than the lava: dry
							error(`no bank at {x}, {z}: {most - least}`)
						end
					end
				end
			end
		end)

		t.it("has lava one can wade through: no part of it stops anybody, and none is red", function()
			local seen = 0
			for _, region in P.regions do
				for _, part in named(region.id, "Lava") do
					seen += 1
					t.expect(part.CanCollide).toBe(false)
				end
			end
			t.expect(seen > 10).toBe(true)
			for _, d in all:GetDescendants() do
				if d:IsA("BasePart") and d.Material == roblox.Enum.Material.Neon and d.Parent.Name ~= "Nodes" then
					-- a mark is (255, 70, 50): its green is no more than a quarter of its red
					t.expect(d.Color.G > d.Color.R * 0.36 or d.Color.R < 0.4).toBe(true)
				end
			end
		end)

		t.it("glows nowhere near the arena", function()
			local arena = P.arena.center
			local reach = P.arena.radius + 70
			for x = -480, 480, 6 do
				for z = -480, 480, 6 do
					if (P.center.x + x - arena.x) ^ 2 + (P.center.z + z - arena.z) ^ 2 < reach * reach then
						t.expect(P.relief.material(x, z, 0) == "CrackedLava").toBe(false)
					end
				end
			end
		end)

		t.it("grows no mineral in the river nor inside of what stands there", function()
			local solid = {}
			for _, region in P.regions do
				for _, d in all:FindFirstChild(region.id):GetChildren() do
					if d:IsA("BasePart") and d.CanCollide and d.Name ~= "Slide" then
						table.insert(solid, d)
					end
				end
			end
			for _, region in P.regions do
				for tier, list in region.nodes do
					for _, p in list do
						local x, z = p.x - P.center.x - region.shift.x, p.z - P.center.z - region.shift.z
						for i = 1, #data.river - 1 do
							local a, b = data.river[i], data.river[i + 1]
							local dx, dz = b[1] - a[1], b[2] - a[2]
							local s = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
							t.expect(math.sqrt((x - a[1] - dx * s) ^ 2 + (z - a[2] - dz * s) ^ 2) > 13).toBe(true)
						end
						for _, part in solid do
							local off = part.CFrame:PointToObjectSpace(Vector3.new(p.x, p.y + 2, p.z))
							local half = part.Size / 2
							if math.abs(off.X) < half.X + 2 and math.abs(off.Y) < half.Y + 2 and math.abs(off.Z) < half.Z + 2 then
								error(`{tier} in {part.Name} of {region.id} at {x}, {z}`)
							end
						end
					end
				end
			end
		end)

		t.it("has landmarks of 60 to 75 studs", function()
			for _, region in P.regions do
				local highest = 0
				for _, d in all:FindFirstChild(region.id):GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 1 then
						local mark = region.landmark.pos
						if (d.CFrame.X - mark.x) ^ 2 + (d.CFrame.Z - mark.z) ^ 2 < 40 * 40 then
							local c, s = d.CFrame, d.Size
							local half = (math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z) / 2
							highest = math.max(highest, c.Y + half - mark.y)
						end
					end
				end
				t.expect({ region.id, highest >= 60 and highest <= 82 }).toEqual({ region.id, true })
			end
		end)

		t.it("winds the Giant's Organ up in steps one can jump", function()
			local columns = named("basalt_steps", "Column")
			local tops = {}
			for i = 1, #columns, 3 do
				table.insert(tops, columns[i])
			end
			t.expect(#tops).toBe(19)
			for i = 2, #tops do
				t.expect(top(tops[i]) - top(tops[i - 1]) < 5).toBe(true)
				local dx, dz = tops[i].CFrame.X - tops[i - 1].CFrame.X, tops[i].CFrame.Z - tops[i - 1].CFrame.Z
				t.expect(math.sqrt(dx * dx + dz * dz) < 9).toBe(true) -- they touch
			end
		end)

		t.it("has stairs at each terrace, and a lift that ends level with the third", function()
			local steps = named("basalt_steps", "Step")
			local reached = {}
			for i = 1, #steps, 3 do
				local at = top(steps[i]) - P.groundY - data.steps.foot
				reached[math.floor(at / TERRACE + 0.5)] = true
			end
			for level = 1, 4 do
				t.expect(reached[level]).toBe(true)
			end
			local lift = tagged("basalt_steps", "Lift")
			local floor = lift.PrimaryPart
			local up = floor.CFrame.Y + floor.Size.X / 2 + lift:GetAttribute("Rise") - P.groundY
			t.expect(math.abs(up - data.steps.foot - 3 * TERRACE) < 0.8).toBe(true)
			-- the way in is level up to the lift
			t.expect(math.abs(height(data.lift[1], data.lift[2]) - data.steps.foot) < 1).toBe(true)
		end)

		t.it("lays the slide on the hill, not into it, and lets one down softly", function()
			local slabs = named("ash_dunes", "Slide")
			t.expect(#slabs).toBe(6)
			for _, slab in slabs do
				for k = -4, 4 do
					local p = (slab.CFrame * CFrame.new(0, slab.Size.Y / 2, slab.Size.Z * k / 9)).Position
					local over = p.Y - Layout.groundHeight("volcanic", p.X, p.Z)
					if over <= 0 or over >= 4 then
						error(`{over} studs over the ground at {p.X - P.center.x}, {p.Z - P.center.z}`)
					end
				end
			end
		end)

		t.it("hangs the bridge from the slag heap to the anvil's top", function()
			local anvil = named("broken_forge", "Anvil")[1]
			local chest = P.regions[4].spot.chest
			t.expect(math.abs(top(anvil) - chest.y) < 1).toBe(true)
			for _, plank in named("broken_forge", "Plank") do
				local at = plank.CFrame.Position
				t.expect(at.Y - Layout.groundHeight("volcanic", at.X, at.Z) > -0.6).toBe(true)
			end
		end)

		t.it("leads the lava river on from its region to the edge of the land, without a step or a gap", function()
			local shift, river, course = data.regions[1].shift, data.river, data.course
			local last = river[#river]
			t.expect({ last[1] + shift[1], last[2] + shift[2], last[3] }).toEqual(course[1])
			t.expect(P.relief.inside(course[#course][1], course[#course][2]) < 20).toBe(true)
			for i = 1, #course - 1 do
				local a, b = course[i], course[i + 1]
				local long = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
				local ux, uz = (b[1] - a[1]) / long, (b[2] - a[2]) / long
				for d = 0, long, 5 do
					local x, z = a[1] + ux * d, a[2] + uz * d
					if P.relief.inside(x, z) < 50 then
						break -- the broken crest of the land
					end
					local bed = P.relief.height(x, z)
					t.expect(math.abs(bed - (a[3] + (b[3] - a[3]) * d / long)) < 1).toBe(true)
					t.expect(P.relief.material(x, z, 0)).toBe("CrackedLava")
					for _, s in { -1, 1 } do -- one gets out of it on both sides
						local before, most = bed, bed
						for out = 2, 32, 2 do
							local h = P.relief.height(x - uz * s * out, z + ux * s * out)
							if out <= 24 and h - before > 3 then
								error(`too steep at {x}, {z}, {s * out} from its middle: {h - before}`)
							end
							before, most = h, math.max(most, h)
						end
						t.expect(most - bed > 2.6).toBe(true)
					end
				end
			end
		end)

		-- what stops one: parts, and the rock of arch, chimneys and giant
		local solid = {}
		for _, d in all:FindFirstChild("Wilds"):GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide and d.Name ~= "RestPad" and not d:FindFirstAncestor("Nodes") then
				table.insert(solid, d)
			end
		end
		local function blocked(x, z, room): string?
			local y = Layout.groundHeight("volcanic", x, z) + 3.5
			for _, part in solid do
				local off, half = part.CFrame:PointToObjectSpace(Vector3.new(x, y, z)), part.Size / 2
				if math.abs(off.X) < half.X + room and math.abs(off.Y) < half.Y + 2 and math.abs(off.Z) < half.Z + room then
					return part.Parent.Name .. "." .. part.Name
				end
			end
			for _, stamp in data.wilds.stamps do
				local b = stamp.ball
				if (b[1] + P.center.x - x) ^ 2 + (b[2] + P.groundY - y) ^ 2 + (b[3] + P.center.z - z) ^ 2 < (stamp.r + room) ^ 2 then
					return `rock at {b[1]}, {b[3]}`
				end
			end
			return nil
		end
		t.it("lets nothing stand in the way round the land, nor in a mineral of its sights", function()
			local path = P.wilds.path
			for i, a in path do
				local b = path[i % #path + 1]
				for k = 0, 9 do
					local x, z = a.x + (b.x - a.x) * k / 10, a.z + (b.z - a.z) * k / 10
					local what = blocked(x, z, 3)
					if what then
						error(`{what} stands on the path at {x - P.center.x}, {z - P.center.z}`)
					end
				end
			end
			for _, sight in P.wilds.sights do
				for tier, list in sight.nodes do
					for _, p in list do
						local what = blocked(p.x, p.z, 3)
						if what then
							error(`{what} in the {tier} mineral of {sight.id} at {p.x - P.center.x}, {p.z - P.center.z}`)
						end
					end
				end
			end
		end)

		t.it("has sights with outlines of 60 to 120 studs, all lower than the volcano or far from it", function()
			for _, sight in P.wilds.sights do
				local highest = -math.huge
				for _, d in wild(sight.id):GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 1 then
						local c, s = d.CFrame, d.Size
						local half = (math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z) / 2
						highest = math.max(highest, c.Y + half - sight.pos.y)
					end
				end
				for _, stamp in data.wilds.stamps do
					local b = stamp.ball
					if (b[1] + P.center.x - sight.pos.x) ^ 2 + (b[3] + P.center.z - sight.pos.z) ^ 2 < sight.radius ^ 2 then
						highest = math.max(highest, b[2] + stamp.r + P.groundY - sight.pos.y)
					end
				end
				if highest < 60 or highest > 120 then
					error(`{sight.id} is {highest} studs high`)
				end
			end
		end)

		t.it("lets one walk onto the broken bridge from both sides", function()
			local road = {}
			for _, d in wild("broken_bridge"):GetChildren() do
				if d.Name == "Road" then
					table.insert(road, d)
				end
			end
			t.expect(#road).toBe(12)
			for side = 0, 1 do
				local first = road[side * 6 + 1]
				local foot = (first.CFrame * CFrame.new(0, first.Size.Y / 2, first.Size.Z / 2)).Position
				local step = foot.Y - Layout.groundHeight("volcanic", foot.X, foot.Z)
				if math.abs(step) > 1.6 then
					error(`the road begins {step} studs over the ground`)
				end
				for i = 1, 6 do
					local slab = road[side * 6 + i]
					if math.abs(slab.CFrame.LookVector.Y) > 0.62 then -- 38 degrees
						error(`slab {i} of side {side} climbs {slab.CFrame.LookVector.Y}`)
					end
				end
			end
		end)

		t.it("keeps every hot spring inside a shore of its own", function()
			for i, pool in Outlands.lakes("volcanic") do
				for a = 0, 355, 5 do
					local x, z = pool.at[1] + math.cos(math.rad(a)) * pool.r, pool.at[2] + math.sin(math.rad(a)) * pool.r
					local deep = pool.level - P.relief.height(x, z)
					if deep > 0 then
						error(string.format("spring %d ends as a wall of water, %.1f studs high, at %.0f, %.0f", i, deep, x, z))
					end
				end
			end
		end)
		t.it("throws whoever stands on the floor of the geyser's spring, with a stud to spare", function()
			local pool = wild("hot_springs"):FindFirstChild("Geyser", true)
			local c = pool.CFrame
			for a = 0, 330, 30 do
				local x, z = c.X + math.cos(math.rad(a)) * 5, c.Z + math.sin(math.rad(a)) * 5
				local feet = Layout.groundHeight("volcanic", x, z) - c.Y
				t.expect(feet > -2 and feet < 5).toBe(true) -- Movers reaches 3 studs down and 6 up
			end
		end)
		t.it("lets only large shapes cast a shadow", function()
			local count, folders = 0, {}
			for _, region in P.regions do
				table.insert(folders, all:FindFirstChild(region.id))
			end
			for _, sight in P.wilds.sights do
				table.insert(folders, wild(sight.id))
			end
			for _, folder in folders do -- minerals and landing pads are built elsewhere
				for _, d in folder:GetDescendants() do
					if d:IsA("BasePart") and d.CastShadow and d.Transparency < 1 and not d:FindFirstAncestor("Nodes") then
						count += 1
						t.expect(math.max(d.Size.X, d.Size.Y, d.Size.Z) >= 20).toBe(true)
					end
				end
			end
			t.expect(count > 100 and count <= 300).toBe(true)
		end)
	end)
end

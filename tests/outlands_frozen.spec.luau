-- The outlands of the Frozen Planet: ground in turns instead of a white plate, a slide that ends on safe snow,
-- ways in and out that nothing blocks.
local World = require("./helpers/world")

local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local Relief = require("../src/shared/Relief")

local P = Layout.planets.frozen
local data = Outlands.data("frozen")
local slide = data.slide
-- the ground on which the regions were made: they have been moved outward since, each with its piece of it
local inner = P.relief.inner

local function flat(ax, az, bx, bz): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- the material as Ground writes it
local function materialAt(x, z): string
	local h = P.relief.height
	local sx, sz = (h(x + 4, z) - h(x - 4, z)) / 8, (h(x, z + 4) - h(x, z - 4)) / 8
	return P.relief.material(x, z, math.sqrt(sx * sx + sz * sz))
end

-- Counted along a way { x, z }: calls look(x, z, studs since the last one) about every `step` studs.
local function along(way, step: number, look)
	for i = 1, #way - 1 do
		local a, b = way[i], way[i + 1]
		local long = flat(a[1], a[2], b[1], b[2])
		local steps = math.ceil(long / step)
		for k = if i == 1 then 0 else 1, steps do
			look(a[1] + (b[1] - a[1]) * k / steps, a[2] + (b[2] - a[2]) * k / steps, long / steps)
		end
	end
end
-- The steepest place of the ground `height` along a way, in studs a stud.
local function steepest(height, way): number
	local last, most = nil, 0
	along(way, 2, function(x, z, step)
		local h = height(x, z)
		most = if last then math.max(most, math.abs(h - last) / step) else most
		last = h
	end)
	return most
end

local V3 = require("@lune/roblox").Vector3

return function(t)
	local w = World.build()
	local all = w.root:FindFirstChild("frozen"):FindFirstChild("Outlands")

	-- Solid parts whose box reaches into a ball, without those named in `but`, or without the minerals.
	local function solidNear(pos, radius: number, but, noMinerals: boolean?)
		local found = {}
		for _, d in all:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide and not table.find(but or {}, d.Name) and not (noMinerals and d:FindFirstAncestor("Nodes")) then
				local off = d.CFrame:PointToObjectSpace(pos)
				local half = d.Size / 2
				local dx = math.max(math.abs(off.X) - half.X, 0)
				local dy = math.max(math.abs(off.Y) - half.Y, 0)
				local dz = math.max(math.abs(off.Z) - half.Z, 0)
				if dx * dx + dy * dy + dz * dz < radius * radius then
					table.insert(found, d.Name)
				end
			end
		end
		return found
	end
	-- x, z in the numbers of the data file, y over the heartland, to where it is in the world
	local function world(x, y, z)
		local dx, dz = Outlands.shiftAt("frozen", x, z)
		return V3.new(P.center.x + x + dx, P.groundY + y, P.center.z + z + dz)
	end
	local function wild(x, y, z)
		return V3.new(P.center.x + x, P.groundY + y, P.center.z + z)
	end
	local function regionOf(id: string)
		for _, region in P.regions do
			if region.id == id then
				return region
			end
		end
		error(id)
	end

	t.describe("The ground of the Frozen Planet", function()
		t.it("leaves the heartland as it was: snow and glacier, nothing bumpy out to its edge", function()
			for a = 0, 359, 2 do
				for d = 0, 240, 6 do
					local m = materialAt(math.cos(math.rad(a)) * d, math.sin(math.rad(a)) * d)
					t.expect(Relief.BUMPY[m]).toBeNil()
					if d < 120 then
						t.expect(m == "Snow" or m == "Glacier").toBe(true)
					end
				end
			end
			t.expect(Relief.HEART >= 240).toBe(true)
		end)

		t.it("is four lands, each of a colour of its own and none of one colour only", function()
			for _, quarter in data.wilds.quarters do
				local count, total = {}, 0
				for a = quarter.from + 12, quarter.to - 12, 2 do
					for d = 300, 1380, 12 do
						local x, z = math.cos(math.rad(a)) * d, math.sin(math.rad(a)) * d
						if not P.relief.at(x, z) then
							local m = materialAt(x, z)
							count[m] = (count[m] or 0) + 1
							total += 1
						end
					end
				end
				local first, kinds = nil, 0
				for m, n in count do
					first = if not first or n > count[first] then m else first
					kinds += if n / total > 0.05 then 1 else 0
				end
				t.expect(first).toBe(quarter.ground)
				t.expect(count[first] / total < 0.7).toBe(true)
				t.expect(kinds >= 2).toBe(true)
			end
		end)

		t.it("hides the ice that keeps minerals away: none of it stands out of the ground", function()
			local hidden = 0
			for _, stamp in data.stamps do
				if stamp.ball and stamp.mat ~= "Air" and stamp.ball[2] < 0 then
					hidden += 1
					local x, y, z = table.unpack(stamp.ball)
					for a = 0, 330, 30 do
						for d = 0, stamp.r, 2 do
							local top = y + math.sqrt(stamp.r ^ 2 - d * d)
							t.expect(top < inner.height(x + math.cos(math.rad(a)) * d, z + math.sin(math.rad(a)) * d) - 1).toBe(true)
						end
					end
				end
			end
			t.expect(hidden).toBe(6)
		end)
	end)

	t.describe("The wilds of the Frozen Planet", function()
		t.it("let one walk out of the hole under the drill", function()
			t.expect(steepest(P.relief.height, data.pit) < 0.95).toBe(true)
			along({ { 1003, 862 }, { 988, 838 }, { 972, 822 } }, 4, function(x, z)
				t.expect(solidNear(wild(x, P.relief.height(x, z) + 4.5, z), 2.6)).toEqual({})
			end)
		end)

		t.it("let one walk out of the rift at both ends", function()
			for _, ramp in data.ramps do
				t.expect(steepest(P.relief.height, ramp) < 0.8).toBe(true)
				t.expect(P.relief.height(ramp[1][1], ramp[1][2]) < -70).toBe(true)
				t.expect(P.relief.height(ramp[#ramp][1], ramp[#ramp][2]) > -8).toBe(true)
				along(ramp, 6, function(x, z)
					t.expect(solidNear(wild(x, P.relief.height(x, z) + 4.5, z), 3, { "Node" }, true)).toEqual({})
				end)
			end
		end)

		t.it("let one walk back to the path from everywhere, also out of a crack or a hole", function()
			-- UP: 45 degrees. Who stands on steeper ground slides: from there it only goes down.
			local STEP, UP, WIDE, FEW = 4, 1, 10000, 12
			local n, height = P.landRadius // STEP, P.relief.height
			local heights, steep, home, queue = {}, {}, {}, {}
			for i = -n, n do
				for k = -n, n do
					local x, z = i * STEP, k * STEP
					if P.relief.atLeast(x, z, 60) > 45 then
						local key = i * WIDE + k
						local a, b = height(x + 2, z) - height(x - 2, z), height(x, z + 2) - height(x, z - 2)
						heights[key], steep[key] = height(x, z), math.sqrt(a * a + b * b) / 4 > UP
					end
				end
			end
			local SIDES = { WIDE, -WIDE, 1, -1, WIDE + 1, -WIDE - 1, WIDE - 1, 1 - WIDE }
			local function begin(key)
				if not home[key] then
					home[key] = true
					table.insert(queue, key)
				end
			end
			for _, p in P.wilds.path do
				begin((p.x - P.center.x) // STEP * WIDE + (p.z - P.center.z) // STEP)
			end
			for key in heights do
				for _, side in SIDES do
					if not heights[key + side] then -- the broken edge: who goes on falls and is brought back
						begin(key)
					end
				end
			end
			-- backwards: from where can one step to a place from which one gets home?
			while #queue > 0 do
				local key = table.remove(queue) :: number
				for i, side in SIDES do
					local from = key + side
					if heights[from] and not home[from] then
						local up = heights[key] - heights[from]
						if up <= 0 or (not steep[from] and up <= (if i <= 4 then STEP else STEP * 1.414) * UP) then
							begin(from)
						end
					end
				end
			end
			local lost, seen = {}, {}
			for key in heights do
				if not home[key] and not seen[key] then
					local pit = { key }
					seen[key] = true
					for _, one in pit do
						for _, side in SIDES do
							local there = one + side
							if heights[there] and not home[there] and not seen[there] then
								seen[there] = true
								table.insert(pit, there)
							end
						end
					end
					if #pit >= FEW then -- fewer: the foot of a cliff, where the cliff makes level ground look steep
						local i = math.round(key / WIDE)
						table.insert(lost, string.format("%d places at %d, %d", #pit, i * STEP, (key - i * WIDE) * STEP))
					end
				end
			end
			table.sort(lost)
			t.expect(table.concat(lost, " | ")).toBe("")
		end)

		t.it("have a path of at most 40 degrees, inside the regions as well", function()
			local steep, path = {}, P.wilds.path
			for i, a in path do
				local b = path[i % #path + 1]
				local long = flat(a.x, a.z, b.x, b.z)
				for s = 0, long - 2, 2 do
					local function at(far)
						local x, z = a.x + (b.x - a.x) * far / long - P.center.x, a.z + (b.z - a.z) * far / long - P.center.z
						return P.relief.height(x, z), x, z
					end
					local h, x, z = at(s)
					local rise = math.abs(at(s + 2) - h) / 2
					if rise > 0.84 then
						table.insert(steep, string.format("%.2f at %.0f, %.0f", rise, x, z))
					end
				end
			end
			t.expect(table.concat(steep, " | ")).toBe("")
		end)

		t.it("have no body one can walk into: three studs under the skin of what is thick and not clear all is solid", function()
			-- is `pos` in the part, its skin moved inward by `skin`?
			local function within(d, pos, skin)
				local off, half = d.CFrame:PointToObjectSpace(pos), d.Size / 2
				if d.Shape.Name == "Cylinder" then
					return math.abs(off.X) <= half.X - skin and math.sqrt(off.Y ^ 2 + off.Z ^ 2) <= half.Y - skin
				elseif d.Shape.Name == "Ball" or d:FindFirstChildOfClass("SpecialMesh") then
					return (off.X / (half.X - skin)) ^ 2 + (off.Y / (half.Y - skin)) ^ 2 + (off.Z / (half.Z - skin)) ^ 2 <= 1
				end
				return math.abs(off.X) <= half.X - skin and math.abs(off.Y) <= half.Y - skin and math.abs(off.Z) <= half.Z - skin
			end
			local hollow = {}
			for _, sight in P.wilds.sights do
				local parts, solid = {}, {}
				for _, d in all.Wilds[sight.id]:GetDescendants() do
					if d:IsA("Part") then
						table.insert(if d.CanCollide then solid else parts, d)
					end
				end
				for _, d in parts do
					-- into snow that lies on something one may sink
					if d.Transparency < 0.3 and math.min(d.Size.X, d.Size.Y, d.Size.Z) > 6.5 and d.Material.Name ~= "Snow" then
						local open = 0
						for x = -0.5, 0.5, 0.1 do
							for y = -0.5, 0.5, 0.1 do
								for z = -0.5, 0.5, 0.1 do
									local pos = d.CFrame * V3.new(d.Size.X * x, d.Size.Y * y, d.Size.Z * z)
									if pos.Y > P.groundY + P.relief.height(pos.X - P.center.x, pos.Z - P.center.z) and within(d, pos, 3) then
										local held = false
										for _, one in solid do
											held = held or within(one, pos, 0)
										end
										open += if held then 0 else 1
									end
								end
							end
						end
						if open > 0 then
							table.insert(hollow, string.format("%s: %d places in %.0f x %.0f x %.0f", sight.id, open, d.Size.X, d.Size.Y, d.Size.Z))
						end
					end
				end
			end
			t.expect(table.concat(hollow, " | ")).toBe("")
		end)

		t.it("have no ice under the arch that hangs down to one's head", function()
			local low = {}
			local a, b = data.arch.arch[1], data.arch.arch[2]
			for _, d in all.Wilds.frost_arch:GetDescendants() do
				if d:IsA("BasePart") and d.CFrame.UpVector.Y < -0.5 then -- the ice on the ground looks up
					local x, z = d.CFrame.Position.X - P.center.x, d.CFrame.Position.Z - P.center.z
					if flat(x, z, (a[1] + b[1]) / 2, (a[3] + b[3]) / 2) < 66 then
						local up = d.CFrame.UpVector.Y * d.Size.Y
						local free = d.CFrame.Position.Y - math.abs(up) / 2 - P.groundY - P.relief.height(x, z)
						if free < 9 then
							table.insert(low, string.format("%.0f, %.0f: %.1f", x, z, free))
						end
					end
				end
			end
			t.expect(table.concat(low, " | ")).toBe("")
		end)

		t.it("hang long ice from the arch, like a torn curtain, over everybody's head", function()
			local a, b = data.arch.arch[1], data.arch.arch[2]
			local tips = {} -- [where it hangs] = its lowest point and its length
			for _, d in all.Wilds.frost_arch:GetChildren() do
				if d:IsA("BasePart") and d.CFrame.UpVector.Y < -0.99 then
					local x, z = d.CFrame.Position.X - P.center.x, d.CFrame.Position.Z - P.center.z
					if flat(x, z, (a[1] + b[1]) / 2, (a[3] + b[3]) / 2) < 66 then
						-- four parts meet in the point: the corner of each that is its inner edge
						local tip = d.CFrame * V3.new(d.Size.X / 2, d.Size.Y / 2, -d.Size.Z / 2)
						local key = string.format("%.0f %.0f", tip.X * 2, tip.Z * 2)
						local one = tips[key] or { long = 0, free = math.huge }
						tips[key] = one
						one.long = math.max(one.long, d.Size.Y - 5) -- the rest is in the rock
						one.free = math.min(one.free, tip.Y - Layout.groundHeight("frozen", tip.X, tip.Z))
					end
				end
			end
			local count, longest, stubs, lowest = 0, 0, 0, math.huge
			for _, one in tips do
				count += 1
				longest, lowest = math.max(longest, one.long), math.min(lowest, one.free)
				stubs += if one.long < 12 then 1 else 0
			end
			t.expect(count).toBe(13)
			t.expect(longest > 20).toBe(true)
			t.expect(lowest > 11 - 0.01).toBe(true)
			t.expect(stubs <= 2).toBe(true) -- at the feet of the arch there is no room for more
		end)

		t.it("let one fly through the rift, from one end to the other", function()
			local way = {}
			for i, p in data.rift do
				way[i] = p
			end
			along(way, 8, function(x, z)
				local floor = P.relief.height(x, z)
				t.expect(floor < -60).toBe(true)
				t.expect(solidNear(wild(x, floor + 38, z), 11)).toEqual({})
			end)
		end)

		t.it("leave the ways into the hall in the ice free", function()
			local ways = 0
			for _, stamp in data.wilds.stamps do
				if stamp.tunnel then
					ways += 1
					for i = 1, #stamp.tunnel - 1 do
						local a, b = stamp.tunnel[i], stamp.tunnel[i + 1]
						for k = 0, 10 do
							local s = k / 10
							local x, y, z = a[1] + (b[1] - a[1]) * s, a[2] + (b[2] - a[2]) * s, a[3] + (b[3] - a[3]) * s
							if flat(x, z, data.cave[1], data.cave[2]) > 16 then -- there stands the claw
								t.expect(solidNear(wild(x, y + 4.6, z), 3)).toEqual({})
							end
						end
					end
				end
			end
			t.expect(ways).toBe(2)
		end)
	end)

	t.describe("The slide from the summit", function()
		t.it("goes down all the way, never steeper than one can walk, on its own ground", function()
			for i = 1, #slide - 1 do
				local a, b = slide[i], slide[i + 1]
				t.expect(b[3] < a[3]).toBe(true)
				t.expect((a[3] - b[3]) / flat(a[1], a[2], b[1], b[2]) <= 1).toBe(true)
			end
			for i, p in slide do
				-- the ice lies a good stud over these points
				local under = inner.height(p[1], p[2]) - p[3]
				t.expect(under < 0.4 and under > (if i == 1 then -1.5 else -1)).toBe(true)
			end
		end)

		t.it("has no bend that throws one out", function()
			for i = 2, #slide - 1 do
				local a, b, c = slide[i - 1], slide[i], slide[i + 1]
				local turn = math.atan2(c[2] - b[2], c[1] - b[1]) - math.atan2(b[2] - a[2], b[1] - a[1])
				turn = math.abs((turn + math.pi) % (2 * math.pi) - math.pi)
				t.expect(math.deg(turn) < 18).toBe(true)
			end
		end)

		t.it("ends on level, free snow", function()
			local a, b = slide[#slide - 1], slide[#slide]
			local long = flat(a[1], a[2], b[1], b[2])
			local ux, uz = (b[1] - a[1]) / long, (b[2] - a[2]) / long
			local last = b[3]
			for d = 0, 30, 3 do
				for side = -6, 6, 6 do
					local x, z = b[1] + ux * d - uz * side, b[2] + uz * d + ux * side
					local h = inner.height(x, z)
					t.expect(Layout.onLand("frozen", world(x, 0, z).X, world(x, 0, z).Z)).toBe(true)
					t.expect(math.abs(h - b[3]) < 3).toBe(true)
					if side == 0 then
						t.expect(math.abs(h - last) / 3 < 0.5).toBe(true)
						last = h
						t.expect(solidNear(world(x, h + 4, z), 3, { "Slide", "SlideWall", "RestPad" })).toEqual({})
					end
				end
			end
		end)

		t.it("has walls that hold a rider in the bends and carry on whoever stands on them", function()
			local walls = 0
			for _, one in all.aurora_peaks.SlideRun:GetDescendants() do
				if one.Name == "SlideWall" then
					walls += 1
					t.expect(one.Size.Y >= 4).toBe(true)
					t.expect(one.AssemblyLinearVelocity:Dot(one.CFrame.LookVector) > 19).toBe(true)
				end
			end
			t.expect(walls).toBe(2 * (#slide - 1))
		end)

		t.it("has a floor without a gap in the bends, and no ground stands up through it", function()
			local floors, gaps = {}, {}
			for _, one in all.aurora_peaks.SlideRun:GetDescendants() do
				if one.Name == "Slide" then
					table.insert(floors, one)
				end
			end
			for i = 1, #slide - 1 do
				local a, b = slide[i], slide[i + 1]
				local ux, uz = b[1] - a[1], b[2] - a[2]
				local long = math.sqrt(ux * ux + uz * uz)
				ux, uz = ux / long, uz / long
				for k = 0, 8 do
					for side = -4, 4, 2 do
						local x, z = a[1] + (b[1] - a[1]) * k / 8 - uz * side, a[2] + (b[2] - a[2]) * k / 8 + ux * side
						local top = nil
						for _, one in floors do
							local up = one.CFrame.UpVector
							local on = one.CFrame.Position + up * (one.Size.Y / 2)
							local at = world(x, 0, z)
							local y = on.Y - ((at.X - on.X) * up.X + (at.Z - on.Z) * up.Z) / up.Y
							local p = one.CFrame:PointToObjectSpace(V3.new(at.X, y, at.Z))
							if math.abs(p.X) <= one.Size.X / 2 and math.abs(p.Z) <= one.Size.Z / 2 then
								top = math.max(top or -math.huge, y)
							end
						end
						if not top or top - world(x, inner.height(x, z), z).Y < 0.6 then
							table.insert(gaps, string.format("%d %d %d: %s", i, k, side, if top then string.format("%.1f", top - world(x, inner.height(x, z), z).Y) else "no floor"))
						end
					end
				end
			end
			t.expect(table.concat(gaps, " | ")).toBe("")
		end)

		t.it("has no lip in its bends: the floor never stands up before a rider by more than a step", function()
			local floors, lips = {}, {}
			for _, one in all.aurora_peaks.SlideRun:GetDescendants() do
				if one.Name == "Slide" then
					table.insert(floors, one)
				end
			end
			local function top(x, z)
				local at, highest = world(x, 0, z), nil
				for _, one in floors do
					local up = one.CFrame.UpVector
					local on = one.CFrame.Position + up * (one.Size.Y / 2)
					local y = on.Y - ((at.X - on.X) * up.X + (at.Z - on.Z) * up.Z) / up.Y
					local p = one.CFrame:PointToObjectSpace(V3.new(at.X, y, at.Z))
					if math.abs(p.X) <= one.Size.X / 2 and math.abs(p.Z) <= one.Size.Z / 2 then
						highest = math.max(highest or -math.huge, y)
					end
				end
				return highest
			end
			for side = -3.5, 3.5, 0.7 do
				local last = nil
				-- the way that keeps to one side: its corners lie on the line that halves the bend
				local way = {}
				for i, p in slide do
					local a, b = slide[math.max(i - 1, 1)], slide[math.min(i + 1, #slide)]
					local ax, az, bx, bz = p[1] - a[1], p[2] - a[2], b[1] - p[1], b[2] - p[2]
					local la, lb = math.max(math.sqrt(ax * ax + az * az), 1e-6), math.max(math.sqrt(bx * bx + bz * bz), 1e-6)
					local ux, uz = ax / la + bx / lb, az / la + bz / lb
					local lu = math.sqrt(ux * ux + uz * uz)
					way[i] = { p[1] - uz / lu * side, p[2] + ux / lu * side }
				end
				along(way, 0.25, function(x, z)
					local y = top(x, z)
					if y and last and y - last > 0.65 then
						table.insert(lips, string.format("%.1f at %.0f, %.0f", y - last, x, z))
					end
					last = y
				end)
			end
			t.expect(table.concat(lips, " | ")).toBe("")
		end)

		t.it("lets whoever is pushed over its outer wall in the first bend walk down", function()
			local ledge = data.ledge
			t.expect(flat(ledge[1][1], ledge[1][2], 280, -248) < 6).toBe(true)
			t.expect(steepest(inner.height, { { 280, -248 }, table.unpack(ledge) }) < 1).toBe(true)
			t.expect(inner.height(ledge[#ledge][1], ledge[#ledge][2]) < 9).toBe(true)
			along(ledge, 4, function(x, z)
				t.expect(solidNear(world(x, inner.height(x, z) + 4.5, z), 2.6, { "Slide", "SlideWall" })).toEqual({})
			end)
		end)

		t.it("has nothing solid in its way", function()
			for i = 1, #slide - 1 do
				local a, b = slide[i], slide[i + 1]
				t.expect(solidNear(world((a[1] + b[1]) / 2, (a[3] + b[3]) / 2 + 5, (a[2] + b[2]) / 2), 2.6, { "Slide", "SlideWall" })).toEqual({})
			end
		end)
	end)

	t.describe("The regions of the Frozen Planet", function()
		t.it("leave every chest free to walk up to, also for a tall avatar", function()
			for _, region in P.regions do
				local chest, look = region.spot.chest, region.spot.look
				for d = 5, 9, 2 do
					local at = V3.new(chest.x + look.x * d, chest.y + 4.6, chest.z + look.z * d)
					t.expect(solidNear(at, 2.4, { "Collider" })).toEqual({})
				end
			end
		end)

		t.it("grow no mineral inside a wreck or against one", function()
			for _, region in P.regions do
				for _, list in region.nodes do
					for _, p in list do
						t.expect(solidNear(V3.new(p.x, p.y + 4, p.z), 5, nil, true)).toEqual({})
					end
				end
			end
		end)

		t.it("leave the tunnel through the wall free, from the mouth to the back", function()
			for _, stamp in data.stamps do
				for i = 1, if stamp.tunnel then #stamp.tunnel - 1 else 0 do
					local a, b = stamp.tunnel[i], stamp.tunnel[i + 1]
					for k = 0, 8 do
						local s = k / 8
						local at = world(a[1] + (b[1] - a[1]) * s, a[2] + (b[2] - a[2]) * s + 4.6, a[3] + (b[3] - a[3]) * s)
						t.expect(solidNear(at, 3)).toEqual({})
					end
				end
			end
		end)

		t.it("lift nobody into the war machine: free for a body of 9 studs, wherever one stands", function()
			local graveyard = all.robot_graveyard
			local piston = graveyard.Piston
			local floor = piston.Floor
			local parts = {}
			for _, d in graveyard:GetDescendants() do
				if d:IsA("BasePart") and d.CanCollide and d ~= floor and (d.CFrame.Position - floor.CFrame.Position).Magnitude < 60 then
					table.insert(parts, d)
				end
			end
			local rise, hits = piston:GetAttribute("Rise"), {}
			t.expect(rise > 15).toBe(true)
			local foot = floor.CFrame.Position + V3.new(0, 0.5, 0)
			for place = 0, 24 do
				local a, far = place * math.pi / 4, if place == 0 then 0 elseif place <= 8 then 2 elseif place <= 16 then 3.6 else 5
				for up = 0, rise, 1.5 do
					for _, body in { 2.4, 4.6, 6.8 } do -- balls of 2 studs from the feet to 9 studs
						local at = foot + V3.new(math.cos(a) * far, up + body, math.sin(a) * far)
						for _, d in parts do
							local off, half = d.CFrame:PointToObjectSpace(at), d.Size / 2
							local x, y, z = math.max(math.abs(off.X) - half.X, 0), math.max(math.abs(off.Y) - half.Y, 0), math.max(math.abs(off.Z) - half.Z, 0)
							if x * x + y * y + z * z < 4 then
								table.insert(hits, `{place} at {up}`)
							end
						end
					end
				end
			end
			t.expect(table.concat(hits, ", ")).toBe("")
		end)

		t.it("lay the bridge from edge to edge of the gorge, no plank in the ice and no step at its ends", function()
			local planks = {}
			for _, d in all.glacier_wall.SwingBridge:GetDescendants() do
				if d.Name == "Plank" then
					table.insert(planks, d)
				end
			end
			local shift = regionOf("glacier_wall").shift
			for i, plank in planks do
				local at = plank.CFrame.Position
				local over = at.Y + 0.35 - P.groundY - inner.height(at.X - P.center.x - shift.x, at.Z - P.center.z - shift.z)
				t.expect(over > -0.2).toBe(true)
				if i == 1 or i == #planks then
					t.expect(over < 1).toBe(true)
				end
			end
			t.expect(#planks > 8).toBe(true)
		end)

		t.it("hang the aurora between places that exist", function()
			local ends = 0
			for _, a in all.aurora_peaks.Aurora:GetChildren() do
				if a.ClassName == "Attachment" then
					ends += 1
					local p, x = a.CFrame.Position, a.CFrame.RightVector
					t.expect(p.Magnitude < 1000 and x.Magnitude > 0.9 and x.Magnitude < 1.1).toBe(true) -- false for "not a number"
				end
			end
			t.expect(ends).toBe(8)
		end)

		t.it("move one thing each: a bridge, a slide, a piston and a hole that breathes", function()
			local function has(region, tag)
				for _, inst in w.tags[tag] or {} do
					if inst:IsDescendantOf(all:FindFirstChild(region)) then
						return true
					end
				end
				return false
			end
			t.expect(has("glacier_wall", "SwingBridge")).toBe(true)
			t.expect(all.aurora_peaks:FindFirstChild("SlideRun") ~= nil).toBe(true)
			t.expect(has("robot_graveyard", "Lift")).toBe(true)
			t.expect(has("frozen_sea", "Geyser")).toBe(true)
		end)

		t.it("are built the same alone, together and in any order", function()
			local roblox = require("@lune/roblox")
			local builder, kit = w.load("RegionsFrozen"), w.load("RegionBuilder")
			local function build(ids)
				local places = {}
				for _, region in P.regions do
					if table.find(ids, region.id) then
						places[region.id] = { region = region, folder = roblox.Instance.new("Folder") }
					end
				end
				local own = table.clone(P) -- as RegionBuilder gives it: the ground of the numbers in the file
				own.relief = inner
				builder.build(places, own, nil, { NextNumber = function()
					error("the shared Random makes one region depend on the others")
				end }, kit)
				return places
			end
			local ids = {}
			for i, region in P.regions do
				ids[i] = region.id
			end
			local together = build(ids)
			for _, id in ids do
				local alone = build({ id })[id].folder
				t.expect(#alone:GetChildren() > 20).toBe(true)
				t.expect(World.lines(w, alone)).toBe(World.lines(w, together[id].folder))
			end
		end)

		t.it("hold no more lights than a phone can take", function()
			for _, region in P.regions do
				local lights = 0
				for _, d in all:FindFirstChild(region.id):GetDescendants() do
					-- the minerals and the chest bring their own
					lights += if d:IsA("Light") and d.Range >= 26 and d.Parent.Parent.Name ~= "Nodes" then 1 else 0
				end
				t.expect(lights <= 6).toBe(true)
			end
		end)
	end)
end

-- The volcano is the highest thing of its planet, stands on its own ground only, holds whoever lands in its
-- crater and lets them out again, and its streams of lava lie on its slope from the crater to the foot.
local roblox = require("@lune/roblox")

local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local PlanetLooks = require("../src/shared/PlanetLooks")
local Hollow = require("./helpers/hollow")
local World = require("./helpers/world")

local V = roblox.Vector3
local WALK_JUMP = 7 -- studs a character jumps outside a fight

-- Whether a point lies inside a part as it is drawn. In plain numbers, for it is asked a million times.
local frames = {}
local function inside(part, at): boolean
	local f = frames[part]
	if not f then
		local size = part.Size
		f = { { part.CFrame:GetComponents() }, size.X, size.Y, size.Z, "block", size.Magnitude / 2 }
		if part:FindFirstChildOfClass("SpecialMesh") then
			f[5] = "ball"
		elseif part.ClassName ~= "Part" then
			f[5] = part.ClassName
		elseif part.Shape == roblox.Enum.PartType.Cylinder then
			f[5] = "cylinder"
		end
		frames[part] = f
	end
	local m, kind = f[1], f[5]
	local dx, dy, dz = at.X - m[1], at.Y - m[2], at.Z - m[3]
	if math.abs(dx) > f[6] or math.abs(dy) > f[6] or math.abs(dz) > f[6] then
		return false
	end
	local x = (m[4] * dx + m[7] * dy + m[10] * dz) / f[2]
	local y = (m[5] * dx + m[8] * dy + m[11] * dz) / f[3]
	local z = (m[6] * dx + m[9] * dy + m[12] * dz) / f[4]
	if kind == "ball" then
		return x * x + y * y + z * z < 0.25
	elseif math.abs(x) > 0.5 or math.abs(y) > 0.5 or math.abs(z) > 0.5 then
		return false
	elseif kind == "WedgePart" then
		return y < z -- solid at its bottom and its back (+Z)
	elseif kind == "CornerWedgePart" then
		return y < x and y < -z -- high at +X, -Z
	elseif kind == "cylinder" then
		return y * y + z * z < 0.25
	end
	return true
end

-- The points a part is stretched between.
local function corners(part)
	local list, half = {}, part.Size / 2
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local missing = part.ClassName == "WedgePart" and y > 0 and z < 0
					or part.ClassName == "CornerWedgePart" and y > 0 and not (x > 0 and z < 0)
				if not missing then
					table.insert(list, (part.CFrame * roblox.CFrame.new(half.X * x, half.Y * y, half.Z * z)).Position)
				end
			end
		end
	end
	return list
end

return function(t)
	local P = Layout.planets.volcanic
	local mark, ground = P.landmark, P.groundY
	local decor = World.build().root.volcanic.Decor
	local volcano = decor:FindFirstChild("Volcano")
	local solid, streams, lava = {}, {}, nil
	for _, d in if volcano then volcano:GetDescendants() else {} do
		if d:IsA("BasePart") then
			if d.CanCollide then
				table.insert(solid, d)
			end
			if d.Name == "LavaStream" then
				table.insert(streams, d)
			elseif d.Name == "Crater" then
				lava = d
			end
		end
	end
	local function flat(at)
		return math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
	end
	-- height of the first solid thing under a place, from the middle of the mountain; nil when there is none
	local function height(x, z, from: number?): number?
		for y = from or 115, 0, -0.5 do
			local at = { X = mark.pos.x + x, Y = ground + y, Z = mark.pos.z + z }
			for _, p in solid do
				if inside(p, at) then
					return y
				end
			end
		end
		return nil
	end

	t.describe("The volcano", function()
		t.it("is 100 to 112 studs high, and twice as high as all else on the planet's ground", function()
			local top, other = 0, 0
			for _, p in solid do
				for _, at in corners(p) do
					top = math.max(top, at.Y - ground)
				end
			end
			for _, d in decor:GetDescendants() do
				if d:IsA("BasePart") and not d:IsDescendantOf(volcano) then
					for _, at in corners(d) do
						other = math.max(other, at.Y - ground)
					end
				end
			end
			t.expect(top >= 100 and top <= 112).toBe(true)
			t.expect(other > 20 and other * 1.8 < top).toBe(true)
		end)

		t.it("stands on its own ground only", function()
			for _, p in solid do
				for _, at in corners(p) do
					t.expect(if at.Y < ground or flat(at) <= mark.radius + 4 then "in" else `{p.Name} {flat(at)}`).toBe("in")
				end
			end
		end)

		t.it("is steep and jagged, no plain cone", function()
			local least, most = math.huge, 0
			for i = 0, 35 do
				local a = i / 36 * math.pi * 2
				-- how far out the slope is, half way up
				local out = 0
				for d = 8, 34, 0.5 do
					local at = { X = mark.pos.x + math.cos(a) * d, Y = ground + 45, Z = mark.pos.z + math.sin(a) * d }
					for _, p in solid do
						out = if inside(p, at) then d else out
					end
				end
				least, most = math.min(least, out), math.max(most, out)
			end
			t.expect(most < 32).toBe(true)
			t.expect(most - least > 6).toBe(true)
		end)

		t.it("holds whoever lands in the crater, and lets them out with a jump", function()
			t.expect(lava.CanCollide).toBe(true)
			local floor = lava.CFrame.Position.Y + lava.Size.X / 2 - ground
			t.expect(floor > 70).toBe(true)
			-- no hole within the rim, down into the mountain
			local lowest = {}
			for i = 0, 71 do
				local a = i / 72 * math.pi * 2
				local rim = 0
				for d = 0, 16, 0.5 do
					local y = height(math.cos(a) * d, math.sin(a) * d)
					if d <= 7 then
						t.expect(y and y >= floor - 0.6).toBe(true)
					end
					rim = math.max(rim, y or 0)
				end
				table.insert(lowest, rim)
			end
			table.sort(lowest)
			t.expect(lowest[1] - floor > 0.3).toBe(true)
			t.expect(lowest[1] - floor < WALK_JUMP and lowest[1] - floor < GunRules.JUMP).toBe(true)
			t.expect(lowest[#lowest] - lowest[1] > 12).toBe(true) -- teeth and notches
		end)

		t.it("has no room inside for somebody who broke through a slope", function()
			local rock, cores = {}, {}
			for _, p in solid do
				table.insert(if p.Name == "Core" then cores else rock, p)
			end
			t.expect(#cores > 0 and #cores <= 7).toBe(true)
			for _, p in cores do
				t.expect(p.Transparency).toBe(1)
				-- bolts, the camera and touches do not meet them, and they give no shadow
				t.expect(p.CanQuery or p.CanTouch or p.CastShadow).toBe(false)
			end
			-- looked for in two grids, one between the places of the other
			for _, off in { 0, 0.5 } do
				local grid = Hollow.new(inside, { mark.pos.x - 42 + off, ground + off, mark.pos.z - 42 + off }, { mark.pos.x + 42, ground + 114, mark.pos.z + 42 })
				local stone, filled = grid.filled(rock), grid.filled(solid)
				t.expect(#grid.cells(grid.open(grid.fits(filled)), 0)).toBe(0)
				t.expect(#grid.cells(grid.sticksOut(stone, grid.filled(cores)), 1)).toBe(0)
				if off == 0 then
					-- the measure finds the hollow that is there without them
					t.expect(#grid.cells(grid.open(grid.fits(stone)), 0) > 10000).toBe(true)
				end
			end
		end)

		t.it("has five streams of lava on its slope, from the crater to the foot", function()
			local ways = {}
			for _, stream in streams do
				t.expect(stream.CanCollide or stream.CanQuery or stream.CanTouch).toBe(false)
				local way = stream:GetAttribute("Way")
				ways[way] = ways[way] or { low = math.huge, high = 0, parts = 0 }
				local w = ways[way]
				w.parts += 1
				-- along its middle: its face is outside the rock, and the rock is right under it
				local cf, half = stream.CFrame, stream.Size / 2
				for share = -0.96, 0.96, 0.08 do
					local face = (cf * roblox.CFrame.new(0, half.Y + 0.05, share * half.Z)).Position
					local y = face.Y - ground
					w.low, w.high = math.min(w.low, y), math.max(w.high, y)
					if y > 0.5 then
						local buried, left, right = false, false, false
						for _, p in solid do
							buried = buried or inside(p, face)
							for deep = 0.5, 5, 0.5 do
								left = left or inside(p, (cf * roblox.CFrame.new(-1.5, half.Y - deep, share * half.Z)).Position)
								right = right or inside(p, (cf * roblox.CFrame.new(1.5, half.Y - deep, share * half.Z)).Position)
							end
						end
						t.expect(if buried then `{way}: hidden at {y}` elseif left and right then "seen" else `{way}: in the air at {y}`).toBe("seen")
					end
				end
			end
			for i = 1, 5 do
				t.expect(ways[i].low < 1).toBe(true)
				t.expect(ways[i].high > 84).toBe(true)
			end
			t.expect(#ways).toBe(5)
		end)

		t.it("smokes, thinly enough for a phone, and costs few parts", function()
			local smoke, parts = 0, 0
			for _, d in volcano:GetDescendants() do
				parts += if d:IsA("BasePart") then 1 else 0
				if d:IsA("ParticleEmitter") and d.Name == "Smoke" then
					smoke += 1
					t.expect(d.Rate * d.Lifetime.Max <= 30).toBe(true)
				end
			end
			t.expect(smoke).toBe(1)
			t.expect(parts <= 126).toBe(true)
		end)

		t.it("leaves the ways of those who fly to the landing pad free", function()
			local pad = V.new(P.pad.pos.x, P.pad.pos.y, P.pad.pos.z)
			for id, place in Layout.places do
				local from = V.new(place.center.x, place.center.y, place.center.z)
				local way = pad - from
				if id ~= "volcanic" then
					local nearest = math.huge
					for d = 0, 700 do -- the last studs before the pad
						local at = pad - way.Unit * d
						nearest = math.min(nearest, if at.Y - ground < 115 then flat(at) else math.huge)
					end
					t.expect(if nearest > mark.radius + 10 then "free" else `{id} {nearest}`).toBe("free")
				end
			end
		end)

		t.it("looks as high from space as it is", function()
			local x, z = (mark.pos.x - P.center.x) / P.heartRadius, (mark.pos.z - P.center.z) / P.heartRadius
			local top = 0
			for _, far in PlanetLooks.planets.volcanic.far do
				local at = far.offset or { x, far.lift or 0, z }
				if math.abs(at[1] - x) < 0.1 and math.abs(at[3] - z) < 0.1 then
					top = math.max(top, at[2] + far.size[2] / 2)
				end
			end
			t.expect(top * P.heartRadius > 95 and top * P.heartRadius < 115).toBe(true)
		end)
	end)
end

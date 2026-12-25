-- The shapes of the guardians' attacks: what is drawn on the ground is what hurts.
local roblox = require("@lune/roblox")

local AttackZones = require("../src/shared/AttackZones")

local V = roblox.Vector3

-- Is (x, z) in the rectangle, or the half of it, that a piece stands for?
local function covers(piece, x, z)
	local px, pz = x - piece.corner.x, z - piece.corner.z
	local a = (px * piece.a.x + pz * piece.a.z) / (piece.a.x ^ 2 + piece.a.z ^ 2)
	local b = (px * piece.b.x + pz * piece.b.z) / (piece.b.x ^ 2 + piece.b.z ^ 2)
	return a > 0 and b > 0 and (if piece.whole then a < 1 and b < 1 else a + b < 1)
end

local ZONES = {
	donut = { shape = "donut", center = V.new(40, 7, -10), inner = 30, outer = 72 },
	cone = { shape = "cone", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 60 },
	fan = { shape = "fan", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 140, inner = 25, seconds = 1.2 },
	ringed = { shape = "cone", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 32, inner = 32 },
	narrow = { shape = "cone", from = V.new(0, 0, 0), to = V.new(0, 0, -80), angle = 10 },
}

-- Does the light strip lie over (x, z)? It is RIM wide, inward from the line it is given by.
local function onStrip(strip, x, z)
	local dx, dz = x - strip.x, z - strip.z
	local out = dx * math.cos(strip.out) + dz * math.sin(strip.out)
	local along = dz * math.cos(strip.out) - dx * math.sin(strip.out)
	return out <= 0.001 and out >= -AttackZones.RIM - 0.001 and math.abs(along) <= strip.length / 2 + 0.001
end

-- Places on the edge of what a zone, or several together, hurt, found by looking from both sides of it.
local function edgeOf(zone, zones)
	local center, spots = zone.center or zone.from, {}
	local function hurts(x, z)
		for _, one in zones or { zone } do
			if AttackZones.inside(one, V.new(x, 50, z)) then
				return true
			end
		end
		return false
	end
	for i = 0, 78 do
		for k = 0, 78 do
			local x, z = center.X - 100 + i * 2.567 + 0.0137, center.Z - 100 + k * 2.567 + 0.0071
			for _, step in { { 2.567, 0 }, { 0, 2.567 } } do
				local here, low, high = hurts(x, z), 0, 1
				if here ~= hurts(x + step[1], z + step[2]) then
					for _ = 1, 20 do
						local middle = (low + high) / 2
						if hurts(x + step[1] * middle, z + step[2] * middle) == here then
							low = middle
						else
							high = middle
						end
					end
					-- safe: in how many of eight directions the next stud hurts nobody
					local spot = { x = x + step[1] * low, z = z + step[2] * low, safe = 0 }
					for eighth = 1, 8 do
						local a = eighth * math.pi / 4
						spot.safe += if hurts(spot.x + math.cos(a), spot.z + math.sin(a)) then 0 else 1
					end
					table.insert(spots, spot)
				end
			end
		end
	end
	return spots
end

return function(t)
	t.describe("The light edge of an attack", function()
		local EDGED = table.clone(ZONES)
		EDGED.circle = { shape = "circle", center = V.new(30, 7, -20), radius = 14 }
		EDGED.slam = { shape = "circle", center = V.new(0, 7, 0), radius = 45 }
		EDGED.line = { shape = "line", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), width = 12 }
		for name, zone in EDGED do
			t.it(`runs round a {name} exactly where it stops hurting`, function()
				local strips = AttackZones.outline(zone)
				t.expect(#strips > 0 and #strips <= 60).toBe(true)
				local spots, bare = edgeOf(zone), 0
				t.expect(#spots > 20).toBe(true)
				for _, spot in spots do
					local covered = false
					for _, strip in strips do
						covered = covered or onStrip(strip, spot.x, spot.z)
					end
					bare += if covered then 0 else 1
				end
				t.expect(bare).toBe(0)
				-- and it lies along the edge: it hurts on its one side, not on its other
				for _, strip in strips do
					for _, share in { -0.4, 0, 0.4 } do
						local function hurts(out)
							local x = strip.x + out * math.cos(strip.out) - share * strip.length * math.sin(strip.out)
							local z = strip.z + out * math.sin(strip.out) + share * strip.length * math.cos(strip.out)
							return AttackZones.inside(zone, V.new(x, 50, z))
						end
						t.expect(hurts(-AttackZones.RIM - 0.1)).toBe(true)
						t.expect(hurts(0.5)).toBe(false)
					end
				end
			end)
		end
		t.it("runs where a pool ends and where a wave ends", function()
			local pool = { shape = "pool", center = V.new(5, 7, 5), inner = 8, outer = 14, grows = 2, stays = 4 }
			local wave = { shape = "ring", center = V.new(5, 7, 5), maxRadius = 140, speed = 60, thickness = 10 }
			for radius, zone in { [14] = pool, [150] = wave } do
				local strips = AttackZones.outline(zone)
				t.expect(#strips > 0 and #strips <= 60).toBe(true)
				for _, strip in strips do
					t.expect(math.sqrt((strip.x - 5) ^ 2 + (strip.z - 5) ^ 2)).toBeCloseTo(radius, 0.01)
				end
			end
		end)
		t.it("is left behind with a fan's pieces, from the guardian's right to its left", function()
			local fan = ZONES.fan
			for _, strip in AttackZones.outline(fan) do
				local at = V.new(strip.x - math.cos(strip.out), 0, strip.z - math.sin(strip.out))
				local share = AttackZones.fanShare(fan, at)
				t.expect(strip.share >= share - 0.03 and strip.share <= share + 0.16).toBe(true)
			end
		end)
		t.it("is not drawn where the next mark goes on at once, but is where it comes later", function()
			local function lane(from, to, after)
				return { shape = "line", from = V.new(from, 7, 0), to = V.new(to, 7, 0), width = 14, after = after }
			end
			local saw = { lane(0, 18, 0), lane(18, 36, 0.2), lane(36, 54, 0.4) }
			t.expect({ #AttackZones.outline(saw[1], saw), #AttackZones.outline(saw[2], saw), #AttackZones.outline(saw[3], saw) }).toEqual({ 3, 2, 3 })
			local late = { lane(0, 18, 0), lane(18, 36, 0.6) }
			t.expect(#AttackZones.outline(late[1], late)).toBe(4)
			-- the ground of the shadows is safe, so the edge toward it stays
			local safe = lane(18, 36, 0)
			safe.safe = true
			t.expect(#AttackZones.outline(saw[1], { saw[1], safe })).toBe(4)
			-- the light of the eclipse: a disc, and rays that begin at its edge
			local disc = { shape = "circle", center = V.zero, radius = 32 }
			local ray = { shape = "cone", from = V.zero, to = V.new(110, 0, 0), angle = 32, inner = 32 }
			for _, strip in AttackZones.outline(ray, { disc, ray }) do
				t.expect(math.sqrt(strip.x ^ 2 + strip.z ^ 2) > 40).toBe(true)
			end
			local function long(strips)
				local sum = 0
				for _, strip in strips do
					sum += strip.length
				end
				return sum
			end
			-- it loses what the ray is wide there
			t.expect(long(AttackZones.outline(disc)) - long(AttackZones.outline(disc, { disc, ray }))).toBeCloseTo(32 * math.rad(32), 2.5)
		end)
		t.it("goes on along a side as soon as there is safe ground beside it", function()
			local function lane(angle, long, width, from)
				from = from or V.zero
				local a = math.rad(angle)
				return { shape = "line", from = from, to = from + V.new(math.cos(a), 0, math.sin(a)) * long, width = width }
			end
			local two = { lane(-4, 160, 12), lane(4, 160, 12) }
			-- the sides that face each other part 86 studs out; a strip there is one, not many
			local out = {}
			for _, strip in AttackZones.outline(two[2], two) do
				if math.cos(strip.out - math.rad(4 - 90)) > 0.99 and math.sqrt(strip.x ^ 2 + strip.z ^ 2) > 20 then
					table.insert(out, strip.length)
				end
			end
			t.expect(#out).toBe(1)
			t.expect(out[1] > 67 and out[1] < 76).toBe(true)
			-- all together leave no edge without a strip, but where nobody finds room between two marks
			local corner = V.new(60, 0, 0)
			local cases = {
				two,
				{ lane(-3, 160, 12), lane(3, 160, 12), lane(50, 160, 12) },
				{ lane(0, 60, 14), lane(100, 60, 14, corner) }, -- a corner of the halo's way
				{ lane(0, 90, 12, V.new(-45, 0, 0)), lane(90, 90, 12, V.new(0, 0, -45)) }, -- one across the other
			}
			for i, zones in cases do
				local all, bare, looked = {}, 0, 0
				for _, zone in zones do
					table.move(AttackZones.outline(zone, zones), 1, 99, #all + 1, all)
				end
				t.expect(#all <= 6 * #zones).toBe(true)
				for _, spot in edgeOf({ center = V.new(80, 0, 0) }, zones) do
					local covered = spot.safe < 3
					looked += if covered then 0 else 1
					for _, strip in all do
						-- a strip may stop up to a stud from where the other mark begins
						local longer = table.clone(strip)
						longer.length += 2
						covered = covered or onStrip(longer, spot.x, spot.z)
					end
					bare += if covered then 0 else 1
				end
				t.expect(looked > 20).toBe(true)
				t.expect(`case {i}: {bare}`).toBe(`case {i}: 0`)
			end
		end)
		t.it("is nothing round a lane without a length, or a shape of a later version", function()
			t.expect(#AttackZones.outline({ shape = "line", from = V.zero, to = V.zero, width = 9 })).toBe(0)
			t.expect(#AttackZones.outline({ shape = "star", center = V.zero })).toBe(0)
		end)
	end)

	t.describe("AttackZones", function()
		for name, zone in ZONES do
			t.it(`draws a {name} where it hurts, each spot once`, function()
				local pieces = AttackZones.pieces(zone)
				t.expect(#pieces <= 60).toBe(true)
				local center = zone.center or zone.from
				local wrong, within, all = 0, 0, 0
				for i = 0, 78 do
					for k = 0, 78 do
						-- odd steps, so that no spot lies on the seam of two pieces
						local x, z = center.X - 100 + i * 2.567 + 0.0137, center.Z - 100 + k * 2.567 + 0.0071
						local hurts = AttackZones.inside(zone, V.new(x, 50, z))
						local drawn = 0
						for _, piece in pieces do
							drawn += if covers(piece, x, z) then 1 else 0
						end
						t.expect(drawn <= 1).toBe(true)
						if hurts then
							within += 1
							t.expect(drawn).toBe(1) -- nothing hurts that is not shown
						elseif drawn == 1 then
							wrong += 1
						end
						all += 1
					end
				end
				t.expect(within > 30 and within < all).toBe(true)
				t.expect(wrong / within < 0.05).toBe(true) -- the straight edges reach over a little
			end)
		end

		t.it("hurts nobody in a zone that only shows where to go", function()
			local shelter = table.clone(ZONES.ringed)
			local at = V.new(10, 7, 25)
			t.expect(AttackZones.inside(shelter, at)).toBe(true)
			shelter.safe = true
			t.expect(AttackZones.inside(shelter, at)).toBe(false)
			t.expect(#AttackZones.pieces(shelter) > 0).toBe(true)
		end)

		t.it("lets a pool grow and dry up", function()
			local pool = { shape = "pool", center = V.new(5, 0, 5), inner = 8, outer = 14, grows = 2, stays = 4 }
			local function reach(since)
				return AttackZones.poolRadius(pool, since)
			end
			t.expect({ reach(0), reach(1), reach(2), reach(6) }).toEqual({ 8, 11, 14, 14 })
			t.expect(reach(-0.1)).toBeNil()
			t.expect(reach(6.1)).toBeNil()
			local at = V.new(5, 90, 15) -- 10 from its middle
			t.expect(AttackZones.inside(pool, at)).toBe(false) -- as it lands
			t.expect(AttackZones.inside(pool, at, 1)).toBe(true)
			t.expect(AttackZones.inside(pool, at, 7)).toBe(false)
		end)

		t.it("sweeps a fan from the guardian's right to its left", function()
			-- it looks along -Z, so its right is +X
			local fan = { shape = "fan", from = V.zero, to = V.new(0, 0, -100), angle = 140, inner = 25, seconds = 1.2 }
			local function share(degrees, d)
				local a = math.rad(degrees)
				return AttackZones.fanShare(fan, V.new(math.sin(a) * d, 0, -math.cos(a) * d))
			end
			t.expect(share(70, 50)).toBeCloseTo(0, 1e-5)
			t.expect(share(0, 50)).toBeCloseTo(0.5, 1e-5)
			t.expect(share(-70, 90)).toBeCloseTo(1, 1e-5)
			t.expect(share(120, 50) < 0 and share(-120, 50) > 1).toBe(true) -- beside it
			t.expect(AttackZones.inside(fan, V.new(0, 0, -24))).toBe(false)
			t.expect(AttackZones.inside(fan, V.new(0, 0, -26))).toBe(true)
			t.expect(AttackZones.inside(fan, V.new(0, 0, 50))).toBe(false)
			-- the pieces say how far the spray is once it has left them behind
			local last = 0
			for _, piece in AttackZones.pieces(fan) do
				t.expect(piece.share >= last and piece.share <= 1).toBe(true)
				last = piece.share
			end
			t.expect(last).toBeCloseTo(1, 1e-9)
		end)

		t.it("knows circles and lines, which are drawn whole", function()
			local circle = { shape = "circle", center = V.new(5, 0, 5), radius = 10 }
			t.expect(AttackZones.inside(circle, V.new(5, 90, 15))).toBe(true)
			t.expect(AttackZones.inside(circle, V.new(5, 0, 15.1))).toBe(false)
			local line = { shape = "line", from = V.new(0, 0, 0), to = V.new(0, 0, 50), width = 12 }
			t.expect(AttackZones.inside(line, V.new(6, 0, 25))).toBe(true)
			t.expect(AttackZones.inside(line, V.new(6.1, 0, 25))).toBe(false)
			-- its ends are straight, as they are drawn
			for _, z in { -8, -0.1, 50.1, 57 } do
				t.expect(AttackZones.inside(line, V.new(0, 0, z))).toBe(false)
			end
			t.expect(AttackZones.inside(line, V.new(5.9, 0, 0.1))).toBe(true)
			t.expect(AttackZones.inside({ shape = "line", from = line.from, to = line.from, width = 12 }, V.new(1, 0, 1))).toBe(false)
			t.expect(AttackZones.pieces(circle)).toBeNil()
			t.expect(AttackZones.pieces({ shape = "of_a_later_version" })).toBeNil()
		end)
	end)
end

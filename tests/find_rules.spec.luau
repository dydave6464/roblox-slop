local FindRules = require("../src/shared/FindRules")
local Space = require("../src/shared/Space")

local function at(x, z)
	return { x = x, y = 500, z = z }
end

local function count(tbl)
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

return function(t)
	t.describe("Cells of small finds", function()
		t.it("appear within 2000 studs with their finds, once", function()
			local cells = {}
			local added, removed = FindRules.updateCells(cells, { at(5000, 5000) })
			t.expect(#removed).toBe(0)
			t.expect(#added).toBe(count(Space.activeCells({ at(5000, 5000) }, 2000)))
			t.expect(count(cells)).toBe(#added)
			for _, cell in added do
				t.expect(cell.finds).toEqual(Space.finds(cell.cx, cell.cz))
			end
			added, removed = FindRules.updateCells(cells, { at(5000, 5000) })
			t.expect(#added + #removed).toBe(0)
		end)
		t.it("stay until everybody is 2500 studs away", function()
			local cells = {}
			FindRules.updateCells(cells, { at(500, 500) })
			local cell = cells["2:0"] -- x from 2000 to 3000
			t.expect(cell == nil).toBe(false)
			FindRules.updateCells(cells, { at(-499, 500) }) -- 2499 studs from it
			t.expect(cells["2:0"]).toBe(cell)
			local _, removed = FindRules.updateCells(cells, { at(-501, 500) })
			t.expect(table.find(removed, cell) ~= nil).toBe(true)
			t.expect(cells["2:0"]).toBeNil()
			-- a second player near it keeps it
			FindRules.updateCells(cells, { at(500, 500) })
			_, removed = FindRules.updateCells(cells, { at(-9000, 500), at(2500, 2900) })
			t.expect(cells["2:0"] ~= nil).toBe(true)
		end)
		t.it("never flicker for a player going to and fro over an edge", function()
			local cells = {}
			FindRules.updateCells(cells, { at(0, 500) })
			local changes = 0
			for i = 1, 100 do
				local added, removed = FindRules.updateCells(cells, { at(if i % 2 == 0 then 0 else 60, 500) })
				changes += if i > 1 then #added + #removed else 0
			end
			t.expect(changes).toBe(0)
		end)
		t.it("all go when nobody is left, and do not add up on a long flight", function()
			local cells = {}
			local most = 0
			for x = 0, 200000, 110 do
				FindRules.updateCells(cells, { at(x, 500) })
				most = math.max(most, count(cells))
			end
			t.expect(most <= 40).toBe(true)
			local _, removed = FindRules.updateCells(cells, {})
			t.expect(#removed > 0).toBe(true)
			t.expect(count(cells)).toBe(0)
		end)
		t.it("hold few enough parts around any one player", function()
			local worst = 0
			for x = -30000, 30000, 1500 do
				for z = -30000, 30000, 1500 do
					local finds = 0
					for _, c in Space.activeCells({ at(x, z) }, 2500) do
						finds += #Space.finds(c[1], c[2])
					end
					worst = math.max(worst, finds)
				end
			end
			t.expect(worst * FindRules.MAX_PARTS <= 1500).toBe(true)
		end)
	end)

	t.describe("Drift chests", function()
		t.it("open once for each player", function()
			local claims = FindRules.newClaims()
			t.expect(FindRules.claim(claims, 1, "a")).toBe(true)
			t.expect(FindRules.claim(claims, 1, "a")).toBe(false)
			t.expect(FindRules.claim(claims, 2, "a")).toBe(true)
			t.expect(FindRules.claim(claims, 1, "b")).toBe(true)
			t.expect(FindRules.claimed(claims, 1, "a")).toBe(true)
			t.expect(FindRules.claimed(claims, 3, "a")).toBe(false)
		end)
		t.it("stay open for a player who leaves and comes back", function()
			local claims = FindRules.newClaims()
			FindRules.claim(claims, 1, "a")
			FindRules.claimsLeft(claims, 1)
			t.expect(FindRules.claim(claims, 1, "a")).toBe(false)
			t.expect(FindRules.openedChests(claims, 1)).toEqual({ "a" })
			t.expect(FindRules.openedChests(claims, 2)).toEqual({})
		end)
		t.it("do not fill the memory", function()
			local claims = FindRules.newClaims()
			for i = 1, 3000 do
				t.expect(FindRules.claim(claims, 1, "find" .. i)).toBe(true)
			end
			t.expect(count(claims.users[1].ids) <= 1000).toBe(true)
			t.expect(FindRules.claim(claims, 1, "find3000")).toBe(false)
			for user = 2, 500 do
				FindRules.claim(claims, user, "a")
				FindRules.claimsLeft(claims, user)
				FindRules.claimsLeft(claims, user) -- twice changes nothing
			end
			t.expect(count(claims.users) <= 101).toBe(true)
			t.expect(#claims.left <= 100).toBe(true)
			t.expect(FindRules.claimed(claims, 1, "find3000")).toBe(true) -- still here, so never dropped
			t.expect(FindRules.claimed(claims, 500, "a")).toBe(true)
		end)
		t.it("are kept for a player who came back before the others were dropped", function()
			local claims = FindRules.newClaims()
			FindRules.claim(claims, 1, "a")
			FindRules.claimsLeft(claims, 1)
			FindRules.claimsBack(claims, 1)
			for user = 2, 300 do
				FindRules.claim(claims, user, "a")
				FindRules.claimsLeft(claims, user)
			end
			t.expect(FindRules.claimed(claims, 1, "a")).toBe(true)
		end)
	end)

	t.describe("Star Ore memory", function()
		t.it("keeps a mined asteroid away until its time, then forgets it", function()
			local ores = {}
			FindRules.rememberOre(ores, "a", 400)
			t.expect(FindRules.oreReady(ores, "a", 399)).toBe(false)
			t.expect(FindRules.oreReady(ores, "a", 400)).toBe(true)
			t.expect(FindRules.oreReady(ores, "never seen", 0)).toBe(true)
			FindRules.rememberOre(ores, "b", 500)
			FindRules.sweepOres(ores, 450)
			t.expect(ores).toEqual({ b = 500 })
			FindRules.sweepOres(ores, 500)
			t.expect(ores).toEqual({})
		end)
	end)

	t.describe("Slipstream rings", function()
		local ring = { pos = { x = 1000, y = 500, z = 0 }, facing = { x = 1, z = 0 } }
		local function p(x, y, z)
			return { x = x, y = y, z = z }
		end
		t.it("are passed through their disc, either way", function()
			t.expect(FindRules.crosses(p(980, 500, 0), p(1020, 500, 0), ring, 0.2)).toBe(true)
			t.expect(FindRules.crosses(p(1020, 510, 5), p(980, 490, -5), ring, 0.2)).toBe(true)
		end)
		t.it("are not passed beside, before or along them", function()
			local R = FindRules.RING_RADIUS
			t.expect(FindRules.crosses(p(980, 500, R + 1), p(1020, 500, R + 1), ring, 0.2)).toBe(false)
			t.expect(FindRules.crosses(p(980, 501 + R, 0), p(1020, 501 + R, 0), ring, 0.2)).toBe(false)
			t.expect(FindRules.crosses(p(940, 500, 0), p(980, 500, 0), ring, 0.2)).toBe(false)
			t.expect(FindRules.crosses(p(1000, 500, -40), p(1000, 500, 40), ring, 0.2)).toBe(false)
			t.expect(FindRules.crosses(p(980, 500, 0), p(980, 500, 0), ring, 0.2)).toBe(false)
			-- enters the plane outside the disc and ends inside its edge
			t.expect(FindRules.crosses(p(999, 500, R + 20), p(1040, 500, R - 10), ring, 0.2)).toBe(false)
		end)
		t.it("count once at 220 studs/s, wherever the checks fall", function()
			for offset = 0, 43 do
				local passes = 0
				for i = 0, 9 do
					local x = 800 + offset + i * 44
					passes += if FindRules.crosses(p(x, 495, 12), p(x + 44, 495, 12), ring, 0.2) then 1 else 0
				end
				t.expect(passes).toBe(1)
			end
		end)
		t.it("count once at 220 studs/s when the packets stall for 0.4 s", function()
			-- the flight at time t, as the server sees it: nothing new arrives from `stall` on for 0.4 s
			for stall = 0, 1, 0.05 do
				for phase = 0, 0.15, 0.05 do
					local function seen(time)
						local known = if time > stall and time < stall + 0.4 then stall else time
						return p(890 + known * 220, 500, 5)
					end
					local passes = 0
					for i = 0, 9 do
						local from = phase + i * 0.2
						passes += if FindRules.crosses(seen(from), seen(from + 0.2), ring, 0.2) then 1 else 0
					end
					t.expect(passes).toBe(1)
				end
			end
		end)
		t.it("are not passed by a teleport across them", function()
			t.expect(FindRules.crosses(p(0, 500, 0), p(3000, 500, 0), ring, 0.2)).toBe(false)
			t.expect(FindRules.crosses(p(0, 500, 0), p(3000, 500, 0), ring, 60)).toBe(false)
			t.expect(FindRules.crosses(p(0 / 0, 500, 0), p(1020, 500, 0), ring, 0.2)).toBe(false)
		end)
		t.it("work at any angle", function()
			for i = 0, 11 do
				local a = i / 12 * math.pi * 2
				local n = { x = math.cos(a), z = math.sin(a) }
				local r = { pos = p(-7000, 800, 9000), facing = n }
				local from = p(-7000 - n.x * 20, 805, 9000 - n.z * 20)
				local to = p(-7000 + n.x * 20, 795, 9000 + n.z * 20)
				t.expect(FindRules.crosses(from, to, r, 0.2)).toBe(true)
			end
		end)
		t.it("boost a player at most every 10 seconds, each ring by itself", function()
			local passes = {}
			t.expect(FindRules.ringReady(passes, "p", "a", 0)).toBe(true)
			FindRules.ringUsed(passes, "p", "a", 0)
			t.expect(FindRules.ringReady(passes, "p", "a", 9.9)).toBe(false)
			t.expect(FindRules.ringReady(passes, "p", "b", 1)).toBe(true)
			t.expect(FindRules.ringReady(passes, "q", "a", 1)).toBe(true)
			t.expect(FindRules.ringReady(passes, "p", "a", 10)).toBe(true)
			for i = 1, 200 do
				FindRules.ringUsed(passes, "p", "r" .. i, i)
			end
			t.expect(count(passes.p) <= 11).toBe(true)
		end)
	end)

	t.describe("Lost Beacon", function()
		t.it("brings players back beside it, still in open space", function()
			local FlightRules = require("../src/shared/FlightRules")
			local seen = 0
			for cx = -14, 13 do
				for cz = -14, 13 do
					for _, find in Space.finds(cx, cz) do
						local back = FindRules.beaconPoint(find)
						local dx, dz = back.x - find.pos.x, back.z - find.pos.z
						t.expect(math.sqrt(dx * dx + dz * dz)).toBeCloseTo(24, 0.01)
						t.expect(back.y).toBe(find.pos.y)
						t.expect(FlightRules.inOpenSpace(back.x, back.z)).toBe(true)
						seen += 1
					end
				end
			end
			t.expect(seen > 100).toBe(true)
		end)
	end)
end

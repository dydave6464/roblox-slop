-- The attacks of the Rift Leviathan: each can be avoided on foot, without a roll, by 1, 6 and 12 players from every
-- place on the floor, half a second after it is marked, also right after the one before; and nobody who only
-- stands there gets away for long.
local roblox = require("@lune/roblox")

local AttackZones = require("../src/shared/AttackZones")
local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local Helper = require("./helpers/leviathan")
local LeviathanRig = require("../src/shared/LeviathanRig")

local V = roblox.Vector3
local KINDS = { "rift_breath", "tail_slam", "rift_shards", "rift_roar" }
local SEE = 0.5 -- seconds until one runs
-- Points of the real model at rest, measured on its mesh: the tip and the widest of the tail, and the lowest of the head.
local TIP = { "Tail5", { 0, 76.5, -41.4 } }
local WIDEST = { { "Tail2", { 10.1, 54.5, -121.2 } }, { "Tail3", { 8.6, 77.9, -113.1 } }, { "Tail4", { 6.8, 93.3, -94.3 } }, { "Tail5", { 9.1, 93.5, -60.8 } } }
local LOW = { { "Head", { 0, 64.2, 59.7 } }, { "LeftJaw", { -11.7, 56.9, 88.3 } }, { "LeftJaw", { -10.1, 59.8, 82.4 } }, { "LeftJaw", { -10.2, 74.3, 65.6 } }, { "RightJaw", { 11.7, 56.9, 88.3 } }, { "RightJaw", { 10.1, 59.8, 82.4 } }, { "RightJaw", { 10.2, 74.3, 65.6 } },
	-- the lowest of all in the roar
	{ "LeftJaw", { -7.48, 61.29, 75.66 } }, { "RightJaw", { 7.48, 61.29, 75.66 } }, { "LeftJaw", { -9.43, 66.89, 70.89 } }, { "LeftJaw", { -10.39, 70.37, 67.48 } } }

---------------------------------------------------------------- a floor of cells
local function plain(shown)
	for _, zone in shown.zones do
		for _, field in { "from", "to", "center" } do
			local v = zone[field]
			zone[field] = v and { X = v.X, Y = v.Y, Z = v.Z }
		end
	end
	return shown
end

local CELL, STEP = 2, 0.2 -- studs, seconds
local function floorOf(radius: number)
	local cells, index = {}, {}
	local n = math.floor(radius / CELL)
	for i = -n, n do
		for j = -n, n do
			if (i * i + j * j) * CELL * CELL <= radius * radius then
				table.insert(cells, { X = i * CELL, Y = 3, Z = j * CELL }) -- plain: Vector3 is slow out here
				index[i * 1000 + j] = #cells
			end
		end
	end
	-- from each cell, those a run reaches in one step
	local far = GunRules.RUN * STEP / CELL
	local near = {}
	for c, at in cells do
		local list = {}
		local i, j = math.round(at.X / CELL), math.round(at.Z / CELL)
		for a = -math.floor(far), math.floor(far) do
			for b = -math.floor(far), math.floor(far) do
				local other = a * a + b * b <= far * far and index[(i + a) * 1000 + j + b]
				if other then
					table.insert(list, other)
				end
			end
		end
		near[c] = list
	end
	return { cells = cells, near = near }
end
local WHOLE = floorOf(98)
local INSIDE = floorOf(90) -- for those who do not step on the broken rim

-- What the attack does to somebody in a place at the end of a step (seconds from landing): "hurt", "over" (it can do
-- nothing to them any more) or nil.
local function verdict(shown, at, from: number, to: number)
	local zones = shown.zones
	if zones[1].shape == "fan" then
		if to >= 0 and AttackZones.fanShare(zones[1], at) * zones[1].seconds <= to then
			return if AttackZones.inside(zones[1], at) then "hurt" else "over"
		end
		return if to >= zones[1].seconds then "over" else nil
	end
	for _, zone in zones do
		local lands = zone.after or 0
		if lands > from and lands <= to and AttackZones.inside(zone, at) then
			return "hurt"
		end
	end
	return if to >= (zones[#zones].after or 0) then "over" else nil
end

-- The cells from which a run that begins SEE seconds after the marks leads out, worked out from the end.
local function waysOut(shown, floor): { boolean }
	plain(shown)
	local last = if shown.zones[1].shape == "fan" then shown.zones[1].seconds else shown.zones[#shown.zones].after or 0
	local steps = math.ceil((shown.warning + last - SEE) / STEP) + 1
	local good = table.create(#floor.cells, false)
	for s = steps, 1, -1 do
		local to = SEE - shown.warning + s * STEP
		-- who is in the cell at the end of this step gets away
		local here = {}
		for c, at in floor.cells do
			local what = verdict(shown, at, to - STEP, to)
			here[c] = what == "over" or (what == nil and good[c])
		end
		-- and so at its beginning everybody who can reach such a cell
		for c, list in floor.near do
			local out = false
			for _, other in list do
				if here[other] then
					out = true
					break
				end
			end
			good[c] = out
		end
	end
	return good
end

-- How many cells are free at the end for a crowd that begins in one place.
local function roomFrom(shown, floor, start: number): number
	plain(shown)
	local set = { [start] = true }
	local safe = {}
	local s = 0
	while next(set) do
		s += 1
		local to = SEE - shown.warning + s * STEP
		local after = {}
		for c in set do
			for _, other in floor.near[c] do
				after[other] = true
			end
		end
		set = {}
		for c in after do
			local what = verdict(shown, floor.cells[c], to - STEP, to)
			if what == "over" then
				safe[c] = true
			elseif what == nil then
				set[c] = true
			end
		end
	end
	local count = 0
	for _ in safe do
		count += 1
	end
	return count
end

return function(t)
	t.describe("The Rift Leviathan's attacks", function()
		for _, kind in { "rift_breath", "tail_slam", "rift_shards" } do
			for _, count in { 1, 6, 12 } do
				t.it(`{kind}: a run leads out from everywhere, with {count} there`, function()
					for seed = 1, 5 do
						-- spread out, and all in one heap
						local places = Helper.crowd(seed * 31 + count, count, if seed % 2 == 0 then 14 else nil)
						local shown = Helper.attack(kind, places, seed, seed > 2)
						local floor = if seed % 3 == 0 then INSIDE else WHOLE
						local caught = "nobody"
						for c, out in waysOut(shown, floor) do
							if not out then
								local at = floor.cells[c]
								caught = `{at.X}, {at.Z}, seed {seed}`
								break
							end
						end
						t.expect(caught).toBe("nobody")
					end
				end)
			end

			t.it(`{kind}: there is room for twelve where they run to`, function()
				for seed = 1, 2 do
					local places = Helper.crowd(seed * 17, 12, 10)
					local shown = Helper.attack(kind, places, seed, true)
					for _, x in { -70, 0, 40 } do
						for _, z in { -50, 50 } do
							for c, at in WHOLE.cells do
								if at.X == x and at.Z == z then
									-- a player takes four cells
									local room = roomFrom(shown, WHOLE, c)
									t.expect(if room >= 12 * 4 then "room" else `{x}, {z}: {room}`).toBe("room")
								end
							end
						end
					end
				end
			end)
		end

		-- the breath reaches further than the floor, wherever it is aimed at
		t.it("aims the breath at a player at the very edge, and one gets out there too", function()
			for turn = 1, 10 do
				local a = turn / 10 * 2 * math.pi
				for _, floor in { WHOLE, INSIDE } do
					local shown = Helper.attack("rift_breath", { V.new(math.cos(a) * 96, 3, math.sin(a) * 96) }, turn)
					for c, out in waysOut(shown, floor) do
						t.expect(if out then "out" else `{floor.cells[c].X}, {floor.cells[c].Z}, turn {turn}`).toBe("out")
					end
				end
			end
		end)

		t.it("aims the tail at those it can reach, if there is anybody", function()
			for seed = 1, 60 do
				local places = Helper.crowd(seed, 6)
				table.insert(places, V.new(0, 3, 90)) -- under its head
				table.insert(places, V.new(0, 3, -20))
				local shown = Helper.attack("tail_slam", places, seed, true)
				for _, zone in shown.zones do
					local met = 0
					for _, at in places do
						met += if AttackZones.inside(zone, at) then 1 else 0
					end
					t.expect(if met > 0 then "somebody" else `nobody, seed {seed}`).toBe("somebody")
				end
				t.expect(shown.zones[1].turn ~= shown.zones[2].turn).toBe(true)
			end
			-- and else it still falls
			t.expect(#Helper.attack("tail_slam", { V.new(0, 3, 90) }, 1, true).zones).toBe(2)
		end)

		t.it("reaches everybody it aims its breath at, also at the edge under its head", function()
			for a = 0, 355, 5 do
				for _, d in { 0, 50, 90, 97 } do
					local at = V.new(math.sin(math.rad(a)) * d, 3, math.cos(math.rad(a)) * d)
					local shown = Helper.attack("rift_breath", { at }, a)
					t.expect(if AttackZones.inside(shown.zones[1], at) then "in it" else `{at}`).toBe("in it")
				end
			end
		end)

		t.it("shows every zone at least as long as the other guardians do", function()
			for _, kind in KINDS do
				local shown = Helper.attack(kind, Helper.crowd(3, 6), 3, true)
				t.expect(shown.kind).toBe(kind)
				t.expect(shown.warning >= Catalog.constants.telegraphSeconds).toBe(true)
				for _, zone in shown.zones do
					t.expect(type(zone.height)).toBe("number")
				end
			end
		end)

		t.it("keeps the floor to one attack: each says when it is over", function()
			for _, kind in KINDS do
				for _, angry in { false, true } do
					local shown = Helper.attack(kind, Helper.crowd(5, 12), 5, angry)
					local since = 0
					while not shown.blow(since) do
						since += 1 / 60
					end
					t.expect(shown.landsAt + since <= shown.lasts + 2 / 60).toBe(true)
				end
			end
		end)

		t.it("lets one jump over the roar everywhere, with the shortest and the tallest avatar", function()
			local GRAVITY = 196.2
			local function feet(since)
				local speed = math.sqrt(2 * GRAVITY * GunRules.JUMP)
				return if since <= 0 then 0 else math.max(0, speed * since - GRAVITY / 2 * since * since)
			end
			for _, middle in { 3, 4.2 } do
				for z = -96, 90, 31 do
					local good = 0
					local comes = (104 - z) / 60
					for step = -60, 30 do
						local places = { V.new(0, middle, z) }
						local shown = Helper.attack("rift_roar", places, 1)
						local since = 0
						repeat
							places[1] = V.new(0, middle + feet(since - comes - step / 60), z)
							since += 1 / 60
						until shown.blow(since)
						if not shown.damage[1] then
							good += 1
						end
					end
					t.expect(good / 60 >= 0.4).toBe(true) -- seconds in which the jump may begin
				end
			end
		end)

		t.it("lets nobody jump out of the light, the tail or the shards", function()
			for _, kind in { "rift_breath", "tail_slam", "rift_shards" } do
				local shown = Helper.attack(kind, { V.new(10, 3 + GunRules.JUMP, 5) }, 1)
				while not shown.blow(1) and not shown.blow(3) do
				end
				t.expect(shown.damage[1] ~= nil).toBe(true)
				for _, zone in shown.zones do
					t.expect(zone.height).toBe(AttackZones.TALL)
				end
			end
		end)

		t.it("hurts each player at most once in an attack", function()
			for _, kind in KINDS do
				for seed = 1, 10 do
					local shown = Helper.attack(kind, Helper.crowd(seed, 12, 20), seed, true)
					local since = 0
					while not shown.blow(since) do
						since += 0.05
					end
					for _, damage in shown.damage do
						t.expect(damage <= 45).toBe(true)
					end
				end
			end
		end)

		t.it("hurts whoever never moves, wherever they stand", function()
			for _, kinds in { Helper.Attacks.calm, Helper.Attacks.angry } do
				for a = 0, 11 do
					for _, d in { 0, 30, 60, 88, 98 } do
						local at = V.new(math.cos(a / 6 * math.pi) * d, 3, math.sin(a / 6 * math.pi) * d)
						local total = 0
						for _, kind in kinds do
							local shown = Helper.attack(kind, { at }, a + d)
							while not shown.blow(10) do
							end
							total += shown.damage[1] or 0
						end
						t.expect(if total > 0 then "hurt" else `safe at {at}`).toBe("hurt")
					end
				end
			end
		end)

		t.it("has its tail on the marked lane when it lands, and its mouth over the light", function()
			for seed = 1, 12 do
				local shown = Helper.attack("tail_slam", Helper.crowd(seed, 6), seed, true)
				for i, zone in shown.zones do
					local pose, weight = BossRig.attack("tail_slam", (i - 1) * LeviathanRig.SLAM_GAP, shown.warning, shown.zones)
					t.expect(weight).toBeCloseTo(1, 1e-6)
					for _, point in { TIP, table.unpack(WIDEST) } do
						for _, side in { -1, 1 } do
							local at = { point[2][1] * side, point[2][2], point[2][3] }
							local x, y, z = table.unpack(LeviathanRig.place(pose, point[1], at))
							t.expect(if AttackZones.inside(zone, V.new(x, 0, z)) then "on it" else `{point[1]} {x} {z}`).toBe("on it")
							t.expect(y - LeviathanRig.FLOOR >= -3 and y - LeviathanRig.FLOOR <= 20).toBe(true)
						end
					end
					-- and the lane ends where the tail does
					local tip = LeviathanRig.place(pose, table.unpack(TIP))
					t.expect((V.new(tip[1], 0, tip[3]) - V.new(zone.to.X, 0, zone.to.Z)).Magnitude <= 3).toBe(true)
				end
				local breath = Helper.attack("rift_breath", Helper.crowd(seed, 6), seed)
				for share = 0, 1, 0.25 do
					local pose = BossRig.attack("rift_breath", share * LeviathanRig.SWEEP, breath.warning, breath.zones)
					local mouth = LeviathanRig.place(pose, "Head", { 0, 70, 72 })
					local head = LeviathanRig.place(pose, "Head", { 0, 82, 104 })
					local zone = breath.zones[1]
					-- it looks along the light, give or take
					local look = math.atan2(mouth[1] - head[1], -(mouth[3] - head[3]))
					local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
					local light = math.atan2(dx, -dz) + math.rad(zone.angle) * (0.5 - share)
					t.expect(math.abs(math.deg(look - light)) <= 15).toBe(true)
				end
			end
		end)

		t.it("keeps its head and jaw above whoever stands under them, for only what is marked hurts", function()
			for _, kind in KINDS do
				for seed = 1, 12 do
					local shown = Helper.attack(kind, Helper.crowd(seed, 6), seed, true)
					for u = -shown.warning, 3.5, 1 / 30 do
						local pose, weight = BossRig.attack(kind, u, shown.warning, shown.zones)
						local now = BossRig.blend(LeviathanRig.moves.breathe(u + seed * 5, 6), pose or {}, weight or 0)
						for _, point in LOW do
							local up = LeviathanRig.place(now, point[1], point[2])[2] - LeviathanRig.FLOOR
							t.expect(if up >= 8.5 then "above" else `{kind} {u}: {point[1]} at {up}`).toBe("above")
						end
					end
				end
			end
		end)

		t.it("moves without a jump from the first to the last moment of each attack", function()
			for _, kind in KINDS do
				local shown = Helper.attack(kind, Helper.crowd(4, 6), 4, true)
				local before = nil
				for u = -shown.warning, 5, 1 / 60 do
					local pose, weight = BossRig.attack(kind, u, shown.warning, shown.zones)
					local places = {}
					local now = BossRig.blend(LeviathanRig.moves.breathe(u + 9, 6), pose or {}, weight or 0)
					for name, at in { Head = { 0, 64.2, 59.7 }, Tail5 = TIP[2] } do
						local p = LeviathanRig.place(now, name, at)
						places[name] = V.new(p[1], p[2], p[3])
						if before then
							-- the tip of the tail, 150 studs from its root, comes down in a third of a second
							local step = (places[name] - before[name]).Magnitude
							t.expect(if step <= 24 then "smooth" else `{kind} {name} {u} {step}`).toBe("smooth")
						end
					end
					before = places
				end
			end
		end)
	end)
end

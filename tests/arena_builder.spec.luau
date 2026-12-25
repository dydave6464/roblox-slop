-- The Star Arena as it is really built: a flat free floor, the open side, the pad, and what tells the client
-- that it is loaded. And its board in the station.
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")
local World = require("./helpers/world")

local V = roblox.Vector3
local spec = Layout.starArena
local MIDDLE = V.new(spec.center.x, spec.floorY, spec.center.z)
local PAD = V.new(Layout.station.center.x, 506, Layout.station.center.z) -- the eyes of who stands in its middle
local FAR = V.new(spec.far.x, 0, spec.far.z)

return function(t)
	local w = World.build()
	local region = w.root:FindFirstChild("star_arena")
	local parts = {}
	for _, d in if region then region:GetDescendants() else {} do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end

	-- How far from the middle, flat, a part begins, and how high it reaches (its whole box).
	local function reach(p)
		local least, top = math.huge, -math.huge
		for _, x in { -0.5, 0, 0.5 } do
			for _, y in { -0.5, 0, 0.5 } do
				for _, z in { -0.5, 0, 0.5 } do
					local at = (p.CFrame * roblox.CFrame.new(p.Size * V.new(x, y, z))).Position
					least = math.min(least, V.new(at.X - MIDDLE.X, 0, at.Z - MIDDLE.Z).Magnitude)
					top = math.max(top, at.Y)
				end
			end
		end
		return least, top - MIDDLE.Y
	end
	local function tagged(tag, planetId)
		local out = {}
		for _, p in w.tags[tag] or {} do
			if planetId == nil or p:GetAttribute("PlanetId") == planetId then
				table.insert(out, p)
			end
		end
		return out
	end

	local station = {}
	for _, p in w.root:FindFirstChild("station"):GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.9 and p.CFrame.Position.Magnitude < 800 then
			table.insert(station, p)
		end
	end
	-- does the straight line from a to b go through the box of the part?
	local function crosses(p, a, b)
		local from, to, half = p.CFrame:PointToObjectSpace(a), p.CFrame:PointToObjectSpace(b), p.Size / 2
		local t0, t1 = 0, 1
		for _, axis in { "X", "Y", "Z" } do
			local start, step, h = from[axis], to[axis] - from[axis], half[axis]
			if math.abs(step) < 1e-9 then
				if math.abs(start) > h then
					return false
				end
			else
				local one, two = (-h - start) / step, (h - start) / step
				t0, t1 = math.max(t0, math.min(one, two)), math.min(t1, math.max(one, two))
				if t0 > t1 then
					return false
				end
			end
		end
		return true
	end
	-- What stands between a place on the station's landing pad, up to `within` studs from its middle, and one of the points.
	local function hiding(points, within, except)
		local far, near, out = 0, {}, {}
		for _, point in points do
			far = math.max(far, (point - PAD).Magnitude)
		end
		for _, p in station do -- what lies behind all points cannot
			if p ~= except and (p.CFrame.Position - PAD).Magnitude - p.Size.Magnitude / 2 < far then
				table.insert(near, p)
			end
		end
		for x = -14, 14, 2 do
			for z = -14, 14, 2 do
				for _, point in if x * x + z * z <= within * within then points else {} do
					for _, p in near do
						if crosses(p, V.new(x, 506, z), point) then
							table.insert(out, `{x} {z}: {p:GetFullName()} at {p.CFrame.Position}`)
						end
					end
				end
			end
		end
		return out
	end

	t.describe("Star Arena", function()
		t.it("is built, without warnings and with few parts", function()
			t.expect(region ~= nil).toBe(true)
			t.expect(#w.warnings).toBe(0)
			t.expect(#parts > 60 and #parts < 420).toBe(true)
			for _, p in parts do
				t.expect(p.Anchored).toBe(true)
			end
		end)

		t.it("has one solid floor of the layout's radius, its top at floorY", function()
			local floor = region:FindFirstChild("Floor"):FindFirstChild("Floor")
			t.expect(floor.CanCollide).toBe(true)
			t.expect(floor.Size.Y).toBe(spec.radius * 2)
			t.expect(floor.CFrame.Position.Y + floor.Size.X / 2).toBeCloseTo(spec.floorY, 1e-3)
		end)

		t.it("has nothing on the floor that anybody could run into", function()
			for _, p in parts do
				local from, top = reach(p)
				if p.CanCollide and from < spec.radius - 6 then
					t.expect(top <= 0.2).toBe(true)
				end
			end
		end)

		t.it("keeps the rock it stands on under its floor: seen, it would hide the marks of the attacks", function()
			local under = 0
			for _, p in parts do
				if p.Parent.Name == "Under" then
					local _, top = reach(p)
					under += 1
					t.expect(`{p.Name} {top < -1}`).toBe(`{p.Name} true`)
				end
			end
			t.expect(under > 0).toBe(true)
		end)

		t.it("is open on the side of the guardian, 90 studs high", function()
			for _, p in parts do
				local offset = V.new(p.CFrame.Position.X - MIDDLE.X, 0, p.CFrame.Position.Z - MIDDLE.Z)
				if offset.Magnitude > 40 and offset.Unit:Dot(FAR) > math.cos(math.rad(40)) then
					local _, top = reach(p)
					t.expect(top < 0.5).toBe(true)
				end
			end
		end)

		t.it("leaves the place free where the guardian's body goes round the edge, and the shots at it", function()
			local left = V.new(FAR.Z, 0, -FAR.X)
			local rim, pylons = 0, 0
			for _, p in parts do
				local from, top = reach(p)
				local side = (p.CFrame.Position - MIDDLE):Dot(left)
				local offset = V.new(p.CFrame.Position.X - MIDDLE.X, 0, p.CFrame.Position.Z - MIDDLE.Z).Magnitude
				if p.Parent.Name == "Pylons" then
					pylons += 1
					t.expect(from > 138).toBe(true)
				elseif side > 0 and offset > 90 and p.Parent.Name ~= "Floor" then
					t.expect(`{p.Name} {top < -17}`).toBe(`{p.Name} true`)
				end
				rim += if p.Parent.Name == "Rim" and side < 0 then 1 else 0
			end
			t.expect(rim > 0 and pylons > 0).toBe(true)
		end)

		t.it("carries the great star and its beam of the layout, high up, all light and nothing to touch", function()
			local pieces = region:FindFirstChild("Landmark"):GetChildren()
			t.expect(#pieces).toBe(#spec.landmark)
			t.expect(#pieces <= 6).toBe(true)
			for i, piece in pieces do
				local want = spec.landmark[i]
				t.expect(piece.CanCollide or piece.CanQuery or piece.CanTouch or piece.CastShadow).toBe(false)
				t.expect(piece.Material).toBe(roblox.Enum.Material.Neon)
				for _, child in piece:GetChildren() do
					t.expect(child:IsA("Light")).toBe(false) -- phones pay for those
				end
				t.expect((piece.CFrame.Position - MIDDLE - V.new(0, want.y, 0)).Magnitude).toBeCloseTo(0, 1e-3)
				local _, top = reach(piece)
				t.expect(top).toBeCloseTo(want.y + want.size.y / 2, 0.1)
				t.expect(want.y - want.size.y / 2 >= 150).toBe(true) -- over the guardian and the sign
			end
		end)

		t.it("is a landmark: the star at least six degrees high from the station, the beam twenty", function()
			local away = V.new(MIDDLE.X, 0, MIDDLE.Z).Magnitude
			local star, beam = 0, 0
			for _, piece in spec.landmark do
				local degrees = math.deg(math.atan2(piece.size.y, away))
				if piece.beam then
					beam = math.max(beam, degrees)
				else
					star = math.max(star, degrees)
				end
			end
			t.expect(star >= 6).toBe(true)
			t.expect(beam >= 20).toBe(true)
		end)

		t.it("is in free view from everywhere on the landing pad of the station", function()
			local star = MIDDLE + V.new(0, spec.landmark[1].y, 0)
			t.expect(#station > 300).toBe(true)
			t.expect(table.concat(hiding({ star }, 12), "; ")).toBe("")
		end)

		t.it("has its landing pad where people arrive, with its top on the floor", function()
			local pads = tagged("LandingPad", "star_arena")
			t.expect(#pads).toBe(1)
			t.expect(pads[1].CFrame.Position.X).toBeCloseTo(spec.pad.x, 1e-3)
			t.expect(pads[1].CFrame.Position.Z).toBeCloseTo(spec.pad.z, 1e-3)
			local _, top = reach(pads[1])
			t.expect(top >= 0 and top <= 0.2).toBe(true)
		end)

		t.it("has the eight rocks that SkyView waits for", function()
			t.expect(#tagged("PlanetRim", "star_arena")).toBe(8)
		end)

		t.it("has a big sign over the middle and a board beside the spawn pad", function()
			local signs = tagged("ArenaSign")
			t.expect(#signs).toBe(2)
			local big, board = signs[1], signs[2]
			if not big:GetAttribute("Big") then
				big, board = board, big
			end
			t.expect(big:GetAttribute("Big")).toBe(true)
			t.expect((big.CFrame.Position - MIDDLE).Magnitude > 25).toBe(true)
			local station = V.new(Layout.station.center.x, board.CFrame.Position.Y, Layout.station.center.z)
			local away = station - board.CFrame.Position
			t.expect(away.Magnitude > Layout.station.pad.radius + 5 and away.Magnitude < Layout.station.deckRadius).toBe(true)
			-- it looks to the pad, and down to who stands there
			local look = board.CFrame.LookVector
			t.expect(V.new(look.X, 0, look.Z).Unit:Dot(away.Unit)).toBeCloseTo(1, 1e-3)
			t.expect(look:Dot((PAD - board.CFrame.Position).Unit) > 0.95).toBe(true)
			t.expect(board.Size.X / away.Magnitude >= 0.24).toBe(true) -- large enough to read
		end)

		-- where the camera of a new player is: behind the back, 15 degrees down, towards -Z
		local START = roblox.CFrame.new(0, 510.1, 12.1) * roblox.CFrame.Angles(math.rad(-15), 0, 0)
		t.it("has its board in view at the start, between the beginner's line, the Coins and the buttons", function()
			for _, board in tagged("ArenaSign") do
				for _, x in if board:GetAttribute("Big") then {} else { -0.5, 0.5 } do
					for _, y in { -0.5, 0.5 } do
						local at = START:PointToObjectSpace((board.CFrame * roblox.CFrame.new(x * board.Size.X, y * board.Size.Y, 0)).Position)
						-- in parts of half the height of a screen of 16 to 9; the field of view is 70 degrees
						local across, up = at.X / -at.Z / math.tan(math.rad(35)), at.Y / -at.Z / math.tan(math.rad(35))
						t.expect(at.Z < 0).toBe(true)
						t.expect(across > -1 and across < 1.1 and up < 0.6 and up > 0).toBe(true)
					end
				end
			end
		end)

		t.it("has its board beside the walkways to the plots", function()
			for _, plot in w.tags.Plot or {} do
				local to = V.new(plot.PrimaryPart.CFrame.Position.X, 0, plot.PrimaryPart.CFrame.Position.Z)
				local side = V.new(-to.Z, 0, to.X).Unit
				for _, beside in { -5, 0, 5 } do
					for _, up in { 2, 6, 10 } do
						local from = V.new(0, Layout.station.deckTopY + up, 0) + side * beside
						for _, p in w.root:FindFirstChild("ArenaBoard", true):GetDescendants() do
							t.expect(if p:IsA("BasePart") and crosses(p, from, from + to) then p.Name else "free").toBe("free")
						end
					end
				end
			end
		end)

		t.it("has the whole face of its board in free view at the start, and nearly so from all over the landing pad", function()
			for _, board in tagged("ArenaSign") do
				if not board:GetAttribute("Big") then
					local points, half = {}, board.Size / 2
					for _, x in { -1, -0.5, 0, 0.5, 1 } do
						for _, y in { -1, 0, 1 } do
							table.insert(points, (board.CFrame * roblox.CFrame.new(x * (half.X - 0.7), y * (half.Y - 0.7), -half.Z)).Position)
						end
					end
					for _, point in points do
						for _, p in station do
							t.expect(if p ~= board and crosses(p, START.Position, point) then p:GetFullName() else "free").toBe("free")
						end
					end
					-- a lamp of the pad and the edge of a gate stand before a part of it for who is at the left edge:
					-- of the 149 places times 15 points at most one in fifteen
					t.expect(#hiding(points, 14, board) <= 149).toBe(true)
				end
			end
		end)

		local S = Layout.station
		local own = w.root:FindFirstChild("ArenaBoard", true):GetDescendants()
		local function polar(radius, degrees)
			return { x = radius * math.cos(math.rad(degrees)), z = radius * math.sin(math.rad(degrees)) }
		end

		-- Nine points of the name of a plot's owner, as it is turned to who stands at `eye`.
		local function nameOf(plot, eye)
			local gui = plot:FindFirstChild("OwnerSign", true)
			local at = gui.Parent.CFrame.Position
			local across = V.new(eye.Z - at.Z, 0, at.X - eye.X).Unit * gui.Size.X.Scale
			local points = {}
			for _, x in { -0.48, 0, 0.48 } do
				for _, y in { -0.48, 0, 0.48 } do
					table.insert(points, at + across * x + V.new(0, y * gui.Size.Y.Scale, 0))
				end
			end
			return points, gui.MaxDistance
		end

		t.it("leaves the name of every plot in view on the way there, also from the pad: no board and no cube before it", function()
			t.expect(#w.tags.Plot).toBe(12)
			for _, plot in w.tags.Plot do
				local to = plot.PrimaryPart.CFrame.Position
				local way = V.new(to.X, 0, to.Z).Unit
				local side = V.new(-way.Z, 0, way.X)
				local before = table.clone(own)
				for _, d in plot:GetDescendants() do
					if d:IsA("BasePart") and string.match(d.Name, "^Cube%d") then
						table.insert(before, d)
					end
				end
				local seen = 0
				for out = -20, 135, 5 do
					for _, beside in { -4, 0, 4 } do
						for _, up in { 6, 8, 10 } do -- the eyes, and the camera behind and over them
							local eye = way * out + side * beside + V.new(0, S.deckTopY + up, 0)
							local points, far = nameOf(plot, eye)
							for _, point in if (points[5] - eye).Magnitude <= far then points else {} do
								seen += 1
								for _, p in before do
									t.expect(if p:IsA("BasePart") and crosses(p, eye, point) then `{plot.Name}: {p.Name} from {out}` else "free").toBe("free")
								end
							end
						end
					end
				end
				t.expect(seen > 1500).toBe(true)
			end
		end)

		-- Of the arena its star counts: from the left edge of the pad the board stands before its floor, a line behind
		-- the plots, before the foot of the beam and the lower half of the star's upright ray.
		t.it("hides nothing with its board: no gate, shop, Core, recycler or board, no name over them or over a plot, nor the star", function()
			-- what stands on the deck: { [its name] = points of it }; what lies flat on the floor is left out
			local things = {}
			local function add(name, point)
				if point.Y > S.deckTopY + 1.8 then
					things[name] = things[name] or {}
					table.insert(things[name], point)
				end
			end
			for _, piece in spec.landmark do
				for _, k in if piece.beam then {} else { -0.4, 0, 0.4 } do
					add("arena", MIDDLE + V.new(k * piece.size.x, piece.y, 0))
					add("arena", MIDDLE + V.new(0, piece.y + math.max(k, 0) * piece.size.y, 0))
					add("arena", MIDDLE + V.new(0, piece.y, k * piece.size.z))
				end
			end
			for y = S.core.light.from, S.core.light.from + S.core.light.height, 4 do -- seen only while it fills
				add("StationCore", V.new(S.core.pos.x, S.core.pos.y + y, S.core.pos.z))
			end
			for _, thing in w.root:FindFirstChild("station"):FindFirstChild("Station"):GetChildren() do
				for _, d in if thing.Name ~= "ArenaBoard" and not thing:IsA("BasePart") then thing:GetDescendants() else {} do
					if d:IsA("BasePart") and d.Transparency < 0.9 then
						for _, x in { -0.45, 0.45 } do
							for _, y in { -0.45, 0.45 } do
								for _, z in { -0.45, 0.45 } do
									add(thing.Name, (d.CFrame * roblox.CFrame.new(d.Size * V.new(x, y, z))).Position)
								end
							end
						end
					elseif d:IsA("BillboardGui") then -- a name that floats
						local at = d.Parent.CFrame.Position
						local across = V.new(-at.Z, 0, at.X).Unit * d.Size.X.Scale
						for _, x in { -0.5, 0, 0.5 } do
							for _, y in { -0.5, 0.5 } do
								add(thing.Name, at + across * x + V.new(0, y * d.Size.Y.Scale, 0))
							end
						end
					end
				end
			end
			for _, plot in w.tags.Plot do
				things[plot.Name] = nameOf(plot, V.zero)
			end
			for _, name in { "Plot1", "Plot10", "StationCore", "StarRecycler", "AscensionGate", "TradingArea", "AuraZone", "Leaderboards" } do
				t.expect(`{name}: {things[name] ~= nil}`).toBe(`{name}: true`)
			end
			for _, one in S.gates do
				t.expect(`{one.name}: {things[one.name .. " Gate"] ~= nil}`).toBe(`{one.name}: true`)
			end
			for _, one in S.shops do
				t.expect(`{one.name}: {things[one.name] ~= nil}`).toBe(`{one.name}: true`)
			end
			local hidden = {}
			for name, points in things do
				for x = -14, 14, 4 do
					for z = -14, 14, 4 do
						for _, point in if x * x + z * z <= 200 then points else {} do
							for _, p in own do
								if p:IsA("BasePart") and crosses(p, V.new(x, 506, z), point) then
									hidden[name] = (hidden[name] or 0) + 1
								end
							end
						end
					end
				end
				for _, point in points do -- nor for who has just arrived
					for _, p in own do
						if p:IsA("BasePart") and crosses(p, START.Position, point) then
							hidden[name] = (hidden[name] or 0) + 1
						end
					end
				end
			end
			t.expect(hidden).toEqual({})
		end)

		t.it("has its board in no straight way from the pad", function()
			local ways = { core = S.core.pos, recycler = S.recycler.pos, ascension = S.ascension.pos, aura = S.auraZone.center, trading = polar(62, 165) }
			for _, list in { S.gates, S.shops, S.boards } do
				for i, one in list do
					ways[one.name or one.id or i] = one.pos
				end
			end
			for id, place in Layout.places do
				ways["way to " .. id] = { x = place.center.x, z = place.center.z }
			end
			for name, to in ways do
				local along = V.new(to.x, 0, to.z)
				along = along.Unit * math.min(along.Magnitude, S.deckRadius)
				local side = V.new(-along.Z, 0, along.X).Unit
				for _, beside in { -5, -2.5, 0, 2.5, 5 } do
					for _, up in { 1, 4, 7, 10 } do -- also for who jumps
						local from = V.new(0, S.deckTopY + up, 0) + side * beside
						for _, p in own do
							t.expect(if p:IsA("BasePart") and crosses(p, from, from + along) then `{name}: {p.Name}` else "free").toBe("free")
						end
					end
				end
			end
		end)
	end)
end

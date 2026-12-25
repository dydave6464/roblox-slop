-- src/client/WingRig.luau: bones where Blender has them, poses turned into the axes of the meshes, meshes that may
-- fail to load.
local roblox = require("@lune/roblox")

local WingModels = require("../src/shared/WingModels")
local Extent = require("./helpers/wing_extent")
local Outline = require("./helpers/wing_outline")
local Skin = require("./helpers/wing_skin")
local load = require("./helpers/wing_rig")

local CF, V = roblox.CFrame, roblox.Vector3
local TURN = CF.Angles(0, math.pi, 0)
local ALL = {}
for wing in WingModels do
	table.insert(ALL, wing)
end

local function mirrored(cf)
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CF.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

-- places of the bones of a RIGHT wing in the axes of WingModels, from its numbers alone; turn(b) -> CFrame
local function solve(wing, turn)
	local rest, now = {}, {}
	for _, b in WingModels[wing].bones do
		rest[b.name] = CF.new(table.unpack(b.rest))
		local from = if b.parent == "root" then rest[b.name] else now[b.parent] * rest[b.parent]:ToObjectSpace(rest[b.name])
		now[b.name] = from * turn(b)
	end
	return now
end

local function angles(p)
	return if p then CF.new(p[4] or 0, p[5] or 0, p[6] or 0) * CF.Angles(math.rad(p[1]), math.rad(p[2]), math.rad(p[3])) else CF.new()
end

local function gap(a, b)
	local turn = a:ToObjectSpace(b)
	return (a.Position - b.Position).Magnitude + (turn.XVector - V.xAxis).Magnitude + (turn.YVector - V.yAxis).Magnitude
end

return function(t)
	t.describe("WingRig", function()
		local s = load({ uploaded = ALL })
		for _, wing in ALL do
			s.module.ask(wing)
		end
		t.it("puts every bone where Blender has it, the left wing as a mirror image", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				local want = solve(wing, function()
					return CF.new()
				end)
				for i, side in rig.sides do
					for name, joint in side.byName do
						local place = if i == 1 then want[name] else mirrored(want[name])
						local off = gap(s.module.place(joint, "rest"), place * TURN)
						t.expect(if off < 2e-3 then "" else `{wing} {name} {side.side} {off}`).toBe("")
						t.expect(joint.bone.Name).toBe(name .. if i == 1 then "_R" else "_L")
					end
				end
			end
		end)
		t.it("turns the poses into the axes of the meshes, on both sides", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				if rig.drawn then
					continue
				end
				local want = solve(wing, function(b)
					return if b.kind == "piston" then CF.new() else angles(b.poses.settle)
				end)
				s.module.still(rig, 1)
				for i, side in rig.sides do
					for _, joint in side.joints do
						local place = if i == 1 then want[joint.data.name] else mirrored(want[joint.data.name])
						local off = gap(s.module.place(joint, "now"), place * TURN)
						t.expect(if off < 5e-3 then "" else `{wing} {joint.data.name} {side.side} {off}`).toBe("")
					end
				end
			end
		end)
		-- how wide a player standing, walking or flying makes them; each: looks at them ten times a second, instead
		-- gesture: made from the second second on; without one: none
		local function held(rig, changes, seconds, whole, gesture, each)
			local input = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = false, fold = 0 }
			for key, value in changes do
				input[key] = value
			end
			local live, wide = s.motion.new(rig.kind, 3), 0
			live.nextGesture = math.huge
			for k = 1, seconds * 20 do
				if gesture and k == 20 then
					live.gesture, live.started, live.one = gesture, live.clock, if gesture == "stretch" then 1 else 0
				end
				s.motion.advance(live, 1 / 20, input)
				s.module.step(rig, live, whole)
				if k > 20 and k % 2 == 0 then
					if each then
						each()
					else
						wide = math.max(wide, Extent.of(s.module, rig).widest)
					end
				end
			end
			return wide
		end
		t.it("stands no wider than 80 % of the span, and never wider than it flies", function()
			for _, wing in ALL do
				local rig, span = s.build(wing), WingModels[wing].span
				local idle, walk, fly = held(rig, {}, 9, true), held(rig, { speed = 16 }, 3, true), held(rig, { speed = 60, flying = true, grounded = false }, 6, true)
				local far = held(rig, {}, 6, false) -- after the flight, only the arms and now and then a feather
				t.expect(if idle <= 0.8 * span then "" else `{wing} stands {idle / span}`).toBe("")
				local run = held(rig, { speed = 24 }, 4, true)
				t.expect(if run <= 0.8 * span and run <= idle + 0.04 * span then "" else `{wing} stands {idle / span}, runs {run / span}`).toBe("")
				t.expect(if walk <= 0.87 * span and walk < fly then "" else `{wing} walks {walk / span}, flies {fly / span}`).toBe("")
				t.expect(if far <= fly then "" else `{wing} far away {far / span}`).toBe("")
				for _, gesture in s.motion.GESTURES[rig.kind] do -- these may go over the 80 %
					local peak = held(rig, {}, 4, true, gesture)
					t.expect(if peak < fly then "" else `{wing} {gesture} {peak / span}, flies {fly / span}`).toBe("")
				end
			end
		end)
		t.it("stays off the floor while it idles, walks and runs, whatever gesture it makes", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				local lowest = 0
				local function look()
					for _, p in Extent.points(s.module, rig, "out") do
						lowest = math.min(lowest, p.Y)
					end
				end
				held(rig, {}, 6, true, nil, look)
				for _, speed in { 16, 24 } do
					held(rig, { speed = speed }, 2.5, true, nil, look)
				end
				for _, gesture in s.motion.GESTURES[rig.kind] do
					held(rig, {}, 4, true, gesture, look)
				end
				t.expect(if lowest > -3.45 then "" else `{wing} goes through the floor, {lowest}`).toBe("")
			end
		end)
		t.it("leaves the head and what is above it free, standing and walking", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				local head, crossed = math.huge, 0
				for _, speed in { 0, 16 } do
					held(rig, { speed = speed }, 5, true, nil, function()
						head, crossed = math.min(head, Extent.head(s.module, rig)), math.max(crossed, Extent.crossed(s.module, rig))
					end)
				end
				t.expect(if head > 0.45 and crossed < 0.025 then "" else `{wing}: {head} studs beside the head, {crossed} crossed`).toBe("")
			end
		end)
		t.it("keeps big wings out of the lower third of the player's own view, off the floor and off the face", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				t.expect(rig.drawn or WingModels[wing].span <= 9).toBe(true)
				if not rig.drawn or wing == "solar" then -- Solar is only lifted off the floor
					continue
				end
				local low, back, n = 0, 0, 0
				held(rig, {}, 9, true, nil, function()
					n += 1
					if n % 4 == 0 then
						low, back = low + Extent.low(s.module, rig), math.max(back, Extent.of(s.module, rig).back)
					end
				end)
				low /= math.floor(n / 4)
				-- the bands of Nebula are thin and hang at the sides: higher up they would cover the head
				t.expect(if low < (if wing == "nebula" then 0.4 else 0.13) and back < 10 then "" else `{wing}: {low} low, {back} back`).toBe("")
				s.module.still(rig, 1)
				for _, p in Extent.points(s.module, rig, "out") do
					t.expect(if p.Y > -3.4 then "" else `{wing} goes through the floor, {p.Y}`).toBe("")
					local face = p.Z < -0.6 and math.abs(p.X) < 1.2 and p.Y > 0
					t.expect(if face then `{wing} is before the face` else "").toBe("")
				end
			end
		end)
		t.it("runs with the blades of Fortune beside the player's own view, not before its lower third", function()
			local rig, low, back = s.build("fortune"), 0, 0
			held(rig, { speed = 24 }, 4, true, nil, function()
				low, back = math.max(low, Extent.low(s.module, rig)), math.max(back, Extent.of(s.module, rig).back)
			end)
			t.expect(if low < 0.25 and back < 12 then "" else `{low} low, {back} back`).toBe("")
		end)
		t.it("points the needle of the Pathfinder at the goal, on both wings, about its own axis only", function()
			local rig = s.build("pathfinder")
			local live = s.motion.new(rig.kind, 3)
			local input = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = false, fold = 0 }
			for _, turn in { 0, 1, -2 } do
				rig.root.CFrame = CF.new(3, 8, 2) * CF.Angles(0, turn, 0)
				for _, way in { V.new(100, 0, 0), V.new(-40, 30, 70), V.new(0, -10, -300) } do
					rig.compass = way
					s.motion.advance(live, 1 / 60, input)
					s.module.step(rig, live, true)
					for _, side in rig.sides do
						local joint = side.byName.compass
						local place = rig.root.CFrame * s.module.place(joint, "now")
						local flat = place:VectorToObjectSpace(way) * V.new(1, 0, 1)
						t.expect((flat.Unit - V.new(0, 0, -1)).Magnitude < 1e-3).toBe(true)
						t.expect((joint.bone.Transform.YVector - V.yAxis).Magnitude < 1e-4).toBe(true)
					end
				end
			end
		end)
		-- the turn of a ring since the last look, in degrees about its axis, and how far the axis leans from where it stood
		local function turned(before, now, axis)
			local by = before:ToObjectSpace(now)
			local across = axis:Cross(V.new(0.3, 0.2, 1)).Unit
			local to = by:VectorToWorldSpace(across)
			local lean = math.deg(math.acos(math.clamp(by:VectorToWorldSpace(axis).Unit:Dot(axis), -1, 1)))
			return math.deg(math.atan2(across:Cross(to):Dot(axis), across:Dot(to))), lean
		end
		local STAND = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = true, calm = false, fold = 0 }
		local function with(changes)
			local input = table.clone(STAND)
			for key, value in changes do
				input[key] = value
			end
			return input
		end
		t.it("turns the rings of Supernova, Ancient Star and Fortune in their own plane, near and far, and not under ReducedMotion", function()
			for wing, rings in { supernova = { ring = 30 }, ancient_star = { ring1 = 26, ring2 = -40 }, fortune = { ring = 30, ring2 = -40 } } do
				local rig = s.build(wing)
				local live = s.motion.new(rig.kind, 3)
				local function speeds(input, whole)
					local total = {}
					for _ = 1, 30 do -- the wings follow what the player does now
						s.motion.advance(live, 1 / 30, input)
						s.module.step(rig, live, whole)
					end
					for _ = 1, 60 do
						local before = {}
						for i, side in rig.sides do
							for name in rings do
								before[name .. i] = side.byName[name].now
							end
						end
						s.motion.advance(live, 1 / 30, input)
						s.module.step(rig, live, whole)
						for i, side in rig.sides do
							for name in rings do
								local turn, lean = turned(before[name .. i], side.byName[name].now, side.byName[name].spin)
								t.expect(if lean < 2.5 then "" else `{wing} {name} leans {lean}`).toBe("")
								total[name .. i] = (total[name .. i] or 0) + turn / 2
							end
						end
					end
					return total
				end
				local near, far = speeds(STAND, true), speeds(STAND, false)
				local flying = speeds(with({ speed = 60, grounded = false, flying = true }), true)
				local calm = speeds(with({ calm = true }), true)
				for name, want in rings do
					for i, sign in { 1, -1 } do -- the left one is the mirror image
						local key = name .. i
						t.expect(if math.abs(near[key] - sign * want) < 3 then "" else `{wing} {key}: {near[key]} a second`).toBe("")
						t.expect(if math.abs(far[key] - sign * want) < 3 then "" else `{wing} {key} far: {far[key]} a second`).toBe("")
						t.expect(if flying[key] / want * sign > 1.5 then "" else `{wing} {key} flying: {flying[key]} a second`).toBe("")
						t.expect(if math.abs(calm[key]) < 1 then "" else `{wing} {key} calm: {calm[key]} a second`).toBe("")
					end
				end
			end
		end)
		t.it("turns the rings of Ancient Star about the axis of the real mesh", function()
			local rig, seen = s.build("ancient_star"), 0
			for _, mesh in Skin.meshes("ancient_star") do
				for i, held in mesh.held do
					local side = rig.sides[if held[1] and string.sub(held[1], -1) == "R" then 1 else 2]
					local joint = held[1] and side.byName[string.sub(held[1], 1, -3)]
					if joint and joint.spin and held[2] > 0.99 then
						local p = s.module.place(joint, "rest"):PointToObjectSpace(V.new(mesh.points[3 * i - 2], mesh.points[3 * i - 1], mesh.points[3 * i]))
						local off = math.abs(p:Dot(joint.spin))
						t.expect(if off < 0.4 then "" else `{held[1]}: {off} studs out of the plane`).toBe("")
						seen += 1
					end
				end
			end
			t.expect(seen > 1000).toBe(true)
		end)
		t.it("shows the head past the skin of every wing, from the player's own camera and from straight behind", function()
			-- a little less than what Galaxy leaves free, whose picture was approved
			for _, wing in ALL do
				local rig = s.build(wing)
				local function look(what, least)
					local free = Skin.head(s.module, rig)
					t.expect(if free.own >= least and free.behind >= least then "" else `{wing} {what}: {free.own} own view, {free.behind} from behind`).toBe("")
				end
				s.module.still(rig, 1)
				look("standing", 0.55)
				local turns = {}
				for _, joint in rig.sides[1].joints do
					turns[1] = turns[1] or joint.spin
				end
				for k = 1, if turns[1] then 6 else 0 do -- wherever the rings are
					rig.turned = 2.3 * k
					local live = s.motion.new(rig.kind, 3)
					s.motion.advance(live, 1 / 20, STAND)
					s.module.step(rig, live, true)
					look(`with its rings after {rig.turned} s`, 0.55)
				end
				held(rig, { speed = 24 }, 2, true)
				look("running", 0.45) -- Nebula streams past the head
			end
		end)
		t.it("moves each head of the Hydra a little, in a rhythm of its own, less under ReducedMotion and not in the fold", function()
			local rig = s.build("hydra")
			local HEADS = { "n1_5", "n2_5", "n3_5", "n4_5", "n5_5", "n6_5" }
			-- the ways the heads look, seen from the root of their own necks
			local function ways(input, swing)
				local own = s.module.HEADS
				s.module.HEADS = swing
				local live, seen = s.motion.new(rig.kind, 3), {}
				for k = 1, 12 * 30 do
					s.motion.advance(live, 1 / 30, input)
					s.module.step(rig, live, true)
					for i, side in rig.sides do
						for _, name in HEADS do
							local base, key = side.byName[string.sub(name, 1, 3) .. "2"], name .. i
							seen[key] = seen[key] or {}
							seen[key][k] = s.module.place(base, "now"):ToObjectSpace(s.module.place(side.byName[name], "now")).YVector
						end
					end
				end
				s.module.HEADS = own
				return seen
			end
			-- how far each strays from what cloth alone does: the most, in degrees, and when it is there
			local function strays(input)
				local alive, cloth, most, when = ways(input, s.module.HEADS), ways(input, 0), {}, {}
				for key, list in alive do
					most[key] = 0
					for k = 40, #list do
						local off = math.deg(math.acos(math.clamp(list[k].Unit:Dot(cloth[key][k].Unit), -1, 1)))
						if off > most[key] then
							most[key], when[key] = off, k
						end
					end
				end
				return most, when
			end
			local most, when = strays(STAND)
			local calm, folded = strays(with({ calm = true })), strays(with({ fold = 1 }))
			local moments = {}
			for key, off in most do
				t.expect(if off > 6 and off < 20 then "" else `{key} strays {off}`).toBe("")
				t.expect(if calm[key] > 0 and calm[key] < 0.7 * off then "" else `{key} calm {calm[key]}`).toBe("")
				t.expect(if folded[key] < 0.1 then "" else `{key} folded {folded[key]}`).toBe("")
				moments[when[key]] = true
			end
			local different = 0
			for _ in moments do
				different += 1
			end
			t.expect(if different >= 8 then "" else `only {different} rhythms`).toBe("")
		end)
		t.it("keeps the sun of the Eclipse and the great eye of the Seraph on the root bone, which never moves", function()
			for _, wing in { "eclipse", "seraph" } do
				local rows = {}
				for _, row in Outline[wing].out do
					rows[row[1]] = true
				end
				t.expect(if rows.root then "" else `{wing} has nothing on its root bone`).toBe("")
				local rig = s.build(wing)
				local bone = rig.root:FindFirstChild("root")
				local before = bone.CFrame
				held(rig, { speed = 60, flying = true, grounded = false }, 2, true)
				t.expect(bone.CFrame == before and bone.Parent == rig.root).toBe(true)
			end
		end)
		t.it("poses the arms the same with and without the feathers, for less work", function()
			local real = s.motion.remember
			for _, wing in ALL do
				local whole, arms = s.build(wing), s.build(wing)
				local one, two = s.motion.new(whole.kind, 5), s.motion.new(arms.kind, 5)
				whole.seed, arms.seed = 5, 5
				local work = { 0, 0 }
				for i = 1, 40 do
					local input = { speed = 60, rise = 2, turning = 0.3, grounded = false, flying = true, meditating = false, busy = false, calm = false, fold = 0 }
					s.motion.advance(one, 1 / 15, input)
					s.motion.advance(two, 1 / 15, input)
					for k, pair in { { whole, one, true }, { arms, two, false } } do
						s.motion.remember = function(...)
							work[k] += 1
							return real(...)
						end
						s.module.step(pair[1], pair[2], pair[3])
						s.motion.remember = real
					end
				end
				local off = 0
				for k, side in whole.sides do
					for name, joint in side.byName do
						if joint.always and joint.data.kind ~= "piston" then
							off = math.max(off, gap(joint.now, arms.sides[k].byName[name].now))
						end
					end
				end
				t.expect(if off < 1e-4 then "" else `{wing}: {off}`).toBe("")
				t.expect(work[2] <= work[1]).toBe(true)
				if wing == "phoenix" or wing == "seraph" then
					t.expect(work[2] < work[1] / 2).toBe(true)
				end
			end
		end)
		t.it("looks at the feathers of somebody far away after more than a second, however seldom they move", function()
			for _, dt in { 1 / 20, 0.1, 0.2 } do
				local rig = s.build("phoenix")
				local live, looks, last = s.motion.new(rig.kind, 3), 0, nil
				local input = { speed = 60, rise = 2, turning = 0.3, grounded = false, flying = true, meditating = false, busy = false, calm = false, fold = 0 }
				for _ = 1, math.round(10 / dt) do
					s.motion.advance(live, dt, input)
					s.module.step(rig, live, false, dt)
					local now = rig.sides[1].byName.f2_2.now
					looks += if last and now ~= last then 1 else 0
					last = now
				end
				t.expect(if looks >= 6 and looks <= 8 then "" else `{looks} looks in 10 s, {dt} s apart`).toBe("")
			end
		end)
		t.it("still moves every wing when only the arms do", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				local moving = 0
				for _, joint in rig.sides[1].joints do
					moving += if joint.always then 1 else 0
				end
				t.expect(if moving >= 3 and moving <= 8 then "" else `{wing}: {moving}`).toBe("")
			end
		end)
		t.it("carries on from a still picture, whose pose a copy keeps, and stays whole at any size", function()
			local rig = s.build("phoenix", "normal", 1.15)
			s.module.still(rig, 1)
			local joint = rig.sides[1].byName.f3_2
			local pictured = s.module.place(joint, "now")
			t.expect(gap(joint.bone.CFrame, joint.rest * joint.now) < 1e-4).toBe(true)
			local live = s.motion.new(rig.kind, 3)
			live.gesture, live.nextGesture = "", math.huge
			local input = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = true, fold = 0 }
			for _ = 1, 30 do
				s.motion.advance(live, 1 / 60, input)
			end
			s.module.step(rig, live, true)
			t.expect(gap(joint.bone.CFrame, joint.rest) < 1e-4).toBe(true)
			t.expect((s.module.place(joint, "now").Position - pictured.Position).Magnitude < 0.6).toBe(true) -- it only breathes
			local small = s.build("phoenix", "normal", 1)
			for name, other in small.sides[2].byName do
				local a, b = s.module.place(other, "rest").Position * 1.15, s.module.place(rig.sides[2].byName[name], "rest").Position
				t.expect((a - b).Magnitude < 1e-3).toBe(true)
			end
		end)
		t.it("keeps the two ends of a piston looking at each other", function()
			local rig = s.build("mechanical")
			local live = s.motion.new(rig.kind, 3)
			for _ = 1, 200 do
				s.motion.advance(live, 1 / 60, { speed = 60, rise = 0, turning = 1, grounded = false, flying = true, meditating = false, busy = false, calm = false, fold = 0 })
				s.module.step(rig, live, true)
			end
			for _, side in rig.sides do
				t.expect(#side.pistons).toBe(2)
				for _, pair in side.pistons do
					local a, b = s.module.place(pair[1], "now"), s.module.place(pair[2], "now")
					local way = (b.Position - a.Position).Unit
					t.expect(a.YVector:Dot(way) > 0.9999 and b.YVector:Dot(way) < -0.9999).toBe(true)
				end
			end
		end)
		t.it("puts the points on the bones that carry them", function()
			for _, wing in ALL do
				local rig = s.build(wing)
				for i, sign in { 1, -1 } do
					local at = WingModels[wing].points.Tip.at
					t.expect((s.module.tip(rig, i) - V.new(sign * at[1], at[2], at[3])).Magnitude < 2e-3).toBe(true)
				end
				t.expect(#rig.points.Aura).toBe(1)
			end
		end)
		t.it("names places of feathers for the gun, right and left in turn", function()
			for _, wing in ALL do
				local places = s.module.feathers(s.build(wing))
				t.expect(#places >= 8 and #places <= 24 and #places % 2 == 0).toBe(true)
				for i = 1, #places, 2 do
					local a, b = places[i].Position, places[i + 1].Position
					t.expect((a - V.new(-b.X, b.Y, b.Z)).Magnitude < 1e-3).toBe(true)
				end
			end
		end)
	end)

	t.describe("WingRig meshes", function()
		t.it("are loaded once, all at the same time, and tell when they are here", function()
			local s = load({ meshes = "later" })
			s.Assets.wings.starter = nil
			local heard = {}
			s.module.onReady(function(wing)
				table.insert(heard, wing)
			end)
			s.module.ask("phoenix")
			s.module.ask("phoenix")
			s.module.ask("starter") -- not uploaded: nothing to wait for
			t.expect(s.module.ready("phoenix")).toBe(false)
			s.world.advance(0.6)
			t.expect(heard).toEqual({ "phoenix" })
			t.expect(s.module.ready("phoenix") and not s.module.ready("starter") and not s.module.exists("starter")).toBe(true)
			local n = 0
			for _, times in s.asked do
				t.expect(times).toBe(1)
				n += 1
			end
			t.expect(n).toBe(6)
		end)
		t.it("that fail leave the wings not ready, and are asked for again later", function()
			local s = load()
			local missing = s.Assets.wings.phoenix.body_R
			s.meshes = {}
			for _, id in s.Assets.wings.phoenix do
				s.meshes[id] = id ~= missing
			end
			local heard = 0
			s.module.onReady(function()
				heard += 1
			end)
			s.module.ask("phoenix")
			s.world.advance(1)
			t.expect(s.module.ready("phoenix") or heard > 0).toBe(false)
			t.expect(#s.world.warnings).toBe(1)
			s.meshes[missing] = true
			s.world.advance(31)
			t.expect(s.module.ready("phoenix") and heard == 1).toBe(true)
			t.expect(#s.world.warnings).toBe(1)
		end)
	end)
end

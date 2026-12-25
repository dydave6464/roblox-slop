-- What src/client/GunVisuals.luau builds, and what its animations leave behind.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local GunModels = require("../src/shared/GunModels")
local GunRules = require("../src/shared/GunRules")
local TrailRules = require("../src/shared/TrailRules")
local WorldLight = require("../src/shared/WorldLight")
local WINGS = require("./helpers/coming_wings").all

local CF, V, Enum = roblox.CFrame, roblox.Vector3, roblox.Enum
local FRAME = 1 / 60
local TURN = CF.Angles(0, -math.pi / 2, 0)

-- options: touch, quality, still (ReducedMotion), meshes ("none", "later", else at once)
local function visuals(options)
	options = options or {}
	local shared = { Assets = Assets, Catalog = Catalog, GunModels = GunModels, GunRules = GunRules, TrailRules = TrailRules, WorldLight = WorldLight }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local s = { asked = {}, meshes = options.meshes, players = { LocalPlayer = {} }, space = Client.instance("Model", "Workspace"), gui = { ReducedMotionEnabled = options.still == true } }
	function s.gui.GetPropertyChangedSignal()
		return { Connect = function(_, f)
			s.motionChanged = f
		end }
	end
	local function meshPart()
		local mesh = Client.instance("MeshPart")
		mesh.IsA = function(_, class)
			return class == "MeshPart" or class == "BasePart"
		end
		mesh.Clone = function()
			local copy = meshPart()
			copy.MeshId = mesh.MeshId
			return copy
		end
		return mesh
	end
	s.looks = Client.load("src/client/WingLooks.luau", { services = {} })
	s.module, s.world = Client.load("src/client/GunVisuals.luau", {
		globals = {
			Content = { fromUri = function(uri)
				return uri
			end },
			UserSettings = function()
				return { GameSettings = { SavedQualityLevel = { Value = options.quality or 0 } } }
			end,
		},
		workspace = s.space,
		siblings = { WingLooks = s.looks },
		services = {
			AssetService = { CreateMeshPartAsync = function(_, id, how)
				s.asked[id] = (s.asked[id] or 0) + 1
				assert(how.CollisionFidelity == Enum.CollisionFidelity.Box and how.RenderFidelity == Enum.RenderFidelity.Automatic)
				if s.meshes == "later" then
					coroutine.yield(0.5)
				elseif s.meshes == "none" then
					error("not allowed")
				end
				local mesh = meshPart()
				mesh.MeshId = id
				return mesh
			end },
			GuiService = s.gui,
			Players = s.players,
			ReplicatedStorage = { WaitForChild = function()
				return shared
			end },
			RunService = { RenderStepped = { Connect = function(_, f)
				assert(s.step == nil, "a second step")
				s.step = f
				return { Disconnect = function()
					s.step = nil
				end }
			end } },
			UserInputService = { TouchEnabled = options.touch == true },
		},
	})
	s.module.start()
	-- a character that holds the gun; its root part stands at `at`
	function s.hold(model, at)
		local character, root = Client.instance("Model", "Character"), Client.instance("Part", "HumanoidRootPart")
		character.Parent, root.Parent = s.space, character
		root.CFrame = at or CF.new()
		model.Parent = character
		return character, root
	end
	-- parts of flashes and rings in the world: all that were ever made, and those one sees
	function s.splinters()
		local folder = s.space:FindFirstChild("GunBursts")
		local seen, lights = 0, 0
		for _, part in if folder then folder:GetChildren() else {} do
			seen += if part.Transparency < 1 then 1 else 0
			local light = part:FindFirstChildOfClass("PointLight")
			lights += if light and light.Enabled then 1 else 0
		end
		return if folder then #folder:GetChildren() else 0, seen, lights
	end
	function s.run(seconds, watch)
		for _ = 1, math.round(seconds / FRAME) do
			if s.step then
				s.step(FRAME)
			end
			if watch then
				watch()
			end
		end
	end
	return s
end

local function parts(model)
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			out[d.Name] = d
		end
	end
	return out
end

local function count(model)
	return #model:GetDescendants()
end

-- Where a welded part really is, from the welds alone.
local function placeOf(part)
	local weld = part:FindFirstChildOfClass("Weld")
	if not weld then
		return part.CFrame
	end
	return placeOf(weld.Part0) * weld.C0 * (weld.C1 or CF.new()):Inverse()
end

-- everything that shows in a whole gun, to compare
local function state(model)
	local out = {}
	local function rounded(...)
		local list = { ... }
		for i, n in list do
			list[i] = math.round(n * 1000) + 0 -- no -0
		end
		return table.concat(list, " ")
	end
	for name, part in parts(model) do
		out[name] = `{rounded(placeOf(part):GetComponents())} {rounded(part.Size.X, part.Size.Y, part.Size.Z)} {part.Color:ToHex()} {part.Material.Name} {part.Transparency}`
	end
	for _, d in model:GetDescendants() do
		if d.ClassName == "ParticleEmitter" or d.ClassName == "PointLight" then
			out[d.ClassName] = d.Enabled
		end
	end
	return out
end

local function feathers(n)
	local out = {}
	for i = 1, n do
		out[i] = CF.new((if i % 2 == 0 then -1 else 1) * (2 + i * 0.3), 2, 2)
	end
	return out
end

local WING = {} -- a wing for each gun
for wingType in WINGS do
	WING[GunRules.gunOf(wingType)] = wingType
end

return function(t)
	t.describe("GunVisuals.build", function()
		t.it("makes a complete gun for every wing and mutation, that touches nothing", function()
			local s = visuals()
			for wingType in WINGS do
				local gun = GunModels[GunRules.gunOf(wingType)]
				for mutation in Catalog.mutations do
					local model = s.module.build(wingType, mutation, 3)
					local own = parts(model)
					t.expect(model.Name).toBe("Gun")
					t.expect(model.PrimaryPart).toBe(own.Grip)
					t.expect(model.Parent).toBeNil()
					local pieces = 0
					for name, part in own do
						pieces += if string.find(name, "^Piece_") then 1 else 0
						t.expect(part.CanCollide or part.CanQuery or part.CanTouch or part.Anchored).toBe(false)
						t.expect(part.Massless).toBe(true)
					end
					t.expect(pieces).toBe(#gun.pieces)
					local muzzle, left = own.Grip:FindFirstChild("Muzzle"), own.Grip:FindFirstChild("LeftGrip")
					t.expect(muzzle.Position.Z < -2 and left.Position.Z < 0).toBe(true)
					model:Destroy()
				end
			end
			t.expect(s.step).toBeNil() -- nothing runs for a gun at rest
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("colours the slots after the wing and its mutation, and nothing glows in a pale colour", function()
			local s = visuals()
			for wingType in WINGS do
				for mutation in Catalog.mutations do
					local c1, c2, edge = s.looks.colors(wingType, mutation)
					local wanted = {
						body = { c1, Enum.Material.SmoothPlastic }, second = { c2, Enum.Material.SmoothPlastic },
						metal = { roblox.Color3.fromRGB(58, 62, 74), Enum.Material.Metal },
						light = { edge, Enum.Material.Neon }, glass = { edge, Enum.Material.Glass },
					}
					local model = s.module.build(wingType, mutation, 0)
					local own = parts(model)
					for _, data in GunModels[GunRules.gunOf(wingType)].pieces do
						local part, look = own["Piece_" .. data.name], wanted[data.slot]
						t.expect(part.Color:ToHex()).toBe(look[1]:ToHex())
						t.expect(part.Material).toBe(look[2])
						t.expect(part.Transparency > 0).toBe(data.slot == "glass")
						if data.slot == "light" then
							local c = part.Color
							t.expect(math.max(c.R, c.G, c.B) <= 0.81 and math.min(c.R, c.G, c.B) < 0.5).toBe(true)
						end
					end
					model:Destroy()
				end
			end
		end)
		t.it("puts the light of the mutation at the cell; no light on touch, no particles under ReducedMotion", function()
			local function effects(options, mutation)
				local model = visuals(options).module.build("inferno", mutation, 0)
				local cell, found = model.PrimaryPart:FindFirstChild("Cell"), {}
				for _, d in cell:GetChildren() do
					found[d.ClassName] = d.Enabled
				end
				local emitter = cell:FindFirstChildOfClass("ParticleEmitter")
				return found, emitter and emitter.Rate
			end
			t.expect((effects({}, "normal"))).toEqual({})
			for _, mutation in { "shiny", "charged", "celestial", "corrupted" } do
				local found, rate = effects({}, mutation)
				t.expect(found.ParticleEmitter).toBe(true)
				t.expect(found.PointLight).toBe(if mutation == "celestial" then nil else true)
				t.expect(rate <= 14).toBe(true)
				local thin, less = effects({ touch = true }, mutation)
				t.expect(thin.PointLight).toBeNil()
				t.expect(less).toBeCloseTo(rate / 2, 1e-6)
				t.expect(effects({ quality = 2 }, mutation).PointLight).toBeNil()
				t.expect(effects({ still = true }, mutation).ParticleEmitter).toBe(false)
			end
		end)
		t.it("stops the particles when ReducedMotion is switched on later", function()
			local s = visuals()
			local emitter = s.module.build("inferno", "shiny", 0).PrimaryPart:FindFirstChild("Cell"):FindFirstChildOfClass("ParticleEmitter")
			s.gui.ReducedMotionEnabled = true
			s.motionChanged()
			t.expect(emitter.Enabled).toBe(false)
			s.gui.ReducedMotionEnabled = false
			s.motionChanged()
			t.expect(emitter.Enabled).toBe(true)
		end)
		t.it("grows with the rarity of the wing, around the hand", function()
			local s = visuals()
			local rifle = GunModels.rifle.points.Muzzle
			for wingType, size in { ember = 0.92, inferno = 1, magma = 1.06, nebula = 1.06 } do
				local model = s.module.build(wingType, "normal", 0)
				local at = model.PrimaryPart:FindFirstChild("Muzzle").Position
				t.expect((at - V.new(table.unpack(rifle)) * size).Magnitude < 1e-4).toBe(true)
			end
			local lance = s.module.build("diamond", "normal", 0).PrimaryPart:FindFirstChild("Muzzle").Position
			t.expect(lance.Z).toBeCloseTo(GunModels.lance.points.Muzzle[3] * 1.12, 1e-4)
		end)
	end)

	t.describe("GunVisuals meshes", function()
		-- Blender numbers of the rifle's shrouds, which are different on the left and the right side
		local SHROUDS = {
			shroud_left = { centre = { 1.92, 0.17, 0.725 }, size = { 1.72, 0.09, 0.41 } },
			shroud_right = { centre = { 1.92, -0.17, 0.725 }, size = { 1.72, 0.09, 0.41 } },
		}
		t.it("puts every corner of a mesh where Blender has it, left and right not mistaken", function()
			for _, when in { "now", "later" } do
				local s = visuals({ meshes = when })
				local model = s.module.build("inferno", "normal", 0) -- rare: size 1
				s.world.advance(1)
				for name, blender in SHROUDS do
					local part = parts(model)["Piece_" .. name]
					t.expect(part.ClassName).toBe("MeshPart")
					t.expect(part.MeshId).toBe(Assets.guns.rifle[name])
					local cx, cy, cz = table.unpack(blender.centre)
					local place = placeOf(part)
					t.expect((place.Position - V.new(-cy, cz, -cx)).Magnitude < 1e-4).toBe(true)
					t.expect((place.LookVector - TURN.LookVector).Magnitude < 1e-4).toBe(true)
					t.expect((part.Size - V.new(blender.size[1], blender.size[3], blender.size[2])).Magnitude < 1e-4).toBe(true)
					for _, sx in { -0.5, 0.5 } do
						for _, sy in { -0.5, 0.5 } do
							for _, sz in { -0.5, 0.5 } do
								local x, y, z = sx * blender.size[1], sy * blender.size[2], sz * blender.size[3]
								-- a mesh's own axes: X = -x, Y = z, Z = y of Blender
								local corner = place * V.new(-x, z, y)
								t.expect((corner - V.new(-(cy + y), cz + z, -(cx + x))).Magnitude < 1e-4).toBe(true)
							end
						end
					end
				end
				t.expect(placeOf(parts(model).Piece_shroud_left).X < 0).toBe(true)
				t.expect(placeOf(parts(model).Piece_shroud_right).X > 0).toBe(true)
			end
		end)
		t.it("loads each mesh once, however many guns wait for it", function()
			local s = visuals({ meshes = "later" })
			local first, second, gone = s.module.build("inferno"), s.module.build("nebula"), s.module.build("ember")
			t.expect(parts(first).Piece_receiver.ClassName).toBe("Part") -- stands in
			gone:Destroy()
			s.world.advance(1)
			local third = s.module.build("magma")
			for _, model in { first, second, third } do
				for name, part in parts(model) do
					t.expect(part.ClassName).toBe(if name == "Grip" or name == "Hub" then "Part" else "MeshPart")
				end
				t.expect(count(model)).toBe(count(first))
			end
			t.expect(count(gone)).toBe(0)
			for _, times in s.asked do
				t.expect(times).toBe(1)
			end
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("looks the same whether the mesh was there, came later or came in flight", function()
			local wanted = state(visuals().module.build("mechanical", "shiny"))
			local s = visuals({ meshes = "later" })
			local model = s.module.build("mechanical", "shiny")
			s.module.form(model, feathers(12), 0.9)
			s.run(0.45)
			s.world.advance(1)
			s.run(2)
			t.expect(state(model)).toEqual(wanted)
		end)
		t.it("keeps a plain part of the same place and size while a mesh does not load, and tries again", function()
			local s = visuals({ meshes = "none" })
			local held = {}
			for i = 1, 6 do
				local model = s.module.build("inferno")
				held[i] = model
				for _, data in GunModels.rifle.pieces do
					local part = parts(model)["Piece_" .. data.name]
					t.expect(part.ClassName).toBe("Part")
					t.expect((part.Size - V.new(table.unpack(data.size))).Magnitude < 1e-4).toBe(true)
					t.expect((placeOf(part).Position - V.new(table.unpack(data.centre))).Magnitude < 1e-4).toBe(true)
				end
			end
			local function asked()
				local most = 0
				for _, times in s.asked do
					most = math.max(most, times)
				end
				return most
			end
			t.expect(asked()).toBe(1) -- not again before the pause is over
			s.world.advance(31)
			t.expect(asked()).toBe(2)
			t.expect(#s.world.warnings).toBe(#GunModels.rifle.pieces) -- one for each, once
			held[1]:Destroy()
			s.meshes = nil
			s.world.advance(30)
			for i = 2, 6 do
				t.expect(parts(held[i]).Piece_receiver.ClassName).toBe("MeshPart")
			end
			t.expect(count(held[1])).toBe(0)
			s.world.advance(100)
			t.expect(asked()).toBe(3)
		end)
		t.it("asks a few times more when nobody holds the gun, then only when somebody needs it again", function()
			local s = visuals({ meshes = "none" })
			s.module.build("inferno"):Destroy()
			s.world.advance(600)
			t.expect(s.asked[Assets.guns.rifle.receiver]).toBe(4)
			s.meshes = nil
			t.expect(parts(s.module.build("inferno")).Piece_receiver.ClassName).toBe("MeshPart")
		end)
		t.it("loads guns ahead: at once back, each mesh once, quiet when it fails", function()
			local s = visuals({ meshes = "later" })
			s.module.preload({ "rifle", "void_gun_of_a_later_version", "rifle", "launcher" })
			s.module.preload({ "rifle" })
			local early = s.module.build("inferno")
			t.expect(parts(early).Piece_receiver.ClassName).toBe("Part")
			s.world.advance(1)
			t.expect(parts(early).Piece_receiver.ClassName).toBe("MeshPart")
			for _, wingType in { "ember", "void" } do
				for name, part in parts(s.module.build(wingType)) do
					t.expect(part.ClassName).toBe(if name == "Grip" or name == "Hub" then "Part" else "MeshPart")
				end
			end
			s.module.preload({ "rifle", "launcher" })
			local n = 0
			for _, times in s.asked do
				n += 1
				t.expect(times).toBe(1)
			end
			t.expect(n).toBe(#GunModels.rifle.pieces + #GunModels.launcher.pieces)

			local bad = visuals({ meshes = "none" })
			bad.module.preload({ "lance" })
			t.expect(bad.world.warnings).toEqual({})
			bad.world.advance(31)
			bad.meshes = nil
			bad.world.advance(30) -- the next try
			t.expect(parts(bad.module.build("diamond")).Piece_Receiver.ClassName).toBe("MeshPart")
		end)
	end)

	t.describe("GunVisuals.onArrived", function()
		t.it("tells of a gun that was only copied for a picture and whose first load failed", function()
			local s, told = visuals({ meshes = "none" }), {}
			s.module.onArrived(function(gunId)
				table.insert(told, gunId)
			end)
			s.module.build("inferno"):Destroy()
			s.world.advance(1)
			s.meshes = nil
			s.world.advance(31)
			t.expect(told).toEqual({ "rifle" })
		end)
		t.it("tells once of each gun whose meshes are all there, not of one that lacks some", function()
			local s = visuals({ meshes = "later" })
			local told = {}
			s.module.onArrived(function(gunId)
				table.insert(told, gunId)
			end)
			s.module.build("inferno")
			s.module.build("inferno", "shiny")
			t.expect(told).toEqual({})
			s.world.advance(1)
			t.expect(told).toEqual({ "rifle" })
			s.module.build("inferno")
			s.world.advance(1)
			t.expect(told).toEqual({ "rifle" })

			local bad = visuals({ meshes = "none" })
			bad.module.onArrived(function(gunId)
				table.insert(told, gunId)
			end)
			bad.module.build("void")
			bad.world.advance(1)
			t.expect(#told).toBe(1)
			bad.meshes = nil
			bad.world.advance(31) -- the next try
			t.expect(told).toEqual({ "rifle", "launcher" })
		end)
	end)

	t.describe("GunVisuals.form and unform", function()
		t.it("ends as the gun that was built, for every gun, with one step that then stops", function()
			for gunId, wingType in WING do
				for _, sources in { feathers(10), {} } do
					local s = visuals()
					local model = s.module.build(wingType, "charged")
					s.hold(model)
					local wanted, before, done = state(model), count(model), 0
					s.module.form(model, sources, 0.9, function()
						done += 1
					end)
					for _, part in parts(model) do
						t.expect(part.Transparency).toBe(1) -- nothing shows before the feathers leave
					end
					s.run(0.85)
					t.expect(done).toBe(0)
					s.run(0.1)
					t.expect(`{gunId} {done}`).toBe(`{gunId} 1`)
					local made, seen, lights = s.splinters()
					t.expect({ made, seen, lights }).toEqual({ 15, 15, 1 }) -- flash and ring
					t.expect(count(model)).toBe(before)
					s.run(0.5)
					t.expect({ s.splinters() }).toEqual({ 15, 0, 0 })
					t.expect(state(model)).toEqual(wanted)
					t.expect(s.step).toBeNil()
					t.expect(done).toBe(1)
					t.expect(s.world.warnings).toEqual({})
				end
			end
		end)
		t.it("brings the pieces one after the other, glowing, from the feathers and a little too far", function()
			local s = visuals()
			local model = s.module.build("inferno")
			local at = CF.new(100, 20, -50) * CF.Angles(0, 1, 0)
			local sources = feathers(8)
			for i, cf in sources do
				sources[i] = at * cf
			end
			s.module.form(model, sources, 0.9)
			model.PrimaryPart.CFrame = at -- held only after the call
			local seen, started, beyond = {}, {}, 0
			local own = parts(model)
			s.run(0.89, function()
				local new = 0
				for name, part in own do
					if part.Transparency < 1 and string.find(name, "^Piece_") then
						local place = placeOf(part)
						if not seen[name] then
							seen[name] = true
							new += 1
							local nearest = math.huge
							for _, cf in sources do
								nearest = math.min(nearest, (cf.Position - place.Position).Magnitude)
							end
							t.expect(nearest < 1.5).toBe(true)
							t.expect(part.Material).toBe(Enum.Material.Neon)
						end
					end
				end
				if new > 0 then
					table.insert(started, new)
				end
				local muzzle = own.Piece_muzzle
				if seen.Piece_muzzle then
					beyond = math.max(beyond, (at:ToObjectSpace(placeOf(muzzle)).Position - V.new(0, 0.74, -3.07)).Magnitude)
				end
			end)
			t.expect(#started >= 20).toBe(true)
			t.expect(beyond > 1).toBe(true)
		end)
		t.it("goes back to the feathers and leaves no model", function()
			local s = visuals()
			local model = s.module.build("void", "shiny")
			local character = Client.instance("Model")
			model.Parent = character
			local done = 0
			s.module.unform(model, feathers(16), 0.7, function()
				t.expect(model.Parent).toBeNil()
				done += 1
			end)
			s.run(0.65)
			t.expect(done).toBe(0)
			t.expect(model.Parent).toBe(character)
			s.run(0.2)
			t.expect(done).toBe(1)
			t.expect(#character:GetChildren()).toBe(0)
			t.expect(s.step).toBeNil()
		end)
		t.it("takes feathers that are far away, after a teleport, for none", function()
			local s = visuals()
			local model = s.module.build("inferno")
			s.module.form(model, { CF.new(5000, 0, 0) }, 0.9)
			s.run(0.9, function()
				for _, part in parts(model) do
					t.expect(placeOf(part).Position.Magnitude < 10).toBe(true)
				end
			end)
		end)
		-- The hand hangs when the gun is given to it and rises by 90 degrees meanwhile, while the torso, and the wings
		-- on it, turn by 60; both go back at the end. The root part stands still.
		for _, back in { false, true } do
			t.it(if back then "goes back to the feathers although the hand sinks" else "comes from the feathers although the hand rises", function()
				local function furthest(turns, torsoName)
					local s = visuals()
					local model = s.module.build("inferno")
					local at = CF.new(80, 10, -30) * CF.Angles(0, 2, 0)
					local character, root = s.hold(model, at)
					local torso = root
					if torsoName then
						torso = Client.instance("Part", torsoName)
						torso.Parent = character
					end
					local grip = model.PrimaryPart
					local time = 0
					local function hand()
						local raised = math.clamp(time / 0.25, 0, 1)
						raised = if back then 1 - raised else raised
						local angle = if turns then math.rad(-90) * (1 - raised) else 0
						if turns and torsoName then
							torso.CFrame = at * CF.Angles(0, math.rad(-60) * raised, 0)
						else
							torso.CFrame = at
						end
						grip.CFrame = torso.CFrame * CF.new(1, 0.5, 0) * CF.Angles(angle, 0, 0) * CF.new(0, 0, -1)
					end
					hand()
					local onBody, sources = feathers(24), {}
					for i, cf in onBody do
						sources[i] = torso.CFrame * cf
					end
					local own, last, sum, n, most = parts(model), {}, 0, 0, 0
					local function measure(place)
						local nearest = math.huge
						for _, cf in onBody do -- where the feather is now
							nearest = math.min(nearest, ((torso.CFrame * cf).Position - place.Position).Magnitude)
						end
						sum += nearest
						n += 1
						most = math.max(most, nearest)
					end
					if back then
						s.module.unform(model, sources, 0.7)
					else
						s.module.form(model, sources, 0.9)
					end
					for _ = 1, 60 do
						time += FRAME
						hand()
						if s.step then
							s.step(FRAME)
						end
						for name, part in own do
							if string.find(name, "^Piece_") then
								local shows = part.Parent ~= nil and part.Transparency < 1
								if back and last[name] and not shows then
									measure(last[name])
								elseif not back and shows and not last[name] then
									measure(placeOf(part))
								end
								last[name] = if shows then placeOf(part) else if back then nil else last[name]
							end
						end
					end
					t.expect(n).toBe(24)
					return sum / n, most
				end
				local meanStill, mostStill = furthest(false, "UpperTorso")
				for _, name in { "UpperTorso", "Torso", false } do -- R15, R6, and neither there yet
					local mean, most = furthest(true, name)
					t.expect(mean < meanStill + 0.3 and most < mostStill + 0.6).toBe(true)
					t.expect(mean < 1.1).toBe(true) -- a piece is seen one frame after, or before, it is there
				end
			end)
		end
		t.it("lets half of the pieces fly on touch, without lights", function()
			local function flying(touch)
				local s = visuals({ touch = touch })
				local model = s.module.build("inferno")
				local glowed, n, lights = {}, 0, 0
				s.hold(model)
				s.module.form(model, feathers(8), 0.9)
				s.run(1, function()
					for name, part in parts(model) do
						if part.Material == Enum.Material.Neon and part.Transparency < 1 and string.find(name, "^Piece_") and not glowed[name] then
							glowed[name] = true
							n += 1
						end
					end
					for _, d in model:GetDescendants() do
						lights += if d.ClassName == "PointLight" then 1 else 0
					end
					lights += select(3, s.splinters())
				end)
				return n, lights
			end
			local n, lights = flying(false)
			t.expect(n).toBe(24)
			t.expect(lights > 0).toBe(true)
			n, lights = flying(true)
			t.expect(n <= 12 + 3).toBe(true) -- the glowing pieces of the gun itself also count
			t.expect(lights).toBe(0)
		end)
	end)

	t.describe("GunVisuals interrupted", function()
		t.it("goes from forming to unforming without a jump, and calls only the last done", function()
			for _, at in { 0, 0.1, 0.3, 0.5, 0.7, 0.88 } do
				for _, away in { feathers(9), {} } do
					local s = visuals()
					local model = s.module.build("mechanical", "charged")
					local calls = {}
					s.module.form(model, away, 0.9, function()
						table.insert(calls, "form")
					end)
					s.run(at)
					local before = {}
					for name, part in parts(model) do
						before[name] = if part.Transparency < 1 then placeOf(part).Position else nil
					end
					s.module.unform(model, away, 0.7, function()
						table.insert(calls, "unform")
					end)
					s.run(FRAME)
					local now = parts(model)
					for name, position in before do
						t.expect((placeOf(now[name]).Position - position).Magnitude < 0.6).toBe(true)
					end
					for name, part in now do
						if part.Transparency < 1 and string.find(name, "^Piece_") then
							t.expect(before[name] ~= nil).toBe(true) -- none appears that had not come
						end
					end
					s.run(1)
					t.expect(calls).toEqual({ "unform" })
					t.expect(count(model)).toBe(0)
					t.expect(s.step).toBeNil()
				end
			end
		end)
		t.it("can form again out of an unform", function()
			local s = visuals()
			local model = s.module.build("mechanical", "charged")
			local wanted, parent = state(model), Client.instance("Model")
			model.Parent = parent
			s.module.unform(model, feathers(9), 0.7, function()
				error("interrupted")
			end)
			s.run(0.4)
			s.module.form(model, feathers(9), 0.9)
			s.run(2)
			t.expect(state(model)).toEqual(wanted)
			t.expect(model.Parent).toBe(parent)
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("stops for good when the gun is destroyed", function()
			for _, at in { 0, 0.4, 1 } do -- waiting, flying, in the flash
				local s = visuals()
				local model, called = s.module.build("inferno", "shiny"), false
				s.module.form(model, feathers(9), 0.9, function()
					called = true
				end)
				s.run(at)
				model:Destroy()
				local was = called
				s.run(0.5)
				t.expect(called).toBe(was)
				t.expect(s.step).toBeNil()
				t.expect(count(model)).toBe(0)
				s.module.form(model, nil, 0.9)
				s.module.unform(model, nil, 0.7)
				s.module.recoil(model, 1)
				t.expect(s.step).toBeNil()
				t.expect(s.world.warnings).toEqual({})
			end
		end)
		t.it("goes on when a done makes a mistake", function()
			local s = visuals()
			local one, two = s.module.build("inferno"), s.module.build("void")
			s.module.form(one, nil, 0.5, function()
				error("mistake")
			end)
			s.module.form(two, nil, 0.6)
			s.run(1.5)
			t.expect(s.step).toBeNil()
			t.expect(#s.world.warnings).toBe(1)
		end)
	end)

	t.describe("GunVisuals flashes", function()
		t.it("never use more than 60 parts, whoever forms, and the own gun always has all of its own", function()
			for _, own in { false, true } do
				local s = visuals()
				local models = {}
				for round = 1, 3 do
					for i = 1, 12 do
						local model = s.module.build("inferno")
						local character = s.hold(model)
						s.module.form(model, feathers(6), 0.9)
						models[i] = model
						if own and i == 12 then -- the last one, when the others have taken theirs
							s.players.LocalPlayer.Character = character
						end
					end
					local most, lights = 0, 0
					s.run(0.92)
					s.run(0.4, function()
						local made, seen, lit = s.splinters()
						t.expect(made <= 60).toBe(true)
						most, lights = math.max(most, seen), math.max(lights, lit)
					end)
					t.expect(most > 45 and most <= 60).toBe(true)
					t.expect(select(2, s.splinters())).toBe(0)
					for _, model in models do
						model:Destroy()
					end
					t.expect(round > 0 and s.step).toBeNil()
				end
			end
		end)
		t.it("gives the own gun its ring when the others were first", function()
			local s = visuals()
			for _ = 1, 12 do
				local model = s.module.build("inferno")
				s.hold(model)
				s.module.form(model, feathers(6), 0.9)
			end
			s.run(0.95)
			local mine = s.module.build("nebula")
			local character = s.hold(mine, CF.new(500, 0, 0))
			mine.PrimaryPart.CFrame = CF.new(500, 0, 0)
			s.players.LocalPlayer.Character = character
			s.module.unform(mine, nil, 0.7)
			s.module.unform(mine, { CF.new(502, 0, 0) }, 0.7) -- interrupts: no flash
			mine:Destroy()
			mine = s.module.build("nebula")
			mine.Parent, mine.PrimaryPart.CFrame = character, CF.new(500, 0, 0)
			s.module.unform(mine, { CF.new(502, 0, 0) }, 0.7)
			s.run(2 * FRAME)
			local near = 0
			for _, part in s.space:FindFirstChild("GunBursts"):GetChildren() do
				near += if part.Transparency < 1 and part.CFrame.X > 400 then 1 else 0
			end
			t.expect(near).toBe(15)
			t.expect((s.splinters())).toBe(60)
		end)
		t.it("goes out with its gun, and is none for a gun nobody holds", function()
			local s = visuals()
			local model = s.module.build("inferno")
			s.hold(model)
			s.module.form(model, feathers(6), 0.9)
			s.run(1)
			t.expect(select(2, s.splinters())).toBe(15)
			for _, part in s.space:FindFirstChild("GunBursts"):GetChildren() do
				t.expect(part.Anchored and not (part.CanCollide or part.CanQuery or part.CanTouch)).toBe(true)
			end
			model:Destroy()
			t.expect({ s.splinters() }).toEqual({ 15, 0, 0 })
			local preview = s.module.build("inferno")
			s.module.form(preview, nil, 0.9)
			s.run(1)
			t.expect({ s.splinters() }).toEqual({ 15, 0, 0 })
		end)
	end)

	t.describe("GunVisuals.change", function()
		t.it("takes the old gun apart and closes the new one, once around the barrel", function()
			local s = visuals()
			local old, new = s.module.build("inferno"), s.module.build("diamond", "shiny")
			local wanted, done = state(new), 0
			local whole = placeOf(parts(old).Piece_rail)
			s.module.change(old, new, 0.45, function()
				done += 1
			end)
			local turnedOld, turnedNew, both = 1, 0, false
			local oldPart, newPart = parts(old).Piece_rail, parts(new).Piece_Stock
			s.run(0.42, function()
				if count(old) > 0 then
					turnedOld = whole.UpVector:Dot(placeOf(oldPart).UpVector)
				end
				local oldShows, newShows = count(old) > 0 and oldPart.Transparency < 1, newPart.Transparency < 1
				both = both or (oldShows and newShows)
				if newShows and turnedNew == 0 then
					turnedNew = placeOf(newPart).UpVector.Y
				end
			end)
			t.expect(both).toBe(false)
			t.expect(turnedOld < -0.7).toBe(true) -- half a turn is done
			t.expect(turnedNew < -0.7).toBe(true) -- half a turn is left
			t.expect(count(old)).toBe(0)
			t.expect(done).toBe(0)
			s.run(0.5)
			t.expect(done).toBe(1)
			t.expect(state(new)).toEqual(wanted)
			t.expect(s.step).toBeNil()
		end)
		t.it("may be changed again or end in the middle", function()
			for _, at in { 0, 0.1, 0.2, 0.3, 0.44 } do
				local s = visuals()
				local a, b, c = s.module.build("inferno"), s.module.build("void"), s.module.build("fire")
				local calls = {}
				s.module.change(a, b, 0.45, function()
					table.insert(calls, "b")
				end)
				s.run(at)
				s.module.change(b, c, 0.45, function()
					table.insert(calls, "c")
				end)
				s.run(0.1)
				s.module.unform(c, feathers(4), 0.7, function()
					table.insert(calls, "end")
				end)
				s.run(1.5)
				t.expect(calls).toEqual({ "end" })
				t.expect(count(a) + count(b) + count(c)).toBe(0)
				t.expect(s.step).toBeNil()
				t.expect(s.world.warnings).toEqual({})
			end
		end)
	end)

	t.describe("GunVisuals under ReducedMotion", function()
		t.it("fades in 0.2 seconds, nothing moves, flashes or kicks", function()
			local s = visuals({ still = true })
			local model = s.module.build("mechanical", "normal")
			local wanted, before, done = state(model), count(model), 0
			local places = {}
			for name, part in parts(model) do
				places[name] = placeOf(part)
			end
			local function still()
				t.expect(count(model)).toBe(before)
				for name, part in parts(model) do
					t.expect(placeOf(part)).toBe(places[name])
				end
			end
			s.module.form(model, feathers(9), 0.9, function()
				done += 1
			end)
			s.run(0.1, still)
			local half = parts(model).Piece_housing.Transparency
			t.expect(half > 0.3 and half < 0.7).toBe(true)
			s.run(0.12, still)
			t.expect(done).toBe(1)
			t.expect(state(model)).toEqual(wanted)
			s.module.recoil(model, 1)
			t.expect(s.step).toBeNil()
			s.module.unform(model, feathers(9), 0.7, function()
				done += 1
			end)
			s.run(0.1, still)
			s.run(0.12)
			t.expect(done).toBe(2)
			t.expect(count(model)).toBe(0)
		end)
		t.it("changes the gun in one fade", function()
			local s = visuals({ still = true })
			local old, new = s.module.build("inferno"), s.module.build("void")
			local wanted = state(new)
			s.module.change(old, new, 0.45)
			s.run(0.22)
			t.expect(count(old)).toBe(0)
			t.expect(state(new)).toEqual(wanted)
			t.expect(s.step).toBeNil()
		end)
	end)

	t.describe("GunVisuals.recoil", function()
		t.it("kicks the pieces back and up, never the grip, and comes to rest", function()
			local s = visuals()
			local model = s.module.build("inferno")
			local wanted, own = state(model), parts(model)
			local rest = placeOf(own.Piece_muzzle).Position
			for _ = 1, 20 do
				s.module.recoil(model, 1)
			end
			s.run(FRAME)
			local now = placeOf(own.Piece_muzzle).Position
			t.expect(now.Z - rest.Z > 0.1 and now.Z - rest.Z < 0.5).toBe(true)
			t.expect(now.Y > rest.Y).toBe(true)
			t.expect(placeOf(own.Grip)).toBe(CF.new())
			s.run(1)
			t.expect(state(model)).toEqual(wanted)
			t.expect(s.step).toBeNil()
		end)
		t.it("turns the barrels of the gatling around their own middle while it fires", function()
			local s = visuals()
			local model = s.module.build("mechanical")
			local own, turned = parts(model), 0
			local start, housing = placeOf(own.Piece_barrels), placeOf(own.Piece_housing)
			for _ = 1, 10 do
				s.module.recoil(model, 0.3)
				s.run(0.1)
				turned = math.max(turned, (placeOf(own.Piece_barrels).UpVector - start.UpVector).Magnitude)
			end
			t.expect(turned > 0.5).toBe(true)
			s.run(2)
			t.expect(s.step).toBeNil() -- run down
			t.expect((placeOf(own.Piece_barrels).Position - start.Position).Magnitude < 0.05).toBe(true)
			t.expect((placeOf(own.Piece_housing).Position - housing.Position).Magnitude < 1e-4).toBe(true)
			-- and a gun with turned barrels still folds and is gone
			s.module.unform(model, feathers(4), 0.7)
			s.run(1)
			t.expect(count(model)).toBe(0)
		end)
	end)
end

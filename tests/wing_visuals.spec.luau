-- What src/client/WingVisuals.luau really builds: a look for every wing, aura and trail, at the
-- cost of the others.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local TrailRules = require("../src/shared/TrailRules")
local WorldLight = require("../src/shared/WorldLight")
local Extent = require("./helpers/wing_extent")
local WingModels = require("../src/shared/WingModels")
local loadRig = require("./helpers/wing_rig")
local WINGS = require("./helpers/coming_wings").all
local COMING = require("./helpers/coming_wings").coming

local V = roblox.Vector3

local function visuals(options)
	options = options or {}
	local catalog = table.clone(Catalog)
	catalog.wings = WINGS
	local shared = { Catalog = catalog, TrailRules = TrailRules, WorldLight = WorldLight }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local s = { gui = { ReducedMotionEnabled = options.still == true }, steps = {}, heard = {}, characters = {} }
	local none = { Connect = function() end }
	function s.gui.GetPropertyChangedSignal()
		return { Connect = function(_, f)
			s.motionChanged = f
		end }
	end
	s.players = { PlayerAdded = none, PlayerRemoving = none, LocalPlayer = {}, GetPlayers = function()
		return {}
	end }
	local function watched(object, name)
		function object.GetPropertyChangedSignal(_, asked)
			assert(asked == name)
			return { Connect = function(_, f)
				object.changed = f
			end }
		end
		return object
	end
	s.input = watched({ TouchEnabled = options.touch == true }, "TouchEnabled")
	s.settings = watched({ SavedQualityLevel = { Value = 0 } }, "SavedQualityLevel")
	local looks = Client.load("src/client/WingLooks.luau", { services = {} })
	-- without meshes unless a test asks for them: every wing is then built from plain parts
	s.rig = loadRig({ looks = looks, meshes = options.meshes or "none", uploaded = options.uploaded })
	s.space = { CurrentCamera = { CFrame = roblox.CFrame.new(0, 5, 12) }, Raycast = function()
		return if s.floor == false then nil else {}
	end }
	s.module, s.world = Client.load("src/client/WingVisuals.luau", {
		globals = {
			RaycastParams = { new = function()
				return {}
			end },
			Instance = { new = function(class)
				local made = Client.instance(class)
				made.GetPropertyChangedSignal = function(_, name)
					return { Connect = function(_, f)
						s.heard[made] = { name = name, call = f }
						return { Disconnect = function()
							s.heard[made] = nil
						end }
					end }
				end
				return made
			end },
			UserSettings = function()
				return { GameSettings = s.settings }
			end,
			task = {
				spawn = function(f, ...)
					f(...)
				end,
				defer = function(f, ...)
					f(...)
				end,
				delay = function(_, f)
					s.later = f
				end,
			},
		},
		workspace = s.space,
		siblings = { WingLooks = looks, WingMotion = s.rig.motion, WingRig = s.rig.module, WingAuras = s.rig.auras, FlightController = { isFlying = function()
			return s.flying == true
		end } },
		services = {
			GuiService = s.gui,
			Players = s.players,
			ReplicatedStorage = { WaitForChild = function()
				return shared
			end },
			RunService = { RenderStepped = { Connect = function(_, f)
				table.insert(s.steps, f)
			end }, PreSimulation = { Connect = function(_, f)
				table.insert(s.steps, function(dt)
					-- the Animator of a character has just cleared the bones of everything inside it
					for _, character in s.characters do
						for _, d in character:GetDescendants() do
							if d.ClassName == "Bone" then
								d.Transform = roblox.CFrame.new()
							end
						end
					end
					f(dt)
				end)
			end } },
			UserInputService = s.input,
		},
	})
	local build = s.module.build
	function s.module.build(...)
		local model = build(...)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = d.Transparency or 0 -- as a real part has it
			end
		end
		return model
	end
	s.module.start()
	function s.step(dt)
		for _, f in s.steps do
			f(dt)
		end
	end
	-- a character whose torso flies at `speed`
	function s.flyer()
		local character = Client.instance("Model")
		local torso = Client.instance("Part", "UpperTorso")
		torso.Size, torso.CFrame, torso.Position = V.new(2, 2, 1), roblox.CFrame.new(), V.zero
		torso.AssemblyLinearVelocity = V.zero
		torso.Parent = character
		table.insert(s.characters, character)
		return character, torso
	end
	function s.fly(torso, speed, seconds)
		torso.AssemblyLinearVelocity = V.new(speed, 0, 0)
		for _ = 1, math.floor(seconds * 60) do
			torso.Position += V.new(speed / 60, 0, 0)
			s.step(1 / 60)
		end
	end
	-- a player's character, which WingVisuals follows by its attributes
	function s.follow(attributes)
		local character, torso = s.flyer()
		character.Parent = Client.instance("Model", "World")
		local heard = {}
		character.GetAttribute = function(_, name)
			return attributes[name]
		end
		character.GetAttributeChangedSignal = function(_, name)
			return { Connect = function(_, f)
				heard[name] = f
			end }
		end
		character.ChildAdded = none
		s.players.GetPlayers = function()
			return { {
				Character = character, CharacterAdded = none, CharacterRemoving = none,
				GetPropertyChangedSignal = function()
					return none
				end,
			} }
		end
		s.steps = {}
		s.module.start()
		return character, torso, function(name, value)
			attributes[name] = value
			heard[name]()
		end
	end
	return s
end

local function count(model, class)
	local n, rate = 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA(class) then
			n += 1
			rate += d.Rate or 0
		end
	end
	return n, rate
end

local function visibleCount(model)
	local n = 0
	for _, d in model:GetDescendants() do
		n += if d:IsA("BasePart") and (d.Transparency or 0) < 1 then 1 else 0
	end
	return n
end

return function(t)
	t.describe("WingVisuals looks", function()
		local s = visuals()
		t.it("gives the Pathfinder Wings a look of their own at the price of the others", function()
			local parts, most = count(s.module.build("pathfinder", "normal", 0), "BasePart"), 0
			for id in WINGS do
				if id ~= "pathfinder" then
					most = math.max(most, (count(s.module.build(id, "normal", 0), "BasePart")))
				end
			end
	t.expect(parts > 1.5 * count(s.module.build("starter", "normal", 0), "BasePart")).toBe(true)
			t.expect(parts <= most).toBe(true)
			local _, rate = count(s.module.build("pathfinder", "normal", 0), "ParticleEmitter")
			t.expect(rate <= 40).toBe(true)
		end)
		t.it("builds every aura of the catalogue", function()
			for id in Catalog.auras do
				t.expect(count(s.module.buildAura(id), "ParticleEmitter")).toBe(2)
			end
			t.expect(#s.world.warnings).toBe(0)
		end)
		t.it("breaks the Whisper Aura's ring into thin shards that turn slowly", function()
			local model = s.module.buildAura("whisper_aura")
			local shards, covered = 0, 0
			for _, d in model:GetDescendants() do
				if d.ClassName == "WedgePart" then
					shards += 1
					covered += d.Size.Z
					t.expect(d.Size.X <= 0.2 and d.Size.Y <= 0.25).toBe(true)
				end
			end
			t.expect(shards >= 6 and shards <= 12).toBe(true)
			t.expect(covered < 0.75 * 2 * math.pi * 3).toBe(true) -- gaps stay between them
			local hub = model:FindFirstChild("RingHub"):FindFirstChildOfClass("Weld")
			local before = hub.C0
			s.step(1)
			local turned = before:ToObjectSpace(hub.C0).LookVector.Z
			t.expect(turned > -1 and turned < -0.8).toBe(true)
			s.gui.ReducedMotionEnabled = true
			local still = hub.C0
			s.step(1)
			t.expect(hub.C0 == still).toBe(true)
			s.gui.ReducedMotionEnabled = false
			model:Destroy()
			s.step(1)
		end)
		t.it("keeps the glowing lines of every wing and mutation in colour", function()
			for id in WINGS do
				for mutation in Catalog.mutations do
					local model = s.module.build(id, mutation, 3)
					for _, d in model:GetDescendants() do
						if d:IsA("BasePart") and d.Material == roblox.Enum.Material.Neon then
							local c = d.Color
							local high, low = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
							t.expect(high <= 0.87 and low <= 0.45 * high).toBe(true)
						elseif d.ClassName == "PointLight" then
							t.expect(d.Brightness <= WorldLight.MAX).toBe(true)
						end
					end
					model:Destroy()
				end
			end
		end)
		t.it("keeps body, arm and lines apart in every mutation", function()
			local function gap(a, b)
				return math.max(math.abs(a.R - b.R), math.abs(a.G - b.G), math.abs(a.B - b.B))
			end
			local function colors(id, mutation)
				local model = s.module.build(id, mutation, 0)
				local body = model:FindFirstChild("Feather1") or model:FindFirstChild("Plate1") or model:FindFirstChild("Ray1")
				return body.Color, model:FindFirstChild("RightArm").Color, model:FindFirstChild("RightSpine").Color
			end
			for id in WINGS do
				local body, arm, line = colors(id, "normal")
				for mutation in Catalog.mutations do
					local b, a, l = colors(id, mutation)
					-- Corrupted is nearly black everywhere
					local kept = if mutation == "corrupted" then 0.3 else 0.4
					if gap(b, a) < kept * gap(body, arm) or gap(b, l) < kept * gap(body, line) then
						error(`{id} {mutation}: body to arm {gap(body, arm)} -> {gap(b, a)}, to lines {gap(body, line)} -> {gap(b, l)}`)
					end
				end
			end
		end)
		-- Charged and Celestial are told by their light, streaks and splinters: neither gives the feathers a
		-- colour of its own, Charged only dims bright ones. So those two and normal are not compared.
		t.it("gives Shiny and Corrupted feathers a colour of their own on every wing", function()
			local CLEAR = 28 -- of 255, straight through the colour space
			local PLAIN = { normal = true, charged = true, celestial = true }
			local CLOSE = { -- what cannot reach it
				["pathfinder charged shiny"] = true, ["seraph charged shiny"] = true, -- white has no hue to turn
			}
			for _, wing in { "void", "galaxy" } do -- nearly black already
				for plain in PLAIN do
					CLOSE[`{wing} {plain} corrupted`] = true
				end
			end
			for plain in PLAIN do -- a black sun; its rim tells them apart
				CLOSE[`eclipse {plain} shiny`], CLOSE[`eclipse {plain} corrupted`] = true, true
			end
			local wrong = {}
			for id in WINGS do
				local bodies = {}
				for mutation in Catalog.mutations do
					local model = s.module.build(id, mutation, 0)
					local c = (model:FindFirstChild("Feather1") or model:FindFirstChild("Plate1") or model:FindFirstChild("Ray1")).Color
					bodies[mutation] = V.new(c.R, c.G, c.B) * 255
				end
				for a, bodyA in bodies do
					for _, b in { "shiny", "corrupted" } do
						if a == b or (a == "corrupted" and b == "shiny") then
							continue
						end
						local pair, far = `{id} {a} {b}`, (bodyA - bodies[b]).Magnitude
						if (far < CLEAR) ~= (CLOSE[pair] == true) then
							table.insert(wrong, `{pair} {math.round(far)}`)
						end
					end
				end
			end
			t.expect(table.concat(wrong, ", ")).toBe("")
		end)
		t.it("stops the new sparkles under ReducedMotion, also when it is switched on later", function()
			local wing, aura = s.module.build("pathfinder", "normal", 0), s.module.buildAura("whisper_aura")
			local function running()
				local n = 0
				for _, model in { wing, aura } do
					for _, d in model:GetDescendants() do
						if d.ClassName == "ParticleEmitter" and d.Enabled then
							n += 1
						end
					end
				end
				return n
			end
			t.expect(running()).toBe(4)
			s.gui.ReducedMotionEnabled = true
			s.motionChanged()
			t.expect(running()).toBe(0)
			s.gui.ReducedMotionEnabled = false
			s.motionChanged()
			t.expect(running()).toBe(4)
		end)
	end)

	t.describe("WingVisuals on a character", function()
		-- wears everything; the parts it wears by name
		local function dress(s, character)
			s.module.attach(character, s.module.build("pathfinder", "normal", 0))
			s.module.attachAura(character, "whisper_aura")
			s.module.attachTrail(character, "stardust")
			return {
				Wings = character:FindFirstChild("Wings"),
				Aura = character:FindFirstChild("Aura"),
				FlightTrail = character:FindFirstChild("FlightTrail"),
			}
		end
		t.it("destroys what streamed out apart from the character, on the next one and on removal", function()
			local s = visuals()
			local character = s.flyer()
			local destroyed = 0
			local function streamOut(worn)
				for _, model in worn do
					model.Destroying:Connect(function()
						destroyed += 1
					end)
					model.Parent = nil
				end
			end
			for round = 1, 5 do
				streamOut(dress(s, character))
				t.expect(destroyed).toBe(3 * (round - 1))
			end
			s.module.detach(character)
			s.module.attachAura(character, nil)
			s.module.attachTrail(character, nil)
			t.expect(destroyed).toBe(15)
		end)
		t.it("wears thinner particles on touch, others' thinner still; a preview keeps them", function()
			local function rates(touch, own)
				local s = visuals({ touch = touch })
				local character = s.flyer()
				s.players.LocalPlayer.Character = if own then character else nil
				local worn = dress(s, character)
				local _, wings = count(worn.Wings, "ParticleEmitter")
				local _, aura = count(worn.Aura, "ParticleEmitter")
				local _, preview = count(s.module.build("pathfinder", "normal", 0), "ParticleEmitter")
				return wings, aura, preview
			end
			local wings, aura, preview = rates(false, false)
			t.expect({ rates(false, true) }).toEqual({ wings, aura, preview })
			for own, factor in { [true] = 0.6, [false] = 0.25 } do
				local w, a, p = rates(true, own)
				t.expect(w).toBeCloseTo(wings * factor, 1e-3)
				t.expect(a).toBeCloseTo(aura * factor, 1e-3)
				t.expect(p).toBe(preview)
			end
		end)
	end)

	t.describe("WingVisuals and the graphics level", function()
		t.it("follows it without rebuilding and without thinning twice", function()
			local s = visuals()
			local mine, other = s.flyer(), s.flyer()
			s.players.LocalPlayer.Character = mine
			local function wear(character)
				s.module.attach(character, s.module.build("pathfinder", "normal", 0))
				s.module.attachAura(character, "whisper_aura")
				s.module.attachTrail(character, "stardust")
			end
			wear(mine)
			wear(other)
			local function rate(character, name)
				local _, sum = count(character:FindFirstChild(name), "ParticleEmitter")
				return sum
			end
			local wings, aura = rate(mine, "Wings"), rate(mine, "Aura")
			local models = { mine:FindFirstChild("Wings"), other:FindFirstChild("Aura") }
			local function expectShares(own, others, sparks)
				for character, share in { [mine] = own, [other] = others } do
					t.expect(rate(character, "Wings")).toBeCloseTo(wings * share, 1e-3)
					t.expect(rate(character, "Aura")).toBeCloseTo(aura * share, 1e-3)
					t.expect(rate(character, "FlightTrail")).toBe(sparks)
				end
			end
			local full, light = TrailRules.amount(false, 0).sparks, TrailRules.amount(false, 1).sparks
			expectShares(1, 1, full)
			for _, level in { 3, 2, 1 } do
				s.settings.SavedQualityLevel = { Value = level }
				s.settings.changed()
				expectShares(0.6, 0.25, light)
			end
			s.settings.SavedQualityLevel = { Value = 8 }
			s.settings.changed()
			expectShares(1, 1, full)
			s.input.TouchEnabled = true
			s.input.changed()
			expectShares(0.6, 0.25, light)
			t.expect(mine:FindFirstChild("Wings")).toBe(models[1])
			t.expect(other:FindFirstChild("Aura")).toBe(models[2])
			-- what was put on while thin gets its full rate back too
			wear(other)
			s.input.TouchEnabled = false
			s.input.changed()
			expectShares(1, 1, full)
			t.expect(#s.world.warnings).toBe(0)
		end)
	end)

	t.describe("WingVisuals ribbons in flight", function()
		local function ribbonsOf(character)
			local root, out = character:FindFirstChild("FlightTrail"):FindFirstChild("TrailRoot"), {}
			for _, d in root:GetChildren() do
				if d.ClassName == "Trail" then
					table.insert(out, d)
				end
			end
			return out, root
		end
		-- where the ribbons start
		local function starts(character)
			local ribbons, root = ribbonsOf(character)
			local out = {}
			for i, d in ribbons do
				out[i] = root.CFrame * ((d.Attachment0.Position + d.Attachment1.Position) / 2)
			end
			return out
		end
		local function tipsOf(wings)
			local out = {}
			for _, d in wings:GetDescendants() do
				if d.Name == "WingTip" then
					table.insert(out, d)
				end
			end
			return out
		end
		local function put(s, character, id)
			local wings = s.module.build(id, "normal", 0)
			s.module.attach(character, wings)
			return wings, tipsOf(wings)
		end
		t.it("finds the wings that are put on after the trail, and new ones in flight", function()
			local s = visuals()
			local character, torso = s.flyer()
			s.module.attachTrail(character, "stardust")
			local last = starts(character)
			for _, id in { "starter", "pathfinder", "mechanical" } do
				local _, tips = put(s, character, id)
				s.fly(torso, 90, 1)
				local now = starts(character)
				for i = 1, 2 do
					t.expect((now[i] - tips[i].Parent.CFrame * tips[i].Position).Magnitude < 1).toBe(true)
					t.expect((now[i] - last[i]).Magnitude > 1).toBe(true)
				end
				last = now
			end
		end)
		t.it("follows 8 % of the wing beat", function()
			local s = visuals()
			local character, torso = s.flyer()
			local _, tips = put(s, character, "pathfinder")
			s.module.attachTrail(character, "stardust")
			s.fly(torso, 90, 1)
			local before = starts(character)
			local feather = tips[1].Parent
			feather.CFrame = roblox.CFrame.new(0, 5, 0) * feather.CFrame
			s.step(1 / 60)
			local now = starts(character)
			t.expect((now[1] - before[1] - V.new(0, 0.4, 0)).Magnitude < 1e-3).toBe(true)
			t.expect((now[2] - before[2]).Magnitude < 1e-3).toBe(true)
		end)
		t.it("get their length from the graphics level at once", function()
			local s = visuals()
			local character = s.flyer()
			s.module.attachTrail(character, "stardust")
			for _, level in { 1, 8, 2 } do
				s.settings.SavedQualityLevel = { Value = level }
				s.settings.changed()
				local amount, ribbons = TrailRules.amount(false, level), ribbonsOf(character)
				t.expect(#ribbons).toBe(2)
				for _, ribbon in ribbons do
					t.expect(ribbon.Lifetime).toBe(amount.lifetime)
					t.expect(ribbon.MinLength).toBe(amount.minLength)
				end
			end
		end)
	end)

	t.describe("WingVisuals.fold", function()
		local FRAME = 1 / 60
		local function run(s, seconds)
			for _ = 1, math.round(seconds / FRAME) do
				s.step(FRAME)
			end
		end
		local function dressed(s, id, mutation)
			local character = s.flyer()
			character.Parent = Client.instance("Model", "World")
			local wings = s.module.build(id or "pathfinder", mutation or "charged", 0)
			s.module.attach(character, wings)
			return character, wings
		end
		-- what one sees of a model
		local function look(model)
			local out = {}
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(out, d.Transparency)
				elseif d.ClassName == "ParticleEmitter" or d.ClassName == "PointLight" or d.ClassName == "Trail" then
					table.insert(out, d.Enabled ~= false)
				end
			end
			return out
		end
		local function visibleParts(model)
			local n = 0
			for _, d in model:GetDescendants() do
				n += if d:IsA("BasePart") and d.Transparency < 1 then 1 else 0
			end
			return n
		end

		t.it("sends the feathers off one after the other, then the wings are out of the world", function()
			for _, id in { "pathfinder", "mechanical", "inferno", "void", "phoenix" } do
				local s = visuals()
				local character, wings = dressed(s, id)
				local places = s.module.fold(character, true, 0.9)
				t.expect(#places >= 10 and #places % 2 == 0).toBe(true)
				for i, place in places do -- right and left in turn, behind the body when they start
					t.expect((place.Position.X > 0) == (i % 2 == 1)).toBe(true)
				end
				local steps, last = 0, visibleParts(wings)
				for _ = 1, 53 do
					s.step(FRAME)
					local now = visibleParts(wings)
					t.expect(now <= last).toBe(true)
					steps += if now < last then 1 else 0
					last = now
				end
				t.expect(steps >= #places / 2).toBe(true)
				t.expect(wings.Parent).toBe(character)
				run(s, 0.1)
				t.expect(wings.Parent).toBeNil()
				t.expect(#character:GetChildren()).toBe(1) -- the torso
			end
		end)
		t.it("names the places where the feathers then really leave", function()
			local s = visuals()
			local character, wings = dressed(s, "inferno", "normal")
			local torso = character:FindFirstChild("UpperTorso")
			torso.CFrame = roblox.CFrame.new(50, 10, 5) * roblox.CFrame.Angles(0, 2, 0)
			local places = s.module.fold(character, true, 0.9)
			local function placeOf(part)
				if part == torso then
					return torso.CFrame
				end
				for _, name in { "WingMount", "RightHinge", "LeftHinge", "Weld" } do
					local w = part:FindFirstChild(name)
					if w then
						return placeOf(w.Part0) * w.C0
					end
				end
				error("not welded: " .. part.Name)
			end
			local feathers = {}
			for _, d in wings:GetDescendants() do
				if string.find(d.Name, "^Feather") then
					table.insert(feathers, d)
				end
			end
			local seen = 0
			for _ = 1, 40 do
				local before = {}
				for _, d in feathers do
					before[d] = d.Transparency ~= 1
				end
				s.step(FRAME)
				for _, d in feathers do
					if before[d] and d.Transparency == 1 then
						seen += 1
						local nearest = math.huge
						for _, place in places do
							nearest = math.min(nearest, (place.Position - placeOf(d).Position).Magnitude)
						end
						t.expect(nearest < 1.5).toBe(true) -- the beat of the wings is not foreseen
					end
				end
			end
			t.expect(seen).toBe(#places)
		end)
		t.it("brings everything back as it was, also from the middle", function()
			for _, at in { 0.02, 0.4, 0.85, 1.5 } do
				local s = visuals()
				local character, wings = dressed(s, "crystal_wings", "shiny")
				local before = look(wings)
				s.module.fold(character, true, 0.9)
				run(s, at)
				t.expect(#s.module.fold(character, false, 0.7) > 0).toBe(true)
				run(s, 0.8)
				t.expect(wings.Parent).toBe(character)
				t.expect(look(wings)).toEqual(before)
				-- and spread again: the hinges only beat
				local hinge = wings:FindFirstChild("RightAnchor"):FindFirstChild("RightHinge")
				t.expect(math.abs(hinge.C0.LookVector.X) < 1e-4).toBe(true)
			end
		end)
		t.it("hides wings that are rebuilt or put on while they are folded, or while they fold", function()
			for _, at in { 0.4, 2 } do
				local s = visuals()
				local character = dressed(s, "crystal_wings")
				s.module.fold(character, true, 0.9)
				run(s, at)
				local other = s.module.build("phoenix", "shiny", 1)
				local before = look(other)
				s.module.attach(character, other)
				t.expect(other.Parent).toBe(if at > 1 then nil else character)
				run(s, 1)
				t.expect(other.Parent).toBeNil()
				s.module.fold(character, false, 0.7)
				run(s, 0.8)
				t.expect(other.Parent).toBe(character)
				t.expect(look(other)).toEqual(before)
				t.expect(#character:GetChildren()).toBe(2)
			end
		end)
		t.it("keeps wings hidden that come before they are there, and is quiet without any", function()
			local s = visuals()
			local character = s.flyer()
			character.Parent = Client.instance("Model")
			t.expect(s.module.fold(character, false, 0.7)).toEqual({})
			t.expect(s.module.fold(character, true, 0.9)).toEqual({})
			run(s, 1)
			local wings = s.module.build("inferno", "normal", 0)
			s.module.attach(character, wings)
			t.expect(wings.Parent).toBeNil()
			s.module.detach(character)
			s.module.fold(character, false, 0.7)
			run(s, 1)
		end)
		t.it("takes the whole time for what is left when it is turned round, as the gun does", function()
			for _, at in { 0.3, 0.6 } do
				local s = visuals()
				local character, wings = dressed(s, "inferno", "normal")
				local before = look(wings)
				s.module.fold(character, true, 0.9)
				run(s, at)
				s.module.fold(character, false, 0.7)
				run(s, 0.6)
				t.expect(visibleParts(wings) > 0).toBe(true)
				local half = wings:FindFirstChild("RightAnchor"):FindFirstChild("RightHinge").C0.LookVector.X
				t.expect(math.abs(half) > 1e-3).toBe(true) -- still on its way
				run(s, 0.12)
				t.expect(look(wings)).toEqual(before)
				s.module.fold(character, false, 0.7)
				s.module.fold(character, true, 0.9)
				run(s, at)
				s.module.fold(character, false, 0.7)
				run(s, 0.2)
				s.module.fold(character, true, 0.9)
				run(s, 0.8)
				t.expect(wings.Parent).toBe(character)
				run(s, 0.12)
				t.expect(wings.Parent).toBeNil()
			end
		end)
		t.it("builds the wings again when the torso streams out in a fight", function()
			for _, late in { true, false } do -- put on in the fight, or folded when it began
				local s = visuals()
				local attributes = { WingType = "inferno", Fighting = if late then "crystal" else nil }
				local character, _, set = s.follow(attributes)
				if not late then
					set("Fighting", "crystal")
					s.module.fold(character, true, 0.9)
					run(s, 1)
				end
				t.expect(character:FindFirstChild("Wings")).toBeNil()
				local mount, heard = next(s.heard)
				t.expect(mount.Name).toBe("WingMount")
				t.expect(heard.name).toBe("Part0")
				mount.Part0 = nil
				heard.call()
				local new = next(s.heard)
				t.expect(new ~= mount and new.Part0 ~= nil and next(s.heard, new) == nil).toBe(true)
				t.expect(character:FindFirstChild("Wings")).toBeNil() -- hidden as before
				set("Fighting", nil)
				s.module.fold(character, false, 0.7)
				run(s, 0.8)
				t.expect(character:FindFirstChild("Wings").PrimaryPart:FindFirstChild("WingMount")).toBe(new)
			end
		end)
		t.it("only fades, in 0.2 seconds, under ReducedMotion", function()
			local s = visuals({ still = true })
			local character, wings = dressed(s, "inferno", "normal")
			local before = look(wings)
			s.module.fold(character, true, 0.9)
			run(s, 0.1)
			local feather = wings:FindFirstChild("Feather1")
			t.expect(feather.Transparency > 0.3 and feather.Transparency < 0.7).toBe(true)
			t.expect(math.abs(wings:FindFirstChild("RightAnchor"):FindFirstChild("RightHinge").C0.LookVector.X) < 1e-4).toBe(true)
			run(s, 0.12)
			t.expect(wings.Parent).toBeNil()
			s.module.fold(character, false, 0.7)
			run(s, 0.22)
			t.expect(look(wings)).toEqual(before)
		end)
		t.it("follows the graphics level and ReducedMotion meanwhile", function()
			local s = visuals()
			local character, wings = dressed(s, "pathfinder", "normal")
			local _, full = count(wings, "ParticleEmitter")
			s.module.fold(character, true, 0.9)
			run(s, 0.4)
			s.gui.ReducedMotionEnabled = false
			s.motionChanged() -- must not switch the sparkles of folding wings on
			for _, d in wings:GetDescendants() do
				t.expect(d.ClassName == "ParticleEmitter" and d.Enabled).toBe(false)
			end
			s.input.TouchEnabled = true
			s.input.changed()
			run(s, 1)
			s.gui.ReducedMotionEnabled = true
			s.motionChanged()
			s.module.fold(character, false, 0.7)
			run(s, 0.8)
			local _, thin = count(wings, "ParticleEmitter")
			t.expect(thin).toBeCloseTo(full * 0.25, 1e-3)
			for _, d in wings:GetDescendants() do
				t.expect(d.ClassName == "ParticleEmitter" and d.Enabled).toBe(false) -- calm ones stay off
			end
		end)
		t.it("gives the trail no ribbon from wings that are out of the world", function()
			local s = visuals()
			local character, wings = dressed(s)
			local torso = character:FindFirstChild("UpperTorso")
			s.module.attachTrail(character, "stardust")
			s.module.fold(character, true, 0)
			s.fly(torso, 90, 1)
			local ribbon = character:FindFirstChild("FlightTrail"):FindFirstChild("TrailRoot"):FindFirstChildOfClass("Trail")
			t.expect(wings.Parent).toBeNil()
			t.expect(ribbon.Attachment0.Position.Magnitude < 2).toBe(true)
		end)
		t.it("hides the wings of somebody met in a fight, and shows them when nobody else does", function()
			local s = visuals()
			local character, _, set = s.follow({ WingType = "inferno", Fighting = "crystal" })
			t.expect(character:FindFirstChild("Wings")).toBeNil()
			set("WingType", "void") -- rebuilt in the fight
			t.expect(character:FindFirstChild("Wings")).toBeNil()
			set("Fighting", nil)
			t.expect(character:FindFirstChild("Wings")).toBeNil() -- left to the gun first
			s.later()
			run(s, 0.8)
			t.expect(character:FindFirstChild("Wings").Parent).toBe(character)
			-- a new fight before the time is up keeps them hidden
			set("Fighting", "volcanic")
			s.module.fold(character, true, 0.9)
			run(s, 1)
			set("Fighting", nil)
			set("Fighting", "volcanic")
			s.later()
			run(s, 1)
			t.expect(character:FindFirstChild("Wings")).toBeNil()
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("forgets a character that is gone, and gives its wings back to it", function()
			local s = visuals()
			local character, wings = dressed(s)
			local before = look(wings)
			s.module.fold(character, true, 0.9)
			run(s, 0.5)
			local world = character.Parent
			character.Parent = nil
			run(s, 0.1)
			t.expect(wings.Parent).toBe(character)
			t.expect(look(wings)).toEqual(before)
			character.Parent = world
			run(s, 1)
			t.expect(look(wings)).toEqual(before)
		end)
	end)

	t.describe("WingVisuals with wings that have bones", function()
		local FRAME = 1 / 60
		local function run(s, seconds)
			for _ = 1, math.round(seconds / FRAME) do
				s.step(FRAME)
			end
		end
		local function ready(options)
			options = options or {}
			options.meshes = options.meshes or "at once"
			local s = visuals(options)
			for _, id in options.ask or { "phoenix", "mechanical" } do
				s.rig.module.ask(id)
			end
			return s
		end
		local function meshes(model)
			return (count(model, "MeshPart"))
		end
		local function bone(model, name)
			for _, d in model:GetDescendants() do
				if d.ClassName == "Bone" and d.Name == name then
					return d
				end
			end
			return nil
		end
		local function apart(a, b)
			return (a.Position - b.Position).Magnitude + (a.LookVector - b.LookVector).Magnitude + (a.UpVector - b.UpVector).Magnitude
		end

		t.it("wears plain wings until the meshes are here, then the real ones", function()
			local s = visuals({ meshes = "later" })
			local character = s.follow({ WingType = "phoenix" })
			local plain = character:FindFirstChild("Wings")
			t.expect(meshes(plain)).toBe(0)
			t.expect(count(plain, "WedgePart") > 0).toBe(true)
			local told = {}
			s.module.onArrived(function(id)
				table.insert(told, id)
			end)
			s.rig.world.advance(1)
			local worn = character:FindFirstChild("Wings")
			t.expect(meshes(worn) > 0).toBe(true)
			t.expect(worn:FindFirstChild("RightArm")).toBeNil()
			t.expect(plain:FindFirstChild("RightArm")).toBeNil() -- destroyed
			t.expect(#character:GetChildren()).toBe(2) -- the torso and one pair
			t.expect(told[1]).toBe("phoenix")
		end)
		t.it("never leaves anybody without wings: a missing id, a mesh that fails, a rig that breaks", function()
			local s = ready({ ask = {} })
			local id = s.rig.Assets.wings.phoenix.body_R
			local all = s.rig.Assets.wings.phoenix
			s.rig.Assets.wings.phoenix = table.clone(all)
			s.rig.Assets.wings.phoenix.body_R = nil
			s.rig.module.ask("phoenix")
			local character = s.follow({ WingType = "phoenix" })
			t.expect(meshes(character:FindFirstChild("Wings"))).toBe(0)
			t.expect(visibleCount(character:FindFirstChild("Wings")) > 10).toBe(true)
			s.rig.Assets.wings.phoenix = all

			local one = visuals({ meshes = { [s.rig.Assets.wings.phoenix.body_L] = true } })
			local other = one.follow({ WingType = "phoenix" })
			one.rig.world.advance(2)
			t.expect(id ~= nil).toBe(true)
			t.expect(meshes(other:FindFirstChild("Wings"))).toBe(0)
			t.expect(visibleCount(other:FindFirstChild("Wings")) > 10).toBe(true)

			local broken = ready()
			broken.rig.module.still = function()
				error("broken")
			end
			local third = broken.follow({ WingType = "phoenix" })
			local wings = third:FindFirstChild("Wings")
			t.expect(meshes(wings)).toBe(0)
			t.expect(bone(wings, "arm1_R")).toBeNil()
			t.expect(visibleCount(wings) > 10).toBe(true)
			broken.step(FRAME)
			t.expect(#broken.world.warnings).toBe(1)
		end)
		t.it("shows the plain wings of the planets to come as long as they have no ids, and asks for nothing", function()
			for id in COMING do
				if Assets.wings[id] then
					continue -- uploaded by now
				end
				local s = ready({ ask = { id } })
				local character = s.follow({ WingType = id })
				run(s, 0.5)
				local wings = character:FindFirstChild("Wings")
				t.expect(meshes(wings)).toBe(0)
				t.expect(if visibleCount(wings) > 10 then "" else `{id} shows too little`).toBe("")
				t.expect(next(s.rig.asked)).toBeNil()
				t.expect(s.world.warnings).toEqual({})
			end
		end)
		t.it("wears, beats and folds the wings of the planets to come once they have ids", function()
			for id in COMING do
				local s = ready({ ask = { id }, uploaded = { id } })
				local character, torso = s.follow({ WingType = id, Mutation = "charged" })
				local wings = character:FindFirstChild("Wings")
				t.expect(if meshes(wings) > 0 then "" else `{id} shows no meshes`).toBe("")
				run(s, 1)
				s.floor = false
				torso.AssemblyLinearVelocity = V.new(60, 0, 0)
				run(s, 1)
				s.module.fold(character, true, 0.9)
				run(s, 1)
				t.expect(wings.Parent).toBeNil()
				s.module.fold(character, false, 0.7)
				run(s, 1)
				t.expect(wings.Parent).toBe(character)
				t.expect(s.world.warnings).toEqual({})
			end
		end)
		t.it("breathes on the ground, beats in flight, and moves only what is worn", function()
			local s = ready()
			local character, torso = s.follow({ WingType = "phoenix" })
			local wings = character:FindFirstChild("Wings")
			local shown = s.module.build("phoenix", "normal", 0)
			local arm, still = bone(wings, "arm1_R"), bone(shown, "arm1_R").Transform
			run(s, 2)
			local calm, before = 0, arm.Transform
			for _ = 1, 60 do
				s.step(FRAME)
				calm = math.max(calm, apart(arm.Transform, before))
			end
			t.expect(calm > 0.001).toBe(true)
			s.flying = true
			s.players.LocalPlayer.Character = character
			s.floor = false
			s.fly(torso, 60, 1)
			local beat = 0
			before = arm.Transform
			for _ = 1, 75 do
				s.step(FRAME)
				beat = math.max(beat, apart(arm.Transform, before))
			end
			t.expect(beat > 3 * calm).toBe(true)
			t.expect(apart(bone(shown, "arm1_R").Transform, still) < 1e-6).toBe(true)
		end)
		t.it("sees who else flies: in the air and not falling", function()
			for _, case in { { floor = false, rise = 0, open = true }, { floor = true, rise = 0, open = false } } do
				local s = ready()
				local character, torso = s.follow({ WingType = "phoenix" })
				s.floor = case.floor
				torso.AssemblyLinearVelocity = V.new(8, case.rise, 0)
				run(s, 2)
				local arm = bone(character:FindFirstChild("Wings"), "arm1_R")
				local before, most = arm.Transform, 0
				for _ = 1, 75 do
					s.step(FRAME)
					most = math.max(most, apart(arm.Transform, before))
				end
				t.expect((most > 0.4) == case.open).toBe(true)
			end
		end)
		t.it("folds for the gun, leaves the world, and comes back as it was", function()
			for _, id in { "phoenix", "mechanical" } do
				local s = ready()
				local character = s.follow({ WingType = id, Mutation = "charged" })
				local wings = character:FindFirstChild("Wings")
				run(s, 1)
				local before = {}
				for _, d in wings:GetDescendants() do
					if d.ClassName == "MeshPart" then
						before[d] = d.Transparency
					end
				end
				local places = s.module.fold(character, true, 0.9)
				t.expect(#places >= 10 and #places % 2 == 0).toBe(true)
				for i, place in places do
					t.expect((place.Position.X > 0) == (i % 2 == 1)).toBe(true)
				end
				run(s, 0.8)
				t.expect(wings.Parent).toBe(character)
				t.expect(wings:FindFirstChild("body_R").Transparency > 0.5).toBe(true)
				run(s, 0.2)
				t.expect(wings.Parent).toBeNil()
				s.module.fold(character, false, 0.7)
				run(s, 1)
				t.expect(wings.Parent).toBe(character)
				for d, value in before do
					t.expect(math.abs(d.Transparency - value) < 1e-6).toBe(true)
				end
				t.expect(s.world.warnings).toEqual({})
			end
		end)
		t.it("leaves no blade in the air when the wings come back far away or under ReducedMotion", function()
			for _, how in { "far", "calm", "calm before the fold" } do
				for seconds = 5, 7, 0.4 do -- blades of every age
					local s = ready()
					local character, torso = s.follow({ WingType = "phoenix" })
					local wings = character:FindFirstChild("Wings")
					run(s, seconds)
					local function left()
						local n = 0
						for _, d in wings:GetDescendants() do
							if d:IsA("BasePart") and (string.find(d.Name, "^Falling") or string.find(d.Name, "^Ground%d")) and d.Transparency < 1 then
								n += 1
							end
						end
						return n
					end
					t.expect(left() > 0).toBe(true)
					s.gui.ReducedMotionEnabled = how == "calm before the fold"
					s.module.fold(character, true, 0.9)
					run(s, 1.2)
					t.expect(wings.Parent).toBeNil()
					if how == "far" then
						torso.Position += V.new(400, 0, 0)
						torso.CFrame = roblox.CFrame.new(torso.Position)
					else
						s.gui.ReducedMotionEnabled = true
					end
					s.module.fold(character, false, 0.7)
					run(s, 1.5)
					t.expect(wings.Parent).toBe(character)
					t.expect(if left() == 0 then "" else `{how}, {seconds} s: {left()} parts stay`).toBe("")
				end
			end
		end)
		t.it("keeps still under ReducedMotion but for the breath, and draws no trail from it", function()
			local s = ready({ still = true })
			local character, torso = s.follow({ WingType = "phoenix" })
			s.floor = false
			s.fly(torso, 60, 2)
			local arm = bone(character:FindFirstChild("Wings"), "arm1_R")
			local before, most = arm.Transform, 0
			for _ = 1, 75 do
				s.step(FRAME)
				most = math.max(most, apart(arm.Transform, before))
			end
			t.expect(most < 0.2).toBe(true)
		end)
		t.it("moves the feathers of somebody far away, and of the others on touch, only now and then", function()
			for _, case in { { away = 10, touch = false, often = true }, { away = 300, touch = false, often = false }, { away = 10, touch = true, often = false } } do
				local s = ready({ touch = case.touch })
				local character, torso = s.follow({ WingType = "phoenix" })
				torso.Position = V.new(0, 0, -case.away)
				run(s, 1)
				local feather, changes = bone(character:FindFirstChild("Wings"), "f2_2_R"), 0
				local last = feather.Transform
				for _ = 1, 30 do
					s.step(FRAME)
					changes += if feather.Transform ~= last then 1 else 0
					last = feather.Transform
				end
				t.expect((changes > 10) == case.often).toBe(true)
			end
		end)
		-- how often the arm and a feather of somebody at `at` move in `frames` frames; the camera stands at z = 12 and looks at -Z
		local function moves(options, at, crowd, dt, frames)
			local s = ready(options)
			local character, torso = s.follow({ WingType = "phoenix" })
			for _ = 1, crowd or 0 do
				local other, body = s.flyer()
				other.Parent, other.GetAttribute, body.Position = character.Parent, character.GetAttribute, at
				s.module.attach(other, s.module.build("phoenix", "normal", 0))
			end
			torso.Position = at
			for _ = 1, 60 do
				s.step(dt)
			end
			local wings = character:FindFirstChild("Wings")
			local count = { arm = 0, feather = 0 }
			local watched = { arm = bone(wings, "arm1_R") or bone(wings, "a1_R"), feather = bone(wings, "f2_2_R") }
			local last = { arm = watched.arm.Transform, feather = watched.feather.Transform }
			for _ = 1, frames do
				s.step(dt)
				for name, one in watched do
					count[name] += if one.Transform ~= last[name] then 1 else 0
					last[name] = one.Transform
				end
			end
			return count
		end
		t.it("moves the others by how large they are on the screen, and by the clock, not by the frames", function()
			for _, case in {
				{ name = "close", at = V.new(0, 5, -20), arm = 60, feather = 60 },
				{ name = "close in a crowd", at = V.new(0, 5, -20), crowd = 6, arm = 30, feather = 30 },
				{ name = "close behind the camera", at = V.new(0, 5, 45), arm = 60, feather = 60 },
				{ name = "near with few others", at = V.new(0, 5, -55), crowd = 3, arm = 60, feather = 60 },
				{ name = "near in a crowd", at = V.new(0, 5, -55), crowd = 6, arm = 15, feather = 7.5 },
				{ name = "middle", at = V.new(0, 5, -80), arm = 15, feather = 7.5 },
				{ name = "out of the picture", at = V.new(0, 5, 80), arm = 5, feather = 0 },
				{ name = "far", at = V.new(0, 5, -180), arm = 10, feather = 0 },
				{ name = "very far", at = V.new(0, 5, -400), arm = 5, feather = 0 },
				{ name = "close on touch", at = V.new(0, 5, -20), touch = true, arm = 20, feather = 0 },
				{ name = "middle on touch", at = V.new(0, 5, -60), touch = true, arm = 12, feather = 0 },
			} do
				for _, rate in { 60, 30 } do
					local count = moves({ touch = case.touch }, case.at, case.crowd, 1 / rate, 2 * rate)
					local function fits(found: number, wanted: number): boolean
						if wanted == 0 then
							return found <= 1 -- one look at the feathers in more than a second
						end
						local every = math.max(rate / wanted, 1) -- frames, and only whole ones
						return found <= rate / math.floor(every + 1e-6) + 1 and found >= rate / math.ceil(every - 1e-6) - 1
					end
					t.expect(if fits(count.arm / 2, case.arm) and fits(count.feather / 2, case.feather) then ""
						else `{case.name} at {rate}: arm {count.arm / 2} for {case.arm}, feather {count.feather / 2} for {case.feather} a second`).toBe("")
				end
			end
		end)
		-- `places`: where the others stand. Answers s, a character that is there, and what tells of each step: model, all, seconds
		local function crowdAt(options, places, heard)
			local s = ready(options)
			local character = s.follow({}) -- starts the module; wears nothing
			local real, models = s.rig.module.step, {}
			if not options.real then
				s.rig.module.hold = function() end
			end
			for i, at in places do
				local other, body = s.flyer()
				other.Parent, other.GetAttribute, body.Position = character.Parent, character.GetAttribute, at
				models[i] = s.module.build("phoenix", "normal", 0)
				s.module.attach(other, models[i])
			end
			s.rig.module.step = function(rig, live, whole, dt)
				heard(rig.model, whole)
				if options.real then
					real(rig, live, whole, dt)
				end
			end
			return s, models
		end
		t.it("lets nobody wait longer than twice their pace, whatever the frame rate", function()
			local CLOSE, MIDDLE, AWAY, BEHIND = V.new(0, 5, -20), V.new(0, 5, -80), V.new(0, 5, -180), V.new(0, 5, 80)
			local uneven = { 1 / 60, 1 / 35, 1 / 75, 1 / 50, 1 / 33, 1 / 60, 1 / 42 }
			for _, set in { { name = "close", CLOSE }, { name = "middle", MIDDLE }, { name = "mixed", CLOSE, MIDDLE, BEHIND, MIDDLE, AWAY } } do
				for _, count in if set.name == "mixed" then { 5, 12 } else { 1, 4, 5, 8, 12 } do
					local places = {}
					for i = 1, count do
						places[i] = set[(i - 1) % #set + 1]
					end
					local now, last, longest, most, steps = 0, {}, {}, 0, 0
					local s, models = crowdAt({}, places, function(model)
						steps += 1
						longest[model] = math.max(longest[model] or 0, now - (last[model] or 0))
						last[model] = now
					end)
					for _, rate in { 30, 35, 37, 40, 43, 45, 50, 52, 60, 75, 0 } do
						table.clear(longest)
						most = 0
						local frames = if rate == 0 then 60 else rate
						for i = 1, frames do
							local dt = if rate == 0 then uneven[i % #uneven + 1] else 1 / rate
							now += dt
							steps = 0
							s.step(dt)
							most = if i > 10 then math.max(most, steps) else most
						end
						local bad = ""
						for i, model in models do
							local at = places[i]
							local pace = if at == CLOSE then 1 / 30 elseif at == MIDDLE then 1 / 15 elseif at == AWAY then 0.1 else 0.2
							local waits = math.max(longest[model] or math.huge, now - (last[model] or 0))
							if waits > 2 * pace + 1e-6 then
								bad = `{set.name}, {count} at {rate}: number {i} waits {waits} for {pace}`
							end
						end
						t.expect(bad).toBe("")
						if set.name == "middle" and rate == 60 then
							t.expect(most <= math.ceil(count / 4) + 1).toBe(true) -- spread over the frames
						end
					end
				end
			end
		end)
		t.it("shows who comes back into the picture as they are now, in the first frame", function()
			for _, case in { { at = V.new(0, 5, -80) }, { at = V.new(0, 5, -55), crowd = true }, { at = V.new(0, 5, -80), touch = true } } do
				local steps = {}
				local places = { case.at }
				for i = 2, if case.crowd then 8 else 1 do
					places[i] = case.at
				end
				local s, models = crowdAt({ touch = case.touch, real = true }, places, function(model, whole)
					steps[model] = if whole then "all" else steps[model] or "arms"
				end)
				local front, back = s.space.CurrentCamera.CFrame, roblox.CFrame.new(0, 5, 12) * roblox.CFrame.Angles(0, math.pi, 0)
				for turn = 1, 7 do -- of every length, so that they come back at any moment between two steps
					run(s, 1)
					s.space.CurrentCamera.CFrame = back
					run(s, 1 + turn * 0.04)
					s.space.CurrentCamera.CFrame = front
					table.clear(steps)
					s.step(FRAME)
					for _, model in models do
						t.expect(steps[model]).toBe(if case.touch then "arms" else "all")
					end
				end
			end
		end)
		t.it("lets the blades fall and the ground burn where somebody is who comes back into the picture", function()
			local s = ready()
			local character, torso = s.flyer()
			local root, humanoid = Client.instance("Part", "HumanoidRootPart"), Client.instance("Humanoid")
			root.Size, root.AssemblyLinearVelocity, root.Parent = V.new(2, 2, 1), V.zero, character
			humanoid.RigType, humanoid.HipHeight, humanoid.Parent = roblox.Enum.HumanoidRigType.R15, 2.4, character
			character.GetAttribute = function() end
			character.Parent = Client.instance("Model", "World")
			local wings = s.module.build("phoenix", "normal", 0)
			s.module.attach(character, wings)
			local function stand(x)
				local place = roblox.CFrame.new(x, 5, -80)
				root.CFrame, root.Position, torso.CFrame, torso.Position = place, place.Position, place, place.Position
				wings.PrimaryPart.CFrame = place * wings.PrimaryPart:FindFirstChild("WingMount").C0
			end
			for turn = 1, 6 do
				stand(-20)
				s.space.CurrentCamera.CFrame = roblox.CFrame.new(0, 5, 12)
				run(s, 3 + turn * 0.3)
				local ground = wings:FindFirstChild("Ground1")
				t.expect(ground.Transparency < 0.9).toBe(true)
				s.space.CurrentCamera.CFrame = roblox.CFrame.new(0, 5, 12) * roblox.CFrame.Angles(0, math.pi, 0)
				run(s, 0.5)
				t.expect(ground.Transparency).toBe(1)
				stand(40)
				run(s, 0.5)
				s.space.CurrentCamera.CFrame = roblox.CFrame.new(0, 5, 12)
				s.step(FRAME)
				t.expect(ground.Transparency < 0.9).toBe(true)
				for _, part in wings:GetDescendants() do
					if string.find(part.Name, "^Falling") and part.Transparency < 1 then
						t.expect((part.CFrame.Position - V.new(40, 5, -80)).Magnitude < 25).toBe(true)
					end
				end
			end
		end)
		t.it("sets every bone in every frame, for the Animator clears them, near and far, in a crowd and on touch", function()
			for _, id in { "phoenix", "mechanical", "nebula" } do
				for _, case in { { name = "own", away = 0, own = true }, { name = "near", away = 10 }, { name = "crowd", away = 10, crowd = 6 },
					{ name = "90 studs", away = 90 }, { name = "300 studs", away = 300 }, { name = "behind", away = -90 }, { name = "touch", away = 10, touch = true } } do
					local s = ready({ touch = case.touch, ask = { id } })
					local character, torso = s.follow({ WingType = id })
					if case.own then
						s.players.LocalPlayer.Character, s.flying = character, true
					end
					for _ = 1, case.crowd or 0 do
						local other, body = s.flyer()
						other.Parent = character.Parent
						other.GetAttribute = character.GetAttribute
						body.Position = V.new(3, 0, 0)
						s.module.attach(other, s.module.build(id, "normal", 0))
					end
					s.floor = false
					torso.Position = V.new(0, 0, -case.away)
					torso.AssemblyLinearVelocity = V.new(40, 0, 0)
					run(s, 2)
					local bones, bare = {}, 0
					for _, d in character:FindFirstChild("Wings"):GetDescendants() do
						if d.ClassName == "Bone" and d.Name ~= "root" then
							table.insert(bones, d)
						end
					end
					for _ = 1, 60 do
						s.step(FRAME)
						for _, d in bones do
							bare += if d.Transform == roblox.CFrame.new() then 1 else 0
						end
					end
					t.expect(if bare == 0 then "" else `{id} {case.name}: {bare} of {60 * #bones} bones bare`).toBe("")
				end
			end
		end)
		t.it("floats every pair beside a meditating player, clear of the body and close to it, whatever was before", function()
			local function meditating(s, id)
				local rig = s.rig.build(id, "normal", 1)
				local live, round = s.rig.motion.new(rig.kind, 3), 0
				for k = 1, 240 do
					s.rig.motion.advance(live, 1 / 30, { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = true, busy = false, calm = false, fold = 0 })
					s.rig.module.step(rig, live, true)
					round = math.max(round, if k > 60 and k % 10 == 0 then Extent.of(s.rig.module, rig).round else 0)
				end
				return round
			end
			for id in WingModels do
				local reach
				for _, case in { {}, { still = true }, { touch = true } } do
					local s = ready({ ask = { id }, uploaded = { id }, still = false, touch = case.touch })
					reach = reach or meditating(s, id)
					local attributes = { WingType = id }
					local character, torso, set = s.follow(attributes)
					s.space.GetServerTimeNow = function()
						return 0
					end
					run(s, 5) -- blades fall and stay behind
					s.gui.ReducedMotionEnabled = case.still == true
					s.floor = false
					for _ = 1, 60 do
						torso.Position += V.new(10, 0, 0)
						torso.CFrame = roblox.CFrame.new(torso.Position)
						s.step(FRAME)
					end
					s.floor = true
					attributes.Meditating = true
					s.module.float(character, true)
					run(s, 1)
					local gap = character:FindFirstChild("Wings").PrimaryPart:FindFirstChild("WingMount").C0.X - reach
					t.expect(if gap >= 1.2 and gap <= 3.2 then "" else `{id} still {case.still} touch {case.touch}: {gap} studs`).toBe("")
					t.expect(set ~= nil).toBe(true)
				end
			end
		end)
		t.it("stops the splinters under ReducedMotion, and sets them apart in a picture", function()
			for _, id in { "diamond", "geode" } do
				local s = ready({ ask = { id }, uploaded = { id }, still = true })
				local model = s.module.build(id, "celestial", 0)
				local places = {}
				for _, d in model:GetChildren() do
					if string.find(d.Name, "^Orbiter") then
						table.insert(places, d:FindFirstChildOfClass("Weld"))
					end
				end
				t.expect(#places >= 6).toBe(true)
				local before = {}
				for i, weld in places do
					before[i] = weld.C0
					t.expect(weld.C0.Position.Magnitude > 1).toBe(true)
					for k = 1, i - 1 do
						t.expect((weld.C0.Position - before[k].Position).Magnitude > 0.2).toBe(true)
					end
				end
				run(s, 1)
				for i, weld in places do
					t.expect(weld.C0 == before[i]).toBe(true)
				end
				s.gui.ReducedMotionEnabled = false
				run(s, 1)
				t.expect(places[1].C0 ~= before[1]).toBe(true)
			end
		end)
		t.it("tells a picture how large the pair is as it is shown, whatever circles it", function()
			local s = ready({ ask = { "diamond", "phoenix" } })
			for _, id in { "diamond", "phoenix" } do
				local plain, circled, larger = s.module.build(id, "normal", 0), s.module.build(id, "celestial", 0), s.module.build(id, "normal", 2)
				local rig = s.rig.build(id)
				s.rig.module.still(rig, 0.45)
				local at, size = s.rig.module.box(rig)
				for _, model in { plain, circled } do
					t.expect((model:GetAttribute("SeenAt") - at).Magnitude < 1e-3).toBe(true)
					t.expect((model:GetAttribute("SeenSize") - size).Magnitude < 1e-3).toBe(true)
				end
				t.expect((larger:GetAttribute("SeenSize") - size * 1.1).Magnitude < 1e-2).toBe(true)
			end
		end)
		t.it("lays the flames on the floor under both kinds of bodies", function()
			for _, body in { { rig = roblox.Enum.HumanoidRigType.R15, hip = 2.4, legs = 2.4 }, { rig = roblox.Enum.HumanoidRigType.R6, hip = 0, legs = 2 } } do
				local s = ready()
				local character, torso = s.flyer()
				local root = Client.instance("Part", "HumanoidRootPart")
				root.Size, root.Position, root.CFrame = V.new(2, 2, 1), V.new(4, 30, 7), roblox.CFrame.new(4, 30, 7)
				root.AssemblyLinearVelocity, root.Parent = V.zero, character
				torso.CFrame = roblox.CFrame.new(4, 30.5, 7)
				local humanoid = Client.instance("Humanoid")
				humanoid.RigType, humanoid.HipHeight, humanoid.Parent = body.rig, body.hip, character
				character.GetAttribute = function() end
				character.Parent = Client.instance("Model", "World")
				local wings = s.module.build("phoenix", "normal", 0)
				s.module.attach(character, wings)
				wings.PrimaryPart.CFrame = torso.CFrame * wings.PrimaryPart:FindFirstChild("WingMount").C0
				run(s, 1)
				local hub = wings:FindFirstChild("GroundHub")
				local place = wings.PrimaryPart.CFrame * hub:FindFirstChildOfClass("Weld").C0
				t.expect((place.Position - V.new(4, 30 - 1 - body.legs, 7)).Magnitude < 0.01).toBe(true)
				t.expect(wings:FindFirstChild("Ground1").Transparency < 0.9).toBe(true)
			end
		end)
	end)

	t.describe("WingVisuals trail", function()
		local function trailOf(character)
			local model = character:FindFirstChild("FlightTrail")
			return model and model:FindFirstChild("TrailRoot")
		end
		t.it("shows in flight only", function()
			local s = visuals()
			local character, torso = s.flyer()
			s.module.attachTrail(character, "stardust")
			local root = trailOf(character)
			t.expect(root:FindFirstChild("Ribbon1").ClassName).toBe("Attachment")
			s.fly(torso, 16, 1)
			t.expect(root:FindFirstChildOfClass("Attachment"):FindFirstChild("Sparks").Enabled).toBe(false)
			s.fly(torso, 90, 1)
			t.expect(root:FindFirstChildOfClass("Attachment"):FindFirstChild("Sparks").Enabled).toBe(true)
			t.expect(root:FindFirstChildOfClass("Trail").Enabled).toBe(true)
			s.fly(torso, 0, 0.1)
			t.expect(root:FindFirstChildOfClass("Attachment"):FindFirstChild("Sparks").Enabled).toBe(false)
			t.expect(root:FindFirstChildOfClass("Trail").Enabled).toBe(false)
		end)
		t.it("does not show for the own player's fall", function()
			local s = visuals()
			local character, torso = s.flyer()
			s.players.LocalPlayer.Character = character
			s.module.attachTrail(character, "stardust")
			local sparks = trailOf(character):FindFirstChildOfClass("Attachment"):FindFirstChild("Sparks")
			s.fly(torso, 90, 2)
			t.expect(sparks.Enabled).toBe(false)
			s.flying = true
			s.fly(torso, 90, 1)
			t.expect(sparks.Enabled).toBe(true)
			s.flying = false
			s.step(1 / 60)
			t.expect(sparks.Enabled).toBe(false)
		end)
		t.it("stays cheap with 12 players flying side by side", function()
			for _, touch in { false, true } do
				local model = visuals({ touch = touch }).module.buildTrail("stardust")
				local sparks, segments = 0, 0
				for _, d in model:GetDescendants() do
					if d.ClassName == "ParticleEmitter" then
						sparks += d.Rate * (d.Lifetime.Min + d.Lifetime.Max) / 2
					elseif d.ClassName == "Trail" then
						segments += Catalog.constants.speedCap / d.MinLength * d.Lifetime
					end
				end
				t.expect(count(model, "BasePart")).toBe(1)
				t.expect(12 * sparks <= (if touch then 150 else 400)).toBe(true)
				t.expect(12 * segments <= (if touch then 250 else 1000)).toBe(true)
			end
		end)
		t.it("draws a thin ribbon from the tip of each wing", function()
			for _, wing in { "starter", "mechanical", "pathfinder" } do
				local s = visuals()
				local character, torso = s.flyer()
				local wings = s.module.build(wing, "normal", 0)
				s.module.attach(character, wings)
				s.module.attachTrail(character, "stardust")
				s.fly(torso, 90, 1)
				local tips, widest = {}, 0
				for _, d in wings:GetDescendants() do
					if d.Name == "WingTip" then
						table.insert(tips, d.Parent.CFrame * d.Position)
					end
				end
				local root = trailOf(character)
				local ribbons = 0
				for _, d in root:GetChildren() do
					if d.ClassName == "Trail" then
						ribbons += 1
						local a, b = root.CFrame * d.Attachment0.Position, root.CFrame * d.Attachment1.Position
						t.expect((a - b).Magnitude <= 0.3).toBe(true)
						t.expect(((a + b) / 2 - tips[ribbons]).Magnitude < 1).toBe(true)
						widest = math.max(widest, a.X)
					end
				end
				t.expect(ribbons).toBe(2)
				t.expect(widest > 3).toBe(true)
			end
		end)
		t.it("cuts the ribbon at a portal", function()
			local s = visuals()
			local character, torso = s.flyer()
			s.module.attachTrail(character, "stardust")
			local cleared = 0
			for _, d in trailOf(character):GetChildren() do
				if d.ClassName == "Trail" then
					d.Clear = function()
						cleared += 1
					end
				end
			end
			s.fly(torso, 90, 1)
			t.expect(cleared).toBe(0)
			torso.Position += V.new(1500, 0, 0)
			s.step(1 / 60)
			t.expect(cleared).toBe(2)
		end)
		t.it("is replaced, not doubled, and removed", function()
			local s = visuals()
			local character = s.flyer()
			s.module.attachTrail(character, "stardust")
			s.module.attachTrail(character, "stardust")
			t.expect(#character:GetChildren()).toBe(2)
			s.module.attachTrail(character, "from_a_later_version")
			t.expect(#character:GetChildren()).toBe(1)
			s.step(1 / 60)
		end)
		t.it("stays off under ReducedMotion and is lighter on touch", function()
			local s = visuals({ still = true })
			local character, torso = s.flyer()
			s.module.attachTrail(character, "stardust")
			s.fly(torso, 90, 2)
			t.expect(trailOf(character):FindFirstChildOfClass("Attachment"):FindFirstChild("Sparks").Enabled).toBe(false)
			local _, full = count(s.module.buildTrail("stardust"), "ParticleEmitter")
			local _, light = count(visuals({ touch = true }).module.buildTrail("stardust"), "ParticleEmitter")
			t.expect(light < full / 2).toBe(true)
		end)
	end)
end

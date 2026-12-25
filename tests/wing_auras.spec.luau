-- src/client/WingAuras.luau: every wing has an aura of its own, more of it the rarer it is, within limits, out of the
-- player's way, and gone when it should be.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local WingModels = require("../src/shared/WingModels")
local loadRig = require("./helpers/wing_rig")
local COMING = require("./helpers/coming_wings")
local WINGS = COMING.all

local V, CF = roblox.Vector3, roblox.CFrame
local MOST = { -- pieces, particles a second, parts
	common = { 2, 8, 6 }, rare = { 2, 20, 14 }, legendary = { 3, 24, 22 }, exclusive = { 3, 24, 22 }, mythical = { 4, 24, 40 },
}

return function(t)
	t.describe("WingAuras", function()
		local uploaded = {}
		for wing in COMING.coming do
			table.insert(uploaded, wing)
		end
		local s = loadRig({ uploaded = uploaded })
		for wing in WingModels do
			s.module.ask(wing)
		end
		-- a pair with its aura, as WingVisuals makes it
		local function made(wing, mutation)
			local rig, model = s.build(wing, mutation, 1)
			local orbiting = 0
			local aura = s.auras.build(rig, mutation, function(parent, props)
				local e = Client.instance("ParticleEmitter")
				for key, value in props do
					e[key] = value
				end
				e.Parent = parent
				return e
			end, function(count)
				orbiting += count
			end)
			s.auras.wear(aura)
			return aura, rig, model, orbiting
		end
		local function info(changes)
			local i = { calm = false, fold = 0, standing = true, floor = -3.4, middle = V.new(0, 0, 0) }
			for key, value in changes or {} do
				i[key] = value
			end
			return i
		end
		local STAND = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = false, fold = 0 }
		local FLY = { speed = 60, rise = 0, turning = 0, grounded = false, flying = true, meditating = false, busy = false, calm = false, fold = 0 }
		local function run(aura, rig, seconds, input, around, each)
			local live = s.motion.new(rig.kind, 3)
			for _ = 1, math.floor(seconds * 60) do
				s.motion.advance(live, 1 / 60, input)
				s.module.step(rig, live, true)
				s.auras.step(aura, live, 1 / 60, around)
				if each then
					each(live)
				end
			end
		end
		local function seen(model, name)
			local n = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and string.find(d.Name, name) and (d.Transparency or 0) < 0.99 then
					n += 1
				end
			end
			return n
		end

		t.it("knows every wing, by rarity, within limits", function()
			for wing, def in WINGS do
				local look, most = s.auras.LOOKS[wing], MOST[def.rarity]
				t.expect(if look and look[1] then wing else `{wing} has none`).toBe(wing)
				local aura, _, model, orbiting = made(wing)
				local pieces, rate, parts = 0, 0, orbiting
				for _, piece in look do
					pieces += if piece.kind == "pulse" then 0 else 1
				end
				for _, d in model:GetDescendants() do
					rate += d.ClassName == "ParticleEmitter" and d.Rate or 0
					parts += if d.ClassName == "WedgePart" then 1 else 0
				end
				t.expect(aura ~= nil).toBe(true)
				local fits = pieces <= most[1] and rate <= most[2] + 1e-6 and parts <= most[3]
				t.expect(if fits then "" else `{wing} {def.rarity}: {pieces} pieces, {rate} particles, {parts} parts`).toBe("")
			end
		end)
		t.it("has sparkles that show before the wings in the dark of space, without burning out white", function()
			for wing in WINGS do
				local _, _, model = made(wing)
				for _, d in model:GetDescendants() do
					if d.ClassName == "ParticleEmitter" then
						local shows = d.LightInfluence == 0 and d.ZOffset >= 1 and d.Brightness >= 1.5 and d.Brightness <= 4
						t.expect(if shows then "" else `{wing}: {d.Brightness} bright, {d.ZOffset} before`).toBe("")
						local most = 0
						for _, key in d.Size.Keypoints do
							most = math.max(most, key.Value)
						end
						t.expect(if most >= 0.35 and most <= 2.2 then "" else `{wing}: {most} big`).toBe("")
					end
				end
			end
		end)
		t.it("writes the flicker of the flames only when one could see it", function()
			local aura, rig = made("phoenix")
			run(aura, rig, 1, STAND, info())
			local writes = 0
			for i, part in aura.ground.parts do
				aura.ground.parts[i] = setmetatable({}, { __index = part, __newindex = function(_, key, value)
					writes += 1
					part[key] = value
				end })
			end
			run(aura, rig, 1, STAND, info())
			t.expect(writes > 60).toBe(true) -- it does flicker
			t.expect(if writes < 0.5 * 12 * 60 then "" else `{writes} writes`).toBe("")
		end)
		t.it("sets everything right again after the fold for the gun, which writes to the same parts", function()
			local aura, rig = made("phoenix")
			run(aura, rig, 0.1, STAND, info()) -- the blades are not born yet
			run(aura, rig, 0.1, STAND, info({ fold = 0.1 }))
			for _, one in aura.falling do
				one.part.Transparency = 0.3 -- what the fold puts back
			end
			run(aura, rig, 1 / 60, STAND, info())
			for _, one in aura.falling do
				t.expect(one.part.Transparency).toBe(1)
			end
		end)
		t.it("names only points that the wing has", function()
			for wing, look in s.auras.LOOKS do
				for _, piece in look do
					for _, name in piece.at or piece.points or {} do
						t.expect(if WingModels[wing].points[name] then "" else `{wing} {name}`).toBe("")
					end
				end
			end
		end)
		t.it("never dims the whole light of the galaxy, which is its sky", function()
			for _, piece in s.auras.LOOKS.galaxy do
				t.expect(piece.kind ~= "pulse").toBe(true)
			end
			local aura, rig = made("galaxy")
			local before = rig.parts.light_R.Color
			run(aura, rig, 1, FLY, info({ standing = false }))
			t.expect(rig.parts.light_R.Color).toBe(before)
		end)
		t.it("leaves the middle behind the back open for the player's own camera", function()
			for wing in WINGS do
				local _, rig, model = made(wing)
				local hub = model:FindFirstChild("RingHub")
				for _, d in model:GetDescendants() do
					if hub and string.find(d.Name, "RingShard") then
						for _, z in { -0.5, 0.5 } do
							local corner = hub.CFrame:PointToObjectSpace(d.CFrame * V.new(0, 0, z * d.Size.Z))
							local off = math.sqrt(corner.X ^ 2 + corner.Y ^ 2)
							t.expect(if off > 1.7 and math.abs(corner.Z) < 0.2 then "" else `{wing} {d.Name} {off}`).toBe("")
						end
					end
				end
				t.expect(rig.wingType).toBe(wing)
			end
		end)
		t.it("glows in the wing's colour, never white", function()
			for wing in WINGS do
				for mutation in Catalog.mutations do
					local _, _, model = made(wing, mutation)
					for _, d in model:GetDescendants() do
						if d.ClassName == "WedgePart" and d.Material == roblox.Enum.Material.Neon then
							local high, low = math.max(d.Color.R, d.Color.G, d.Color.B), math.min(d.Color.R, d.Color.G, d.Color.B)
							t.expect(if high <= 0.87 and low <= 0.45 * high then "" else `{wing} {mutation} {d.Name}`).toBe("")
						end
					end
				end
			end
		end)
		t.it("burns on the ground under a standing phoenix, level on the floor, and goes out in flight", function()
			local aura, rig, model = made("phoenix")
			rig.root.CFrame = CF.new(5, 20, 5) * CF.Angles(0.4, 1, 0)
			local around = info({ floor = 16.5, middle = V.new(5, 19.5, 5) })
			run(aura, rig, 1, STAND, around)
			t.expect(seen(model, "^Ground")).toBe(12)
			local place = rig.root.CFrame * aura.ground.weld.C0
			t.expect((place.Position - V.new(5, 16.5, 5)).Magnitude < 1e-3 and place.UpVector.Y > 0.9999).toBe(true)
			run(aura, rig, 2, FLY, info({ standing = false, floor = 16.5 }))
			t.expect(seen(model, "^Ground")).toBe(0)
		end)
		t.it("sheds feathers that start at the wings, sink and stay behind in the world", function()
			local aura, rig = made("phoenix")
			run(aura, rig, 6, STAND, info())
			local one, last, sank, new = aura.falling[1], nil, 0, 0
			run(aura, rig, 6, STAND, info(), function()
				local at = one.part.CFrame.Position
				if last and at.Y > last.Y + 0.5 then
					new += 1
					t.expect(at.Magnitude < 14).toBe(true)
				elseif last and one.part.Transparency < 0.99 then
					sank += last.Y - at.Y
				end
				last = at
			end)
			t.expect(new >= 1 and sank > 5 and one.part.Anchored).toBe(true)
		end)
		t.it("runs the engines low on the ground and high in flight, out along the bone", function()
			local aura, rig = made("mechanical")
			local function longest(input)
				local most = 0
				run(aura, rig, 2, input, info())
				run(aura, rig, 1, input, info(), function()
					most = math.max(most, (aura.jets[1].tail.Position - aura.jets[1].point.Position).Y)
				end)
				return most
			end
			local low, high = longest(STAND), longest(FLY)
			t.expect(low > 0.2 and low < 0.8 and high > 1.6).toBe(true)
			t.expect(#aura.jets).toBe(2)
			t.expect(aura.jets[1].flames[1].Enabled).toBe(true)
		end)
		t.it("draws the sign of Starlight from the shoulder to the tip, holds it, lets it go and starts again", function()
			local aura, rig = made("starlight")
			local chart = aura.chart
			t.expect(#chart.stars).toBe(6)
			t.expect(#chart.lines).toBe(5)
			local bursts = {}
			for i, star in chart.stars do
				t.expect(#star).toBe(2) -- right and left
				for _, e in star do
					t.expect(e.Rate).toBe(0)
					e.Emit = function()
						table.insert(bursts, i)
					end
				end
			end
			local shown, most, gone = {}, 0, false
			run(aura, rig, 9, STAND, info(), function()
				local n = 0
				for k, line in chart.lines do
					n += if line[1].Enabled then 1 else 0
					t.expect(line[1].Enabled).toBe(line[2].Enabled)
					if line[1].Enabled and not table.find(shown, k) then
						table.insert(shown, k)
					end
				end
				most, gone = math.max(most, n), gone or most == 5 and n == 0
			end)
			t.expect(shown).toEqual({ 1, 2, 3, 4, 5 })
			t.expect(most == 5 and gone).toBe(true)
			t.expect({ table.unpack(bursts, 1, 12) }).toEqual({ 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6 })
			table.clear(bursts)
			run(aura, rig, 9, STAND, info({ fold = 1 }))
			t.expect(#bursts).toBe(0)
		end)
		t.it("is gone in the fold, far away and under ReducedMotion", function()
			for _, wing in { "phoenix", "mechanical", "advanced_mechanical", "magma", "starlight" } do
				for _, how in { info({ fold = 1 }), info({ calm = true }), "hide" } do
					local aura, rig, model = made(wing)
					run(aura, rig, 3, STAND, info())
					if how == "hide" then
						s.auras.hide(aura)
					else
						run(aura, rig, 0.1, STAND, how)
					end
					t.expect(seen(model, "^Ground") + seen(model, "^Falling")).toBe(0)
					for _, d in model:GetDescendants() do
						t.expect(d.ClassName ~= "Beam" or not d.Enabled).toBe(true)
					end
				end
			end
		end)
	end)
end

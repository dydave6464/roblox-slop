-- Builds the ascension gate of the station: a round step with an arch of light over it, open to the spawn
-- pad. The tag AscensionGate is on the model; its prompt opens the window of the client.
local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
local Parts = require(script.Parent.WorldParts)

local AscensionBuilder = {}

local PI = math.pi
local C = Color3.fromRGB
local M = Enum.Material
local STONE, GOLD, GLOW = C(226, 228, 240), C(255, 200, 80), C(255, 236, 180)
local STEP = 0.6 -- studs: low enough to walk onto
local INNER, LEG = 4.4, 6 -- half the way through, and the height at which the arch begins

function AscensionBuilder.build(parent)
	local spec, center = Layout.station.ascension, Layout.station.center
	local at = Parts.V(spec.pos)
	local base = CFrame.lookAt(at, Vector3.new(center.x, at.Y, center.z)) -- the front (-Z) looks at the spawn pad
	local model = Instance.new("Model")
	model.Name = "AscensionGate"
	Parts.atomic(model)

	Parts.upCyl(model, base * CFrame.new(0, STEP / 2, 0), STEP, spec.radius * 2, STONE, M.Marble, { name = "Step" })
	Parts.upCyl(model, base * CFrame.new(0, STEP + 0.03, 0), 0.06, spec.radius * 1.5, GOLD, M.Neon, { deco = true, t = 0.55, name = "Ring" })
	for _, side in { -1, 1 } do
		Parts.part(model, base * CFrame.new(side * (INNER + 0.6), STEP + LEG / 2, 0), Vector3.new(1.2, LEG, 1.6), STONE, M.Marble, { name = "Leg" })
		Parts.part(model, base * CFrame.new(side * (INNER + 0.6), STEP + LEG / 2, 0), Vector3.new(0.3, LEG, 1.9), GOLD, M.Neon, { deco = true, name = "Edge" })
	end
	local top = base * CFrame.new(0, STEP + LEG, 0)
	local length = PI * (INNER + 1.2) / 9 + 0.1
	Parts.arc(model, top, INNER + 0.6, 0, PI, 9, Vector3.new(length, 1.2, 1.6), STONE, M.Marble)
	Parts.arc(model, top, INNER + 0.6, 0, PI, 9, Vector3.new(length, 0.3, 1.9), GOLD, M.Neon, { deco = true })
	-- the light in the arch: one can walk through it
	local light = Parts.part(model, base * CFrame.new(0, STEP + (LEG + INNER) / 2, 0), Vector3.new(INNER * 1.5, LEG + INNER - 0.6, 0.2), GLOW, M.Neon, { deco = true, t = 0.75, name = "Light" })
	Parts.light(light, GLOW, 1, 20)
	local sparks = Parts.sparkles(light, GLOW, 10, 3, 2, 0.35)
	sparks.EmissionDirection = Enum.NormalId.Top

	local heart = Parts.anchor(model, base * CFrame.new(0, STEP + 3, 0), nil, "Heart")
	model.PrimaryPart = heart
	Parts.prompt(heart, "Ascend", "Ascension Gate", 14)
	Parts.sign(Parts.anchor(model, base * CFrame.new(0, STEP + LEG + INNER + 4, 0), nil, "Sign"), "ASCENSION", 0, 18, 3, GLOW, 200)
	model.Parent = parent
	Parts.tag(model, "AscensionGate")
	return model
end

return AscensionBuilder

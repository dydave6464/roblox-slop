-- Builds the Star Recycler of the station: a round step with the machine on it, a funnel for the wings on its top and
-- the wheel on its front, which looks at the spawn pad. The tag Recycler is on the model; its prompt opens the window
-- of the client.
local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
local Parts = require(script.Parent.WorldParts)

local RecyclerBuilder = {}

local PI = math.pi
local C = Color3.fromRGB
local M = Enum.Material
local BODY, DARK, GOLD, GLOW, DUST = C(58, 70, 112), C(30, 36, 62), C(255, 200, 80), C(255, 236, 180), C(150, 225, 255)
local STEP = 0.6 -- studs: low enough to walk onto
local WIDE, HIGH, DEEP = 7, 6.4, 4 -- of the machine
local WHEEL = 2.7 -- radius
-- the places of the wheel, in the colours of the window's
local PLACES = { C(255, 190, 40), C(160, 90, 245), C(60, 185, 255), C(255, 150, 30), C(240, 80, 170), C(70, 200, 90), C(255, 240, 170) }
local EACH = 4 -- blocks for a place

function RecyclerBuilder.build(parent)
	local spec, center = Layout.station.recycler, Layout.station.center
	local at = Parts.V(spec.pos)
	local base = CFrame.lookAt(at, Vector3.new(center.x, at.Y, center.z)) -- the front (-Z) looks at the spawn pad
	local model = Instance.new("Model")
	model.Name = "StarRecycler"
	Parts.atomic(model)

	Parts.upCyl(model, base * CFrame.new(0, STEP / 2, 0), STEP, spec.radius * 2, DARK, M.Metal, { name = "Step" })
	Parts.upCyl(model, base * CFrame.new(0, STEP + 0.03, 0), 0.06, spec.radius * 1.8, DUST, M.Neon, { deco = true, t = 0.55, name = "Ring" })
	local back = base * CFrame.new(0, STEP, 1)
	Parts.part(model, back * CFrame.new(0, HIGH / 2, 0), Vector3.new(WIDE, HIGH, DEEP), BODY, M.Metal, { name = "Body" })
	for _, side in { -1, 1 } do
		Parts.part(model, back * CFrame.new(side * WIDE / 2, HIGH / 2, 0), Vector3.new(0.5, HIGH + 0.4, DEEP + 0.4), GOLD, M.Metal, { deco = true, name = "Edge" })
	end
	-- the funnel, open above
	local mouth = back * CFrame.new(0, HIGH, 0)
	Parts.upCyl(model, mouth * CFrame.new(0, 0.4, 0), 0.8, 2.6, DARK, M.Metal, { name = "Neck" })
	Parts.ring(model, mouth * CFrame.new(0, 1.5, 0), 1.9, 10, 1.3, 1.6, 0.3, GOLD, M.Metal, { deco = true, name = "Funnel" })
	local light = Parts.upCyl(model, mouth * CFrame.new(0, 1.3, 0), 0.2, 3.4, DUST, M.Neon, { deco = true, t = 0.3, name = "Light" })
	Parts.light(light, DUST, 1, 16)
	Parts.sparkles(light, DUST, 8, 3, 1.6, 0.35).EmissionDirection = Enum.NormalId.Right -- the axis of the cylinder: upwards

	-- the wheel, on the front
	local front = back * CFrame.new(0, HIGH / 2 + 0.2, -DEEP / 2 - 0.2)
	local round = CFrame.Angles(0, PI / 2, 0) -- a cylinder's axis to the front
	Parts.part(model, front * round, Vector3.new(0.4, WHEEL * 2 + 0.8, WHEEL * 2 + 0.8), GOLD, M.Metal, { deco = true, shape = Enum.PartType.Cylinder, name = "WheelRim" })
	Parts.part(model, front * CFrame.new(0, 0, -0.12) * round, Vector3.new(0.4, WHEEL * 2 + 0.2, WHEEL * 2 + 0.2), DARK, M.SmoothPlastic, { deco = true, shape = Enum.PartType.Cylinder, name = "WheelBack" })
	local turn = 2 * PI / #PLACES
	for i, color in PLACES do
		local from = PI / 2 - turn / 2 + (i - 1) * turn
		Parts.arc(model, front * CFrame.new(0, 0, -0.36), WHEEL * 0.68, from, from + turn * 0.94, EACH, Vector3.new(0.54, WHEEL * 0.58, 0.14), color, M.SmoothPlastic, { deco = true, name = "Place" })
	end
	Parts.part(model, front * CFrame.new(0, 0, -0.4) * round, Vector3.new(0.4, 1.5, 1.5), GLOW, M.Neon, { deco = true, shape = Enum.PartType.Cylinder, name = "Hub" })
	Parts.part(model, front * CFrame.new(0, WHEEL + 0.25, -0.5) * CFrame.Angles(0, 0, PI / 4), Vector3.new(0.7, 0.7, 0.3), GLOW, M.Neon, { deco = true, name = "Pointer" })

	local heart = Parts.anchor(model, base * CFrame.new(0, STEP + 3, -DEEP / 2), nil, "Heart")
	model.PrimaryPart = heart
	Parts.prompt(heart, "Open", "Star Recycler", 14)
	Parts.sign(Parts.anchor(model, base * CFrame.new(0, STEP + HIGH + 5.5, 1), nil, "Sign"), "STAR RECYCLER", 0, 18, 3, GLOW, 200, nil, "Spare wings into prizes")
	model.Parent = parent
	Parts.tag(model, "Recycler")
	return model
end

return RecyclerBuilder

-- Builds the Core of the station (Layout.station.core): a tall glass column on a round step, empty, with a board and
-- the prompt on the side of the spawn pad. The clients fill it (CoreView): the part CoreLight is the column of light,
-- as long as the full one is, and CoreBoard the screen.
local Layout = require(game:GetService("ReplicatedStorage").Shared.Layout)
local Parts = require(script.Parent.WorldParts)

local CoreBuilder = {}

local C, M, PI = Color3.fromRGB, Enum.Material, math.pi
local HULL, DARK, GLASS = C(84, 92, 118), C(44, 50, 70), C(170, 220, 255)
local TEAL, GOLD = C(60, 220, 255), C(255, 190, 70)
local STEP = 1 -- studs

function CoreBuilder.build(parent)
	local spec, center = Layout.station.core, Layout.station.center
	local at = Parts.V(spec.pos)
	local base = CFrame.lookAt(at, Vector3.new(center.x, at.Y, center.z)) -- the front (-Z) looks at the spawn pad
	local from, height, width = spec.light.from, spec.light.height, spec.light.width
	local model = Instance.new("Model")
	model.Name = "StationCore"
	Parts.atomic(model) -- CoreView needs all of it at once
	local function up(y: number): CFrame
		return base * CFrame.new(0, y, 0)
	end

	Parts.upCyl(model, up(STEP / 2), STEP, spec.radius * 2, DARK, M.Metal, { name = "Step" })
	Parts.ring(model, up(STEP + 0.05), spec.radius - 0.5, 20, 1.8, 0.12, 0.4, TEAL, M.Neon, { deco = true })
	-- foot and head hold the glass
	Parts.upCyl(model, up(STEP + (from - STEP) / 2), from - STEP, width + 3, HULL, M.Metal, { name = "Foot" })
	Parts.upCyl(model, up(from + height + 1), 2, width + 3, HULL, M.Metal, { name = "Head" })
	Parts.upCyl(model, up(from + height + 2.6), 1.2, width, DARK, M.Metal, { deco = true })
	Parts.ball(model, up(from + height + 4.6), Vector3.new(3, 3, 3), TEAL, M.Neon, { deco = true, name = "Crown" })
	-- not of the material Glass: nothing see-through is drawn behind that, and the light is
	Parts.upCyl(model, up(from + height / 2), height, width + 1.4, GLASS, M.SmoothPlastic, { t = 0.85, name = "Glass", shadow = false })
	for i = 0, 3 do
		local rib = base * CFrame.Angles(0, PI / 4 + i * PI / 2, 0) * CFrame.new(0, from + height / 2, -(width / 2 + 0.95))
		Parts.part(model, rib, Vector3.new(0.8, height, 0.7), HULL, M.Metal, { deco = true, name = "Rib" })
	end
	-- marks at each quarter
	for i = 1, 3 do
		Parts.ring(model, up(from + height * i / 4), width / 2 + 0.95, 12, 1.8, 0.3, 0.3, GOLD, M.Neon, { deco = true })
	end
	local light = Parts.upCyl(model, up(from + height / 2), height, width, TEAL, M.Neon, { deco = true, t = 1, name = "CoreLight" })
	Parts.light(light, TEAL, 0, 40)
	Parts.tag(light, "CoreLight")

	-- the board leans on the step, the prompt is in front of it
	local screen = Parts.part(model, base * CFrame.new(0, 4.6, -spec.radius + 1.2) * CFrame.Angles(0.12, 0, 0), Vector3.new(8, 5, 0.3), C(12, 10, 26), M.SmoothPlastic, { deco = true, name = "CoreBoard" })
	Parts.tag(screen, "CoreBoard")
	Parts.part(model, base * CFrame.new(0, 1.6, -spec.radius + 1.5), Vector3.new(5, 1.4, 0.8), DARK, M.Metal, { deco = true })
	local trigger = Parts.anchor(model, base * CFrame.new(0, 3, -spec.radius), Vector3.new(4, 4, 2), "PromptPart")
	Parts.prompt(trigger, "Open", "The Core", 14)
	Parts.sign(Parts.anchor(model, up(from + height + 9), nil, "SignPart"), "THE CORE", 0, 18, 3.2, TEAL, 260)
	-- upright, unrotated pivot (the cylinders are rotated)
	model.PrimaryPart = Parts.anchor(model, base, nil, "Pivot")
	model.Parent = parent
	Parts.tag(model, "StationCore")
	return model
end

return CoreBuilder

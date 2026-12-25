-- The portals: the station's gates to the planets, and the way home beside each planet's landing pad.
local Shared = game:GetService("ReplicatedStorage").Shared
local Explore = require(Shared.Explore)
local Layout = require(Shared.Layout)
local Parts = require(script.Parent.WorldParts)

local PortalBuilder = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, upCyl, light, sparkles, sign, prompt = Parts.V, Parts.part, Parts.upCyl, Parts.light, Parts.sparkles, Parts.sign, Parts.prompt
local atomic, tag, anchor, arc, place, eachOf = Parts.atomic, Parts.tag, Parts.anchor, Parts.arc, Parts.place, Parts.eachOf

-- A portal built from parts: a foot, and a ring round a disc that is as large as what counts as
-- entering (disc: height of its middle and radius, from Layout). Answers the foot and the disc.
local function buildRing(model, base, disc, footSize, color, faceColor, faceMaterial, transparency)
	local middle = base * CFrame.new(0, disc.height, 0)
	local metal = C(40, 46, 62)
	local foot = part(model, base * CFrame.new(0, footSize.Y / 2, 0), footSize, metal, M.Metal, { name = "Foot" })
	local radius = disc.radius + 0.6
	local length = TAU * radius / 16 + 0.15
	arc(model, middle, radius, 0, TAU, 16, Vector3.new(length, 1.2, 1.8), metal, M.Metal)
	arc(model, middle, radius, 0, TAU, 16, Vector3.new(length, 0.4, 2.1), color, M.Neon, { deco = true })
	local face = upCyl(model, middle * CFrame.Angles(PI / 2, 0, 0), 0.4, disc.radius * 2, faceColor, faceMaterial, { t = transparency, collide = false, shadow = false, name = "Portal" })
	return foot, face
end

-- The store gate: its glowing side faces +Z here, the station centre, where players come from.
-- The invisible plat (the model's pivot) and Portal (prompt and light) stay where they were.
local function dressGate(model, base, g, col)
	-- coming soon gates have their own copy at a lower render fidelity (an earlier import has none)
	local art = g.soon and place(model, base, "gate_soon") or place(model, base, "gate")
	if not art then
		return false
	end
	local disc = art:FindFirstChild("Disc", true)
	if disc then
		-- a closed gate keeps a dim glow of its own, so it is not a black shape
		disc.Color = g.soon and C(96, 112, 190) or col
		disc.Material = M.Neon
		-- see-through, pictures included: the gate is a ring that players can fly through
		disc.Transparency = g.soon and 0.7 or 0.45
		for _, t in disc:GetChildren() do
			if t:IsA("Texture") then
				t.Color3 = g.soon and C(150, 165, 215) or col:Lerp(C(255, 255, 255), 0.45)
				t.Transparency = 0.7
			end
		end
	end
	eachOf(art, "ParticleEmitter", function(e)
		if g.soon then
			e:Destroy()
		else
			e.Color = ColorSequence.new(col)
		end
	end)
	eachOf(art, "Light", function(l)
		l.Color = col
		l.Enabled = not g.soon
	end)
	-- a neon strip up each rod and round the dais, in the planet's colour
	local frameCol = g.soon and C(140, 160, 230) or col
	local L = function(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	for _, rodName in { "ElectricRod_L", "ElectricRod_R" } do
		local rod = art:FindFirstChild(rodName, true)
		local shaft = rod and rod:FindFirstChild("RodBody")
		if shaft then
			-- on the shaft's face, above the wider foot (the union lies along its own X axis)
			local at = base:PointToObjectSpace(shaft.Position)
			local length, width = shaft.Size.X, shaft.Size.Y
			upCyl(model, L(at.X, at.Y + length * 0.22, at.Z + width / 2), length * 0.36, 0.4, frameCol, M.Neon, { deco = true })
		end
	end
	arc(model, L(0, 1.55, 3) * CFrame.Angles(PI / 2, 0, 0), 9.5, math.rad(20), math.rad(160), 14, Vector3.new(1.75, 0.35, 0.2), frameCol, M.Neon, { deco = true })
	return true
end

-- What Portals and the client's PortalView go by: an invisible part in the middle of a portal's disc,
-- +Z toward the side players come from. `at` is where the portal stands, `placeId` where it leads.
local function markPortal(model, base, at, placeId, height, radius)
	local marker = anchor(model, base * CFrame.new(0, height, 0), nil, "PortalMarker")
	tag(marker, "Portal", { PlaceId = placeId, At = at, Height = height, Radius = radius })
end

local function buildGate(parent, g)
	local pos = V(g.pos)
	local base = CFrame.lookAt(pos, pos + Vector3.new(math.cos(math.rad(g.angle)), 0, math.sin(math.rad(g.angle))))
	local col = C(g.color[1], g.color[2], g.color[3])
	local model = Instance.new("Model")
	model.Name = g.name .. " Gate"
	local plat, portal
	local stored = dressGate(model, base, g, col)
	if stored then
		local function hidden(y, size, name)
			return part(model, base * CFrame.new(0, y, 0), size, col, M.SmoothPlastic, { t = 1, collide = false, shadow = false, name = name })
		end
		plat = hidden(0.7, Vector3.new(26, 1.4, 10), "Plat")
		portal = hidden(11.5, Vector3.new(10, 11, 0.4), "Portal")
	else
		local ringColor, faceColor = g.soon and C(70, 76, 96) or col, g.soon and C(90, 98, 120) or col
		plat, portal = buildRing(model, base, Layout.portalDisc.gate, Vector3.new(22, 0.8, 10), ringColor, faceColor, g.soon and M.Glass or M.Neon, g.soon and 0.55 or 0.45)
	end
	if not g.soon then
		light(portal, col, 2, 40)
		sparkles(portal, col, 14, 3, 3, 0.5)
		prompt(portal, "Open", g.name, 16)
	end
	local sp = anchor(model, base * CFrame.new(g.signShift.side, (stored and 29 or 26) + g.signShift.up, 0), nil, "SignPart")
	if g.soon then
		sign(sp, g.name:upper(), 0, 22, 7, C(190, 198, 220), 400, nil, "Coming soon")
	else
		-- wider than the others: PortalView writes the price and the way on two lines
		local board = sign(sp, g.name:upper(), 0, 28, 7.6, col, 400, nil, Explore.portalSign(g.planetId, "open"))
		board.Label.Size = UDim2.fromScale(1, 0.45)
		board.Subtitle.Position = UDim2.fromScale(0, 0.45)
		board.Subtitle.Size = UDim2.fromScale(1, 0.275)
	end
	model.PrimaryPart = plat
	-- the store gate brings a disc of its own size
	local disc = stored and model:FindFirstChild("Disc", true)
	local own = Layout.portalDisc.gate
	markPortal(model, base, "station", g.planetId, disc and disc.CFrame.Position.Y - pos.Y or own.height, disc and disc.Size.Y / 2 or own.radius)
	atomic(model) -- gate
	model.Parent = parent
	if g.soon then
		tag(model, "ComingSoonGate", { PlanetId = g.planetId })
	else
		tag(model, "PlanetGate", { PlanetId = g.planetId })
	end
	return model
end

-- The way home beside a planet's landing pad: a smaller ring that belongs to the planet's region.
local HOME_COLOR = C(120, 215, 255)

local function buildHomePortal(parent, id)
	local spec, disc = Layout.returnPortal(id), Layout.portalDisc.home
	local pos = V(spec.pos)
	local base = CFrame.lookAt(pos, pos - Vector3.new(spec.facing.x, 0, spec.facing.z))
	local model = Instance.new("Model")
	model.Name = "Portal Home"
	local foot, face = buildRing(model, base, disc, Vector3.new(14, 0.7, 7), HOME_COLOR, HOME_COLOR, M.Neon, 0.45)
	light(face, HOME_COLOR, 0.5, 30)
	sparkles(face, HOME_COLOR, 10, 3, 3, 0.5)
	local sp = anchor(model, base * CFrame.new(0, disc.height + disc.radius + 4.5, 0), nil, "SignPart")
	sign(sp, "SPACE STATION", 0, 16, 5, HOME_COLOR, 150, nil, Explore.portalSign("station", "open"))
	model.PrimaryPart = foot
	markPortal(model, base, id, "station", disc.height, disc.radius)
	atomic(model) -- portal home
	model.Parent = parent
end

PortalBuilder.gate = buildGate
PortalBuilder.home = buildHomePortal

return PortalBuilder

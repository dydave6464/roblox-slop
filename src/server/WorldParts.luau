-- The parts and small pieces the world is built from: World, PortalBuilder and the planets' builders
-- share them. Creator Store models (cleaned by tools/import_assets.py into ServerStorage.StoreAssets)
-- are placed with Parts.place, which answers nil when they are not there.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local WorldLight = require(game:GetService("ReplicatedStorage").Shared.WorldLight)

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder

---------------------------------------------------------------- helpers
local function V(t)
	return Vector3.new(t.x, t.y, t.z)
end

--[[ Building the whole world in one go would hold up the server for the better part of a second. While `breathe` is set
(World), whoever builds in that thread stops after BUDGET seconds of work until the next frame. ]]
local BUDGET = 0.005
local builder, began, made = nil, 0, 0
local function breathe(on: boolean)
	builder, began = if on then coroutine.running() else nil, os.clock()
end
local function restNow() -- after a piece of work that is long by itself
	if builder and os.clock() - began > BUDGET and coroutine.running() == builder then
		task.wait()
		began = os.clock()
	end
end
local function rest()
	made += 1
	if made % 8 == 0 then
		restNow()
	end
end

-- Generic part. o: class, shape, t (transparency), refl, collide, shadow, name, deco (small non-colliding bit)
local function part(parent, cf, size, color, material, o)
	o = o or {}
	rest()
	local p = Instance.new(o.class or "Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if o.shape then
		p.Shape = o.shape
	end
	if o.mesh then
		-- An ellipsoid: a Ball part with unequal axes renders as a sphere of its smallest axis,
		-- so stretched rocks are blocks wearing a sphere mesh (scales with the part size).
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	p.Transparency = o.t or 0
	p.Reflectance = o.refl or 0
	if o.deco then
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
	else
		p.CanCollide = o.collide ~= false
		-- a drawn shape that does not collide must not answer rays either (flight landing, blast
		-- and aim rays), or players hit and drop through something that is not there
		p.CanQuery = p.CanCollide or o.query == true
		p.CastShadow = o.shadow ~= false
	end
	if o.name then
		p.Name = o.name
	end
	p.Parent = parent
	return p
end

-- Invisible stacked blocks that follow an ellipsoid's outline (inside it), in the ellipsoid's own
-- frame, so a stretched rock blocks a character where it is drawn and not in its full bounding box.
local function addEllipsoidCollider(parent, cf, size)
	local lo, hi = -0.9, 0.9
	-- about one slice per 5 studs of height (at least 3), so no ledge is more than a few studs
	local n = math.max(3, math.ceil((hi - lo) * size.Y / 2 / 5))
	for i = 1, n do
		local y0 = lo + (hi - lo) * (i - 1) / n
		local y1 = lo + (hi - lo) * i / n
		local widest = math.abs(y0 + y1) / 2 -- sized by the slice's middle
		local round = math.abs(size.X - size.Z) <= 0.15 * math.max(size.X, size.Z)
		local f = math.sqrt(math.max(0, 1 - widest * widest)) * (round and 0.97 or 0.75)
		local h = (y1 - y0) * size.Y / 2
		local mid = cf * CFrame.new(0, (y0 + y1) / 4 * size.Y, 0)
		local c
		if round then
			-- a round rock gets round slices, so the collider meets the drawn rim closely
			local d = (size.X + size.Z) / 2 * f
			c = part(parent, mid * CFrame.Angles(0, 0, PI / 2), Vector3.new(h, d, d), Color3.new(), M.SmoothPlastic, { t = 1, name = "Collider", shape = CYL })
		else
			c = part(parent, mid, Vector3.new(size.X * f, h, size.Z * f), Color3.new(), M.SmoothPlastic, { t = 1, name = "Collider" })
		end
		c.CanTouch = false -- CanQuery stays on: rays see the same shape the character collides with
		c.CastShadow = false
	end
end

local function ball(parent, cf, size, color, material, o)
	o = o or {}
	local equal = size.X == size.Y and size.Y == size.Z
	local solid = not o.deco and o.collide ~= false
	if equal then
		o.shape = BALL
	else
		o.mesh = true
		if solid then
			-- the mesh only changes the look; the physics box would be the full bounding box
			o.collide = false
			local visual = part(parent, cf, size, color, material, o)
			addEllipsoidCollider(parent, cf, size)
			return visual
		end
	end
	return part(parent, cf, size, color, material, o)
end

-- Vertical cylinder centred at cf (cf has its own rotation applied first).
local function upCyl(parent, cf, h, d, color, material, o)
	o = o or {}
	o.shape = CYL
	return part(parent, cf * CFrame.Angles(0, 0, PI / 2), Vector3.new(h, d, d), color, material, o)
end

-- Cylinder standing on `base`, leaning by rotation R (a rotation-only CFrame), h tall.
local function standing(parent, base, R, h, d, color, material, o)
	local cf = CFrame.new(base) * R * CFrame.new(0, h / 2, 0)
	return upCyl(parent, cf, h, d, color, material, o)
end

-- A crystal that stands on `cf`: a shaft of eight sides and a sharp point of crossed blades. fine: a rounder point,
-- for a large one. Answers the shaft.
local function shard(parent, cf, height, width, color, material, o, fine)
	o = table.clone(o or {})
	local shaft = height * 0.68
	local main = part(parent, cf * CFrame.new(0, shaft / 2, 0), Vector3.new(width, shaft, width), color, material, o)
	part(parent, cf * CFrame.new(0, shaft / 2 - 0.05, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(width, shaft, width), color, material, o)
	o.class, o.shape = "WedgePart", nil
	local tall = height - shaft
	for i = 0, if fine then 7 else 3 do
		-- its upright side is in the axis, it falls outward
		local turn = cf * CFrame.Angles(0, i * PI / (if fine then 4 else 2), 0)
		local half = width / 2 * (if fine and i % 2 == 0 then 1.2 else 1)
		part(parent, turn * CFrame.new(0, shaft + tall / 2, half / 2) * CFrame.Angles(0, PI, 0), Vector3.new(width * (if fine then 0.24 else 0.32), tall, half), color, material, o)
	end
	return main
end

local function light(p, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = WorldLight.of(brightness)
	l.Range = range
	l.Shadows = false
	l.Parent = p
	return l
end

local function sparkles(p, color, rate, speed, life, size)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = p
	return e
end

-- w and h are in studs (scale units), so the sign shrinks with distance instead of piling up.
local function sign(adornee, text, offsetY, w, h, color, maxDist, name, subtitle)
	local g = Instance.new("BillboardGui")
	g.Name = name or "Sign"
	g.Adornee = adornee
	g.Size = UDim2.fromScale(w, h)
	g.StudsOffset = Vector3.new(0, offsetY, 0)
	g.LightInfluence = 0
	g.MaxDistance = maxDist or 200
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.Size = subtitle and UDim2.fromScale(1, 0.62) or UDim2.fromScale(1, 1)
	l.BackgroundColor3 = C(8, 10, 22)
	l.BackgroundTransparency = 0.35
	l.Text = text
	l.TextColor3 = color or C(255, 255, 255)
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.RichText = true
	l.TextStrokeTransparency = 0.4
	l.Parent = g
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = l
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.Parent = l
	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.Position = UDim2.fromScale(0, 0.62)
		sub.Size = UDim2.fromScale(1, 0.38)
		sub.BackgroundColor3 = C(8, 10, 22)
		sub.BackgroundTransparency = 0.35
		sub.Text = subtitle
		sub.TextColor3 = C(210, 216, 235)
		sub.Font = Enum.Font.GothamBold
		sub.TextScaled = true
		sub.Parent = g
	end
	g.Parent = adornee
	return g
end

local function prompt(parent, action, object, dist)
	local p = Instance.new("ProximityPrompt")
	p.Name = "Prompt"
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = dist or 14
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

-- For things whose parts belong together (joints, a prompt and what it opens): sent as a whole.
local function atomic(model)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
end

local function tag(inst, name, attrs)
	CollectionService:AddTag(inst, name)
	if attrs then
		for k, val in attrs do
			inst:SetAttribute(k, val)
		end
	end
end

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Anchor point for signs and prompts: tiny invisible part.
local function anchor(parent, cf, size, name)
	return part(parent, cf, size or Vector3.new(1, 1, 1), C(255, 255, 255), M.SmoothPlastic, { t = 1, deco = true, name = name })
end

-- Ring of blocks around cf's up axis (blocks lie tangent to the circle).
local function ring(parent, cf, radius, count, segLen, h, thick, color, material, o)
	local centre = cf.Position
	for i = 0, count - 1 do
		local a = i / count * TAU
		local p = (cf * CFrame.new(math.cos(a) * radius, 0, math.sin(a) * radius)).Position
		part(parent, CFrame.lookAt(p, centre), Vector3.new(segLen, h, thick), color, material, o)
	end
end

-- Arc of blocks in cf's XY plane from angle a0 to a1 (radians, 0 = +X).
local function arc(parent, cf, radius, a0, a1, n, size, color, material, o)
	for i = 0, n - 1 do
		local th = a0 + (a1 - a0) * (i + 0.5) / n
		part(parent, cf * CFrame.new(math.cos(th) * radius, math.sin(th) * radius, 0) * CFrame.Angles(0, 0, th + PI / 2), size, color, material, o)
	end
end

---------------------------------------------------------------- store models
-- The metal plate material the import tool makes for the plot pedestals; nil when it is not there.
local STORE_PLATE = "StorePlate"

local function storePlate()
	return if game:GetService("MaterialService"):FindFirstChild(STORE_PLATE) then STORE_PLATE else nil
end

-- Puts a clone of ServerStorage.StoreAssets.<path> with its pivot at cf; nil when it was not
-- imported (the caller then builds its own version). Solid ones carry their own Collider parts.
local function place(parent, cf, ...)
	local found = ServerStorage:FindFirstChild("StoreAssets")
	for _, name in { ... } do
		found = found and found:FindFirstChild(name)
	end
	if not found then
		return nil
	end
	rest()
	local inst = WorldLight.limit(found:Clone())
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	else
		inst.CFrame = cf
	end
	inst.Parent = parent
	return inst
end

local function eachOf(inst, class, fn)
	for _, d in inst:GetDescendants() do
		if d:IsA(class) then
			fn(d)
		end
	end
end

-- Calls put(x, z, i) at `count` random places on a planet that have `room` studs free round them by
-- isFree(x, z, room), at least `from` studs from its middle and `edge` from its edge. Of several free places
-- it takes the one farthest from those before it: pure chance leaves half a planet bare.
local CHOICE = 5
local function scatter(P, rand, count, from, edge, room, isFree, put)
	local placed, tries = {}, 0
	while #placed < count and tries < 4000 do
		local best, bestGap, found = nil, -1, 0
		while found < CHOICE and tries < 4000 do
			tries += 1
			local a = rand:NextNumber(0, math.pi * 2)
			local d = rand:NextNumber(from, P.landRadius - edge)
			local x, z = P.center.x + math.cos(a) * d, P.center.z + math.sin(a) * d
			if isFree(x, z, room) then
				found += 1
				local gap = math.huge
				for _, other in placed do
					gap = math.min(gap, (other[1] - x) ^ 2 + (other[2] - z) ^ 2)
				end
				if gap > bestGap then
					best, bestGap = { x, z }, gap
				end
			end
		end
		if best then
			table.insert(placed, best)
			put(best[1], best[2], #placed)
		end
	end
end

return {
	breathe = breathe,
	rest = rest,
	restNow = restNow,
	V = V,
	part = part,
	addEllipsoidCollider = addEllipsoidCollider,
	ball = ball,
	upCyl = upCyl,
	standing = standing,
	shard = shard,
	light = light,
	sparkles = sparkles,
	sign = sign,
	prompt = prompt,
	atomic = atomic,
	tag = tag,
	folder = folder,
	anchor = anchor,
	ring = ring,
	arc = arc,
	storePlate = storePlate,
	place = place,
	scatter = scatter,
	eachOf = eachOf,
}

-- Pictures of wings and guns: the game's own models in ViewportFrames. A long list asks for many at once, so
-- they are made one after the other, a few a frame, and a look that was built is copied, not built again.
-- WingVisuals is loaded late: it needs the flight, which needs the interface, which needs this. So is UiKit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunRules"))

local WingPicture = {}

export type Wing = { wingType: string, mutation: string?, stars: number? }
export type Props = { turning: boolean?, dark: boolean?, zoom: number?, slanted: boolean? }
type Picture = { view: ViewportFrame, kind: string, wing: Wing, props: Props, model: Model?, middle: Vector3, stop: (() -> ())? }

local SLANT = CFrame.Angles(0, 0, math.rad(35)) -- of the camera, for what lies on the diagonal
local A_FRAME = 2 -- pictures made in one frame
local KEPT = 24 -- looks kept for copying
local TURN = 0.8 -- radians a second

local pictures: { [ViewportFrame]: Picture } = {}
local queue: { Picture } = {}
local looks: { [string]: Model } = {}
local order: { string } = {} -- of the looks, the one used last at the end
local worker: RBXScriptConnection? = nil
local listening: { [string]: boolean } = {} -- to the arrivals of this kind

local function keyOf(kind: string, wing: Wing): string
	return table.concat({ kind, wing.wingType, wing.mutation or "normal", tostring(wing.stars or 0) }, "|")
end

local function forget(key: string)
	local at = table.find(order, key)
	if at then
		table.remove(order, at)
	end
	if looks[key] then
		looks[key]:Destroy()
		looks[key] = nil
	end
end

local queueUp: (Picture) -> ()

-- The look `fits` tells of was plain because its meshes were still loading: draw it again.
local function redraw(fits: (kind: string, wingType: string) -> boolean)
	for _, key in table.clone(order) do
		local parts = string.split(key, "|")
		if fits(parts[1], parts[2]) then
			forget(key)
		end
	end
	for _, picture in pictures do
		if fits(picture.kind, picture.wing.wingType) then
			queueUp(picture)
		end
	end
end

-- Listens, once, to the module that builds wings or guns: it tells whose meshes have arrived.
local function listen(kind: string, visuals: any)
	if listening[kind] or type(visuals.onArrived) ~= "function" then
		return
	end
	listening[kind] = true
	visuals.onArrived(function(arrived: string) -- a type of wings, or a gun, which several types have
		redraw(function(itsKind, wingType)
			return itsKind == kind and (if kind == "gun" then GunRules.gunOf(wingType) else wingType) == arrived
		end)
	end)
end

-- A model of this look that nobody else holds, or nil.
local function modelOf(kind: string, wing: Wing): Model?
	local key = keyOf(kind, wing)
	if not looks[key] then
		local ok, built = pcall(function()
			if kind == "gun" then
				local GunVisuals = require(script.Parent.GunVisuals) :: any
				listen(kind, GunVisuals)
				return GunVisuals.build(wing.wingType, wing.mutation or "normal", wing.stars or 0)
			end
			local WingVisuals = require(script.Parent.WingVisuals) :: any
			listen(kind, WingVisuals)
			return WingVisuals.build(wing.wingType, wing.mutation or "normal", wing.stars or 0)
		end)
		if not ok or not built then
			return nil
		end
		-- a copy: whoever built it goes on moving what it built until that is destroyed
		looks[key] = built:Clone()
		built:Destroy()
		table.insert(order, key)
		if #order > KEPT then
			forget(order[1])
		end
	else
		table.remove(order, table.find(order, key))
		table.insert(order, key)
		if kind == "gun" then -- a copy can be plain still, with its meshes given up: ask for those that lack
			pcall(function()
				require(script.Parent.GunVisuals).preload({ GunRules.gunOf(wing.wingType) })
			end)
		end
	end
	return looks[key]:Clone()
end

-- The box round what is seen of a model that stands at the origin in its own size.
function WingPicture.seen(model: Model): (CFrame, Vector3)
	local size = model:GetAttribute("SeenSize")
	if size then -- wings with bones: their parts are larger than what is seen (WingRig.box)
		return CFrame.new(model:GetAttribute("SeenAt") :: Vector3), size :: Vector3
	end
	return model:GetBoundingBox()
end

-- How wide and high a model is for a camera that is turned like `eye`, and the middle of that; nil without parts.
local function outlineOf(model: Model, eye: CFrame): { wide: number, high: number, middle: Vector3 }?
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local at, half = eye:ToObjectSpace(part.CFrame), part.Size / 2
			local x, y, z = at.XVector * half.X, at.YVector * half.Y, at.ZVector * half.Z
			local reach = Vector3.new(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z))
			low, high = low:Min(at.Position - reach), high:Max(at.Position + reach)
		end
	end
	if low.X > high.X then
		return nil
	end
	return { wide = high.X - low.X, high = high.Y - low.Y, middle = eye * ((low + high) / 2) }
end

-- Looks at the model from its broad side, so that it fills the frame, whatever shape that is given later.
local function frame(picture: Picture, model: Model)
	local view, zoom = picture.view, picture.props.zoom or 1
	local box, size = WingPicture.seen(model)
	picture.middle = box.Position
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local axes = {
		{ extent = size.X, dir = box.RightVector },
		{ extent = size.Y, dir = box.UpVector },
		{ extent = size.Z, dir = -box.LookVector },
	}
	local thin = 3
	for i, axis in axes do
		if axis.extent < axes[thin].extent * 0.9 then
			thin = i
		end
	end
	if picture.props.turning then
		thin = 3 -- it turns about its upright axis: seen from the front at first
	end
	local depth = table.remove(axes, thin) :: any
	local up = if thin == 2 then axes[2] else axes[if thin == 1 then 1 else 2]
	local across = if up == axes[1] then axes[2] else axes[1]
	local slanted = picture.props.slanted or (picture.kind == "model" and up.extent > across.extent) -- a pickaxe lies on the diagonal
	local outline = if picture.props.slanted then outlineOf(model, CFrame.lookAt(box.Position + depth.dir, box.Position, up.dir) * SLANT) else nil
	local wide = across.extent
	if picture.props.turning then
		wide = math.sqrt(size.X ^ 2 + size.Z ^ 2)
	end
	local function fit()
		local shown = view.AbsoluteSize
		local aspect = if shown.X > 0 and shown.Y > 0 then shown.X / shown.Y else 1
		local half = math.max(up.extent, (if slanted then up.extent else wide) / aspect, 0.5) / 2 / zoom
		local middle = box.Position
		if outline then
			half, middle = math.max(outline.high, outline.wide / aspect, 0.5) / 2 / zoom, outline.middle
		end
		local near = if picture.props.turning then wide else depth.extent -- its broad side comes round to the front
		local distance = half / math.tan(math.rad(15)) + near / 2
		local look = CFrame.lookAt(middle + depth.dir * distance, middle, up.dir)
		camera.CFrame = if slanted then look * SLANT else look
	end
	local connection = view:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	camera.Parent = view
	view.CurrentCamera = camera
	return function()
		connection:Disconnect()
		camera:Destroy()
	end
end

local function turn(picture: Picture): () -> ()
	local angle = 0
	return require(script.Parent.UiKit).animate(picture.view, function(dt: number)
		local model = picture.model
		if model then
			angle += dt * TURN
			model:PivotTo(CFrame.new(picture.middle) * CFrame.Angles(0, angle, 0) * CFrame.new(-picture.middle))
		end
	end, true)
end

local function make(picture: Picture, given: Model?)
	local model = given or modelOf(picture.kind, picture.wing)
	if not model then
		return
	end
	if picture.stop then
		picture.stop()
	end
	if picture.model then
		picture.model:Destroy()
	end
	if model.PrimaryPart then
		model.PrimaryPart.Anchored = true
	end
	model:PivotTo(CFrame.new())
	model.Parent = picture.view
	picture.model = model
	local release = frame(picture, model)
	local turning = if picture.props.turning then turn(picture) else nil
	picture.stop = function()
		release()
		if turning then
			turning()
		end
	end
	picture.view:SetAttribute("Ready", true)
end

local function work()
	local made = 0
	while made < A_FRAME and #queue > 0 do
		local picture = table.remove(queue, 1) :: Picture
		if pictures[picture.view] then
			make(picture)
			made += 1
		end
	end
	if #queue == 0 and worker then
		worker:Disconnect()
		worker = nil
	end
end

function queueUp(picture: Picture)
	if not table.find(queue, picture) then
		table.insert(queue, picture)
	end
	if not worker then
		worker = RunService.Heartbeat:Connect(work)
	end
end

local function add(parent: GuiObject, kind: string, wing: Wing, props: Props?, given: Model?): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "Model"
	view.BackgroundTransparency = 1
	view.BorderSizePixel = 0
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.fromRGB(200, 200, 220)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(-1, -1, -1)
	local own: Props = props or {}
	if own.dark then
		view.ImageColor3 = Color3.new(0, 0, 0)
		view.ImageTransparency = 0.45
	end
	local picture: Picture = { view = view, kind = kind, wing = table.clone(wing), props = own, middle = Vector3.zero }
	pictures[view] = picture
	view.Destroying:Connect(function()
		pictures[view] = nil
		if picture.stop then
			picture.stop()
			picture.stop = nil
		end
	end)
	view.Parent = parent
	if given then
		make(picture, given)
	else
		queueUp(picture)
	end
	return view
end

-- A picture of these wings, filling `parent`. It is empty for some frames; attribute Ready tells when it is there.
-- turning: slowly about the upright axis (for one large picture). dark: only its shape. zoom: 1 fills the frame.
-- slanted: on the diagonal, as what is taller than wide is anyway, and as large as its outline lets it be.
function WingPicture.wing(parent: GuiObject, wing: Wing, props: Props?): ViewportFrame
	return add(parent, "wing", wing, props)
end

-- The gun these wings become in a fight.
function WingPicture.gun(parent: GuiObject, wing: Wing): ViewportFrame
	return add(parent, "gun", wing, nil)
end

-- Any other model, such as a pickaxe. It is taken over and shows at once.
function WingPicture.model(parent: GuiObject, model: Model, props: Props?): ViewportFrame
	return add(parent, "model", { wingType = "" }, props, model)
end

return WingPicture

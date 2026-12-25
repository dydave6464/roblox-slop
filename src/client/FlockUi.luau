-- Flying together, as the player sees it: a soft ring of light between them and each one beside them, and
-- "Together +20 %" at the Boost button. The server (Flock) says who and how much.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FlightController = require(script.Parent.FlightController)
local Remotes = require(script.Parent.Remotes)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)

local FADE = 0.7 -- seconds until a ring is there, or gone
local LIGHT = 0.45 -- how much of the light is seen
local COLOR = Color3.fromRGB(150, 225, 255)
local ROUND = 0.5 -- of the distance: how far each half of the ring swings out

type Ring = { userId: number, on: boolean, seen: number, mine: Attachment, theirs: Attachment, halves: { Beam } }

local FlockUi = {}

local rings: { Ring } = {}
local level = 0
local anchor: Part? = nil -- carries the attachments; the characters stay as they are
local stepping: RBXScriptConnection? = nil
local holder: Frame = nil :: any
local drawn = ""

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function attachment(name: string): Attachment
	if not anchor then
		local part = Instance.new("Part")
		part.Name = "FlockLight"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.Transparency = 1
		part.Size = Vector3.one
		part.CFrame = CFrame.new()
		part.Parent = workspace
		anchor = part
	end
	local made = Instance.new("Attachment")
	made.Name = name
	made.Parent = anchor
	return made
end

local function newRing(userId: number): Ring
	local ring: Ring = { userId = userId, on = true, seen = 0, mine = attachment("Mine"), theirs = attachment("Theirs"), halves = {} }
	for i = 1, 2 do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = ring.mine, ring.theirs
		beam.Width0, beam.Width1 = 1.6, 1.6
		beam.Color = ColorSequence.new(COLOR)
		beam.Transparency = NumberSequence.new(1)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Segments = 16
		beam.Parent = ring.mine
		ring.halves[i] = beam
	end
	return ring
end

-- Both halves leave the player to opposite sides and meet at the other one.
local function place(ring: Ring, here: Vector3, there: Vector3)
	local way = there - here
	local side = way:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.1 then side.Unit else Vector3.xAxis
	local across = (side + side:Cross(way.Unit)).Unit -- leaning, so that it is a ring from behind too
	ring.mine.CFrame = CFrame.fromMatrix(here, across, way.Unit)
	ring.theirs.CFrame = CFrame.fromMatrix(there, -across, way.Unit)
	for i, beam in ring.halves do
		local swing = way.Magnitude * ROUND * (if i == 1 then 1 else -1)
		beam.CurveSize0, beam.CurveSize1 = swing, swing
	end
end

local function step(dt: number)
	local mine = rootOf(Players.LocalPlayer)
	for i = #rings, 1, -1 do
		local ring = rings[i]
		local theirs = rootOf(Players:GetPlayerByUserId(ring.userId))
		local apart = if mine and theirs then (theirs.Position - mine.Position).Magnitude else 0
		if apart > 1 then
			place(ring, (mine :: BasePart).Position, (theirs :: BasePart).Position)
		else
			ring.seen = 0
		end
		ring.seen = math.clamp(ring.seen + (if ring.on and apart > 1 then dt else -dt) / FADE, 0, 1)
		for _, beam in ring.halves do
			beam.Transparency = NumberSequence.new(1 - LIGHT * ring.seen)
		end
		if not ring.on and ring.seen == 0 then
			ring.mine:Destroy()
			ring.theirs:Destroy()
			table.remove(rings, i)
		end
	end
	if #rings == 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function drawTag()
	local at = Ui.box("flock")
	local phone = Ui.view().kind == "phone"
	local text = `Together +{math.floor(level * 100 + 0.5)} %`
	local key = if at and level > 0 then `{text} {at.x} {at.y} {phone}` else ""
	if key == drawn then
		return
	end
	drawn = key
	holder:ClearAllChildren()
	if at and level > 0 then
		UiKit.tag(holder, text, "blue", {
			size = if phone then 16 else 19, height = at.h, anchor = Vector2.new(1, 0),
			position = UDim2.fromOffset(at.x + at.w, at.y),
		})
	end
end

local function changed(newLevel: any, userIds: any)
	if type(newLevel) ~= "number" or type(userIds) ~= "table" then
		return
	end
	level = newLevel
	FlightController.setFlock(level)
	local on = {}
	for _, ring in rings do
		ring.on = table.find(userIds, ring.userId) ~= nil
		on[ring.userId] = true
	end
	for _, userId in userIds do
		if not on[userId] then
			table.insert(rings, newRing(userId))
		end
	end
	if #rings > 0 and not stepping then
		stepping = RunService.RenderStepped:Connect(step)
	end
	Ui.setState({ flock = level > 0 })
	drawTag()
end

function FlockUi.start()
	holder = Instance.new("Frame") -- not the root itself: that has the UIScale, which clearing would destroy
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = (Ui.layer("FlockTag", 2))
	Ui.onLayout(drawTag)
	Remotes.event("Flock").OnClientEvent:Connect(changed)
end

return FlockUi

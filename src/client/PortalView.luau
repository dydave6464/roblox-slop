-- How the portals look to this player: open (bright and moving), unknown (dark, "Fly there first"),
-- locked (dim, with the price) or coming soon (as World built it). The server decides and sends the
-- states (PortalState). Gates and portals stream in and out as whole models, each with a part tagged
-- Portal in the middle of its disc.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)
local Explore = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Explore"))

local FACES = { Disc = true, Portal = true } -- the names World and the store gate use
local DARK = Color3.fromRGB(20, 24, 40)
local CLOSED = { unknown = 0.92, locked = 0.65 } -- how far the disc's colour goes to DARK
local CLOSED_TRANSPARENCY = 0.35
local CLOSED_PICTURE = 0.9
local LINE = 0.275 -- of a gate sign's height, under the name
local PULSE = 0.09
local PULSE_SPEED = 1.6 -- radians per second
local PICTURE_SPEED = 1.2 -- studs per second

local PortalView = {}

local states: { [string]: string } = {}
local reached: { [string]: boolean } = {}
-- marker -> the moving pieces of an open disc, each with its own transparency
local shown: { [Instance]: { [Instance]: number } } = {}

-- What World gave a piece: written on the piece itself, because a model that streams in again can be
-- the same one, already changed, and a table here would not know it any more.
local function original(inst: any)
	local transparency = inst:GetAttribute("OwnTransparency")
	if transparency == nil then
		transparency = inst.Transparency
		inst:SetAttribute("OwnTransparency", transparency)
		if inst:IsA("BasePart") then
			inst:SetAttribute("OwnColor", inst.Color)
			inst:SetAttribute("OwnMaterial", inst.Material.Name)
		end
	end
	return transparency, inst:GetAttribute("OwnColor"), inst:GetAttribute("OwnMaterial")
end

local function draw(marker: Instance)
	local placeId = marker:GetAttribute("PlaceId")
	local gate = marker:FindFirstAncestorOfClass("Model")
	local state = if placeId == "station" then "open" else states[placeId :: string]
	shown[marker] = {}
	if not gate or not state or state == "soon" then
		return
	end
	local open = state == "open"
	for _, d: any in gate:GetDescendants() do
		if d:IsA("BasePart") and FACES[d.Name] then
			local transparency, color, material = original(d)
			if transparency < 1 then -- the store gate keeps an invisible Portal
				d.Color = if open then color else color:Lerp(DARK, CLOSED[state])
				d.Material = if open then (Enum.Material :: any)[material] else Enum.Material.SmoothPlastic
				d.Transparency = if open then transparency else CLOSED_TRANSPARENCY
				shown[marker][d] = if open then transparency else nil
			end
		elseif d:IsA("Texture") and FACES[d.Parent.Name] then
			local transparency = original(d)
			d.Transparency = if open then transparency else CLOSED_PICTURE
			shown[marker][d] = if open then transparency else nil
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = open and not GuiService.ReducedMotionEnabled
		elseif d:IsA("Light") then
			d.Enabled = open
		elseif d:IsA("ProximityPrompt") then
			d.Enabled = state == "locked" -- it sells the planet
		elseif d:IsA("TextLabel") and d.Name == "Subtitle" then
			d.Text = Explore.portalSign(placeId, state, reached[placeId :: string])
			if placeId ~= "station" then
				d.Size = UDim2.fromScale(1, if string.find(d.Text, "\n") then 2 * LINE else LINE)
			end
		end
	end
end

local function drawAll()
	for marker in shown do
		draw(marker)
	end
end

local function animate(dt: number)
	local still = GuiService.ReducedMotionEnabled
	local pulse = if still then 0 else PULSE * math.sin(os.clock() * PULSE_SPEED)
	for _, pieces in shown do
		for piece: any, transparency in pieces do
			if piece:IsA("Texture") then
				if not still then
					piece.OffsetStudsV = (piece.OffsetStudsV + dt * PICTURE_SPEED) % piece.StudsPerTileV
				end
			else
				piece.Transparency = transparency + pulse
			end
		end
	end
end

function PortalView.start()
	CollectionService:GetInstanceAddedSignal("Portal"):Connect(function(marker)
		shown[marker] = {}
		task.defer(function() -- the rest of the model comes in the same step
			if shown[marker] then
				draw(marker)
			end
		end)
	end)
	CollectionService:GetInstanceRemovedSignal("Portal"):Connect(function(marker)
		shown[marker] = nil
	end)
	for _, marker in CollectionService:GetTagged("Portal") do
		draw(marker)
	end
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(drawAll)
	RunService.Heartbeat:Connect(animate)
	Remotes.event("PortalState").OnClientEvent:Connect(function(new, places)
		if type(new) == "table" then
			states = new
			reached = if type(places) == "table" then places else {}
			drawAll()
		end
	end)
end

return PortalView

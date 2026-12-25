-- The small finds as this player sees them: slow movement near the camera (none under
-- ReducedMotion), chests they have opened go dark, the beacon that calls them back is lit.
-- Finds stream in and out at any time; each is taken up once all its parts are here.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local WorldLight = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldLight"))

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)

local FindFx = {}

local MOVE_RANGE = 700 -- studs from the camera
local CHECK_INTERVAL = 0.5
-- radians a second about the find's own axis
local TURN = {
	drift_chest = { axis = Vector3.yAxis, speed = 0.12 },
	lost_beacon = { axis = Vector3.yAxis, speed = 0.18 },
	slipstream_ring = { axis = -Vector3.zAxis, speed = 0.3 },
}
-- A chest sways: studs up and down, radians to the sides, and how fast (radians a second).
local SWAY_RISE, SWAY_TILT, SWAY_SPEED = 0.7, 0.07, 0.6
local OPENING = 0.8 -- seconds in which a lid swings open
local LID_ANGLE = math.rad(105) -- how far
local LIT = Color3.fromRGB(60, 255, 215)
local EMPTY = Color3.fromRGB(126, 92, 52) -- dull brass; as Metal it would only mirror the black sky

local player = Players.LocalPlayer
local shown = {} -- model -> { kind, id, base, moving, offsets, saved, state }
local pending = {} -- model -> true, not complete yet
local opened = {} -- findId -> true: this player's empty chests
local justOpened: string? = nil -- the chest whose lid swings open now
local near = {} -- the entries that move at the moment
local still = false -- everything has been put back for ReducedMotion

---------------------------------------------------------------- state: "empty", "lit" or nil
local function wantedState(entry): string?
	if entry.kind == "drift_chest" and opened[entry.id] then
		return "empty"
	elseif entry.kind == "lost_beacon" and player:GetAttribute("LitBeacon") == entry.id then
		return "lit"
	end
	return nil
end

local function change(entry, instance: Instance, property: string, value: any)
	local saved = entry.saved[instance]
	if not saved then
		saved = {}
		entry.saved[instance] = saved
	end
	if saved[property] == nil then
		saved[property] = (instance :: any)[property]
	end
	(instance :: any)[property] = value
end

local function restore(entry)
	for instance, properties in entry.saved do
		for property, value in properties do
			(instance :: any)[property] = value
		end
	end
	entry.saved = {}
	entry.state = nil
end

local function applyState(model: Model, entry)
	local state = wantedState(entry)
	if state == entry.state then
		return
	end
	restore(entry)
	entry.state = state
	if not state then
		return
	end
	if state == "empty" and justOpened == entry.id then
		entry.openedAt = os.clock() -- otherwise it was open when it came into sight
	end
	local color = if state == "lit" then LIT else EMPTY
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Glow" then
			change(entry, d, "Color", color)
			change(entry, d, "Material", if state == "lit" then Enum.Material.Neon else Enum.Material.Slate)
		elseif d:IsA("PointLight") then
			if state == "lit" then
				change(entry, d, "Color", color)
				change(entry, d, "Brightness", WorldLight.MAX)
				change(entry, d, "Range", 60)
			else
				change(entry, d, "Enabled", false)
			end
		elseif d:IsA("Beam") and state == "lit" then
			change(entry, d, "Color", ColorSequence.new(color))
			change(entry, d, "Enabled", true)
		elseif d:IsA("ProximityPrompt") then
			change(entry, d, "Enabled", false) -- on this client only; for the others it still works
		end
	end
end

local function refreshStates()
	for model, entry in shown do
		applyState(model, entry)
	end
end

---------------------------------------------------------------- models that come and go
-- True once the model is complete and taken up.
local function takeUp(model: Model): boolean
	local base = model:GetAttribute("Base")
	local wanted = model:GetAttribute("Parts")
	if typeof(base) ~= "CFrame" or type(wanted) ~= "number" then
		return false
	end
	local parts, moving, offsets, swaying, swayingParts = 0, {}, {}, {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			local offset = d:GetAttribute("Moves")
			if typeof(offset) == "CFrame" then
				table.insert(moving, d)
				table.insert(offsets, offset)
			end
			local shut = d:GetAttribute("Sways")
			if typeof(shut) == "CFrame" then
				table.insert(swayingParts, d)
				table.insert(swaying, { shut = shut, lid = d:GetAttribute("Lid") == true })
			end
		end
	end
	if parts < wanted then
		return false
	end
	local entry = { hinge = model:GetAttribute("Hinge"), kind = model.Name, id = model:GetAttribute("FindId"), base = base, moving = moving, offsets = offsets, swaying = swaying, swayingParts = swayingParts, openedAt = -OPENING, saved = {}, state = nil }
	shown[model] = entry
	applyState(model, entry)
	return true
end

local function added(model: Instance)
	if model:IsA("Model") and model:IsDescendantOf(workspace) and not shown[model] and not takeUp(model) then
		pending[model] = true
	end
end

local function removed(model: Instance)
	-- a model that streams out may come back as the same instance
	local entry = shown[model]
	if entry then
		restore(entry)
	end
	shown[model] = nil
	pending[model] = nil
end

---------------------------------------------------------------- movement
-- How the lid moves for this player: 0 shut to 1 open.
local function openShare(entry): number
	if entry.state ~= "empty" then
		return 0
	elseif GuiService.ReducedMotionEnabled then
		return 1
	end
	local t = math.clamp((os.clock() - entry.openedAt) / OPENING, 0, 1)
	return 1 - (1 - t) ^ 3
end

-- `clock` nil: at rest.
local function sway(entry, clock: number?)
	local offset = CFrame.identity
	if clock then
		local t = clock * SWAY_SPEED + entry.base.X -- not all of them in step
		offset = CFrame.new(0, SWAY_RISE * math.sin(t), 0) * CFrame.Angles(SWAY_TILT * math.sin(t * 0.73), 0, SWAY_TILT * math.sin(t * 0.51))
	end
	local at, share = entry.base * offset, openShare(entry)
	-- one turn for the whole lid, so that its parts stay together
	local lidAt = if share > 0 then at * entry.hinge * CFrame.Angles(share * LID_ANGLE, 0, 0) * entry.hinge:Inverse() else at
	local cframes = table.create(#entry.swaying)
	for i, item in entry.swaying do
		cframes[i] = (if item.lid then lidAt else at) * item.shut
	end
	workspace:BulkMoveTo(entry.swayingParts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

local function place(entry, angle: number)
	local turned = entry.base * CFrame.fromAxisAngle(TURN[entry.kind].axis, angle)
	local cframes = table.create(#entry.offsets)
	for i, offset in entry.offsets do
		cframes[i] = turned * offset
	end
	workspace:BulkMoveTo(entry.moving, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

local function findNear()
	near = {}
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, entry in shown do
		if TURN[entry.kind] and #entry.moving > 0 and (entry.base.Position - eye).Magnitude <= MOVE_RANGE then
			table.insert(near, entry)
		end
	end
end

local function step()
	if GuiService.ReducedMotionEnabled then
		if not still then
			still = true
			for _, entry in shown do
				if TURN[entry.kind] and #entry.moving > 0 then
					place(entry, 0)
				end
			end
		end
		for _, entry in near do
			local share = if #entry.swaying > 0 then openShare(entry) else nil
			if share and share ~= entry.stillShare then -- once, and when it was opened
				entry.stillShare = share
				sway(entry)
			end
		end
		return
	end
	still = false
	-- the shared clock, so that every client sees the same angle
	local now = workspace:GetServerTimeNow() % 86400
	for _, entry in near do
		place(entry, now * TURN[entry.kind].speed)
		if #entry.swaying > 0 then
			entry.stillShare = nil
			sway(entry, now)
		end
	end
end

---------------------------------------------------------------- start
function FindFx.start()
	CollectionService:GetInstanceAddedSignal("Find"):Connect(added)
	CollectionService:GetInstanceRemovedSignal("Find"):Connect(removed)
	for _, model in CollectionService:GetTagged("Find") do
		added(model)
	end

	player:GetAttributeChangedSignal("LitBeacon"):Connect(function()
		if player:GetAttribute("LitBeacon") then
			Sounds.play("beacon_light")
		end
		refreshStates()
	end)
	task.spawn(function()
		-- `first` is false when the server only reminds that this chest is empty
		Remotes.event("FindOpened").OnClientEvent:Connect(function(id, first)
			if type(id) ~= "string" then
				return
			end
			opened[id] = true
			if first then
				Sounds.play("drift_chest_open")
				justOpened = id
			end
			refreshStates()
			justOpened = nil
		end)
		-- what was opened before leaving and coming back
		Remotes.event("FindsOpened").OnClientEvent:Connect(function(ids)
			if type(ids) ~= "table" then
				return
			end
			for _, id in ids do
				opened[id] = true
			end
			refreshStates()
		end)
		-- the only boost is that of a ring
		Remotes.event("Boost").OnClientEvent:Connect(function()
			Sounds.play("slipstream_whoosh")
		end)
	end)

	task.spawn(function()
		while true do
			for model in pending do
				if takeUp(model) then
					pending[model] = nil
				end
			end
			findNear()
			task.wait(CHECK_INTERVAL)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return FindFx

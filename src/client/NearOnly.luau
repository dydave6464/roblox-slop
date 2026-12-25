-- The lights and the sparks of the wide lands (tagged NearOnly by RegionBuilder) burn only near the camera: a region
-- far off that is still loaded costs nothing but its parts.
local CollectionService = game:GetService("CollectionService")

local TAG = "NearOnly"
local ON, OFF = 330, 380 -- studs from the camera; between the two it stays as it is
local LOOK = 0.7 -- seconds

local NearOnly = {}

local known: { [Instance]: Vector3 } = {} -- where each of them is; they stand still, or near enough

local function add(inst: Instance)
	local holder = inst.Parent
	if holder and holder:IsA("Attachment") then
		known[inst] = holder.WorldPosition
	elseif holder and holder:IsA("BasePart") then
		known[inst] = holder.Position
	end
end

function NearOnly.look(eye: Vector3)
	for inst, at in known do
		local away = (at - eye).Magnitude
		local one = inst :: any
		if one.Enabled then
			one.Enabled = away < OFF
		elseif away < ON then
			one.Enabled = true
		end
	end
end

function NearOnly.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
		known[inst] = nil
	end)
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end
	task.spawn(function()
		while true do
			local camera = workspace.CurrentCamera
			if camera then
				NearOnly.look(camera.CFrame.Position)
			end
			task.wait(LOOK)
		end
	end)
end

return NearOnly

-- Poses made by code, on every character this client sees: the mining swing, the hold of the gun, the
-- roll. Each of them owns a layer and says which Transform it wants at which joint; one shared step
-- writes them after the Animator (PreSimulation comes after it and before the joints move), and the
-- higher priority wins where weights meet. A joint is a Motor6D or, on avatars with the upgraded
-- joints, an AnimationConstraint; both have a Transform, which is not replicated.
--
-- Priorities: mining 10, gun 20, roll 30.
--
-- A layer ends when its character leaves the world (streaming too), dies or loses one of the joints of
-- an R15: `layer.gone` is true then, setting it does nothing, and Joints.layer gives a new one as soon
-- as the character is whole again.
local RunService = game:GetService("RunService")

local Joints = {}

local NAMES = {
	Root = true, Waist = true, Neck = true,
	LeftShoulder = true, LeftElbow = true, LeftWrist = true,
	RightShoulder = true, RightElbow = true, RightWrist = true,
	LeftHip = true, LeftKnee = true, LeftAnkle = true,
	RightHip = true, RightKnee = true, RightAnkle = true,
}
-- without these it is not the rig we expect, or it is still streaming in
local REQUIRED = {
	"Root", "Waist", "LeftShoulder", "LeftElbow", "RightShoulder", "RightElbow", "LeftHip", "LeftKnee", "RightHip", "RightKnee",
}

type Want = { transform: CFrame, weight: number }
-- base: what the animation wants; written: what stands in the joint because of us, nil if nothing does
type Joint = { instance: any, base: CFrame, written: CFrame? }
type Rig = { character: Model, joints: { [string]: Joint }, layers: { any }, connections: { RBXScriptConnection }, changed: boolean }

local rigs: { [Model]: Rig } = {}
local befores: { [any]: { run: (number) -> (), warned: boolean } } = {}
local connection: RBXScriptConnection? = nil

local Layer = {}
Layer.__index = Layer
export type Layer = typeof(setmetatable({} :: { name: string, priority: number, gone: boolean, rig: Rig, wants: { [string]: Want } }, Layer))

local function isJoint(d: Instance): boolean
	return NAMES[d.Name] == true and (d:IsA("Motor6D") or d:IsA("AnimationConstraint"))
end

-- The joints of a complete, living R15 character in the world, else nil.
local function findJoints(character: Model): { [string]: any }?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.RigType ~= Enum.HumanoidRigType.R15 or not character:IsDescendantOf(workspace) then
		return nil
	end
	local found = {}
	for _, d in character:GetDescendants() do
		if isJoint(d) and not found[d.Name] then
			found[d.Name] = d
		end
	end
	for _, name in REQUIRED do
		if not found[name] then
			return nil
		end
	end
	return found
end

-- What the animation wants of a joint. The Animator does not write every joint in every frame (far away
-- it is throttled): a value that is still our own says that the animation's last one holds.
local function animated(joint: Joint): CFrame
	local now = joint.instance.Transform
	if joint.written == nil or now ~= joint.written then
		joint.base = now
		joint.written = nil
	end
	return joint.base
end

-- Also when it is out of the world: a joint that streamed out can come back as it was left.
local function letGo(joint: Joint)
	if joint.written ~= nil then
		joint.instance.Transform = animated(joint)
		joint.written = nil
	end
end

local step: (number) -> ()

local function updateConnection()
	local needed = next(rigs) ~= nil or next(befores) ~= nil
	if needed and not connection then
		connection = RunService.PreSimulation:Connect(step)
	elseif not needed and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Ends everything on a character.
local function release(rig: Rig)
	if rigs[rig.character] ~= rig then
		return
	end
	rigs[rig.character] = nil
	for _, c in rig.connections do
		c:Disconnect()
	end
	for _, layer in rig.layers do
		layer.gone = true
		table.clear(layer.wants)
	end
	table.clear(rig.layers)
	for _, joint in rig.joints do
		letGo(joint)
	end
	updateConnection()
end

-- Joints came or went (a new body, a death): the old ones are let go, the layers go on with the new.
local function refresh(rig: Rig): boolean
	rig.changed = false
	local found = findJoints(rig.character)
	if not found then
		release(rig)
		return false
	end
	for name, joint in rig.joints do
		if found[name] ~= joint.instance then
			letGo(joint)
			rig.joints[name] = nil
		end
	end
	for name, instance in found do
		if not rig.joints[name] then
			rig.joints[name] = { instance = instance, base = instance.Transform }
		end
	end
	return true
end

local function write(rig: Rig)
	for name, joint in rig.joints do
		local wanted: CFrame? = nil
		for _, layer in rig.layers do -- the highest priority last
			local want = layer.wants[name]
			if want and want.weight > 0 then
				local below = wanted or animated(joint)
				wanted = if want.weight >= 1 then want.transform else below:Lerp(want.transform, want.weight)
			end
		end
		if wanted then
			animated(joint) -- also under a layer that hides it: this is what comes back afterwards
			joint.instance.Transform = wanted
			joint.written = joint.instance.Transform
		else
			letGo(joint)
		end
	end
end

step = function(dt: number)
	for _, before in table.clone(befores) do
		local ok, err = pcall(before.run, dt)
		if not ok and not before.warned then
			before.warned = true
			warn("Joints: a pose failed: " .. tostring(err))
		end
	end
	for _, rig in table.clone(rigs) do
		if not rig.changed or refresh(rig) then
			write(rig)
		end
	end
end

local function rigOf(character: Model): Rig?
	local rig = rigs[character]
	if rig then
		if rig.changed and not refresh(rig) then
			return nil
		end
		return rig
	end
	local found = findJoints(character)
	if not found then
		return nil
	end
	local new: Rig = { character = character, joints = {}, layers = {}, connections = {}, changed = false }
	for name, instance in found do
		new.joints[name] = { instance = instance, base = instance.Transform }
	end
	local function changed(d: Instance)
		if isJoint(d) then
			new.changed = true
		end
	end
	new.connections = {
		character.DescendantAdded:Connect(changed),
		character.DescendantRemoving:Connect(changed),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(workspace) then
				release(new)
			end
		end),
		character.Destroying:Connect(function()
			release(new)
		end),
	}
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(new.connections, humanoid.Died:Connect(function()
			release(new)
		end))
	end
	rigs[character] = new
	updateConnection()
	return new
end

---------------------------------------------------------------- what the poses use
-- The layer `name` of a character, made at the first call. nil without the joints of an R15.
function Joints.layer(character: Model, name: string, priority: number): Layer?
	local rig = rigOf(character)
	if not rig then
		return nil
	end
	for _, layer in rig.layers do
		if layer.name == name then
			return layer
		end
	end
	local layer = setmetatable({ name = name, priority = priority, gone = false, rig = rig, wants = {} }, Layer)
	table.insert(rig.layers, layer)
	table.sort(rig.layers, function(a, b)
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.name < b.name
	end)
	return layer
end

-- The Transform a joint is to have, blended over the animation and the lower layers by `weight` (0 to
-- 1; at 1 nothing of them shows). It holds until it is set again or cleared.
function Layer.set(self: Layer, jointName: string, transform: CFrame, weight: number)
	if self.gone or weight ~= weight then
		return
	end
	local want = self.wants[jointName]
	if want then
		want.transform, want.weight = transform, math.clamp(weight, 0, 1)
	else
		self.wants[jointName] = { transform = transform, weight = math.clamp(weight, 0, 1) }
	end
end

-- Lets go of one joint, or of all.
function Layer.clear(self: Layer, jointName: string?)
	if jointName then
		self.wants[jointName] = nil
	else
		table.clear(self.wants)
	end
end

function Layer.remove(self: Layer)
	if self.gone then
		return
	end
	local rig = self.rig
	self.gone = true
	table.clear(self.wants)
	local index = table.find(rig.layers, self)
	if index then
		table.remove(rig.layers, index)
	end
	if #rig.layers == 0 then
		release(rig)
	end
end

---------------------------------------------------------------- for poses that follow the animation
-- Runs fn(dt) in every frame between the Animator and the writing of the joints, the moment to work
-- out a pose. Answers the function that ends it.
function Joints.beforeStep(fn: (number) -> ()): () -> ()
	local key = {}
	befores[key] = { run = fn, warned = false }
	updateConnection()
	return function()
		befores[key] = nil
		updateConnection()
	end
end

-- Where a joint sits in its two parts (child = parent * C0 * Transform * C1:Inverse()), and the
-- Transform the animation gives it now. Only for characters that have a layer; nil if there is no such joint.
function Joints.frames(character: Model, jointName: string): (CFrame?, CFrame?, CFrame?)
	local rig = rigs[character]
	local joint = rig and rig.joints[jointName]
	if not joint then
		return nil, nil, nil
	end
	local instance = joint.instance
	if instance:IsA("Motor6D") then
		return instance.C0, instance.C1, animated(joint)
	end
	local a0, a1 = instance.Attachment0, instance.Attachment1
	if not a0 or not a1 then
		return nil, nil, nil
	end
	return a0.CFrame, a1.CFrame, animated(joint)
end

return Joints

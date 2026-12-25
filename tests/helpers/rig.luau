-- Fake characters for the modules that pose them: instances with attributes, signals and a parent,
-- and an R15 body with Motor6D or AnimationConstraint joints that can be laid out in space.
local roblox = require("@lune/roblox")

local V, CF = roblox.Vector3, roblox.CFrame

local Rig = {}

function Rig.signal()
	local s = { handlers = {}, live = 0 }
	function s.Connect(_, f)
		local connection = {}
		s.handlers[connection] = f
		s.live += 1
		function connection.Disconnect()
			if s.handlers[connection] then
				s.handlers[connection] = nil
				s.live -= 1
			end
		end
		return connection
	end
	function s.Fire(...)
		for _, f in table.clone(s.handlers) do
			f(...)
		end
	end
	return s
end

local PARTS = { Part = true, MeshPart = true }
local EVENTS = { ChildAdded = true, ChildRemoved = true, DescendantAdded = true, DescendantRemoving = true, AncestryChanged = true, Destroying = true, Died = true }

local methods = {}
function methods.IsA(self, class)
	return self.ClassName == class or (class == "BasePart" and PARTS[self.ClassName] == true)
end
function methods.GetChildren(self)
	return table.clone(self.children)
end
function methods.GetDescendants(self)
	local out = {}
	for _, child in self.children do
		table.insert(out, child)
		for _, below in child:GetDescendants() do
			table.insert(out, below)
		end
	end
	return out
end
function methods.FindFirstChild(self, name, deep)
	for _, child in if deep then self:GetDescendants() else self.children do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in self.children do
		if child.ClassName == class then
			return child
		end
	end
	return nil
end
function methods.IsDescendantOf(self, other)
	local at = self.Parent
	while at do
		if at == other then
			return true
		end
		at = at.Parent
	end
	return false
end
function methods.GetAttribute(self, name)
	return self.attributes[name]
end
function methods.SetAttribute(self, name, value)
	if self.attributes[name] ~= value then
		self.attributes[name] = value
		self:GetAttributeChangedSignal(name).Fire()
	end
end
function methods.GetAttributeChangedSignal(self, name)
	self.changed[name] = self.changed[name] or Rig.signal()
	return self.changed[name]
end
function methods.GetPropertyChangedSignal(self, name)
	return self:GetAttributeChangedSignal("." .. name)
end
function methods.Destroy(self)
	if self.destroyed then
		return
	end
	self.destroyed = true
	self.Destroying.Fire()
	self.Parent = nil
	for _, child in table.clone(self.children) do
		child:Destroy()
	end
end
function methods.Emit(self, n)
	self.emitted = (self.emitted or 0) + n
end

local function above(inst, visit)
	while inst do
		visit(inst)
		inst = inst.Parent
	end
end

function Rig.instance(class, name, parent)
	local values = { ClassName = class, Name = name or class, children = {}, attributes = {}, changed = {} }
	local inst = setmetatable({}, {
		__index = function(_, key)
			local value = values[key]
			if value ~= nil then
				return value
			end
			if key == "Position" and values.CFrame then
				return values.CFrame.Position
			end
			if EVENTS[key] then
				values[key] = Rig.signal()
				return values[key]
			end
			return methods[key]
		end,
		__newindex = function(self, key, value)
			if key ~= "Parent" then
				values[key] = value
				return
			end
			local old = values.Parent
			if old == value then
				return
			end
			local moved = { self, table.unpack(self:GetDescendants()) }
			if old then
				above(old, function(a)
					for _, d in moved do
						a.DescendantRemoving.Fire(d)
					end
				end)
				table.remove(old.children, table.find(old.children, self))
			end
			values.Parent = value
			if old then
				old.ChildRemoved.Fire(self)
			end
			if value then
				table.insert(value.children, self)
				value.ChildAdded.Fire(self)
				above(value, function(a)
					for _, d in moved do
						a.DescendantAdded.Fire(d)
					end
				end)
			end
			for _, d in moved do
				d.AncestryChanged.Fire(self, value)
			end
		end,
	})
	inst.Parent = parent
	return inst
end

-- joint, parent part, child part, joint in the parent, joint in the child (a blocky R15 body, measured
-- in the part's own frame; joint frames are not turned)
local BODY = {
	{ "Root", "HumanoidRootPart", "LowerTorso", V.new(0, -1, 0), V.new(0, -0.2, 0) },
	{ "Waist", "LowerTorso", "UpperTorso", V.new(0, 0.2, 0), V.new(0, -0.8, 0) },
	{ "Neck", "UpperTorso", "Head", V.new(0, 0.8, 0), V.new(0, -0.6, 0) },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", V.new(1, 0.56, 0), V.new(-0.5, 0.39, 0) },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", V.new(0, -0.33, 0), V.new(0, 0.26, 0) },
	{ "RightWrist", "RightLowerArm", "RightHand", V.new(0, -0.5, 0), V.new(0, 0.125, 0) },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm", V.new(-1, 0.56, 0), V.new(0.5, 0.39, 0) },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm", V.new(0, -0.33, 0), V.new(0, 0.26, 0) },
	{ "LeftWrist", "LeftLowerArm", "LeftHand", V.new(0, -0.5, 0), V.new(0, 0.125, 0) },
	{ "RightHip", "LowerTorso", "RightUpperLeg", V.new(0.5, -0.2, 0), V.new(0, 0.42, 0) },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg", V.new(0, -0.4, 0), V.new(0, 0.38, 0) },
	{ "RightAnkle", "RightLowerLeg", "RightFoot", V.new(0, -0.55, 0), V.new(0, 0.1, 0) },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg", V.new(-0.5, -0.2, 0), V.new(0, 0.42, 0) },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg", V.new(0, -0.4, 0), V.new(0, 0.38, 0) },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot", V.new(0, -0.55, 0), V.new(0, 0.1, 0) },
}

function Rig.joint(kind, name, parent, child, c0, c1)
	local joint = Rig.instance(kind, name)
	joint.Transform = CF.new()
	if kind == "Motor6D" then
		joint.C0, joint.C1, joint.Part0, joint.Part1 = c0, c1, parent, child
	else
		local a0, a1 = Rig.instance("Attachment", name .. "RigAttachment", parent), Rig.instance("Attachment", name .. "RigAttachment", child)
		a0.CFrame, a1.CFrame = c0, c1
		joint.Attachment0, joint.Attachment1 = a0, a1
	end
	joint.Parent = child
	return joint
end

-- kind: "Motor6D" or "AnimationConstraint"; scale: of the whole body; shape: how much wider it is and
-- how much longer its arms are, { width, arms }
function Rig.character(kind, parent, scale, shape)
	scale = scale or 1
	local width, arms = if shape then shape.width else 1, if shape then shape.arms else 1
	local wide, long = V.new(width, 1, 1) * scale, V.new(width, arms, 1) * scale
	local c = Rig.instance("Model", "Somebody")
	local humanoid = Rig.instance("Humanoid", "Humanoid", c)
	humanoid.RigType = roblox.Enum.HumanoidRigType.R15
	humanoid.Health, humanoid.WalkSpeed, humanoid.AutoRotate = 100, 16, true
	humanoid.CameraOffset, humanoid.MoveDirection = V.zero, V.zero
	local function part(name)
		local p = c:FindFirstChild(name)
		if not p then
			p = Rig.instance(if name == "HumanoidRootPart" then "Part" else "MeshPart", name, c)
			p.CFrame, p.Size, p.AssemblyLinearVelocity = CF.new(), V.one, V.zero
		end
		return p
	end
	for _, def in BODY do
		local function sized(name, at)
			return CF.new(at * if string.find(name, "Arm") or string.find(name, "Hand") then long else wide)
		end
		Rig.joint(kind, def[1], part(def[2]), part(def[3]), sized(def[2], def[4]), sized(def[3], def[5]))
	end
	for side, hand in { Right = part("RightHand"), Left = part("LeftHand") } do
		local grip = Rig.instance("Attachment", side .. "GripAttachment", hand)
		grip.CFrame = CF.new(0, -0.15 * scale * arms, 0) * CF.Angles(-math.pi / 2, 0, 0)
	end
	c.Parent = parent
	return c
end

-- Moves the parts as the engine does with the Transforms of the joints.
function Rig.solve(character)
	for _, def in BODY do
		local child = character:FindFirstChild(def[3])
		local joint = child and child:FindFirstChild(def[1])
		if joint then
			local c0 = if joint.C0 then joint.C0 else joint.Attachment0.CFrame
			local c1 = if joint.C1 then joint.C1 else joint.Attachment1.CFrame
			child.CFrame = character:FindFirstChild(def[2]).CFrame * c0 * joint.Transform * c1:Inverse()
		end
	end
end

return Rig

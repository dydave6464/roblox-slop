-- A small fake client for loading one module of src/client under Lune: instances that are plain
-- tables with children, a clock with task.*, and tweens that apply their goal at once.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Vector3 = roblox.Vector3

local Client = {}

local CLASSES = { BasePart = { Part = true, WedgePart = true, MeshPart = true }, GuiObject = { Frame = true, TextLabel = true } }

local methods = {}
function methods.IsA(self, class)
	return self.ClassName == class or (CLASSES[class] ~= nil and CLASSES[class][self.ClassName] == true)
end
function methods.GetChildren(self)
	return table.clone(self._children)
end
function methods.FindFirstChild(self, name)
	for _, child in self._children do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in self._children do
		if child.ClassName == class then
			return child
		end
	end
	return nil
end
function methods.GetDescendants(self)
	local out = {}
	for _, child in self._children do
		table.insert(out, child)
		for _, below in child:GetDescendants() do
			table.insert(out, below)
		end
	end
	return out
end
-- the box round all parts, upright and in the axes of the world, as wide as it is here
function methods.GetExtentsSize(self)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in self:GetDescendants() do
		if part:IsA("BasePart") and part.CFrame and part.Size then
			for _, x in { -0.5, 0.5 } do
				for _, y in { -0.5, 0.5 } do
					for _, z in { -0.5, 0.5 } do
						local corner = part.CFrame * (part.Size * Vector3.new(x, y, z))
						low, high = low:Min(corner), high:Max(corner)
					end
				end
			end
		end
	end
	return high - low
end
function methods.PivotTo(self, cframe)
	self.PrimaryPart.CFrame = cframe
end
function methods.Destroy(self)
	for _, f in self._destroying do
		f()
	end
	self.Parent = nil
	for _, child in table.clone(self._children) do
		child:Destroy()
	end
end
function methods.SetAttribute(self, name, value)
	self._attributes[name] = value
end
function methods.GetAttribute(self, name)
	return self._attributes[name]
end
function methods.Emit() end
function methods.Play(self)
	self.IsPlaying = true
end
function methods.Stop(self)
	self.IsPlaying = false
end

function Client.instance(class, name)
	local values = { ClassName = class, Name = name or class, _children = {}, _destroying = {}, _attributes = {} }
	values.Destroying = { Connect = function(_, f)
		table.insert(values._destroying, f)
	end }
	return setmetatable({}, {
		__index = function(_, key)
			if values[key] ~= nil then
				return values[key]
			end
			return methods[key]
		end,
		__newindex = function(self, key, value)
			if key == "Parent" and values.Parent ~= value then
				if values.Parent then
					local siblings = values.Parent._children
					table.remove(siblings, table.find(siblings, self))
				end
				if value then
					table.insert(value._children, self)
				end
			end
			values[key] = value
		end,
	})
end

-- options: services, siblings (by name), workspace, globals. Returns the module and its world.
function Client.load(path, options)
	local world = { now = 0, warnings = {}, tweens = 0 }
	local queue = {}
	local function resume(co, ...)
		local ok, wait = coroutine.resume(co, ...)
		if not ok then
			table.insert(world.warnings, tostring(wait))
		elseif coroutine.status(co) ~= "dead" then
			table.insert(queue, { at = world.now + wait, co = co })
		end
	end
	function world.advance(seconds, step)
		local target = world.now + seconds
		while world.now < target - 1e-9 do
			world.now = math.min(world.now + 1 / 20, target)
			for _, job in table.clone(queue) do
				if job.at <= world.now + 1e-9 then
					table.remove(queue, table.find(queue, job))
					resume(job.co)
				end
			end
			if step then
				step(1 / 20)
			end
		end
	end
	function world.spawn(f)
		resume(coroutine.create(f))
	end
	local services = table.clone(options.services)
	services.TweenService = {
		Create = function(_, inst, _, goal)
			return { Play = function()
				world.tweens += 1
				for key, value in goal do
					inst[key] = value
				end
			end }
		end,
	}
	local env = {
		game = { GetService = function(_, name)
			return services[name]
		end },
		script = { Parent = options.siblings or {} },
		require = function(module)
			return module
		end,
		workspace = options.workspace,
		warn = function(...)
			table.insert(world.warnings, table.concat({ ... }, " "))
		end,
		os = { clock = function()
			return world.now
		end },
		task = {
			spawn = function(f, ...)
				resume(coroutine.create(f), ...)
			end,
			delay = function(seconds, f)
				table.insert(queue, { at = world.now + seconds, co = coroutine.create(f) })
			end,
			wait = function(seconds)
				coroutine.yield(seconds or 0)
			end,
		},
		Instance = { new = function(class)
			return Client.instance(class)
		end },
		TweenInfo = { new = function() end },
	}
	for _, name in { "CFrame", "Vector3", "Vector2", "Color3", "Enum", "UDim2", "ColorSequence", "ColorSequenceKeypoint", "NumberRange", "NumberSequence", "NumberSequenceKeypoint" } do
		env[name] = roblox[name]
	end
	for name, value in options.globals or {} do
		env[name] = value
	end
	local module = luau.load(luau.compile(fs.readFile(path)), {
		debugName = path,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	return module, world
end

return Client

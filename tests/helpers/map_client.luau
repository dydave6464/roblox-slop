-- A fake Roblox client for loading src/client modules under Lune: instances that keep their
-- properties, children and signals, a layout good enough for sizes and positions, a clock that the
-- test moves, and remotes that the test answers. It knows nothing about how things look.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local LeftErrors = require("./left_errors")

local V2, UD2 = roblox.Vector2, roblox.UDim2

local SHARED = {
	Assets = require("../../src/shared/Assets"),
	Bonus = require("../../src/shared/Bonus"),
	Book = require("../../src/shared/Book"),
	Catalog = require("../../src/shared/Catalog"),
	EventRules = require("../../src/shared/EventRules"),
	CrewRules = require("../../src/shared/CrewRules"),
	Daily = require("../../src/shared/Daily"),
	Days = require("../../src/shared/Days"),
	Explore = require("../../src/shared/Explore"),
	Families = require("../../src/shared/Families"),
	FirstFlight = require("../../src/shared/FirstFlight"),
	FlightRules = require("../../src/shared/FlightRules"),
	FlockRules = require("../../src/shared/FlockRules"),
	Format = require("../../src/shared/Format"),
	Gather = require("../../src/shared/Gather"),
	GunRules = require("../../src/shared/GunRules"),
	GunView = require("../../src/shared/GunView"),
	AttackZones = require("../../src/shared/AttackZones"),
	BossRig = require("../../src/shared/BossRig"),
	Layout = require("../../src/shared/Layout"),
	LeviathanRig = require("../../src/shared/LeviathanRig"),
	LeviathanRules = require("../../src/shared/LeviathanRules"),
	MapView = require("../../src/shared/MapView"),
	RegionRules = require("../../src/shared/RegionRules"),
	TrailList = require("../../src/shared/TrailList"),
	Monetization = require("../../src/shared/Monetization"),
	MineRules = require("../../src/shared/MineRules"),
	MutationNote = require("../../src/shared/MutationNote"),
	NextGoal = require("../../src/shared/NextGoal"),
	PickaxeLooks = require("../../src/shared/PickaxeLooks"),
	Quests = require("../../src/shared/Quests"),
	Recycler = require("../../src/shared/Recycler"),
	Rewards = require("../../src/shared/Rewards"),
	Rules = require("../../src/shared/Rules"),
	SoundRules = require("../../src/shared/SoundRules"),
	Storage = require("../../src/shared/Storage"),
	TrailRules = require("../../src/shared/TrailRules"),
	UiLayout = require("../../src/shared/UiLayout"),
	UiTheme = require("../../src/shared/UiTheme"),
	WingLimit = require("../../src/shared/WingLimit"),
}

-- read ahead: a file read waits, which a coroutine of the fake clock cannot
local SOURCES = {}
for _, file in fs.readDir("src/client") do
	local name = string.match(file, "^(%w+)%.luau$")
	if name then
		SOURCES[name] = luau.compile(fs.readFile("src/client/" .. file))
	end
end

-- the colours of the trails, as WingVisuals has them: it cannot be loaded here
local TRAILS = luau.load("local rgb = ... return " .. string.match(fs.readFile("src/client/WingVisuals.luau"), "\nlocal TRAILS = (%b{})") :: string)(roblox.Color3.fromRGB)

local SIGNALS = {
	Activated = true, AncestryChanged = true, ChildAdded = true, ChildRemoved = true, CharacterAdded = true, CharacterRemoving = true,
	DescendantAdded = true, Event = true, FocusLost = true, Destroying = true, InputBegan = true, InputEnded = true, OnClientEvent = true,
}
local GUI_OBJECTS = { Frame = true, ScrollingFrame = true, TextLabel = true, TextButton = true, TextBox = true, ImageLabel = true, ViewportFrame = true }

local function signal()
	local s = { handlers = {} }
	function s.Connect(_self, f)
		local connection = {}
		table.insert(s.handlers, { connection, f })
		function connection.Disconnect()
			for i, handler in s.handlers do
				if handler[1] == connection then
					table.remove(s.handlers, i)
					break
				end
			end
		end
		return connection
	end
	function s.Fire(_self, ...)
		for _, handler in table.clone(s.handlers) do
			handler[2](...)
		end
	end
	return s
end

local Client = {}

-- options: width, height (of the interface, without the top bar), touch, stubs (client module name
-- -> its replacement), broken (client module name -> true: loading it fails)
function Client.new(options)
	local arrivals = {}
	local world = { now = 100, warnings = {}, errors = {}, invoked = {}, posted = {}, remotes = {}, actions = {}, made = {}, touch = options.touch == true }
	world.size = V2.new(options.width or 1089, options.height or 602)

	-- clock and coroutines -----------------------------------------------------
	local queue, seq = {}, 0
	local function schedule(co, at, args)
		seq += 1
		table.insert(queue, { co = co, at = at, seq = seq, args = args })
	end
	local function step(co, args)
		local ok, seconds = coroutine.resume(co, table.unpack(args, 1, args.n))
		if not ok then
			LeftErrors.add(world.errors, tostring(seconds))
		elseif coroutine.status(co) ~= "dead" then
			schedule(co, world.now + seconds, table.pack())
		end
	end
	local task = {}
	function task.spawn(f, ...)
		step(coroutine.create(f), table.pack(...))
	end
	function task.delay(seconds, f, ...)
		schedule(coroutine.create(f), world.now + seconds, table.pack(...))
	end
	function task.defer(f, ...)
		task.delay(0, f, ...)
	end
	function task.wait(seconds)
		coroutine.yield(math.max(seconds or 0, 1 / 60))
	end
	world.wait, world.spawn = task.wait, task.spawn
	function world.advance(seconds)
		local target = world.now + seconds
		while true do
			table.sort(queue, function(a, b)
				return if a.at ~= b.at then a.at < b.at else a.seq < b.seq
			end)
			local first = queue[1]
			if not first or first.at > target then
				break
			end
			table.remove(queue, 1)
			world.now = math.max(world.now, first.at)
			step(first.co, first.args)
		end
		world.now = target
	end

	-- instances ----------------------------------------------------------------
	local methods, meta = {}, {}
	local function new(class, name, parent)
		local instance = setmetatable({
			props = { ClassName = class, Name = name or class, Visible = true, ZIndex = 1, LayoutOrder = 0, Text = "" },
			children = {},
			attributes = {},
			signals = {},
		}, meta)
		if GUI_OBJECTS[class] then
			instance.props.Size = UD2.new()
		elseif class == "ScreenGui" then
			instance.props.Enabled = true
		elseif class == "UIScale" then
			instance.props.Scale = 1
		end
		if parent then
			instance.Parent = parent
		end
		return instance
	end
	world.newInstance = new

	local function childOfClass(instance, class)
		for _, child in instance.children do
			if child.ClassName == class then
				return child
			end
		end
		return nil
	end

	-- absolute size and position, and what the UIScales make of a pixel in there; no list layouts except a
	-- self-sizing column (the counters)
	local function measure(gui)
		if gui.ClassName == "ScreenGui" then
			if gui.props.IgnoreGuiInset then
				return world.size + V2.new(0, 58), V2.new(0, -58), 1
			end
			return world.size, V2.new(0, 0), 1
		end
		local parent = gui.Parent
		if not parent or not getmetatable(parent) then
			return V2.new(0, 0), V2.new(0, 0), 1
		end
		local outer, origin, factor = measure(parent)
		if parent.ClassName == "ScrollingFrame" and parent.props.CanvasPosition then
			origin -= parent.props.CanvasPosition
		end
		local scale = childOfClass(gui, "UIScale")
		local own = if scale then scale.props.Scale or 1 else 1
		local size = gui.props.Size or UD2.new()
		local x, y = (size.X.Scale * outer.X + size.X.Offset * factor) * own, (size.Y.Scale * outer.Y + size.Y.Offset * factor) * own
		local list = childOfClass(gui, "UIListLayout")
		if gui.props.AutomaticSize == roblox.Enum.AutomaticSize.Y and list then
			y = 0 -- under no UIScale
			for _, child in gui.children do
				if GUI_OBJECTS[child.ClassName] and child.Visible then
					y += child.Size.Y.Offset + (if y > 0 then list.Padding.Offset else 0)
				end
			end
		end
		local limit = childOfClass(gui, "UISizeConstraint")
		if limit then
			local low, high = limit.props.MinSize or V2.new(0, 0), limit.props.MaxSize or V2.new(math.huge, math.huge)
			x, y = math.clamp(x, low.X, high.X), math.clamp(y, low.Y, high.Y)
		end
		local at, anchor = gui.props.Position or UD2.new(), gui.props.AnchorPoint or V2.new(0, 0)
		return V2.new(x, y), V2.new(
			origin.X + at.X.Scale * outer.X + at.X.Offset * factor - anchor.X * x,
			origin.Y + at.Y.Scale * outer.Y + at.Y.Offset * factor - anchor.Y * y
		), factor * own
	end
	-- tells gui and everything in it that its size may be another one
	local function resized(gui)
		if gui.signals["@AbsoluteSize"] then
			gui.signals["@AbsoluteSize"]:Fire()
		end
		for _, child in table.clone(gui.children) do
			resized(child)
		end
	end

	function meta.__index(self, key)
		if methods[key] then
			return methods[key]
		elseif SIGNALS[key] then
			self.signals[key] = self.signals[key] or signal()
			return self.signals[key]
		elseif key == "AbsoluteSize" then
			return (measure(self))
		elseif key == "AbsolutePosition" then
			return (select(2, measure(self)))
		elseif key == "AbsoluteCanvasSize" then
			local window, _, factor = measure(self)
			local canvas = self.props.CanvasSize or UD2.new()
			return V2.new(math.max(window.X, canvas.X.Offset * factor), math.max(window.Y, canvas.Y.Offset * factor))
		elseif key == "TextBounds" then
			return V2.new(10, 10)
		end
		return self.props[key]
	end
	function meta.__newindex(self, key, value)
		if key == "Parent" then
			local old = self.props.Parent
			if old and old.children then
				table.remove(old.children, table.find(old.children, self))
				if old.signals.ChildRemoved then
					old.signals.ChildRemoved:Fire(self)
				end
			end
			self.props.Parent = value
			if value and value.children then
				table.insert(value.children, self)
				value.ChildAdded:Fire(self)
				local arrived = methods.GetDescendants(self)
				table.insert(arrived, 1, self)
				local node = value
				while node and node.children do
					for _, item in arrived do
						node.DescendantAdded:Fire(item)
					end
					node = node.props.Parent
				end
			end
			return
		end
		local changed = self.props[key] ~= value
		self.props[key] = value
		if changed and self.signals["@" .. key] then
			self.signals["@" .. key]:Fire()
		end
		if changed and key == "Size" then
			resized(self)
		elseif changed and key == "Scale" and self.props.Parent then
			resized(self.props.Parent)
		end
	end
	function methods.GetPropertyChangedSignal(self, key)
		self.signals["@" .. key] = self.signals["@" .. key] or signal()
		return self.signals["@" .. key]
	end
	function methods.SetAttribute(self, key, value)
		local changed = self.attributes[key] ~= value
		self.attributes[key] = value
		if changed then
			methods.GetAttributeChangedSignal(self, key):Fire()
		end
	end
	function methods.GetAttributeChangedSignal(self, key)
		self.signals["#" .. key] = self.signals["#" .. key] or signal()
		return self.signals["#" .. key]
	end
	function methods.GetAttribute(self, key)
		return self.attributes[key]
	end
	function methods.GetChildren(self)
		return table.clone(self.children)
	end
	-- of the PlayerGui: every gui that shows at a point of the interface
	function methods.GetGuiObjectsAtPosition(self, x, y)
		local out = {}
		local function look(instance)
			for _, child in instance.children do
				local gui = GUI_OBJECTS[child.ClassName] == true
				if not (gui and not child.Visible) and not (child.ClassName == "ScreenGui" and child.Enabled == false) then
					if gui then
						local size, at = measure(child)
						if x >= at.X and x < at.X + size.X and y >= at.Y and y < at.Y + size.Y then
							table.insert(out, child)
						end
					end
					look(child)
				end
			end
		end
		look(self)
		return out
	end
	function methods.GetDescendants(self)
		local out = {}
		local function add(instance)
			for _, child in instance.children do
				table.insert(out, child)
				add(child)
			end
		end
		add(self)
		return out
	end
	function methods.FindFirstChild(self, name)
		for _, child in self.children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function methods.WaitForChild(self, name)
		return methods.FindFirstChild(self, name) or error("no child called " .. name)
	end
	methods.FindFirstChildOfClass = childOfClass
	function methods.FindFirstAncestorOfClass(self, class)
		local node = self.Parent
		while node and node.ClassName ~= class do
			node = node.Parent
		end
		return node
	end
	methods.FindFirstAncestorWhichIsA = methods.FindFirstAncestorOfClass
	function methods.IsA(self, class)
		local own = self.ClassName
		return own == class
			or (class == "GuiObject" and GUI_OBJECTS[own] == true)
			or (class == "GuiButton" and own == "TextButton")
			or (class == "BasePart" and (own == "Part" or own == "WedgePart" or own == "MeshPart"))
			or (class == "UIComponent" and string.sub(own, 1, 2) == "UI")
			or (class == "LayerCollector" and own == "ScreenGui")
	end
	function methods.ClearAllChildren(self)
		for _, child in table.clone(self.children) do
			child:Destroy()
		end
	end
	function methods.Play() end
	function methods.Stop() end
	function methods.Pause() end
	function methods.Resume() end
	function methods.Destroy(self)
		for _, child in table.clone(self.children) do
			child:Destroy()
		end
		self.Destroying:Fire()
		self.Parent = nil
	end

	-- remotes: world.answer(name, ...) answers an InvokeServer ------------------
	function world.answer()
		return true
	end
	local function remote(name)
		if not world.remotes[name] then
			local instance = new("RemoteEvent", name)
			instance.props.FireServer = function(_self, ...)
				table.insert(world.posted, { name, ... })
			end
			instance.props.InvokeServer = function(_self, ...)
				table.insert(world.invoked, { name, ... })
				return world.answer(name, ...)
			end
			world.remotes[name] = instance
		end
		return world.remotes[name]
	end
	function world.fire(name, ...)
		remote(name).OnClientEvent:Fire(...)
	end
	-- puts a remote into ReplicatedStorage.Remotes, for modules that look there themselves
	world.remoteFolder = new("Folder", "Remotes")
	function world.publish(name, class)
		local instance = remote(name)
		instance.ClassName = class
		instance.Parent = world.remoteFolder
	end

	-- services -----------------------------------------------------------------
	world.heartbeat = signal()
	world.rendered = signal()
	world.chat = { shown = true } -- and ChatWindowConfiguration, ChatInputBarConfiguration
	local playerGui = new("PlayerGui", "PlayerGui")
	world.playerGui = playerGui
	local root = new("Part", "HumanoidRootPart")
	world.root = root
	function world.stand(x, y, z)
		root.Position, root.CFrame = roblox.Vector3.new(x, y, z), roblox.CFrame.new(x, y, z)
	end
	world.stand(0, 500, 0)
	local character = new("Model", "Character")
	root.Parent = character
	local player = new("Player", "Player")
	playerGui.Parent = player
	player.Character = character
	player.UserId = 1
	world.others = {}
	-- Another player of the server, standing somewhere.
	function world.addPlayer(userId, name, x, y, z)
		local other = new("Player", name)
		other.UserId, other.DisplayName = userId, name
		other.Character = new("Model", name)
		local body = new("Part", "HumanoidRootPart", other.Character)
		body.Position, body.CFrame = roblox.Vector3.new(x, y, z), roblox.CFrame.new(x, y, z)
		table.insert(world.others, other)
		world.playerService.PlayerAdded:Fire(other)
		return other
	end
	function world.removePlayer(other)
		table.remove(world.others, table.find(world.others, other))
		world.playerService.PlayerRemoving:Fire(other)
	end

	local shared = new("Folder", "Shared")
	for name, module in SHARED do
		new("ModuleScript", name, shared).props.module = module
	end
	local storage = new("ReplicatedStorage", "ReplicatedStorage")
	shared.Parent = storage
	world.remoteFolder.Parent = storage
	world.input = { TouchEnabled = world.touch, InputBegan = signal(), InputEnded = signal(), InputChanged = signal(), JumpRequest = signal() }
	world.input.KeyboardEnabled, world.input.MouseEnabled = not world.touch, not world.touch
	world.input.lastType = roblox.Enum.UserInputType.None
	function world.input.GetLastInputType()
		return world.input.lastType
	end
	-- tags: { [tag] = { things, added, removed } }
	local tags = {}
	local function tagged(tag)
		tags[tag] = tags[tag] or { things = {}, added = signal(), removed = signal() }
		return tags[tag]
	end
	local collection = {}
	world.collection = collection
	function collection.GetTagged(_self, tag)
		return table.clone(tagged(tag).things)
	end
	function collection.HasTag(_self, instance, tag)
		return table.find(tagged(tag).things, instance) ~= nil
	end
	function collection.GetInstanceAddedSignal(_self, tag)
		return tagged(tag).added
	end
	function collection.GetInstanceRemovedSignal(_self, tag)
		return tagged(tag).removed
	end
	function collection.RemoveTag(_self, instance, tag)
		local at = table.find(tagged(tag).things, instance)
		if at then
			table.remove(tagged(tag).things, at)
			tagged(tag).removed:Fire(instance)
		end
	end
	function collection.AddTag(self, instance, tag)
		if not self:HasTag(instance, tag) then
			table.insert(tagged(tag).things, instance)
			instance.Destroying:Connect(function()
				self:RemoveTag(instance, tag)
			end)
			tagged(tag).added:Fire(instance)
		end
	end
	local services = {
		CollectionService = collection,
		ContextActionService = {
			BindActionAtPriority = function(_self, name, fn)
				world.actions[name] = fn
			end,
			UnbindAction = function(_self, name)
				world.actions[name] = nil
			end,
		},
		Debris = { AddItem = function() end },
		ContentProvider = { PreloadAsync = function() end },
		-- world.price(id, kind) answers, or throws
		MarketplaceService = { GetProductInfo = function(_self, id, kind)
			return world.price(id, kind)
		end },
		GuiService = { ReducedMotionEnabled = false, GetGuiInset = function()
				return V2.new(0, 58), V2.new(0, 0)
			end, GetPropertyChangedSignal = signal },
		Players = {
			LocalPlayer = player,
			PlayerAdded = signal(),
			PlayerRemoving = signal(),
			GetPlayers = function()
				local all = table.clone(world.others)
				table.insert(all, 1, player)
				return all
			end,
			GetPlayerFromCharacter = function(_self, model)
				for _, one in world.others do
					if one.Character == model then
						return one
					end
				end
				return if model == player.Character then player else nil
			end,
			GetPlayerByUserId = function(_self, userId)
				for _, one in world.others do
					if one.UserId == userId then
						return one
					end
				end
				return if userId == player.UserId then player else nil
			end,
		},
		ProximityPromptService = { PromptTriggered = signal() },
		ReplicatedStorage = storage,
		RunService = { RenderStepped = world.rendered, Heartbeat = world.heartbeat },
		SoundService = new("SoundService"),
		StarterGui = { GetCore = function(_self, name)
			if name == "ChatActive" then
				return world.chat.shown
			end
			return if world.core then world.core(name) else nil
		end, SetCoreGuiEnabled = function() end },
		TextChatService = { FindFirstChildOfClass = function(_self, class)
			return world.chat[class]
		end },
		-- about as wide as the body font, broken at the spaces
		TextService = {
			GetTextBoundsAsync = function(_self, params)
				local each, widest, line, lines = params.Size * 0.47, 0, 0, 1
				for word in string.gmatch(params.Text, "%S+") do
					local long = #word * each
					if line > 0 and line + each + long > params.Width then
						lines, line = lines + 1, 0
					end
					line += long + (if line > 0 then each else 0)
					widest = math.max(widest, line)
				end
				return V2.new(widest, lines * params.Size * 1.28)
			end,
			-- the display font is wider than the body font
			GetTextSize = function(_self, text, size, font, room)
				local each = size * (if font == roblox.Enum.Font.LuckiestGuy then 0.6 else 0.5)
				local widest, lines = 0, 0
				for _, part in string.split(text, "\n") do
					local line = 0
					lines += 1
					for word in string.gmatch(part, "%S+") do
						local long = #word * each
						if line > 0 and line + each + long > room.X then
							lines, line = lines + 1, 0
						end
						line += long + (if line > 0 then each else 0)
						widest = math.max(widest, line)
					end
				end
				return V2.new(widest, lines * size * 1.2)
			end,
		},
		-- there at once
		TweenService = { Create = function(_self, instance, _info, goals)
			return { Cancel = function() end, Play = function()
				for key, value in goals do
					instance[key] = value
				end
			end }
		end },
		UserInputService = world.input,
	}
	world.playerService = services.Players
	world.camera = { ViewportSize = V2.new(world.size.X, world.size.Y + 58), FieldOfView = 70, CFrame = roblox.CFrame.new(0, 510, 20), Focus = roblox.CFrame.new(0, 510, 7) }

	function world.price()
		error("no answer from Roblox")
	end

	-- modules ------------------------------------------------------------------
	local loaded = {
		Remotes = {
			event = remote,
			fn = remote,
			fast = remote,
			ask = function(name, ...)
				return remote(name):InvokeServer(...)
			end,
		},
		-- no models here unless the test gives world.wingModel; world.pictures counts what was asked for, world.wingsArrived says that meshes came
		WingVisuals = {
			pointTo = function() end,
			onArrived = function(f)
				table.insert(arrivals, f)
			end,
			trailLook = function(id)
				return TRAILS[id]
			end,
			build = function(wingType)
				world.pictures[wingType] = (world.pictures[wingType] or 0) + 1
				return if world.wingModel then world.wingModel(wingType) else error("no models here")
			end,
		},
	}
	world.pictures, world.space = {}, {}
	function world.wingsArrived(wingType)
		for _, f in arrivals do
			f(wingType)
		end
	end
	for name, stub in options.stubs or { Sounds = { play = function() end } } do
		loaded[name] = stub
	end
	local environment
	function world.load(name)
		if options.broken and options.broken[name] then
			error(name .. " is broken")
		end
		if not loaded[name] then
			loaded[name] = luau.load(SOURCES[name], { environment = environment, debugName = name })()
		end
		return loaded[name]
	end
	environment = {
		game = {
			GetService = function(_self, name)
				return services[name] or error("no service " .. name)
			end,
		},
		script = {
			Parent = setmetatable({}, {
				__index = function(_self, name)
					return { client = name }
				end,
			}),
		},
		require = function(module)
			return if module.client then world.load(module.client) else module.module
		end,
		RaycastParams = { new = function()
			return {}
		end },
		task = task,
		os = {
			clock = function()
				return world.now
			end,
		},
		warn = function(...)
			table.insert(world.warnings, table.concat({ ... }, " "))
		end,
		workspace = {
			GetAttribute = function(_self, name) -- world.space: its attributes
				return world.space[name]
			end,
			CurrentCamera = world.camera,
			FindFirstChild = function() end, -- nothing is loaded
			GetServerTimeNow = function()
				return 1000 + world.now
			end,
		},
		Instance = {
			new = function(class)
				local instance = new(class)
				world.made[instance.ClassName] = instance -- the last one of each class
				return instance
			end,
		},
		Random = {
			new = function()
				local function low(_self, a)
					return a
				end
				return { NextInteger = low, NextNumber = low }
			end,
		},
		TweenInfo = { new = function() end },
		-- world.quality: the saved graphics level, 1 to 10, or 0 for automatic
		UserSettings = function()
			return { GameSettings = { SavedQualityLevel = { Value = world.quality or 0 } } }
		end,
	}
	for _, name in { "CFrame", "Color3", "ColorSequence", "ColorSequenceKeypoint", "Enum", "Font", "NumberSequence", "NumberSequenceKeypoint", "Rect", "UDim", "UDim2", "Vector2", "Vector3" } do
		environment[name] = roblox[name]
	end

	-- The player uses the prompt of a thing with this tag, or these.
	world.prompts = services.ProximityPromptService
	function world.prompt(tag, attributes)
		local thing = new("Model")
		for _, one in if type(tag) == "table" then tag else { tag } do
			collection:AddTag(thing, one)
		end
		for key, value in attributes or {} do
			thing:SetAttribute(key, value)
		end
		services.ProximityPromptService.PromptTriggered:Fire(new("ProximityPrompt", "Prompt", thing), player)
	end
	world.player = player
	world.guiService = services.GuiService

	-- The window gets another size (of the interface, without the top bar).
	function world.resize(width, height)
		world.size = V2.new(width, height)
		world.camera.ViewportSize = V2.new(width, height + 58)
		for _, gui in playerGui:GetChildren() do
			resized(gui)
		end
	end

	-- Looks for a gui by the path of its names under PlayerGui.
	function world.find(...)
		local node = playerGui
		for _, name in { ... } do
			node = node and node:FindFirstChild(name)
		end
		return node
	end
	-- { x, y, w, h } of a gui on the screen
	function world.box(gui)
		local size, at = measure(gui)
		return { x = at.X, y = at.Y, w = size.X, h = size.Y }
	end
	return world
end

return Client

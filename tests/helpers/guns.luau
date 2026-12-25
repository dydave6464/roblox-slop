-- A fake client for the shots of the wing guns: GunFx on instances that are tables, with characters,
-- walls, a guardian and a heartbeat one steps by hand.
local roblox = require("@lune/roblox")

local Client = require("./client")
local Catalog = require("../../src/shared/Catalog")
local Format = require("../../src/shared/Format")
local GunRules = require("../../src/shared/GunRules")
local TrailRules = require("../../src/shared/TrailRules")
local WorldLight = require("../../src/shared/WorldLight")
local LeviathanRules = require("../../src/shared/LeviathanRules")

local V, CF = roblox.Vector3, roblox.CFrame
local Guns = {}

function Guns.signal()
	local s = { handlers = {}, count = 0 }
	function s.Connect(_, fn)
		local connection = {}
		s.handlers[connection] = fn
		s.count += 1
		function connection.Disconnect()
			if s.handlers[connection] then
				s.handlers[connection] = nil
				s.count -= 1
			end
		end
		return connection
	end
	function s.fire(...)
		for _, fn in table.clone(s.handlers) do
			fn(...)
		end
	end
	return s
end

-- An instance with attributes and their signals.
function Guns.instance(class, name, parent, attributes)
	local inst = Client.instance(class, name)
	local values, signals = attributes or {}, {}
	inst.GetAttribute = function(_, key)
		return values[key]
	end
	inst.GetAttributeChangedSignal = function(_, key)
		signals[key] = signals[key] or Guns.signal()
		return signals[key]
	end
	inst.SetAttribute = function(_, key, value)
		local changed = values[key] ~= value
		values[key] = value
		if changed and signals[key] then
			signals[key].fire()
		end
	end
	inst.Parent = parent
	return inst
end

-- options: touch, still (ReducedMotion), looks (a WingLooks)
function Guns.world(options)
	options = options or {}
	local w = { made = {}, sounds = {}, heartbeat = Guns.signal(), walls = {}, players = {}, casts = 0 }
	w.workspace = Client.instance("Workspace")
	w.workspace.Terrain = Client.instance("Terrain")
	w.workspace.CurrentCamera = { CFrame = CF.new(0, 10, 0) }
	w.gui = { ReducedMotionEnabled = options.still == true }

	-- walls: { z = where, instance = ... }, endless planes across the Z axis. A guardian: a ball.
	function w.workspace.Raycast(_, from, vector, params)
		w.casts += 1
		local listed = params.FilterDescendantsInstances
		local include = params.FilterType == roblox.Enum.RaycastFilterType.Include
		local best, found = math.huge, nil
		for _, wall in w.walls do
			local share = (wall.z - from.Z) / vector.Z
			if share >= 0 and share <= 1 and share < best and include == (table.find(listed, wall.instance) ~= nil) then
				best, found = share, wall.instance
			end
		end
		local g = w.guardian
		if g and g.solid and include == (table.find(listed, g.model) ~= nil) then
			local along = (g.middle - from):Dot(vector.Unit)
			local aside = (from + vector.Unit * along - g.middle).Magnitude
			local share = (along - math.sqrt(math.max(g.body ^ 2 - aside ^ 2, 0))) / vector.Magnitude
			if aside <= g.body and share >= 0 and share <= 1 and share < best then
				best, found = share, g.part
			end
		end
		return if found then { Position = from + vector * best, Instance = found } else nil
	end

	-- the part a mineral or, by its name, an Energy Crystal is clicked by, which is not seen
	function w.unseen(z, name)
		local part = Client.instance("Part")
		part.Name = name or "quartz"
		part.Transparency = 1
		part.GetAttribute = function(_, attribute)
			return if attribute == "MineralId" and part.Name == "quartz" then "quartz" else nil
		end
		part.FindFirstAncestorOfClass = function() end
		table.insert(w.walls, { z = z, instance = part })
	end

	-- in the way of bolts, or inside `figure`, which is somebody without a player
	function w.wall(z, figure)
		local part = Client.instance("Part")
		part.FindFirstAncestorOfClass = function()
			return figure
		end
		table.insert(w.walls, { z = z, instance = figure or part })
		if figure then
			figure.FindFirstAncestorOfClass = function()
				return figure
			end
		end
	end

	-- body: radius of what a ray hits; it counts as hit up to half its height
	function w.addGuardian(middle, height, body)
		local model = Guns.instance("Model", "Guardian_crystal", w.workspace)
		model.GetPivot = function()
			return CF.new(w.guardian.middle)
		end
		model.GetExtentsSize = function()
			return V.new(height, height, height)
		end
		local part = Client.instance("Part")
		part.FindFirstAncestorOfClass = function()
			return model
		end
		w.guardian = { model = model, middle = middle, body = body, part = part, solid = true }
	end

	-- a player's character at `position`, in the fight, with a gun whose muzzle is at `muzzle`
	function w.fighter(userId, position, muzzle, attributes)
		local character = Guns.instance("Model", "P" .. userId, w.workspace, attributes or { Fighting = "crystal", GunWing = "starter", GunMutation = "normal", GunSlot = 1 })
		local humanoid = Client.instance("Humanoid")
		humanoid.Health = 100
		humanoid.Parent = character
		local root = Client.instance("Part", "HumanoidRootPart")
		root.Position = position
		root.Parent = character
		if muzzle then
			local gun = Client.instance("Model", "Gun")
			gun.Parent = character
			local point = Client.instance("Attachment", "Muzzle")
			point.WorldPosition = muzzle
			point.Parent = gun
		end
		local player = { UserId = userId, Character = character, CharacterAdded = Guns.signal() }
		table.insert(w.players, player)
		return character, player
	end

	w.services = {
		GuiService = w.gui,
		Players = {
			GetPlayers = function()
				return w.players
			end,
			GetPlayerByUserId = function(_, id)
				for _, player in w.players do
					if player.UserId == id then
						return player
					end
				end
				return nil
			end,
		},
		ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function(_, name)
				return w.shared[name]
			end }
		end },
		RunService = { Heartbeat = w.heartbeat },
		UserInputService = { TouchEnabled = options.touch == true },
	}
	w.shared = {
		Catalog = Catalog,
		Format = Format,
		GunRules = GunRules,
		TrailRules = TrailRules,
		WorldLight = WorldLight,
		LeviathanRules = LeviathanRules,
	}
	w.siblings = {
		Sounds = {
			play = function(name)
				table.insert(w.sounds, name)
			end,
			playAt = function(name)
				table.insert(w.sounds, "@" .. name)
			end,
		},
		Ui = {},
		WingLooks = options.looks,
		-- w.leviathan: the balls a shot at the Rift Leviathan can hit
		LeviathanFx = { balls = function()
			return w.leviathan or {}
		end },
		-- w.rolling: the character that rolls
		RollController = { isRolling = function(character)
			return character ~= nil and character == w.rolling
		end },
	}
	w.globals = {
		RaycastParams = { new = function()
			return {}
		end },
		UserSettings = function()
			error("not here")
		end,
		Instance = { new = function(class)
			local inst = Client.instance(class)
			if class == "Trail" then
				inst.Clear = function()
					inst.cleared = (inst.cleared or 0) + 1
				end
			end
			table.insert(w.made, inst)
			return inst
		end },
	}
	w.fx, w.clock = Client.load("src/client/GunFx.luau", {
		workspace = w.workspace,
		services = w.services,
		siblings = w.siblings,
		globals = w.globals,
	})

	-- steps of 1/60 s; `each` runs after every one
	function w.run(seconds, each)
		for _ = 1, math.round(seconds * 60) do
			w.clock.now += 1 / 60
			w.heartbeat.fire(1 / 60)
			if each then
				each()
			end
		end
	end
	function w.count(class)
		local n = 0
		for _, inst in w.made do
			n += if inst.ClassName == class then 1 else 0
		end
		return n
	end
	-- the parts that show
	function w.shown()
		local list = {}
		for _, inst in w.made do
			if inst.ClassName == "Part" and inst.Transparency < 1 then
				table.insert(list, inst)
			end
		end
		return list
	end
	function w.heard(name)
		local n = 0
		for _, sound in w.sounds do
			n += if sound == name then 1 else 0
		end
		return n
	end
	-- impacts heard, of whomever
	function w.hits()
		return w.heard("gun_hit") + w.heard("@gun_hit")
	end
	return w
end

return Guns

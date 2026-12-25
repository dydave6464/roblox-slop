-- A server with the real Flight, Travel, Portals and Discovery, Lune's Roblox datatypes and any
-- number of fake characters. Portals stand where World puts them (see `portals`).
local roblox = require("@lune/roblox")

local Fakes = require("./fakes")
local BossRig = require("../../src/shared/BossRig")
local Catalog = require("../../src/shared/Catalog")
local Explore = require("../../src/shared/Explore")
local FlightRules = require("../../src/shared/FlightRules")
local Format = require("../../src/shared/Format")
local GunRules = require("../../src/shared/GunRules")
local Layout = require("../../src/shared/Layout")
local Profile = require("../../src/shared/Profile")
local Rules = require("../../src/shared/Rules")

local V, CF = roblox.Vector3, roblox.CFrame

local Space = {}

local function tagged(props, attributes)
	function props.GetAttribute(_self, name)
		return attributes[name]
	end
	function props.IsA(_self, class)
		return class == "BasePart"
	end
	function props.IsDescendantOf()
		return true
	end
	return props
end

local function pad(planetId, p)
	return tagged({ CFrame = CF.new(p.x, p.y + 0.5, p.z), Size = V.new(28, 1, 28) }, { PlanetId = planetId })
end

local function portal(placeId, at, p, front, disc)
	local middle = V.new(p.x, p.y + disc.height, p.z)
	return tagged(
		{ CFrame = CF.lookAt(middle, middle - V.new(front.x, 0, front.z)) },
		{ PlaceId = placeId, At = at, Radius = disc.radius, Height = disc.height }
	)
end

-- options: missing = { [planet id] = true } for planets that could not be built
function Space.new(options)
	options = options or {}
	local w = Fakes.new()
	local s = { w = w, fired = {}, toAll = {}, tagged = {}, handlers = {}, asked = {}, trading = {}, profiles = {}, portals = {}, pads = {} }

	table.insert(s.pads, pad("station", Layout.station.pad.pos))
	for _, gate in Layout.station.gates do
		local a = math.rad(gate.angle)
		table.insert(s.portals, portal(gate.planetId, "station", gate.pos, { x = -math.cos(a), z = -math.sin(a) }, Layout.portalDisc.gate))
	end
	for id, planet in Layout.planets do
		if not (options.missing and options.missing[id]) then
			local home = Layout.returnPortal(id)
			table.insert(s.pads, pad(id, planet.pad.pos))
			table.insert(s.portals, portal("station", id, home.pos, home.facing, Layout.portalDisc.home))
		end
	end

	local workspace = {
		FindFirstChildWhichIsA = function()
			return nil
		end,
		FallenPartsDestroyHeight = -10000,
		GetServerTimeNow = function()
			return w.now
		end,
	}
	local changed, loaded = {}, {}
	local data = w.Data
	data.get = function(player)
		return s.profiles[player]
	end
	data.onChanged = function(f)
		table.insert(changed, f)
	end
	data.onLoaded = function(f)
		table.insert(loaded, f)
	end
	data.changed = function(player)
		for _, f in changed do
			f(player, s.profiles[player])
		end
	end

	local siblings: any = {
		Ground = { await = function(at, limit) -- s.ground(at, limit) answers instead, or else all of it is written
			return if s.ground then s.ground(at, limit) else true
		end },
		Trade = {
			isTrading = function(player)
				return s.trading[player] == true
			end,
		},
	}
	local shared: any = { AttackZones = require("../../src/shared/AttackZones"), BossRig = BossRig, Catalog = Catalog, Explore = Explore, FlightRules = FlightRules, Format = Format, GunRules = GunRules, Layout = Layout, LeviathanRules = require("../../src/shared/LeviathanRules"), Rules = Rules, WorldLight = require("../../src/shared/WorldLight") }
	shared.WaitForChild = function(_self, name)
		return shared[name]
	end
	local function event(name)
		return {
			FireClient = function(_self, player, ...)
				table.insert(s.fired, { name = name, player = player, args = { ... } })
			end,
			FireAllClients = function(_self, ...)
				table.insert(s.toAll, { name = name, at = w.now, args = { ... } })
			end,
		}
	end
	local services: any = {
		Siblings = siblings,
		CollectionService = {
			GetTagged = function(_self, tag)
				return if tag == "LandingPad" then s.pads elseif tag == "Portal" then s.portals else s.tagged[tag] or {}
			end,
		},
		ReplicatedStorage = {
			Shared = shared,
			WaitForChild = function()
				return shared
			end,
		},
		Remotes = {
			event = event,
			fast = event,
			handle = function(name, f)
				s.handlers[name] = f
			end,
			on = function(name, f)
				s.handlers[name] = f
			end,
		},
	}
	local globals = { Vector3 = V, CFrame = CF, workspace = workspace, Random = { new = function() end } }
	s.services, s.siblings = services, siblings -- to add to, before a module is loaded
	-- Another server module next to these; `more` are globals only it needs.
	function s.load(name, more, inside)
		local all = table.clone(globals)
		for k, v in more or {} do
			all[k] = v
		end
		if name == "Boss" then -- its own parts, which see the same world
			siblings.BossAttacks, siblings.GuardianModels = s.load("BossAttacks", more), s.load("GuardianModels", more)
			siblings.DeviceShares = s.load("DeviceShares", more)
		end
		return w.load(`src/server/{name}.luau`, services, all, inside)
	end
	for _, name in { "Travel", "Flight", "Portals", "Discovery" } do
		siblings[name] = s.load(name)
		s[name] = siblings[name]
	end

	-- What the client was told by one event, oldest first.
	function s.told(player, name)
		local list = {}
		for _, f in s.fired do
			if f.player == player and f.name == name then
				table.insert(list, f.args[1])
			end
		end
		return list
	end

	-- A new body for the player at `position`, as the engine makes one.
	function s.spawn(player, position)
		local root = {
			Anchored = false,
			Position = position,
			CFrame = CF.new(position),
			Size = V.new(2, 2, 1),
			IsA = function()
				return true
			end,
		}
		local died = {}
		local humanoid = {
			Health = 100,
			HipHeight = 2,
			WalkSpeed = 16,
			JumpHeight = 7.2,
			UseJumpPower = true,
			IsA = root.IsA,
			Died = {
				Connect = function(_self, f)
					table.insert(died, f)
				end,
			},
			die = function()
				for _, f in died do
					f()
				end
			end,
		}
		local character = { Parent = workspace, attributes = {}, ChildAdded = { Connect = function() end } }
		function character.FindFirstChild(_self, name)
			return if name == "HumanoidRootPart" then root else nil
		end
		function character.WaitForChild(_self, name)
			return if name == "Humanoid" then humanoid elseif name == "RightHand" then nil else root -- it has no hands
		end
		function character.FindFirstChildOfClass()
			return humanoid
		end
		function character.PivotTo(_self, cframe)
			root.Position, root.CFrame = cframe.Position, cframe
		end
		local watching = {}
		function character.SetAttribute(_self, name, value)
			local changed = character.attributes[name] ~= value
			character.attributes[name] = value
			for _, f in if changed then watching[name] or {} else {} do
				f()
			end
		end
		function character.GetAttribute(_self, name)
			return character.attributes[name]
		end
		function character.GetAttributeChangedSignal(_self, name)
			return { Connect = function(_signal, f)
				watching[name] = watching[name] or {}
				table.insert(watching[name], f)
			end }
		end
		player.Character = character
		for _, f in player.spawned do
			f(character)
		end
	end

	-- The player's data has arrived.
	function s.loaded(player, profile)
		s.profiles[player] = profile
		for _, f in loaded do
			f(player, profile)
		end
	end

	-- s.loading: seconds the area takes, "never" or "fails". again: the player who comes back; their data is not
	-- there before s.loaded.
	function s.join(position, profile, again)
		local player = w.newPlayer(if again then again.UserId else #w.players + 1)
		player.spawned = {}
		player.CharacterAdded = {
			Connect = function(_self, f)
				table.insert(player.spawned, f)
			end,
		}
		function player.RequestStreamAroundAsync(_self, at, limit)
			table.insert(s.asked, { player = player, at = at, limit = limit })
			if s.loading == "fails" then
				error("no streaming")
			elseif s.loading == "never" then
				w.wait(1000)
			elseif s.loading then
				w.wait(s.loading)
			end
		end
		if not again then
			s.profiles[player] = profile or Profile.new()
		end
		player.Parent.GetPlayerByUserId = function(_self, id)
			local found = w.players[id]
			return if found and found.Parent then found else nil
		end
		player.Parent.PlayerAdded.Fire(player)
		if not again then
			s.loaded(player, s.profiles[player])
		end
		s.spawn(player, V.new(0, 504, 0))
		w.advance(0.5)
		if position then
			s.Flight.teleport(player, CF.new(position))
			w.advance(0.5)
		end
		return player
	end
	function s.root(player)
		return player.Character:FindFirstChild("HumanoidRootPart")
	end
	function s.at(player)
		return s.root(player).Position
	end
	-- The client moves its own character; the server's hold does not let it.
	function s.moveTo(player, position)
		local root = s.root(player)
		if not root.Anchored then
			root.Position, root.CFrame = position, CF.new(position)
		end
	end
	function s.fly(player, velocity, seconds)
		for _ = 1, math.floor(seconds * 20 + 0.5) do
			s.moveTo(player, s.at(player) + velocity * 0.05)
			w.advance(0.05)
		end
	end
	function s.defeat(player)
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		humanoid.Health = 0
		humanoid.die()
	end
	-- The portal at `at` that leads to `placeId`.
	function s.portal(at, placeId)
		for _, p in s.portals do
			if p:GetAttribute("At") == at and p:GetAttribute("PlaceId") == placeId then
				return p
			end
		end
		return nil
	end

	function s.start()
		for _, name in { "Travel", "Flight", "Discovery", "Portals" } do
			s[name].start()
		end
		return s
	end
	return s
end

-- A profile that has been on these planets; `unlocked` also pays for Volcanic.
function Space.profile(visited, unlocked)
	local profile = Profile.new()
	for _, id in visited do
		profile.places[id] = true
	end
	profile.unlocked.volcanic = unlocked or nil
	return profile
end

return Space

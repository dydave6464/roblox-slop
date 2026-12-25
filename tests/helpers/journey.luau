-- A whole game for one player: the real services of the server (helpers/space) and the real modules of the interface
-- (helpers/map_client), joined by their remotes, with what World builds that the first steps need. And a player who
-- reads only the goal line, the arrow of the tracker, the button that glows and the prompts in reach.
local roblox = require("@lune/roblox")

local Client = require("./map_client")
local Space = require("./space")
local Assets = require("../../src/shared/Assets")
local Bonus = require("../../src/shared/Bonus")
local Catalog = require("../../src/shared/Catalog")
local Daily = require("../../src/shared/Daily")
local Families = require("../../src/shared/Families")
local FirstFlight = require("../../src/shared/FirstFlight")
local Layout = require("../../src/shared/Layout")
local MapView = require("../../src/shared/MapView")
local MineRules = require("../../src/shared/MineRules")
local PlotIncome = require("../../src/shared/PlotIncome")
local Profile = require("../../src/shared/Profile")
local Quests = require("../../src/shared/Quests")
local Rewards = require("../../src/shared/Rewards")
local Rules = require("../../src/shared/Rules")
local SpaceWeather = require("../../src/shared/SpaceWeather")

local V, CF = roblox.Vector3, roblox.CFrame
local STEP = 0.1
local CLOCK = 1000 -- how far the client's GetServerTimeNow is ahead of its os.clock
local WALK = 16
local HEIGHT = 3 -- of the body's middle over the ground
local CRUISE = 60 -- so high over it on the way
local SEES = 160 -- studs at which a crystal is seen for one

local MODULES = {
	"Sounds", "Hud", "Inventory", "PlotUi", "StoreUi", "RewardsUi", "GoalLine", "Tracker", "StarMap", "EventUi", "DiscoveryTitle",
	"TradeUi", "MineBar", "BossFx", "FriendsTag", "FlightController", "MeditationController", "ShopUi", "FirstFlightUi",
}

local function vector(p, up: number?)
	return V.new(p.x, p.y + (up or 0), p.z)
end

local function signal()
	return { Connect = function()
		return { Disconnect = function() end }
	end }
end

-- Something World has built, for the services.
local function thing(cframe, size, attributes)
	local one: any = { CFrame = cframe, Position = cframe.Position, Size = size or V.new(4, 4, 4), Parent = "world", isInstance = true, Destroying = signal(), Transparency = 0 }
	function one.IsA(_self, class)
		return class == "BasePart"
	end
	function one.IsDescendantOf()
		return true
	end
	function one.GetDescendants()
		return {}
	end
	function one.GetPivot()
		return cframe
	end
	function one.GetAttribute(_self, name)
		return attributes[name]
	end
	function one.SetAttribute(_self, name, value)
		attributes[name] = value
		if one.mirror then
			one.mirror:SetAttribute(name, value)
		end
	end
	function one.FindFirstChild() end
	return one
end

local function guardian()
	local root = thing(CF.new(), nil, {})
	local model: any = {}
	function model.IsA(_self, class)
		return class == "Model"
	end
	function model.FindFirstChild()
		return root
	end
	function model.GetDescendants()
		return {}
	end
	function model.SetAttribute() end
	function model.PivotTo() end
	function model.Destroy() end
	model.Clone = guardian
	return model
end

---------------------------------------------------------------- the server
local function buildWorld(s)
	local planet = Layout.planets.crystal
	local things = { OreNode = {}, EnergyNode = {}, HiddenSpot = {}, PlotPanel = {}, PlotCube = {} }
	for tier, list in planet.nodes do
		for _, p in list do
			local attributes: any = { PlanetId = "crystal" }
			if tier ~= "energy" then
				attributes.MineralId = Catalog.planets.crystal.minerals[tier]
			end
			table.insert(things[if tier == "energy" then "EnergyNode" else "OreNode"], thing(CF.new(vector(p, 2)), V.new(4, 5, 4), attributes))
		end
	end
	for _, places in { planet.regions, planet.wilds.sights } do
		for _, place in places do
			for tier, list in place.nodes do
				for _, p in list do
					local attributes = { PlanetId = "crystal", MineralId = Catalog.planets.crystal.minerals[tier] or Catalog.planets.crystal[tier] }
					table.insert(things.OreNode, thing(CF.new(vector(p, 2)), V.new(4, 5, 4), attributes))
				end
			end
		end
	end
	things.Merchant = { thing(CF.new(vector(planet.merchant.pos, 1)), nil, {}) }
	things.PickaxeShop = { thing(CF.new(vector(Layout.station.shops.pickaxe.pos, 1)), nil, {}) }
	things.SummonDevice = { thing(CF.new(vector(planet.device.pos, 1)), nil, { PlanetId = "crystal" }) }
	local ground = vector(planet.arena.center, planet.arena.height)
	things.Arena = { thing(CF.new(ground), nil, { PlanetId = "crystal", Radius = planet.arena.radius, TopY = ground.Y }) }
	local ring = Layout.station.plotRing
	local pivot = CF.new(0, ring.y, ring.radius) -- its front looks at the station
	local plot = thing(pivot, nil, { PlotIndex = 1 })
	local platform = thing(pivot, V.new(56, 2, 36), {})
	local cubes = {}
	for k = 1, Catalog.constants.plotCubesPass do
		cubes[k] = thing(pivot * CF.new((k - 3.5) * 9, 5, 4), nil, { Cube = k })
		table.insert(things.PlotCube, cubes[k])
	end
	function plot.FindFirstChild(_self, name)
		return if name == "Platform" then platform else nil
	end
	function plot.GetDescendants()
		return cubes
	end
	things.Plot = { plot }
	things.PlotPanel = { thing(pivot * CF.new(14, 2, -12), nil, {}) }
	for tag, list in things do
		s.tagged[tag] = list
	end
	return things, pivot
end

local function newServer(started: number)
	local s = Space.new()
	local w = s.w
	w.now = started
	local listeners = {}
	local remotes = s.services.Remotes
	function remotes.on(name, f)
		listeners[name] = listeners[name] or {}
		table.insert(listeners[name], f)
	end
	remotes.fn = function() end
	s.listeners = listeners
	local leaving = {}
	w.Data.onLeaving = function(f)
		table.insert(leaving, f)
	end
	local shared = s.services.ReplicatedStorage.Shared
	for name, module in {
		Assets = Assets, Bonus = Bonus, Daily = Daily, Families = Families, FirstFlight = FirstFlight, MapView = MapView, MineRules = MineRules,
		PlotIncome = PlotIncome, Quests = Quests, Rewards = Rewards, SpaceWeather = SpaceWeather,
	} do
		shared[name] = module
	end
	s.services.RunService = { IsStudio = function()
		return false
	end, Heartbeat = { Connect = function(_self, f)
		s.beat = f
	end } }
	s.services.ServerStorage = { FindFirstChild = function()
		return { FindFirstChild = guardian }
	end }
	function s.services.CollectionService.HasTag(_self, inst, tag)
		return s.tagged[tag] ~= nil and table.find(s.tagged[tag], inst) ~= nil
	end
	function s.services.CollectionService.GetInstanceAddedSignal()
		return signal()
	end
	s.things, s.plot = buildWorld(s)
	local space = {}
	local globals = {
		workspace = {
			FindFirstChildWhichIsA = function() end,
			FallenPartsDestroyHeight = -10000,
			GetServerTimeNow = w.time,
			GetAttribute = function(_self, name)
				return space[name]
			end,
			SetAttribute = function(_self, name, value)
				space[name] = value
			end,
			Raycast = function() end,
		},
		Enum = roblox.Enum,
		Color3 = roblox.Color3,
		RaycastParams = { new = function()
			return {}
		end },
		Random = { new = function()
			return {
				NextNumber = function(_self, low)
					return low or 0.999
				end,
				NextInteger = function(_self, low)
					return low
				end,
			}
		end },
		typeof = function(v)
			return if type(v) == "table" and v.isInstance then "Instance" else typeof(v)
		end,
	}
	for _, name in { "Meditation", "Fights", "Boss", "Rolls", "Mining", "Merchant", "Policy", "Shop", "Plots", "PlotIncome", "MapServer", "FirstFlightServer", "DailyServer", "QuestServer" } do
		s.siblings[name] = if name == "Policy" then { randomRestricted = function()
			return false
		end } else s.load(name, globals, if name == "Boss" then { "planets" } else nil)
	end
	s.start()
	for _, name in { "Meditation", "Boss", "Fights", "Rolls", "Mining", "Merchant", "Shop", "Plots", "PlotIncome", "MapServer", "FirstFlightServer", "DailyServer", "QuestServer" } do
		w.spawn(s.siblings[name].start)
	end
	function s.leave(player)
		for _, f in leaving do
			f(player, s.profiles[player])
		end
		w.leave(player)
	end
	return s
end

---------------------------------------------------------------- the client
-- What the real FlightController does for the screen; the flying itself is done by the player below.
local function flightStub()
	local f = { flying = false }
	local button
	function f.isFlying()
		return f.flying
	end
	function f.isFloating()
		return false
	end
	f.stop, f.setCruise, f.setEnabled, f.block, f.face = function() end, function() end, function() end, function() end, function() end
	function f.set(on)
		f.flying = on
		button.Text = if on then "Land" else "Fly"
		for _, id in f.Ui.view().kind == "mouse" and { "cruise" } or { "cruise", "flyUp", "flyDown" } do
			f.Ui.hudButton(id, if id == "cruise" then "Boost" else "", function() end).Visible = on
		end
		f.Ui.setState({ flying = on })
	end
	function f.start()
		button = f.Ui.hudButton("fly", "Fly", function()
			f.set(not f.flying)
		end)
		f.set(false)
	end
	return f
end

local function newClient(s, player, size)
	local w = s.w
	local flight = flightStub()
	local fight = { on = false, tell = {} }
	local c
	c = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
		Sounds = { play = function() end, playAt = function() end, setBoss = function() end, start = function() end },
		FlightController = flight,
		FightController = {
			isFighting = function()
				return fight.on
			end,
			slots = function()
				return {}
			end,
			onChange = function(f)
				table.insert(fight.tell, f)
			end,
		},
		GunVisuals = { build = function()
			error("no pictures here")
		end },
		BlastController = { screenAim = function() end, onFire = function() end, onHit = function() end },
	} })
	c.now = w.time() - CLOCK
	c.input.KeyboardEnabled = not size[3]
	c.player.UserId = player.UserId
	c.flight, c.fight = flight, fight
	c.Ui = c.load("Ui")
	flight.Ui = c.Ui

	-- what the player can see of the world, for the modules that look for it
	local function mirror(real, tags, parent)
		local model = c.newInstance(if real.Size then "Part" else "Model", tags[1] or "Thing", parent)
		model.CFrame, model.Position, model.Size, model.server = real.CFrame, real.Position, real.Size, real
		for _, name in { "PlanetId", "PlotIndex", "Cube", "OwnerUserId", "OwnerName", "WingType", "Mutation", "Stars", "MineralId" } do
			model:SetAttribute(name, real:GetAttribute(name))
		end
		for _, tag in tags do
			c.collection:AddTag(model, tag)
		end
		return model
	end
	c.prompted = {} -- things with a prompt: { tag, name, prompt, at, reach }
	local function prompted(real, tag, name, reach, parent)
		local model = mirror(real, { tag }, parent)
		local prompt = c.newInstance("ProximityPrompt", "Prompt", model)
		table.insert(c.prompted, { tag = tag, name = name, prompt = prompt, at = real.Position, reach = reach })
	end
	for _, tag in { "OreNode", "EnergyNode" } do
		for _, node in s.things[tag] do
			node.mirror = mirror(node, { tag })
		end
	end
	for _, disc in s.portals do -- no prompt: whoever walks in is on their way
		local to = Layout.places[disc:GetAttribute("PlaceId")]
		local name = if to then string.match(to.name, "^(.-) Planet$") else "Station"
		table.insert(c.prompted, { tag = "Portal", name = name .. " Portal", at = disc.CFrame.Position - V.new(0, disc:GetAttribute("Height") - HEIGHT, 0), reach = 0 })
	end
	prompted(s.things.Merchant[1], "Merchant", "Merchant", 12)
	prompted(s.things.PickaxeShop[1], "PickaxeShop", "Pickaxe Shop", 14)
	prompted(s.things.SummonDevice[1], "SummonDevice", "Summoning Device", 16)
	local real = s.things.Plot[1]
	local plot = mirror(real, { "Plot" })
	real.mirror = plot
	mirror(real:FindFirstChild("Platform"), {}, plot).Name = "Platform"
	prompted(s.things.PlotPanel[1], "PlotPanel", "Plot panel", 16, plot)

	function c.answer(name, ...)
		local handler = s.handlers[name]
		if not handler then
			return nil, "error"
		end
		local args = table.pack(...)
		for i = 1, args.n do
			if type(args[i]) == "table" and getmetatable(args[i]) and args[i].server then
				args[i] = args[i].server
			end
		end
		return handler(player, table.unpack(args, 1, args.n))
	end
	c.load("State").start()
	c.Ui.start()
	for _, name in MODULES do
		c.spawn(c.load(name).start)
	end
	return c
end

---------------------------------------------------------------- the player
local Journey = {}

local function visible(gui)
	local node = gui
	while node and node.ClassName ~= "PlayerGui" do
		if node.ClassName == "ScreenGui" then
			if node.Enabled == false then
				return false
			end
		elseif node.Visible == false then
			return false
		end
		node = node.Parent
	end
	return node ~= nil
end

-- size: { width, height of the interface, touch }. profile: a saved one, or nil for a new player. before(server):
-- what has happened there before the player joins.
function Journey.start(size, profile, started: number?, before: ((any) -> ())?)
	local j: any = { size = size, seen = {}, blind = 0, longest = 0 }
	local s = newServer(started or 0)
	local w = s.w
	if profile then
		profile = Profile.reconcile(profile, w.time())
	end
	local sent = 0 -- of s.fired, what the client has got
	local sentAll = 0
	j.server = s
	local dirty = true
	w.Data.onChanged(function()
		dirty = true
	end)
	if before then
		before(s)
	end
	local player = s.join(nil, profile)
	local c = newClient(s, player, size)
	j.client, j.player, j.profile = c, player, s.profiles[player]

	local function deliver()
		if dirty then
			dirty = false
			c.fire("Profile", Profile.reconcile(Profile.toSave(j.profile), w.time())) -- a copy, as over the network
		end
		while sent < #s.fired do
			sent += 1
			local one = s.fired[sent]
			if one.player == player then
				c.fire(one.name, table.unpack(one.args))
			end
		end
		while sentAll < #s.toAll do
			sentAll += 1
			c.fire(s.toAll[sentAll].name, table.unpack(s.toAll[sentAll].args))
		end
	end
	function j.tick()
		w.advance(STEP)
		s.beat(STEP)
		local at = s.at(player)
		c.stand(at.X, at.Y, at.Z)
		c.camera.CFrame = CF.new(at)
		local fighting = player.Character:GetAttribute("Fighting") ~= nil
		if fighting ~= c.fight.on then
			c.fight.on = fighting
			c.Ui.setState({ fight = fighting, slots = if fighting then 1 else nil })
			for _, f in c.fight.tell do
				f()
			end
		end
		deliver()
		c.advance(STEP)
		c.heartbeat:Fire(STEP)
		c.rendered:Fire(STEP)
	end
	function j.wait(seconds)
		for _ = 1, math.ceil(seconds / STEP) do
			j.tick()
		end
	end
	function j.time()
		return w.now
	end

	---------------------------------------------------------------- eyes
	function j.line(): string?
		local line = c.load("GoalLine").shown()
		if not line then
			return nil
		end
		local label = line:FindFirstChildOfClass("TextLabel")
		for _, one in line:GetChildren() do -- the words, not the pay
			if one.ClassName == "TextLabel" and one.Name ~= "Pay" then
				label = one
			end
		end
		local text = string.gsub(label.Text, "<.->", "")
		return if string.find(text, "done!$") then nil else text -- the green second
	end
	-- the direction in which the arrow leads, and its name; nil when it does not show
	function j.arrow()
		local pill = c.find("Tracker", "Root", "Tracker", "Pill")
		if not pill or not visible(pill) then
			return nil
		end
		local turn = math.rad(pill:FindFirstChild("Gold"):FindFirstChild("Face"):FindFirstChild("Arrow").Rotation)
		return V.new(math.sin(turn), 0, -math.cos(turn)), pill:FindFirstChild("Words"):FindFirstChild("Face"):FindFirstChild("PlaceName").Text
	end
	function j.glowing()
		for _, gui in c.playerGui:GetDescendants() do
			if gui.Name == "Glow" and gui.ClassName == "Frame" and visible(gui) then
				return gui.Parent
			end
		end
		return nil
	end
	function j.button(name, root)
		for _, gui in (root or c.playerGui):GetDescendants() do
			if gui.ClassName == "TextButton" and gui.Name == name and visible(gui) then
				return gui
			end
		end
		return nil
	end
	local function press(name, root)
		local gui = j.button(name, root) or error(`no button {name} to press`, 0)
		gui.Activated:Fire()
		j.wait(0.3)
	end
	j.press = press

	---------------------------------------------------------------- hands and feet
	local function speed(): number
		return if c.flight.flying then Rules.wingStats(Rules.findWing(j.profile, j.profile.equippedWing)).speed * 0.95 else WALK
	end
	-- of the body's middle there: on the ground, hills too, or over it
	local function heightAt(x: number, z: number): number
		local ground = if Layout.onLand("crystal", x, z) then Layout.groundHeight("crystal", x, z) else Layout.station.deckTopY
		return if c.flight.flying then math.max(Layout.station.deckTopY + CRUISE, ground + HEIGHT) else ground + HEIGHT
	end
	local function go(direction, most: number?)
		local at = s.at(player)
		local far = math.min(speed() * STEP, most or math.huge)
		local x, z = at.X + direction.X * far, at.Z + direction.Z * far
		s.moveTo(player, V.new(x, heightAt(x, z), z))
		j.tick()
	end
	-- walks or flies to a spot the player sees
	local function goTo(p, near: number)
		for _ = 1, 3000 do
			local at = s.at(player)
			local way = V.new(p.X - at.X, 0, p.Z - at.Z)
			if way.Magnitude <= near then
				return
			end
			go(way.Unit, way.Magnitude)
			if (s.at(player) - at).Magnitude > 100 then
				return -- a portal has taken them
			end
		end
		error("cannot get there", 0)
	end
	local function land()
		if c.flight.flying then
			press("Hud_fly")
			local at = s.at(player)
			s.moveTo(player, V.new(at.X, heightAt(at.X, at.Z), at.Z))
			j.tick()
		end
	end
	local function usePrompt(tag)
		for _, one in c.prompted do
			if one.tag == tag and (one.at - s.at(player)).Magnitude <= one.reach then
				c.prompts.PromptTriggered:Fire(one.prompt, c.player)
				j.wait(0.5)
				return
			end
		end
		error(`no prompt of {tag} in reach`, 0)
	end
	-- walks to a prompt and uses it, whatever the line says
	function j.use(tag)
		for _, one in s.tagged[tag] do
			land()
			goTo(one.Position, 6)
			j.wait(0.5)
			usePrompt(tag)
			return
		end
	end
	-- what the notice says is easy, once they have read it
	local function advice(): string?
		for _, gui in c.playerGui:GetDescendants() do
			local name = gui.ClassName == "TextLabel" and string.match(gui.Text, "^Too hard for your pickaxe! Try the %l+ (.+)%.$")
			if name and visible(gui) then
				return name
			end
		end
		return nil
	end
	local function mine(tags)
		local best, distance = nil, math.huge
		for _, tag in tags do
			for _, node in s.things[tag] do
				local d = (node.Position - s.at(player)).Magnitude
				local mineral = Catalog.minerals[node:GetAttribute("MineralId")]
				local known = not j.easy or not mineral or mineral.name == j.easy
				if node:GetAttribute("Depleted") ~= true and known and d < distance then
					best, distance = node, d
				end
			end
		end
		if not best then
			j.wait(1)
			return
		end
		if distance > SEES then
			error(`the line speaks of crystals, and the next one is {math.round(distance)} studs away`, 0)
		end
		goTo(best.Position, 6)
		for _ = 1, 60 do
			if best:GetAttribute("Depleted") == true or Rules.backpackCount(j.profile) >= Rules.backpackCapacity(j.profile) then
				break
			end
			c.load("MineBar").struck(best.mirror)
			for _, f in s.listeners.MineHit do
				f(player, best)
			end
			j.wait(0.5)
			local easy = advice()
			if easy and easy ~= j.easy then
				j.easy = easy
				break
			end
		end
	end
	local function close()
		c.Ui.closeAll()
		j.wait(0.3)
	end

	-- One thing that a player does who only does what the line says.
	local function obey(text)
		local function has(part)
			return string.find(text, part, 1, true) ~= nil
		end
		local glow = j.glowing()
		if has("Tap Fly") or has("Press F") then
			if not glow or glow.Name ~= "Hud_fly" then
				error("Fly does not glow", 0)
			end
			press("Hud_fly")
			return
		end
		if has("on the map") then
			if not glow or glow.Name ~= "Hud_map" then
				error("Map does not glow", 0)
			end
			press("Hud_map")
			local planet = string.match(text, "^Track (.+) on the map$")
			for _, gui in c.find("Window_StarMap"):GetDescendants() do
				if gui.ClassName == "TextLabel" and gui.Text == planet and visible(gui) then
					local card = gui
					while card and card.Name ~= "Card" do
						card = card.Parent
					end
					if card and j.button("Button", card) and j.button("Button", card).Text == "Track" then
						press("Button", card)
						close()
						return
					end
				end
			end
			error("the map does not offer it", 0)
		end
		local direction, name = j.arrow()
		if direction then
			for _, one in c.prompted do -- they see it already, and come down
				if (one.at - s.at(player)).Magnitude <= 90 and string.sub(one.name, -#name) == name then -- a phone may leave out the first words
					land()
					goTo(one.at, 6)
					j.wait(0.5)
					return
				end
			end
			for _, tag in { "OreNode", "EnergyNode" } do
				for _, node in s.things[tag] do
					local mineral = Catalog.minerals[node:GetAttribute("MineralId")]
					local way = node.Position - s.at(player)
					if (if mineral then mineral.name else "Energy Crystal") == name and way.Magnitude <= SEES and way.Unit:Dot(direction) > 0.7 and node:GetAttribute("Depleted") ~= true then
						land()
						goTo(node.Position, 6)
						return
					end
				end
			end
			if not c.flight.flying and not has("Merchant") then
				press("Hud_fly") -- they know by now how to get somewhere
			end
			go(direction)
			return
		elseif has("Fly to the") or has("Go to the arena") then
			j.wait(0.5) -- the arrow comes in a moment
			return
		elseif has("Follow the arrow") or has("Go to Crystal Planet and") or has("on Crystal Planet") then
			local at = s.at(player)
			go(V.new(1, 0, 0) * math.sign(Layout.places.crystal.center.x - at.X)) -- straight on, the planet is before their eyes
			return
		end
		land()
		if has("Plot and") then
			if not glow or glow.Name ~= "Hud_plot" then
				error("Plot does not glow", 0)
			end
			glow.Activated:Fire()
			j.wait(3)
		elseif has("crystal and hold") then
			mine({ "OreNode", "EnergyNode" })
		elseif has("Mine Energy Crystals") then
			mine({ "EnergyNode" })
		elseif has("Mine crystals") or has("Mine and sell") then
			mine({ "OreNode" })
		elseif has("Sell your crystals to the Merchant") then
			usePrompt("Merchant")
			press("Sell")
			j.wait(0.5)
			close()
		elseif has("Pickaxe Shop") then
			usePrompt("PickaxeShop")
			press("Buy", j.card("Card_iron"))
			j.wait(0.5)
			close()
		elseif has("open your plot") or has("Open plot") then
			usePrompt("PlotPanel")
			j.place()
			close()
		elseif has("Step on the plate") then
			local plate = s.plot * CF.new(Layout.plotPlate.x, HEIGHT, Layout.plotPlate.z)
			goTo(plate.Position, 1)
			j.wait(1)
		elseif has("into the Summoning Device") then
			usePrompt("SummonDevice")
		else
			j.wait(0.5) -- "is coming", "must charge"
		end
	end
	function j.card(name)
		for _, gui in c.playerGui:GetDescendants() do
			if gui.Name == name and visible(gui) then
				return gui
			end
		end
		return error(`no {name} here`, 0)
	end
	-- in the window of the plot: the first empty cube, the first wing, "Place"
	function j.place()
		local empty = nil
		for _, gui in c.playerGui:GetDescendants() do
			if not empty and gui.ClassName == "TextLabel" and gui.Text == "Empty" and visible(gui) then
				empty = gui
			end
		end
		while empty and empty.ClassName ~= "TextButton" do
			empty = empty.Parent
		end
		if not empty then
			error("no empty cube", 0)
		end
		empty.Activated:Fire()
		j.wait(0.3)
		press("Tile", j.card("Grid"))
		press("Place")
		j.wait(0.5)
	end

	-- Plays until done(profile), or gives up after so many seconds.
	function j.play(done, most: number)
		local ends = j.time() + most
		while not done(j.profile) do
			if j.time() > ends then
				error(`after {most} s still: "{j.line() or "no line"}"`, 0)
			end
			local text = j.line()
			if c.fight.on then
				local boss = s.siblings.Boss.inside.planets.crystal
				if boss.state == "active" then
					for _, f in s.listeners.Blast do
						f(player, boss.pos)
					end
				end
				j.blind = 0
				j.wait(0.2)
			elseif text then
				if j.seen[#j.seen] ~= text then
					table.insert(j.seen, text)
				end
				if j.onLine then
					j.onLine(text)
				end
				j.longest, j.blind = math.max(j.longest, j.blind), 0
				obey(text)
			elseif c.Ui.anyOpen() then
				j.offered = j.offered or (c.load("UiWindow").shown())
				close() -- something came by itself
			else
				j.blind += STEP
				if j.blind > 15 then
					error(`nothing says what to do after "{j.seen[#j.seen]}"`, 0)
				end
				j.tick()
			end
		end
	end
	-- Leaves; answers what is saved, and the clock.
	function j.leave()
		s.leave(player)
		return Profile.toSave(j.profile), w.now
	end
	function j.troubles(): string
		return table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ") .. table.concat(c.errors, "; ") .. table.concat(c.warnings, "; ")
	end
	j.wait(1)
	return j
end

return Journey

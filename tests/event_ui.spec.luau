-- src/client/EventUi.luau: the Nomad's window, the banner and the button of an event on a fake client; the meteor
-- warnings and the coming and going of the ship with a stand-in interface.
local roblox = require("@lune/roblox")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local EventRules = require("../src/shared/EventRules")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Profile = require("../src/shared/Profile")

local V, CF = roblox.Vector3, roblox.CFrame
local BASE = 1_700_000_000
local SHIP = V.new(1800, 500, 0)

local function offerOf(kind)
	for seed = 0, 200 do
		local offer = Explore.nomadStock(seed)
		if offer.kind == kind then
			return offer
		end
	end
	error("no " .. kind)
end

local function setup(running)
	local w = Fakes.new()
	local s = { w = w, sounds = {}, hums = {}, parts = {}, calm = false }
	local listeners = {}
	local function event(name)
		return {
			OnClientEvent = {
				Connect = function(_, f)
					listeners[name] = f
				end,
			},
		}
	end
	function s.fire(name, value)
		w.spawn(listeners[name], value)
	end
	local ship = { ship = true, PrimaryPart = "counter", IsA = function(_, class)
		return class == "Model"
	end }
	local player = {
		Character = {
			FindFirstChild = function()
				return { Position = SHIP }
			end,
		},
	}
	local function nothing() end
	local Ui = { window = nothing, addPage = nothing, notify = nothing, banner = nothing, setEvent = nothing }
	local shared = { Assets = Assets, Catalog = Catalog, EventRules = EventRules, Format = Format, Layout = Layout, MapView = MapView }
	function shared.WaitForChild(_, name)
		return shared[name]
	end
	local function play(name)
		table.insert(s.sounds, name)
	end
	local module = w.load("src/client/EventUi.luau", {
		CollectionService = {
			HasTag = function(_, inst, tag)
				return inst == ship and tag == "NomadShip"
			end,
			GetTagged = function()
				return {}
			end,
			GetInstanceAddedSignal = function(_, tag)
				return { Connect = function(_, f)
					assert(tag == "NomadShip")
					function s.shipStreamsIn()
						f(ship)
					end
				end }
			end,
		},
		Debris = { AddItem = function() end },
		GuiService = setmetatable({}, {
			__index = function()
				return s.calm
			end,
		}),
		Players = { LocalPlayer = player },
		ProximityPromptService = {
			PromptTriggered = {
				Connect = nothing,
			},
		},
		ReplicatedStorage = {
			WaitForChild = function()
				return shared
			end,
		},
		TweenService = {
			Create = function()
				return { Play = function() end }
			end,
		},
	}, {
		workspace = {
			CurrentCamera = { CFrame = CF.new(SHIP) },
			GetServerTimeNow = function()
				return BASE + w.now
			end,
		},
		typeof = roblox.typeof or function(v)
			return if type(v) == "userdata" then "Vector3" else type(v)
		end,
		Vector3 = V,
		CFrame = CF,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		TweenInfo = { new = function() end },
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		Instance = {
			new = function(class)
				local inst = { class = class, Parent = nil }
				table.insert(s.parts, inst)
				return inst
			end,
		},
		script = {
			Parent = {
				Remotes = {
					event = event,
					fn = function(name)
						return {
							InvokeServer = function()
								assert(name == "GetSpaceEvent")
								return running
							end,
						}
					end,
				},
				Sounds = {
					play = play,
					playAt = play,
					attach = function(name, part)
						table.insert(s.hums, { name, part })
					end,
				},
				State = {
					onChange = nothing,
				},
				Ui = Ui,
				UiKit = {},
			},
		},
	})
	w.spawn(module.start)
	function s.clean()
		if #w.errors > 0 then
			error(w.errors[1])
		end
	end
	return s
end

local function nomad(offer, id)
	return { kind = "nomad", startsAt = BASE, endsAt = BASE + 300, pos = SHIP, visitId = id or "v", offer = offer }
end

-- the whole interface on a fake client; the ship stands at the player
local function open(size, running, map)
	local s = { bought = {}, map = {}, answer = { true }, profile = Profile.new() }
	local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
		Sounds = { play = function() end, playAt = function() end, attach = function() end },
		StarMap = if map == "real" then nil else { track = function(id)
			table.insert(s.map, id)
		end },
	} })
	s.w = w
	function w.answer(name, visitId)
		if name == "GetSpaceEvent" then
			return running
		elseif name == "NomadBuy" then
			table.insert(s.bought, visitId)
			return table.unpack(s.answer)
		end
		return true
	end
	s.Ui = w.load("Ui")
	w.load("State").start()
	function s.send()
		w.fire("Profile", s.profile)
	end
	s.send()
	w.spawn(w.load("EventUi").start)
	function s.trigger()
		w.prompt("NomadShip")
		w.advance(0.05)
	end
	function s.isOpen()
		local window = w.find("Window_Nomad")
		return window ~= nil and window.Enabled ~= false and s.Ui.anyOpen()
	end
	-- a gui by its name, in one of the ScreenGuis
	function s.part(screen, name)
		local root = w.find(screen)
		for _, gui in if root then root:GetDescendants() else {} do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	-- the words on a gui and in it
	function s.words(gui)
		local out = {}
		for _, item in if gui then gui:GetDescendants() else {} do
			if item.ClassName == "TextLabel" and item.Text ~= "" and item.Visible then
				table.insert(out, item.Text)
			end
		end
		return table.concat(out, " | ")
	end
	function s.says(text)
		return string.find(s.words(s.part("Window_Nomad", "Body")), text, 1, true) ~= nil
	end
	function s.buys(text)
		return string.find(s.words(s.part("Window_Nomad", "Buy")), text, 1, true) ~= nil
	end
	function s.tap()
		s.part("Window_Nomad", "Buy").Activated:Fire()
	end
	function s.toast(text)
		return string.find(s.words(w.find("Toasts")), text, 1, true) ~= nil
	end
	-- the event button, if it shows
	function s.button()
		for _, gui in w.playerGui:GetDescendants() do
			if gui.Name == "Hud_event" and gui.Visible then
				return gui
			end
		end
		return nil
	end
	function s.clean()
		if #w.errors + #w.warnings > 0 then
			error(w.errors[1] or w.warnings[1])
		end
	end
	return s
end

local function visit(offer, id)
	return { kind = "nomad", startsAt = 1100, endsAt = 1400, pos = V.new(0, 500, 0), visitId = id or "v", offer = offer }
end

local DESKTOP = { 1280, 662, false }
local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 } }

return function(t)
	t.describe("The Nomad's window", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: shows the goods, the time and the price, each in its place`, function()
				for _, kind in { "wing", "material", "fragment" } do
					for _, rich in { true, false } do
						local offer = offerOf(kind)
						local s = open(size, visit(offer))
						s.profile.coins, s.profile.auraPoints = if rich then 1e30 else 0, if rich then 1e6 else 0
						s.send()
						s.trigger()
						t.expect(s.isOpen()).toBe(true)
						t.expect(s.says(offer.name)).toBe(true)
						t.expect(s.says("5:00")).toBe(true)
						local body = s.w.box(s.part("Window_Nomad", "Body"))
						local boxes = {}
						for _, name in { "Goods", "Name", "Time", "What", "Buy" } do
							local gui = s.part("Window_Nomad", name)
							local box = s.w.box(gui)
							boxes[name] = box
							t.expect(box.x >= body.x and box.x + box.w <= body.x + body.w).toBe(true)
							t.expect(box.y >= body.y and box.y + box.h <= body.y + body.h).toBe(true)
							if gui.ClassName == "TextLabel" then
								t.expect(gui.TextSize >= size[4]).toBe(true)
							end
						end
						t.expect(boxes.Goods.x + boxes.Goods.w <= boxes.Name.x).toBe(true)
						t.expect(boxes.Name.y + boxes.Name.h <= boxes.Time.y + 1).toBe(true)
						t.expect(boxes.Time.y + boxes.Time.h <= boxes.What.y + 1).toBe(true)
						t.expect(boxes.What.h > 0 and boxes.What.y + boxes.What.h <= boxes.Buy.y).toBe(true)
						t.expect(boxes.Buy.h >= 48).toBe(true)
						s.clean()
					end
				end
			end)
		end
		t.it("buys only with a second tap", function()
			for _, kind in { "wing", "material", "fragment" } do
				local s = open(DESKTOP, visit(offerOf(kind)))
				s.profile.coins, s.profile.auraPoints = 1e30, 1e6
				s.send()
				s.trigger()
				t.expect(s.buys("Buy")).toBe(true)
				s.tap()
				t.expect(#s.bought).toBe(0)
				t.expect(s.buys("Tap again to buy")).toBe(true)
				-- too late: it has to be confirmed again
				s.w.advance(5)
				t.expect(s.buys("Tap again")).toBe(false)
				s.tap()
				-- the second tap of a double tap is not a confirmation
				s.w.advance(0.3)
				s.tap()
				t.expect(#s.bought).toBe(0)
				t.expect(s.buys("Tap again to buy")).toBe(true)
				s.w.advance(0.2)
				s.tap()
				t.expect(s.bought).toEqual({ "v" })
				t.expect(s.toast("Bought: ")).toBe(true)
				s.profile.nomadVisits = { "v" }
				s.send()
				t.expect(s.buys("Bought")).toBe(true)
				s.tap()
				s.w.advance(1)
				s.tap()
				t.expect(#s.bought).toBe(1)
				s.clean()
			end
		end)
		t.it("explains a refusal", function()
			local s = open(DESKTOP, visit(offerOf("fragment")))
			s.trigger()
			t.expect(s.says("You need")).toBe(true)
			t.expect(s.buys("Need ")).toBe(true)
			s.tap()
			s.w.advance(0.5)
			s.tap()
			t.expect(#s.bought).toBe(0)
			s.profile.coins = 1e30
			s.send()
			s.answer = { false, "too_far" }
			s.tap()
			s.w.advance(0.5)
			s.tap()
			t.expect(s.toast("Move closer to the Nomad.")).toBe(true)
			s.clean()
		end)
		t.it("closes when the ship leaves or the player walks away", function()
			local s = open(DESKTOP, visit(offerOf("material")))
			s.trigger()
			s.w.advance(2)
			t.expect(s.isOpen()).toBe(true)
			s.w.stand(40, 500, 0)
			s.w.advance(1)
			t.expect(s.isOpen()).toBe(false)
			s.trigger()
			t.expect(s.isOpen()).toBe(true)
			s.w.fire("SpaceEvent", nil)
			s.w.advance(1)
			t.expect(s.isOpen()).toBe(false)
			s.trigger()
			t.expect(s.isOpen()).toBe(false)
			-- the next visit shows its own goods
			local offer = offerOf("fragment")
			s.w.fire("SpaceEvent", visit(offer, "w"))
			s.trigger()
			t.expect(s.says(offer.name)).toBe(true)
			s.clean()
		end)
		t.it("is drawn again, still for sale, when the screen becomes another one", function()
			local s = open(DESKTOP, visit(offerOf("wing")))
			s.profile.coins, s.profile.auraPoints = 1e30, 1e6
			s.send()
			s.trigger()
			s.w.input.TouchEnabled = true
			s.w.resize(640, 302)
			s.w.advance(0.5)
			s.tap()
			t.expect(s.buys("Tap again to buy")).toBe(true)
			s.clean()
		end)
	end)

	t.describe("The banner and the button of an event", function()
		local planet = next(Catalog.planets)
		local function shower()
			return { kind = "meteor", startsAt = 1100, endsAt = 1400, planetId = planet }
		end
		local function banner(s)
			return s.w.find("Toasts", "Holder", "Banner")
		end
		t.it("a banner comes first, the button with the time left after it", function()
			for _, case in { { visit(offerOf("material")), "The Nomad", "nomad" }, { shower(), "Meteor Shower", planet } } do
				for _, size in SCREENS do
					local s = open(size)
					t.expect(banner(s)).toBeNil()
					s.w.fire("SpaceEvent", case[1])
					s.w.advance(0.2)
					t.expect(string.find(s.words(banner(s)), case[2], 1, true) ~= nil).toBe(true)
					t.expect(s.button() ~= nil).toBe(false)
					s.w.advance(7)
					t.expect(banner(s)).toBeNil()
					t.expect(s.button() ~= nil).toBe(true)
					s.button().Activated:Fire()
					t.expect(s.map).toEqual({ case[3] })
					s.w.fire("SpaceEvent", nil)
					s.w.advance(0.2)
					t.expect(s.button() ~= nil).toBe(false)
					s.clean()
				end
			end
		end)
		t.it("says which event and where, whole, on every screen, also in flight", function()
			local cases = {}
			for id, def in Catalog.planets do
				local event = shower()
				event.planetId = id
				table.insert(cases, { event, "Meteor Shower", def.name })
			end
			local station = Layout.station.center
			for _, way in { { 1, 0, "east" }, { 1, 1, "south-east" }, { -1, -1, "north-west" }, { 0, -1, "north" } } do
				local event = visit(offerOf("material"))
				event.pos = V.new(station.x + way[1] * 3000, station.y, station.z + way[2] * 3000)
				table.insert(cases, { event, "The Nomad", way[3] })
			end
			for _, size in SCREENS do
				for _, flying in { false, true } do
					for _, case in cases do
						local s = open(size)
						s.Ui.setState({ flying = flying })
						s.w.fire("SpaceEvent", case[1])
						s.w.advance(0.2)
						local face = s.w.box(banner(s))
						for name, text in { Title = case[2], Words = case[3] } do
							local label = s.part("Toasts", name)
							t.expect(string.find(string.lower(label.Text), string.lower(text), 1, true) ~= nil).toBe(true)
							t.expect(label.TextSize >= size[4]).toBe(true)
							local room = s.Ui.sizeOf(label)
							local font = if name == "Title" then "display" else "body"
							local need = s.Ui.textBounds(label.Text, font, label.TextSize, if label.TextWrapped then room.X else nil)
							if need.X > room.X or need.Y > room.Y then
								error(`{size[1]} {flying}: "{label.Text}" needs {need}, has {room}`)
							end
							local box = s.w.box(label)
							t.expect(box.y >= face.y and box.y + box.h <= face.y + face.h).toBe(true)
						end
						local title, words = s.w.box(s.part("Toasts", "Title")), s.w.box(s.part("Toasts", "Words"))
						t.expect(title.y + title.h <= words.y + 1).toBe(true)
						s.clean()
					end
				end
			end
		end)
		t.it("waits for the end of a fight, the button too", function()
			local s = open(DESKTOP)
			s.Ui.setState({ fight = true })
			s.w.fire("SpaceEvent", shower())
			s.w.advance(20)
			t.expect(banner(s)).toBeNil()
			s.Ui.setState({ fight = false })
			s.w.advance(1)
			t.expect(banner(s) ~= nil).toBe(true)
			t.expect(s.button()).toBeNil()
			s.w.advance(6.5)
			t.expect(s.button() ~= nil).toBe(true)
			s.clean()
		end)
		t.it("Track leads there as the map does", function()
			local s = open(DESKTOP, shower())
			s.w.advance(0.2)
			s.part("Toasts", "Action").Activated:Fire()
			t.expect(s.map).toEqual({ planet })
			s.w.advance(1)
			t.expect(banner(s)).toBeNil()
			s.clean()
		end)
		t.it("Track leads the tracker of the real map there, whatever window is open", function()
			for _, case in { { visit(offerOf("material")), "The Nomad" }, { shower(), Catalog.planets[planet].name } } do
				local s = open(DESKTOP, nil, "real")
				s.w.publish("SpaceEvent", "RemoteEvent")
				s.w.load("Tracker").start()
				s.w.load("StarMap").start()
				s.w.stand(20000, 500, 20000)
				s.w.fire("SpaceEvent", case[1])
				s.w.advance(0.2)
				s.part("Toasts", "Action").Activated:Fire()
				s.w.advance(1)
				t.expect(s.part("Tracker", "PlaceName").Text).toBe(case[2])
				t.expect(s.part("Tracker", "Pill").Visible).toBe(true)
				t.expect(s.Ui.anyOpen()).toBe(false)
				s.w.advance(7)
				s.button().Activated:Fire() -- again: it still leads there
				s.w.advance(1)
				t.expect(s.part("Tracker", "Pill").Visible).toBe(true)
				s.clean()
			end
		end)
		t.it("the server's own notice does not repeat it", function()
			local s = open(DESKTOP)
			s.Ui.start()
			s.w.fire("SpaceEvent", shower())
			s.w.fire("Notify", "Meteor Shower on the Crystal Planet!", "info")
			s.w.fire("Notify", "The Nomad is here. See the star map!", "info")
			s.w.advance(0.2)
			t.expect(s.w.find("Toasts", "Holder", "Toast")).toBeNil()
			t.expect(banner(s) ~= nil).toBe(true)
			s.w.fire("Notify", "Something else", "info")
			t.expect(s.toast("Something else")).toBe(true)
			s.clean()
		end)
		t.it("is said once, and not at all for an event that is about to end", function()
			local s = open(DESKTOP, visit(offerOf("material")))
			s.w.advance(8)
			s.w.fire("SpaceEvent", visit(offerOf("material")))
			s.w.advance(0.5)
			t.expect(banner(s)).toBeNil()
			t.expect(s.button() ~= nil).toBe(true)
			local late = open(DESKTOP)
			local short = shower()
			short.endsAt = 1105
			late.w.fire("SpaceEvent", short)
			late.w.advance(0.2)
			t.expect(banner(late)).toBeNil()
			t.expect(late.button() ~= nil).toBe(true)
			late.clean()
			s.clean()
		end)
		t.it("an event that ends before its button leaves none behind", function()
			local s = open(DESKTOP, shower())
			s.w.advance(2)
			s.w.fire("SpaceEvent", nil)
			s.w.advance(10)
			t.expect(s.button() ~= nil).toBe(false)
			s.clean()
		end)
	end)

	t.describe("EventUi", function()
		t.it("shows a meteor's circle, and nothing but that with reduced motion", function()
			local function shown(calm)
				local s = setup(nil)
				s.calm = calm
				s.fire("MeteorImpact", { pos = SHIP, landsAt = BASE + 1.5 })
				local parts = 0
				for _, inst in s.parts do
					if inst.class == "Part" then
						parts += 1
						if inst.Shape == roblox.Enum.PartType.Cylinder then
							-- lying on the ground: its X is its height; Volcanic's lava pools reach 0.75
							t.expect(inst.CFrame.Position.Y - SHIP.Y - inst.Size.X / 2 > 0.75).toBe(true)
						end
						if inst.Shape == roblox.Enum.PartType.Cylinder and parts == 1 then
							t.expect(inst.Size.Y).toBe(EventRules.RADIUS * 2)
						end
					end
				end
				s.w.advance(2)
				for _, inst in s.parts do
					if inst.class == "Part" and inst.Shape == roblox.Enum.PartType.Cylinder then
						t.expect(inst.CFrame.Position.Y - SHIP.Y - inst.Size.X / 2 > 0.75).toBe(true)
					end
				end
				t.expect(s.sounds).toEqual({ "meteor_fall", "meteor_impact" })
				s.fire("MeteorImpact", { pos = SHIP + V.new(9000, 0, 0), landsAt = BASE + 5 })
				s.fire("MeteorImpact", "nonsense")
				s.w.advance(5)
				t.expect(#s.sounds).toBe(2)
				s.clean()
				return parts
			end
			t.expect(shown(true)).toBe(1)
			t.expect(shown(false)).toBe(3)
		end)
		t.it("makes the ship hum whenever it streams in", function()
			local s = setup(nil)
			t.expect(#s.hums).toBe(0)
			s.shipStreamsIn()
			t.expect(s.hums).toEqual({ { "nomad_hum", "counter" } })
			s.clean()
		end)
		t.it("flashes when the ship comes and goes, not for one that was already there", function()
			local s = setup(nomad(offerOf("material")))
			t.expect(s.sounds).toEqual({ "nomad_arrive" }) -- just arrived
			s.fire("SpaceEvent", nomad(offerOf("material")))
			t.expect(#s.sounds).toBe(1)
			s.fire("SpaceEvent", nil)
			t.expect(s.sounds).toEqual({ "nomad_arrive", "nomad_leave" })
			local late = nomad(offerOf("material"))
			late.startsAt = BASE - 100
			t.expect(#setup(late).sounds).toBe(0)
			s.clean()
		end)
	end)
end

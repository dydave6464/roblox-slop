-- The whole screen with the real modules, in every state it can be in: each part stands in its box of UiLayout, no
-- part covers another, and every box that should be filled is. The numbers of the boxes: ui_layout.spec.
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local UiLayout = require("../src/shared/UiLayout")

-- the interface under Roblox's top bar of 58: 1280x720, 1024x768, 800x360, 640x360
local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }
-- slots: of a fight; bar: a guardian is near; planet: which card shows
local STATES = {
	walking = {},
	flying = { flying = true },
	["beside a guardian"] = { bar = true },
	["flying beside a guardian"] = { bar = true, flying = true },
	fighting = { bar = true, slots = 3 },
	["fighting with one weapon"] = { bar = true, slots = 1 },
}
local REAL = {
	"Sounds", "Hud", "Inventory", "PlotUi", "StoreUi", "RewardsUi", "GoalLine", "Tracker", "StarMap", "EventUi", "DiscoveryTitle",
	"TradeUi", "BossFx", "GunUi", "FriendsTag", "FlightController", "MeditationController",
}
-- a box and the part that stands in it: the name of its gui. The buttons of the menu take any of menu1 to menu6.
local PARTS = {
	coins = "coins", aura = "aura", pack = "pack", planet = "planet", boss = "BossBar", goal = "Goal", tracker = "Tracker",
	main = "Hud_fly", cruise = "Hud_cruise", up = "Hud_flyUp", down = "Hud_flyDown", map = "Hud_map", sound = "Hud_sound", event = "Hud_event",
	slot1 = "Slot1", slot2 = "Slot2", slot3 = "Slot3", health = "Health", roll = "Roll", fire = "Fire",
}

return function(t)
	local function start(size)
		local s = { fighting = false, slots = {}, charges = 2 }
		local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
			GunVisuals = { build = function()
				error("no pictures here")
			end },
			FightController = {
				isFighting = function()
					return s.fighting
				end,
				slots = function()
					return s.slots
				end,
				slot = function()
					return 1
				end,
				wanted = function()
					return 1
				end,
				onChange = function(f)
					s.changed = f
				end,
			},
			BlastController = { screenAim = function() end, onFire = function() end, onHit = function() end },
			RollController = { charges = function()
				return 2, 1
			end },
		} })
		s.w = w
		w.input.KeyboardEnabled = not size[3]
		w.publish("SpaceEvent", "RemoteEvent")
		w.load("State").start()
		for _, name in REAL do
			w.spawn(w.load(name).start)
		end
		local pad = Layout.planets.crystal.pad.pos
		w.stand(pad.x + 60, pad.y, pad.z)
		s.pos = roblox.Vector3.new(pad.x + 60, pad.y, pad.z)
		s.profile = Profile.new()
		s.profile.tracked = "volcanic"
		w.fire("Profile", s.profile)
		w.fire("SpaceEvent", { kind = "meteor", startsAt = 1000, endsAt = 1400, planetId = "crystal" })
		w.advance(9) -- past the banner of the event
		return s
	end
	local function enter(s, state)
		local w = s.w
		s.state = state
		if state.bar then
			w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "active", health = 1800, maxHealth = 3000, position = s.pos })
		end
		if state.flying then -- as FlightController does it
			for _, name in { "Hud_cruise", "Hud_flyUp", "Hud_flyDown" } do
				local button = w.find("HudButtons", "Away", name)
				if button then
					button.Visible = true
				end
			end
			w.load("Ui").setState({ flying = true })
		end
		if state.slots then
			for i, wingType in { "starter", "shard", "fire" } do
				if i <= state.slots then
					table.insert(s.slots, { wing = { id = "w" .. i, wingType = wingType, mutation = "normal", stars = 0 }, gunId = GunRules.gunOf(wingType), color = roblox.Color3.new(1, 0, 0) })
				end
			end
			s.fighting = true
			s.changed()
		end
		w.heartbeat:Fire(0.1)
		w.advance(1)
		w.rendered:Fire(1 / 60)
	end
	-- every part that shows: what stands in the root of a layer. Frames that only hold others and Roblox's own are left out.
	local function parts(w)
		local out = {}
		for _, gui in w.playerGui:GetChildren() do
			local root = gui:FindFirstChild("Root")
			if gui.ClassName == "ScreenGui" and gui.Enabled ~= false and root and root.Visible and gui.Name ~= "FriendsTag" then
				for _, part in root:GetChildren() do
					if part:IsA("GuiObject") and part.Visible then
						table.insert(out, { gui = gui.Name, name = part.Name, part = part, box = w.box(part) })
					end
				end
			end
		end
		return out
	end
	local function overlap(a, b)
		return a.x < b.x + b.w - 1 and b.x < a.x + a.w - 1 and a.y < b.y + b.h - 1 and b.y < a.y + a.h - 1
	end
	-- Looks at everything there is: in its box, apart from the others, and no box without its part.
	local function look(s)
		local w = s.w
		local Ui = w.load("Ui")
		local view = Ui.view()
		local shown = parts(w)
		local state = s.state
		local fight = state.slots ~= nil
		local layout = { flying = state.flying, bar = state.bar, fight = if fight then true else nil, slots = state.slots }
		layout.menu = 0
		while Ui.box("menu" .. layout.menu + 1) do
			layout.menu += 1
		end
		if not fight then
			t.expect(layout.menu >= 3).toBe(true)
		end
		local boxes = UiLayout.boxes(view, layout) -- what the modules said about the screen is what is on it
		local filled = {}
		for _, one in shown do
			local own = nil
			for id, box in boxes do
				t.expect(Ui.box(id)).toEqual(box)
				local menu = string.find(id, "^menu") and string.find(one.name, "^Hud_")
				if PARTS[id] == one.name or (menu and math.abs(one.box.x - box.x * view.scale) <= 1 and math.abs(one.box.y - box.y * view.scale) <= 1) or (id == "upper" and one.name == "Hud_meditate") then
					own = id
				end
			end
			if not own then
				error(`{one.gui} shows {one.name}, which has no place now`, 0)
			end
			filled[own] = true
			local at, k = boxes[own], view.scale
			local inside = one.box.x >= at.x * k - 1 and one.box.y >= at.y * k - 1
				and one.box.x + one.box.w <= (at.x + at.w) * k + 1 and one.box.y + one.box.h <= (at.y + at.h) * k + 1
			if not inside then
				error(`{one.name} is not in the box "{own}"`, 0)
			end
			t.expect(one.box.x >= 0 and one.box.y >= 0 and one.box.x + one.box.w <= w.size.X + 1 and one.box.y + one.box.h <= w.size.Y + 1).toBe(true)
		end
		for i, a in shown do
			for j = i + 1, #shown do
				if overlap(a.box, shown[j].box) then
					error(`{a.name} and {shown[j].name} cover each other`, 0)
				end
			end
		end
		for id in boxes do
			-- these wait for something to say
			if not filled[id] and not (id == "toasts" or id == "title" or id == "request") then
				error(`nothing stands in the box "{id}"`, 0)
			end
		end
		return filled
	end

	-- The list of notices: a toast, and on a phone the goal in the same place.
	local function notices(s)
		local w = s.w
		local phone, fight = w.load("Ui").view().kind == "phone", s.state.slots ~= nil
		local function list()
			local out = {}
			for _, item in w.find("Toasts", "Holder"):GetChildren() do
				if item:IsA("GuiObject") and item.Visible then
					out[item.Name] = w.box(item)
				end
			end
			return out
		end
		-- in flight on a narrow phone the tracker leaves a line of two rows no room (goal_line.spec)
		if not fight and not (phone and w.size.X < 700 and s.state.flying) then
			t.expect(list().Goal ~= nil).toBe(phone)
		end
		w.load("Ui").notify("Sold for 5K Coins!", "good")
		w.advance(0.5)
		local now = list()
		t.expect(now.Toast ~= nil).toBe(true)
		for name, box in now do
			t.expect(box.x >= 0 and box.y >= 0 and box.x + box.w <= w.size.X + 1 and box.y + box.h <= w.size.Y + 1).toBe(true)
			for _, part in parts(w) do
				if overlap(box, part.box) then
					error(`{name} covers {part.name}`, 0)
				end
			end
		end
	end

	t.describe("The whole screen", function()
		for _, size in SCREENS do
			for name, state in STATES do
				t.it(`{size[1]}x{size[2] + 58}, {name}: every part stands in its box, and every box has its part`, function()
					local s = start(size)
					enter(s, state)
					look(s)
					notices(s)
					t.expect(table.concat(s.w.errors, "; ") .. table.concat(s.w.warnings, "; ")).toBe("")
				end)
			end
		end
	end)
end

-- The screen of a fight with the real Ui: what it shows, what the keys, the wheel and the buttons do,
-- and that nothing of it stays after the fight.
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local GunRules = require("../src/shared/GunRules")
local Profile = require("../src/shared/Profile")

local E = roblox.Enum

local function open(options)
	options = options or {}
	local s = { robloxHealth = true, fighting = false, slot = 1, selected = {}, presses = {}, releases = 0, rolls = 0, charges = { 2, 1 }, slots = {} }
	for i, wingType in options.wings or { "starter", "shard", "fire" } do
		table.insert(s.slots, { wing = { id = "w" .. i, wingType = wingType, mutation = "normal", stars = 0 }, gunId = GunRules.gunOf(wingType), color = roblox.Color3.new(1, 0, 0) })
	end
	local w
	s.marked = false
	w = Client.new({
		touch = options.touch, width = options.width or 1280, height = options.height or 662,
		stubs = {
			Sounds = { play = function() end },
			BossFx = { isMarked = function(at)
				assert(at.X)
				return s.marked
			end },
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
					return s.slot
				end,
				wanted = function()
					return s.wanted or s.slot
				end,
				select = function(n)
					table.insert(s.selected, n)
					s.wanted = n
				end,
				onChange = function(fn)
					s.changed = fn
				end,
			},
			BlastController = {
				screenAim = function()
					return s.aim
				end,
				onFire = function(fn)
					s.fired = fn
				end,
				onHit = function(fn)
					s.hit = fn
				end,
				press = function(input)
					table.insert(s.presses, input)
				end,
				release = function()
					s.releases += 1
				end,
			},
			RollController = {
				roll = function()
					s.rolls += 1
				end,
				charges = function()
					return s.charges[1], s.charges[2]
				end,
			},
		},
	})
	s.w, s.aim = w, roblox.Vector2.new(300, 200)
	s.frame = w.rendered
	w.load("State").start()
	s.profile = Profile.new()
	w.fire("Profile", s.profile)
	s.Ui = w.load("Ui")
	for _, id in { "fly", "meditate", "plot", "store", "inventory" } do
		s.Ui.hudButton(id, id, function() end)
	end
	local GunUi = w.load("GunUi")
	-- Roblox's own bars, as the real call switches them
	s.coreCalls = {}
	getfenv(GunUi.start).game:GetService("StarterGui").SetCoreGuiEnabled = function(_, kind, on)
		assert(kind == E.CoreGuiType.Health and type(on) == "boolean")
		table.insert(s.coreCalls, on)
		s.robloxHealth = on
	end
	GunUi.start()
	function s.enter()
		s.fighting = true
		s.changed()
	end
	function s.leave()
		s.fighting, s.slot, s.wanted = false, 1, nil
		s.changed()
	end
	-- the server has answered
	function s.take(n)
		s.slot, s.wanted = n, nil
		s.changed()
	end
	function s.key(code, processed)
		w.input.InputBegan:Fire({ KeyCode = code, UserInputType = E.UserInputType.Keyboard }, processed == true)
	end
	function s.wheel(z)
		return w.actions.GunWheel("GunWheel", E.UserInputState.Change, { Position = roblox.Vector3.new(0, 0, z) })
	end
	-- something of the screen of a fight: Slot1, Roll, Fire, Health
	function s.part(name)
		return w.find("GunUi", "Root", name)
	end
	function s.card(n)
		return s.part("Slot" .. n)
	end
	-- something on the plate of a button: GunName, Gun, Cover, CoverText
	function s.on(button, name)
		return button:FindFirstChild("Plate"):FindFirstChild("Face"):FindFirstChild(name)
	end
	function s.cross()
		return w.find("GunCross", "Root", "Middle")
	end
	function s.hud()
		local list = {}
		for _, button in w.find("HudButtons", "Root"):GetChildren() do
			if button.ClassName == "TextButton" and button.Visible then
				table.insert(list, button.Name)
			end
		end
		table.sort(list)
		return table.concat(list, " ")
	end
	-- the slot with the ring
	function s.active()
		local found
		for n in s.slots do
			local ring = s.card(n):FindFirstChild("Plate"):FindFirstChild("Ring")
			if ring and ring.Visible then
				found = if found then "more than one" else n
			end
		end
		return found
	end
	return s
end

return function(t)
	local function clean(s)
		t.expect(table.concat(s.w.errors, "; ")).toBe("")
		t.expect(table.concat(s.w.warnings, "; ")).toBe("")
	end

	t.describe("The screen of a fight", function()
		t.it("goes with a death or a lost character that nobody told of", function()
			local s = open()
			s.enter()
			t.expect(s.Ui.box("title")).toBeNil()
			s.fighting = false
			s.frame:Fire(1 / 60)
			t.expect(s.Ui.box("title") ~= nil and s.Ui.box("slot1") == nil).toBe(true)
			t.expect(s.w.find("GunUi").Enabled or s.w.find("GunCross").Enabled).toBe(false)
			t.expect(s.robloxHealth and s.w.input.MouseIconEnabled).toBe(true)
			t.expect(#s.frame.handlers).toBe(0)
			clean(s)
		end)
		t.it("comes with the fight and leaves with it, and costs nothing outside", function()
			local s = open()
			t.expect(s.card(1)).toBeNil()
			t.expect(#s.frame.handlers).toBe(0)
			local before = s.hud()
			for _ = 1, 2 do
				s.enter()
				t.expect(#s.frame.handlers).toBe(1)
				t.expect(s.w.find("GunUi").Enabled).toBe(true)
				t.expect(s.w.find("GunCross").Enabled).toBe(true)
				t.expect(s.w.input.MouseIconEnabled).toBe(false)
				t.expect(s.Ui.box("tracker")).toBeNil() -- it stands where the slots do
				t.expect(s.part("Roll").Visible and s.part("Health").Visible).toBe(true)
				t.expect(s.part("Fire")).toBeNil() -- the mouse fires
				t.expect(s.hud()).toBe("")
				t.expect(s.robloxHealth).toBe(false)
				t.expect(s.Ui.box("goal")).toBeNil()
				s.leave()
				t.expect(#s.frame.handlers).toBe(0)
				t.expect(s.w.find("GunUi").Enabled).toBe(false)
				t.expect(s.w.find("GunCross").Enabled).toBe(false)
				t.expect(s.w.input.MouseIconEnabled).toBe(true)
				t.expect(s.Ui.box("tracker") ~= nil).toBe(true)
				t.expect(s.part("Roll").Visible or s.part("Health").Visible or s.card(1).Visible).toBe(false)
				t.expect(s.robloxHealth).toBe(true)
				t.expect(s.Ui.box("goal") ~= nil).toBe(true)
				t.expect(s.hud()).toBe(before)
				t.expect(next(s.w.actions)).toBeNil()
			end
			clean(s)
		end)
		t.it("switches Roblox's own health bar off once and on again once", function()
			local s = open()
			t.expect(s.coreCalls).toEqual({})
			s.enter()
			s.frame:Fire(1 / 60)
			s.take(2)
			t.expect(s.coreCalls).toEqual({ false })
			s.leave()
			t.expect(s.coreCalls).toEqual({ false, true })
			s.enter()
			s.leave()
			t.expect(s.coreCalls).toEqual({ false, true, false, true })
		end)
		t.it("shows the name and key of every gun, and a ring round the chosen one", function()
			local s = open()
			s.enter()
			t.expect(s.on(s.card(1), "GunName").Text).toBe("Blade Rifle")
			t.expect(s.on(s.card(2), "GunName").Text).toBe("Lance") -- the whole name is too long here
			t.expect(s.card(3):FindFirstChild("Key"):FindFirstChild("Face"):FindFirstChild("Text").Text).toBe("3")
			t.expect(s.active()).toBe(1)
			for i = 1, 3 do
				t.expect(s.w.box(s.card(i))).toEqual({ x = 396 + (i - 1) * 171, y = 544, w = 146, h = 103 })
			end
			clean(s)
		end)
		t.it("shows a blast until the picture of the gun is there", function()
			local s = open()
			s.enter()
			local gun = s.on(s.card(1), "Gun")
			t.expect(gun:FindFirstChild("Icon") ~= nil).toBe(true)
			gun:FindFirstChild("Model"):SetAttribute("Ready", true)
			t.expect(gun:FindFirstChild("Icon")).toBeNil()
		end)
		t.it("follows slots that change, also down to one", function()
			local s = open()
			s.enter()
			table.remove(s.slots)
			s.changed()
			t.expect(s.card(3)).toBeNil()
			table.remove(s.slots)
			s.changed()
			t.expect(s.card(2)).toBeNil()
			t.expect(s.active()).toBe(1)
			clean(s)
		end)
		t.it("builds the slots again only for other weapons or another screen", function()
			local s = open()
			s.enter()
			local first = s.card(1)
			s.changed()
			s.take(2)
			t.expect(s.card(1)).toBe(first)
			s.w.resize(1920, 1022)
			t.expect(s.card(1) ~= first).toBe(true)
			t.expect(math.abs(s.w.box(s.card(1)).w - 219) < 0.01).toBe(true)
			t.expect(s.active()).toBe(2)
			local again = s.card(1)
			s.leave()
			s.enter()
			t.expect(s.card(1)).toBe(again)
			clean(s)
		end)
		t.it("hides the crosshair and gives the pointer back while a window is open", function()
			local s = open()
			s.enter()
			local window = s.Ui.window("Test", { title = "Test" })
			window.open()
			s.frame:Fire(1 / 60)
			t.expect(s.w.find("GunCross").Enabled).toBe(false)
			t.expect(s.w.input.MouseIconEnabled).toBe(true)
			window.close()
			s.frame:Fire(1 / 60)
			t.expect(s.w.find("GunCross").Enabled).toBe(true)
			t.expect(s.w.input.MouseIconEnabled).toBe(false)
		end)
	end)

	t.describe("The crosshair", function()
		t.it("is where one aims, opens with a shot and marks a hit", function()
			local s = open()
			s.enter()
			s.w.advance(1)
			s.frame:Fire(1 / 60)
			local middle = s.cross()
			t.expect(math.abs(s.w.box(middle).x - 300) < 0.01 and math.abs(s.w.box(middle).y + 58 - 200) < 0.01).toBe(true)
			local line, mark = middle:FindFirstChild("Line"), middle:FindFirstChild("Hit")
			local rest = line.Position.X.Offset
			t.expect(mark.BackgroundTransparency).toBe(1)
			s.fired("rifle")
			s.hit({})
			s.frame:Fire(1 / 60)
			t.expect(line.Position.X.Offset > rest).toBe(true)
			t.expect(mark.BackgroundTransparency).toBe(0)
			s.w.advance(0.5)
			s.frame:Fire(1 / 60)
			t.expect(line.Position.X.Offset).toBe(rest)
			t.expect(mark.BackgroundTransparency).toBe(1)
			s.aim = nil -- no camera
			s.frame:Fire(1 / 60)
			t.expect(s.w.find("GunCross").Enabled).toBe(false)
		end)
	end)

	t.describe("The pointer", function()
		-- over a point of the interface; the crosshair counts from the top of the whole view
		local function over(s, x, y)
			s.aim = roblox.Vector2.new(x, y + 58)
			s.frame:Fire(1 / 60)
			local cross, pointer = s.w.find("GunCross").Enabled, s.w.input.MouseIconEnabled
			t.expect(cross).toBe(not pointer) -- always one of them
			return pointer
		end
		local function middleOf(s, gui)
			local b = s.w.box(gui)
			return b.x + b.w / 2, b.y + b.h / 2
		end
		t.it("comes back over our buttons, and the crosshair goes", function()
			local s = open()
			s.enter()
			t.expect(over(s, 640, 330)).toBe(false)
			local other = s.Ui.hudButton("other", "Other", function() end)
			s.w.advance(0.1)
			t.expect(over(s, middleOf(s, other))).toBe(false) -- the menu is gone in a fight
			for _, gui in { s.card(2), s.part("Roll") } do
				t.expect(over(s, middleOf(s, gui))).toBe(true)
			end
			t.expect(over(s, 640, 330)).toBe(false)
			t.expect(over(s, middleOf(s, s.part("Health")))).toBe(false) -- shots go through it
			clean(s)
		end)
		t.it("comes back over a trade request, but not over a line that lets clicks through", function()
			local s = open()
			s.enter()
			local gui = s.Ui.screen("TradeRequest", 30)
			local request = s.w.newInstance("Frame", "Toast", gui)
			request.Position, request.Size = roblox.UDim2.fromOffset(450, 90), roblox.UDim2.fromOffset(380, 120)
			t.expect(over(s, 500, 110)).toBe(false)
			request.Active = true
			t.expect(over(s, 500, 110)).toBe(true)
			t.expect(over(s, 500, 220)).toBe(false)
			request.Visible = false
			t.expect(over(s, 500, 110)).toBe(false)
		end)
		t.it("comes back over Roblox's own bar and chat, if that shows", function()
			local s = open()
			s.enter()
			t.expect(over(s, 640, -10)).toBe(true)
			t.expect(over(s, 100, 150)).toBe(false)
			local V2 = roblox.Vector2
			s.w.chat.ChatWindowConfiguration = { Enabled = true, AbsolutePosition = V2.new(8, 100), AbsoluteSize = V2.new(400, 200) }
			s.w.chat.ChatInputBarConfiguration = { Enabled = true, AbsolutePosition = V2.new(8, 300), AbsoluteSize = V2.new(400, 40) }
			t.expect(over(s, 100, 150)).toBe(true)
			t.expect(over(s, 100, 320)).toBe(true)
			t.expect(over(s, 300, 360)).toBe(false)
			s.w.chat.shown = false
			t.expect(over(s, 100, 150)).toBe(false)
			s.w.chat.shown, s.w.chat.ChatWindowConfiguration.Enabled = true, false
			t.expect(over(s, 100, 150)).toBe(false)
			clean(s)
		end)
	end)

	t.describe("The crosshair on a scaled screen", function()
		t.it("sits exactly where one aims", function()
			for _, screen in { { 1024, 542, 0.9 }, { 2560, 1382, 2 } } do
				local s = open({ width = screen[1], height = screen[2] })
				t.expect(math.abs(s.Ui.view().scale - screen[3]) < 1e-6).toBe(true)
				s.enter()
				local at = s.w.box(s.cross())
				t.expect(math.abs(at.x - 300) < 0.01 and math.abs(at.y + 58 - 200) < 0.01).toBe(true)
				clean(s)
			end
		end)
	end)

	t.describe("The own health", function()
		local function human(s, health)
			local character = s.w.newInstance("Model", "Character")
			local humanoid = s.w.newInstance("Humanoid", "Humanoid", character)
			humanoid.Health, humanoid.MaxHealth = health, 100
			s.w.player.Character = character
			return humanoid
		end
		local function shown(s)
			s.frame:Fire(1 / 60)
			local bar = s.part("Health"):FindFirstChild("Bar")
			return bar:FindFirstChild("Text").Text, bar:FindFirstChild("Fill").Size.X.Scale, bar:FindFirstChild("Fill"):FindFirstChildOfClass("UIGradient").Color
		end
		t.it("follows the humanoid, also that of a new character, and turns red when low", function()
			local s = open()
			local first = human(s, 72)
			s.enter()
			local text, share, green = shown(s)
			t.expect(text).toBe("72/100")
			t.expect(math.abs(share - 0.72) < 1e-6).toBe(true)
			first.Health = 12
			local _, _, red = shown(s)
			t.expect(red ~= green).toBe(true)
			s.w.player.Character = s.w.newInstance("Model", "Character") -- not all there yet
			t.expect((shown(s))).toBe("12/100")
			human(s, 100)
			text, share = shown(s)
			t.expect(text).toBe("100/100")
			t.expect(share).toBe(1)
			clean(s)
		end)
	end)

	t.describe("The fight on every screen", function()
		for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: everything on the screen, large enough to touch and to read`, function()
				local s = open({ width = screen[1], height = screen[2], touch = screen[3], wings = { "fire", "shard", "void" } })
				local character = s.w.player.Character
				local humanoid = s.w.newInstance("Humanoid", "Humanoid", character)
				humanoid.Health, humanoid.MaxHealth = 72, 100
				s.enter()
				s.frame:Fire(1 / 60)
				local view = s.Ui.view()
				local least = if view.kind == "phone" then 16 else 18
				t.expect(s.part("Fire") ~= nil).toBe(screen[3])
				for _, gui in s.w.find("GunUi", "Root"):GetDescendants() do
					if gui.ClassName == "TextButton" then
						local at = s.w.box(gui)
						t.expect(at.x >= 0 and at.y >= 0 and at.x + at.w <= screen[1] and at.y + at.h <= screen[2]).toBe(true)
						t.expect(math.min(at.w, at.h) >= 48).toBe(true)
					elseif gui.ClassName == "TextLabel" and gui.Text ~= "" then
						if gui.TextSize < least then
							error(`{gui.Text}: {gui.TextSize}`, 0)
						end
					end
					if gui.ClassName == "Frame" then
						t.expect(gui.Active == true).toBe(false)
					end
				end
				clean(s)
			end)
		end
	end)

	t.describe("The keys on the slots", function()
		t.it("stand clear of the ring round the chosen one before them, also in a small window", function()
			for _, screen in { { 1280, 662 }, { 800, 302 }, { 640, 302 } } do
				local s = open({ width = screen[1], height = screen[2] })
				s.enter()
				local scale = s.Ui.view().scale
				for n = 1, 2 do
					local card, key = s.w.box(s.card(n)), s.w.box(s.card(n + 1):FindFirstChild("Key"))
					t.expect(key.x >= card.x + card.w + 10 * scale).toBe(true)
				end
				clean(s)
			end
		end)
	end)

	t.describe("The names on the slots", function()
		t.it("are never wider than their slot, for every gun on every screen, and tell the guns apart", function()
			local Catalog = require("../src/shared/Catalog")
			local wingOf = {} -- one wing for each gun
			for wingType in Catalog.wings do
				wingOf[GunRules.gunOf(wingType)] = wingType
			end
			for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
				local seen = {}
				for gunId, wingType in wingOf do
					local s = open({ width = screen[1], height = screen[2], touch = screen[3], wings = { wingType, wingType, wingType } })
					s.enter()
					s.frame:Fire(1 / 60)
					local label = s.on(s.card(2), "GunName")
					local wide = s.Ui.textBounds(label.Text, "display", label.TextSize).X
					if wide > s.Ui.sizeOf(label).X then
						error(`{screen[1]}: "{label.Text}" is {wide} wide, its slot {s.Ui.sizeOf(label).X}`, 0)
					end
					t.expect(string.find(GunRules.guns[gunId].name, label.Text, 1, true) ~= nil).toBe(true)
					t.expect(seen[label.Text]).toBeNil()
					seen[label.Text] = true
				end
			end
		end)
	end)

	t.describe("Choosing a weapon", function()
		t.it("works with the keys and shows at once, with the time of the change", function()
			local s = open()
			s.enter()
			s.w.advance(2)
			s.key(E.KeyCode.Two)
			t.expect(s.selected).toEqual({ 2 })
			t.expect(s.active()).toBe(2)
			local cover = s.on(s.card(2), "Cover")
			t.expect(cover.Visible).toBe(true)
			s.w.advance(GunRules.SWITCH / 2)
			s.frame:Fire(1 / 60)
			t.expect(math.abs(cover.Size.Y.Scale - 0.5) < 0.01).toBe(true)
			s.take(2) -- the answer starts no second one
			s.frame:Fire(1 / 60)
			t.expect(cover.Size.Y.Scale < 0.51).toBe(true)
			s.w.advance(GunRules.SWITCH / 2 + 0.01)
			s.frame:Fire(1 / 60)
			t.expect(cover.Visible).toBe(false)
			clean(s)
		end)
		t.it("covers the first gun until the wings have become it", function()
			local s = open()
			s.enter()
			local cover = s.on(s.card(1), "Cover")
			s.w.advance(GunRules.FORM - 0.05)
			s.frame:Fire(1 / 60)
			t.expect(cover.Visible).toBe(true)
			s.w.advance(0.06)
			s.frame:Fire(1 / 60)
			t.expect(cover.Visible).toBe(false)
		end)
		t.it("does not shorten that wait by another weapon", function()
			for _, case in { { at = 0.1, wait = GunRules.FORM - 0.1 }, { at = 0.8, wait = GunRules.SWITCH } } do
				local s = open()
				s.enter()
				s.w.advance(case.at)
				s.key(E.KeyCode.Two)
				local cover = s.on(s.card(2), "Cover")
				s.w.advance(case.wait - 0.02)
				s.frame:Fire(1 / 60)
				t.expect(cover.Visible).toBe(true)
				s.w.advance(0.04)
				s.frame:Fire(1 / 60)
				t.expect(cover.Visible).toBe(false)
			end
		end)
		t.it("goes back when the server does not answer", function()
			local s = open()
			s.enter()
			s.key(E.KeyCode.Three)
			t.expect(s.active()).toBe(3)
			s.wanted = nil -- FightController has given up
			s.w.advance(1.2)
			t.expect(s.active()).toBe(1)
		end)
		t.it("steps with the wheel from the slot last asked for, once for a crowd of events", function()
			local s = open()
			s.enter()
			s.w.advance(1)
			t.expect(s.wheel(-1)).toBe(E.ContextActionResult.Sink)
			s.wheel(-1)
			t.expect(s.selected).toEqual({ 2 })
			s.w.advance(0.15)
			s.wheel(-1) -- the server has not answered yet
			t.expect(s.selected).toEqual({ 2, 3 })
			s.w.advance(0.15)
			s.wheel(-1)
			s.w.advance(0.15)
			s.wheel(1)
			t.expect(s.selected).toEqual({ 2, 3, 1, 3 })
		end)
		t.it("does nothing outside a fight, in a window, for a slot that is not there or the same one", function()
			local s = open({ wings = { "starter", "shard" } })
			s.key(E.KeyCode.Two)
			s.enter()
			s.key(E.KeyCode.One)
			s.key(E.KeyCode.Three)
			s.key(E.KeyCode.Two, true) -- typed into the chat
			s.Ui.window("Test", { title = "Test" }).open()
			s.key(E.KeyCode.Two)
			t.expect(s.wheel(1)).toBe(E.ContextActionResult.Pass)
			t.expect(#s.selected).toBe(0)
			clean(s)
		end)
		t.it("works with a tap on the slot", function()
			local s = open({ touch = true, width = 800, height = 302 })
			s.enter()
			t.expect(s.card(2):FindFirstChild("Key")).toBeNil()
			s.card(2).Activated:Fire()
			t.expect(s.selected).toEqual({ 2 })
			clean(s)
		end)
	end)

	t.describe("The buttons", function()
		t.it("fire while a finger holds, and roll at the press", function()
			local s = open({ touch = true, width = 800, height = 302 })
			s.enter()
			t.expect(s.hud()).toBe("")
			local fire, roll = s.part("Fire"), s.part("Roll")
			t.expect(fire.Visible and roll.Visible).toBe(true)
			t.expect(s.w.box(fire).w >= 72 and s.w.box(roll).w >= 72).toBe(true)
			local finger = { UserInputType = E.UserInputType.Touch }
			fire.InputBegan:Fire({ UserInputType = E.UserInputType.MouseMovement })
			fire.InputBegan:Fire(finger)
			t.expect(s.presses).toEqual({ finger })
			fire.InputEnded:Fire(finger)
			t.expect(s.releases).toBe(1)
			roll.InputBegan:Fire(finger)
			t.expect(s.rolls).toBe(1)
			s.leave()
			t.expect(fire.Visible or roll.Visible).toBe(false)
			clean(s)
		end)
		t.it("show the rolls in store and the seconds to the next while one comes back", function()
			local s = open()
			s.enter()
			local roll = s.part("Roll")
			local function width(n)
				return roll:FindFirstChild("Charge" .. n):FindFirstChild("Fill").Size.X.Scale
			end
			local function wait()
				local label = s.on(roll, "CoverText")
				return if label then label.Text else ""
			end
			t.expect(width(1) + width(2)).toBe(2)
			t.expect(wait()).toBe("")
			s.charges = { 1, 0.5 }
			s.frame:Fire(1 / 60)
			t.expect(width(1)).toBe(1)
			t.expect(width(2)).toBe(0.5)
			t.expect(wait()).toBe("2")
			t.expect(s.on(roll, "Cover").Visible).toBe(false) -- there is one left
			s.charges = { 0, 0.3 }
			s.frame:Fire(1 / 60)
			t.expect(wait()).toBe("3")
			t.expect(s.on(roll, "Cover").Visible).toBe(true)
			t.expect(math.abs(s.on(roll, "Cover").Size.Y.Scale - 0.7) < 1e-6).toBe(true)
			s.charges = { 2, 1 }
			s.frame:Fire(1 / 60)
			t.expect(wait()).toBe("")
			t.expect(s.on(roll, "Cover").Visible).toBe(false)
			-- another screen size draws them anew, once
			s.w.resize(1920, 1022)
			roll = s.part("Roll")
			local charges = 0
			for _, child in roll:GetChildren() do
				charges += if string.find(child.Name, "Charge") then 1 else 0
			end
			t.expect(charges).toBe(2)
			clean(s)
		end)
	end)

	t.describe("The line of the first fight", function()
		local function told(s)
			local n = 0
			for _, post in s.w.posted do
				n += if post[1] == "GunsTold" then 1 else 0
			end
			return n
		end
		t.it("shows once, for some seconds, and is reported", function()
			local s = open()
			s.w.player.Character:SetAttribute("Fighting", "volcanic")
			s.enter()
			local line = s.w.find("Toasts", "Holder", "FirstFight")
			local text = line:FindFirstChild("Face"):FindFirstChild("Text").Text
			t.expect(string.find(text, "Hold to fire", 1, true) ~= nil).toBe(true)
			t.expect(string.find(text, "Jump over the lava", 1, true) ~= nil).toBe(true) -- the guardian of this planet
			t.expect(told(s)).toBe(1)
			s.w.advance(11)
			s.frame:Fire(1 / 60)
			t.expect(s.w.find("Toasts", "Holder", "FirstFight")).toBeNil()
			s.leave()
			s.enter() -- the profile has not come back yet
			t.expect(s.w.find("Toasts", "Holder", "FirstFight")).toBeNil()
			t.expect(told(s)).toBe(1)
			clean(s)
		end)
		t.it("goes with the fight, and does not come for somebody who knows it", function()
			local s = open()
			s.enter()
			s.leave()
			t.expect(s.w.find("Toasts", "Holder", "FirstFight")).toBeNil()
			local other = open()
			other.profile.gunsTold = true
			other.enter()
			t.expect(told(other)).toBe(0)
		end)
	end)

	t.describe("The warning of a mark that nobody sees", function()
		local MOVE = "Move! You are in the mark"
		local function up(s, degrees)
			s.w.camera.CFrame = roblox.CFrame.new(0, 510, 20) * roblox.CFrame.Angles(math.rad(degrees), 0, 0)
		end
		-- the lines under the guardian's bar that show
		local function lines(s)
			local list = {}
			local holder = s.w.find("Toasts", "Holder")
			for _, item in if holder then holder:GetChildren() else {} do
				if item.Name == "FirstFight" or item.Name == "MarkWarning" then
					t.expect(item.Visible ~= false).toBe(true)
					table.insert(list, item:FindFirstChild("Face"):FindFirstChild("Text").Text)
				end
			end
			return table.concat(list, "; ")
		end
		local function run(s, seconds)
			for _ = 1, math.round(seconds * 60) do
				s.w.advance(1 / 60)
				s.frame:Fire(1 / 60)
			end
			return lines(s)
		end
		local function ready(options)
			local s = open(options)
			s.w.stand(0, 505, 0)
			s.profile.gunsTold = not (options and options.first)
			s.enter()
			return s
		end
		t.it("shows in a mark for who looks far up, and goes with either", function()
			local s = ready()
			for _, step in { { false, 55, "" }, { true, 0, "" }, { true, 28, "" }, { true, 32, MOVE }, { true, 28, MOVE }, { true, 20, "" }, { true, 55, MOVE }, { false, 55, "" } } do
				s.marked = step[1]
				up(s, step[2])
				t.expect(run(s, 0.3)).toBe(step[3])
			end
			s.marked = true
			run(s, 0.1)
			s.leave()
			t.expect(lines(s)).toBe("")
			s.marked = false
			s.enter()
			t.expect(run(s, 0.1)).toBe("")
			clean(s)
		end)
		t.it("does not flicker between two marks", function()
			local s = ready()
			up(s, 50)
			s.marked = true
			run(s, 0.2)
			local frame = s.w.find("Toasts", "Holder", "MarkWarning")
			for _ = 1, 5 do
				s.marked = false
				t.expect(run(s, 0.1)).toBe(MOVE)
				s.marked = true
				t.expect(run(s, 0.1)).toBe(MOVE)
			end
			t.expect(s.w.find("Toasts", "Holder", "MarkWarning") == frame).toBe(true) -- still the same one
		end)
		t.it("takes the place of the line of the first fight, which comes back for its time", function()
			local s = ready({ first = true })
			up(s, 50)
			local text = run(s, 1)
			t.expect(string.find(text, "Your wings are a gun now", 1, true)).toBe(1)
			s.marked = true
			t.expect(run(s, 1)).toBe(MOVE)
			s.marked = false
			t.expect(run(s, 1)).toBe(text)
			t.expect(run(s, 8)).toBe("")
			clean(s)
		end)
		for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true }, { 568, 262, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: is under the guardian's bar, in one piece, and over nothing else`, function()
				for _, arena in { false, true } do
					local s = ready({ width = screen[1], height = screen[2], touch = screen[3], wings = { "fire", "shard", "void" } })
					if arena then
						s.Ui.setState({ leave = true }) -- the Star Arena's button
					end
					s.marked = true
					up(s, 50)
					run(s, 0.3)
					local line = s.w.find("Toasts", "Holder", "MarkWarning")
					local text = line:FindFirstChild("Face"):FindFirstChild("Text")
					t.expect(text.TextSize >= (if s.Ui.view().kind == "phone" then 16 else 21)).toBe(true)
					local at, scale = s.w.box(line), s.Ui.view().scale
					t.expect(at.x >= 0 and at.x + at.w <= screen[1]).toBe(true)
					t.expect(s.Ui.textBounds(MOVE, "body", text.TextSize).X <= at.w / scale - 28).toBe(true) -- one line
					for name, box in s.Ui.boxes() do
						if name ~= "toasts" then
							local x, y, w, h = box.x * scale, box.y * scale, box.w * scale, box.h * scale
							if at.x < x + w and x < at.x + at.w and at.y < y + h and y < at.y + at.h then
								error(`over {name}`, 0)
							end
						end
					end
					local bar = s.Ui.box("boss")
					t.expect(at.y / scale >= bar.y + bar.h).toBe(true)
					clean(s)
				end
			end)
		end
	end)

	t.describe("Ui.hideHud", function()
		t.it("also hides a button that is made later, and brings it back", function()
			local s = open()
			s.Ui.hideHud({ "late" })
			local late = s.Ui.hudButton("late", "Late", function() end)
			t.expect(late.Visible).toBe(false)
			s.Ui.hideHud({})
			t.expect(late.Visible).toBe(true)
		end)
	end)
end

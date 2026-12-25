local Client = require("./helpers/map_client")
local Profile = require("../src/shared/Profile")

local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 }, { 1920, 1022, false, 18 }, { 932, 372, true, 16 } }

return function(t)
	t.describe("The tag of the friends bonus", function()
		local function start(size, friends)
			local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
			w.Ui = w.load("Ui")
			w.load("State").start()
			w.load("FriendsTag").start()
			local p = Profile.new()
			p.live = { friends = friends }
			w.fire("Profile", p)
			return w
		end
		local function tag(w)
			local root = w.find("FriendsTag", "Root")
			for _, gui in if root then root:GetDescendants() else {} do
				if gui.Name == "Tag" then
					return gui
				end
			end
			return nil
		end
		local function said(w)
			for _, gui in tag(w):GetDescendants() do
				if gui.ClassName == "TextLabel" then
					return gui.Text, gui.TextSize
				end
			end
			return nil
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: hangs at the lower edge of the Coins counter, off the "+"`, function()
				local w = start(size, 0.2)
				local text, textSize = said(w)
				t.expect(text).toBe("+20 %")
				t.expect(textSize >= size[4]).toBe(true)
				local s, coins, box = w.Ui.view().scale, w.Ui.box("coins"), w.box(tag(w))
				t.expect(box.x >= coins.x * s and box.x + box.w <= (coins.x + coins.w) * s + 0.1).toBe(true)
				t.expect(box.y > (coins.y + coins.h / 2) * s and box.y < (coins.y + coins.h) * s).toBe(true)
				local plus = if size[4] == 16 then 0 else 56
				t.expect(math.abs(box.x + box.w - (coins.x + coins.w - plus) * s) < 0.5).toBe(true)
				-- the number of the counter below and the menu stay free
				local under = if size[4] == 16 then w.Ui.box("menu1").y + 4 else w.Ui.box("aura").y + 16
				t.expect(box.y + box.h <= under * s).toBe(true)
				t.expect(#w.errors + #w.warnings).toBe(0)
			end)
		end
		t.it("is there only while friends are, and not in a fight", function()
			for _, none in { false, 0, 0 / 0 } do
				t.expect(tag(start(SCREENS[1], none or nil))).toBeNil()
			end
			local w = start(SCREENS[1], 0.3)
			t.expect(said(w)).toBe("+30 %")
			w.Ui.setState({ fight = true })
			t.expect(tag(w)).toBeNil()
			w.Ui.setState({ fight = false })
			t.expect(said(w)).toBe("+30 %")
			w.fire("Profile", Profile.new())
			t.expect(tag(w)).toBeNil()
		end)
	end)
end

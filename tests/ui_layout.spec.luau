-- The places of the interface: nothing off the screen, nothing under something else, on every kind of screen.
local UiLayout = require("../src/shared/UiLayout")

local SCREENS = { -- the whole viewport, and whether it is touched
	{ 1280, 720, false }, { 1366, 768, false }, { 1920, 1080, false }, { 2560, 1440, false }, { 3440, 1440, false },
	{ 1147, 660, false }, { 1024, 600, false }, { 900, 560, false }, { 1600, 560, false },
	{ 800, 600, false }, { 800, 375, false }, { 700, 400, false },
	{ 1024, 768, true }, { 1133, 744, true }, { 1180, 820, true }, { 1366, 1024, true }, { 1000, 700, true },
	{ 960, 640, true }, { 1024, 600, true }, { 1000, 600, true },
	{ 800, 360, true }, { 844, 390, true }, { 932, 430, true }, { 915, 412, true }, { 740, 360, true }, { 667, 375, true }, { 640, 360, true }, { 568, 320, true },
}
local STATES = {
	walking = {},
	flying = { flying = true },
	["beside a guardian"] = { bar = true },
	["flying beside a guardian"] = { bar = true, flying = true },
	["flying together"] = { flying = true, flock = true },
	["flying together beside a guardian"] = { bar = true, flying = true, flock = true },
	fighting = { fight = true, slots = 3 },
	["fighting with a crew"] = { fight = true, slots = 3, crew = 3 },
	["fighting in the Star Arena"] = { fight = true, slots = 3, leave = true },
	["fighting in the Star Arena with a crew"] = { fight = true, slots = 3, leave = true, crew = 3 },
	["beside the Leviathan"] = { bar = true, leave = true },
	["fighting with one weapon"] = { fight = true, slots = 1 },
}
-- never at the same time: the first one waits, or hides the second one
local APART = { titletracker = true, requesttoasts = true, requesttitle = true, requesttracker = true }
APART.flocktitle = true -- a title tells of a place, and flying together is for open space
local TOUCHED = { "leave", "main", "upper", "cruise", "up", "down", "fire", "roll", "map", "sound", "event" }

local function overlap(a, b)
	return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

return function(t)
	t.describe("UiLayout", function()
		for _, screen in SCREENS do
			t.it(`{screen[1]}x{screen[2]} {if screen[3] then "touch" else "mouse"}: everything on the screen and apart`, function()
				for _, setting in { 0.9, 1, 1.15 } do
					local view = UiLayout.view(screen[1], screen[2], screen[3], setting)
					for name, state in STATES do
						for _, menu in { 4, 5, 6 } do
							state.menu = menu
							local boxes = UiLayout.boxes(view, state)
							for id, box in boxes do
								local least = if state.leave and id == "boss" then -58 / view.scale else 0 -- beside Roblox's top bar
								if box.x < -0.01 or box.y < least - 0.01 or box.x + box.w > view.w + 0.01 or box.y + box.h > view.h + 0.01 then
									error(`{name}, {setting}: {id} is off the screen`, 0)
								end
								if screen[3] and (table.find(TOUCHED, id) or string.find(id, "menu") or string.find(id, "slot")) then
									t.expect(math.min(box.w, box.h) >= 48).toBe(true)
								end
							end
							if screen[3] then -- Roblox's own controls
								local jump = view.jump
								boxes.jump = { x = view.w - jump.left, y = view.h - jump.top, w = jump.size, h = jump.size }
								boxes.stick = { x = 0, y = view.h - 200, w = 220, h = 200 }
								boxes.title, boxes.crew = nil, nil -- they only look: they may stand over the stick
							end
							if state.fight then
								boxes.aim = { x = view.w / 2 - 40, y = view.h / 2 - 40, w = 80, h = 80 }
							end
							for idA, a in boxes do
								for idB, b in boxes do
									if idA < idB and overlap(a, b) and not APART[idA .. idB] then
										error(`{name}, {setting}, {menu} buttons: {idA} is under {idB}`, 0)
									end
								end
							end
						end
					end
					local least = if view.kind == "phone" then 0 else 36 -- room for the title plate
					for _, w in { UiLayout.window(view), UiLayout.window(view, 560, 340), UiLayout.window(view, nil, nil, true) } do
						t.expect(w.x >= 0 and w.y >= least and w.x + w.w <= view.w and w.y + w.h <= view.h).toBe(true)
					end
				end
			end)
		end
		t.it("has every box in its place on 1280 x 720", function()
			local view = UiLayout.view(1280, 720, false)
			t.expect(view.scale).toBe(1)
			local b = UiLayout.boxes(view, {})
			t.expect(b.goal).toEqual({ x = 286, y = 8, w = 708, h = 62 })
			t.expect(b.coins).toEqual({ x = 18, y = 112, w = 236, h = 56 })
			t.expect(b.menu4).toEqual({ x = 150, y = 470, w = 108, h = 100 })
			t.expect(b.main).toEqual({ x = 1086, y = 434, w = 170, h = 132 })
			t.expect(b.tracker).toEqual({ x = 494, y = 568, w = 292, h = 74 })
			t.expect(UiLayout.window(view)).toEqual({ x = 100, y = 46, w = 1080, h = 606 })
			t.expect(UiLayout.window(view, nil, nil, true).x).toBe(126) -- the tabs hang on its left edge
		end)
		t.it("grows with the screen, and a phone is no small desktop", function()
			t.expect(UiLayout.view(2560, 1440, false).scale).toBe(2)
			t.expect(UiLayout.view(9999, 9999, false).scale).toBe(3)
			t.expect(UiLayout.view(800, 360, true).kind).toBe("phone")
			t.expect(UiLayout.view(800, 360, true).scale).toBe(1)
			t.expect(UiLayout.view(1024, 768, true).kind).toBe("tablet")
			t.expect(UiLayout.view(1920, 1080, false, 1.15).scale > 1.5).toBe(true)
		end)
	end)
	t.describe("UiLayout.seen", function()
		t.it("builds what is seen and a row on both sides, never more than there is", function()
			local function seen(...)
				return { UiLayout.seen(...) }
			end
			t.expect(seen(120, 4, 170, 0, 510)).toEqual({ 1, 16 })
			t.expect(seen(120, 4, 170, 850, 510)).toEqual({ 17, 36 })
			t.expect(seen(120, 4, 170, 4590, 510)).toEqual({ 105, 120 })
			t.expect(seen(5, 4, 170, 0, 510)).toEqual({ 1, 5 })
			t.expect(seen(0, 4, 170, 0, 510)).toEqual({ 1, 0 })
		end)
	end)
end

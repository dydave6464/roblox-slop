-- What a player sees of the Rift Leviathan in the Star Arena, worked out from the numbers: its head stands clear of the
-- boss bar, when they arrive and as far as the middle of the floor, and the floor round their feet stays in view.
local Layout = require("../src/shared/Layout")
local LeviathanRig = require("../src/shared/LeviathanRig")
local LeviathanRules = require("../src/shared/LeviathanRules")
local UiLayout = require("../src/shared/UiLayout")

local TOP_BAR = 58
-- Roblox's camera: how far behind the player it is, how high over their feet it looks, its field of view
local BEHIND, EYES, VIEW = 12.5, 4.5, 70
local SCREENS = { { 1280, 720, false }, { 1920, 1080, false }, { 2560, 1440, false }, { 1024, 768, true }, { 844, 390, true }, { 667, 375, true } }
local ARENA = { fight = true, bar = true, slots = 3, leave = true }

-- In model space with the floor at 0; the player stands at x, z and looks at the Leviathan. Returns where a point is
-- on the screen from its top, 0 to 1.
local function onScreen(point, x, z)
	local tilt = math.rad(LeviathanRules.CAMERA_TILT)
	local away = math.sqrt(x * x + (104 - z) ^ 2)
	local ux, uz = -x / away, (104 - z) / away
	local flat = (point[1] - x) * ux + (point[3] - z) * uz + BEHIND * math.cos(tilt)
	local up = point[2] - (EYES - BEHIND * math.sin(tilt))
	local ahead = flat * math.cos(tilt) + up * math.sin(tilt)
	local over = up * math.cos(tilt) - flat * math.sin(tilt)
	if ahead <= 0 then
		return nil
	end
	return 0.5 - over / ahead / (2 * math.tan(math.rad(VIEW / 2)))
end

return function(t)
	t.describe("The view in the Star Arena", function()
		local head
		for _, ball in LeviathanRig.ballsOf({}) do
			if ball.joint == "Head" then
				head = head or { 0, ball.y - Layout.starArena.floorY, 102 }
			end
		end
		local pad = -math.sqrt((Layout.starArena.pad.x - Layout.starArena.center.x) ^ 2 + (Layout.starArena.pad.z - Layout.starArena.center.z) ^ 2)

		for _, screen in SCREENS do
			t.it(`{screen[1]}x{screen[2]}: has the head under the bar, from the pad to the middle of the floor`, function()
				local view = UiLayout.view(screen[1], screen[2], screen[3])
				local bar = UiLayout.boxes(view, ARENA).boss
				local under = (TOP_BAR + (bar.y + bar.h) * view.scale) / screen[2]
				for _, z in { pad, -40, -20, 0 } do
					for _, x in { -40, 0, 40 } do
						local y = onScreen(head, x, z)
						t.expect(y > under and y < 0.5).toBe(true)
					end
				end
			end)
		end

		t.it("has the floor round the player's feet in it", function()
			for _, z in { pad, 0 } do
				for turn = 0, 330, 30 do
					local a = math.rad(turn)
					local y = onScreen({ 6 * math.sin(a), 0, z + 6 * math.cos(a) }, 0, z)
					t.expect(y ~= nil and y < 1 and y > 0.5).toBe(true)
				end
			end
		end)

		t.it("keeps the bar clear of Roblox's own buttons at the top left, and the texts close under it", function()
			for _, screen in SCREENS do
				local view = UiLayout.view(screen[1], screen[2], screen[3])
				local b = UiLayout.boxes(view, ARENA)
				t.expect(b.boss.x * view.scale >= 176).toBe(true)
				t.expect(b.boss.y * view.scale >= -TOP_BAR + 4).toBe(true)
				t.expect(b.toasts.y >= b.boss.y + b.boss.h and b.toasts.y <= b.boss.y + b.boss.h + 24).toBe(true)
				-- other guardians keep their bar where it was
				t.expect(UiLayout.boxes(view, { fight = true, bar = true, slots = 3 }).boss.y >= 4).toBe(true)
			end
		end)
	end)
end

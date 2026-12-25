-- UiScreen: design pixels, the state of the screen and who hears about it.
local Client = require("./helpers/map_client")
local roblox = require("@lune/roblox")
local V2, UD2 = roblox.Vector2, roblox.UDim2

return function(t)
	local function start(width, height, touch)
		local world = Client.new({ width = width or 1280, height = height or 662, touch = touch })
		return world, world.load("UiScreen")
	end
	local function part(world, root, x, y, w, h)
		local frame = world.newInstance("Frame", "Part")
		frame.Position, frame.Size = UD2.fromOffset(x, y), UD2.fromOffset(w, h)
		frame.Parent = root
		return frame
	end

	t.describe("UiScreen design pixels", function()
		t.it("draws a 100 pixel part one and a half times as large and still calls it 100", function()
			local world, UiScreen = start(1920, 1022)
			local s = UiScreen.view().scale
			t.expect(s).toBeCloseTo(1.5, 1e-6)
			local gui = part(world, (UiScreen.layer("A")), 10, 20, 100, 100)
			t.expect(gui.AbsoluteSize.X).toBeCloseTo(150, 0.01)
			t.expect(UiScreen.sizeOf(gui).X).toBeCloseTo(100, 0.01)
			t.expect(gui.AbsolutePosition.X).toBeCloseTo(15, 0.01)
		end)
		t.it("keeps the root as large as the screen", function()
			for _, size in { { 1920, 1022 }, { 1280, 662 }, { 780, 332 }, { 2560, 1382 } } do
				local _, UiScreen = start(size[1], size[2], size[1] < 1000)
				local root = UiScreen.layer("A")
				t.expect(root.AbsoluteSize.X).toBeCloseTo(size[1], 0.1)
				t.expect(root.AbsoluteSize.Y).toBeCloseTo(size[2], 0.1)
			end
		end)
		t.it("turns a point of the screen into design pixels and back at every scale", function()
			local world, UiScreen = start()
			local root, gui = UiScreen.layer("A")
			local own = part(world, root, 40, 60, 200, 100)
			local scale = root:FindFirstChildOfClass("UIScale")
			for _, s in { 0.9, 1, 2 } do
				scale.Scale = s
				local at = UiScreen.toDesign(own, V2.new((40 + 25) * s, (60 + 30) * s))
				t.expect(at.X).toBeCloseTo(25, 0.01)
				t.expect(at.Y).toBeCloseTo(30, 0.01)
			end
			t.expect(gui.Name).toBe("A")
		end)
		t.it("counts the scale of a window that is just opening too", function()
			local world, UiScreen = start()
			local outer = part(world, (UiScreen.layer("A")), 0, 0, 400, 400)
			world.newInstance("UIScale", "UIScale", outer).Scale = 0.5
			local inner = part(world, outer, 0, 0, 100, 100)
			t.expect(inner.AbsoluteSize.X).toBeCloseTo(50, 0.01)
			t.expect(UiScreen.sizeOf(inner).X).toBeCloseTo(100, 0.01)
		end)
		t.it("follows the window", function()
			local world, UiScreen = start(1280, 662)
			local root = UiScreen.layer("A")
			world.resize(1920, 1022)
			t.expect(UiScreen.view().scale).toBeCloseTo(1.5, 1e-6)
			t.expect(root.AbsoluteSize.X).toBeCloseTo(1920, 0.1)
		end)
		t.it("answers the same root for the same name", function()
			local _, UiScreen = start()
			local a, gui = UiScreen.layer("A", 3)
			local b, same = UiScreen.layer("A")
			t.expect(a == b and gui == same).toBe(true)
			t.expect(gui.DisplayOrder).toBe(3)
			t.expect(a.Active ~= true).toBe(true) -- it must not take the taps of the world
		end)
	end)

	t.describe("UiScreen places", function()
		t.it("tells everybody at once and after a change, not when nothing changes", function()
			local _, UiScreen = start()
			local calls = 0
			local stop = UiScreen.onLayout(function()
				calls += 1
			end)
			t.expect(calls).toBe(1)
			UiScreen.setState({ flying = true })
			UiScreen.setState({ flying = true })
			t.expect(calls).toBe(2)
			UiScreen.setState({ flying = false })
			UiScreen.setState({ flying = false })
			t.expect(calls).toBe(3)
			stop()
			UiScreen.setState({ flying = true })
			t.expect(calls).toBe(3)
		end)
		t.it("goes on when one listener fails or changes the state", function()
			local world, UiScreen = start()
			local seen, changed = 0, false
			UiScreen.onLayout(function()
				if UiScreen.box("menu1") and seen > 0 then
					changed = true
					UiScreen.setState({ flying = true })
				end
			end)
			local broken = false
			UiScreen.onLayout(function()
				if broken then
					error("no")
				end
			end)
			UiScreen.onLayout(function()
				seen += 1
			end)
			broken = true
			UiScreen.setState({ slots = 3 })
			t.expect(changed).toBe(true)
			t.expect(seen).toBe(3) -- at once, after the slots, after the flight
			t.expect(#world.warnings > 0).toBe(true)
			t.expect(#world.errors).toBe(0)
		end)
		t.it("does not call a listener that was stopped earlier in the same round", function()
			local _, UiScreen = start()
			local calls, stop = 0, nil
			UiScreen.onLayout(function()
				if stop then
					stop()
				end
			end)
			stop = UiScreen.onLayout(function()
				calls += 1
			end)
			UiScreen.setState({ flying = true })
			t.expect(calls).toBe(1)
		end)
		t.it("puts a part into its box, hides it without one, and lets go of a destroyed one", function()
			local world, UiScreen = start()
			local root = UiScreen.layer("A")
			local gui = part(world, root, 0, 0, 1, 1)
			UiScreen.place(gui, "coins")
			local box = UiScreen.box("coins")
			t.expect(gui.Visible).toBe(true)
			t.expect(gui.Position.X.Offset).toBe(box.x)
			t.expect(gui.Size.Y.Offset).toBe(box.h)
			local none = part(world, root, 0, 0, 1, 1)
			UiScreen.place(none, "no such part")
			t.expect(none.Visible).toBe(false)
			gui:Destroy()
			gui.Visible = "gone"
			world.resize(1920, 1022)
			t.expect(gui.Visible).toBe("gone")
		end)
	end)

	t.describe("UiScreen size chosen by the player", function()
		t.it("draws larger and tells who saves it", function()
			local _, UiScreen = start()
			local before, told = UiScreen.view().scale, {}
			UiScreen.onUiSize(function(setting)
				table.insert(told, setting)
			end)
			UiScreen.setUiSize(1.15)
			t.expect(UiScreen.view().scale > before).toBe(true)
			t.expect(UiScreen.uiSize()).toBe(1.15)
			t.expect(told).toEqual({ 1.15 })
		end)
		t.it("does not send back what came from the server", function()
			local _, UiScreen = start()
			local told = 0
			UiScreen.onUiSize(function()
				told += 1
			end)
			UiScreen.setUiSize(0.9, true)
			t.expect(UiScreen.uiSize()).toBe(0.9)
			t.expect(told).toBe(0)
		end)
		t.it("refuses nonsense", function()
			local _, UiScreen = start()
			UiScreen.setUiSize(0 / 0)
			UiScreen.setUiSize("big")
			t.expect(UiScreen.uiSize()).toBe(1)
			UiScreen.setUiSize(50)
			t.expect(UiScreen.uiSize()).toBe(1.15)
		end)
	end)

	t.describe("UiScreen text", function()
		t.it("leaves a line a little room: drawn at a scale, it is wider than measured and would be cut", function()
			local _, UiScreen = start()
			for wide = 200, 500, 25 do
				local size = UiScreen.textSize("Rift Leviathan defeated!", "display", 46, V2.new(wide, 60))
				t.expect(size <= UiScreen.minText() or UiScreen.textBounds("Rift Leviathan defeated!", "display", size).X <= wide * 0.97).toBe(true)
			end
		end)
		t.it("makes a text smaller until it fits, never under what can be read", function()
			local _, UiScreen = start()
			local least = UiScreen.minText()
			t.expect(UiScreen.textSize("Go", "display", 40, V2.new(300, 60))).toBe(40)
			local size = UiScreen.textSize("Trade with me", "display", 40, V2.new(200, 60))
			t.expect(size < 40 and size >= least).toBe(true)
			t.expect(UiScreen.textBounds("Trade with me", "display", size).X <= 200).toBe(true)
			t.expect(UiScreen.textSize("A very long sentence for a small room", "display", 40, V2.new(20, 20))).toBe(least)
		end)
		t.it("breaks a text only where that is wanted", function()
			local _, UiScreen = start()
			local text, room = "Ancient Magma Wings", V2.new(220, 90)
			local one = UiScreen.textSize(text, "display", 32, room)
			t.expect(one < 32).toBe(true)
			t.expect(UiScreen.textBounds(text, "display", one).X <= 220 or one == UiScreen.minText()).toBe(true)
			local two = UiScreen.textSize(text, "display", 32, room, true)
			t.expect(two > one).toBe(true)
			t.expect(UiScreen.textBounds(text, "display", two, 220).Y <= 90).toBe(true)
		end)
	end)
end

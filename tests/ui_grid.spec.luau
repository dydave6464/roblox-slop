-- UiGrid: only what is seen exists, and tiles are used again.
local Client = require("./helpers/map_client")
local roblox = require("@lune/roblox")
local V2, UD2 = roblox.Vector2, roblox.UDim2

local WIDTH = 12 + 3 * 132 + 120 + 12 + 12 -- four tiles, room for outlines on both sides, the scroll bar

return function(t)
	local function start(options)
		local world = Client.new({ width = (options or {}).width or 1280, height = (options or {}).height or 662 })
		local UiScreen, UiGrid = world.load("UiScreen"), world.load("UiGrid")
		local root = UiScreen.layer("Test")
		local grid = UiGrid.new(root, { tile = V2.new(120, 120), step = V2.new(132, 132), size = UD2.fromOffset(WIDTH, 3 * 132), empty = "Nothing here" })
		local drawn = { count = 0, marks = 0 }
		local function items(from, to, key)
			local list = {}
			for i = from, to do
				table.insert(list, {
					id = tostring(i), key = key or "a",
					draw = function(tile)
						drawn.count += 1
						world.newInstance("TextLabel", "Label", tile).Text = tostring(i)
					end,
					mark = function()
						drawn.marks += 1
					end,
				})
			end
			return list
		end
		return world, grid, items, drawn, UiScreen
	end
	local function tiles(grid)
		return grid.frame:FindFirstChild("Canvas"):GetChildren()
	end
	local function scroll(grid, UiScreen, y)
		grid.frame.CanvasPosition = V2.new(0, y * UiScreen.view().scale)
	end

	t.describe("UiGrid", function()
		t.it("builds at most what is seen and a row on both sides, at every place of a long list", function()
			for _, size in { { 1280, 662 }, { 1920, 1022 } } do
				local _, grid, items, _, UiScreen = start({ width = size[1], height = size[2] })
				grid.set(items(1, 120))
				t.expect(grid.frame.CanvasSize.Y.Offset).toBe(12 + 29 * 132 + 120 + 12)
				for y = 0, 27 * 132, 50 do
					scroll(grid, UiScreen, y)
					local first = y // 132 * 4 + 1
					for i = first, math.min(first + 11, 120) do
						local tile = grid.tile(tostring(i))
						t.expect(tile ~= nil and tile.Visible).toBe(true)
						t.expect(tile:FindFirstChild("Label").Text).toBe(tostring(i))
					end
				end
				t.expect(#tiles(grid) <= 24).toBe(true)
			end
		end)
		t.it("keeps 12 pixels free round the tiles for rings and tags, also where it scrolls to", function()
			local _, grid, items, _, UiScreen = start()
			grid.set(items(1, 120))
			local s = UiScreen.view().scale
			for _, id in { "1", "4", "61", "64", "120", "117", "1" } do
				grid.show(id)
				local tile, frame = grid.tile(id), grid.frame
				local x, y = (tile.AbsolutePosition.X - frame.AbsolutePosition.X) / s, (tile.AbsolutePosition.Y - frame.AbsolutePosition.Y) / s
				t.expect(x >= 11.99 and x + 120 <= WIDTH - 23.99).toBe(true)
				t.expect(y >= 11.99 and y + 120 <= 3 * 132 - 11.99).toBe(true)
			end
			grid.frame.Size = UD2.fromOffset(WIDTH - 2, 3 * 132)
			t.expect(grid.tile("4").Position.X.Offset).toBe(12) -- the fourth has no room any more
		end)
		t.it("keeps a tile whose key is the same and draws one whose key is another", function()
			local _, grid, items, drawn = start()
			grid.set(items(1, 8))
			t.expect(drawn.count).toBe(8)
			local tile = grid.tile("3")
			grid.set(items(1, 8))
			t.expect(drawn.count).toBe(8)
			t.expect(drawn.marks).toBe(16) -- marks run on every set
			local list = items(1, 8)
			list[3].key = "b"
			grid.set(list)
			t.expect(drawn.count).toBe(9)
			t.expect(grid.tile("3") == tile).toBe(true)
			t.expect(#tile:GetChildren()).toBe(1)
		end)
		t.it("moves tiles instead of drawing them when the order changes", function()
			local _, grid, items, drawn = start()
			local list = items(1, 8)
			grid.set(list)
			local tile = grid.tile("8")
			table.insert(list, 1, table.remove(list, 8))
			grid.set(list)
			t.expect(drawn.count).toBe(8)
			t.expect(grid.tile("8") == tile).toBe(true)
			t.expect(tile.LayoutOrder).toBe(1)
		end)
		t.it("scrolls to an item, and not when it is seen", function()
			local _, grid, items, _, UiScreen = start({ width = 1920, height = 1022 })
			grid.set(items(1, 120))
			grid.show("2")
			t.expect(grid.tile("60")).toBeNil()
			grid.show("60")
			local tile = grid.tile("60")
			t.expect(tile ~= nil).toBe(true)
			local top = tile.AbsolutePosition.Y - grid.frame.AbsolutePosition.Y
			t.expect(top >= 0 and top + tile.AbsoluteSize.Y <= grid.frame.AbsoluteSize.Y).toBe(true)
			t.expect(UiScreen.view().scale).toBeCloseTo(1.5, 1e-6)
		end)
		t.it("scrolls also when it is lower than a row, and waits for a size", function()
			local _, grid, items = start()
			grid.set(items(1, 40))
			grid.frame.Size = UD2.fromOffset(WIDTH, 60)
			grid.show("20")
			t.expect(grid.tile("20") ~= nil).toBe(true)
			grid.show("20")
			grid.frame.Size = UD2.new()
			grid.show("1")
		end)
		t.it("says so when there is nothing", function()
			local _, grid, items = start()
			grid.set({})
			t.expect(grid.frame:FindFirstChild("Text").Visible).toBe(true)
			grid.set(items(1, 1))
			t.expect(grid.frame:FindFirstChild("Text").Visible).toBe(false)
		end)
		t.it("gives everything back at the end", function()
			local world, grid, items, drawn = start()
			grid.set(items(1, 120))
			local before = drawn.count
			grid.destroy()
			t.expect(#world.find("Test", "Root"):GetChildren()).toBe(1) -- the scale
			grid.set(items(1, 5))
			grid.destroy()
			t.expect(drawn.count).toBe(before)
		end)
	end)
end

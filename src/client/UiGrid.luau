-- A scrolling grid of tiles that builds only what is seen and a row more on both sides, and uses its tiles again.
local UiKit = require(script.Parent.UiKit)
local UiScreen = require(script.Parent.UiScreen)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))

local UiGrid = {}

local PAD = 12 -- free round the tiles, for rings and tags that hang over

-- draw fills an empty tile; it runs again only when another item comes into the tile or the key has changed.
-- mark runs on every `set` too, for what may change without drawing the tile anew (selected, worn).
export type Item = { id: string, key: string, draw: (tile: Frame) -> (), mark: ((tile: Frame) -> ())? }
export type Grid = { frame: ScrollingFrame, set: ({ Item }) -> (), show: (id: string) -> (), tile: (id: string) -> Frame?, destroy: () -> () }
type Tile = { frame: Frame, drawn: string?, item: Item? }

-- tile: size of a tile; step: from one to the next, right and down. empty: a sentence for an empty list.
-- n tiles side by side need 24 + (n - 1) * step.X + tile.X, and the scroll bar: 12, on a phone 8.
function UiGrid.new(parent: GuiObject, props: { tile: Vector2, step: Vector2, empty: string?, size: UDim2?, position: UDim2? }): Grid
	local frame = Instance.new("ScrollingFrame")
	frame.Name = "Grid"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = props.size or UDim2.fromScale(1, 1)
	frame.Position = props.position or UDim2.new()
	frame.ScrollingDirection = Enum.ScrollingDirection.Y
	frame.CanvasSize = UDim2.new()
	UiKit.bareScroll(frame)
	-- moves with the canvas: its place tells how far the list is scrolled
	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.Size = UDim2.fromScale(1, 0)
	canvas.Parent = frame
	local note: TextLabel? = nil
	if props.empty then
		note = UiKit.text(frame, props.empty, { size = 24, font = "body", ink = "muted", wrap = true, align = Enum.TextXAlignment.Center, box = UDim2.new(1, -20, 1, 0), position = UDim2.fromOffset(10, 0) })
	end
	frame.Parent = parent

	local items: { Item } = {}
	local shown: { [string]: Tile } = {}
	local spare: { Tile } = {}
	local cols = 1
	local gone = false

	local function layout(): (number, number)
		local size = UiScreen.sizeOf(frame)
		cols = math.max(1, (size.X - frame.ScrollBarThickness - 2 * PAD - props.tile.X + 0.5) // props.step.X + 1)
		return size.Y, (frame.AbsolutePosition.Y - canvas.AbsolutePosition.Y) * (size.Y / math.max(frame.AbsoluteSize.Y, 1))
	end

	local function take(item: Item): Tile
		for i, tile in spare do -- one that shows it already
			if tile.drawn == item.id .. "\0" .. item.key then
				return table.remove(spare, i) :: Tile
			end
		end
		local tile = table.remove(spare)
		if tile then
			return tile
		end
		local new = Instance.new("Frame")
		new.Name = "Tile"
		new.BackgroundTransparency = 1
		new.Size = UDim2.fromOffset(props.tile.X, props.tile.Y)
		new.Parent = canvas
		return { frame = new }
	end

	local function update(all: boolean?)
		if gone then
			return
		end
		local height, y = layout()
		local first, last = UiLayout.seen(#items, cols, props.step.Y, math.max(y - PAD, 0), height)
		local seen = {}
		for i = first, last do
			seen[items[i].id] = i
		end
		for id, tile in shown do
			if not seen[id] then
				shown[id] = nil
				tile.frame.Visible = false
				table.insert(spare, tile)
			end
		end
		for i = first, last do
			local item = items[i]
			local tile = shown[item.id]
			local fresh = tile == nil
			if not tile then
				tile = take(item)
				shown[item.id] = tile
			end
			local own = tile :: Tile
			own.item = item
			own.frame.Position = UDim2.fromOffset(PAD + (i - 1) % cols * props.step.X, PAD + (i - 1) // cols * props.step.Y)
			own.frame.LayoutOrder = i
			own.frame.Visible = true
			local drawn = item.id .. "\0" .. item.key
			if own.drawn ~= drawn then
				own.drawn = drawn
				own.frame:ClearAllChildren()
				item.draw(own.frame)
				fresh = true
			end
			if item.mark and (fresh or all) then
				item.mark(own.frame)
			end
		end
	end

	local function resize(all: boolean?)
		if gone then
			return
		end
		layout()
		local high = if #items == 0 then 0 else 2 * PAD + (math.ceil(#items / cols) - 1) * props.step.Y + props.tile.Y
		canvas.Size = UDim2.new(1, 0, 0, high)
		frame.CanvasSize = UDim2.fromOffset(0, high)
		update(all)
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		resize()
	end)
	frame:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		update()
	end)

	local grid = {} :: any
	grid.frame = frame
	function grid.set(list: { Item })
		items = list
		if note then
			note.Visible = #list == 0
		end
		resize(true)
	end
	-- Scrolls so that the item is seen.
	function grid.show(id: string)
		local height, y = layout()
		if height <= 0 then -- no size yet
			return
		end
		for i, item in items do
			if item.id == id then
				local top = (i - 1) // cols * props.step.Y -- with the free room above and below the tile
				local to = math.clamp(y, math.min(top + props.tile.Y + 2 * PAD - height, top), top)
				if to ~= y then
					frame.CanvasPosition = Vector2.new(0, math.max(to, 0) * frame.AbsoluteSize.Y / math.max(height, 1))
					update()
				end
			end
		end
	end
	function grid.tile(id: string): Frame?
		return if shown[id] then shown[id].frame else nil
	end
	function grid.destroy()
		if not gone then
			gone = true
			items, shown, spare = {}, {}, {}
			frame:Destroy()
		end
	end
	frame.Destroying:Connect(function()
		gone = true
	end)
	return grid
end

return UiGrid

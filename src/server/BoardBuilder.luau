-- Builds the leaderboards of the station: a dark screen in a frame on two feet. What the screen shows
-- is drawn by each client (src/client/BoardView.luau), which finds it by the tag LeaderBoard.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.Layout)

local BoardBuilder = {}

local COLORS = {
	coins = Color3.fromRGB(255, 200, 80),
	guardians = Color3.fromRGB(255, 110, 110),
	book = Color3.fromRGB(120, 220, 255),
}
local METAL, DARK = Color3.fromRGB(84, 92, 118), Color3.fromRGB(16, 20, 40)

local function part(parent, name, cf, size, color, material, solid: boolean)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = solid
	p.Parent = parent
	return p
end

function BoardBuilder.build(parent)
	local station = Layout.station
	local size = station.boardSize
	local w, h, middle = size.width, size.height, size.foot + size.height / 2
	local holder = Instance.new("Folder")
	holder.Name = "Leaderboards"
	for _, board in station.boards do
		local at = Vector3.new(board.pos.x, board.pos.y, board.pos.z)
		local base = CFrame.lookAt(at, Vector3.new(station.center.x, at.Y, station.center.z))
		local color = COLORS[board.id]
		local model = Instance.new("Model")
		model.Name = "Board_" .. board.id
		part(model, "Back", base * CFrame.new(0, middle, 0.6), Vector3.new(w, h, 1), METAL, Enum.Material.Metal, true)
		-- the front (-Z) looks at the spawn pad
		local screen = part(model, "Screen", base * CFrame.new(0, middle, 0), Vector3.new(w - 1, h - 1, 0.2), DARK, Enum.Material.SmoothPlastic, true)
		for _, side in { -1, 1 } do
			part(model, "Edge", base * CFrame.new(side * (w / 2 - 0.25), middle, 0), Vector3.new(0.3, h, 0.3), color, Enum.Material.Neon, false)
			part(model, "Rail", base * CFrame.new(0, middle + side * (h / 2 - 0.25), 0), Vector3.new(w, 0.3, 0.3), color, Enum.Material.Neon, false)
			part(model, "Foot", base * CFrame.new(side * (w / 2 - 2), size.foot / 2, 0.6), Vector3.new(1.4, size.foot, 1), METAL, Enum.Material.Metal, true)
		end
		screen:SetAttribute("Board", board.id)
		model.Parent = holder
		CollectionService:AddTag(screen, "LeaderBoard")
	end
	holder.Parent = parent
	return holder
end

return BoardBuilder

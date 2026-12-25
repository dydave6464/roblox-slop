-- The number of a player's ascensions, in a gold disc over their name, for everybody to see. The server's
-- Ascension writes it as an attribute of the player.
local Players = game:GetService("Players")

local UiKit = require(script.Parent.UiKit)

local STEP = 0.5 -- seconds between looks: characters come, go and stream in at any time
local SIGHT = 100 -- studs, as Roblox shows the names
local SIDE = 30 -- pixels, because the name below it has the same size at any distance
local EDGE = 3 -- the outline goes this far out of the disc
local RISE = 33 -- pixels from the head's point to the lower edge, over the name

local AscensionBadge = {}

local badges = {} -- player -> { gui, text }

function AscensionBadge.text(count: any): string?
	if type(count) ~= "number" or not (count >= 1) then
		return nil
	end
	return string.format("%d", count)
end

-- The disc, also for the window and the moment of an ascension: `side` high, wider when the number is long.
-- props: position, anchor, z.
function AscensionBadge.disc(parent: Instance, text: string, side: number, props: any?): Frame
	props = props or {}
	local plate = UiKit.plate(parent, "gold", {
		name = "Disc", size = UDim2.fromOffset(AscensionBadge.width(text, side), side), position = props.position, anchor = props.anchor,
		corner = math.ceil(side / 2), stroke = math.max(EDGE, math.floor(side * 0.06)), lip = math.max(3, math.floor(side * 0.08)), gloss = false,
	})
	plate.frame.ZIndex = props.z or 3
	UiKit.text(plate.face, text, { name = "Number", size = math.floor(side * 0.6) })
	return plate.frame
end

function AscensionBadge.width(text: string, side: number): number
	return math.max(side, math.ceil(side * (0.36 * #text + 0.4)))
end

local function build(head, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Name = "AscensionBadge"
	gui.Adornee = head
	local wide, high = AscensionBadge.width(text, SIDE) + 2 * EDGE, SIDE + 2 * EDGE
	gui.Size = UDim2.fromOffset(wide, high)
	gui.StudsOffset = Vector3.new(0, 1.6, 0)
	gui.SizeOffset = Vector2.new(0, (RISE + high / 2) / high)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.LightInfluence = 0
	gui.MaxDistance = SIGHT
	AscensionBadge.disc(gui, text, SIDE, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5) })
	gui.Parent = head
	return { gui = gui, text = text }
end

local function remove(player)
	if badges[player] then
		badges[player].gui:Destroy()
		badges[player] = nil
	end
end

local function refresh(player)
	local text = AscensionBadge.text(player:GetAttribute("Ascension"))
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local badge = badges[player]
	if badge and (not text or badge.gui.Parent ~= head or badge.text ~= text) then
		remove(player)
		badge = nil
	end
	if text and head and not badge then
		badges[player] = build(head, text)
	end
end

function AscensionBadge.start()
	Players.PlayerRemoving:Connect(remove)
	while true do
		for _, player in Players:GetPlayers() do
			refresh(player)
		end
		task.wait(STEP)
	end
end

return AscensionBadge

-- The colours and materials of changed robots: the skin of an event, and the darker body of a rare robot.
local Skins = {}

local Material = Enum.Material
-- main: the body. trim: smaller and darker parts. light: parts that already shine.
-- CrackedLava is dark by itself: its colour is the colour of the cracks.
local SKINS = {
	storm = { main = "3d4f8f", trim = "ffcf2e", light = "f2c230", mainOf = Material.Metal, trimOf = Material.SmoothPlastic, small = 1 },
	freeze = { main = "a9e2ff", trim = "5fb2e6", light = "8fdcff", mainOf = Material.Ice, trimOf = Material.Ice, small = 0.25 },
	dark = { main = "15111f", trim = "ff3df0", light = "1fd6b4", mainOf = Material.SmoothPlastic, trimOf = Material.Neon, small = 1 },
	gold = { main = "ffc21a", trim = "d08a10", light = "f5cf5a", mainOf = Material.Metal, trimOf = Material.Metal, small = 0.25 },
	meteor = { main = "ff9a4a", trim = "ff7a2a", light = "ff8a24", mainOf = Material.CrackedLava, trimOf = Material.CrackedLava, small = 0.25 },
}
local DARK = 0.6 -- the body of a rare robot, so its scales stand out

-- A texture would hide the new colour and material
local function bare(part)
	local texture = part:FindFirstChildOfClass("SurfaceAppearance")
	if texture then
		texture:Destroy()
	end
end

-- What an event does to the meshes of a robot. The colour with the biggest surface is the body. Tier 1 changes only the other colours.
function Skins.paint(meshes, event, tier)
	local skin, area, body = SKINS[event], {}, nil
	for _, part in meshes do
		if part.Material ~= Material.Neon then
			local size, key = part.Size, part.Color:ToHex()
			area[key] = (area[key] or 0) + size.X * size.Y + size.Y * size.Z + size.Z * size.X
			if not body or area[key] > area[body] then
				body = key
			end
		end
	end
	for _, part in meshes do
		local key = part.Color:ToHex()
		local bright = math.max(part.Color.R, part.Color.G, part.Color.B)
		if part.Material == Material.Neon then
			part.Color = Color3.fromHex(skin.light)
		elseif bright > 0.2 and (tier > 1 or key ~= body) then -- eyes and tyres stay dark
			local trim
			if tier == 1 then
				trim = event == "storm" or event == "dark"
			else
				trim = key ~= body and (event == "dark" or bright < 0.38 or area[key] < area[body] * skin.small)
			end
			bare(part)
			part.Color = Color3.fromHex(if trim then skin.trim else skin.main)
			part.Material = if trim then skin.trimOf else skin.mainOf
		end
	end
end

-- A textured body keeps its looks: the texture covers the darker colour
function Skins.darken(meshes)
	for _, part in meshes do
		if part.Material ~= Material.Neon then
			part.Color = Color3.new():Lerp(part.Color, DARK)
		end
	end
end

return Skins

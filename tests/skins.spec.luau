return function(Skins)
	local Material = Enum.Material
	-- A robot of one textured body, a small trim, a dark tyre and a lamp
	local function robot()
		local function part(size, color, material)
			local mesh = Instance.new("MeshPart")
			mesh.Size, mesh.Color, mesh.Material = Vector3.one * size, Color3.fromHex(color), material or Material.SmoothPlastic
			Instance.new("SurfaceAppearance").Parent = mesh
			return mesh
		end
		return { body = part(10, "5588aa"), trim = part(2, "cc8844"), tyre = part(3, "101010"), lamp = part(1, "ff0000", Material.Neon) }
	end
	local function textured(part)
		return part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
	end
	local events = { "storm", "freeze", "dark", "gold", "meteor" }

	return {
		{ "a whole new skin isn't hidden by a texture", function()
			for _, event in events do
				for tier = 2, 4 do
					local r = robot()
					Skins.paint(r, event, tier)
					assert(not textured(r.body) and not textured(r.trim), event .. tier)
					assert(r.body.Color ~= Color3.fromHex("5588aa"), event .. tier .. " new colour")
				end
			end
		end },
		{ "tier 1 keeps the body and changes the trim", function()
			for _, event in events do
				local r = robot()
				Skins.paint(r, event, 1)
				assert(textured(r.body) and r.body.Color:ToHex() == "5588aa", event .. " body")
				assert(not textured(r.trim) and r.trim.Color:ToHex() ~= "cc8844", event .. " trim")
			end
		end },
		{ "tyres and eyes stay as they are", function()
			local r = robot()
			Skins.paint(r, "gold", 4)
			assert(textured(r.tyre) and r.tyre.Color:ToHex() == "101010")
		end },
		{ "gold is metal, ice is ice and lava is lava", function()
			for event, material in { gold = Material.Metal, freeze = Material.Ice, meteor = Material.CrackedLava } do
				local r = robot()
				Skins.paint(r, event, 2)
				assert(r.body.Material == material, event)
			end
		end },
		{ "a rare robot gets darker, but its texture stays as it is", function()
			local r = robot()
			Skins.darken(r)
			local texture = assert(r.body:FindFirstChildOfClass("SurfaceAppearance"))
			assert(texture.Color == Color3.new(1, 1, 1), "texture")
			assert(r.body.Color ~= Color3.fromHex("5588aa"), "body")
			assert(r.lamp.Color:ToHex() == "ff0000", "lamps stay bright")
		end },
	}
end

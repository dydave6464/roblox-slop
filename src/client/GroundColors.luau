-- Terrain has one colour a material for the whole place, yet every planet has ground colours of its own: this client
-- gives Terrain those of the nearest planet. It changes in open space, where the ground of a planet is covered by its
-- far land or its stand-in, and in the same frame in which one arrives by a gate. Only this client sees it, and it
-- costs next to nothing (0.04 ms for 21 materials, no hitch).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Outlands = require(Shared:WaitForChild("Outlands"))

local MARGIN = 50 -- studs by which another planet has to be nearer: no switching to and fro half-way

local GroundColors = {}

local current: string?
local held: { { material: Enum.Material, color: Color3 } } = {} -- what Terrain has from us, as it reads it back
local water: Color3?
local checked = 0

local function outside(id: string, at: Vector3): number
	local P = Layout.planets[id]
	return (at - Vector3.new(P.center.x, P.center.y, P.center.z)).Magnitude - P.landRadius
end

local function nearest(at: Vector3): string?
	local best, least = current, if current then outside(current, at) - MARGIN else math.huge
	for id in Layout.planets do
		local far = outside(id, at)
		if id ~= current and far < least then
			best, least = id, far
		end
	end
	return best
end

local function paint(id: string)
	local terrain = workspace.Terrain
	current = id
	table.clear(held)
	for name, rgb in Outlands.palette(id) do
		local material = (Enum.Material :: any)[name]
		terrain:SetMaterialColor(material, Color3.fromRGB(rgb[1], rgb[2], rgb[3]))
		table.insert(held, { material = material, color = terrain:GetMaterialColor(material) })
	end
	local lakes = Outlands.data(id).water
	if lakes then
		terrain.WaterColor = Color3.fromRGB(lakes.color[1], lakes.color[2], lakes.color[3])
		water = terrain.WaterColor
	else
		water = nil
	end
end

-- Has the server replaced our colours? Any colour it changes sends all of its colours to every client. One material a
-- frame is looked at.
local function replaced(): boolean
	checked = checked % math.max(#held, 1) + 1
	local one = held[checked]
	return (one ~= nil and workspace.Terrain:GetMaterialColor(one.material) ~= one.color) or (water ~= nil and workspace.Terrain.WaterColor ~= water)
end

function GroundColors.current(): string?
	return current
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local id = nearest(camera.CFrame.Position)
	if id and (id ~= current or replaced()) then
		paint(id)
	end
end

function GroundColors.start()
	RunService:BindToRenderStep("GroundColors", Enum.RenderPriority.Last.Value, step) -- after the camera has moved
end

return GroundColors

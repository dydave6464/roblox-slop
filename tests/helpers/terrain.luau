-- Ground.luau on a Terrain that keeps what is written, and what the engine makes of it.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Fakes = require("./fakes")
local Layout = require("../../src/shared/Layout")
local Outlands = require("../../src/shared/Outlands")
local Relief = require("../../src/shared/Relief")

local VOXEL = 4
local SLICE = 32 -- columns
local AIR = roblox.Enum.Material.Air
local V3 = roblox.Vector3

local function randomOf(seed)
	local state = seed % 2147483646 + 1
	return {
		NextNumber = function(_, a, b)
			state = (state * 48271) % 2147483647
			local x = state / 2147483647
			return if a then a + x * (b - a) else x
		end,
	}
end

-- A Terrain that keeps what is written: slices[x][z], as it came.
-- options: noChannels = an engine without WriteVoxelChannels; frame = seconds each write takes, and
-- nothing is kept, or with `keeps` all is; only = planets; shared = other shared modules (helpers/wide);
-- fillBreaks(name) = this fill fails; players = who is there; simple = a thin sheet for every slice: for what is about
-- the order and the time of the writing, since the real ground of a wide land takes 10 seconds
local function load(options)
	options = options or {}
	local w = Fakes.new()
	local shared = options.shared or function(name)
		return ({ Layout = Layout, Outlands = Outlands, Relief = Relief })[name]
	end
	local layout = shared("Layout")
	if options.only then
		local all = layout
		layout = setmetatable({ planets = {} }, { __index = all })
		for _, id in options.only do
			layout.planets[id] = all.planets[id]
		end
	end
	local g = { w = w, slices = {}, writes = 0, fills = {}, colors = {}, warnings = {}, cleared = 0, order = {} }
	local busy = 0
	local function write(region, size, materials, solid, liquid)
		assert(size == VOXEL)
		if options.breaks and options.breaks(region) then
			error("no memory")
		end
		g.writes += 1
		busy += options.frame or 0
		local low = region.CFrame.Position - region.Size / 2
		local n = region.Size / VOXEL
		for axis, count in { #materials, #materials[1], #materials[1][1] } do
			assert(count == ({ n.X, n.Y, n.Z })[axis], "the tables do not fill the region")
		end
		assert(n.X * n.Y * n.Z <= 4194304, "more voxels than one call may write")
		if options.frame and not options.keeps then
			return
		end
		local x0, y0, z0 = low.X / VOXEL, low.Y / VOXEL, low.Z / VOXEL
		assert(x0 % 1 == 0 and y0 % 1 == 0 and z0 % 1 == 0, "not on the grid of the voxels")
		assert(x0 % n.X == 0 and z0 % n.Z == 0 and n.X == SLICE and n.Z == SLICE)
		g.slices[x0 // SLICE] = g.slices[x0 // SLICE] or {}
		g.slices[x0 // SLICE][z0 // SLICE] = { y0 = y0, materials = materials, solid = solid, liquid = liquid }
	end
	local terrain = {
		WriteVoxels = function(_, region, size, materials, solid)
			write(region, size, materials, solid)
		end,
		Clear = function()
			g.cleared += 1
			g.slices = {}
		end,
		SetMaterialColor = function(_, material, color)
			assert(g.colors[material] == nil, "two planets colour one material")
			g.colors[material] = color
		end,
	}
	if not options.noChannels then
		function terrain.WriteVoxelChannels(_, region, size, channels)
			write(region, size, channels.SolidMaterial, channels.SolidOccupancy, channels.LiquidOccupancy)
		end
	end
	for _, name in { "FillBall", "FillBlock", "FillCylinder" } do
		terrain[name] = function(_, ...)
			if options.fillBreaks and options.fillBreaks(name) then
				error("no memory")
			end
			for _, value in { ... } do
				assert(value ~= nil and (type(value) ~= "number" or value > 0))
			end
			table.insert(g.fills, { name, ... })
		end
	end
	g.terrain, g.layout = terrain, layout
	g.Ground = luau.load(luau.compile(fs.readFile("src/server/Ground.luau")), {
		debugName = "Ground",
		environment = setmetatable({
			game = {
				GetService = function(_, name)
					if name == "Players" then
						return { GetPlayers = function() return options.players or {} end }
					end
					return { Shared = { Layout = layout, Outlands = shared("Outlands"), Relief = shared("Relief") } }
				end,
			},
			workspace = { Terrain = terrain },
			task = { spawn = w.spawn, wait = w.wait },
			os = {
				clock = function()
					return w.now + busy
				end,
			},
			warn = function(text)
				table.insert(g.warnings, text)
			end,
			require = function(what)
				return what
			end,
			Random = { new = randomOf },
			Enum = roblox.Enum, Vector3 = V3, CFrame = roblox.CFrame, Region3 = roblox.Region3, Color3 = roblox.Color3,
		}, { __index = getfenv() }),
	})()
	if options.simple then
		local mats, occs = { table.create(SLICE, roblox.Enum.Material.Rock) }, { table.create(SLICE, 1) }
		local materials, occupancy = table.create(SLICE, mats), table.create(SLICE, occs)
		g.Ground.slice = function(id, cx, cz, pause)
			for _ = 1, 4 do
				pause()
			end
			local y = layout.planets[id].groundY // VOXEL
			return { min = V3.new(cx, y, cz) * VOXEL, max = V3.new(cx + SLICE, y + 1, cz + SLICE) * VOXEL, materials = materials, occupancy = occupancy }
		end
	end
	return g
end

-- The height at which the engine draws the surface of a column, as measured in Studio.
local function surfaceOf(column): number?
	local top = nil
	for y, cell in column do
		if cell[2] > 0 and (not top or y > top) then
			top = y
		end
	end
	return if top then top * VOXEL + 2 + VOXEL * column[top][2] else nil
end

-- { [y] = { material, fullness, water } } in voxels, or nil where nothing is.
local function columnAt(g, x: number, z: number)
	local cx, cz = x // VOXEL, z // VOXEL
	local row = g.slices[cx // SLICE]
	local slice = row and row[cz // SLICE]
	if not slice then
		return nil
	end
	local i, k, column, some = cx % SLICE + 1, cz % SLICE + 1, {}, false
	for j, sheet in slice.solid[i] do
		local full, water = sheet[k], if slice.liquid then slice.liquid[i][j][k] else 0
		assert(full >= 0 and full <= 1 and water >= 0 and water <= 1)
		if slice.materials[i][j][k] == AIR then
			assert(full == 0)
		end
		if full > 0 or water > 0 then
			column[slice.y0 + j - 1] = { slice.materials[i][j][k], full, water }
			some = true
		end
	end
	return if some then column else nil
end

return { load = load, surfaceOf = surfaceOf, columnAt = columnAt, VOXEL = VOXEL, SLICE = SLICE }

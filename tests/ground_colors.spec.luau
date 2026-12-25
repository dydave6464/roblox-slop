-- GroundColors: Terrain takes the colours of the nearest planet, on this client only.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")

local V3 = roblox.Vector3

local function middle(id: string): any
	local c = Layout.planets[id].center
	return V3.new(c.x, c.y, c.z)
end

-- Two planets that share Rock, each with a colour of its own for it.
local PALETTES = {
	crystal = { Rock = { 10, 20, 30 }, Sand = { 40, 50, 60 } },
	frozen = { Rock = { 200, 210, 220 }, Snow = { 250, 250, 250 } },
}

local function load()
	local w = { colors = {}, sets = 0, camera = { CFrame = roblox.CFrame.new(0, 510, 0) } }
	local terrain = {
		SetMaterialColor = function(_, material, color)
			w.sets += 1
			w.colors[material] = color
		end,
		GetMaterialColor = function(_, material)
			return w.colors[material]
		end,
	}
	w.terrain = terrain
	local modules = {
		Layout = Layout,
		Outlands = {
			palette = function(id)
				return PALETTES[id] or Outlands.palette(id)
			end,
			data = Outlands.data,
		},
	}
	local env = {
		game = {
			GetService = function(_, name)
				if name == "RunService" then
					return {
						BindToRenderStep = function(_, _name, _priority, step)
							w.frame = step
						end,
					}
				end
				return {
					WaitForChild = function()
						return {
							WaitForChild = function(_, module)
								return module
							end,
						}
					end,
				}
			end,
		},
		require = function(name)
			return assert(modules[name], name)
		end,
		workspace = { Terrain = terrain, CurrentCamera = w.camera },
		Color3 = roblox.Color3,
		Vector3 = V3,
		Enum = { Material = setmetatable({}, { __index = function(_, name) return name end }), RenderPriority = { Last = { Value = 2000 } } },
	}
	w.GroundColors = luau.load(luau.compile(fs.readFile("src/client/GroundColors.luau")), {
		debugName = "GroundColors",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	function w.at(position, frames)
		w.camera.CFrame = roblox.CFrame.new(position)
		for _ = 1, frames or 1 do
			w.frame(1 / 60)
		end
	end
	w.GroundColors.start()
	return w
end

local function rgb(c)
	return roblox.Color3.fromRGB(c[1], c[2], c[3])
end

return function(t)
	t.describe("GroundColors", function()
		t.it("takes the colours of a planet in the very frame one arrives there", function()
			local w = load()
			w.at(middle("crystal"))
			t.expect(w.colors.Rock).toBe(rgb(PALETTES.crystal.Rock))
			t.expect(w.colors.Sand).toBe(rgb(PALETTES.crystal.Sand))
			w.at(middle("frozen"))
			t.expect(w.colors.Rock).toBe(rgb(PALETTES.frozen.Rock))
			t.expect(w.colors.Snow).toBe(rgb(PALETTES.frozen.Snow))
		end)

		t.it("changes only in open space: over a planet and 300 studs round it the colours are its own", function()
			local w = load()
			for id, P in Layout.planets do
				for a = 0, 330, 30 do
					local out = P.landRadius + 300
					w.at(middle(id) + V3.new(math.cos(math.rad(a)) * out, 200, math.sin(math.rad(a)) * out))
					t.expect(w.GroundColors.current()).toBe(id)
				end
			end
		end)

		t.it("writes nothing while one stays near a planet", function()
			local w = load()
			w.at(middle("crystal"))
			local before = w.sets
			w.at(middle("crystal") + V3.new(200, 50, 0), 100)
			t.expect(w.sets).toBe(before)
		end)

		t.it("does not switch to and fro half-way between two planets", function()
			local w = load()
			local a, b = middle("crystal"), middle("frozen")
			local ra, rb = Layout.planets.crystal.landRadius, Layout.planets.frozen.landRadius
			local way = b - a
			local half = a + way.Unit * ((way.Magnitude + ra - rb) / 2)
			w.at(a)
			w.at(half)
			local before = w.sets
			for i = 1, 20 do
				w.at(half + way.Unit * (if i % 2 == 0 then 10 else -10))
			end
			t.expect(w.sets).toBe(before)
		end)

		t.it("puts its colours back after the server has replaced them", function()
			-- one colour set on the server sends all of the server's colours to every client
			local w = load()
			w.at(middle("frozen"))
			for name in w.colors do
				w.colors[name] = roblox.Color3.new()
			end
			w.at(middle("frozen"), 5)
			t.expect(w.colors.Rock).toBe(rgb(PALETTES.frozen.Rock))
			t.expect(w.colors.Snow).toBe(rgb(PALETTES.frozen.Snow))
		end)

		t.it("brings the water's colour with it", function()
			local w = load()
			w.at(middle("crystal"))
			t.expect(w.terrain.WaterColor).toBe(rgb(Outlands.data("crystal").water.color))
		end)
	end)
end

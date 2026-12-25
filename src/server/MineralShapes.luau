--[[ What the minerals look like: clusters of pointed crystals, broken lumps of ore, burst stones, each variety melted
from many pieces (ShapeKit). The node itself, an invisible part, stays what one clicks and what Mining measures by; what is
drawn hangs under it, so that it is hidden, comes back and lights up with it. ]]
local ShapeKit = require(script.Parent.ShapeKit)

local MineralShapes = {}

local PI, TAU = math.pi, math.pi * 2
local V, CF, A = Vector3.new, CFrame.new, CFrame.Angles
local M = Enum.Material
local UP = Vector3.yAxis
local body, add, lump, ball, claw = ShapeKit.body, ShapeKit.add, ShapeKit.lump, ShapeKit.ball, ShapeKit.claw
local blade, crystal, spindle = ShapeKit.blade, ShapeKit.crystal, ShapeKit.spindle
local lean, round = ShapeKit.lean, ShapeKit.round

local function C(hex: number): Color3
	return Color3.fromRGB(hex // 65536, hex // 256 % 256, hex % 256)
end

---------------------------------------------------------------- the minerals
--[[ varieties: functions that answer the bodies of one variety; the first body is solid. Ground at y = 0, everything
reaches a little under it. Common ones are knee-high to waist-high and matt, special ones tower and have a core that
shines. Neon shows far paler than its colour, so its colours are deep. ]]
local S = {}

-- Crystal: milky points on a grey foot; one large, two or three small
S.quartz = {
	function()
		local b = body(M.SmoothPlastic)
		lump(b, V(0, 0, 0), V(2.6, 1.3, 2.4), C(0x7F8296), 0.4)
		crystal(b, V(-0.1, -0.4, 0), V(0.16, 1, -0.1), 3.9, 1.25, C(0xC9D2E2), C(0xEEF3FA), 0.2)
		crystal(b, V(0.6, -0.4, 0.2), V(0.75, 1, 0.3), 2.3, 0.8, C(0xB9C3D6), C(0xE4EAF4), 0.9)
		crystal(b, V(-0.6, -0.4, -0.2), V(-0.85, 1, 0.35), 1.9, 0.7, C(0xB9C3D6), C(0xE4EAF4), 0.5)
		return { b }
	end,
	function()
		local b = body(M.SmoothPlastic)
		lump(b, V(0.2, 0, 0), V(2.9, 1.1, 2), C(0x74788C), 1.3)
		crystal(b, V(-0.5, -0.4, 0), V(-0.34, 1, 0.2), 3.6, 1.1, C(0xC9D2E2), C(0xEEF3FA), 0.7)
		crystal(b, V(0.4, -0.5, 0.1), V(0.3, 1, -0.24), 3, 0.95, C(0xBFC9DB), C(0xE8EDF6), 0.1)
		crystal(b, V(0.9, -0.3, 0.3), V(1.3, 1, 0.5), 1.8, 0.62, C(0xB4BED2), C(0xE4EAF4), 0.4)
		crystal(b, V(-0.2, -0.4, -0.6), V(-0.3, 1, -1.1), 1.9, 0.62, C(0xB4BED2), C(0xE4EAF4), 0.8)
		return { b }
	end,
	function() -- one fallen over another
		local b = body(M.SmoothPlastic)
		lump(b, V(-0.2, 0, 0.2), V(2.3, 1.2, 2.6), C(0x7F8296), 2.2)
		crystal(b, V(-1.5, 0.3, -0.4), V(1, 0.42, 0.25), 3.3, 1.05, C(0xBFC9DB), C(0xEEF3FA), 0.3)
		crystal(b, V(-0.1, -0.4, 0.5), V(-0.2, 1, 0.3), 3.4, 1, C(0xC9D2E2), C(0xEEF3FA), 0.6)
		crystal(b, V(-0.6, -0.4, 0.1), V(-0.9, 1, 0.1), 2, 0.62, C(0xB9C3D6), C(0xE4EAF4), 0)
		return { b }
	end,
}

-- Crystal: violet points that break out of dark rock
local PLUM, VIOLET, LILAC, STONE = C(0x4A1596), C(0x7C2CDC), C(0xB06BFF), C(0x352E48)
S.amethyst = {
	function()
		local b = body(M.Glass, { refl = 0.08 })
		crystal(b, V(0, -0.5, 0), V(0.1, 1, 0.08), 6.2, 1.7, VIOLET, LILAC, 0.2, 0.42)
		for i, one in { { 0.3, 0.42, 4.6, 1.25 }, { 2.3, 0.5, 4.1, 1.15 }, { 4.2, 0.62, 3.5, 1.05 }, { 5.3, 1.0, 2.6, 0.8 } } do
			crystal(b, round(one[1], 0.7, -0.5), lean(one[1], one[2]), one[3], one[4], PLUM, if i % 2 == 0 then LILAC else VIOLET, i, 0.42)
		end
		for i = 0, 3 do
			lump(b, round(i * 1.6 + 0.5, 1.5, 0), V(1.8, 1.4, 1.6), STONE, i * 1.3)
		end
		return { b }
	end,
	function() -- half a geode, its hollow full of points
		local b = body(M.Glass, { refl = 0.08 })
		for i = 0, 4 do
			local a = 0.5 + i * 0.68
			lump(b, round(a, 1.66, 0.7 + math.sin(i / 4 * PI) * 1.7), V(1.9, 2.5, 1.7), if i % 2 == 0 then STONE else C(0x453A5C), a)
		end
		for i = 0, 6 do
			local a = 0.3 + i * 0.6
			crystal(b, round(a, 1, 0.2 + math.sin(i / 6 * PI) * 1.6), V(-math.cos(a) * 0.55, 0.75, -math.sin(a) * 0.55 - 0.45), 2.2 + i % 3 * 0.5, 0.8, PLUM, if i % 2 == 0 then LILAC else VIOLET, i, 0.45)
		end
		crystal(b, V(0.1, -0.5, 0), V(0.05, 1, -0.22), 5.6, 1.45, VIOLET, LILAC, 0.4, 0.42)
		return { b }
	end,
	function()
		local b = body(M.Glass, { refl = 0.08 })
		crystal(b, V(-0.6, -0.5, 0), V(-0.3, 1, 0.1), 5.8, 1.5, VIOLET, LILAC, 0.5, 0.42)
		crystal(b, V(0.6, -0.5, 0.2), V(0.34, 1, -0.05), 4.9, 1.38, PLUM, LILAC, 0, 0.42)
		crystal(b, V(0.1, -0.5, -0.8), V(0.1, 1, -0.75), 3.4, 1.05, PLUM, VIOLET, 0.8, 0.42)
		crystal(b, V(0.2, -0.5, 0.9), V(-0.1, 1, 0.9), 2.8, 0.9, PLUM, LILAC, 0.3, 0.42)
		for i = 0, 2 do
			lump(b, round(i * 2.1, 1.4, 0), V(2, 1.3, 1.7), STONE, i * 0.9)
		end
		return { b }
	end,
}

-- Crystal, special: a great crystal split open from top to foot, with the light in the split
local function glowingCrystal(turn: number, tall: number, sides)
	return function()
		local skin, core = body(M.Glass, { refl = 0.12 }), body(M.Neon, { glow = true })
		local dir = V(0.12 * math.cos(turn), 1, 0.12 * math.sin(turn))
		spindle(core, V(0, -1, 0), dir, tall * 1.02, 1.7, C(0xB40C84), 0.42, turn)
		for i = 0, 2 do
			local a = turn + i * TAU / 3
			blade(skin, round(a, 0.88, -1.2), dir + round(a, 0.03, 0), tall * (1 - i * 0.09), 2.05, 1.45, if i == 1 then C(0x3E0848) else C(0x26062F), PI / 2 - a, 0.4)
		end
		for i, one in sides do
			local out = lean(one[1], one[2])
			blade(skin, round(one[1], 1.35, -0.8), out, one[3], one[4], one[4] * 0.75, if i % 2 == 0 then C(0x26062F) else C(0x450A50), one[1], 0.32)
			blade(core, round(one[1], 1.35, -0.8) + out.Unit * one[3] * 0.34 + UP * one[4] * 0.2, out, one[3] * 0.56, one[4] * 0.36, one[4] * 0.62, C(0xC01690), one[1], 0.3)
		end
		return { skin, core }
	end
end
S.glowing_crystal = {
	glowingCrystal(0.4, 11.2, { { 0.2, 0.55, 6.4, 1.9 }, { 2.6, 0.57, 5.2, 1.6 }, { 4.4, 0.75, 4, 1.3 } }),
	glowingCrystal(1.9, 10.4, { { 1.1, 0.42, 7.4, 1.9 }, { 3.6, 0.72, 4.4, 1.5 }, { 5.2, 0.52, 5.4, 1.5 } }),
}

-- Crystal, outland: a milky crystal in three splinters; between them it shines blue, red and gold, so that its colour
-- changes as one walks round it
local OPAL = { C(0x0E86C8), C(0xC41472), C(0xD98406) }
local MILK, MILK2 = C(0x8E80B4), C(0x62568C)
local function starOpal(turn: number, slant: number, sides)
	return function()
		local milk, shine = body(M.Glass, { refl = 0.2 }), body(M.Neon, { glow = true })
		local dir = V(math.cos(turn) * slant, 1, math.sin(turn) * slant)
		for i = 0, 2 do
			local a = turn + i * TAU / 3
			blade(milk, round(a, 0.62, -1), dir + round(a, 0.03, 0), 8 - i * 1.1, 2, 1.2, if i == 1 then MILK2 else MILK, PI / 2 - a, 0.42)
			blade(shine, round(a + PI / 3, 0.42, -0.6), dir + round(a + PI / 3, 0.04, 0), 7 - i * 0.7, 0.72, 0.72, OPAL[i + 1], a, 0.45)
		end
		for i, one in sides do
			local out = lean(turn + one[1], one[2])
			local foot = round(turn + one[1], 1.1, -0.7)
			blade(milk, foot, out, one[3], one[4], one[4] * 0.7, if i % 2 == 0 then MILK else MILK2, one[1], 0.3)
			blade(shine, foot + out.Unit * one[3] * 0.3 + UP * 0.25, out, one[3] * 0.54, one[4] * 0.3, one[4] * 0.55, OPAL[i % 3 + 1], one[1], 0.35)
		end
		return { milk, shine }
	end
end
S.star_opal = {
	starOpal(0.2, 0.3, { { 2.2, 0.5, 4.6, 1.3 }, { 3.9, 0.75, 3.6, 1.1 }, { 5.4, 0.9, 2.8, 0.9 } }),
	starOpal(1.4, 0.12, { { 0.4, 0.6, 4.4, 1.3 }, { 2.7, 0.55, 5, 1.4 }, { 4.6, 1, 2.8, 0.9 } }),
	starOpal(2.6, 0.42, { { 3, 0.3, 5.2, 1.4 }, { 1.4, 0.8, 3.2, 1 } }),
}

-- Volcanic: broken dark lava, cold, with sharp edges
local ASH, SOOT, RUST = C(0x5C4E4B), C(0x443A3A), C(0x7A4A38)
S.basalt = {
	function()
		local b = body(M.Slate)
		lump(b, V(-0.27, 0.8, 0), V(3.6, 3.4, 3.2), ASH, 0.3, SOOT)
		lump(b, V(1.1, 0.4, 0.47), V(2, 1.9, 2.2), SOOT, 1.4, RUST)
		blade(b, V(-0.9, -0.3, -0.7), V(-0.35, 1, -0.2), 3.2, 1.5, 1.1, SOOT, 0.4)
		return { b }
	end,
	function()
		local b = body(M.Slate)
		lump(b, V(0.3, 0.6, 0.2), V(3.9, 2.7, 3), SOOT, 2.1, ASH)
		blade(b, V(0.6, -0.4, 0), V(0.4, 1, 0.1), 3.5, 1.9, 1.3, ASH, 1)
		blade(b, V(-0.6, -0.4, 0.3), V(-0.6, 1, 0.3), 2.8, 1.5, 1.1, RUST, 0.2)
		lump(b, V(-1.45, 0.2, -0.68), V(1.6, 1.4, 1.5), ASH, 0.6)
		return { b }
	end,
	function()
		local b = body(M.Slate)
		lump(b, V(-0.75, 0.7, 0.26), V(2.8, 2.9, 2.6), ASH, 1.1, RUST)
		lump(b, V(0.78, 0.5, -0.38), V(2.6, 2.2, 2.5), SOOT, 2.6, ASH)
		lump(b, V(0.4, 0.2, 1.5), V(1.5, 1.2, 1.5), SOOT, 0.2)
		return { b }
	end,
}

-- Volcanic: black glass, splintered into razors
local INK, NIGHT, EDGE = C(0x120B1E), C(0x24163C), C(0x5B3A92)
local function obsidian(turn: number, blades)
	return function()
		local b = body(M.Glass, { refl = 0.3 })
		lump(b, V(0, 0.5, 0), V(3.6, 2.6, 3.4), INK, turn, NIGHT)
		for i, one in blades do
			blade(b, round(one[1], 0.75, -0.6), lean(one[1], one[2]), one[3], one[4], one[4] * 0.42, if i % 3 == 0 then EDGE elseif i % 2 == 0 then NIGHT else INK, one[1] + 0.6, 0.24)
		end
		return { b }
	end
end
S.obsidian = {
	obsidian(0.3, { { 0, 0.12, 6.6, 2.3 }, { 1.3, 0.45, 5, 1.9 }, { 2.6, 0.5, 4.6, 1.7 }, { 4, 0.41, 5.4, 2 }, { 5.3, 0.78, 3.4, 1.4 } }),
	obsidian(1.5, { { 0.5, 0.35, 6.2, 2.2 }, { 1.4, 0.3, 5.4, 2 }, { 2.2, 0.6, 4, 1.6 }, { 3.7, 0.57, 4.2, 1.6 }, { 5, 0.4, 4.8, 1.8 } }),
	obsidian(2.6, { { 3.4, 0.2, 6.4, 2.1 }, { 0.2, 0.3, 5.8, 2.2 }, { 1.9, 0.72, 3.6, 1.5 }, { 4.8, 0.65, 3.8, 1.5 } }),
}

-- Volcanic, special: a boulder that bursts; plates of crust with the fire between them, and horns
local function lava(turn: number, horns)
	return function()
		local crust, fire = body(M.Slate), body(M.Neon, { glow = true })
		local mid = V(0, 3, 0)
		ball(fire, mid, 6.3, C(0xDC3C06))
		for row, one in { { 5, -0.42, 2.7 }, { 5, 0.24, 2.9 }, { 4, 0.92, 2.6 } } do
			for i = 0, one[1] - 1 do
				local a, up = turn + row * 0.63 + i / one[1] * TAU, one[2]
				local out = V(math.cos(a) * math.cos(up), math.sin(up), math.sin(a) * math.cos(up))
				lump(crust, mid + out * 2.26, V(1, 1, 1) * one[3], if (i + row) % 2 == 0 then C(0x3A2C2C) else C(0x261D20), a * 1.7 + row, C(0x2E2326))
			end
		end
		for _, one in horns do
			claw(crust, round(one[1], 2, 3.4), one[1], 0.85, -0.5, one[2], 1.9, C(0x241C20), 3, C(0x120D10))
			blade(fire, round(one[1] + 0.5, 1.6, 4.4), lean(one[1] + 0.5, 0.5), 3.4, 1.1, 0.8, C(0xF07A08), one[1], 0.3)
		end
		return { crust, fire }
	end
end
S.lava_mineral = {
	lava(0, { { 0.6, 6.2 }, { 2.7, 5.4 }, { 4.7, 5.8 } }),
	lava(1.4, { { 0, 5.6 }, { 1.9, 6.4 }, { 3.4, 4.8 }, { 5, 5.8 } }),
}

-- Volcanic, outland: glass that froze as it blazed; tongues with the ember still in them
local function fireGlass(turn: number, tongues)
	return function()
		local glass, ember = body(M.Glass, { refl = 0.15 }), body(M.Neon, { glow = true })
		for i, one in tongues do
			local a = turn + one[1]
			claw(glass, round(a, one[2], -0.5), a, one[4], -one[4] * 0.55, one[3], one[5], if i % 2 == 0 then C(0x6E1A06) else C(0x480C05), 4, C(0xB4540C))
			blade(ember, round(a + 0.8, one[2] * 0.7, 0), lean(a + 0.8, one[4] * 0.6), one[3] * 0.62, one[5] * 0.6, one[5] * 0.5, C(0xEE7C06), a, 0.35)
		end
		lump(glass, V(0, 0.1, 0), V(3, 1.3, 2.8), C(0x3A1210), turn)
		return { glass, ember }
	end
end
S.fire_glass = {
	fireGlass(0.2, { { 0, 0.4, 7.8, 0.35, 1.7 }, { 1.9, 1.2, 5.8, 0.6, 1.3 }, { 3.6, 1.2, 5, 0.65, 1.2 }, { 5.2, 1.3, 4, 0.75, 1.05 } }),
	fireGlass(2, { { 0, 0.6, 7.2, 0.45, 1.6 }, { 2.6, 1, 6.2, 0.5, 1.4 }, { 4.5, 1.3, 4.4, 0.75, 1.1 } }),
}

-- Frozen: blue-grey ore under hoarfrost, with pale needles
local IRON, STEEL, RIME = C(0x3E5878), C(0x557396), C(0xB9D4EE)
S.frost_ore = {
	function()
		local b = body(M.Slate)
		lump(b, V(0, 0.7, 0), V(3.7, 2.9, 3.3), IRON, 0.6, STEEL)
		for i, one in { { 0.4, 1.2, 0.5, 1.8 }, { 0.9, 1.3, 0.9, 1.3 }, { 3.4, 1.1, 0.6, 1.6 }, { 5, 1.3, 1.1, 1.2 } } do
			blade(b, round(one[1], one[2] * 0.7, 1), lean(one[1], one[3]), one[4], 0.75, 0.6, RIME, i)
		end
		return { b }
	end,
	function()
		local b = body(M.Slate)
		lump(b, V(-0.6, 0.6, 0.2), V(3.1, 2.7, 2.8), STEEL, 1.9, IRON)
		lump(b, V(1.2, 0.3, -0.45), V(2.1, 1.8, 2), IRON, 0.7, STEEL)
		for i, one in { { 0, 0.4, 2, V(0.4, 1.1, -0.1) }, { 1, 0.9, 1.4, V(1, 0.7, -0.6) }, { 2.4, 0.5, 1.7, V(-0.9, 1.2, 0.4) } } do
			blade(b, one[4], lean(one[1], one[2]), one[3], 0.8, 0.6, RIME, i)
		end
		return { b }
	end,
	function() -- split by the frost
		local b = body(M.Slate)
		lump(b, V(-0.86, 0.6, 0), V(2.4, 3.1, 2.8), IRON, 0.2, STEEL)
		lump(b, V(1.1, 0.5, 0.2), V(2.2, 2.6, 2.6), STEEL, 2.4, IRON)
		for i = -1, 1 do
			blade(b, V(0.05, 0.1, i * 0.8), V(i * 0.12, 1, i * 0.4), 2.7 - math.abs(i) * 0.5, 0.8, 0.7, RIME, i)
		end
		return { b }
	end,
}

-- Frozen: tall clear splinters, white at the edge
local DEEP, CYAN, SNOW = C(0x1467B4), C(0x38AEE6), C(0xC4EEFC)
local function blueIce(turn: number, splinters)
	return function()
		local b = body(M.Glass, { refl = 0.12 })
		for i, one in splinters do
			local a = turn + one[1]
			local foot, dir = round(a, one[5] or 0.7, -0.7), lean(a, one[2])
			blade(b, foot, dir, one[3], one[4], one[4] * 0.66, if i % 2 == 0 then DEEP else CYAN, a + 0.4, 0.22)
			blade(b, foot + dir.Unit * one[3] * 0.45, dir, one[3] * 0.57, one[4] * 0.16, one[4] * 0.62, SNOW, a + 0.4, 0.3)
		end
		lump(b, V(0, 0, 0), V(3.4, 1.5, 3.2), C(0x8FCBE8), turn)
		return { b }
	end
end
S.blue_ice = {
	blueIce(0, { { 0, 0.1, 7, 2, 0.2 }, { 1.2, 0.42, 5, 1.6 }, { 3.2, 0.5, 4.6, 1.5 }, { 4.8, 0.75, 3.4, 1.2 } }),
	blueIce(1.1, { { 0, 0.3, 6.6, 1.9 }, { 2.9, 0.28, 5.8, 1.7 }, { 1.5, 0.78, 3.4, 1.3 }, { 4.6, 0.85, 3.2, 1.2 } }),
	blueIce(2.3, { { 0, 0.41, 5.6, 1.8 }, { 0.8, 0.28, 6.6, 1.9, 0.3 }, { 2.4, 0.52, 4.4, 1.5 }, { 4, 0.88, 3.2, 1.2 } }),
}

-- Frozen, special: the hand of a machine out of the ice, closed round its core, which still runs
local BRONZE, DARK, WORN = C(0x7A5838), C(0x343A48), C(0xA67C48)
local function robotPart(turn: number, fingers)
	return function()
		local metal, core = body(M.CorrodedMetal), body(M.Neon, { glow = true })
		ball(core, V(0, 5.4, 0), 3.5, C(0xC85A04))
		-- the wrist: a broken joint in the ice, and the palm
		crystal(metal, V(0, -1, 0), V(0.05, 1, 0.05), 3.4, 3.6, DARK, DARK, turn, 0.2)
		for i = 0, 5 do
			local a = turn + i / 6 * TAU
			blade(metal, round(a, 1.4, 0.2), lean(a, 0.62), 3.2, 1.2, 1.9, if i % 2 == 0 then BRONZE else WORN, -a, 0.55)
		end
		-- two rings round the core, not closed any more
		for i = 0, 8 do
			local a = turn + i / 11 * TAU
			add(metal, "Part", CF(0, 5.4, 0) * A(0.5, turn, 0.3) * A(0, a, 0) * CF(2.55, 0, 0), V(0.4, 0.75, 1.75), WORN)
		end
		for _, one in fingers do
			local a = turn + one[1]
			claw(metal, round(a, 1.66, 2.1), a, 0.82, -0.85, one[2] * 0.95, 1.6, BRONZE, 3, DARK)
			blade(metal, round(a, 2.4, 3), lean(a, 0.74), 2.2, 1.3, 1.5, DARK, -a, 0.45) -- a spur at the knuckle
		end
		return { metal, core }
	end
end
S.ancient_robot_part = {
	robotPart(0.3, { { 0, 8.6 }, { 1.35, 8 }, { 2.7, 8.8 }, { 4.6, 7.6 } }),
	robotPart(1.7, { { 0, 8.2 }, { 1.9, 8.8 }, { 3.6, 8.2 }, { 4.8, 6 } }), -- its last finger is broken
}

-- Frozen, outland: a curtain of ice as the light in the sky above it, green into violet
local AURORA = { C(0x0C6E50), C(0x1A8C68), C(0x147C88), C(0x32439C), C(0x521F92) }
local function auroraIce(turn: number, bow: number, peak: number)
	return function()
		local ice, shine = body(M.Glass, { refl = 0.15 }), body(M.Neon, { glow = true })
		for i = 0, 4 do
			local t = i / 4 * 2 - 1
			local foot = V(t * 2.2, -0.7, math.sin(t * PI) * bow)
			local h = 8 - math.abs(t - peak) * 2.9
			local dir = V(t * 0.26, 1, math.cos(i * 1.9 + turn) * 0.16)
			blade(ice, foot, dir, h, 1.9, 0.85, AURORA[i + 1], turn + bow * 0.3, 0.3)
			if i > 0 then
				blade(shine, foot + V(-0.6, 0.4, 0.1), dir, h * 0.84, 0.55, 0.6, if i < 3 then C(0x0CC878) else C(0x7A20E0), 0, 0.5)
			end
		end
		return { ice, shine }
	end
end
S.aurora_ice = { auroraIce(0, 0.9, 0.1), auroraIce(0.3, -1.1, -0.6), auroraIce(-0.2, 0.5, 0.7) }

-- Toxic: a lump the slime eats into: it lies on it in blisters and runs down its sides
local MOSS, MUD, SLIME, SLIME2 = C(0x4A523A), C(0x363D2C), C(0x5F9E22), C(0x7EBE30)
local function slimeRock(turn: number, size: Vector3, blisters, runs)
	return function()
		local b = body(M.SmoothPlastic)
		lump(b, V(0, 0.8, 0), size, MOSS, turn, MUD)
		for i, one in blisters do
			ball(b, round(turn + one[1], one[2], one[3]), one[4], if i % 2 == 0 then SLIME2 else SLIME)
		end
		for i, one in runs do
			local a = turn + one[1]
			local top = round(a, size.X * 0.2, size.Y * 0.5 + 0.7)
			blade(b, top, round(a, 0.75, -1), one[2], 1.15, 0.8, if i % 2 == 0 then SLIME else SLIME2, PI / 2, 0.3)
		end
		return { b }
	end
end
S.slime_rock = {
	slimeRock(0.3, V(3.9, 3, 3.5), { { 0, 0.3, 1.9, 1.7 }, { 2.2, 1, 1.6, 1.3 }, { 4.4, 1.1, 1.3, 1.1 }, { 5.4, 1.5, 0.6, 0.8 } }, { { 0.6, 2.7 }, { 1.9, 2.3 }, { 3.3, 2.8 }, { 5, 2.2 } }),
	slimeRock(1.6, V(3.4, 3.3, 3.7), { { 0, 0.5, 2, 1.5 }, { 3, 0.7, 1.8, 1.5 }, { 1.5, 1.4, 1, 1 } }, { { 0.2, 2.9 }, { 2.4, 2.5 }, { 4.3, 2.8 } }),
	slimeRock(2.8, V(4.2, 2.5, 3.4), { { 0, 0.9, 1.4, 1.6 }, { 2.9, 0.8, 1.5, 1.3 }, { 4.5, 1.5, 0.7, 1 } }, { { 1.2, 2.4 }, { 3.6, 2.5 }, { 5.2, 2.3 } }),
}

-- Toxic: hooked thorns of glass, all from one root
local BILE, ACID, PALE = C(0x33480A), C(0x567410), C(0xA4C030)
local function acidGlass(turn: number, thorns)
	return function()
		local b = body(M.Glass, { refl = 0.12 })
		for i, one in thorns do
			local a = turn + one[1]
			claw(b, round(a, 0.6, -0.5), a, one[2], one[3], one[4], one[5], if i % 2 == 0 then BILE else ACID, 4, PALE)
		end
		lump(b, V(0, 0, 0), V(2.9, 1.7, 2.7), C(0x2C3614), turn)
		return { b }
	end
end
S.acid_glass = {
	acidGlass(0, { { 0, -0.1, 0.5, 6.6, 1.9 }, { 1.9, 0.25, 0.75, 4.3, 1.5 }, { 3.5, 0.15, 0.68, 4.8, 1.6 }, { 5.1, 0.45, 1, 3, 1.2 } }),
	acidGlass(1.2, { { 0, 0.5, -0.4, 6.4, 1.8 }, { 2.2, 0.5, -0.5, 5.6, 1.6 }, { 4.2, 0.6, -0.5, 4.8, 1.5 } }),
	acidGlass(2.5, { { 0, 0.1, 0.6, 6, 1.8 }, { 0.9, 0.4, 0.8, 3.6, 1.4 }, { 3.2, 0, 0.7, 5.2, 1.6 }, { 4.7, 0.45, 1, 3, 1.2 } }),
}

-- Toxic, special: a dark stone that something has burst; it grows out, green, with a violet heart
local SHELL, SHELL2 = C(0x3E2452), C(0x2A1838)
local function mutated(turn: number, shells: number, growth)
	return function()
		local stone, glow = body(M.Slate), body(M.Neon, { glow = true })
		for i = 0, shells - 1 do
			local a = turn + i / shells * TAU
			lump(stone, round(a, 1.98, 1.2), V(2.9, 4, 2.7), if i % 2 == 0 then SHELL else SHELL2, a, SHELL2)
			claw(stone, round(a, 1.98, 1.6), a, 0.5, -0.32, 4.6 + i % 2 * 1.3, 2.3, if i % 2 == 0 then SHELL2 else SHELL, 3)
		end
		for i, one in growth do
			local a = turn + one[1]
			local foot, dir = round(a, one[5] or 0.7, 0.5), lean(a, one[2])
			crystal(glow, foot, dir, one[3], one[4] * 0.8, if i % 3 == 0 then C(0x6414B0) else C(0x2C7404), if i % 3 == 0 then C(0x7E24CC) else C(0x3E8C06), i, 0.5)
			for k = 0, 2 do -- dark splinters cling to it, so that its edges stay seen in its light
				local side = a + k * TAU / 3
				blade(stone, foot + round(side, one[4] * 0.42, 0), dir + round(side, 0.02, 0), one[3] * (0.82 - k * 0.1), one[4] * 0.62, one[4] * 0.4, if i % 3 == 0 then C(0x2E0E50) else C(0x17320A), PI / 2 - side, 0.35)
			end
		end
		return { stone, glow }
	end
end
S.mutated_energy_stone = {
	mutated(0.2, 5, { { 0, 0.08, 9.4, 2.1, 0.2 }, { 1.2, 0.32, 7.2, 1.6 }, { 2.9, 0.42, 6.2, 1.5 }, { 4.4, 0.38, 6.8, 1.5 } }),
	mutated(1.3, 4, { { 0.4, 0.2, 9, 2 }, { 2.4, 0.3, 7.6, 1.8 }, { 4, 0.5, 5.8, 1.4 }, { 5.4, 0.36, 6.4, 1.4 } }),
}

-- Toxic, outland: pods of amber that open like a jaw, the spore in them alight; one large, two small
local function amberSpore(turn: number, pods)
	return function()
		local husk, spore = body(M.Glass, { refl = 0.1 }), body(M.Neon, { glow = true })
		for k, one in pods do
			local at, r = round(turn + one[1], one[2], one[4]), one[3]
			ball(spore, at + UP * r * 0.75, r * 1.15, C(0xC05402))
			blade(spore, at + UP * r, UP + round(turn + one[1], 0.2, 0), r * 1.3, r * 0.4, r * 0.4, C(0xD07006), k, 0.3)
			for i = 0, if k == 1 then 4 else 3 do
				local a = turn + k + i / (if k == 1 then 5 else 4) * TAU
				claw(husk, at + round(a, r * 0.25, 0), a, 1.35, -0.55, r * 2.6, r * 0.95, if i % 2 == 0 then C(0x643406) else C(0x3E1E05), 3, C(0xB8780E))
			end
			blade(husk, V(at.X, -0.8, at.Z), UP, at.Y + 1.4, r * 0.7, r * 0.7, C(0x5A3210), k)
		end
		return { husk, spore }
	end
end
S.amber_spore = {
	amberSpore(0, { { 0, 0.3, 2.2, 1.6 }, { 2.4, 1.85, 1.15, 0.6 }, { 4, 2.1, 0.95, 0.3 } }),
	amberSpore(1.5, { { 0, 0.5, 2.05, 1.9 }, { 2.7, 1.6, 1.4, 0.7 }, { 4.6, 2.3, 0.85, 0.2 } }),
}

-- Celestial: moon rock with veins and horns of raw silver
local MOON, SHADE, SILVER = C(0x7C8294), C(0x5A6074), C(0xD4DCEA)
S.moon_silver = {
	function()
		local b = body(M.Metal, { refl = 0.06 })
		lump(b, V(-0.2, 0.7, 0), V(3.6, 2.8, 3.2), SHADE, 0.8, MOON)
		claw(b, V(0.5, 0.6, 0.2), 0.3, 0.9, -0.9, 3, 1.15, SILVER, 4)
		blade(b, V(-0.8, 0.8, 0.6), V(-0.7, 0.8, 0.6), 1.7, 1, 0.8, SILVER, 0.3, 0.3)
		blade(b, V(-0.5, 0.8, -0.8), V(-0.4, 0.7, -0.9), 1.5, 0.9, 0.7, SILVER, 0.7, 0.3)
		return { b }
	end,
	function()
		local b = body(M.Metal, { refl = 0.06 })
		lump(b, V(0.5, 0.6, 0), V(3, 2.6, 2.9), MOON, 2, SHADE)
		lump(b, V(-1.25, 0.3, 0.47), V(1.9, 1.7, 1.9), SHADE, 0.5, SILVER)
		for i, one in { { 0.2, 0.7, 1.8 }, { 1.4, 0.9, 1.5 }, { 3, 0.4, 2.1 }, { 4.7, 0.9, 1.5 } } do
			blade(b, V(0.4, 0.9, 0) + round(one[1], 0.5, 0), lean(one[1], one[2]), one[3], 0.9, 0.75, SILVER, i, 0.35)
		end
		return { b }
	end,
	function()
		local b = body(M.Metal, { refl = 0.06 })
		lump(b, V(0, 0.4, 0), V(3.9, 2.1, 2.9), SHADE, 1.4, MOON)
		claw(b, V(-1, 0.4, 0), PI, 0.5, -1.2, 3.1, 1.1, SILVER, 4)
		claw(b, V(1, 0.4, 0.3), 0.2, 0.6, -1, 2.4, 0.95, SILVER, 4)
		return { b }
	end,
}

-- Celestial: a star of blue glass that fell and stuck; its points stand out of the ground
local MIDNIGHT, AZURE, LIGHT = C(0x1C2A86), C(0x3450D8), C(0x92AEFF)
local function starGlass(turn: number, tilt: number, points: number)
	return function()
		local b = body(M.Glass, { refl = 0.15 })
		local star = CF(0, 1.9, 0) * A(0, turn, 0) * A(tilt, 0, 0)
		for i = 0, points - 1 do -- the star
			local a = i / points * TAU + PI / 2
			local dir = star:VectorToWorldSpace(V(math.cos(a), math.sin(a), 0))
			local h = (if i == 0 then 4.7 elseif i % 2 == 0 then 3.5 else 2.9) * (1 - 0.24 * V(dir.X, 0, dir.Z).Magnitude) -- those that lie are shorter
			blade(b, star.Position - dir * 0.4, dir, h, 1.7, 1.5, if i % 2 == 0 then AZURE else MIDNIGHT, 0.2, 0.22)
			blade(b, star.Position + dir * h * 0.4, dir, h * 0.61, 0.26, 1.2, LIGHT, 0.2, 0.3)
		end
		for i, one in { { 0.6, 0.72, 2.9 }, { 3.5, 0.8, 2.5 } } do -- and two splinters of it
			blade(b, round(turn + one[1], 1.15, -0.4), lean(turn + one[1], one[2]), one[3], 1, 0.7, if i == 1 then AZURE else MIDNIGHT, i, 0.3)
		end
		return { b }
	end
end
S.star_glass = { starGlass(0, -0.35, 5), starGlass(1.1, 0.5, 6), starGlass(2.4, -0.2, 7) }

-- Celestial, special: a piece of a meteor as it struck: nose in the ground, burnt spines behind, fire in the cracks
local function meteor(turn: number, slant: number)
	return function()
		local rock, fire = body(M.Slate), body(M.Neon, { glow = true })
		local back = V(math.cos(turn) * slant, 1, math.sin(turn) * slant).Unit
		local mid = V(0, 2.9, 0)
		ball(fire, mid, 5.3, C(0xDE7408))
		for row, one in { { 5, -0.45, 2.7 }, { 5, 0.2, 2.9 }, { 4, 0.9, 2.7 } } do
			for i = 0, one[1] - 1 do
				local a = turn + row * 0.63 + i / one[1] * TAU
				local out = V(math.cos(a) * math.cos(one[2]), math.sin(one[2]), math.sin(a) * math.cos(one[2]))
				lump(rock, mid + out * 2.2, V(one[3], one[3], one[3]) * 0.98, if (i + row) % 2 == 0 then C(0x2C2636) else C(0x443A52), a + row)
			end
		end
		for i = 0, 5 do -- the spines all point back to where it came from
			local a = turn + i / 6 * TAU
			local foot = mid + round(a, 1.9, 0.9)
			blade(rock, foot, back + round(a, 0.2, 0), if i % 2 == 0 then 6.6 else 4.8, 1.6, 1.1, if i % 2 == 0 then C(0x2C2636) else C(0x1C1824), a, 0.25)
			blade(fire, mid + round(a + 0.5, 1.3, 1.2), back + round(a + 0.5, 0.2, 0), if i % 2 == 0 then 4.6 else 5.8, 0.9, 0.7, if i % 2 == 0 then C(0xE84C08) else C(0xF0A010), a, 0.3)
		end
		return { rock, fire }
	end
end
S.meteor_fragment = { meteor(0.4, 0.34), meteor(2.2, 0.48) }

-- Celestial, outland: a head of ice with its tail blown to one side
local function cometDust(turn: number, streaks)
	return function()
		local ice, tail = body(M.Glass, { refl = 0.12 }), body(M.Neon, { glow = true })
		local away = V(math.cos(turn), 0.62, math.sin(turn)).Unit
		local side = V(-math.sin(turn), 0, math.cos(turn))
		local head = V(0, 1.7, 0) - V(away.X, 0, away.Z) * 1.3
		lump(ice, head, V(3.6, 3.6, 3.6), C(0xBCD4F4), turn, C(0x7FA8E0))
		for i, one in streaks do
			local dir = away + side * one[1] + UP * one[2]
			blade(ice, head - dir.Unit * 0.6 + side * one[1] * 2 + UP * one[2], dir, one[3], one[4], one[4] * 0.6, if i % 2 == 0 then C(0x86B0EC) else C(0xDCEAFC), i * 0.4, 0.25)
			blade(tail, head + side * one[1] * 2.6 + UP * (one[2] + 0.3), dir + UP * 0.08, one[3] * 0.9, one[4] * 0.42, one[4] * 0.42, C(0x1C6CE4), i, 0.35)
		end
		blade(ice, V(head.X, -0.6, head.Z) + side, V(0.2, 1, 0.1) + side * 0.6, 2.4, 1.1, 0.8, C(0x7FA8E0), 0)
		blade(ice, V(head.X, -0.6, head.Z) - side, V(-0.1, 1, 0.2) - side * 0.7, 2.2, 1, 0.8, C(0xDCEAFC), 0)
		return { ice, tail }
	end
end
S.comet_dust = {
	cometDust(0.3, { { 0, 0.15, 6.4, 1.8 }, { 0.32, 0, 5, 1.4 }, { -0.34, 0.05, 4.8, 1.3 }, { 0.1, 0.55, 5.2, 1.2 } }),
	cometDust(2, { { 0.1, 0.3, 6.2, 1.8 }, { -0.25, 0.1, 5.6, 1.5 }, { 0.42, -0.05, 4.4, 1.2 } }),
}

MineralShapes.minerals = S

---------------------------------------------------------------- on a node
local BIG = 0.12 -- how much larger or smaller a node's shape may be than drawn above

-- Which variety a node wears and how large; `turn` is the node's own, from 0 to a full circle, so nothing is drawn by lot.
function MineralShapes.pick(mineralId: string, turn: number): (number, number)
	local n = math.floor(turn / TAU * 9973)
	return n % #S[mineralId] + 1, 1 - BIG + (n // 7 % 11) / 10 * 2 * BIG
end

-- Draws a mineral at `ground` (its up is up) under `node`, which shows itself until then, and for good if the engine makes
-- no such part.
function MineralShapes.dress(node: BasePart, mineralId: string, ground: CFrame, variety: number, scale: number, shadow: boolean)
	ShapeKit.dress(node, `{mineralId} {variety}`, S[mineralId][variety], ground, scale, { shadow = shadow })
end

return MineralShapes

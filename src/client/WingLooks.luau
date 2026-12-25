-- How each kind of wing looks: its style, material and colours, and what a mutation makes of them.
-- The wings (WingVisuals), the guns they turn into (GunVisuals) and the shots (GunFx) take their colours
-- from here. Also the helpers that all of them build their parts with.
local WingLooks = {}

---------------------------------------------------------------- looks (one table, all wings)
-- c1 body, c2 secondary (arm / struts), edge neon colour.
-- style: "blade" (wedge feathers), "plate" (metal plates with pointed tips), "crystal" (glass shards),
--        "flame" (neon wedges), "void" (dark blades with neon edge),
--        "star" (rays of a compass star, one half c1 and one half c2).
-- span: overrides the span of the wing's rarity.
-- feathers: count per wing. extra: effect names handled in applyExtras.
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local LOOKS = {
	starter = { style = "blade", mat = Enum.Material.SmoothPlastic, c1 = rgb(78, 84, 96), c2 = rgb(46, 50, 60), edge = rgb(130, 150, 180), feathers = 5 },

	mechanical = { style = "plate", mat = Enum.Material.Metal, c1 = rgb(80, 88, 102), c2 = rgb(50, 55, 68), edge = rgb(255, 170, 50), feathers = 6 },
	advanced_mechanical = { style = "plate", mat = Enum.Material.Metal, c1 = rgb(90, 100, 122), c2 = rgb(45, 50, 66), edge = rgb(60, 170, 255), feathers = 7, extra = { "blueTrail" } },

	fire = { style = "flame", mat = Enum.Material.SmoothPlastic, c1 = rgb(235, 90, 25), c2 = rgb(150, 40, 20), edge = rgb(255, 220, 90), feathers = 7 },
	solar = { style = "flame", mat = Enum.Material.SmoothPlastic, c1 = rgb(240, 170, 40), c2 = rgb(200, 80, 20), edge = rgb(255, 200, 90), feathers = 8, extra = { "fireTrail" } },

	shard = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(150, 215, 255), c2 = rgb(90, 140, 200), edge = rgb(190, 240, 255), feathers = 5 },
	crystal_wings = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(120, 190, 255), c2 = rgb(70, 110, 210), edge = rgb(170, 230, 255), feathers = 7 },
	prismatic = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(190, 215, 255), c2 = rgb(150, 110, 230), edge = rgb(190, 150, 255), feathers = 8, extra = { "rainbow" } },
	geode = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(170, 110, 240), c2 = rgb(80, 50, 150), edge = rgb(230, 190, 255), feathers = 8 },
	diamond = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(205, 232, 250), c2 = rgb(130, 175, 230), edge = rgb(120, 200, 255), feathers = 9 },
	ancient_shard = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(110, 225, 205), c2 = rgb(50, 120, 130), edge = rgb(255, 230, 150), feathers = 8 },

	ember = { style = "blade", mat = Enum.Material.Slate, c1 = rgb(105, 58, 44), c2 = rgb(55, 34, 30), edge = rgb(255, 110, 30), feathers = 5 },
	inferno = { style = "blade", mat = Enum.Material.Slate, c1 = rgb(115, 46, 34), c2 = rgb(58, 28, 26), edge = rgb(255, 80, 20), feathers = 7 },
	hellfire = { style = "blade", mat = Enum.Material.Slate, c1 = rgb(130, 38, 28), c2 = rgb(58, 24, 22), edge = rgb(255, 130, 30), feathers = 8, extra = { "fireTrail", "embers" } },
	magma = { style = "blade", mat = Enum.Material.Basalt, c1 = rgb(88, 52, 42), c2 = rgb(48, 32, 30), edge = rgb(255, 120, 20), feathers = 8 },
	phoenix = { style = "flame", mat = Enum.Material.SmoothPlastic, c1 = rgb(235, 100, 30), c2 = rgb(200, 40, 25), edge = rgb(255, 205, 95), feathers = 10, extra = { "embers" } },
	ancient_magma = { style = "blade", mat = Enum.Material.Basalt, c1 = rgb(105, 62, 46), c2 = rgb(45, 30, 28), edge = rgb(255, 170, 40), feathers = 9 },

	frost = { style = "blade", mat = Enum.Material.Ice, c1 = rgb(222, 240, 250), c2 = rgb(84, 132, 184), edge = rgb(120, 220, 255), feathers = 5 },
	frozen = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(184, 222, 246), c2 = rgb(42, 62, 124), edge = rgb(90, 200, 255), feathers = 7 },
	absolute_zero = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(226, 242, 255), c2 = rgb(52, 100, 204), edge = rgb(80, 150, 255), feathers = 9, extra = { "blueTrail" } },
	glacier = { style = "plate", mat = Enum.Material.Ice, c1 = rgb(204, 232, 250), c2 = rgb(30, 66, 124), edge = rgb(74, 196, 204), feathers = 8 },
	aurora = { style = "void", mat = Enum.Material.SmoothPlastic, c1 = rgb(164, 255, 222), c2 = rgb(66, 74, 138), edge = rgb(70, 204, 142), feathers = 10, extra = { "auroraTrail" } },
	ancient_frost = { style = "plate", mat = Enum.Material.CorrodedMetal, c1 = rgb(196, 222, 238), c2 = rgb(78, 88, 108), edge = rgb(204, 148, 64), feathers = 8 },

	spore = { style = "plate", mat = Enum.Material.Fabric, c1 = rgb(200, 170, 70), c2 = rgb(74, 44, 84), edge = rgb(170, 204, 74), feathers = 5 },
	venom = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(14, 42, 66), c2 = rgb(150, 44, 180), edge = rgb(112, 204, 34), feathers = 7 },
	pandemic = { style = "crystal", mat = Enum.Material.Glass, c1 = rgb(78, 34, 110), c2 = rgb(34, 20, 44), edge = rgb(176, 204, 30), feathers = 9, extra = { "acidTrail" } },
	blight = { style = "blade", mat = Enum.Material.SmoothPlastic, c1 = rgb(86, 78, 70), c2 = rgb(104, 104, 46), edge = rgb(204, 190, 60), feathers = 8 },
	hydra = { style = "void", mat = Enum.Material.SmoothPlastic, c1 = rgb(132, 158, 62), c2 = rgb(56, 30, 80), edge = rgb(204, 178, 36), feathers = 10, extra = { "acidTrail" } },
	ancient_toxic = { style = "plate", mat = Enum.Material.CorrodedMetal, c1 = rgb(176, 128, 56), c2 = rgb(50, 50, 44), edge = rgb(88, 204, 52), feathers = 8 },

	comet = { style = "flame", mat = Enum.Material.Slate, c1 = rgb(64, 86, 110), c2 = rgb(228, 194, 134), edge = rgb(96, 172, 204), feathers = 5 },
	starlight = { style = "star", mat = Enum.Material.SmoothPlastic, c1 = rgb(209, 218, 232), c2 = rgb(62, 68, 124), edge = rgb(166, 176, 204), feathers = 7 },
	supernova = { style = "star", mat = Enum.Material.SmoothPlastic, c1 = rgb(222, 229, 240), c2 = rgb(178, 44, 122), edge = rgb(204, 160, 108), feathers = 9, extra = { "cometTrail" } },
	eclipse = { style = "void", mat = Enum.Material.SmoothPlastic, c1 = rgb(26, 23, 33), c2 = rgb(80, 80, 82), edge = rgb(204, 122, 44), feathers = 9 },
	seraph = { style = "blade", mat = Enum.Material.SmoothPlastic, c1 = rgb(250, 243, 228), c2 = rgb(216, 156, 58), edge = rgb(204, 52, 38), feathers = 12, extra = { "cometTrail" } },
	ancient_star = { style = "plate", mat = Enum.Material.Metal, c1 = rgb(198, 144, 70), c2 = rgb(36, 50, 118), edge = rgb(134, 184, 204), feathers = 8 },

	void = { style = "void", mat = Enum.Material.SmoothPlastic, c1 = rgb(14, 8, 28), c2 = rgb(8, 5, 18), edge = rgb(150, 70, 255), feathers = 8 },
	galaxy = { style = "void", mat = Enum.Material.SmoothPlastic, c1 = rgb(20, 12, 52), c2 = rgb(10, 6, 30), edge = rgb(120, 140, 255), feathers = 9, extra = { "stars" } },

	pathfinder = { style = "star", span = 13, mat = Enum.Material.SmoothPlastic, c1 = rgb(244, 244, 250), c2 = rgb(214, 148, 38), edge = rgb(255, 190, 80), feathers = 9, extra = { "starlight" } },

	nebula = { style = "blade", mat = Enum.Material.SmoothPlastic, c1 = rgb(50, 190, 225), c2 = rgb(255, 90, 200), edge = rgb(255, 120, 225), feathers = 8, extra = { "sparkles" } },

	fortune = { style = "star", span = 14, mat = Enum.Material.Metal, c1 = rgb(250, 190, 62), c2 = rgb(128, 14, 28), edge = rgb(255, 226, 138), feathers = 11, extra = { "sparkles" } },
}

local FALLBACK = LOOKS.starter

---------------------------------------------------------------- colours
-- Turns the hues of these colours by `amount`, and makes them stronger and brighter. Orange and gold stop at gold, for past it they turn a
-- sour yellow-green; they stop together, as soon as the first is there, so they stay as far apart.
local GOLD, WARM = 0.125, 0.2
local function shiftHues(colors: { Color3 }, amount: number): { Color3 }
	local warm, brightest = amount, 0.01
	for _, c in colors do
		local h, _, v = c:ToHSV()
		brightest = math.max(brightest, v)
		if h < WARM then
			warm = math.clamp(GOLD - h, 0, warm)
		end
	end
	-- one factor for all: each to its own limit would make them equally bright
	local gain = math.min(brightest * 1.1 + 0.1, 1) / brightest
	local out = {}
	for i, c in colors do
		local h, s, v = c:ToHSV()
		h = (h + (if h < WARM then warm else amount)) % 1
		out[i] = Color3.fromHSV(h, math.min(1, s * 1.1 + 0.1), math.min(1, v * gain))
	end
	return out
end

-- Neon in a light or pale colour shows as a white line, whatever the colour.
local function glowColor(c: Color3): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.max(s, 0.6), math.min(v, 0.8))
end

-- Body and arm beside the light of their own mutation: the brighter one no brighter than it can be
-- without burning out, the other darker by as much.
local LIT = 0.7
local function litColors(c1: Color3, c2: Color3): (Color3, Color3)
	local h1, s1, v1 = c1:ToHSV()
	local h2, s2, v2 = c2:ToHSV()
	local share = math.min(1, LIT / math.max(v1, v2))
	return Color3.fromHSV(h1, s1, v1 * share), Color3.fromHSV(h2, s2, v2 * share)
end

-- The look of a wing; one this version does not know looks like the first wing.
function WingLooks.of(wingType: string): any
	return LOOKS[wingType] or FALLBACK
end

-- Body, second and edge (neon) colour of a wing after its mutation.
function WingLooks.colors(wingType: string, mut: string?): (Color3, Color3, Color3)
	local look = WingLooks.of(wingType)
	local c1, c2, edge = look.c1, look.c2, look.edge
	if mut == "shiny" then
		-- the lines stop on their own: they are often gold already and would hold the feathers back
		c1, c2 = table.unpack(shiftHues({ c1, c2 }, 0.08))
		edge = shiftHues({ edge }, 0.08)[1]
	elseif mut == "corrupted" then
		c1 = c1:Lerp(Color3.fromRGB(20, 8, 30), 0.65)
		c2 = c2:Lerp(Color3.fromRGB(12, 4, 20), 0.65)
		edge = Color3.fromRGB(170, 60, 255)
	end
	edge = glowColor(edge)
	if mut == "shiny" or mut == "charged" then
		c1, c2 = litColors(c1, c2)
	end
	return c1, c2, edge
end

---------------------------------------------------------------- parts
-- Makes a part something that is only worn: no weight, no collisions, no queries.
function WingLooks.dress(p: BasePart, parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function WingLooks.part(parent: Instance, className: string, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
	return WingLooks.dress(Instance.new(className) :: BasePart, parent, name, size, cf, color, mat)
end

-- Weld part1 to part0 keeping the current relative position.
function WingLooks.weld(part0: BasePart, part1: BasePart): Weld
	local w = Instance.new("Weld")
	w.Name = "Weld"
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = part0.CFrame:Inverse() * part1.CFrame
	w.Parent = part1
	return w
end

return WingLooks

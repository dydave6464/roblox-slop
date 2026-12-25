-- How the planets and their minerals look, as data: PlanetBuilder and NodeBuilder build from it, SkyView
-- draws the far stand-ins from it and EventBuilder the meteors. Plain numbers: colours are { r, g, b },
-- materials and shapes are Enum names. A new planet needs an entry here, its place in Layout and its
-- numbers in Catalog; what only it has is built by the server module named in `decor`.
local PlanetLooks = {}

local CYAN, MAGENTA, VIOLET = { 70, 225, 255 }, { 255, 90, 225 }, { 140, 100, 255 }
local LAVA = { 255, 110, 25 }
local GLACIER, AURORA = { 30, 170, 255 }, { 40, 255, 160 }
local SUNGOLD, STARLIGHT = { 240, 160, 30 }, { 90, 175, 255 }
local ACID, MIASMA = { 90, 210, 10 }, { 150, 50, 230 }

-- One piece of a planet's stand-in: offset (x, height of its middle, z) and size in radii of the planet.
-- Without an offset it stands at the landmark, its middle `lift` above the ground. No color: the rock's own.
local function spire(x, z, height, width, color)
	return { offset = { x, height / 2, z }, size = { width, height, width }, color = color, kind = "cylinder" }
end

--[[ top, patch: the ground and the flat patches on it. rock: rim, caves and floating rocks; under: the
hanging underside. accent, accent2: what glows. arena: its floor, else a darker top; dark enough for the red
of the attacks. depositFloor: the floor of the third hidden spot, else a dark accent2. deposit: the third hidden spot, "glass" spires, dark
"rock" ones with a glowing vein, the "ribs" of a machine, or "pods" on stalks. decor: the server module
with what only this planet has. far: what shows on top of it from afar. ]]
PlanetLooks.planets = {
	crystal = {
		top = { 92, 86, 118 },
		topMat = "Slate",
		patch = { { 78, 72, 104 }, { 104, 98, 132 }, { 70, 84, 110 } },
		rock = { 76, 70, 98 },
		rockMat = "Slate",
		under = { 60, 56, 82 },
		accent = VIOLET,
		accent2 = CYAN,
		signCol = { 180, 150, 255 },
		labConcrete = { 104, 106, 118 },
		deposit = "glass",
		decor = "DecorCrystal",
		far = {
			{ lift = 0.2, size = { 0.05, 0.4, 0.05 }, color = CYAN, kind = "cylinder" },
			spire(-0.35, -0.5, 0.2, 0.05, VIOLET),
			spire(0.1, -0.7, 0.17, 0.07, MAGENTA),
			spire(0.45, 0.1, 0.22, 0.05, MAGENTA),
			spire(-0.1, 0.45, 0.2, 0.08, CYAN),
			spire(0.25, 0.65, 0.18, 0.06, VIOLET),
		},
	},
	volcanic = {
		top = { 64, 58, 64 },
		topMat = "Basalt",
		patch = { { 52, 47, 53 }, { 78, 72, 76 }, { 88, 56, 46 } },
		rock = { 74, 67, 74 },
		rockMat = "Basalt",
		under = { 52, 46, 52 },
		accent = LAVA,
		accent2 = { 255, 190, 60 },
		signCol = { 255, 150, 70 },
		labConcrete = { 70, 62, 62 },
		deposit = "rock",
		decor = "DecorVolcanic",
		far = {
			-- the volcano: its foot, its peak and the glow of the crater
			{ lift = 0.06, size = { 0.3, 0.38, 0.3 } },
			{ lift = 0.2, size = { 0.16, 0.42, 0.16 } },
			{ lift = 0.395, size = { 0.09, 0.05, 0.09 }, color = LAVA },
			{ offset = { -0.2, 0.01, -0.15 }, size = { 0.9, 0.03, 0.6 }, color = LAVA },
			spire(-0.45, 0.4, 0.2, 0.06),
			spire(0.3, -0.6, 0.18, 0.08),
		},
	},
	frozen = {
		top = { 158, 178, 202 },
		topMat = "Snow",
		patch = { { 142, 164, 192 }, { 174, 192, 212 }, { 122, 150, 184 } },
		rock = { 104, 136, 172 },
		rockMat = "Glacier",
		under = { 66, 92, 126 },
		accent = GLACIER,
		accent2 = AURORA,
		signCol = { 175, 228, 255 },
		labConcrete = { 108, 120, 136 },
		deposit = "ribs",
		depositFloor = { 14, 44, 74 }, -- a floor of dark green would be the only green thing on the snow
		decor = "DecorFrozen",
		far = {
			-- the robot's head and its raised arm, the lake, glaciers with light inside
			{ lift = 0.08, size = { 0.13, 0.17, 0.12 } },
			{ offset = { 0.4, 0.12, 0.58 }, size = { 0.05, 0.26, 0.05 } },
			{ offset = { -0.22, 0.01, 0.04 }, size = { 0.8, 0.03, 0.74 }, color = { 24, 84, 150 } },
			spire(-0.62, -0.42, 0.2, 0.09, GLACIER),
			spire(-0.15, 0.7, 0.18, 0.08, GLACIER),
			spire(0.78, 0.12, 0.2, 0.1),
		},
	},
	toxic = {
		top = { 120, 129, 87 },
		topMat = "Mud",
		patch = { { 98, 114, 72 }, { 142, 142, 93 }, { 118, 94, 127 } },
		rock = { 108, 92, 130 },
		rockMat = "Slate",
		under = { 70, 60, 88 },
		accent = ACID,
		accent2 = MIASMA,
		arena = { 45, 49, 41 }, -- on a brighter green, eyes blind to red lose the red marks
		signCol = { 170, 255, 120 },
		labConcrete = { 142, 148, 124 },
		deposit = "pods",
		decor = "DecorToxic",
		far = {
			-- the great mushroom, the swamp, smaller mushrooms and a pool
			{ lift = 0.14, size = { 0.06, 0.28, 0.06 }, color = { 150, 146, 116 }, kind = "cylinder" },
			{ lift = 0.29, size = { 0.36, 0.13, 0.36 }, color = { 104, 46, 128 } },
			{ offset = { 0.02, 0.01, 0.25 }, size = { 0.94, 0.03, 0.7 }, color = { 58, 104, 30 } },
			{ offset = { -0.5, 0.13, 0.2 }, size = { 0.14, 0.08, 0.14 }, color = MIASMA },
			{ offset = { 0.42, 0.14, 0.82 }, size = { 0.13, 0.08, 0.13 }, color = MIASMA },
			{ offset = { -0.32, 0.01, -0.72 }, size = { 0.16, 0.03, 0.16 }, color = ACID },
		},
	},
	celestial = {
		-- marble by night, with discs of night blue let into it: warmer, it looks like sand
		top = { 150, 151, 174 },
		topMat = "Marble",
		patch = { { 134, 136, 164 }, { 167, 166, 186 }, { 52, 60, 112 } },
		rock = { 62, 68, 112 },
		rockMat = "Slate",
		under = { 42, 46, 84 },
		accent = SUNGOLD,
		accent2 = STARLIGHT,
		signCol = { 255, 228, 160 },
		labConcrete = { 122, 118, 112 },
		deposit = "rock",
		decor = "DecorCelestial",
		far = {
			-- the orrery's sun and its largest ring, the star mirror, columns with their lamps
			{ lift = 0.19, size = { 0.06, 0.06, 0.06 }, color = SUNGOLD },
			{ lift = 0.19, size = { 0.3, 0.02, 0.3 }, color = { 176, 128, 62 } },
			{ offset = { -0.24, 0.01, 0 }, size = { 0.75, 0.03, 0.75 }, color = { 30, 38, 92 } },
			spire(-0.62, 0.42, 0.18, 0.04, { 214, 206, 190 }),
			spire(-0.15, -0.7, 0.16, 0.04, { 214, 206, 190 }),
			spire(0.78, -0.12, 0.18, 0.05, SUNGOLD),
		},
	},
}

-- A planet without an entry above still builds, with this neutral look.
local NEUTRAL = {
	top = { 96, 96, 100 },
	topMat = "Slate",
	patch = { { 84, 84, 88 }, { 108, 108, 112 } },
	rock = { 88, 88, 94 },
	rockMat = "Slate",
	under = { 70, 70, 76 },
	accent = { 120, 200, 255 },
	accent2 = { 255, 255, 255 },
	signCol = { 220, 230, 255 },
	labConcrete = { 100, 100, 106 },
	deposit = "rock",
}

function PlanetLooks.of(planetId: string)
	return PlanetLooks.planets[planetId] or NEUTRAL
end

-- The ore nodes: the part one clicks and mines by, which is not seen itself (what is seen: MineralShapes). size: a
-- cylinder's length comes first. mat and color: of the chips that fly off it. light: { colour, brightness, range }.
-- meteor: the colour of the rock round this mineral after a Meteor Shower (special minerals only).
-- word: its colour for the player, in the shape that is seen; none where the name says it, or two of a planet share it.
-- Neon shows far paler than its colour here: light tones burn out to white, so these are deep ones.
PlanetLooks.minerals = {
	quartz = { word = "white", class = "Part", shape = "Cylinder", size = { 5, 2.6, 2.6 }, tilt = 0.35, mat = "Glass", color = { 228, 240, 250 }, refl = 0.15 },
	amethyst = { word = "purple", class = "Part", shape = "Cylinder", size = { 7.5, 3.6, 3.6 }, tilt = 0.3, mat = "Glass", color = { 150, 70, 225 }, refl = 0.1, light = { { 170, 90, 255 }, 0.8, 10 } },
	glowing_crystal = {
		class = "Part",
		shape = "Cylinder",
		size = { 11, 5.5, 5.5 },
		tilt = 0.15,
		mat = "Neon",
		color = { 225, 40, 165 },
		light = { { 255, 110, 235 }, 3, 26 },
		sparkle = { 255, 170, 245 },
		meteor = { 58, 50, 78 },
	},
	star_opal = {
		word = "milky",
		class = "Part",
		shape = "Cylinder",
		size = { 8, 4.2, 4.2 },
		tilt = 0.25,
		mat = "Glass",
		color = { 214, 198, 240 },
		refl = 0.25,
		light = { { 200, 180, 255 }, 1, 12 },
	},
	basalt = { word = "grey", class = "Part", shape = "Ball", size = { 5.5, 5.5, 5.5 }, tilt = 0.3, mat = "Slate", color = { 122, 102, 98 } },
	obsidian = { word = "black", class = "WedgePart", size = { 5, 8.5, 5 }, tilt = 0.2, mat = "Glass", color = { 26, 16, 44 }, refl = 0.35, light = { { 255, 120, 40 }, 0.7, 10 } },
	lava_mineral = {
		class = "Part",
		shape = "Ball",
		size = { 9, 9, 9 },
		tilt = 0.1,
		mat = "Neon",
		color = { 220, 74, 10 },
		light = { { 255, 120, 40 }, 4, 30 },
		sparkle = { 255, 180, 70 },
		meteor = { 48, 40, 44 },
	},
	fire_glass = {
		word = "red",
		class = "WedgePart",
		size = { 4.4, 8.6, 4.4 },
		tilt = 0.25,
		mat = "Glass",
		color = { 214, 62, 12 },
		refl = 0.2,
		light = { { 255, 130, 40 }, 1, 12 },
	},
	frost_ore = { word = "blue", class = "Part", size = { 3.7, 4.6, 3.7 }, tilt = 0.3, mat = "Glacier", color = { 84, 116, 158 } },
	blue_ice = { class = "WedgePart", size = { 4.4, 8.5, 4.4 }, tilt = 0.2, mat = "Ice", color = { 70, 190, 235 }, refl = 0.15, light = { { 80, 200, 255 }, 0.8, 10 } },
	-- the only warm light on the planet
	ancient_robot_part = {
		class = "Part",
		shape = "Cylinder",
		size = { 7.5, 7, 7 },
		tilt = 0.25,
		mat = "CorrodedMetal",
		color = { 122, 88, 56 },
		light = { { 255, 165, 60 }, 3, 28 },
		sparkle = { 255, 195, 110 },
		meteor = { 70, 84, 106 },
	},
	aurora_ice = {
		word = "green",
		class = "WedgePart",
		size = { 4.4, 8.8, 4.4 },
		tilt = 0.2,
		mat = "Glass",
		color = { 70, 226, 176 },
		refl = 0.2,
		light = { { 110, 255, 190 }, 1, 12 },
	},
	slime_rock = {
		word = "green",
		class = "Part",
		shape = "Ball",
		size = { 5.4, 5.4, 5.4 },
		tilt = 0.3,
		mat = "Slate",
		color = { 74, 82, 58 },
	},
	acid_glass = { class = "WedgePart", size = { 4.4, 8.6, 4.4 }, tilt = 0.25, mat = "Glass", color = { 150, 196, 20 }, refl = 0.15, light = { { 170, 255, 40 }, 0.8, 10 } },
	mutated_energy_stone = {
		class = "Part",
		size = { 6, 7.5, 6 },
		tilt = 0.3,
		mat = "Slate",
		color = { 66, 38, 88 },
		light = { { 150, 255, 60 }, 3, 28 },
		sparkle = { 190, 255, 110 },
		meteor = { 58, 48, 66 },
	},
	amber_spore = {
		word = "orange",
		class = "Part",
		shape = "Ball",
		size = { 5.8, 5.8, 5.8 },
		tilt = 0.3,
		mat = "Glass",
		color = { 236, 150, 26 },
		refl = 0.1,
		light = { { 255, 180, 60 }, 1, 12 },
	},
	moon_silver = { class = "Part", shape = "Ball", size = { 5.4, 5.4, 5.4 }, tilt = 0.3, mat = "Metal", color = { 196, 204, 220 }, refl = 0.12 },
	star_glass = { word = "blue", class = "WedgePart", size = { 4.4, 8.5, 4.4 }, tilt = 0.2, mat = "Glass", color = { 64, 84, 200 }, refl = 0.2, light = { { 110, 150, 255 }, 0.8, 10 } },
	meteor_fragment = {
		class = "Part",
		shape = "Ball",
		size = { 8.4, 8.4, 8.4 },
		tilt = 0.2,
		mat = "Slate",
		color = { 58, 48, 66 },
		light = { { 255, 190, 80 }, 3.5, 30 },
		sparkle = { 255, 215, 130 },
		meteor = { 52, 58, 98 },
	},
	comet_dust = {
		word = "light blue",
		class = "Part",
		shape = "Ball",
		size = { 5.6, 5.6, 5.6 },
		tilt = 0.3,
		mat = "Glacier",
		color = { 196, 214, 240 },
		light = { { 170, 215, 255 }, 1, 12 },
		sparkle = { 220, 240, 255 },
	},
}

return PlanetLooks

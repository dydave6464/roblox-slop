-- The wing families: the set bonus of a plot, the space weather and the collection book go by them.
-- `planet`: a family's weather comes only once that planet is built. `weather` is its name in the sky.
-- `wings` may name wings that are not in the Catalog yet; a new wing must be put in a family here.
local Catalog = require("./Catalog")
local Layout = require("./Layout")

local Families = {}

Families.order = { "sky", "crystal", "fire", "void", "frost", "toxic", "star" }

Families.list = {
	sky = {
		name = "Sky",
		weather = "Clear Skies",
		color = { 150, 215, 255 },
		wings = { "starter", "mechanical", "advanced_mechanical", "pathfinder" },
	},
	crystal = {
		name = "Crystal",
		weather = "Crystal Rain",
		color = { 190, 140, 255 },
		planet = "crystal",
		wings = { "shard", "crystal_wings", "prismatic", "geode", "diamond", "ancient_shard" },
	},
	fire = {
		name = "Fire",
		weather = "Solar Storm",
		color = { 255, 150, 60 },
		planet = "volcanic",
		wings = { "fire", "solar", "ember", "inferno", "hellfire", "magma", "phoenix", "ancient_magma" },
	},
	void = {
		name = "Void",
		weather = "Void Tide",
		color = { 200, 110, 255 },
		wings = { "void", "galaxy", "nebula" },
	},
	frost = {
		name = "Frost",
		weather = "Aurora",
		color = { 140, 240, 255 },
		planet = "frozen",
		wings = { "frost", "frozen", "glacier", "aurora", "ancient_frost", "absolute_zero" },
	},
	toxic = {
		name = "Toxic",
		weather = "Spore Cloud",
		color = { 140, 255, 100 },
		planet = "toxic",
		wings = { "spore", "venom", "blight", "hydra", "ancient_toxic", "pandemic" },
	},
	star = {
		name = "Star",
		weather = "Starfall",
		color = { 255, 230, 140 },
		planet = "celestial",
		wings = { "comet", "starlight", "eclipse", "seraph", "ancient_star", "supernova" },
	},
}

-- Wings of no family: a page of their own in the book, no set bonus and no weather.
Families.special = { id = "special", name = "Special", wings = { "fortune" } }

local familyOf = {}
for family, def in Families.list do
	for _, wingType in def.wings do
		familyOf[wingType] = family
	end
end

-- The family of a wing type, or nil.
function Families.of(wingType: string): string?
	return familyOf[wingType]
end

function Families.isBuilt(family: string): boolean
	local planet = Families.list[family].planet
	return planet == nil or (Catalog.planets[planet] ~= nil and Layout.planets[planet] ~= nil)
end

-- The families whose weather can come, in order.
function Families.built(): { string }
	local out = {}
	for _, family in Families.order do
		if Families.isBuilt(family) then
			table.insert(out, family)
		end
	end
	return out
end

return Families

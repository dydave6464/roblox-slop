-- The wings of the Frozen, Toxic and Celestial Planet have numbers, looks and auras before their planets put them into
-- the catalogue. `all`: the wings of the catalogue and those still to come; `coming`: name -> rarity.
local Catalog = require("../../src/shared/Catalog")

local coming = {
	frost = "common", frozen = "rare", glacier = "legendary", aurora = "mythical", ancient_frost = "legendary", absolute_zero = "rare",
	spore = "common", venom = "rare", blight = "legendary", hydra = "mythical", ancient_toxic = "legendary", pandemic = "rare",
	comet = "common", starlight = "rare", eclipse = "legendary", seraph = "mythical", ancient_star = "legendary", supernova = "rare",
}
local all = table.clone(Catalog.wings)
for wing, rarity in coming do
	all[wing] = all[wing] or { name = wing, rarity = rarity }
end

return { all = all, coming = coming }

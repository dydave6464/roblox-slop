local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local GunModels = require("../src/shared/GunModels")
local Monetization = require("../src/shared/Monetization")

-- Slots the interface asks for by name (items are checked through Assets.items).
local UI_SLOTS = {
	"coins_sticker", "merchant", "lab", "combine", "craft", "evolve", "info", "warning", "gift", "chest", "sound_music_off",
	"trail_stardust", "trail_aurora", "trail_spores", "wings_pathfinder", "aura_whisper_aura",
}
local SOUNDS = {
	"ui_click", "ui_open", "ui_close", "purchase_success", "purchase_error", "coins_sell", "pickaxe_hit",
	"ore_break", "reward_rare", "wing_flap", "boss_roar", "boss_defeat",
	"meditation_loop", "aura_drop", "station_music", "crystal_music", "volcanic_music", "boss_music",
	"discovery", "portal_enter", "drift_chest_open", "beacon_light", "slipstream_whoosh", "vault_open", "vault_close",
	"cell_pickup", "cell_insert", "whisper_true", "whisper_false", "meteor_fall", "meteor_impact", "nomad_arrive",
	"nomad_leave", "nomad_hum", "space_music", "hollow_moon_music", "wingfall_graveyard_music",
	"whisper_nebula_music", "long_silence_music",
	"gun_form", "gun_unform", "gun_switch", "shot_rifle", "shot_gatling", "shot_scatter", "shot_lance",
	"shot_launcher", "shot_carbine", "gun_hit", "roll",
}
-- Recordings so quiet that they need more than the full volume.
local LOUDER = { reward_rare = 3 }
local MODELS = {
	"gate", "lab_machine", "station_props", "station_kit", "lamp", "trading", "meditation", "pedestal", "chest",
	"boss_device", "pickaxe_set", "pickaxe_rusty",
}
local BANNED = {
	"3161464101", "4689864029", "17479228348", "17479228324", "131705529046688", "126868241449239",
}

-- Pictures their makers restricted (the textures answer "not authorized"): they must not
-- come back, neither as textures nor as thumbnails of their decals.
local RESTRICTED = {
	"107316558959155", "107411657447928",
	"117168814577193", "86708271546183",
	"130170439215742", "119865100161433",
	"129454228468917", "125114105385928",
	"137827238633145", "126823346772849",
	"133172406705446", "126920542920389",
	"100155032108687", "127196393037072",
	"114413630786949", "136848055459458",
	"82621669246129", "71686636138687",
	"94001712274175", "73529386682086",
	"113654194298604", "78356363929315",
	"91527782452835", "81388043829256",
	"93601703036970", "82223084612772",
	"94776399511232", "86499066887860",
	"74168872614105", "123242747915868",
	"116223609604567", "78014989261504",
}

local function assetNumber(value)
	return tonumber(string.match(value, "^rbxassetid://(%d+)$") or "")
end

local function positiveInteger(n)
	return type(n) == "number" and n > 0 and n % 1 == 0
end

return function(t)
	t.describe("Assets fonts", function()
		t.it("uses Goldman bold", function()
			t.expect(Assets.fonts.display).toEqual({ family = "rbxassetid://115884882777577", weight = "Bold" })
		end)
	end)

	t.describe("Assets items", function()
		local function has(id)
			t.it("has an icon for " .. id, function()
				t.expect(Assets.items[id]).toBeTruthy()
				t.expect(Assets.icons[Assets.items[id]]).toBeTruthy()
			end)
		end
		for _, group in { Catalog.minerals, Catalog.materials, Catalog.auras, Catalog.planets } do
			for id in group do
				has(id)
			end
		end
		for _, planet in Catalog.planets do
			has(planet.ancientWing) -- the fragment that crafts it
		end
		has("backpack")
		has("blast")
		has("pathfinder")
		for id in Catalog.pickaxes do
			has(id)
		end
		for id in Monetization.packs do
			has(id)
		end
		for id in Monetization.passes do
			has(id)
		end
		t.it("resolves every item slot", function()
			for _, slot in Assets.items do
				t.expect(Assets.icons[slot]).toBeTruthy()
			end
		end)
		t.it("gives the Whisper Aura a picture of its own", function()
			for id, slot in Assets.items do
				t.expect(id ~= "whisper_aura" and slot == Assets.items.whisper_aura).toBe(false)
			end
			t.expect(Assets.icons[Assets.items.whisper_aura].image ~= Assets.icons.aura_void_aura.image).toBe(true)
		end)
		t.it("shows each planet's gate a picture of its own, not another's in a new colour", function()
			local seen = {}
			for _, id in Catalog.planetOrder do
				local image = Assets.icons[Assets.items[id]].image
				t.expect(seen[image]).toBe(nil)
				seen[image] = id
			end
		end)

		t.it("uses the glowing crystal for the crystal planet", function()
			t.expect(Assets.items.crystal).toBe("mineral_glowing_crystal")
		end)
	end)

	t.describe("Assets icons", function()
		t.it("has every interface slot", function()
			for _, slot in UI_SLOTS do
				t.expect(if Assets.icons[slot] then slot else "missing " .. slot).toBe(slot)
			end
		end)
		t.it("has a usable colour where one is given", function()
			for _, icon in Assets.icons do
				if icon.color then
					t.expect(#icon.color).toBe(3)
					for _, part in icon.color do
						t.expect(part >= 0 and part <= 255).toBe(true)
					end
				end
			end
		end)
		t.it("has an image id and a tint flag", function()
			for _, icon in Assets.icons do
				t.expect(positiveInteger(assetNumber(icon.image))).toBe(true)
				t.expect(type(icon.tint)).toBe("boolean")
			end
		end)
	end)

	t.describe("Assets art", function()
		t.it("has the pictures of the interface, and none twice", function()
			local ids = {}
			for name, art in Assets.art do
				local id = assetNumber(art.image)
				t.expect(if positiveInteger(id) then name else "bad id " .. name).toBe(name)
				t.expect(id ~= 261917604).toBe(true) -- the bow of the first pictures
				if ids[id] then -- only the lightning serves two purposes
					t.expect((name == "speed" or name == "boost") and (ids[id] == "speed" or ids[id] == "boost")).toBe(true)
				end
				ids[id] = name
				if art.slice then
					local x0, y0, x1, y1 = table.unpack(art.slice)
					t.expect(0 <= x0 and x0 < x1 and x1 <= art.size[1] and 0 <= y0 and y0 < y1 and y1 <= art.size[2]).toBe(true)
				end
			end
		end)
	end)

	t.describe("Assets skin", function()
		t.it("has the glow of the sky and of the events", function()
			t.expect(positiveInteger(assetNumber(Assets.skin.rarity_glow.image))).toBe(true)
		end)
	end)

	t.describe("Assets sounds and models", function()
		t.it("has every sound", function()
			for _, name in SOUNDS do
				local sound = Assets.sounds[name]
				t.expect(if sound then name else "missing " .. name).toBe(name)
				t.expect(positiveInteger(assetNumber(sound.id))).toBe(true)
				t.expect(sound.volume > 0 and sound.volume <= (LOUDER[name] or 1)).toBe(true)
				t.expect(type(sound.looped)).toBe("boolean")
				t.expect(sound.stopAfter == nil or sound.stopAfter > 0).toBe(true)
				t.expect(sound.startAt == nil or sound.startAt > 0).toBe(true)
			end
		end)
		t.it("has every store model", function()
			for _, name in MODELS do
				t.expect(if positiveInteger(Assets.models[name]) then name else "missing " .. name).toBe(name)
			end
		end)
	end)

	t.describe("Assets guns", function()
		t.it("have a mesh of its own for every piece, and none for others", function()
			local seen = {}
			for gunId, gun in GunModels do
				for _, piece in gun.pieces do
					t.expect(if Assets.guns[gunId][piece.name] then "" else `no mesh {gunId} {piece.name}`).toBe("")
				end
			end
			for gunId, meshes in Assets.guns do
				local pieces = {}
				for _, piece in GunModels[gunId].pieces do
					pieces[piece.name] = true
				end
				for name, id in meshes do
					t.expect(if pieces[name] then name else `no piece {gunId} {name}`).toBe(name)
					t.expect(positiveInteger(assetNumber(id)) and not seen[id]).toBe(true)
					seen[id] = true
				end
			end
		end)
	end)

	t.describe("Assets wings", function()
		t.it("have the ids of wing_meshes.json, wing by wing and mesh by mesh", function()
			local want, have = {}, {}
			for wing, meshes in serde.decode("json", fs.readFile("assets/models/wing_meshes.json")) do
				want[wing] = {}
				for name, mesh in meshes do
					want[wing][name] = string.format("rbxassetid://%d", mesh.mesh)
				end
			end
			for wing, meshes in Assets.wings do
				have[wing] = true
				for name, id in meshes do
					t.expect(`{wing} {name} {id}`).toBe(`{wing} {name} {want[wing] and want[wing][name]}`)
				end
			end
			for wing, meshes in want do
				for name in meshes do
					t.expect(if have[wing] and Assets.wings[wing][name] then "" else `{wing} {name} is not in Assets.wings`).toBe("")
				end
			end
		end)
		t.it("have each mesh once, for both sides of a wing there is", function()
			local seen = {}
			for wing, meshes in Assets.wings do
				t.expect(if Catalog.wings[wing] then wing else `no wing {wing}`).toBe(wing)
				for name, id in meshes do
					local slot, side = string.match(name, "^(%a+)_([RL])$")
					t.expect(if slot then "" else `bad name {wing} {name}`).toBe("")
					t.expect(meshes[`{slot}_{if side == "R" then "L" else "R"}`] ~= nil).toBe(true)
					t.expect(positiveInteger(assetNumber(id)) and not seen[id]).toBe(true)
					seen[id] = true
				end
			end
		end)
	end)

	t.describe("Assets sky", function()
		t.it("has six different pictures", function()
			local seen, count = {}, 0
			for _, face in { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" } do
				local id = assetNumber(Assets.sky.faces[face])
				t.expect(positiveInteger(id) and not seen[id]).toBe(true)
				seen[id] = true
			end
			for _ in Assets.sky.faces do
				count += 1
			end
			t.expect(count).toBe(6)
		end)
	end)

	t.describe("Assets rules", function()
		t.it("contains no restricted picture", function()
			local found = {}
			for _, list in { Assets.skin, Assets.icons, Assets.art } do
				for name, entry in list do
					if table.find(RESTRICTED, string.match(entry.image, "%d+$")) or string.find(entry.image, "rbxthumb", 1, true) then
						table.insert(found, name)
					end
				end
			end
			t.expect(found).toEqual({})
		end)
		t.it("contains no banned id", function()
			local found = {}
			local function scan(value)
				if type(value) == "table" then
					for _, child in value do
						scan(child)
					end
				else
					for _, id in BANNED do
						if string.find(tostring(value), id, 1, true) then
							table.insert(found, id)
						end
					end
				end
			end
			scan(Assets)
			t.expect(found).toEqual({})
		end)
	end)
end

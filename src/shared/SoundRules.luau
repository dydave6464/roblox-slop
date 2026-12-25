-- The choices behind the game's sound: which area's music plays, which pooled voice an effect
-- takes and what the mute button does next. Plain Luau, so the Lune tests can read it.
local Layout = require("./Layout")

local SoundRules = {}

---------------------------------------------------------------- music areas
-- area -> Assets.sounds name. Every planet's music is called "<planet>_music" there.
SoundRules.tracks = {
	station = "station_music",
	boss = "boss_music",
	meditation = "meditation_loop",
	space = "space_music",
	hollow_moon = "hollow_moon_music",
	wingfall_graveyard = "wingfall_graveyard_music",
	whisper_nebula = "whisper_nebula_music",
	long_silence = "long_silence_music",
}
for planetId in Layout.planets do
	SoundRules.tracks[planetId] = planetId .. "_music"
end

local PLACE_ENTER = 150 -- studs beyond a place's edge at which its music starts
local PLACE_LEAVE = 250 -- and at which it gives way to the music of open space
local BOSS_ENTER = 90 -- studs beyond the arena's edge
local BOSS_LEAVE = 160
local BOSS_HEIGHT = 250

local function flatDistance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- The place at `position`, or "space". A place without music of its own counts as space.
local function placeAt(position, current: string?): string
	local near = Layout.placeNear(position, PLACE_ENTER)
	if not near and current and Layout.placeNear(position, PLACE_LEAVE) == current then
		near = current
	end
	return if near and SoundRules.tracks[near] then near else "space"
end

--[[ SoundRules.areaFor(input) -> area
input: position ({x, y, z} of the character, nil while there is none), meditating, bosses
({ [planetId] = true } while that planet's guardian is out), current (the area playing now). ]]
function SoundRules.areaFor(input): string
	if input.meditating then
		return "meditation"
	end
	local position, current = input.position, input.current
	if not position then
		return if current and current ~= "meditation" then current else "station"
	end
	local reach = if current == "boss" then BOSS_LEAVE else BOSS_ENTER
	for planetId, out in input.bosses or {} do
		local planet = Layout.planets[planetId]
		local arena = if planet then planet.arena elseif planetId == "star_arena" then Layout.starArena else nil
		local ground = if planet then planet.groundY elseif arena then arena.floorY else 0
		if
			out
			and arena
			and flatDistance(position, arena.center) <= arena.radius + reach
			and math.abs(position.y - ground) <= BOSS_HEIGHT
		then
			return "boss"
		end
	end
	return placeAt(position, current)
end

local FADE = 1.5
local SPACE_FADE = 5
local SUDDEN = { boss = true, meditation = true }

-- Seconds over which one area's music gives way to the next: long where somebody flies from one
-- into the other, short when a guardian appears or meditation begins or ends.
function SoundRules.fadeFor(from: string?, to: string): number
	return if from == nil or SUDDEN[from] or SUDDEN[to] then FADE else SPACE_FADE
end

---------------------------------------------------------------- effect pools
-- voices: how many of one sound may overlap; gap: seconds before the same sound starts again.
local DEFAULT_LIMIT = { voices = 3, gap = 0.04 }
SoundRules.limits = {
	ui_click = { voices = 2, gap = 0.04 },
	ui_open = { voices = 1, gap = 0.1 },
	ui_close = { voices = 1, gap = 0.1 },
	purchase_success = { voices = 2, gap = 0.2 },
	purchase_error = { voices = 1, gap = 0.4 },
	pickaxe_hit = { voices = 2, gap = 0.1 },
	ore_break = { voices = 3, gap = 0.08 },
	reward_rare = { voices = 1, gap = 1 },
	aura_drop = { voices = 1, gap = 1 },
	-- guardians attack 3 s after appearing, then every 4 s: every attack must get its roar
	boss_roar = { voices = 1, gap = 2.5 },
	boss_defeat = { voices = 1, gap = 3 },
	discovery = { voices = 1, gap = 1 },
	portal_enter = { voices = 1, gap = 0.5 },
	drift_chest_open = { voices = 2, gap = 0.3 },
	beacon_light = { voices = 1, gap = 1 },
	slipstream_whoosh = { voices = 2, gap = 0.4 },
	cell_pickup = { voices = 2, gap = 0.2 },
	cell_insert = { voices = 2, gap = 0.2 },
	vault_open = { voices = 1, gap = 1 },
	vault_close = { voices = 1, gap = 1 },
	meteor_fall = { voices = 3, gap = 0.15 },
	meteor_impact = { voices = 3, gap = 0.1 },
	nomad_arrive = { voices = 1, gap = 3 },
	nomad_leave = { voices = 1, gap = 3 },
	gun_form = { voices = 2, gap = 0.2 },
	gun_unform = { voices = 2, gap = 0.2 },
	gun_switch = { voices = 2, gap = 0.15 },
	-- The own shots and those of all others have voices of their own (Sounds: play and playAt). The gap
	-- stays a slow frame below the gun's interval, or some of one's own shots would be silent.
	shot_rifle = { voices = 3, gap = 0.1 },
	shot_gatling = { voices = 3, gap = 0.06 },
	shot_scatter = { voices = 2, gap = 0.15 },
	shot_lance = { voices = 2, gap = 0.15 },
	shot_launcher = { voices = 2, gap = 0.15 },
	shot_carbine = { voices = 2, gap = 0.12 },
	gun_hit = { voices = 3, gap = 0.09 }, -- a dozen guns land up to a hundred bolts a second
	roll = { voices = 3, gap = 0.1 },
	tree_chime = { voices = 5, gap = 0.12 },
}

function SoundRules.limit(name: string): { voices: number, gap: number }
	return SoundRules.limits[name] or DEFAULT_LIMIT
end

-- Sounds that answer something in a fight at once. A new Sound is heard only after about half a second, even when
-- its clip was fetched before, so all voices of these are made ahead, not at the first use.
SoundRules.ready = {
	gun_form = true,
	gun_unform = true,
	gun_switch = true,
	shot_rifle = true,
	shot_gatling = true,
	shot_scatter = true,
	shot_lance = true,
	shot_launcher = true,
	shot_carbine = true,
	gun_hit = true,
	roll = true,
	boss_roar = true,
	boss_defeat = true,
}

--[[ Which voice the next play takes. voices = { { playing, startedAt }, ... }. Returns nil when
the same sound started too recently, #voices + 1 for a new voice, else the index of a silent
voice or, at the limit, of the oldest one. ]]
function SoundRules.claim(voices, limit, now: number, lastAt: number?): number?
	if lastAt and now - lastAt < limit.gap then
		return nil
	end
	local oldest = 1
	for i, voice in voices do
		if not voice.playing then
			return i
		end
		if voice.startedAt < voices[oldest].startedAt then
			oldest = i
		end
	end
	return if #voices < limit.voices then #voices + 1 else oldest
end

-- Hits, shots and rolls are played slightly higher or lower each time. roll is 0 to 1.
local VARIED = {
	pickaxe_hit = 0.08,
	ore_break = 0.08,
	meteor_fall = 0.08,
	meteor_impact = 0.08,
	shot_rifle = 0.06,
	shot_gatling = 0.08,
	shot_scatter = 0.05,
	shot_lance = 0.04,
	shot_launcher = 0.04,
	shot_carbine = 0.05,
	gun_hit = 0.1,
	roll = 0.06,
}

function SoundRules.speed(name: string, roll: number): number
	return 1 + (roll * 2 - 1) * (VARIED[name] or 0)
end

---------------------------------------------------------------- mute
local NEXT_MUTE = { all = "musicOff", musicOff = "allOff", allOff = "all" }

function SoundRules.nextMute(mode: string): string
	return NEXT_MUTE[mode] or "all"
end

-- Volumes of the two sound groups in a mute mode.
function SoundRules.groupVolumes(mode: string): (number, number) -- music, effects
	return if mode == "all" then 1 else 0, if mode == "allOff" then 0 else 1
end

---------------------------------------------------------------- store purchases
-- What a profile says was bought with Robux: pack receipts and owned passes.
function SoundRules.purchases(profile)
	local seen = { receipts = {}, passes = {} }
	for id in profile.receipts or {} do
		seen.receipts[id] = true
	end
	for key, owned in profile.passes or {} do
		seen.passes[key] = owned == true
	end
	return seen
end

-- True when the server's newer profile holds a purchase the older one did not. A pass counts only
-- when it was asked for (wanted[key]): passes are also looked up after joining.
function SoundRules.purchased(before, after, wanted): boolean
	if not before then
		return false
	end
	for id in after.receipts do
		if not before.receipts[id] then
			return true
		end
	end
	for key, owned in after.passes do
		if owned and not before.passes[key] and wanted[key] then
			return true
		end
	end
	return false
end

return SoundRules

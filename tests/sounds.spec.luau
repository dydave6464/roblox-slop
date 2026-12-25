local Assets = require("../src/shared/Assets")
local Client = require("./helpers/client")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local MapClient = require("./helpers/map_client")
local SoundRules = require("../src/shared/SoundRules")
local Vector3 = require("@lune/roblox").Vector3

local function at(p, dx, dy)
	return { x = p.x + (dx or 0), y = p.y + (dy or 0), z = p.z }
end

local crystal = Layout.planets.crystal
local station = Layout.station.center

return function(t)
	local function area(input)
		return SoundRules.areaFor(input)
	end

	t.describe("SoundRules.areaFor", function()
		t.it("follows the nearest place", function()
			t.expect(area({ position = Layout.station.spawn })).toBe("station")
			t.expect(area({ position = crystal.pad.pos })).toBe("crystal")
			t.expect(area({ position = Layout.planets.volcanic.pad.pos })).toBe("volcanic")
		end)
		t.it("has music for open space and for every hidden place", function()
			for id, place in Layout.places do
				if place.kind == "arena" then -- none of its own
					t.expect(area({ position = place.center })).toBe("space")
				elseif not place.soon then
					t.expect(SoundRules.tracks[id]).toBe(id .. "_music")
					t.expect(area({ position = place.center })).toBe(id)
				end
			end
			t.expect(SoundRules.tracks.space).toBe("space_music")
			t.expect(area({ position = { x = 0, y = 400, z = 1100 }, current = "station" })).toBe("space")
		end)
		t.it("lets go of a place further out than it starts", function()
			for _, id in { "crystal", "hollow_moon", "station" } do
				local centre = if id == "station" then station else Layout.places[id].center
				local radius = if id == "station" then 220 else Layout.places[id].radius
				local away = if id == "station" then 0 else math.atan2(centre.z, centre.x)
				local function off(d)
					return { x = centre.x + math.cos(away) * d, y = centre.y, z = centre.z + math.sin(away) * d }
				end
				t.expect(area({ position = off(radius + 100), current = "space" })).toBe(id)
				t.expect(area({ position = off(radius + 200), current = "space" })).toBe("space")
				t.expect(area({ position = off(radius + 200), current = id })).toBe(id)
				t.expect(area({ position = off(radius + 300), current = id })).toBe("space")
			end
		end)
		t.it("blends slowly into and out of space, quickly elsewhere", function()
			t.expect(SoundRules.fadeFor("station", "space") >= 4).toBe(true)
			t.expect(SoundRules.fadeFor("space", "whisper_nebula") >= 4).toBe(true)
			t.expect(SoundRules.fadeFor("space", "boss") <= 2).toBe(true)
			t.expect(SoundRules.fadeFor("meditation", "space") <= 2).toBe(true)
			t.expect(SoundRules.fadeFor(nil, "station") <= 2).toBe(true)
		end)
		t.it("plays boss music only near an arena whose guardian is out", function()
			local arena = at(crystal.arena.center, 0, 3)
			t.expect(area({ position = arena, bosses = { crystal = true } })).toBe("boss")
			t.expect(area({ position = arena, bosses = { crystal = false } })).toBe("crystal")
			t.expect(area({ position = arena, bosses = { volcanic = true } })).toBe("crystal")
			t.expect(area({ position = crystal.pad.pos, bosses = { crystal = true } })).toBe("crystal")
		end)
		t.it("lets go of the boss music further out than it starts", function()
			local edge = at(crystal.arena.center, crystal.arena.radius + 120)
			t.expect(area({ position = edge, bosses = { crystal = true }, current = "crystal" })).toBe("crystal")
			t.expect(area({ position = edge, bosses = { crystal = true }, current = "boss" })).toBe("boss")
		end)
		t.it("puts meditation first and keeps the area while there is no character", function()
			t.expect(area({ position = station, meditating = true })).toBe("meditation")
			t.expect(area({ current = "volcanic" })).toBe("volcanic")
			t.expect(area({ current = "meditation" })).toBe("station")
			t.expect(area({})).toBe("station")
		end)
		t.it("has a looped track for every area", function()
			for _, name in SoundRules.tracks do
				t.expect(Assets.sounds[name].looped).toBe(true)
			end
		end)
	end)

	t.describe("Sounds", function()
		local function sounds()
			local shared = { Assets = Assets, SoundRules = SoundRules }
			shared.WaitForChild = function(_, name)
				return shared[name]
			end
			local service = Client.instance("SoundService")
			local space = Client.instance("Workspace")
			space.Terrain = Client.instance("Terrain")
			local module, world = Client.load("src/client/Sounds.luau", {
				workspace = space,
				services = { SoundService = service, ReplicatedStorage = { WaitForChild = function()
					return shared
				end } },
			})
			return module, world, service, space.Terrain
		end
		t.it("starts a clip where its sound begins", function()
			local module, world, service = sounds()
			module.play("slipstream_whoosh")
			module.play("cell_pickup")
			local pooled = service:FindFirstChild("PooledSounds")
			t.expect(pooled:FindFirstChild("slipstream_whoosh").TimePosition).toBe(Assets.sounds.slipstream_whoosh.startAt)
			t.expect(pooled:FindFirstChild("cell_pickup").TimePosition).toBe(0)
			t.expect(#world.warnings).toBe(0)
		end)
		t.it("hangs a loop on an instance, once, in the effects group", function()
			local module, world, service = sounds()
			local ship = Client.instance("Part")
			local hum = module.attach("nomad_hum", ship)
			t.expect(module.attach("nomad_hum", ship)).toBe(hum)
			t.expect(#ship:GetChildren()).toBe(1)
			t.expect(hum.Looped and hum.IsPlaying).toBe(true)
			t.expect(hum.SoundGroup).toBe(service:FindFirstChild("Effects"))
			-- a model that streams back in can bring its sound along, silent
			hum:Stop()
			t.expect(module.attach("nomad_hum", ship)).toBe(hum)
			t.expect(hum.IsPlaying).toBe(true)
			t.expect(#ship:GetChildren()).toBe(1)
			t.expect(module.attach("no_such_sound", ship)).toBeNil()
			t.expect(#world.warnings).toBe(0)
		end)
		t.it("has the voices of a fight ready before their first use, and uses those", function()
			local module, world, service, terrain = sounds()
			module.start()
			world.advance(1)
			local pooled = service:FindFirstChild("PooledSounds")
			local function flat(name)
				local n = 0
				for _, sound in pooled:GetChildren() do
					n += if sound.Name == name then 1 else 0
				end
				return n
			end
			local function placed(name)
				local n = 0
				for _, holder in terrain:GetChildren() do
					n += if holder.Name == "SoundAt_" .. name then 1 else 0
				end
				return n
			end
			local names = { "gun_form", "gun_unform", "gun_switch", "gun_hit", "roll", "boss_roar" }
			for id in GunRules.guns do
				table.insert(names, "shot_" .. id)
			end
			for _, name in names do
				local voices = SoundRules.limit(name).voices
				t.expect(placed(name)).toBe(voices)
				if name ~= "boss_roar" then
					t.expect(flat(name)).toBe(voices)
				end
				for _ = 1, voices + 1 do
					module.play(name)
					module.playAt(name, Vector3.new(0, 5, 0))
					world.advance(3)
				end
				t.expect(placed(name)).toBe(voices)
				t.expect(flat(name) <= voices).toBe(true)
			end
			t.expect(flat("ui_click")).toBe(1)
		end)
		t.it("carries every shot and hit across the whole fight", function()
			local module, world, _, terrain = sounds()
			local names = { gun_hit = GunRules.guns.rifle.range }
			for id, gun in GunRules.guns do
				names["shot_" .. id] = math.max(gun.range, 250)
			end
			for name, reach in names do
				module.playAt(name, Vector3.new(0, 5, 0))
				local sound = terrain:FindFirstChild("SoundAt_" .. name):FindFirstChild(name)
				t.expect(sound.RollOffMaxDistance >= reach).toBe(true)
				t.expect(sound.TimePosition).toBe(Assets.sounds[name].startAt or 0)
			end
			t.expect(#world.warnings).toBe(0)
		end)
	end)

	t.describe("SoundRules pools", function()
		local limit = { voices = 2, gap = 0.1 }
		t.it("adds voices up to the limit, then takes the oldest", function()
			t.expect(SoundRules.claim({}, limit, 1)).toBe(1)
			t.expect(SoundRules.claim({ { playing = true, startedAt = 1 } }, limit, 2, 1)).toBe(2)
			local full = { { playing = true, startedAt = 3 }, { playing = true, startedAt = 2 } }
			t.expect(SoundRules.claim(full, limit, 4, 3)).toBe(2)
		end)
		t.it("reuses a silent voice", function()
			local voices = { { playing = true, startedAt = 1 }, { playing = false, startedAt = 2 } }
			t.expect(SoundRules.claim(voices, limit, 3, 2)).toBe(2)
		end)
		t.it("skips a repeat inside the gap", function()
			t.expect(SoundRules.claim({}, limit, 1.05, 1)).toBeNil()
		end)
		t.it("limits only real effects", function()
			for name, entry in SoundRules.limits do
				t.expect(Assets.sounds[name] ~= nil and entry.voices >= 1).toBe(true)
			end
		end)
		t.it("lets every shot of the own gun be heard, also at 30 frames a second", function()
			for id, gun in GunRules.guns do
				local limit = SoundRules.limits["shot_" .. id]
				t.expect(if limit then id else "no limit for " .. id).toBe(id)
				t.expect(limit.gap <= gun.interval - 1 / 30).toBe(true)
			end
		end)
		t.it("keeps a fight of twelve from becoming noise", function()
			for id, gun in GunRules.guns do
				local limit = SoundRules.limit("shot_" .. id)
				t.expect(limit.voices <= 3).toBe(true)
				-- a fast gun is short: its shots may not pile up
				local sound = Assets.sounds["shot_" .. id]
				if gun.interval < 0.2 then
					t.expect(sound.stopAfter ~= nil and sound.stopAfter <= gun.interval * limit.voices).toBe(true)
				end
			end
			t.expect(SoundRules.limit("gun_hit").voices <= 3).toBe(true)
			t.expect(SoundRules.limit("gun_hit").gap >= 0.08).toBe(true)
		end)
		t.it("varies the pitch of the shots", function()
			for id in GunRules.guns do
				t.expect(SoundRules.speed("shot_" .. id, 1) > 1.02).toBe(true)
			end
			t.expect(SoundRules.speed("gun_hit", 0) < 0.95).toBe(true)
			t.expect(SoundRules.speed("roll", 0) < 1).toBe(true)
			t.expect(SoundRules.speed("gun_form", 1)).toBe(1) -- its lock must meet the flash
		end)
		t.it("varies the pitch of hits only", function()
			t.expect(SoundRules.speed("pickaxe_hit", 0)).toBeCloseTo(0.92)
			t.expect(SoundRules.speed("pickaxe_hit", 1)).toBeCloseTo(1.08)
			t.expect(SoundRules.speed("ui_click", 1)).toBe(1)
		end)
	end)

	t.describe("SoundRules guardian roar", function()
		t.it("is ready again before the next attack", function()
			local source = require("@lune/fs").readFile("src/server/Boss.luau")
			local gap = SoundRules.limit("boss_roar").gap
			for _, name in { "FIRST_ATTACK_DELAY", "ATTACK_GAP" } do
				local seconds = tonumber(string.match(source, "local " .. name .. " = ([%d%.]+)"))
				t.expect(seconds).toBeTruthy()
				t.expect(gap < seconds).toBe(true)
			end
		end)
	end)

	t.describe("Settings", function()
		local function start(size)
			local w = MapClient.new({ width = size[1], height = size[2], touch = size[3], stubs = {} })
			w.sounds = w.load("Sounds")
			-- the rest of start() waits for things that only a real client has
			w.sounds.start()
			w.Ui = w.load("Ui")
			return w
		end
		local function find(root, name)
			for _, gui in root:GetDescendants() do
				if gui.Name == name then
					return gui
				end
			end
			return nil
		end
		for _, size in { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 } } do
			t.it(`{size[1]}x{size[2]}: the Sound button opens it, and its buttons fit`, function()
				local w = start(size)
				local phone = w.Ui.view().kind == "phone"
				local button = find(w.playerGui, "Hud_sound")
				button.Activated:Fire()
				local window = w.find("Window_Settings")
				t.expect(window.Enabled).toBe(true)
				local body = w.box(find(window, "Body"))
				for _, name in { "Mode_all", "Mode_musicOff", "Mode_allOff", "Size_90%", "Size_100%", "Size_115%" } do
					local gui = find(window, name)
					t.expect(gui ~= nil).toBe(not phone or string.sub(name, 1, 4) == "Mode")
					if gui then
						local box = w.box(gui)
						t.expect(box.x >= body.x and box.x + box.w <= body.x + body.w and box.y >= body.y and box.y + box.h <= body.y + body.h).toBe(true)
						t.expect(math.min(box.w, box.h) / w.Ui.view().scale >= 48).toBe(true)
					end
				end
				for _, gui in window:GetDescendants() do
					if gui.ClassName == "TextLabel" and gui.Text ~= "" then
						t.expect(gui.TextSize >= size[4]).toBe(true)
					end
				end
				button.Activated:Fire()
				t.expect(window.Enabled).toBe(false)
				t.expect(table.concat(w.warnings, "; ")).toBe("")
			end)
		end
		t.it("switches the music and all sound off and on", function()
			local w = start({ 1280, 662, false })
			local button = find(w.playerGui, "Hud_sound")
			button.Activated:Fire()
			local window = w.find("Window_Settings")
			for _, case in { { "musicOff", false }, { "allOff", true }, { "all", false } } do
				find(window, "Mode_" .. case[1]).Activated:Fire()
				t.expect(button:GetAttribute("Crossed")).toBe(case[2])
				for _, mode in { "all", "musicOff", "allOff" } do
					local ring = find(find(window, "Mode_" .. mode), "Ring")
					t.expect(ring ~= nil and ring.Visible).toBe(mode == case[1])
				end
			end
		end)
		t.it("changes the size of the interface, tells it once, and shows it", function()
			local w = start({ 1920, 1022, false })
			local told = {}
			w.Ui.onUiSize(function(size)
				table.insert(told, size)
			end)
			find(w.playerGui, "Hud_sound").Activated:Fire()
			local window = w.find("Window_Settings")
			local before = w.Ui.view().scale
			find(window, "Size_90%").Activated:Fire()
			t.expect(w.Ui.view().scale < before).toBe(true)
			t.expect(#told).toBe(1)
			t.expect(find(find(window, "Size_90%"), "Ring").Visible).toBe(true)
			t.expect(table.concat(w.warnings, "; ")).toBe("")
		end)
	end)

	t.describe("SoundRules mute", function()
		t.it("cycles all on, music off, all off", function()
			t.expect(SoundRules.nextMute("all")).toBe("musicOff")
			t.expect(SoundRules.nextMute("musicOff")).toBe("allOff")
			t.expect(SoundRules.nextMute("allOff")).toBe("all")
		end)
		t.it("sets the two group volumes", function()
			t.expect({ SoundRules.groupVolumes("all") }).toEqual({ 1, 1 })
			t.expect({ SoundRules.groupVolumes("musicOff") }).toEqual({ 0, 1 })
			t.expect({ SoundRules.groupVolumes("allOff") }).toEqual({ 0, 0 })
		end)
	end)

	t.describe("SoundRules purchases", function()
		local before = SoundRules.purchases({ receipts = { a = 1 }, passes = { cubes = false } })
		local function bought(profile, wanted)
			return SoundRules.purchased(before, SoundRules.purchases(profile), wanted or {})
		end
		t.it("hears a new receipt", function()
			t.expect(bought({ receipts = { a = 1, b = 2 }, passes = {} })).toBe(true)
			t.expect(bought({ receipts = { a = 1 }, passes = {} })).toBe(false)
		end)
		t.it("hears a pass only when it was asked for", function()
			local owned = { receipts = { a = 1 }, passes = { cubes = true } }
			t.expect(bought(owned, { cubes = true })).toBe(true)
			t.expect(bought(owned)).toBe(false)
		end)
		t.it("says nothing about the first profile", function()
			t.expect(SoundRules.purchased(nil, before, {})).toBe(false)
		end)
	end)
end

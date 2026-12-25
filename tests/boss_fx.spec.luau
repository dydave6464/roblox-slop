-- The guardian's bar and the reward window after its defeat (src/client/BossFx.luau) on the fake client.
local roblox = require("@lune/roblox")

local AttackZones = require("../src/shared/AttackZones")
local Client = require("./helpers/map_client")
local Eyes = require("./helpers/eyes")
local Leviathan = require("./helpers/leviathan")
local PlanetLooks = require("../src/shared/PlanetLooks")
local Redness = require("./helpers/redness")
local World = require("./helpers/world")
local cutText = require("./helpers/cut_text")

local V = roblox.Vector3

local function start(options)
	options = options or { width = 667, height = 317, touch = true }
	local function silent() end
	local fight = { on = false }
	options.stubs = { Sounds = { play = silent, playAt = silent, setBoss = silent }, FightController = { isFighting = function()
		return fight.on
	end } }
	local w = Client.new(options)
	w.fight = fight
	w.answer = function()
		return {}
	end
	w.load("BossFx").start()
	-- the title of the window that shows, and how many there are
	function w.windows()
		local gui = w.find("Window_BossRewards")
		local titles = {}
		for _, item in if gui and gui.Enabled then gui:GetDescendants() else {} do
			if item.Name == "TitleText" then
				table.insert(titles, item.Text)
			end
		end
		return titles
	end
	function w.body()
		return w.find("Window_BossRewards", "Root", "Window", "Body")
	end
	function w.close()
		w.body():FindFirstChild("Collect").Activated:Fire()
		w.advance(0)
	end
	function w.guardian(health, state, position)
		w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = state or "active", health = health, maxHealth = 3000, position = position or roblox.Vector3.new(0, 480, 0) })
		w.heartbeat:Fire(0.1)
	end
	function w.bar(name)
		local all = w.find("BossBar", "Root", "BossBar", "All")
		return if name then all:FindFirstChild(name) else all
	end
	return w
end

local GOLEM = { bossId = "crystal_golem", share = 1, coins = 5e6 }
local TITAN = { bossId = "volcanic_titan", share = 0.5, coins = 7e9 }
local GOLEM_TITLE, TITAN_TITLE

return function(t)
	local Catalog = require("../src/shared/Catalog")
	for id, boss in Catalog.bosses do
		if boss.name and string.find(id, "golem") then
			GOLEM.bossId, GOLEM_TITLE = id, boss.name .. " defeated!"
		elseif boss.name then
			TITAN.bossId, TITAN_TITLE = id, boss.name .. " defeated!"
		end
	end

	t.describe("The flash of a guardian that is hit", function()
		-- how many flashes begin in three seconds in which its health falls ten times a second
		-- or as `states` ({ health, most }) says
		local function flashes(calm, states)
			local w = start()
			w.guiService.ReducedMotionEnabled = calm
			local model, count = w.newInstance("Folder", "Guardian_crystal"), 0 -- whatever stands for its body
			getfenv(w.load("BossFx").start).workspace.FindFirstChild = function(_, name)
				return if name == "Guardian_crystal" then model else nil
			end
			model.ChildAdded:Connect(function(child)
				count += if child.ClassName == "Highlight" then 1 else 0
			end)
			for i = 0, if states then 0 else 30 do
				w.guardian(3000 - i * 10)
				w.advance(0.1)
			end
			for _, one in states or {} do
				w.advance(1)
				w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "active", health = one[1], maxHealth = one[2], position = V.new(0, 480, 0) })
			end
			t.expect(#w.errors).toBe(0)
			return count
		end
		t.it("comes at most twice a second, however many shoot: a giant would be white all the time", function()
			local count = flashes(false)
			t.expect(count >= 4 and count <= 7).toBe(true)
		end)
		t.it("does not come when fighters go or come, but for a hit in the same moment", function()
			local part = 0.7 / 3
			t.expect(flashes(false, { { 4500, 4500 }, { 3000, 3000 } })).toBe(0)
			t.expect(flashes(false, { { 4500 * part, 4500 }, { 4500 * part * (3000 / 4500), 3000 }, { 6000 * part, 6000 }, { 4500 * part, 4500 } })).toBe(1) -- the first
			t.expect(flashes(false, { { 4500, 4500 }, { 2990, 3000 } })).toBe(1)
			t.expect(flashes(false, { { 3000, 3000 }, { 4400, 4500 } })).toBe(1)
		end)
		t.it("stays away with Reduced Motion", function()
			t.expect(flashes(true)).toBe(0)
		end)
	end)

	t.describe("The time to come back to a guardian", function()
		for _, size in { { 1280, 662, false }, { 667, 317, true } } do
			t.it(`{size[1]}x{size[2]}: counts down for who has fought it and is out of the ring`, function()
				local w = start({ width = size[1], height = size[2], touch = size[3] })
				local character = w.newInstance("Model", "Character")
				local root = w.newInstance("Part", "HumanoidRootPart", character)
				root.Position = V.new(0, 480, 120)
				w.player.Character = character
				local function says(leavesIn)
					w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "active", health = 3000, maxHealth = 3000, position = V.new(0, 480, 0), leavesAt = leavesIn and 1000 + w.now + leavesIn })
				end
				local function shown()
					w.heartbeat:Fire(0.1)
					local frame = w.find("Toasts", "Holder", "GuardianLeaves")
					if not frame then
						return nil
					end
					t.expect(table.concat(cutText(w, frame), "; ")).toBe("")
					for _, gui in frame:GetDescendants() do
						if gui.ClassName == "TextLabel" then
							return gui.Text
						end
					end
					return nil
				end
				says(30)
				t.expect(shown()).toBeNil() -- somebody else's guardian
				character:SetAttribute("Fighting", "crystal")
				says(nil)
				t.expect(shown()).toBeNil()
				character:SetAttribute("Fighting", nil)
				says(30)
				local words = if size[3] then "Guardian leaves in %d s!" else "The guardian leaves in %d s. Go back!"
				t.expect(shown()).toBe(string.format(words, 30))
				w.advance(12)
				t.expect(shown()).toBe(string.format(words, 18))
				root.Position = V.new(0, 480, 900) -- too far for its bar: elsewhere
				t.expect(shown()).toBeNil()
				root.Position = V.new(0, 480, 120)
				t.expect(shown()).toBe(string.format(words, 18))
				character:SetAttribute("Fighting", "crystal")
				t.expect(shown()).toBeNil()
				character:SetAttribute("Fighting", nil)
				says(30)
				t.expect(shown() ~= nil).toBe(true)
				w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "idle", health = 0, maxHealth = 0 })
				t.expect(shown()).toBeNil()
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
			end)
		end
	end)

	t.describe("The warnings on the ground", function()
		-- The parts that BossFx lays out for these zones, `after` seconds from the start of the warning.
		local function drawn(w, zones, more)
			local attack = { planetId = "crystal", bossId = "crystal_golem", kind = "shard_volley", zones = zones, landsAt = 1000 + w.now + 1.5 }
			for key, value in more or {} do
				attack[key] = value
			end
			w.fire("BossAttack", attack)
			w.heartbeat:Fire(1 / 60)
			return w.shown()
		end
		local function client(level: number?) -- of the graphics; 0 or nil is automatic
			local w = Client.new({ width = 1089, height = 602, stubs = {
				Sounds = { play = function() end, setBoss = function() end, playAt = function() end },
				FightController = { isFighting = function()
					return false
				end },
			} })
			w.quality = level
			w.load("BossFx").start()
			function w.shown()
				t.expect(w.made.Folder.Name).toBe("BossTelegraphs")
				return w.made.Folder:GetChildren()
			end
			return w
		end
		-- What is drawn, without (or, with `rims`, only) the light edges round the marks.
		local function marks(w, rims: boolean?)
			local list = {}
			for _, p in w.shown() do
				if (p.Color == roblox.Color3.fromRGB(255, 240, 190)) == (rims == true) then
					table.insert(list, p)
				end
			end
			return list
		end
		-- Does the part stand over (x, z)? A cylinder's axis is its X; a wedge is solid at its bottom and its
		-- back, and slopes from there up to its top.
		local function over(p, x, z)
			local at = p.CFrame:PointToObjectSpace(V.new(x, p.CFrame.Position.Y, z))
			local size = p.Size
			local fx, fy, fz = at.X / size.X, at.Y / size.Y, at.Z / size.Z
			if p.Shape == roblox.Enum.PartType.Cylinder then
				return math.abs(fx) <= 0.5 and fy * fy + fz * fz <= 0.25
			end
			local inside = math.abs(fx) <= 0.5 and math.abs(fy) <= 0.5 and math.abs(fz) <= 0.5
			return inside and (p.ClassName ~= "WedgePart" or fy <= fz)
		end
		local ZONES = {
			circle = { shape = "circle", center = V.new(30, 7, -20), radius = 14 },
			line = { shape = "line", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), width = 20 },
			donut = { shape = "donut", center = V.new(40, 7, -10), inner = 30, outer = 72 },
			cone = { shape = "cone", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 60 },
			ringed = { shape = "cone", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 32, inner = 32 },
			fan = { shape = "fan", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 140, inner = 25, seconds = 1.2 },
			breath = { shape = "fan", from = V.new(40, 7, -10), to = V.new(-20, 7, 60), angle = 34, inner = 4, seconds = 1.8, look = "rift" }, -- the Rift Leviathan's
		}
		for name, zone in ZONES do
			t.it(`stand where a {name} hurts, and nowhere else`, function()
				local w = client()
				local parts = drawn(w, { zone })
				t.expect(#parts > 0).toBe(true)
				local center = zone.center or zone.from
				local within, bare, extra = 0, 0, 0
				for i = 0, 78 do
					for k = 0, 78 do
						local x, z = center.X - 100 + i * 2.567 + 0.0137, center.Z - 100 + k * 2.567 + 0.0071
						local covered = false
						for _, p in parts do
							covered = covered or p.Transparency < 1 and over(p, x, z)
						end
						if AttackZones.inside(zone, V.new(x, 50, z)) then
							within += 1
							bare += if covered then 0 else 1
						elseif covered then
							extra += 1
						end
					end
				end
				t.expect(within > 60).toBe(true)
				t.expect(bare).toBe(0) -- nothing hurts on bare ground
				t.expect(extra / within < 0.05).toBe(true)
				t.expect(#w.errors).toBe(0)
			end)
		end
		t.it("spread with a pool, stay as long as it hurts, and go when the fight is over", function()
			local pool = { shape = "pool", center = V.new(0, 7, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = 2 }
			local function widest(w)
				local most = 0
				for _, p in w.shown() do
					most = math.max(most, if p.Color == roblox.Color3.fromRGB(150, 255, 40) then p.Size.Y / 2 else 0)
				end
				return most
			end
			local w = client()
			drawn(w, { pool })
			t.expect(widest(w)).toBe(0) -- a warning only
			for _, step in { { 2.5, 11 }, { 1.5, 14 }, { 3.4, 14 } } do
				w.advance(step[1])
				w.heartbeat:Fire(1 / 60)
				t.expect(widest(w)).toBeCloseTo(step[2], 0.01)
			end
			w.advance(0.2)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)

			drawn(w, { pool })
			w.fire("BossState", { planetId = "volcanic", bossId = "lava_titan", state = "idle", health = 0, maxHealth = 0 })
			t.expect(#marks(w)).toBe(2)
			w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "cooldown", health = 0, maxHealth = 0 })
			t.expect(#w.shown()).toBe(0)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("follow the spray across a fan", function()
			local w = client()
			local fan = { shape = "fan", from = V.new(0, 7, 0), to = V.new(0, 7, -100), angle = 140, inner = 25, seconds = 1.2, height = 5 }
			drawn(w, { fan }, { landsAt = 1000 + w.now + 2, warning = 2 })
			local function spray()
				for _, p in w.shown() do
					if p.Size.Y == 5 then
						return p
					end
				end
				error("no spray")
			end
			t.expect(spray().Transparency).toBe(1)
			for _, share in { 0.1, 0.5, 0.9 } do
				w.advance(2 + 1.2 * share - (1000 + w.now - (1000 + 100)))
				w.heartbeat:Fire(1 / 60)
				local p = spray()
				t.expect(Redness.through(p) < 0.5).toBe(true)
				t.expect(AttackZones.fanShare(fan, p.CFrame.Position)).toBeCloseTo(share, 0.01)
				-- marked is only what it has not left behind
				for _, one in w.shown() do
					if one.Transparency < 1 and one ~= p then
						t.expect(AttackZones.fanShare(fan, one.CFrame.Position) >= share - 0.16).toBe(true)
					end
				end
			end
			w.advance(0.2)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)
		end)
		-- Top and bottom of what is drawn there now, above the ground, and how many parts of it can be seen.
		local function heights(w, ground)
			local low, high, seen = math.huge, -math.huge, 0
			for _, p in w.shown() do
				if p.Transparency < 1 then
					local size, cf = p.Size / 2, p.CFrame
					local half = math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z
					low, high, seen = math.min(low, cf.Position.Y - half - ground), math.max(high, cf.Position.Y + half - ground), seen + 1
				end
			end
			return low, high, seen
		end
		t.it("lie flat as a warning and stand up as high as they hurt when they land", function()
			for name, zone in ZONES do
				for _, height in { 9, AttackZones.TALL } do
					local w = client()
					local one = table.clone(zone)
					one.height = height
					drawn(w, { one })
					local _, high = heights(w, 7)
					t.expect(high < 1).toBe(true)
					w.advance(1.45)
					w.heartbeat:Fire(1 / 60)
					t.expect(select(2, heights(w, 7)) < 1).toBe(true)
					w.advance(0.1)
					w.heartbeat:Fire(1 / 60)
					local low
					low, high = heights(w, 7)
					t.expect(low).toBeCloseTo(0, 0.01)
					t.expect(high).toBeCloseTo(height, 0.01)
					w.advance(zone.seconds or 0.5)
					w.heartbeat:Fire(1 / 60)
					t.expect(#w.shown()).toBe(0)
					t.expect(#w.errors).toBe(0)
				end
			end
		end)
		t.it("are as high as they hurt while they move: the wave, the spray and the pools", function()
			local ring = { shape = "ring", center = V.new(0, 7, 0), radius = 0, maxRadius = 140, speed = 60, thickness = 10, height = 5 }
			local fan = { shape = "fan", from = V.new(0, 7, 0), to = V.new(0, 7, -100), angle = 140, inner = 25, seconds = 1.2, height = 5 }
			local pool = { shape = "pool", center = V.new(0, 7, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = 2 }
			for _, zone in { ring, fan, pool } do
				local w = client()
				drawn(w, { zone })
				t.expect(select(2, heights(w, 7)) < 1.1).toBe(true)
				w.advance(2.1)
				w.heartbeat:Fire(1 / 60)
				local low, high = heights(w, 7)
				t.expect(math.abs(low) < 0.35).toBe(true)
				t.expect(high).toBeCloseTo(zone.height, 0.01)
			end
		end)
		t.it("do not blind who stands in one that no jump clears", function()
			for _, zone in ZONES do
				local sweeps = zone.shape == "fan"
				local w = client()
				local tall = table.clone(zone)
				tall.height = AttackZones.TALL
				drawn(w, { tall })
				w.advance(1.55)
				w.heartbeat:Fire(1 / 60)
				local standing, flat, ground = 0, 0, zone.center or zone.from
				for _, p in marks(w) do
					if p.Transparency < 1 and math.max(p.Size.X, p.Size.Y) >= AttackZones.TALL and p.CFrame.Position.Y > 20 then
						standing += 1
						-- the spray is one thin wall, the others one stands in
						t.expect(p.Transparency >= if sweeps then 0.5 else 0.7).toBe(true)
						t.expect(p.Material.Name).toBe("SmoothPlastic")
					elseif p.Transparency < 1 then
						flat += 1
						t.expect(p.CFrame.Position.Y - ground.Y < 1).toBe(true)
					end
				end
				t.expect(standing > 0).toBe(true)
				if sweeps then
					local light = if zone.look == "rift" then roblox.Color3.fromRGB(206, 92, 255) else roblox.Color3.fromRGB(150, 255, 40)
					-- where the spray is now still glows on the ground
					local under = 0
					for _, p in marks(w) do
						if p.Color == light and p.Size.Y < 1 then
							under += 1
							t.expect(p.Material.Name).toBe("Neon")
							t.expect(Redness.through(p) < 0.5).toBe(true)
							t.expect(AttackZones.fanShare(tall, p.CFrame.Position)).toBeCloseTo(0.05 / zone.seconds, 0.02)
						end
					end
					t.expect(under).toBe(1)
				else -- the ground goes on being marked, and what stands is only round it
					t.expect(flat > 0).toBe(true)
					for _, p in marks(w) do
						if p.Size.Y >= AttackZones.TALL then
							t.expect(math.min(p.Size.X, p.Size.Z) <= AttackZones.RIM).toBe(true)
						end
					end
				end
			end
			-- the acid still glows on the ground, under a faint column
			local w = client()
			drawn(w, { { shape = "pool", center = V.new(0, 7, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = AttackZones.TALL } })
			w.advance(2.1)
			w.heartbeat:Fire(1 / 60)
			local _, high = heights(w, 7)
			t.expect(high).toBeCloseTo(AttackZones.TALL, 0.01)
			local glowing = 0
			for _, p in marks(w) do
				if p.Color == roblox.Color3.fromRGB(150, 255, 40) and p.Size.X < 1 then
					glowing += 1
					t.expect(Redness.through(p) <= 0.51).toBe(true)
					t.expect(p.Material.Name).toBe("Neon")
					t.expect(p.CFrame.Position.Y < 7.5).toBe(true)
				end
			end
			t.expect(glowing).toBe(1)
			w.advance(6)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)
			t.expect(#w.errors).toBe(0)
		end)
		-- Every kind of attack as it is on the server, round (0, 0), and where somebody stands in it.
		local function away(degrees, distance)
			local a = math.rad(degrees)
			return V.new(math.sin(a) * distance, 7, -math.cos(a) * distance)
		end
		local function each(count, make)
			local zones = {}
			for i = 0, count - 1 do
				zones[i + 1] = make(i)
			end
			return zones
		end
		local M, HIGH = V.new(0, 7, 0), AttackZones.TALL
		local swords = each(6, function(i)
			return { shape = "cone", from = M, to = away(60 * i, 110), angle = 32, inner = 32, height = HIGH }
		end)
		table.insert(swords, { shape = "circle", center = M, radius = 32, height = HIGH })
		-- most: of the picture; more where several marks lie over one another and where one comes by
		local ATTACKS = {
			{ kind = "ground_slam", at = { V.new(20, 7, 0), V.new(44, 7, 0) }, zones = { { shape = "circle", center = M, radius = 45, height = 9 } } },
			{ kind = "shard_volley", at = { away(0, 30) }, zones = each(3, function(i)
				return { shape = "line", from = M, to = away(-26 + 26 * i, 160), width = 12, height = HIGH }
			end) },
			{ kind = "lava_wave", most = 0.37, at = { away(0, 30) }, zones = { { shape = "ring", center = M, radius = 0, maxRadius = 140, speed = 60, thickness = 10, height = AttackZones.LOW } } },
			{ kind = "meteor_rain", most = 0.37, at = { M, V.new(12, 7, 0) }, zones = each(5, function(i)
				return { shape = "circle", center = away(140 * i, 3 * i), radius = 14, height = HIGH }
			end) },
			{ kind = "glacier_cleave", at = { away(0, 30) }, zones = { { shape = "line", from = M, to = away(0, 160), width = 20, height = HIGH } } },
			{ kind = "winter_ring", at = { away(90, 31), away(90, 45), away(90, 70) }, zones = { { shape = "donut", center = M, inner = 30, outer = 72, height = HIGH } } },
			{ kind = "white_breath", at = { away(0, 40), away(0, 100) }, warning = 2, zones = { { shape = "cone", from = M, to = away(0, 105), angle = 60, height = HIGH } } },
			{ kind = "acid_pools", at = { M }, zones = each(3, function(i)
				return { shape = "pool", center = M + V.new(36 * i, 0, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = if i == 0 then HIGH else 2 }
			end) },
			{ kind = "venom_sweep", most = 0.37, at = { away(0, 50) }, warning = 2, zones = { { shape = "fan", from = M, to = away(0, 100), angle = 140, inner = 25, seconds = 1.2, height = AttackZones.LOW } } },
			{ kind = "star_clock", at = { away(0, 40) }, zones = each(12, function(i)
				return { shape = "line", from = M, to = away(60 * i + 30 * (i // 6), 160), width = 12, after = i // 6, height = HIGH }
			end) },
			{ kind = "eclipse", at = { away(0, 50), away(45, 14) }, warning = 2.5, zones = swords },
			{ kind = "rift_breath", most = 0.37, at = { away(0, 100) }, warning = 2.5, zones = { { shape = "fan", from = M, to = away(0, 215), angle = 34, inner = 4, seconds = 1.8, height = HIGH, look = "rift" } } },
			{ kind = "coil_slam", at = { away(0, 60) }, warning = 2, zones = { { shape = "line", from = M, to = away(0, 200), width = 26, height = HIGH } } },
			{ kind = "rift_shards", at = { M }, warning = 2, zones = each(9, function(i)
				return { shape = "circle", center = away(137.5 * i, 32 * math.sqrt(i)), radius = 12, after = i / 18, height = HIGH }
			end) },
		}
		for i = 1, 2 * #ATTACKS do
			local attack, low = ATTACKS[(i + 1) // 2], i % 2 == 0
			t.it(`leave the picture to who stands in a {attack.kind}{if low then ", with low graphics" else ""}`, function()
				local w = client(if low then 1 else nil)
				local warning = attack.warning or 1.5
				drawn(w, attack.zones, { landsAt = 1000 + w.now + warning, warning = warning })
				local now, over = 0, {}
				local seen = false
				for _, at in { warning * 0.5, warning - 0.02, warning + 0.06, warning + 0.3, warning + 0.5, warning + 0.6, warning + 0.7, warning + 1.1, warning + 1.6 } do
					w.advance(at - now)
					now = at
					for _, place in attack.at do
						-- degrees up, studs behind them, studs over the ground where that is given (FightCamera)
						for _, view in { { -15, 13 }, { 10, 13 }, { 47, 5.4, 1.2 }, { -40, 13 } } do
							for _, yaw in { 0, 90, 180, 225 } do
								local turn = roblox.CFrame.Angles(0, math.rad(yaw), 0) * roblox.CFrame.Angles(math.rad(view[1]), 0, 0)
								local eye = place + V.new(0, 5.4, 0) - turn.LookVector * view[2]
								w.camera.CFrame = turn + V.new(eye.X, if view[3] then 7 + view[3] else eye.Y, eye.Z)
								w.camera.Focus = roblox.CFrame.new(place + V.new(0, 5.4, 0))
								w.heartbeat:Fire(1 / 60)
								local red = Redness.of(marks(w), w.camera.CFrame, 7)
								-- whoever looks down looks at the marked ground, and is to see that
								if red > (if view[1] < -20 then 0.5 else attack.most or 0.3) then
									table.insert(over, string.format("%.2f of it, %.2f s after the blow, %d degrees up, turned %d", red, at - warning, view[1], yaw))
								end
								seen = seen or red > 0.1
							end
						end
					end
				end
				t.expect(table.concat(over, "; ")).toBe("")
				t.expect(seen).toBe(true)
				t.expect(#w.errors).toBe(0)
			end)
		end
		t.it("show a wave that comes from behind before it is there: only what hides the player fades", function()
			local w = client()
			-- the guardian is behind the camera, the player looks away from it
			local player = V.new(0, 7, 60)
			w.camera.CFrame = roblox.CFrame.lookAt(V.new(0, 15, 47), player + V.new(0, 5, 0))
			w.camera.Focus = roblox.CFrame.new(player + V.new(0, 5, 0))
			local lands = w.now + 1.5
			drawn(w, { { shape = "ring", center = M, radius = 0, maxRadius = 140, speed = 60, thickness = 10, height = AttackZones.LOW } })
			for _, radius in { 47, 53, 58 } do
				w.advance(lands + radius / 60 - w.now)
				w.heartbeat:Fire(1 / 60)
				local strong, before = 0, 0
				for _, p in marks(w) do
					local x = math.abs(p.CFrame.Position.X)
					if p.CFrame.Position.Z > 0 and x < 4 then
						before += 1
						t.expect(Redness.through(p) > 0.8).toBe(true)
					elseif p.CFrame.Position.Z > 0 and x > 26 and x < 45 then
						strong += 1
						t.expect(Redness.through(p) < 0.1).toBe(true) -- on both sides of them, within the picture
					end
				end
				t.expect(before > 0 and strong > 4).toBe(true)
			end
		end)
		t.it("tell whether somebody stands in one that is still to land", function()
			local w = client()
			local BossFx = w.load("BossFx")
			local spot = V.new(5, 10, 0)
			local function wait(seconds)
				w.advance(seconds)
				return BossFx.isMarked(spot)
			end
			t.expect(BossFx.isMarked(spot)).toBe(false)
			drawn(w, { { shape = "circle", center = M, radius = 14, height = HIGH }, { shape = "circle", center = M, radius = 14, height = HIGH, after = 1 }, { shape = "circle", center = V.new(40, 7, 0), radius = 14, after = 3, height = HIGH } })
			t.expect(BossFx.isMarked(spot)).toBe(true)
			t.expect(BossFx.isMarked(V.new(5, 60, 0))).toBe(true) -- from above it hurts at any height
			t.expect(BossFx.isMarked(V.new(20, 10, 0))).toBe(false)
			t.expect(wait(1.4)).toBe(true)
			t.expect(wait(0.2)).toBe(true) -- the second one still comes
			t.expect(wait(1)).toBe(false)
			t.expect(BossFx.isMarked(V.new(40, 10, 0))).toBe(true)
			t.expect(wait(3)).toBe(false)
			-- a low one: not on a post, but in the middle of a jump
			drawn(w, { { shape = "line", from = V.new(0, 7, -40), to = V.new(0, 7, 40), width = 20, height = 9 } })
			t.expect(BossFx.isMarked(V.new(5, 7 + 3 + 14, 0))).toBe(true)
			t.expect(BossFx.isMarked(V.new(5, 7 + 3 + 20, 0))).toBe(false)
			w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "cooldown", health = 0, maxHealth = 0 })
			t.expect(BossFx.isMarked(spot)).toBe(false) -- over with the fight
			-- a pool where it lands, a cone, a donut; no wave, no shelter, nothing this version does not know
			for _, one in {
				{ { shape = "pool", center = M, inner = 8, outer = 14, grows = 2, stays = 4, height = 2 }, true },
				{ { shape = "pool", center = V.new(16, 7, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = 2 }, false },
				{ { shape = "donut", center = V.new(-40, 7, 0), inner = 30, outer = 72, height = HIGH }, true },
				{ { shape = "cone", from = V.new(-40, 7, 0), to = V.new(65, 7, 0), angle = 60, height = HIGH }, true },
				{ { shape = "cone", from = V.new(-40, 7, 0), to = V.new(65, 7, 0), angle = 60, height = HIGH, safe = true }, false },
				{ { shape = "ring", center = M, radius = 0, maxRadius = 140, speed = 60, thickness = 10, height = 5 }, false },
				{ { shape = "star", center = M, radius = 40, height = HIGH }, false },
				{ { shape = "line", from = M, height = HIGH }, false },
			} do
				drawn(w, { one[1] })
				t.expect(BossFx.isMarked(spot)).toBe(one[2])
				t.expect(wait(1.6)).toBe(false)
				w.advance(7)
				w.heartbeat:Fire(1 / 60)
			end
			-- the spray of a fan still comes to who is at its end
			drawn(w, { { shape = "fan", from = V.new(0, 7, 50), to = V.new(0, 7, -50), angle = 140, inner = 25, seconds = 1.2, height = HIGH } })
			t.expect(wait(1.6)).toBe(true)
			t.expect(wait(1.2)).toBe(false)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("light up a row of bites one after another", function()
			local w = client()
			local row = {}
			for i = 1, 5 do
				row[i] = { shape = "circle", center = V.new(i * 20, 7, 0), radius = 10, after = (i - 1) * 0.3 }
			end
			drawn(w, row)
			w.advance(1)
			w.heartbeat:Fire(1 / 60)
			local list = marks(w)
			t.expect(#list).toBe(5)
			for i = 2, 5 do
				t.expect(list[i].Transparency > list[i - 1].Transparency).toBe(true)
			end
			w.advance(1.2)
			w.heartbeat:Fire(1 / 60)
			t.expect(#marks(w) > 0 and #marks(w) < 5).toBe(true)
			w.advance(1)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)
		end)
		t.it("show the shadows of the swords in blue from the start, flat and steady, among the red", function()
			local w = client()
			local lit = { shape = "cone", from = V.new(0, 7, 0), to = V.new(110, 7, 0), angle = 32, inner = 32, height = AttackZones.TALL }
			local dark = { shape = "cone", from = V.new(0, 7, 0), to = V.new(40, 7, 69), angle = 24, inner = 34, height = AttackZones.TALL, safe = true }
			local function blues()
				local list = {}
				for _, p in w.shown() do
					if p.Color.B > p.Color.R then
						table.insert(list, p)
					end
				end
				return list
			end
			drawn(w, { lit, dark }, { landsAt = 1000 + w.now + 2.5, warning = 2.5 })
			t.expect(#blues() > 0 and #blues() < #w.shown()).toBe(true)
			for _, wait in { 0, 1.2, 1.35 } do -- the last: the light has landed
				w.advance(wait)
				w.heartbeat:Fire(1 / 60)
				t.expect(#blues() > 0).toBe(true)
				for _, p in blues() do
					t.expect(p.Transparency).toBeCloseTo(0.35, 0.001)
					t.expect(p.Size.X < 1).toBe(true)
				end
			end
			-- the fight ends in the middle of it
			drawn(w, { lit, dark }, { landsAt = 1000 + w.now + 2.5, warning = 2.5 })
			w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "cooldown", health = 0, maxHealth = 0 })
			t.expect(#w.shown()).toBe(0)
			drawn(w, { dark })
			w.advance(2)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)
			t.expect(#w.errors).toBe(0)
		end)
		-- What of the light edge can be seen now: does it cover every one of these places?
		local function rimmed(w, zone)
			local rims = {}
			for _, p in marks(w, true) do
				t.expect(p.Material.Name).toBe("Neon")
				t.expect(#p:GetChildren()).toBe(0) -- no light source
				local top = p.CFrame.Position.Y + p.Size.Y / 2 - 7
				t.expect(top > 0.5 and top < 0.8).toBe(true) -- flat, and over the red
				if p.Transparency <= 0.51 then
					table.insert(rims, p)
				end
			end
			local missing = 0
			for _, strip in AttackZones.outline(zone) do
				local x, z = strip.x - math.cos(strip.out) / 2, strip.z - math.sin(strip.out) / 2
				local covered = false
				for _, p in rims do
					covered = covered or over(p, x, z)
				end
				missing += if covered then 0 else 1
			end
			return missing, #rims
		end
		t.it("have a light edge from the start until they are gone", function()
			for _, zone in ZONES do
				for _, height in { 9, AttackZones.TALL } do
					local w = client()
					local one = table.clone(zone)
					one.height = height
					drawn(w, { one })
					local missing, count = rimmed(w, one)
					t.expect(missing).toBe(0)
					t.expect(count).toBe(#AttackZones.outline(one)) -- and nothing more
					w.advance(1.45)
					w.heartbeat:Fire(1 / 60)
					t.expect((rimmed(w, one))).toBe(0)
					w.advance(0.1)
					w.heartbeat:Fire(1 / 60)
					rimmed(w, one) -- still flat
					w.advance(zone.seconds or 0.5)
					w.heartbeat:Fire(1 / 60)
					t.expect(#w.shown()).toBe(0)
				end
			end
		end)
		t.it("have it in every attack of the Rift Leviathan, on the floor of the Star Arena", function()
			for kind in Leviathan.Attacks.kinds do
				for seed = 1, 4 do
					local w = client()
					local attack = Leviathan.attack(kind, Leviathan.crowd(seed, 6), seed, seed > 2)
					for _, zone in attack.zones do
						for _, field in { "from", "to", "center" } do
							zone[field] = zone[field] and zone[field] + V.new(0, 7, 0)
						end
					end
					w.fire("BossAttack", { planetId = "star_arena", bossId = "rift_leviathan", kind = kind, zones = attack.zones, landsAt = 1000 + w.now + attack.warning, warning = attack.warning })
					w.heartbeat:Fire(1 / 60)
					local wanted = 0
					for _, zone in attack.zones do
						for _, strip in AttackZones.outline(zone, attack.zones) do
							wanted += 1
							local x, z = strip.x - math.cos(strip.out) / 2, strip.z - math.sin(strip.out) / 2
							local covered = false
							for _, p in marks(w, true) do
								covered = covered or over(p, x, z)
							end
							t.expect(covered).toBe(true)
						end
					end
					t.expect(wanted > 0).toBe(true)
					t.expect(#marks(w, true)).toBe(wanted)
					t.expect(#w.shown() < 400).toBe(true)
					w.advance(attack.lasts + 1)
					w.heartbeat:Fire(1 / 60)
					t.expect(#w.shown()).toBe(0)
					t.expect(#w.errors).toBe(0)
				end
			end
		end)
		t.it("show with a light edge how far the acid and the wave will come", function()
			local w = client()
			local pool = { shape = "pool", center = V.new(0, 7, 0), inner = 8, outer = 14, grows = 2, stays = 4, height = 2 }
			local lands = { shape = "circle", center = pool.center, radius = pool.inner }
			drawn(w, { pool })
			t.expect((rimmed(w, pool))).toBe(0)
			t.expect((rimmed(w, lands))).toBe(0)
			w.advance(1.5 + 5.9)
			w.heartbeat:Fire(1 / 60)
			t.expect((rimmed(w, pool))).toBe(0) -- as long as it hurts
			t.expect(select(2, rimmed(w, pool))).toBe(#AttackZones.outline(pool)) -- without the first one
			w.advance(0.2)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)

			local wave = { shape = "ring", center = V.new(0, 7, 0), radius = 0, maxRadius = 140, speed = 60, thickness = 10, height = 5 }
			drawn(w, { wave })
			t.expect((rimmed(w, wave))).toBe(0)
			-- the wave runs right up to it, as it does on the server
			w.advance(1.5 + 149 / 60)
			w.heartbeat:Fire(1 / 60)
			t.expect((rimmed(w, wave))).toBe(0)
			for _, p in marks(w) do
				t.expect((p.CFrame.Position * V.new(1, 0, 1)).Magnitude).toBeCloseTo(149, 1.5)
			end
			w.advance(0.1)
			w.heartbeat:Fire(1 / 60)
			t.expect(#w.shown()).toBe(0)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("have no light edge where nothing hurts, and go with the fight", function()
			local w = client()
			drawn(w, { { shape = "cone", from = V.new(0, 7, 0), to = V.new(40, 7, 69), angle = 24, inner = 34, height = 34, safe = true } })
			t.expect(#marks(w, true)).toBe(0)
			drawn(w, { ZONES.fan, ZONES.circle })
			t.expect(#marks(w, true) > 0).toBe(true)
			w.fire("BossState", { planetId = "crystal", bossId = "crystal_golem", state = "cooldown", health = 0, maxHealth = 0 })
			t.expect(#w.shown()).toBe(0)
		end)
		t.it("can be told from every floor and ground, also by eyes blind to red or to green", function()
			local function numbers(c)
				return { c.R * 255, c.G * 255, c.B * 255 }
			end
			local floors, world = {}, World.build()
			for _, arena in world.tags.Arena do
				floors[arena:GetAttribute("PlanetId")] = numbers(arena.Color)
			end
			-- the discs of the Star Arena, where the Rift Leviathan's marks lie
			local discs = {}
			for _, part in world.root:FindFirstChild("star_arena"):FindFirstChild("Floor"):GetChildren() do
				if part:IsA("BasePart") and part.Material ~= roblox.Enum.Material.Neon and math.max(part.Size.Y, part.Size.Z) > 30 then
					table.insert(discs, numbers(part.Color))
				end
			end
			t.expect(#discs).toBe(4)
			for _, level in { 0, 1, 3, 10 } do -- automatic, low, the last low one, high
				local w = client(level)
				drawn(w, { ZONES.circle })
				local rim = marks(w, true)[1]
				local edge, weakest = numbers(rim.Color), rim.Transparency
				w.advance(0.75) -- the middle of the warning
				w.heartbeat:Fire(1 / 60)
				local red = marks(w)[1]
				-- with low graphics nothing may count on a glow
				t.expect(red.Material.Name).toBe(if level == 1 or level == 3 then "SmoothPlastic" else "Neon")
				local seen, least = 0, {}
				local function look(place, reds, grounds)
					seen += 1
					for kind in Eyes.kinds do
						local function check(what, ground, color, transparency)
							local apart = Eyes.apart(ground, Eyes.mix(ground, color, transparency), kind)
							if apart < 10 then
								table.insert(least, string.format("%s on %s, %s: %.1f", what, place, kind, apart))
							end
						end
						for _, ground in reds do
							check("red", ground, numbers(red.Color), Redness.through(red))
						end
						for _, ground in grounds do
							check("edge", ground, edge, weakest)
						end
					end
				end
				for planetId, looks in PlanetLooks.planets do
					local grounds = { looks.top, floors[planetId] }
					table.move(looks.patch, 1, #looks.patch, 3, grounds)
					look(planetId, { floors[planetId] }, grounds)
				end
				look("the Star Arena", discs, discs)
				t.expect(seen).toBe(6)
				t.expect(table.concat(least, "; ")).toBe("")
			end
			-- the measure itself, against published pairs
			t.expect(Eyes.apart({ 255, 255, 255 }, { 0, 0, 0 }, "normal")).toBeCloseTo(100, 0.1)
			t.expect(Eyes.apart({ 75, 80, 61 }, Eyes.mix({ 75, 80, 61 }, { 255, 70, 50 }, 0.6), "redBlind") < 10).toBe(true)
		end)
		t.it("grow stronger over the whole of a longer warning", function()
			local function strength(warning)
				local w = client()
				drawn(w, { ZONES.line }, { landsAt = 1000 + w.now + 2, warning = warning })
				w.advance(0.4)
				w.heartbeat:Fire(1 / 60)
				return w.shown()[1].Transparency
			end
			t.expect(strength(2)).toBeCloseTo(0.888, 0.005)
			t.expect(strength(nil)).toBeCloseTo(0.92, 0.005) -- from a server that does not say
		end)
	end)

	t.describe("BossFx reward window", function()
		t.it("opens about 1.5 s after the defeat", function()
			local w = start()
			w.fire("BossRewards", GOLEM)
			w.advance(1.4)
			t.expect(w.windows()).toEqual({})
			w.advance(0.3)
			t.expect(w.windows()).toEqual({ GOLEM_TITLE })
			w.close()
			t.expect(w.windows()).toEqual({})
			w.advance(20)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("shows two rewards in a row one after the other", function()
			for _, gap in { 0, 1, 5 } do
				local w = start()
				w.fire("BossRewards", GOLEM)
				w.advance(gap)
				w.fire("BossRewards", TITAN)
				w.advance(2)
				t.expect(w.windows()).toEqual({ GOLEM_TITLE })
				w.close()
				t.expect(w.windows()).toEqual({ TITAN_TITLE })
				w.close()
				t.expect(w.windows()).toEqual({})
				t.expect(#w.errors).toBe(0)
			end
		end)
		t.it("shows the second also when nobody closes the first, each for its full time", function()
			local w = start()
			w.fire("BossRewards", GOLEM)
			w.fire("BossRewards", TITAN)
			w.advance(13)
			t.expect(w.windows()).toEqual({ GOLEM_TITLE })
			w.advance(1)
			t.expect(w.windows()).toEqual({ TITAN_TITLE })
			w.advance(11)
			t.expect(w.windows()).toEqual({ TITAN_TITLE })
			w.advance(1.5)
			t.expect(w.windows()).toEqual({})
		end)
		t.it("waits its own time when the first is closed sooner, and ignores nonsense", function()
			local w = start()
			w.fire("BossRewards", GOLEM)
			w.advance(1.6)
			w.fire("BossRewards", TITAN)
			w.fire("BossRewards", "nonsense")
			w.close()
			t.expect(w.windows()).toEqual({})
			w.advance(1.6)
			t.expect(w.windows()).toEqual({ TITAN_TITLE })
			t.expect(#w.errors).toBe(0)
		end)
		t.it("waits while another window is open, and gives way to one that opens", function()
			local w = start()
			local other = w.load("Ui").window("Other", { title = "Other" })
			other.open()
			w.fire("BossRewards", GOLEM)
			w.fire("BossRewards", TITAN)
			w.advance(3)
			t.expect(w.windows()).toEqual({})
			t.expect(other.isOpen()).toBe(true)
			other.close()
			w.advance(0.6)
			t.expect(w.windows()).toEqual({ GOLEM_TITLE })
			other.open()
			w.advance(3)
			t.expect(other.isOpen()).toBe(true)
			t.expect(w.windows()).toEqual({})
			other.close()
			w.advance(0.6)
			t.expect(w.windows()).toEqual({ TITAN_TITLE })
			t.expect(#w.errors).toBe(0)
		end)
		t.it("waits while the player fights another guardian, whose guns a window would block", function()
			local w = start()
			w.fight.on = true
			w.fire("BossRewards", GOLEM)
			w.advance(30)
			t.expect(w.windows()).toEqual({})
			t.expect(w.load("Ui").anyOpen()).toBe(false)
			w.fight.on = false
			w.advance(0.6)
			t.expect(w.windows()).toEqual({ GOLEM_TITLE })
			w.fire("BossRewards", TITAN)
			w.fight.on = true -- the next one begins while the first window shows
			w.advance(1)
			w.close()
			w.advance(5)
			t.expect(w.windows()).toEqual({})
			w.fight.on = false
			w.advance(0.6)
			t.expect(w.windows()).toEqual({ TITAN_TITLE })
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)
		t.it("opens after the own guardian's defeat as before: that fight is over by then", function()
			local w = start()
			w.fight.on = true
			w.fire("BossRewards", GOLEM)
			w.advance(0.2) -- the server looks five times a second
			w.fight.on = false
			w.advance(1.5)
			t.expect(w.windows()).toEqual({ GOLEM_TITLE })
		end)
		local LOOT = { bossId = "crystal_golem", share = 0.254, coins = 5e6, material = "golem_core", wing = { wingType = "shard", mutation = "charged" } }
		for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: slots one after the other, all inside, nothing under another`, function()
				local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
				w.fire("BossRewards", LOOT)
				w.advance(1.6)
				local body = w.body()
				t.expect(body:FindFirstChild("Won1").Visible).toBe(true)
				t.expect(body:FindFirstChild("Won3").Visible).toBe(false)
				w.advance(0.4)
				t.expect(body:FindFirstChild("Won3").Visible).toBe(true)
				t.expect(body:FindFirstChild("Won1"):FindFirstChild("Amount").Text).toBe("+5M")
				t.expect(body:FindFirstChild("Won2"):FindFirstChild("Name").Text).toBe("Golem Core")
				t.expect(body:FindFirstChild("Share").Text).toBe("Your damage: 25%")
				local outer, boxes = w.box(body), {}
				local function add(gui)
					local at = w.box(gui)
					t.expect(at.x >= outer.x and at.y >= outer.y and at.x + at.w <= outer.x + outer.w and at.y + at.h <= outer.y + outer.h).toBe(true)
					for _, other in boxes do
						if at.x < other.x + other.w and other.x < at.x + at.w and at.y < other.y + other.h - 0.01 and other.y < at.y + at.h - 0.01 then
							error(`{gui.Name} is over {other.name}`, 0)
						end
					end
					at.name = gui.Name
					table.insert(boxes, at)
				end
				for i = 1, 3 do
					for _, name in { "Tile", "Amount", "Name" } do
						add(body:FindFirstChild("Won" .. i):FindFirstChild(name))
					end
				end
				add(body:FindFirstChild("Share"))
				add(body:FindFirstChild("Collect"))
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
			end)
		end
		t.it("says that a wing waits, or that it was sold, where the damage stands; the line fits everywhere", function()
			for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 960, 542, false }, { 800, 302, true }, { 640, 302, true } } do
				for _, setting in { 0.9, 1.15 } do
					for _, case in { { "waits", true, "Waiting" }, { "sold", 1.234e15, "Sold" } } do
						local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
						w.load("Ui").setUiSize(setting, true)
						local loot = table.clone(LOOT)
						loot[case[1]] = case[2]
						w.fire("BossRewards", loot)
						w.advance(2.2)
						t.expect(w.body():FindFirstChild("Won3"):FindFirstChild("Amount").Text).toBe(case[3])
						t.expect(string.find(string.lower(w.body():FindFirstChild("Share").Text), "storage is full", 1, true) ~= nil).toBe(true)
						t.expect(cutText(w, w.body())).toEqual({})
						t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
					end
				end
			end
		end)
		t.it("shows all at once with Reduced Motion, and says how to earn loot", function()
			local w = start()
			w.guiService.ReducedMotionEnabled = true
			w.fire("BossRewards", LOOT)
			w.advance(1.6)
			t.expect(w.body():FindFirstChild("Won3").Visible).toBe(true)
			w.close()
			w.fire("BossRewards", GOLEM)
			w.advance(1.6)
			t.expect(w.body():FindFirstChild("Won2")).toBeNil()
			t.expect(string.find(w.body():FindFirstChild("Share").Text, "to earn more than Coins", 1, true) ~= nil).toBe(true)
		end)
	end)

	t.describe("The guardian's bar", function()
		for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: shows name, numbers and health while a guardian is near`, function()
				local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
				local Ui = w.load("Ui")
				t.expect(w.bar().Visible).toBe(false)
				w.guardian(1840)
				t.expect(w.bar().Visible).toBe(true)
				t.expect(w.bar("BossName").Text).toBe("Crystal Golem")
				t.expect(w.bar("Amount").Text).toBe("1840/3000")
				t.expect(math.abs(w.bar("Health"):FindFirstChild("Fill").Size.X.Scale - 1840 / 3000) < 1e-6).toBe(true)
				t.expect(Ui.box("goal")).toBeNil()
				local outer, name, amount = w.box(w.bar()), w.box(w.bar("BossName")), w.box(w.bar("Amount"))
				for _, child in w.bar():GetChildren() do
					local at = w.box(child)
					t.expect(at.x >= outer.x - 0.01 and at.y >= outer.y - 0.01 and at.x + at.w <= outer.x + outer.w + 0.01 and at.y + at.h <= outer.y + outer.h + 0.01).toBe(true)
				end
				t.expect(name.x + name.w <= amount.x and name.w > 100).toBe(true)
				w.guardian(0, "idle")
				t.expect(w.bar().Visible).toBe(false)
				t.expect(Ui.box("boss")).toBeNil()
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
			end)
		end
		t.it("is empty in a fight without a guardian, and hides far from it", function()
			local w = start()
			w.load("Ui").setState({ fight = true })
			w.heartbeat:Fire(0.1)
			t.expect(w.bar().Visible).toBe(false)
			w.guardian(10, "active", roblox.Vector3.new(0, 0, 0))
			t.expect(w.bar().Visible).toBe(false)
			w.stand(0, 100, 0)
			w.heartbeat:Fire(0.1)
			t.expect(w.bar().Visible).toBe(true)
		end)
		t.it("gives its place back when the guardian goes or the player has no character", function()
			for _, how in { "guardian", "character" } do
				local w = start()
				w.guardian(12000)
				w.heartbeat:Fire(0.1)
				t.expect(w.load("Ui").box("goal")).toBeNil()
				if how == "guardian" then
					w.guardian(0, "idle")
				else
					w.player.Character = nil
				end
				w.heartbeat:Fire(0.1)
				t.expect(w.load("Ui").box("goal") ~= nil).toBe(w.load("Ui").view().kind ~= "phone")
				t.expect(w.load("Ui").box("boss")).toBeNil()
				t.expect(w.bar().Visible).toBe(false)
			end
		end)
		t.it("is drawn again for another kind of screen", function()
			local w = start()
			w.guardian(12000)
			t.expect(w.bar("Amount").Text).toBe("12K/3000")
			local before = w.box(w.bar()).h
			w.resize(1280, 662)
			t.expect(w.bar().Visible).toBe(true)
			t.expect(w.bar("Amount").Text).toBe("12K/3000")
			t.expect(w.box(w.bar()).h > before).toBe(true)
		end)
	end)
end

-- The picture of the guns' shots: where bolts start and end, how many parts they take, their colours,
-- sounds and the damage numbers.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local Guns = require("./helpers/guns")

local V = roblox.Vector3
local AHEAD = V.new(0, 0, 1)
local ORIGIN = V.new(0, 10, 0)
local WINGS = { rifle = "starter", gatling = "mechanical", scatter = "fire", lance = "shard", launcher = "void", carbine = "pathfinder" }

return function(t)
	-- the middle of all parts that show and are not balls (flashes)
	local function bolts(w)
		local list = {}
		for _, part in w.shown() do
			if part.Shape ~= roblox.Enum.PartType.Ball then
				table.insert(list, part)
			end
		end
		return list
	end

	t.describe("GunFx.shot", function()
		t.it("draws every gun with at most 3 parts a bolt, half of them on touch", function()
			for gunId, gun in GunRules.guns do
				local full, less = Guns.world(), Guns.world({ touch = true })
				for _, w in { full, less } do
					w.fx.shot(gunId, WINGS[gunId], "normal", ORIGIN, AHEAD, nil, true)
				end
				local flash = 1
				local parts, fewer = (#full.shown() - flash) / gun.pellets, (#less.shown() - flash) / gun.pellets
				t.expect(parts >= 1 and parts <= 3).toBe(true)
				t.expect(fewer).toBe(math.ceil(parts / 2))
				t.expect(less.count("Trail") + less.count("PointLight")).toBe(0)
				t.expect(#full.clock.warnings).toBe(0)
			end
		end)
		t.it("starts at the muzzle and meets the server's line where that ends", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN, V.new(2, 11, 4))
			w.wall(100)
			w.fx.shot("gatling", "mechanical", "normal", ORIGIN, AHEAD, character, true)
			local tracer = bolts(w)[1]
			t.expect((tracer.CFrame.Position - V.new(2, 11, 4)).Magnitude < 1.5).toBe(true)
			w.run(0.28)
			t.expect((tracer.CFrame.Position - V.new(0, 10, 100)).Magnitude < 12).toBe(true)
			w.run(0.05)
			t.expect(w.hits()).toBe(1)
		end)
		t.it("starts in front of the chest without a gun, or with one that is elsewhere", function()
			local w = Guns.world()
			local bare = w.fighter(1, ORIGIN)
			w.fx.shot("gatling", "mechanical", "normal", ORIGIN, AHEAD, bare, true)
			t.expect((bolts(w)[1].CFrame.Position - ORIGIN).Magnitude < 4).toBe(true)
			local far = Guns.world()
			local streamed = far.fighter(1, ORIGIN, V.new(0, 500, 0))
			far.fx.shot("gatling", "mechanical", "normal", ORIGIN, AHEAD, streamed, true)
			t.expect((bolts(far)[1].CFrame.Position - ORIGIN).Magnitude < 4).toBe(true)
		end)
		t.it("bursts at once on a wall right in front, and flies nowhere", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN, V.new(0, 10, 5))
			w.wall(2)
			w.fx.shot("rifle", "starter", "normal", ORIGIN, AHEAD, character, true)
			t.expect(#bolts(w)).toBe(0)
			w.run(0.02)
			t.expect(w.hits()).toBe(1)
		end)
		t.it("bursts on the skin of a guardian closer than half the bolt, not inside it", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN, V.new(0, 10, 4))
			w.addGuardian(V.new(0, 10, 15.3), 42, 8) -- its skin at 7.3, 3.3 from the muzzle
			w.fx.shot("lance", "shard", "normal", ORIGIN, AHEAD, character, true)
			t.expect(#bolts(w)).toBe(0)
			w.run(1 / 60)
			t.expect(w.hits()).toBe(1)
			local nearest = math.huge
			for _, part in w.shown() do
				if part.Shape == roblox.Enum.PartType.Ball then
					nearest = math.min(nearest, (part.CFrame.Position - V.new(0, 10, 7.3)).Magnitude)
				end
			end
			t.expect(nearest < 0.01).toBe(true)
		end)
		t.it("passes through characters and other figures", function()
			local w = Guns.world()
			local figure = Guns.instance("Model", "Merchant", w.workspace)
			Guns.instance("Humanoid", "Humanoid", figure)
			w.wall(30, figure)
			w.wall(60)
			w.fx.shot("lance", "shard", "normal", ORIGIN, AHEAD, nil, true)
			w.run(0.07)
			t.expect(w.hits()).toBe(0)
			w.run(0.1)
			t.expect(w.hits()).toBe(1)
		end)
		t.it("passes through the unseen part of a mineral or an Energy Crystal, and stops at the shape behind its face", function()
			local w = Guns.world()
			w.unseen(20)
			w.unseen(20.01)
			w.unseen(28, "EnergyNode")
			w.wall(60)
			w.fx.shot("lance", "shard", "normal", ORIGIN, AHEAD, nil, true)
			w.run(0.07)
			t.expect(w.hits()).toBe(0)
			w.run(0.1)
			t.expect(w.hits()).toBe(1)
			t.expect(w.fx.cast(ORIGIN, AHEAD * 100).Position.Z).toBeCloseTo(60, 1e-3)
			t.expect(w.fx.cast(ORIGIN, AHEAD * 50)).toBeNil()
		end)
		t.it("ends silently at the end of its range", function()
			local w = Guns.world()
			w.fx.shot("rifle", "starter", "normal", ORIGIN, AHEAD, nil, true)
			w.run(1.2)
			t.expect(#w.shown()).toBe(0)
			t.expect(w.hits()).toBe(0)
		end)
		t.it("stops on the guardian, wherever it has gone meanwhile", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN)
			w.addGuardian(V.new(0, 10, 100), 42, 8)
			w.wall(200)
			w.fx.shot("rifle", "starter", "normal", ORIGIN, AHEAD, character, true)
			local blade = bolts(w)[1]
			w.guardian.middle = V.new(0, 10, 80)
			w.run(0.26)
			t.expect(w.hits()).toBe(1)
			t.expect(blade.CFrame.Position.Z < 75).toBe(true)
		end)
		t.it("bursts beside the guardian where the server counts a hit, not further away", function()
			for _, case in { { aside = 24, hit = 1 }, { aside = 28, hit = 0 } } do
				local w = Guns.world()
				local character = w.fighter(1, ORIGIN)
				w.addGuardian(V.new(case.aside, 10, 60), 42, 8) -- 21 studs, and 5 of the launcher
				w.fx.shot("launcher", "void", "normal", ORIGIN, AHEAD, character, true)
				w.run(1)
				t.expect(w.hits()).toBe(case.hit)
			end
		end)
		t.it("shows no hit beside a guardian for a shot the server does not count from so near", function()
			for _, case in { { to = V.new(0, 0.3, 1), hit = 0 }, { to = V.new(-1, 0, 0.1), hit = 0 }, { to = V.new(1, 0.2, 0), hit = 1 } } do
				local w = Guns.world()
				local character = w.fighter(1, ORIGIN)
				w.addGuardian(V.new(12, 26, 0), 42, 0.1) -- its mesh is out of the way
				w.fx.shot("rifle", "starter", "normal", ORIGIN, case.to, character, true)
				w.run(1.2)
				t.expect(w.hits()).toBe(case.hit)
			end
		end)
		t.it("looks the guardian up once a step, however many bolts fly", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN)
			w.addGuardian(V.new(0, 10, 200), 42, 8)
			for _ = 1, 6 do
				w.fx.shot("scatter", "fire", "normal", ORIGIN, AHEAD, character, true)
			end
			local looks, find = 0, w.workspace.FindFirstChild
			w.workspace.FindFirstChild = function(...)
				looks += 1
				return find(...)
			end
			w.run(1 / 60)
			t.expect(looks).toBe(1)
			w.guardian.model:SetAttribute("Burst", 1) -- seen in the very next step
			w.run(1 / 60)
			t.expect(looks).toBe(2)
			w.fx.shot("scatter", "fire", "normal", ORIGIN, AHEAD, character, true)
			t.expect(looks).toBe(3)
		end)
		t.it("flies past a guardian that has just been defeated", function()
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN)
			w.addGuardian(V.new(0, 10, 60), 42, 8)
			w.fx.shot("rifle", "starter", "normal", ORIGIN, AHEAD, character, true)
			w.guardian.model:SetAttribute("Burst", 1)
			w.guardian.solid = false
			w.run(1.2)
			t.expect(w.hits()).toBe(0)
		end)
		t.it("ignores guns that do not exist and directions that are none", function()
			local w = Guns.world()
			w.fx.shot("cannon", "starter", "normal", ORIGIN, AHEAD, nil, true)
			w.fx.shot("rifle", "starter", "normal", ORIGIN, V.zero, nil, true)
			w.fx.shot("rifle", "starter", "normal", ORIGIN, V.new(0 / 0, 0, 1), nil, true)
			t.expect(#w.made).toBe(0)
			t.expect(#w.sounds).toBe(0)
		end)
	end)

	t.describe("GunFx bursts", function()
		local function carbine(change)
			local w = Guns.world()
			local character = w.fighter(1, ORIGIN)
			w.fx.shot("carbine", "pathfinder", "normal", ORIGIN, AHEAD, character, true)
			local first = #bolts(w)
			change(w, character)
			w.run(0.3)
			return w, #bolts(w) / first
		end
		t.it("fire three bolts with one sound, the later ones from where the shooter is then", function()
			local w, count = carbine(function(_, character)
				character:FindFirstChild("HumanoidRootPart").Position = V.new(30, 10, 0)
			end)
			t.expect(count).toBe(3)
			t.expect(#w.sounds).toBe(1)
			local moved = 0
			for _, part in bolts(w) do
				moved += if math.abs(part.CFrame.Position.X - 30) < 1 then 1 else 0
			end
			t.expect(moved / #bolts(w)).toBe(2 / 3)
		end)
		t.it("stop when the shooter rolls, whoever it is, and not when another one does", function()
			for _, own in { true, false } do
				local w = Guns.world()
				local character, other = w.fighter(1, ORIGIN), w.fighter(2, V.new(50, 10, 0))
				w.fx.shot("carbine", "pathfinder", "normal", ORIGIN, AHEAD, character, own)
				local one = #bolts(w)
				w.rolling = other
				w.run(0.1)
				t.expect(#bolts(w)).toBe(2 * one)
				w.rolling = character
				w.run(0.1)
				w.rolling = nil
				w.run(0.1)
				t.expect(#bolts(w)).toBe(2 * one)
				t.expect(#w.sounds).toBe(1)
			end
		end)
		t.it("stop when the shooter changes the weapon", function()
			for name, value in { GunSlot = 2, GunWing = "nebula" } do
				local _, count = carbine(function(w, character)
					w.run(0.1)
					character:SetAttribute(name, value)
				end)
				t.expect(count).toBe(2)
			end
		end)
		t.it("stop when the shooter has left the fight or is gone", function()
			local _, left = carbine(function(_, character)
				character:SetAttribute("Fighting", nil)
			end)
			local _, gone = carbine(function(_, character)
				character.Parent = nil
			end)
			t.expect(left).toBe(1)
			t.expect(gone).toBe(1)
		end)
	end)

	t.describe("GunFx pool", function()
		t.it("makes nothing new after a warm-up, and rests when nothing moves", function()
			local w = Guns.world()
			w.wall(100)
			local function fire()
				for _ = 1, 10 do
					w.fx.shot("rifle", "starter", "normal", ORIGIN, AHEAD, nil, true)
					w.fx.damage(V.new(0, 10, 100), 5, roblox.Color3.new(1, 0, 0))
					w.run(0.16)
				end
				w.run(1.5)
			end
			fire()
			local made = #w.made
			t.expect(w.heartbeat.count).toBe(0)
			t.expect(#w.shown()).toBe(0)
			fire()
			t.expect(#w.made).toBe(made)
		end)
		t.it("never has more than 120 parts; the oldest go first", function()
			local w = Guns.world()
			w.wall(130)
			local most = 0
			w.fx.shot("launcher", "void", "normal", ORIGIN, AHEAD, nil, true)
			local oldest = bolts(w)[1]
			for _ = 1, 30 do
				for gunId in GunRules.guns do
					w.fx.shot(gunId, WINGS[gunId], "normal", ORIGIN, AHEAD, nil, false)
				end
				w.run(0.05, function()
					most = math.max(most, #w.shown())
				end)
			end
			t.expect(w.count("Part")).toBe(120)
			t.expect(most <= 120 and most > 100).toBe(true)
			t.expect(oldest.Parent ~= nil).toBe(true)
			w.run(3)
			t.expect(#w.shown()).toBe(0)
			t.expect(w.heartbeat.count).toBe(0)
			t.expect(#w.clock.warnings).toBe(0)
		end)
		t.it("starts every trail anew, and puts trail and light out with the bolt", function()
			local w = Guns.world()
			local cleared = 0
			for _ = 1, 2 do
				w.fx.shot("launcher", "void", "normal", ORIGIN, AHEAD, nil, true)
				w.run(3)
			end
			for _, inst in w.made do
				if inst.ClassName == "Trail" and inst.cleared then
					cleared += inst.cleared
				end
				if inst.ClassName == "Trail" or inst.ClassName == "PointLight" then
					t.expect(inst.Enabled).toBe(false)
				end
			end
			t.expect(cleared).toBe(2)
		end)
	end)

	t.describe("GunFx impact", function()
		t.it("of the launcher is a ring as wide as it hits", function()
			for _, options in { {}, { touch = true }, { still = true } } do
				local w = Guns.world(options)
				w.wall(20)
				w.fx.shot("launcher", "void", "normal", ORIGIN, AHEAD, nil, true)
				local widest = 0
				w.run(0.7, function()
					for _, part in w.shown() do
						local off = part.CFrame.Position - V.new(0, 10, 20)
						if math.abs(part.Size.Y - 0.3) < 1e-4 and math.abs(off.Z) < 0.5 then
							widest = math.max(widest, off.Magnitude)
						end
					end
				end)
				t.expect(math.abs(widest - GunRules.guns.launcher.hitRadius) < 0.05).toBe(true)
			end
		end)
		t.it("throws no splinters under ReducedMotion", function()
			local function most(still)
				local w = Guns.world({ still = still })
				w.wall(20)
				w.fx.shot("lance", "shard", "normal", ORIGIN, AHEAD, nil, true)
				w.run(0.1)
				return #w.shown()
			end
			t.expect(most(true) < most(false)).toBe(true)
		end)
	end)

	t.describe("GunFx sounds", function()
		t.it("are the gun's own, and one of the hit", function()
			for gunId in GunRules.guns do
				local w = Guns.world()
				w.wall(30)
				w.fx.shot(gunId, WINGS[gunId], "normal", ORIGIN, AHEAD, nil, false)
				w.run(0.3)
				t.expect(w.sounds[1]).toBe("@shot_" .. gunId)
				t.expect(w.heard("@gun_hit") >= 1).toBe(true)
			end
		end)
		t.it("of the own player are apart from everybody else's, the hit too", function()
			for gunId in GunRules.guns do
				for _, near in { 1.5, 30 } do -- also right in front of a wall
					local w = Guns.world()
					w.wall(near)
					w.fx.shot(gunId, WINGS[gunId], "normal", ORIGIN, AHEAD, nil, true)
					w.run(0.5)
					t.expect(w.heard("shot_" .. gunId)).toBe(1)
					t.expect(w.heard("gun_hit") >= 1).toBe(true)
					t.expect(w.heard("@gun_hit")).toBe(0)
				end
			end
		end)
	end)

	t.describe("GunFx.colorOf", function()
		local function looks(edge)
			return { colors = function(_, mutation)
				return nil, nil, if mutation == "corrupted" then roblox.Color3.fromRGB(170, 60, 255) else edge
			end }
		end
		t.it("is the wing's edge after its mutation", function()
			local w = Guns.world({ looks = looks(roblox.Color3.fromRGB(200, 60, 20)) })
			local plain, corrupted = w.fx.colorOf("ember", "normal"), w.fx.colorOf("ember", "corrupted")
			t.expect(plain.R > plain.B).toBe(true)
			t.expect(corrupted.B > corrupted.R).toBe(true)
		end)
		t.it("never burns out to white", function()
			for _, edge in { roblox.Color3.fromRGB(190, 240, 255), roblox.Color3.new(1, 1, 1) } do
				local w = Guns.world({ looks = looks(edge) })
				local _, _, v = w.fx.colorOf("shard", "normal"):ToHSV()
				t.expect(v <= 0.801).toBe(true)
			end
			local w = Guns.world({ looks = looks(roblox.Color3.fromRGB(190, 240, 255)) })
			local _, s = w.fx.colorOf("shard", "normal"):ToHSV()
			t.expect(s >= 0.59).toBe(true)
		end)
		t.it("falls back to the rarity, and to common for no wing or an unknown one", function()
			local broken = { colors = function()
				error("no such wing")
			end }
			t.expect(Catalog.wings.starter.rarity).toBe("common")
			for _, w in { Guns.world({ looks = broken }), Guns.world() } do
				local common, seen = w.fx.colorOf("starter", "normal"), {}
				t.expect(common.B > common.R and common.B > common.G).toBe(true) -- the common steel blue
				for wingType, wing in Catalog.wings do
					local color = w.fx.colorOf(wingType, "normal")
					t.expect(color == common).toBe(wing.rarity == "common")
					seen[wing.rarity] = seen[wing.rarity] or color
					t.expect(color).toBe(seen[wing.rarity])
				end
				t.expect(seen.mythical.R > seen.mythical.G).toBe(true)
				t.expect(w.fx.colorOf("no_such_wing", nil)).toBe(common)
				t.expect(w.fx.colorOf(nil, nil)).toBe(common)
			end
		end)
	end)

	t.describe("GunFx.damage", function()
		local RED = roblox.Color3.new(1, 0, 0)
		local AT = V.new(0, 10, 50)
		-- with the pieces of the interface, which the shots do without
		local function world(options)
			local w = Guns.world(options)
			w.view = { kind = "mouse", scale = 1 }
			w.pops = 0
			w.siblings.Ui.view = function()
				return w.view
			end
			w.siblings.UiKit = {
				text = function(parent, text, props)
					local label = w.globals.Instance.new("TextLabel")
					label.Text, label.TextSize, label.light, label.Parent = text, props.size, props.light, parent
					w.globals.Instance.new("UIStroke").Parent = label
					return label
				end,
				icon = function(parent)
					local image = w.globals.Instance.new("ImageLabel")
					image.Parent = parent
					return image
				end,
				pop = function()
					w.pops += 1
				end,
			}
			-- the numbers that show, the oldest first; a large one with "!"
			function w.texts()
				local list = {}
				for _, inst in w.made do
					if inst.ClassName == "BillboardGui" and inst.Enabled then
						local root = inst:FindFirstChild("Root")
						local one, sum = root:FindFirstChild("One"), root:FindFirstChild("Sum")
						t.expect(one.Visible).toBe(not sum.Visible)
						local label = (if sum.Visible then sum else one):FindFirstChild("TextLabel")
						table.insert(list, label.Text .. if sum.Visible then "!" else "")
					end
				end
				return table.concat(list, " ")
			end
			return w
		end
		t.it("adds up hits that come fast in a large number, and starts a new one after that", function()
			local w = world()
			w.fx.damage(AT, 900, RED)
			t.expect(w.texts()).toBe("900")
			w.run(0.1)
			w.fx.damage(AT, 600, RED)
			w.fx.damage(AT, 600, RED)
			t.expect(w.texts()).toBe("2.1K!")
			t.expect(w.pops).toBe(1)
			w.run(0.3)
			w.fx.damage(AT, 7, RED)
			t.expect(w.texts()).toBe("2.1K! 7")
			w.run(0.35)
			t.expect(w.texts()).toBe("7")
			w.run(0.5)
			t.expect(w.texts()).toBe("")
			t.expect(w.heartbeat.count).toBe(0)
			-- used again, it is small again
			w.fx.damage(AT, 8, RED)
			t.expect(w.texts()).toBe("8")
			t.expect(w.count("BillboardGui")).toBe(2)
		end)
		t.it("keeps hits at two places apart and shows none for nothing", function()
			local w = world()
			w.fx.damage(AT, 5, RED)
			w.fx.damage(AT + V.new(40, 0, 0), 6, RED)
			w.fx.damage(AT, 0, RED)
			w.fx.damage(AT, 0 / 0, RED)
			t.expect(w.texts()).toBe("5 6")
		end)
		t.it("rises, but not under ReducedMotion", function()
			for _, still in { false, true } do
				local w = world({ still = still })
				w.fx.damage(AT, 5, RED)
				local gui
				for _, inst in w.made do
					gui = if inst.ClassName == "BillboardGui" then inst else gui
				end
				local before = gui.StudsOffsetWorldSpace.Y
				w.run(0.3)
				t.expect(gui.StudsOffsetWorldSpace.Y > before).toBe(not still)
			end
		end)
		t.it("is as large as the screen asks for, also when it is used again", function()
			local w = world()
			w.fx.damage(AT, 5, RED)
			local gui
			for _, inst in w.made do
				gui = if inst.ClassName == "BillboardGui" then inst else gui
			end
			local root = gui:FindFirstChild("Root")
			local one, sum = root:FindFirstChild("One"):FindFirstChild("TextLabel"), root:FindFirstChild("Sum"):FindFirstChild("TextLabel")
			t.expect({ one.TextSize, sum.TextSize, one.light, sum.light }).toEqual({ 36, 48, "number", "text" })
			w.run(1)
			w.view = { kind = "phone", scale = 1.2 }
			w.fx.damage(AT, 5, RED)
			t.expect({ one.TextSize, sum.TextSize }).toEqual({ 28, 36 })
			t.expect(root:FindFirstChildOfClass("UIScale").Scale).toBe(1.2)
			t.expect(math.abs(gui.Size.X.Offset * root.Size.X.Scale - 260) < 1).toBe(true)
		end)
		t.it("does without the interface", function()
			local w = Guns.world()
			w.fx.damage(AT, 5, RED)
			t.expect(w.count("BillboardGui")).toBe(0)
		end)
	end)
end

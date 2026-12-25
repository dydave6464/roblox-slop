-- Choosing the guardian's model (src/server/GuardianModels.luau) and bursting it apart (that block of
-- src/server/Boss.luau), run as they are.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local LeviathanRig = require("../src/shared/LeviathanRig")

local source = fs.readFile("src/server/Boss.luau")

-- The brightness and the range of each guardian's strongest light, at most.
local LIMITS = {
	crystal_golem = { 1.2, 20 }, lava_titan = { 1.4, 24 }, frost_guardian = { 1.4, 24 }, blight_hydra = { 0.7, 24 }, star_warden = { 1.4, 24 },
	rift_leviathan = { 1.2, 24 },
}

-- The strongest first.
local function lightsOf(model)
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Light") then
			table.insert(list, d)
		end
	end
	table.sort(list, function(a, b)
		return a.Brightness > b.Brightness
	end)
	return list
end

-- changed: gives the text of GuardianModels.luau, and of LeviathanModel.luau, to run instead of its own
local function load(storage, changed: ((string) -> string)?)
	local block = string.match(source, "\n(%-%- Each client lets the lights of a guardian.-)\n%-%- World helpers")
	assert(block, "Boss.luau block not found")
	local tweened, delayed = {}, {}
	local env = {
		game = {
			GetService = function(_, name)
				return if name == "ServerStorage" then storage else { Shared = { BossRig = BossRig, LeviathanRig = LeviathanRig, WorldLight = require("../src/shared/WorldLight") } }
			end,
		},
		require = function(module)
			return module
		end,
		Instance = roblox.Instance,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		TweenInfo = { new = function() end },
		TweenService = {
			Create = function(_, part, _, goal)
				table.insert(tweened, part)
				tweened.goal = goal
				return { Play = function() end }
			end,
		},
		random = {
			NextNumber = function(_, a)
				return a
			end,
		},
		task = {
			delay = function(seconds, fn)
				table.insert(delayed, { seconds = seconds, fn = fn })
			end,
		},
		workspace = {
			GetServerTimeNow = function()
				return 500
			end,
		},
	}
	setmetatable(env, { __index = getfenv() })
	local function run(chunk)
		return luau.load(luau.compile(chunk), { debugName = "guardian", environment = env })()
	end
	env.script = { Parent = { LeviathanModel = run((changed or tostring)(fs.readFile("src/server/LeviathanModel.luau"))) } }
	local guardianModel = run((changed or tostring)(fs.readFile("src/server/GuardianModels.luau"))).of
	local breakApart, markLights = run(block .. "\nreturn breakApart, markLights")
	return guardianModel, breakApart, tweened, delayed, markLights
end

local function new(class, name, parent)
	local inst = roblox.Instance.new(class)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function rigged(bossId)
	local storage = new("Folder", "ServerStorage")
	local assets = new("Folder", "StoreAssets", storage)
	local model = new("Model", bossId or "crystal_golem", assets)
	local root = new("Part", "Root", model)
	root.Anchored = true
	root.Position = roblox.Vector3.zero
	local torso = new("MeshPart", "Torso", model)
	torso.Anchored = false
	torso.CFrame = roblox.CFrame.new(0, 2, 0)
	torso.Position = roblox.Vector3.new(0, 2, 0)
	torso.Transparency = 0
	local motor = new("Motor6D", "Torso", root)
	motor.Part0, motor.Part1 = root, torso
	return storage
end

-- The hit test of Boss.luau, run on a guardian of these sizes standing at the origin. Answers a
-- function that lets a bolt pass `beside` studs beside its middle and says whether it hit.
local function shooting(sizes)
	local function cut(pattern)
		return assert(string.match(source, pattern), "not found in Boss.luau: " .. pattern)
	end
	local chunk = cut("\n(local function segmentPointDistance.-\nend)\n")
		.. "\n" .. cut("\n(local function aimedAt.-\nend)\n")
		.. "\n" .. cut("\n(local function stepProjectiles.-\nend)\n")
		.. "\nreturn stepProjectiles"
	local V3 = roblox.Vector3
	local boss = { state = "active", model = true, pos = V3.new(0, sizes.height / 2, 0), hitRadius = sizes.hitRadius }
	local hit = false
	local projectiles = {}
	local env = {
		GunRules = require("../src/shared/GunRules"),
		planets = { p = boss },
		projectiles = projectiles,
		dealDamage = function(_p, _player, amount)
			hit = true
			return amount
		end,
		countHit = function() end,
	}
	local stepProjectiles = luau.load(luau.compile(chunk), {
		debugName = "shots",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	return function(beside, hitRadius, planetId)
		hit = false
		table.insert(projectiles, {
			player = { UserId = 1 },
			planetId = planetId or "p",
			origin = V3.new(beside, boss.pos.Y, 100),
			pos = V3.new(beside, boss.pos.Y, 100),
			direction = V3.new(0, 0, -1),
			speed = 250,
			range = 200,
			hitRadius = hitRadius or 0,
			traveled = 0,
			damage = 1,
		})
		stepProjectiles(1)
		return hit, #projectiles
	end
end

return function(t)
	t.describe("guardian model", function()
		t.it("is the hand-built one, at its height, without an imported model", function()
			local guardianModel = load(new("Folder", "ServerStorage"))
			local model, sizes = guardianModel("crystal_golem")
			t.expect(model.Name).toBe("Crystal Golem")
			t.expect(sizes).toEqual({ height = 30, hitRadius = 15, rigged = false })
			t.expect(select(2, guardianModel("lava_titan"))).toEqual({ height = 40, hitRadius = 20, rigged = false })
		end)

		t.it("stands there for every guardian, also for one that has no builder yet", function()
			local guardianModel = load(new("Folder", "ServerStorage"))
			local ids = { "someone_new" }
			for id in Catalog.bosses do
				table.insert(ids, id)
			end
			for _, id in ids do
				local model, sizes = guardianModel(id)
				t.expect(model.PrimaryPart.Name).toBe("Root")
				t.expect(model:FindFirstChild("Core") ~= nil).toBe(true)
				local low, high = 0, 0
				for _, part in model:GetChildren() do
					t.expect(part.Anchored and not part.CanCollide).toBe(true)
					low, high = math.min(low, part.CFrame.Position.Y), math.max(high, part.CFrame.Position.Y)
				end
				t.expect(low > -sizes.height / 2 - 2 and high < sizes.height / 2 + 6).toBe(true)
			end
		end)

		t.it("is a clone of the imported one, 42 studs tall", function()
			local storage = rigged()
			local model, sizes = load(storage)("crystal_golem")
			t.expect(sizes).toEqual({ height = 42, hitRadius = 21, rigged = true })
			t.expect(model.PrimaryPart.Name).toBe("Root")
		end)

		t.it("is hit by a shot that passes through the body that is seen", function()
			local _, hand = load(new("Folder", "ServerStorage"))("crystal_golem")
			local _, own = load(rigged())("crystal_golem")
			-- a shot passing 18 studs beside the centre: outside the small body, inside the big one
			t.expect(shooting(hand)(18)).toBe(false)
			t.expect(shooting(own)(18)).toBe(true)
			t.expect(shooting(hand)(14)).toBe(true)
			t.expect(shooting(own)(22)).toBe(false)
		end)

		t.it("is hit by an orb that passes within 5 studs of it", function()
			local _, own = load(rigged())("crystal_golem")
			t.expect(shooting(own)(25.9, 5)).toBe(true)
			t.expect(shooting(own)(26.1, 5)).toBe(false)
		end)

		t.it("is not hit by a shot from another guardian's fight", function()
			local _, own = load(rigged())("crystal_golem")
			t.expect(shooting(own)(0, 0, "elsewhere")).toBe(false)
		end)

		t.it("takes each bolt once", function()
			local _, own = load(rigged())("crystal_golem")
			local _, left = shooting(own)(0)
			t.expect(left).toBe(0)
		end)

		t.it("leaves a rigged model's burst to the clients and hides its own parts where they are", function()
			local storage = rigged()
			local model = storage:FindFirstChild("StoreAssets"):FindFirstChild("crystal_golem")
			model.Parent = storage
			local torso = model:FindFirstChild("Torso")
			torso.Transparency = 0.25
			local light = new("PointLight", "Glow", torso)
			local _, breakApart, tweened, delayed = load(storage)
			breakApart(model, true)
			t.expect(model:GetAttribute("Burst")).toBe(500)
			t.expect(#tweened).toBe(0)
			t.expect(torso.Transparency).toBe(1)
			t.expect(torso:GetAttribute("Shown")).toBe(0.25)
			t.expect(torso.CanQuery).toBe(false)
			t.expect(torso.CanCollide).toBe(false)
			t.expect(light.Enabled).toBe(false)
			-- anchoring a part or cutting a joint would send the clients the unposed position
			t.expect(torso.Anchored).toBe(false)
			t.expect(model:FindFirstChild("Root"):FindFirstChildOfClass("Motor6D") ~= nil).toBe(true)
			-- removed as late as ever
			t.expect(#delayed).toBe(1)
			t.expect(delayed[1].seconds).toBe(2.6)
			delayed[1].fn()
			t.expect(model.Parent).toBeNil()
		end)

		t.it("lowers the lights of a guardian imported before, all by the same share, and leaves the right ones", function()
			for bossId, limit in LIMITS do
				for _, made in { { 4, 50, 2, 25 }, { limit[1], limit[2], limit[1] / 2, limit[2] / 2 } } do
					local storage = rigged(bossId)
					local torso = storage.StoreAssets[bossId].Torso
					for i = 0, 1 do
						local light = new("PointLight", "Glow" .. i, torso)
						light.Brightness, light.Range = made[1 + 2 * i], made[2 + 2 * i]
					end
					local lit = (load(storage))(bossId).Torso
					for i = 0, 1 do
						local light = lit["Glow" .. i]
						t.expect(light.Brightness).toBeCloseTo(limit[1] / (1 + i), 1e-5)
						t.expect(light.Range).toBeCloseTo(limit[2] / (1 + i), 1e-5)
					end
				end
			end
		end)

		t.it("tells the clients how strong each light is, and leaves the light alone", function()
			local model = new("Model", "Guardian")
			local light = new("PointLight", "Glow", new("Part", "Core", model))
			light.Brightness = 1.3
			local _, _, tweened, _, markLights = load(new("Folder", "ServerStorage"))
			markLights(model)
			t.expect(light:GetAttribute("FullBrightness")).toBeCloseTo(1.3, 1e-6)
			t.expect(light.Brightness).toBeCloseTo(1.3, 1e-6)
			t.expect(#tweened).toBe(0)
		end)

		t.it("dims a hand-built one that would burn the fighters beside it out to white", function()
			local glowing = "l.Brightness = brightness\n\tl.Range = range\n"
			local leviathan = "= light%[1%], light%[2%], light%[3%], false"
			-- as if its builder asked for three times the light
			local guardianModel = load(new("Folder", "ServerStorage"), function(models)
				local more, n = string.gsub(models, glowing, "l.Brightness = 3 * brightness\n\tl.Range = 3 * range\n")
				local most, m = string.gsub(more, leviathan, "= light[1], 3 * light[2], 3 * light[3], false")
				t.expect(n + m).toBe(1)
				return most
			end)
			for bossId, limit in LIMITS do
				local lights = lightsOf(guardianModel(bossId))
				t.expect(#lights).toBe(if bossId == "rift_leviathan" then 2 else 1)
				t.expect(lights[1].Brightness).toBeCloseTo(limit[1], 1e-5)
				t.expect(lights[1].Range).toBeCloseTo(limit[2], 1e-5)
			end
		end)

		t.it("gives no built or imported guardian a light above that", function()
			-- so the limit has nothing to do for them
			local guardianModel = load(new("Folder", "ServerStorage"))
			for bossId, limit in LIMITS do
				local light = lightsOf(guardianModel(bossId))[1]
				t.expect(light.Brightness).toBeCloseTo(limit[1], 1e-5)
				t.expect(light.Range).toBeCloseTo(limit[2], 1e-5)
			end
			local lights = string.match(fs.readFile("tools/import_models.py"), "\nLIGHTS = (%b{})")
			local n = 0
			for bossId, limit in LIMITS do
				for b, r in string.gmatch(string.match(lights, `"{bossId}": (%b[])`) or "", "%), ([%d%.]+), ([%d%.]+)%)") do
					n += 1
					t.expect(tonumber(b) <= limit[1] and tonumber(r) <= limit[2]).toBe(true)
				end
			end
			t.expect(n).toBe(14)
		end)

		t.it("bursts the hand-built one itself", function()
			local storage = new("Folder", "ServerStorage")
			local model = new("Model", "Crystal Golem", storage)
			local root, rock = new("Part", "Root", model), new("Part", "Part", model)
			root.Position = roblox.Vector3.zero
			rock.Position = roblox.Vector3.new(0, 5, 0)
			rock.CFrame = roblox.CFrame.new(0, 5, 0)
			local _, breakApart, tweened, delayed = load(storage)
			breakApart(model, false)
			t.expect(model:GetAttribute("Burst")).toBeNil()
			t.expect(#tweened).toBe(1)
			t.expect(tweened[1]).toBe(rock)
			t.expect(rock.CanQuery).toBe(false)
			t.expect(delayed[1].seconds).toBe(2.6)
		end)
	end)
end

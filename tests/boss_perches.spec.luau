-- Nowhere to stand in a fight is out of a guardian's reach: whoever stays on a post of its arena, or on
-- anything else one can stand on there, is hurt at least once while it goes through its attacks. The
-- guardians come from Catalog.bosses and the places from the world as it is built, so a new one is
-- checked without a word here.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local AttackZones = require("../src/shared/AttackZones")
local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local World = require("./helpers/world")

local V = roblox.Vector3
local STANDS = 3 -- the middle of a character above its feet
local EDGE = 8 -- Boss.luau: so far inside the arena's rim it stays

local function dice(seed)
	local state = seed * 7919 + 17
	local r = {}
	function r.NextNumber(_self, low, high)
		state = (state * 1103515245 + 12345) % 2147483648
		return (low or 0) + state / 2147483648 * ((high or 1) - (low or 0))
	end
	function r.NextInteger(self, low, high)
		return math.min(high, math.floor(self:NextNumber(low, high + 1)))
	end
	return r
end

local clock = 0
local kinds = luau.load(luau.compile(fs.readFile("src/server/BossAttacks.luau")), {
	debugName = "BossAttacks",
	environment = setmetatable({
		game = {
			GetService = function()
				return { Shared = { AttackZones = AttackZones, BossRig = BossRig, Catalog = Catalog } }
			end,
		},
		require = function(module)
			return module
		end,
		workspace = {
			GetServerTimeNow = function()
				return clock
			end,
		},
		Vector3 = V,
		CFrame = roblox.CFrame,
	} :: any, { __index = getfenv() }),
})().kinds

-- One attack of a guardian at `pos` on players who do not move ({ Vector3 }, their roots): the damage of
-- each, and the zones.
local function attack(kind, planet, pos, players, seed)
	local arena = planet.arena
	local targets, damage, shown, landing = {}, {}, nil, 0
	for i, at in players do
		targets[i], damage[i] = { player = i, root = { Position = at } }, 0
	end
	local function all()
		return table.clone(targets)
	end
	local p = {
		pos = pos,
		-- a new way every time: Boss turns it to the nearest player within the arena only
		facing = V.new(math.cos(seed * 2.1), 0, math.sin(seed * 2.1)),
		nextAttack = 0,
		center = V.new(arena.center.x, planet.groundY, arena.center.z),
		groundY = planet.groundY + arena.height,
		radius = arena.radius,
		pending = {},
	}
	clock = 0
	kinds[kind](p, all(), {
		announce = function(_p, _kind, zones, landsAt)
			shown, landing = zones, landsAt
		end,
		targets = all,
		living = all,
		hurt = function(_p, e, amount)
			damage[e.player] += amount
		end,
		pad = function()
			return V.new(planet.pad.pos.x, planet.pad.pos.y, planet.pad.pos.z)
		end,
		random = dice(seed),
	})
	for _, blow in p.pending do
		for step = 0, 400 do
			if blow.update(landing + step / 20) then
				break
			end
		end
	end
	return damage, shown
end

-- Everything solid that rises above the floor of the arena within the fight: { name, top (above the
-- floor), points (the feet on it: its middle and its nearest edge) }.
local function perches(region, planet)
	local arena, list = planet.arena, {}
	local floor = planet.groundY + arena.height
	for _, part in region:GetDescendants() do
		if not part:IsA("BasePart") or not part.CanCollide then
			continue
		end
		local cf, half = part.CFrame, part.Size / 2
		local function reach(axis)
			return math.abs(cf.RightVector[axis]) * half.X + math.abs(cf.UpVector[axis]) * half.Y + math.abs(cf.LookVector[axis]) * half.Z
		end
		local at = cf.Position
		local top = at.Y + reach("Y") - floor
		local rx, rz = reach("X"), reach("Z")
		local points = {}
		for _, point in {
			V.new(at.X, floor + top, at.Z),
			V.new(math.clamp(arena.center.x, at.X - rx, at.X + rx), floor + top, math.clamp(arena.center.z, at.Z - rz, at.Z + rz)),
		} do
			local flat = math.sqrt((point.X - arena.center.x) ^ 2 + (point.Z - arena.center.z) ^ 2)
			if GunRules.inZone(flat, top + STANDS, arena.radius, true) then
				table.insert(points, point)
			end
		end
		if top > 0.1 and #points > 0 then
			table.insert(list, { name = part:GetFullName(), top = top, points = points })
		end
	end
	table.sort(list, function(a, b)
		return a.top > b.top
	end)
	return list
end

-- Where a guardian can be: anywhere on its floor, wherever others have led it.
local function stands(planet)
	local arena, list = planet.arena, {}
	for _, out in { 0, 0.5, 1 } do
		for turn = 1, if out == 0 then 1 else 8 do
			local a, d = turn / 8 * 2 * math.pi, out * (arena.radius - EDGE)
			table.insert(list, V.new(arena.center.x + math.cos(a) * d, planet.groundY + arena.height + 20, arena.center.z + math.sin(a) * d))
		end
	end
	return list
end

return function(t)
	local world = World.build()

	t.describe("Perches in a fight", function()
		for id, boss in Catalog.bosses do
			local planet = Layout.planets[boss.planet]
			if not planet then
				continue
			end
			local list = perches(world.root:FindFirstChild(boss.planet), planet)

			-- "" if whoever stands alone there is hurt in every round, else where they are not
			local function safeOn(perch)
				for _, feet in perch.points do
					for _, pos in stands(planet) do
						for seed = 1, 3 do
							local total = 0
							for _, kind in boss.attacks do
								total += attack(kind, planet, pos, { feet + V.new(0, STANDS, 0) }, seed)[1]
							end
							if total == 0 then
								return `{perch.name}, {math.round(perch.top * 10) / 10} high, the guardian at {pos}`
							end
						end
					end
				end
				return ""
			end

			t.it(`the {boss.name} hurts whoever stays on a post of its arena`, function()
				local posts = 0
				for _, perch in list do
					if perch.top > GunRules.JUMP and perch.top < AttackZones.TALL then
						posts += 1
						t.expect(safeOn(perch)).toBe("")
					end
				end
				t.expect(posts >= 8).toBe(true)
			end)

			t.it(`the {boss.name} hurts whoever stays at the highest place of its fight`, function()
				t.expect(safeOn(list[1])).toBe("")
			end)

			t.it(`the {boss.name} hurts whoever stays on anything else there`, function()
				for _, perch in list do
					t.expect(safeOn(perch)).toBe("")
				end
			end)
		end
	end)
end

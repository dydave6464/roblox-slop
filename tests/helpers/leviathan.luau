-- The Rift Leviathan's attacks on a floor of its own, for the specs: the real LeviathanAttacks and BossAttacks with
-- a clock and dice of the test. The middle of the floor is the origin, or `center`.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local V = roblox.Vector3
local Helper = {}

Helper.RADIUS = 100

function Helper.dice(seed: number)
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

local clock = { now = 0 }
local shared = {}
for _, name in { "AttackZones", "BossRig", "Catalog", "LeviathanRig" } do
	shared[name] = require("../../src/shared/" .. name)
end
local function load(name: string, siblings)
	return luau.load(luau.compile(fs.readFile(`src/server/{name}.luau`)), {
		debugName = name,
		environment = setmetatable({
			game = {
				GetService = function()
					return { Shared = shared }
				end,
			},
			script = { Parent = siblings },
			require = function(module)
				return module
			end,
			workspace = {
				GetServerTimeNow = function()
					return clock.now
				end,
			},
			Vector3 = V,
			CFrame = roblox.CFrame,
		} :: any, { __index = getfenv() }),
	})()
end
Helper.Attacks = load("LeviathanAttacks", { BossAttacks = load("BossAttacks", {}) })

-- `count` players somewhere on the floor, or close together (`near`: studs round one place). Their roots' heights.
function Helper.crowd(seed: number, count: number, near: number?): { any }
	local r = Helper.dice(seed + 1000)
	local function spot(x, z, reach)
		local a, d = r:NextNumber(0, math.pi * 2), math.sqrt(r:NextNumber(0, 1)) * reach
		return V.new(x + math.cos(a) * d, 3, z + math.sin(a) * d)
	end
	local middle = spot(0, 0, 96 - (near or 0))
	local list = {}
	for i = 1, count do
		list[i] = if near then spot(middle.X, middle.Z, near) else spot(0, 0, 96)
	end
	return list
end

-- One attack on players at `places` ({ Vector3 }, their roots). Answers { zones, landsAt, warning, lasts, damage, blow };
-- blow(since) runs it, for the players where `places` has them then, and answers whether it is over.
function Helper.attack(kind: string, places: { any }, seed: number, angry: boolean?)
	clock.now = 0
	local shown: any = { damage = {} }
	local function all()
		local list = {}
		for i, at in places do
			list[i] = { player = i, root = { Position = at } }
		end
		return list
	end
	local p = { center = V.zero, far = V.new(0, 0, 1), groundY = 0, radius = Helper.RADIUS, pos = V.new(0, 0, 104), pending = {}, angry = angry == true, planetId = "star_arena" }
	shown.lasts = Helper.Attacks.kinds[kind](p, all(), {
		announce = function(_p, name, zones, landsAt, warning)
			shown.kind, shown.zones, shown.landsAt, shown.warning = name, zones, landsAt, warning
		end,
		targets = all,
		living = all,
		hurt = function(_p, e, amount)
			shown.damage[e.player] = (shown.damage[e.player] or 0) + amount
		end,
		random = Helper.dice(seed),
	})
	assert(#p.pending == 1, "one blow for each attack")
	function shown.blow(since: number): boolean
		clock.now = shown.landsAt + since
		return p.pending[1].update(clock.now)
	end
	return shown
end

return Helper

-- No light of the world is so bright that white clothes burn out beside it: everything World.start builds,
-- every find, the Nomad's ship, meteors, and whatever sets a brightness by itself.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Layout = require("../src/shared/Layout")
local World = require("./helpers/world")
local WorldLight = require("../src/shared/WorldLight")

-- They keep a brightness of their own: the guardians (far larger than a player; WorldLight.limitGuardian, checked in
-- boss_model.spec), the sun, and what players wear and shoot (of a pickaxe
-- only the ribbon of a swing, which lights nothing; its lights are the server's, within the limit).
local OWN = { "Boss", "GuardianModels", "LeviathanModel", "World", "WorldLight", "BossBurst", "GunFx", "GunVisuals", "PickaxeFx", "WingAuras", "WingVisuals" }

local STANDS = 4 -- where the light on a player is measured, above what they stand on

local REACH = 60 -- studs: no light reaches farther
local STEP = 4 -- studs between the places on the ground that are looked at

-- The first place on a planet where its lights { x, y, z, brightness, range } are too much together, or nil. Looked at are
-- `points` and the ground every STEP studs, at groundAt(x, z) and at the height of the heartland, which is also in the
-- halls inside a hill. Only lights whose range reaches into the square of a place count there; a place in a square
-- without any is dark, so a wide land costs no more than its lights.
local function tooBright(P, lights, points, groundAt): string?
	local squares = {}
	local function squareOf(x: number, z: number): string
		return `{x // REACH}:{z // REACH}`
	end
	for _, l in lights do
		for x = (l[1] - l[5]) // REACH, (l[1] + l[5]) // REACH do
			for z = (l[3] - l[5]) // REACH, (l[3] + l[5]) // REACH do
				local key = `{x}:{z}`
				squares[key] = squares[key] or { x = x * REACH, z = z * REACH, lights = {} }
				table.insert(squares[key].lights, l)
			end
		end
	end
	local function look(near, x: number, y: number, z: number): string?
		local sum = 0
		for _, l in near do
			local away = math.sqrt((l[1] - x) ^ 2 + (l[2] - y) ^ 2 + (l[3] - z) ^ 2)
			if away < l[5] then
				sum += l[4] * (1 - away / l[5]) ^ 2
			end
		end
		return if sum > WorldLight.MAX_TOGETHER then string.format("%.2f at %.0f, %.0f, %.0f", sum, x - P.center.x, y - P.groundY, z - P.center.z) else nil
	end
	for _, p in points do
		local square = squares[squareOf(p[1], p[3])]
		local problem = square and look(square.lights, p[1], p[2], p[3])
		if problem then
			return problem
		end
	end
	local x0, z0, reach = P.center.x - P.landRadius, P.center.z - P.landRadius, 2 * P.landRadius
	for _, square in squares do
		-- the same places as ever: every STEP studs from the corner of the planet
		for x = x0 + math.max(0, math.ceil((square.x - x0) / STEP)) * STEP, math.min(square.x + REACH - 0.001, x0 + reach), STEP do
			for z = z0 + math.max(0, math.ceil((square.z - z0) / STEP)) * STEP, math.min(square.z + REACH - 0.001, z0 + reach), STEP do
				local ground = groundAt(x, z)
				local problem = look(square.lights, x, P.groundY + STANDS, z) or (ground and look(square.lights, x, ground + STANDS, z))
				if problem then
					return problem
				end
			end
		end
	end
	return nil
end

return function(t)
	local world = World.build()

	t.describe("Lights of the world", function()
		t.it("stay under the one limit, everywhere in the world", function()
			local count, tooBright = 0, {}
			for _, d in world.root:GetDescendants() do
				if d:IsA("Light") then
					count += 1
					if d.Brightness > WorldLight.MAX + 1e-6 then
						table.insert(tooBright, `{d.Parent:GetFullName()} {d.Brightness}`)
					end
				end
			end
			t.expect(table.concat(tooBright, "\n")).toBe("")
			t.expect(count > 300).toBe(true)
		end)

		t.it("do not burn a player out together, wherever one can stand on a planet", function()
			for id, P in Layout.planets do
				local lights, points = {}, {}
				for _, d in world.root:FindFirstChild(id):GetDescendants() do
					if d:IsA("Light") then
						local at = if d.Parent:IsA("Attachment") then (d.Parent.Parent.CFrame * d.Parent.CFrame).Position else d.Parent.CFrame.Position
						table.insert(lights, { at.X, at.Y, at.Z, d.Brightness, math.min(d.Range, REACH) })
					elseif d:IsA("BasePart") and d.CanCollide then
						-- on top of it: its middle, and halfway to each side
						local cf, half = d.CFrame, d.Size / 2
						local function reach(axis)
							return math.abs(cf.RightVector[axis]) * half.X + math.abs(cf.UpVector[axis]) * half.Y + math.abs(cf.LookVector[axis]) * half.Z
						end
						local at, top = cf.Position, cf.Position.Y + reach("Y")
						if top > P.groundY + 1 then
							for _, side in { { 0, 0 }, { 0.5, 0 }, { -0.5, 0 }, { 0, 0.5 }, { 0, -0.5 } } do
								table.insert(points, { at.X + side[1] * reach("X"), top + STANDS, at.Z + side[2] * reach("Z") })
							end
						end
					end
				end
				local problem = tooBright(P, lights, points, function(wx, wz)
					return if Layout.onLand(id, wx, wz) then Layout.groundHeight(id, wx, wz) else nil
				end)
				if problem then
					error(`{id}: {problem}`, 0)
				end
			end
		end)

		t.it("would be found if they were too bright: anywhere, also where only a few places are lit", function()
			local P = { center = { x = 4600, z = -70 }, groundY = 500, landRadius = 1500 }
			local function flat()
				return 500
			end
			for _, at in { { 0, 0 }, { -1490, 3 }, { 1111, -957 }, { 59.9, 60.1 } } do
				local x, z = P.center.x + at[1], P.center.z + at[2]
				local function pair(brightness)
					return { { x, 505, z, brightness, REACH }, { x + 3, 505, z + 3, brightness, 20 } }
				end
				t.expect(tooBright(P, pair(WorldLight.MAX_TOGETHER * 0.75), {}, flat) ~= nil).toBe(true)
				t.expect(tooBright(P, pair(WorldLight.MAX_TOGETHER * 0.4), {}, flat)).toBeNil()
				-- one far above the ground, where only a part's top is near it
				local high = { { x, 700, z, WorldLight.MAX_TOGETHER * 1.2, 30 } }
				t.expect(tooBright(P, high, {}, flat)).toBeNil()
				t.expect(tooBright(P, high, { { x, 701, z } }, flat) ~= nil).toBe(true)
			end
		end)

		t.it("are lowered in every imported model that is placed", function()
			local store = world.storage:FindFirstChild("StoreAssets") or roblox.Instance.new("Folder")
			store.Name = "StoreAssets"
			store.Parent = world.storage
			local thing = roblox.Instance.new("Part")
			thing.Name = "bright_thing"
			thing.Parent = store
			for _, brightness in { 5, 0.3 } do
				local light = roblox.Instance.new("PointLight")
				light.Brightness = brightness
				light.Parent = thing
			end
			local placed = world.load("WorldParts").place(roblox.Instance.new("Folder"), roblox.CFrame.new(1, 2, 3), "bright_thing")
			local found = {}
			for _, d in placed:GetDescendants() do
				if d:IsA("Light") then
					table.insert(found, math.round(d.Brightness * 100) / 100)
				end
			end
			table.sort(found)
			t.expect(found).toEqual({ 0.3, 0.8 })
			store:Destroy()
		end)

		t.it("keep the value chosen from pictures, or less", function()
			t.expect(WorldLight.MAX <= 0.8).toBe(true)
			t.expect(WorldLight.of(4)).toBe(WorldLight.MAX)
			t.expect(WorldLight.of(0.6)).toBe(0.6)
		end)

		t.it("are never set past the limit by a script of their own", function()
			for _, folder in { "src/server", "src/client", "src/shared" } do
				for _, file in fs.readDir(folder) do
					local name = string.match(file, "^(%w+)%.")
					if table.find(OWN, name or "") then
						continue
					end
					for line in string.gmatch(fs.readFile(`{folder}/{file}`), "[^\n]+") do
						local value = string.match(line, "Brightness\"?%s*[=,]%s*([^,}]+)")
						if value then
							local fixed = tonumber(string.match(value, "^[%d%.]+"))
							local fine = string.find(value, "WorldLight", 1, true) or (fixed and fixed <= WorldLight.MAX)
							t.expect(`{file}: {if fine then "fine" else line}`).toBe(`{file}: fine`)
						end
					end
				end
			end
		end)
	end)
end

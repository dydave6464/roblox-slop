-- FlightController with Lune's datatypes and a fake character: floating, cruise and boost.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local FirstFlight = require("../src/shared/FirstFlight")
local FlightRules = require("../src/shared/FlightRules")
local FlockRules = require("../src/shared/FlockRules")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local stamped = require("./helpers/stamped")

local V, CF = roblox.Vector3, roblox.CFrame
local DT = 1 / 60
local OPEN = V.new(0, 600, 1800) -- no land pulls there
local STATION = V.new(0, 510, 0)

local function signal()
	local s = { handlers = {} }
	function s.Connect(_self, f)
		local connection = {}
		s.handlers[connection] = f
		function connection.Disconnect()
			s.handlers[connection] = nil
		end
		return connection
	end
	function s.Fire(...)
		for _, f in table.clone(s.handlers) do
			f(...)
		end
	end
	return s
end

-- What a ray meets in the world of `s`: rock, or the ground of s.floor.
local function cast(s, from, ray, instance)
	local function solid(at): boolean
		if s.solid then
			return s.solid(at.X, at.Y, at.Z)
		end
		local floor = s.floorAt(at.X, at.Z)
		return floor ~= nil and at.Y < floor
	end
	local length = ray.Magnitude
	local way = ray / length
	if solid(from) then
		return nil -- a ray does not meet the rock it starts in
	end
	for d = 0.5, length + 0.5, 0.5 do
		local far = math.min(d, length)
		if solid(from + way * far) then
			local near = far - 0.5
			for _ = 1, 5 do
				local mid = (near + far) / 2
				if solid(from + way * mid) then
					far = mid
				else
					near = mid
				end
			end
			local at = from + way * far
			local function top(x: number, z: number): number -- of the ground beside it
				local y = at.Y + 1.5
				while y > at.Y - 1.5 and not solid(V.new(x, y, z)) do
					y -= 0.1
				end
				return y
			end
			local normal = V.new(top(at.X - 0.5, at.Z) - top(at.X + 0.5, at.Z), 1, top(at.X, at.Z - 0.5) - top(at.X, at.Z + 0.5)).Unit
			return { Instance = instance, Distance = far, Position = at, Normal = normal }
		end
	end
	return nil
end

-- Where a character gets that wants to go `by` from `from`, and whether it met something: up a slope, else along the wall.
local BODY = {}
for _, y in { -2.9, -1, 2 } do
	for _, at in { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		table.insert(BODY, V.new(at[1], y, at[2]))
	end
end
local function slide(s, from, by)
	local function free(at): boolean
		for _, part in BODY do
			local p = at + part
			if s.solid(p.X, p.Y, p.Z) then
				return false
			end
		end
		return true
	end
	if free(from + by) then
		return from + by, false
	end
	local flat = V.new(by.X, 0, by.Z)
	local rise = V.new(0, flat.Magnitude, 0)
	for _, other in { flat, flat + rise * 0.5, flat + rise, flat - rise * 0.5, flat - rise, V.new(by.X, 0, 0), V.new(0, 0, by.Z), V.new(0, by.Y, 0) } do
		if free(from + other) then
			return from + other, true
		end
	end
	return from, true
end

local function setup(position, touch)
	local s = { now = 0, floor = nil, keys = {}, notes = {}, ui = {}, profile = { unlocked = {} } }
	-- s.solid(x, y, z), if given, is a world with walls and roofs, in place of the floor: rays go any way in it, and a body
	-- that flies against rock slides along it (s.touched counts the frames)
	-- the floor's height: s.floor is a number, or a function of the place for sloping ground
	function s.floorAt(x, z)
		return if type(s.floor) == "function" then s.floor(x, z) else s.floor
	end
	local objects = {}
	local function newInstance(class)
		local inst = { ClassName = class }
		function inst.Destroy()
			objects[class] = nil
		end
		objects[class] = inst
		return inst
	end
	local hrp = {
		Position = position,
		CFrame = CF.new(position),
		Size = V.new(2, 2, 1),
		AssemblyLinearVelocity = V.zero,
		AssemblyMass = 10,
		IsA = function()
			return true
		end,
	}
	local humanoid = { Health = 100, HipHeight = 2, MoveDirection = V.zero, PlatformStand = false, FloorMaterial = roblox.Enum.Material.Air, RigType = roblox.Enum.HumanoidRigType.R15, Died = signal() }
	function humanoid.ChangeState() end
	local character = {}
	function character.FindFirstChild()
		return hrp
	end
	function character.FindFirstChildOfClass()
		return humanoid
	end
	local player = { Character = character, CharacterAdded = signal(), CharacterRemoving = signal() }
	local heartbeat, inputBegan, boostEvent = signal(), signal(), signal()
	local buttons = {}
	local input = { InputBegan = inputBegan, InputEnded = signal(), TouchEnabled = touch == true, GamepadEnabled = false }
	function input.GetFocusedTextBox() end
	function input.IsKeyDown(_self, key)
		return s.keys[key] == true
	end
	local shared = {
		Rules = {
			findWing = function()
				return s.wing
			end,
			wingStats = function(wing)
				return wing
			end,
		},
		FlightRules = FlightRules,
		FlockRules = FlockRules,
		Layout = Layout,
		GunRules = GunRules,
	}
	shared.WaitForChild = function(_self, name)
		return shared[name]
	end
	local loop = { start = function() end, stop = function() end }
	local services = {
		GuiService = { ReducedMotionEnabled = false },
		Players = {
			LocalPlayer = player,
			GetPlayers = function()
				s.lists = (s.lists or 0) + 1
				return { player, s.passer }
			end,
			GetPlayerFromCharacter = function(_self, model)
				return if s.passer and model == s.passer.Character then s.passer else nil
			end,
		},
		ReplicatedStorage = {
			WaitForChild = function()
				return shared
			end,
		},
		RunService = { Heartbeat = heartbeat },
		UserInputService = input,
	}
	local siblings = {
		Ui = {
			notify = function(text)
				table.insert(s.notes, { text = text, at = s.now })
			end,
			setState = function(part)
				for key, value in part do
					s.ui[key] = value
				end
			end,
			hudButton = function(id, text, onClick)
				buttons[id] = { Text = text, click = onClick, InputBegan = signal(), InputEnded = signal() }
				buttons[id].SetAttribute = function(self, key, value)
					self[key] = value
				end
				return buttons[id]
			end,
		},
		State = {
			onChange = function(f)
				s.changed = f
			end,
			get = function()
				return s.profile
			end,
		},
		Sounds = {
			loop = function()
				return loop
			end,
		},
		Remotes = {
			event = function()
				return { OnClientEvent = boostEvent }
			end,
		},
	}
	local ground = {
		FindFirstAncestorOfClass = function() end,
	}
	local environment = {
		game = {
			GetService = function(_self, name)
				return services[name]
			end,
		},
		script = { Parent = siblings },
		require = function(module)
			return module
		end,
		workspace = {
			Gravity = 196.2,
			CurrentCamera = { CFrame = CF.lookAt(V.zero, V.new(1, 0, 0)) },
			Terrain = {},
			Raycast = function(_self, origin, down, params)
				if s.solid or down.X ~= 0 or down.Z ~= 0 then
					return cast(s, origin, down, ground)
				end
				if s.ghost and not params.RespectCanCollide then
					return { Instance = ground } -- a part without collision right below
				end
				-- another player whose head is at s.passer.top
				local passer = s.passer
				if passer and origin.Y + down.Y <= passer.top and not table.find(params.FilterDescendantsInstances, passer.Character) then
					return { Instance = passer.Character.leg }
				end
				local floor = s.floorAt(origin.X, origin.Z)
				if not floor or origin.Y + down.Y > floor then
					return nil
				end
				local slopeX, slopeZ = s.floorAt(origin.X + 0.5, origin.Z) - s.floorAt(origin.X - 0.5, origin.Z), s.floorAt(origin.X, origin.Z + 0.5) - s.floorAt(origin.X, origin.Z - 0.5)
				return { Instance = ground, Distance = origin.Y - floor, Normal = V.new(-slopeX, 1, -slopeZ).Unit }
			end,
		},
		os = {
			clock = function()
				return s.now
			end,
		},
		Vector3 = V,
		CFrame = CF,
		Enum = roblox.Enum,
		Instance = { new = newInstance },
		RaycastParams = {
			new = function()
				return {}
			end,
		},
	}
	local source = fs.readFile("src/client/FlightController.luau")
	local controller = luau.load(luau.compile(source), { environment = environment, debugName = "FlightController" })()
	controller.start()

	-- Runs frames; the character moves as its LinearVelocity says, or falls until its feet, 3 studs
	-- below its middle, stand on the floor. A frame flies what the frame before it commanded.
	local grounded = false
	function s.run(seconds, frame)
		local DT = frame or DT
		for _ = 1, math.floor(seconds / DT + 0.5) do
			s.now += DT
			local floor = s.floorAt(hrp.Position.X, hrp.Position.Z)
			local velocity = objects.LinearVelocity
			if velocity then
				hrp.AssemblyLinearVelocity = velocity.VectorVelocity + (s.push or V.zero)
				s.push = nil
			elseif not (floor and hrp.Position.Y - 3 <= floor) then
				hrp.AssemblyLinearVelocity -= V.new(0, 196.2 * DT, 0)
			end
			if s.solid then
				local free, touched = slide(s, hrp.Position, hrp.AssemblyLinearVelocity * DT)
				hrp.Position = free
				s.touched = (s.touched or 0) + (if touched then 1 else 0)
			else
				hrp.Position += hrp.AssemblyLinearVelocity * DT
			end
			floor = s.floorAt(hrp.Position.X, hrp.Position.Z)
			if floor and velocity and hrp.Position.Y - 3 < floor then
				hrp.Position = V.new(hrp.Position.X, floor + 3, hrp.Position.Z) -- solid ground: a flight slides along it
				s.touched = (s.touched or 0) + 1
			end
			if floor and not velocity and hrp.Position.Y - 3 <= floor then
				hrp.Position = V.new(hrp.Position.X, floor + 3, hrp.Position.Z)
				hrp.AssemblyLinearVelocity = V.zero
				humanoid.FloorMaterial = roblox.Enum.Material.Metal
				grounded = true
			elseif grounded then
				humanoid.FloorMaterial = roblox.Enum.Material.Air
				grounded = false
			end
			hrp.CFrame = CF.new(hrp.Position)
			heartbeat.Fire(DT)
			if s.afterFrame then
				s.afterFrame()
			end
		end
	end
	function s.setSpeed(speed)
		s.wing = { speed = speed }
		s.changed(s.profile)
	end
	function s.press(key)
		inputBegan.Fire({ KeyCode = key }, false)
	end
	s.controller, s.hrp, s.humanoid, s.buttons, s.objects = controller, hrp, humanoid, buttons, objects
	s.boost = boostEvent.Fire
	s.camera = environment.workspace.CurrentCamera
	s.player = player
	return s
end

local Key = roblox.Enum.KeyCode

return function(t)
	t.describe("Turning on arrival", function()
		t.it("goes on at the same speed in the new direction", function()
			local s = setup(OPEN)
			s.press(Key.F)
			s.keys[Key.W] = true
			s.run(2)
			local before = s.objects.LinearVelocity.VectorVelocity
			t.expect(before.X > 50).toBe(true)
			-- TravelView turns the camera in the same moment
			s.camera.CFrame = CF.lookAt(V.zero, V.new(0, 0, 1))
			s.controller.face(V.new(0, 0, 1))
			s.run(DT)
			local after = s.objects.LinearVelocity.VectorVelocity
			t.expect(math.abs(after.X) < 0.01).toBe(true)
			t.expect(after.Z >= before.X - 0.5).toBe(true)
		end)

		t.it("changes nothing for somebody who walks", function()
			local s = setup(STATION)
			s.controller.face(V.new(0, 0, 1))
			t.expect(s.objects.LinearVelocity).toBeNil()
			s.press(Key.F)
			t.expect(s.objects.LinearVelocity.VectorVelocity.Magnitude).toBe(0)
		end)
	end)

	t.describe("Falling off a hidden place", function()
		local HIDDEN = { "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence" }
		-- stands at the edge of the place, `beside` studs further out than its radius
		local function stand(id, beside)
			local place = Layout.places[id]
			local at = V.new(place.center.x + place.radius + (beside or 0), place.center.y, place.center.z)
			local s = setup(at)
			s.floor = at.Y - 3
			s.run(0.5)
			t.expect(s.controller.isFloating()).toBe(false)
			return s, at
		end

		t.it("floats 20 to 30 studs below the last ground, and flies on from there", function()
			for _, id in HIDDEN do
				local s, at = stand(id)
				s.floor = nil
				s.run(0.4)
				t.expect(s.controller.isFloating()).toBe(false) -- a real fall first
				s.run(20)
				t.expect(s.controller.isFloating()).toBe(true)
				local fallen = at.Y - s.hrp.Position.Y
				t.expect(fallen > 20 and fallen < 30).toBe(true)
				s.press(Key.F)
				s.keys[Key.Space] = true
				s.run(2)
				t.expect(s.controller.isFlying()).toBe(true)
				t.expect(s.hrp.Position.Y > at.Y).toBe(true)
			end
		end)

		t.it("falls onto any ground below, however deep: rooms and lower wrecks", function()
			for _, depth in { 10, 40, 150, 300 } do
				local s, at = stand("wingfall_graveyard", -100)
				s.floor = at.Y - 3 - depth
				for _ = 1, 300 do
					s.run(DT)
					t.expect(s.controller.isFloating()).toBe(false)
				end
				t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
				-- the next edge counts from this ground
				s.floor = nil
				s.run(0.3)
				t.expect(s.controller.isFloating()).toBe(false)
				s.run(1)
				t.expect(s.controller.isFloating()).toBe(true)
			end
		end)

		t.it("brings a floating player down when ground appears below", function()
			local s = stand("wingfall_graveyard")
			s.floor = nil
			s.run(3)
			t.expect(s.controller.isFloating()).toBe(true)
			s.floor = s.hrp.Position.Y - 100
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(false)
			s.run(5)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
		end)

		t.it("does not bounce between floating and falling at the rim of a wreck", function()
			-- a lower wreck 200 studs down begins at the rim; the player comes over it, or shakes across it
			for _, shake in { 0, 0.05, 1 } do
				for _, off in { -0.5, -0.01, 0, 0.01, 0.5 } do
					local s, at = stand("wingfall_graveyard")
					local rim, wreck, frame = at.X, at.Y - 200, 0
					local changes, last, lowest = 0, false, math.huge
					local function look()
						frame += 1
						local x = rim + off + (if frame % 2 == 0 then shake else -shake)
						s.hrp.Position = V.new(x, s.hrp.Position.Y, at.Z)
						s.floor = if x < rim then wreck else nil
						local now = s.controller.isFloating()
						changes += if now ~= last then 1 else 0
						last = now
						t.expect(s.hrp.Position.Y <= lowest + 1.1).toBe(true) -- never up again, but for the hover
						lowest = math.min(lowest, s.hrp.Position.Y)
					end
					s.floor = nil
					s.afterFrame = look
					s.run(20)
					if shake == 0 then
						t.expect(changes <= 1).toBe(true)
					else
						-- at worst one stop for each 25 studs down to the wreck
						t.expect(changes <= 2 * 200 / FlightRules.FALL).toBe(true)
					end
					-- and it is over: on the wreck or afloat
					local settled = changes
					s.run(10)
					t.expect(changes).toBe(settled)
				end
			end
		end)

		t.it("does not take a jump for a fall", function()
			local s, at = stand("hollow_moon")
			for _ = 1, 5 do
				s.hrp.Position = at + V.new(0, 0.5, 0)
				s.hrp.AssemblyLinearVelocity = V.new(0, 50, 0)
				for _ = 1, 60 do
					s.run(DT)
					t.expect(s.controller.isFloating()).toBe(false)
				end
			end
		end)

		t.it("floats at once when the flight ends there with nothing below, and lands where there is", function()
			local s, at = stand("long_silence")
			s.press(Key.F)
			s.floor = nil
			s.press(Key.F)
			t.expect(s.controller.isFloating()).toBe(true)
			s.press(Key.F)
			s.hrp.Position = at + V.new(0, 100, 0)
			s.floor = at.Y - 3
			s.press(Key.F)
			t.expect(s.controller.isFloating()).toBe(false)
			s.run(3)
			t.expect(s.hrp.Position.Y).toBeCloseTo(at.Y, 1e-3)
		end)

		t.it("stays a fall at the station and at the planets", function()
			for _, at in { V.new(215, 500, 0), V.new(Layout.places.crystal.center.x + 260, 500, 0) } do
				local s = setup(at)
				s.floor = at.Y - 3
				s.run(0.5)
				s.floor = nil
				s.run(3)
				t.expect(s.controller.isFloating()).toBe(false)
				t.expect(s.hrp.Position.Y < 0).toBe(true)
			end
		end)
	end)

	t.describe("Floating", function()
		t.it("keeps a player who stops flying in open space in place", function()
			local s = setup(OPEN)
			s.press(Key.F)
			s.keys[Key.W] = true
			s.run(2)
			t.expect(s.controller.isFlying()).toBe(true)
			s.keys[Key.W] = false
			local at = s.hrp.Position
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(false)
			t.expect(s.controller.isFloating()).toBe(true)
			t.expect(s.humanoid.PlatformStand).toBe(true)
			s.run(10)
			t.expect((s.hrp.Position - at).Magnitude < 1.1).toBe(true)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.controller.isFloating()).toBe(false)
		end)

		t.it("falls near a place, as before", function()
			local s = setup(STATION)
			s.press(Key.F)
			s.press(Key.F)
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(false)
			t.expect(s.hrp.Position.Y < 450).toBe(true)
		end)

		t.it("catches a player who comes back in open space, and lets go when moved to a place", function()
			local s = setup(STATION)
			s.floor = 507
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(false)
			s.floor = nil
			s.hrp.Position = OPEN
			s.run(5)
			t.expect(s.controller.isFloating()).toBe(true)
			t.expect((s.hrp.Position - OPEN).Magnitude < 1.1).toBe(true)
			s.hrp.Position = STATION
			s.floor = 500
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.objects.LinearVelocity).toBeNil()
		end)

		t.it("stands on a rock in open space instead of floating", function()
			local s = setup(OPEN)
			s.floor = OPEN.Y - 3
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.controller.isOverOpenSpace()).toBe(false)
		end)

		t.it("ends on solid ground right under the feet, and the player stands", function()
			local s = setup(OPEN)
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(true)
			-- put on the deck of a ship that has appeared: the feet are a stud above it
			s.hrp.Position = OPEN + V.new(40, 0, 0)
			s.floor = OPEN.Y - 4
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(false)
			t.expect(s.objects.LinearVelocity).toBeNil()
			for _ = 1, 300 do
				s.run(DT)
				t.expect(s.controller.isFloating()).toBe(false)
			end
			t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
			t.expect(s.humanoid.FloorMaterial).toBe(roblox.Enum.Material.Metal)
			-- the ship leaves: afloat again
			s.floor = nil
			s.run(0.5)
			t.expect(s.controller.isFloating()).toBe(true)
		end)

		t.it("lets an R6 avatar stand up from up to 3 studs too", function()
			for _, above in { 1, 2.9 } do
				local s = setup(OPEN)
				-- no hip height: its legs are 2 studs of their own
				s.humanoid.RigType, s.humanoid.HipHeight = roblox.Enum.HumanoidRigType.R6, 0
				s.run(1)
				s.hrp.Position = OPEN
				s.floor = OPEN.Y - 3 - above
				s.run(0.5)
				t.expect(s.controller.isFloating()).toBe(false)
				t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
			end
		end)

		t.it("is not ended by another player passing below", function()
			local s = setup(OPEN)
			s.run(1)
			local y = s.hrp.Position.Y
			local character = {}
			character.leg = {
				FindFirstAncestorOfClass = function()
					return character
				end,
			}
			s.passer = { Character = character, top = y - 4 }
			for _ = 1, 600 do
				s.run(DT)
				t.expect(s.controller.isFloating()).toBe(true)
			end
			t.expect(math.abs(s.hrp.Position.Y - y) < 1.1).toBe(true)
			t.expect(s.lists <= 1).toBe(true) -- one list for a newcomer, not one a frame
			-- the ground under that player still counts
			s.floor = s.hrp.Position.Y - 5
			s.run(0.5)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
		end)

		t.it("does not flicker at any height over ground, nor at the edge of a place", function()
			local function changes(s)
				local n, last = 0, s.controller.isFloating()
				for _ = 1, 600 do
					s.run(DT)
					local now = s.controller.isFloating()
					n += if now ~= last then 1 else 0
					last = now
				end
				return n
			end
			for gap = 0, 16, 0.25 do
				local s = setup(OPEN)
				s.run(0.5) -- afloat before the ground is there
				s.floor = s.hrp.Position.Y - 3 - gap
				t.expect(changes(s) <= 1).toBe(true)
			end
			local edge = 220 + FlightRules.OPEN_MARGIN
			for _, outside in { -1, -0.1, 0.1, 1 } do
				t.expect(changes(setup(V.new(edge + outside, 600, 0))) <= 1).toBe(true)
			end
		end)

		t.it("does not start for somebody standing on the edge of a rock", function()
			local s = setup(OPEN)
			s.humanoid.FloorMaterial = roblox.Enum.Material.Rock -- the ray down the middle misses it
			s.run(0.2)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.controller.isOverOpenSpace()).toBe(false)
			-- a value left over from before the flight does not matter
			s.press(Key.F)
			t.expect(s.controller.isOverOpenSpace()).toBe(true)
			s.press(Key.F)
			t.expect(s.controller.isFloating()).toBe(true)
		end)

		t.it("does not land on parts without collision", function()
			local s = setup(OPEN)
			s.ghost = true
			s.press(Key.F)
			s.keys[Key.LeftControl] = true
			s.run(2)
			t.expect(s.controller.isFlying()).toBe(true)
			s.floor = s.hrp.Position.Y - 60
			s.run(2)
			t.expect(s.controller.isFlying()).toBe(false)
		end)

		t.it("ends with the character", function()
			local s = setup(OPEN)
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(true)
			s.humanoid.Health = 0
			s.humanoid.Died.Fire()
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(false)
		end)
	end)

	t.describe("Cruise", function()
		t.it("flies on where the camera looks without a key, until pressed again", function()
			local s = setup(OPEN)
			s.press(Key.C)
			t.expect(s.buttons.cruise.On).toBe(false) -- not flying: nothing happens
			s.press(Key.F)
			s.press(Key.C)
			t.expect(s.buttons.cruise.On).toBe(true)
			s.run(3)
			t.expect(s.hrp.Position.X > OPEN.X + 150).toBe(true)
			s.buttons.cruise.click()
			local x = s.hrp.Position.X
			s.run(2)
			t.expect(s.hrp.Position.X < x + 15).toBe(true)
			t.expect(s.controller.isFlying()).toBe(true)
		end)

		t.it("starts at the station and ends over the land, as far from its middle as when that was 500 studs wide", function()
			local s = setup(STATION)
			s.press(Key.F)
			s.press(Key.C)
			local crystal = Layout.places.crystal
			local seconds, fastest = 0, 0
			while s.buttons.cruise.On and seconds < 90 do
				s.run(0.5)
				seconds += 0.5
				fastest = math.max(fastest, s.objects.LinearVelocity.VectorVelocity.X)
			end
			local gap = crystal.center.x - s.hrp.Position.X
			t.expect(gap > 860 and gap <= 900).toBe(true)
			t.expect(fastest).toBeCloseTo(120, 0.5) -- over the last of space
			t.expect(seconds < 2700 / 60 + 2).toBe(true) -- as long as it took then
			t.expect(s.buttons.cruise.On).toBe(false)
			t.expect(s.controller.isFlying()).toBe(true)
		end)

		t.it("does not keep pushing into the planet it was switched on at", function()
			local volcanic = Layout.places.volcanic.center
			local x = volcanic.x - Layout.places.volcanic.radius - 250
			local s = setup(V.new(x, 510, volcanic.z))
			s.press(Key.F)
			s.press(Key.C)
			s.run(2)
			t.expect(s.buttons.cruise.On).toBe(false)
			t.expect(s.hrp.Position.X < x + 30).toBe(true)
		end)

		t.it("takes off from the ground although the camera looks down a little", function()
			local s = setup(STATION)
			s.floor = STATION.Y - 3
			s.camera.CFrame = CF.lookAt(V.zero, V.new(1, -0.27, 0))
			s.press(Key.F)
			s.press(Key.C)
			s.run(3)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.buttons.cruise.On).toBe(true)
			t.expect(s.hrp.Position.X > 140).toBe(true)
			local height = s.hrp.Position.Y - STATION.Y
			t.expect(height > 2 and height < 12).toBe(true)
			-- coming down steeply does not land either, going down on purpose does
			s.hrp.Position += V.new(-150, 12, 0)
			s.press(Key.C)
			s.press(Key.C)
			s.camera.CFrame = CF.lookAt(V.zero, V.new(0.3, -1, 0))
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(true)
			s.keys[Key.LeftControl] = true
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(false)
		end)

		t.it("goes on over a wide land, climbs its hills in time, and can be switched there as in space", function()
			local crystal = Layout.planets.crystal
			-- over the highest place between the regions, once round the middle, from low ground
			local top, most = V.zero, 0
			for angle = 0, 359, 3 do
				for d = 700, 1250, 25 do
					local x, z = math.cos(math.rad(angle)) * d, math.sin(math.rad(angle)) * d
					local h = crystal.relief.height(x, z)
					if h > most and not crystal.relief.at(x, z, 100) then
						top, most = V.new(x, 0, z), h
					end
				end
			end
			local way = V.new(-top.Z, 0, top.X).Unit
			local from = top - way * 450
			local s = setup(V.new(crystal.center.x + from.X, crystal.groundY + crystal.relief.height(from.X, from.Z) + 12, from.Z))
			s.camera.CFrame = CF.lookAt(V.zero, way)
			s.press(Key.F)
			s.press(Key.C)
			local least, highest = math.huge, 0
			for _ = 1, 150 do
				s.run(0.1)
				local p = s.hrp.Position
				least = math.min(least, p.Y - Layout.groundHeight("crystal", p.X, p.Z))
				highest = math.max(highest, Layout.groundHeight("crystal", p.X, p.Z) - 500)
			end
			t.expect(s.buttons.cruise.On).toBe(true)
			t.expect(highest > 60).toBe(true)
			t.expect(least > 0).toBe(true)
			s.press(Key.C)
			t.expect(s.buttons.cruise.On).toBe(false)
			s.press(Key.C)
			t.expect(s.buttons.cruise.On).toBe(true)
		end)

		t.it("ends with a teleport and with the flight", function()
			local s = setup(OPEN)
			s.press(Key.F)
			s.press(Key.C)
			s.run(1)
			s.hrp.Position += V.new(0, 0, 200)
			s.run(0.1)
			t.expect(s.buttons.cruise.On).toBe(false)
			s.press(Key.C)
			s.press(Key.F)
			s.press(Key.F)
			t.expect(s.buttons.cruise.On).toBe(false)
		end)
	end)

	t.describe("The Up and Down buttons", function()
		t.it("count as long as the finger is on them, also when its touch is cancelled without an end", function()
			local Touch, State = roblox.Enum.UserInputType.Touch, roblox.Enum.UserInputState
			for id, way in { flyUp = 1, flyDown = -1 } do
				for _, how in { "ended", "cancelled" } do
					local s = setup(OPEN, true)
					s.press(Key.F)
					s.run(0.5)
					local finger = { UserInputType = Touch, UserInputState = State.Begin }
					s.buttons[id].InputBegan.Fire(finger)
					s.run(0.5)
					finger.UserInputState = State.Change
					s.run(0.5)
					t.expect(s.hrp.AssemblyLinearVelocity.Y * way > 10).toBe(true)
					if how == "ended" then
						finger.UserInputState = State.End
						s.buttons[id].InputEnded.Fire(finger)
					else
						finger.UserInputState = State.Cancel
					end
					s.run(1.5)
					t.expect(math.abs(s.hrp.AssemblyLinearVelocity.Y) < 1).toBe(true)
				end
			end
		end)
	end)

	t.describe("Flying low", function()
		local function look(down: number)
			return CF.lookAt(V.zero, V.new(math.cos(math.rad(down)), -math.sin(math.rad(down)), 0))
		end
		local function onDeck()
			local s = setup(STATION)
			s.floor = STATION.Y - 3
			s.camera.CFrame = look(16) -- as the camera stands when somebody joins
			return s
		end
		-- the feet's height over the floor
		local function height(s): number
			return s.hrp.Position.Y - 3 - s.floorAt(s.hrp.Position.X, s.hrp.Position.Z)
		end
		-- flies on for so many seconds: least and greatest height, the greatest speed, and how often it changed between up and down
		local function watch(s, seconds: number, frame: number?)
			local seen = { least = math.huge, most = -math.huge, speed = 0, turns = 0 }
			local last, way = s.hrp.Position.Y, 0
			for _ = 1, math.floor(seconds / (frame or DT)) do
				s.run(frame or DT, frame)
				if not s.controller.isFlying() then
					break
				end
				local h, y = height(s), s.hrp.Position.Y
				seen.least, seen.most = math.min(seen.least, h), math.max(seen.most, h)
				seen.speed = math.max(seen.speed, s.objects.LinearVelocity.VectorVelocity.Magnitude)
				local now = if y > last + 0.01 then 1 elseif y < last - 0.01 then -1 else way
				if way ~= 0 and now ~= way then
					seen.turns += 1
				end
				last, way = y, now
			end
			return seen
		end

		t.it("takes off with F and W although the camera looks down a little", function()
			local s = onDeck()
			s.press(Key.F)
			s.keys[Key.W] = true
			s.run(1)
			local seen = watch(s, 4)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.hrp.Position.X > 240).toBe(true)
			t.expect(seen.least > 2 and seen.most < 10).toBe(true)
			t.expect(seen.speed <= 60.01).toBe(true) -- what the server allows
			t.expect(seen.turns <= 2).toBe(true)
		end)

		t.it("takes off with a jump, F and W, and with the stick of a touch screen", function()
			local s = onDeck()
			s.hrp.Position += V.new(0, 6, 0)
			s.press(Key.F)
			s.run(0.4)
			s.keys[Key.W] = true
			s.run(5)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.hrp.Position.X > 240).toBe(true)
			for _, stick in { 1, 0.4 } do
				s = onDeck()
				s.press(Key.F)
				s.humanoid.MoveDirection = V.new(stick, 0, 0)
				s.run(5)
				t.expect(s.controller.isFlying()).toBe(true)
				t.expect(s.hrp.Position.X > 220 * stick).toBe(true)
				t.expect(height(s) > 1.5).toBe(true)
			end
		end)

		t.it("lands with F, with the key for down, and with a steep look", function()
			local function low()
				local s = onDeck()
				s.press(Key.F)
				s.keys[Key.W] = true
				s.run(2)
				t.expect(s.controller.isFlying()).toBe(true)
				return s
			end
			local s = low()
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(false)
			s = low()
			s.keys[Key.LeftControl] = true
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(false)
			s = low()
			s.camera.CFrame = look(30)
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(false)
			-- to the side as well: it is the look that counts
			s = low()
			s.camera.CFrame = look(35)
			s.keys[Key.D] = true
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(false)
		end)

		t.it("glides up a slope, over its top and down again without touching it or shaking", function()
			for _, steep in { 0.3, 0.7 } do
				local s = onDeck()
				s.floor = function(x: number): number
					return 507 + math.max(0, 90 - math.abs(x - 250)) * steep
				end
				s.press(Key.F)
				s.run(0.2)
				s.keys[Key.W] = true
				s.run(1)
				s.touched = 0
				local seen = watch(s, 9)
				t.expect(s.controller.isFlying()).toBe(true)
				t.expect(s.hrp.Position.X > 400).toBe(true) -- past the hill
				t.expect(s.touched).toBe(0)
				t.expect(seen.turns <= 6).toBe(true)
				t.expect(seen.speed <= 60.01).toBe(true)
			end
		end)

		t.it("rises in time for a hill of a planet, as cruise does, and goes no other way high above it", function()
			local crystal = Layout.planets.crystal
			local top, most = V.zero, 0
			for angle = 0, 359, 3 do
				for d = 700, 1250, 25 do
					local x, z = math.cos(math.rad(angle)) * d, math.sin(math.rad(angle)) * d
					local h = crystal.relief.height(x, z)
					if h > most and not crystal.relief.at(x, z, 100) then
						top, most = V.new(x, 0, z), h
					end
				end
			end
			local way = V.new(-top.Z, 0, top.X).Unit
			local from = top - way * 350
			local function start(up: number)
				local s = setup(V.new(crystal.center.x + from.X, crystal.groundY + crystal.relief.height(from.X, from.Z) + up, from.Z))
				s.floor = function(x: number, z: number): number
					return Layout.groundHeight("crystal", x, z)
				end
				s.camera.CFrame = CF.lookAt(V.zero, way - V.new(0, 0.28, 0))
				s.press(Key.F)
				s.keys[Key.W] = true
				return s
			end
			local s = start(4)
			s.run(1)
			s.touched = 0
			local before = s.hrp.Position
			watch(s, 9)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect((s.hrp.Position - before).Magnitude > 400).toBe(true)
			t.expect(s.touched).toBe(0)
			s = start(300)
			local y = s.hrp.Position.Y
			s.run(2)
			t.expect(y - s.hrp.Position.Y).toBeCloseTo(60 * 2 * math.sin(math.atan(0.28)), 3)
		end)

		-- the deck and the twelve plots, with nothing between them (a few walkways apart)
		local function station(x: number, y: number, z: number): boolean
			local S = Layout.station
			if y >= S.deckTopY or y < S.deckTopY - 6 then
				return false
			elseif x * x + z * z <= S.deckRadius ^ 2 then
				return true
			end
			for i = 1, if y > S.deckTopY - 2 then S.plotRing.count else 0 do
				local a = math.rad(i * 360 / S.plotRing.count)
				local out, side = x * math.cos(a) + z * math.sin(a), z * math.cos(a) - x * math.sin(a)
				if math.abs(out - S.plotRing.radius) <= 18 and math.abs(side) <= 28 then
					return true
				end
			end
			return false
		end
		local function toward(angle: number, down: number)
			return CF.lookAt(V.zero, V.new(math.cos(math.rad(angle)), -math.tan(math.rad(down)), math.sin(math.rad(angle))))
		end
		local function fromMiddle(s): number
			return V.new(s.hrp.Position.X, 0, s.hrp.Position.Z).Magnitude
		end

		t.it("leaves the station over the plots, whichever way, and has taken off then", function()
			for angle = 0, 355, 5 do
				local s = setup(STATION)
				s.solid = station
				s.camera.CFrame = toward(angle, 16)
				s.press(Key.F)
				s.keys[Key.W] = true
				local least = math.huge
				while fromMiddle(s) < 220 and s.now < 8 do
					s.run(DT)
					least = math.min(least, s.hrp.Position.Y - 3 - Layout.station.deckTopY)
				end
				t.expect(least > 0).toBe(true)
				t.expect(s.touched or 0).toBe(0)
				t.expect(s.controller.isFlying()).toBe(true)
				s.run(DT)
				local at = s.hrp.Position
				t.expect(FirstFlight.hasTakenOff({ x = at.X, y = at.Y, z = at.Z })).toBe(true)
			end
		end)

		t.it("throws nobody up who comes to the station from outside, level or lower, and dives under it with a steep look", function()
			for _, up in { -60, -20, -5, 1, 15 } do
				local s = setup(V.new(400, 503 + up, 0))
				s.solid = station
				s.camera.CFrame = toward(180, 0)
				s.press(Key.F)
				s.keys[Key.W] = true
				local last, most = s.hrp.Position.Y, 0
				for _ = 1, 600 do
					s.run(DT)
					most = math.max(most, s.hrp.Position.Y - last)
					last = s.hrp.Position.Y
				end
				t.expect(most < 0.3).toBe(true) -- a stud in three frames at the most
				t.expect(math.abs(last - 503 - up) < 5).toBe(true)
			end
			local s = setup(V.new(112, 507, 0)) -- between the deck and a plot
			s.solid = station
			s.camera.CFrame = toward(90, 60)
			s.press(Key.F)
			s.keys[Key.W] = true
			s.run(1)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.hrp.Position.Y < 480).toBe(true)
		end)

		-- The ways into the hollows of the planets, from bend to bend (as the Outlands files have them, moved with their
		-- regions), to the middle of the hall. With the look level, and as far down as the camera stands by itself.
		for name, way in {
			["the Old Mine from the north-east"] = { "crystal", { -522, 522 }, { -572, 556 }, { -586, 569 }, { -604, 586 }, { -638, 614 } },
			["the Old Mine from the west"] = { "crystal", { -728, 522 }, { -702, 576 }, { -692, 585 }, { -672, 602 }, { -638, 614 } },
			["the hive from the north-east"] = { "toxic", { -522, 522 }, { -558, 556 }, { -572, 570 }, { -596, 592 }, { -636, 628 } },
			["the hive from the west"] = { "toxic", { -724, 562 }, { -712, 590 }, { -702, 597 }, { -672, 620 }, { -636, 628 } },
			["the frozen wall"] = { "frozen", { -500, -500 }, { -564, -564 }, { -612, -612 }, { -626, -624 } },
			["the frozen wall from the back"] = { "frozen", { -702, -680 }, { -680, -668 }, { -654, -650 }, { -626, -624 } },
			["the ice cave"] = { "frozen", { -820, -355 }, { -860, -380 }, { -940, -430 }, { -980, -455 } },
		} :: { [string]: any } do
			t.it(`enters {name}`, function()
				local id = way[1]
				local P, solid = Layout.planets[id], stamped.solidOn(id)
				local function at(k: number)
					return V.new(P.center.x + way[k][1], 0, P.center.z + way[k][2])
				end
				for _, down in { 0, 16 } do
					for _, speed in { 60, 130 } do
						local from = at(2)
						local y = P.groundY + 7
						while solid(from.X, y - 4, from.Z) do
							y += 1
						end
						local s = setup(from + V.new(0, y, 0))
						s.solid = solid
						s.profile.unlocked[id] = true
						s.setSpeed(speed)
						s.press(Key.F)
						s.keys[Key.W] = true
						local k = 3
						while way[k] and s.now < 20 and (s.now < 1 or s.controller.isFlying()) do
							local to = at(k) - s.hrp.Position
							to = V.new(to.X, 0, to.Z)
							if to.Magnitude < math.max(8, speed / 12) then
								k += 1
							else
								s.camera.CFrame = CF.lookAt(V.zero, to.Unit - V.new(0, math.tan(math.rad(down)), 0))
								s.run(DT)
							end
						end
						local here = s.hrp.Position
						t.expect(k).toBe(#way + 1) -- in the hall,
						t.expect(s.controller.isFlying()).toBe(true)
						t.expect(Layout.groundHeight(id, here.X, here.Z) - here.Y > 9).toBe(true) -- under the hill and not on it
					end
				end
			end)
		end

		t.it("is caught softly when it comes down fast, also with slow frames", function()
			for _, frame in { 1 / 60, 1 / 20 } do
				local s = onDeck()
				s.hrp.Position += V.new(0, 60, 0)
				s.setSpeed(120)
				s.camera.CFrame = look(24)
				s.press(Key.F)
				s.keys[Key.W] = true
				s.boost(2, 10)
				local seen = watch(s, 4, frame)
				t.expect(s.controller.isFlying()).toBe(true)
				t.expect(s.touched).toBe(nil)
				t.expect(seen.least > 0.5 and height(s) < 10).toBe(true)
			end
		end)
	end)

	t.describe("Flying blocked by a fight", function()
		local GROUND = STATION.Y - 3
		local function fly(height)
			local s = setup(STATION + V.new(0, height, 0))
			s.floor = GROUND
			s.press(Key.F)
			return s
		end

		t.it("brings a flight down at the glide speed, steered at half speed, and ends standing", function()
			local s = fly(150)
			s.setSpeed(80)
			s.press(Key.C)
			s.run(1)
			s.keys[Key.W] = true
			s.controller.block("fight", true)
			t.expect(s.buttons.cruise.On).toBe(false)
			t.expect(s.buttons.cruise.Visible).toBe(false)
			t.expect(s.buttons.fly.Off).toBe(true)
			s.run(1)
			local v = s.objects.LinearVelocity.VectorVelocity
			t.expect(v.Y).toBeCloseTo(-GunRules.GLIDE, 0.1)
			t.expect(v.X).toBeCloseTo(40, 0.1)
			t.expect(s.controller.isFlying()).toBe(true)
			s.keys[Key.Space] = true -- climbing does not help
			s.run(4)
			t.expect(s.controller.isFlying()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(false)
			t.expect(s.hrp.Position.Y).toBeCloseTo(GROUND + 3, 1e-3)
			t.expect(s.objects.LinearVelocity).toBeNil()
		end)

		t.it("lets nobody take off, cruise or land by key while it lasts", function()
			local s = setup(STATION)
			s.floor = GROUND
			s.run(0.1)
			s.controller.block("fight", true)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(false)
			s.controller.block("fight", false)
			t.expect(s.buttons.fly.Off).toBe(false)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(true)
			s.hrp.Position += V.new(0, 100, 0)
			s.controller.block("fight", true)
			s.press(Key.F)
			s.press(Key.C)
			s.controller.setCruise(true)
			t.expect(s.buttons.cruise.On).toBe(false)
			t.expect(s.controller.isFlying()).toBe(true) -- still gliding, not dropped
		end)

		t.it("lands at once whoever has just taken off", function()
			local s = fly(0)
			s.controller.block("fight", true)
			s.run(0.1)
			t.expect(s.controller.isFlying()).toBe(false)
		end)

		t.it("counts its reasons by name", function()
			local s = setup(STATION)
			s.controller.block("fight", true)
			s.controller.block("fight", true)
			s.controller.block("other", true)
			s.controller.block("fight", false)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(false)
			s.controller.block("never", false)
			s.controller.block("other", false)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(true)
		end)

		t.it("is a flight again when the block ends on the way down", function()
			local s = fly(150)
			s.run(1)
			s.controller.block("fight", true)
			s.run(1)
			s.controller.block("fight", false)
			t.expect(s.controller.isFlying()).toBe(true)
			t.expect(s.buttons.cruise.Visible).toBe(true)
			local y = s.hrp.Position.Y
			s.keys[Key.Space] = true
			s.run(2)
			t.expect(s.hrp.Position.Y > y).toBe(true)
		end)

		t.it("does not hold against a teleport, and stands where the server puts the player", function()
			local s = fly(300)
			s.run(1)
			s.controller.block("fight", true)
			s.run(1)
			s.hrp.Position = V.new(30, GROUND + 5, 40)
			s.hrp.AssemblyLinearVelocity = V.zero
			s.run(0.5)
			t.expect(s.controller.isFlying()).toBe(false)
			t.expect((s.hrp.Position - V.new(30, GROUND + 3, 40)).Magnitude < 1).toBe(true)
		end)

		t.it("does not hang for ever on an edge beside the ray", function()
			local s = fly(50)
			s.controller.block("fight", true)
			s.run(0.5)
			local at = s.hrp.Position
			s.afterFrame = function()
				s.hrp.Position = at
				s.hrp.AssemblyLinearVelocity = V.zero
			end
			local velocity = s.objects.LinearVelocity
			for _ = 1, 60 do
				-- the body rests on the edge: whatever is commanded, it does not move
				if s.objects.LinearVelocity == velocity then
					s.push = -velocity.VectorVelocity
				end
				s.run(DT)
			end
			t.expect(s.controller.isFlying()).toBe(false)
		end)

		t.it("ends floating, and lets it begin again only afterwards", function()
			local s = setup(OPEN)
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(true)
			s.controller.block("fight", true)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(false)
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(false)
			s.controller.block("fight", false)
			s.run(0.5)
			t.expect(s.controller.isFloating()).toBe(true)
		end)

		t.it("leaves setEnabled as it was", function()
			local s = fly(100)
			s.controller.setEnabled(false)
			t.expect(s.controller.isFlying()).toBe(false)
			s.controller.block("fight", true)
			s.controller.block("fight", false)
			t.expect(s.buttons.fly.Off).toBe(true)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(false)
			s.controller.setEnabled(true)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(true)
		end)

		t.it("lets the dead lie", function()
			local s = fly(100)
			s.controller.block("fight", true)
			s.run(0.5)
			s.humanoid.Health = 0
			s.humanoid.Died.Fire()
			t.expect(s.controller.isFlying()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(true)
			t.expect(s.objects.LinearVelocity).toBeNil()
		end)
	end)

	t.describe("Barrier of the locked Volcanic Planet", function()
		local c = Layout.places.volcanic.center
		local MIDDLE = V.new(c.x, c.y, c.z)
		local WIDER = Layout.places.volcanic.radius - 500 -- the numbers below are those of a planet of 500
		-- flying toward the middle with the key held, from `away` studs in `direction`
		local function approach(direction, away, profile)
			local s = setup(MIDDLE + direction * (away + WIDER))
			s.profile = profile or s.profile
			s.camera.CFrame = CF.lookAt(V.zero, -direction)
			s.press(Key.F)
			s.keys[Key.W] = true
			return s
		end
		local function distance(s)
			return (s.hrp.Position - MIDDLE).Magnitude
		end
		-- The server's barrier: looks every 0.2 s at where the player was `delay` seconds ago, and its
		-- push arrives as much later. s.pushes counts them, s.nearest is the nearest the player came.
		local function serve(s, delay)
			local seen, pushes, nextCheck = {}, {}, 0
			s.pushes, s.nearest = 0, math.huge
			function s.afterFrame()
				s.nearest = math.min(s.nearest, distance(s))
				table.insert(seen, { at = s.now, position = s.hrp.Position })
				while seen[2] and seen[2].at <= s.now - delay do
					table.remove(seen, 1)
				end
				if s.now >= nextCheck then
					nextCheck = s.now + 0.2
					local offset = seen[1].position - MIDDLE
					if offset.Magnitude < FlightRules.barrier("volcanic") then
						s.pushes += 1
						table.insert(pushes, { at = s.now + delay, to = MIDDLE + offset.Unit * FlightRules.barrierPush("volcanic") })
					end
				end
				if pushes[1] and pushes[1].at <= s.now then
					s.hrp.Position = table.remove(pushes, 1).to
					s.hrp.AssemblyLinearVelocity = V.zero
				end
			end
		end

		t.it("stops the flight softly before the server's own limit, from every side", function()
			for _, direction in { V.new(1, 0, 0), V.new(0, 0, -1), V.new(0.6, 0.8, 0), V.new(0.6, -0.8, 0) } do
				local s = approach(direction, 850)
				local last, speed = distance(s), 0
				for _ = 1, 60 * 12 do
					s.run(DT)
					local now = distance(s)
					local new = (last - now) / DT
					t.expect(now > FlightRules.barrier("volcanic") + 5).toBe(true)
					t.expect(new > -0.5).toBe(true) -- never thrown back
					t.expect(speed - new < 5).toBe(true) -- never stopped dead: 5 studs/s less in a frame at most
					last, speed = now, new
				end
				t.expect(last < FlightRules.barrierPush("volcanic") + 6).toBe(true)
				t.expect(math.abs(speed) < 0.5).toBe(true)
			end
		end)

		t.it("holds against a boost and slow frames", function()
			for _, frame in { 0.1, 0.15, 0.2 } do
				local s = approach(V.new(1, 0, 0), 1100)
				s.setSpeed(110)
				s.boost(2, 6)
				local fastest = 0
				for _ = 1, math.floor(6 / frame) do
					s.run(frame, frame)
					fastest = math.max(fastest, s.hrp.AssemblyLinearVelocity.Magnitude)
					t.expect(distance(s) > FlightRules.barrier("volcanic") + 5).toBe(true)
				end
				t.expect(fastest > 200).toBe(true)
				t.expect(distance(s) < FlightRules.wall("volcanic") + 10).toBe(true) -- it did get there
			end
		end)

		t.it("survives one hitch of half a second at 220 studs/s, wherever it comes", function()
			for before = 1.5, 5, 0.05 do
				local s = approach(V.new(1, 0, 0), 1100)
				s.setSpeed(110)
				s.boost(2, 6)
				serve(s, 0.1)
				s.run(before)
				s.run(0.5, 0.5)
				s.run(2)
				t.expect(s.pushes).toBe(0)
			end
		end)

		t.it("lets a player who stops above it float, with no push from the server", function()
			for _, beside in { 5, 50, 250 } do
				for _, delay in { 0, 0.1, 0.3 } do
					for _, approaching in { 0.2, 5 } do -- in full flight, and at rest at the wall
						local up = V.new(beside, math.sqrt((730 + WIDER) ^ 2 - beside ^ 2), 0).Unit
						local s = approach(up, 750)
						serve(s, delay)
						s.run(approaching)
						s.keys[Key.W] = false
						s.press(Key.F)
						t.expect(s.controller.isFloating()).toBe(true)
						s.run(50)
						t.expect(s.pushes).toBe(0)
						t.expect(s.nearest > FlightRules.wall("volcanic") - 1).toBe(true)
						t.expect(distance(s) < 755 + WIDER).toBe(true)
						t.expect(s.controller.isFloating()).toBe(true)
						t.expect(s.controller.isOverOpenSpace()).toBe(true)
					end
				end
			end
		end)

		t.it("does not let a push carry a floating player inside, nor tells them to unlock", function()
			local s = setup(MIDDLE + V.new(0, 716 + WIDER, 0))
			serve(s, 0.1)
			s.run(0.5)
			t.expect(s.controller.isFloating()).toBe(true)
			s.push = V.new(0, -100, 0)
			s.run(5)
			t.expect(s.nearest > FlightRules.wall("volcanic") - 1).toBe(true)
			t.expect(s.pushes).toBe(0)
			t.expect(#s.notes).toBe(0)
		end)

		t.it("lets a floating player fall as usual once the planet is bought, without a jolt", function()
			local s = setup(MIDDLE + V.new(50, 715 + WIDER, 0))
			s.run(3)
			t.expect(s.controller.isFloating()).toBe(true)
			s.floor = MIDDLE.Y
			s.profile.unlocked.volcanic = true
			local last, speed = s.hrp.Position, s.hrp.AssemblyLinearVelocity
			for _ = 1, 60 do
				s.run(DT)
				t.expect((s.hrp.AssemblyLinearVelocity - speed).Magnitude < 5).toBe(true)
				t.expect((s.hrp.Position - last).Magnitude < 4).toBe(true)
				last, speed = s.hrp.Position, s.hrp.AssemblyLinearVelocity
			end
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.humanoid.PlatformStand).toBe(false)
			t.expect(speed.Y < -100).toBe(true)
		end)

		t.it("keeps whoever floats beside it afloat when the planet is bought, until they fly", function()
			local s = setup(MIDDLE + V.new(720 + WIDER, 0, 0))
			s.run(1)
			local at = s.hrp.Position
			s.profile.unlocked.volcanic = true
			s.run(30)
			t.expect(s.controller.isFloating()).toBe(true)
			t.expect(s.controller.isOverOpenSpace()).toBe(true)
			t.expect((s.hrp.Position - at).Magnitude < 1.1).toBe(true)
			s.press(Key.F)
			t.expect(s.controller.isFlying()).toBe(true)
		end)

		t.it("brings a floating player down who drifts over the bought planet", function()
			local s = setup(MIDDLE + V.new(720 + WIDER, 0, 0))
			s.run(1)
			s.profile.unlocked.volcanic = true
			s.run(1)
			t.expect(s.controller.isFloating()).toBe(true)
			s.hrp.Position = MIDDLE + V.new(200, 100, 0)
			s.floor = MIDDLE.Y
			s.run(0.1)
			t.expect(s.controller.isFloating()).toBe(false)
			s.run(5)
			t.expect(s.controller.isFloating()).toBe(false)
			t.expect(s.hrp.Position.Y).toBeCloseTo(s.floor + 3, 1e-3)
		end)

		t.it("lets a player slide along it and leave", function()
			local s = approach(V.new(1, 0, 0), 730)
			s.run(4)
			s.camera.CFrame = CF.lookAt(V.zero, V.new(-1, 0, 1))
			local from = s.hrp.Position
			s.run(2)
			t.expect((s.hrp.Position - from).Magnitude > 50).toBe(true)
			t.expect(distance(s) > FlightRules.barrier("volcanic") + 5).toBe(true)
			s.camera.CFrame = CF.lookAt(V.zero, (s.hrp.Position - MIDDLE).Unit)
			local before = distance(s)
			s.run(1)
			t.expect(distance(s) > before + 40).toBe(true)
		end)

		t.it("leads somebody who is already inside out again, no faster than they fly", function()
			local s = approach(V.new(1, 0, 0), 690)
			s.run(3)
			t.expect(distance(s) > FlightRules.barrier("volcanic")).toBe(true)
			t.expect(s.hrp.AssemblyLinearVelocity.Magnitude <= 60.01).toBe(true)
		end)

		t.it("says why, at once and then every few seconds only", function()
			local s = approach(V.new(1, 0, 0), 850)
			s.run(1)
			t.expect(#s.notes).toBe(0)
			s.run(9)
			t.expect(s.notes[1].text).toBe("Unlock the Volcanic Planet first")
			t.expect(#s.notes >= 2 and #s.notes <= 3).toBe(true)
			for i = 2, #s.notes do
				t.expect(s.notes[i].at - s.notes[i - 1].at >= 3).toBe(true)
			end
			-- resting there is no reason to repeat it
			s.keys[Key.W] = false
			s.run(1)
			local count = #s.notes
			s.run(10)
			t.expect(#s.notes).toBe(count)
		end)

		t.it("ends a cruise that runs into it", function()
			-- from close by: further out, coming 5 studs nearer has ended it before the wall
			local s = approach(V.new(1, 0, 0), 714)
			serve(s, 0)
			s.keys[Key.W] = false
			s.press(Key.C)
			t.expect(s.buttons.cruise.On).toBe(true)
			s.run(4)
			t.expect(s.buttons.cruise.On).toBe(false)
			t.expect(s.nearest > FlightRules.wall("volcanic") - 0.5).toBe(true)
		end)

		t.it("is gone once the planet is unlocked, and is not at Crystal", function()
			local s = approach(V.new(1, 0, 0), 850, { unlocked = { volcanic = true } })
			s.run(5)
			t.expect(distance(s) < 600 + WIDER).toBe(true)
			local crystal = Layout.places.crystal.center
			local free = setup(V.new(crystal.x - 850, crystal.y, crystal.z))
			free.press(Key.F)
			free.keys[Key.W] = true
			free.run(5)
			t.expect(free.hrp.Position.X > crystal.x - 600).toBe(true)
		end)
	end)

	t.describe("Flying together", function()
		t.it("comes and goes in about a second, adds to a boost up to the top speed, and cruise goes on", function()
			local s = setup(OPEN)
			s.setSpeed(60)
			s.press(Key.F)
			s.press(Key.C)
			s.run(2)
			local function speed()
				return s.objects.LinearVelocity.VectorVelocity.X
			end
			t.expect(speed()).toBeCloseTo(60, 0.1)
			s.controller.setFlock(0.3)
			s.run(0.5)
			t.expect(speed() > 61 and speed() < 74).toBe(true)
			s.run(1.5)
			t.expect(speed()).toBeCloseTo(78, 0.2)
			s.boost(2, 4)
			s.run(2)
			t.expect(speed()).toBeCloseTo(138, 0.5)
			s.run(4)
			t.expect(speed()).toBeCloseTo(78, 0.2)
			s.controller.setFlock(0)
			s.run(2)
			t.expect(speed()).toBeCloseTo(60, 0.2)
			t.expect(s.buttons.cruise.On).toBe(true)
			s.hrp.Position = OPEN
			s.run(0.1)
			s.press(Key.C) -- the jump back ended it
			s.setSpeed(110)
			s.controller.setFlock(9)
			s.boost(2, 4)
			s.run(2)
			t.expect(speed() > 205 and speed() <= FlockRules.TOP + 0.01).toBe(true)
		end)
	end)

	t.describe("Boost", function()
		t.it("speeds the flight up to twice and is over in time", function()
			local s = setup(OPEN)
			s.press(Key.F)
			s.keys[Key.W] = true
			s.run(1)
			s.boost(2, 4)
			s.run(2)
			t.expect(s.hrp.AssemblyLinearVelocity.Magnitude).toBeCloseTo(120, 1)
			s.run(2)
			t.expect(s.hrp.AssemblyLinearVelocity.Magnitude < 65).toBe(true)
		end)
	end)
end

-- The camera in a fight and right after it (src/client/FightCamera), with a stand-in for Roblox's own camera script:
-- that one goes on from the camera's look, turns round the player's head at the chosen distance, and comes nearer
-- when the floor is in the way.
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")

local V, CF = roblox.Vector3, roblox.CFrame
local HEAD, ZOOM, FLOOR = 5.4, 12.9, 501

local function setup()
	local s = { fighting = false, still = { ReducedMotionEnabled = false }, floor = FLOOR, serverNow = 100 }
	local world = Client.instance("Workspace")
	local character = Client.instance("Model", "Me")
	local humanoid = Client.instance("Humanoid")
	humanoid.Parent = character
	s.humanoid = humanoid
	s.at = V.new(20, FLOOR, 30)
	s.camera = { CameraType = roblox.Enum.CameraType.Custom, CameraSubject = humanoid, CFrame = CF.new(), Focus = CF.new() }
	world.CurrentCamera = s.camera
	world.GetServerTimeNow = function()
		return s.serverNow
	end
	-- the floor is all there is; a ray that begins under it meets nothing
	world.Raycast = function(_, from, way)
		return if from.Y >= s.floor and from.Y + way.Y <= s.floor then { Position = V.new(from.X, s.floor, from.Z) } else nil
	end
	local hear, step
	s.module = Client.load("src/client/FightCamera.luau", {
		workspace = world,
		services = {
			GuiService = s.still,
			Players = { LocalPlayer = { Character = character } },
			RunService = { BindToRenderStep = function(_, _name, priority, f)
				assert(priority > roblox.Enum.RenderPriority.Camera.Value)
				step = f
			end },
		},
		siblings = {
			FightController = { isFighting = function()
				return s.fighting
			end },
			Remotes = { event = function(name)
				assert(name == "BossAttack")
				return { OnClientEvent = { Connect = function(_, f)
					hear = f
				end } }
			end },
		},
		globals = {
			RaycastParams = { new = function()
				return {}
			end },
			typeof = function(value)
				return roblox.TypeOf and roblox.TypeOf(value) or typeof(value)
			end,
		},
	})
	s.module.start()
	function s.attack(...)
		hear(...)
	end
	function s.look(degrees, yaw)
		s.camera.CFrame = CF.Angles(0, math.rad(yaw or 30), 0) * CF.Angles(math.rad(degrees), 0, 0)
	end
	-- seconds pass, frame by frame
	function s.run(seconds)
		for _ = 1, math.max(1, math.round(seconds * 60)) do
			if s.camera.CameraType == roblox.Enum.CameraType.Custom then
				local focus, look = s.at + V.new(0, HEAD, 0), s.camera.CFrame.LookVector
				local far = s.zoom or ZOOM
				far = if look.Y > 0 then math.min(far, (focus.Y - s.floor + 0.05) / look.Y) else far
				s.camera.Focus = CF.new(focus)
				s.camera.CFrame = CF.lookAt(focus - look * far, focus)
			end
			s.serverNow += 1 / 60
			step(1 / 60)
		end
	end
	function s.pitch()
		return math.deg(math.asin(s.camera.CFrame.LookVector.Y))
	end
	function s.yaw()
		local look = s.camera.CFrame.LookVector
		return math.deg(math.atan2(-look.X, -look.Z))
	end
	function s.distance()
		return (s.camera.CFrame.Position - s.camera.Focus.Position).Magnitude
	end
	function s.over()
		return s.camera.CFrame.Position.Y - FLOOR
	end
	return s
end

return function(t)
	t.describe("The camera after a fight", function()
		for _, pitch in { 15, 47, 55, 80 } do
			t.it(`goes back to the player's distance within half a second from {pitch} degrees up`, function()
				local s = setup()
				s.look(pitch)
				s.fighting = true
				s.run(2)
				t.expect(s.pitch()).toBeCloseTo(pitch, 0.1) -- their aim is theirs
				s.fighting = false
				local last = s.pitch()
				for _ = 1, 30 do
					s.run(1 / 60)
					t.expect(s.pitch() <= last + 1e-3 and last - s.pitch() < 12).toBe(true) -- a turn, no jump
					t.expect(s.over() >= 1.1).toBe(true)
					last = s.pitch()
				end
				t.expect(s.distance()).toBeCloseTo(ZOOM, 0.05)
				t.expect(s.pitch() < 0).toBe(true)
				t.expect(s.yaw()).toBeCloseTo(30, 0.1)
				s.run(1)
				t.expect(s.distance()).toBeCloseTo(ZOOM, 0.05)
			end)
		end
		t.it("stays as it is for who looks down already, and turns only once", function()
			local s = setup()
			s.look(-25)
			s.fighting = true
			s.run(1)
			s.fighting = false
			s.run(1)
			t.expect(s.pitch()).toBeCloseTo(-25, 0.1)
			s.look(40) -- up again, by themselves
			s.run(1)
			t.expect(s.pitch()).toBeCloseTo(40, 0.1)
		end)
		t.it("turns at once with Reduced Motion", function()
			local s = setup()
			s.look(50)
			s.fighting = true
			s.run(1)
			s.still.ReducedMotionEnabled = true
			s.fighting = false
			s.run(1 / 60)
			t.expect(s.pitch() < 0).toBe(true)
		end)
		t.it("does not turn who sees with their own eyes", function()
			local s = setup()
			s.zoom = 0.5
			s.look(55)
			s.fighting = true
			s.run(1)
			s.fighting = false
			s.run(1)
			t.expect(s.pitch()).toBeCloseTo(55, 0.1)
			s.zoom = nil -- back out of the head later: nothing is left to turn
			s.run(1)
			t.expect(s.pitch()).toBeCloseTo(55, 0.1)
		end)
		t.it("leaves a camera alone that is not the usual one", function()
			for _, change in { { "CameraType", roblox.Enum.CameraType.Scriptable }, { "CameraSubject", "something else" } } do
				local s = setup()
				s.look(50)
				s.fighting = true
				s.run(1)
				s.camera[change[1]] = change[2]
				s.camera.CFrame = CF.lookAt(V.new(20, FLOOR + 0.1, 40), V.new(20, FLOOR + 20, 30))
				local before = s.camera.CFrame.LookVector
				s.fighting = false
				s.run(1)
				t.expect((s.camera.CFrame.LookVector - before).Magnitude < 1e-3).toBe(true)
			end
		end)
	end)

	t.describe("The camera in a fight", function()
		t.it("stays over the marks on the floor, however steeply the player looks up", function()
			local s = setup()
			for pitch = -80, 80, 5 do
				s.look(pitch)
				s.fighting = true
				s.run(0.1)
				t.expect(s.over() >= 1.1).toBe(true)
				t.expect(s.pitch()).toBeCloseTo(pitch, 0.1)
			end
			s.fighting = false
			s.look(10)
			s.run(0.1)
		end)
		t.it("does so over the lower ground round the arena, where the marks lie a stud above it", function()
			local s = setup()
			s.floor = FLOOR - 1
			s.look(50)
			s.fighting = true
			s.attack({ planetId = "frozen", landsAt = s.serverNow + 1.5, zones = { { shape = "circle", center = V.new(0, FLOOR, 0), radius = 45 } } })
			s.run(0.5)
			t.expect(s.over() >= 1.1).toBe(true)
			s.at = V.new(20, FLOOR - 40, 30) -- far under them
			s.floor = FLOOR - 40
			s.run(0.1)
			t.expect(s.over() < -30).toBe(true)
		end)
		t.it("is the same for one who only looks on, as long as there are marks", function()
			local s = setup()
			s.look(50)
			s.run(0.1)
			t.expect(s.over() < 0).toBe(true) -- Roblox's own way
			s.attack({ planetId = "frozen", landsAt = s.serverNow + 1.5, zones = { { shape = "line", from = V.new(0, FLOOR, 0), to = V.new(0, FLOOR, 90), width = 20 } } })
			s.run(0.1)
			t.expect(s.over() >= 1.1).toBe(true)
			s.run(15)
			t.expect(s.over() < 0).toBe(true)
			for _, wrong in { 5, {}, { zones = 3 }, { zones = {} }, { zones = { {} }, landsAt = 1 }, { zones = { { center = V.zero } } } } do
				s.attack(wrong)
			end
			s.attack(nil)
			s.run(0.1)
		end)
	end)
end

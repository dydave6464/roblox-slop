-- The own player's shots in a fight (when, how often, at what) and what comes back from the server;
-- the pictures of the shots are GunFx's own.
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")
local Guns = require("./helpers/guns")
local GunRules = require("../src/shared/GunRules")

local V, E = roblox.Vector3, roblox.Enum
local ORIGIN = V.new(0, 10, 0)

-- options: wing (GunWing), touch
local function load(options)
	options = options or {}
	local s = Guns.world({ touch = options.touch })
	s.sent, s.shots, s.open, s.fighting, s.mining = {}, {}, false, true, false
	local character, player = s.fighter(1, ORIGIN, nil, {
		Fighting = "crystal",
		GunWing = options.wing or "starter",
		GunMutation = "normal",
		GunSlot = 1,
	})
	s.character = character
	s.camera = {
		CFrame = roblox.CFrame.new(0, 10, -10),
		ViewportSize = roblox.Vector2.new(800, 600),
		-- the world is 100 studs ahead, a stud per pixel
		ViewportPointToRay = function(_, x, y)
			s.at = roblox.Vector2.new(x, y)
			return { Origin = V.new(0, 10, -10), Direction = V.new((x - 400) / 110, 0, 1).Unit }
		end,
	}
	s.workspace.CurrentCamera = s.camera
	s.wall(100)
	local remotes = {}
	local function remote(name)
		remotes[name] = remotes[name] or {
			OnClientEvent = Guns.signal(),
			FireServer = function(_, target)
				table.insert(s.sent, target)
			end,
		}
		return remotes[name]
	end
	s.remote = remote
	local input = { InputBegan = Guns.signal(), InputChanged = Guns.signal(), InputEnded = Guns.signal() }
	s.input = input
	s.mouse = roblox.Vector2.new(400, 300)
	input.TouchEnabled, input.MouseEnabled = options.touch == true, not options.touch
	input.GetMouseLocation = function()
		return s.mouse
	end
	local services = table.clone(s.services)
	services.Players.LocalPlayer = player
	services.UserInputService = input
	local shot, damage = s.fx.shot, s.fx.damage
	s.numbers = {}
	s.fx.shot = function(...)
		table.insert(s.shots, { ... })
		shot(...)
	end
	s.fx.damage = function(position, amount, color)
		table.insert(s.numbers, amount)
		damage(position, amount, color)
	end
	s.siblings.Ui.anyOpen = function()
		return s.open
	end
	s.controller, s.own = Client.load("src/client/BlastController.luau", {
		workspace = s.workspace,
		services = services,
		siblings = {
			Remotes = { event = remote, fast = remote },
			State = { get = function() end },
			Ui = s.siblings.Ui,
			GunFx = s.fx,
			MiningController = { isMiningTarget = function()
				return s.mining
			end },
			FightController = { isFighting = function()
				return s.fighting
			end },
		},
		globals = s.globals,
	})
	s.controller.start()
	function s.hold(kind, processed)
		local held = { UserInputType = kind or E.UserInputType.MouseButton1, UserInputState = E.UserInputState.Begin, Position = V.new(1, 1, 0) }
		s.input.InputBegan.fire(held, processed == true)
		return held
	end
	function s.wait(seconds)
		for _ = 1, math.round(seconds * 60) do
			s.own.now += 1 / 60
			s.run(1 / 60)
		end
	end
	return s
end

return function(t)
	t.describe("Own shots", function()
		t.it("go on in the rhythm of the gun while fire is held", function()
			for wing, gunId in { starter = "rifle", mechanical = "gatling", shard = "lance" } do
				local s = load({ wing = wing })
				local held = s.hold()
				t.expect(#s.sent).toBe(1)
				s.wait(9)
				local expected = 9 / GunRules.guns[gunId].interval
				t.expect(math.abs(#s.sent - expected) <= expected * 0.03 + 1).toBe(true)
				t.expect(s.shots[1][1]).toBe(gunId)
				held.UserInputState = E.UserInputState.End
				s.input.InputEnded.fire(held)
				local before = #s.sent
				s.wait(2)
				t.expect(#s.sent).toBe(before)
				t.expect(s.heartbeat.count).toBe(0)
				t.expect(#s.own.warnings).toBe(0)
			end
		end)
		t.it("are never faster by clicking", function()
			local s = load({ wing = "shard" })
			for _ = 1, 60 do
				s.input.InputEnded.fire(s.hold())
				s.wait(1 / 60)
			end
			t.expect(#s.sent).toBe(2)
		end)
		t.it("happen only in a fight, alive, with a gun and no panel open", function()
			local cases = {
				function(s) s.fighting = false end,
				function(s) s.open = true end,
				function(s) s.character:FindFirstChildOfClass("Humanoid").Health = 0 end,
				function(s) s.character:SetAttribute("GunWing", nil) end,
				function(s) s.mining = true end,
			}
			for _, change in cases do
				local s = load()
				change(s)
				s.hold()
				s.wait(1)
				t.expect(#s.sent).toBe(0)
			end
			local s = load()
			s.hold(nil, true) -- on the interface
			s.hold(E.UserInputType.Touch) -- on the world
			t.expect(#s.sent).toBe(0)
		end)
		t.it("stop while a panel is open and go on after it", function()
			local s = load()
			s.hold()
			s.open = true
			s.wait(1)
			t.expect(#s.sent).toBe(1)
			s.open = false
			s.wait(0.1)
			t.expect(#s.sent).toBe(2)
		end)
		t.it("pause while the weapon changes, and cost the time of the gun before", function()
			local function after(first, second)
				local s = load({ wing = first })
				s.hold()
				s.character:SetAttribute("GunWing", second)
				s.character:SetAttribute("GunSlot", 2)
				local waited = 0
				while #s.sent < 2 and waited < 3 do
					s.wait(1 / 60)
					waited += 1 / 60
				end
				return waited
			end
			t.expect(math.abs(after("starter", "shard") - GunRules.SWITCH) < 0.03).toBe(true)
			t.expect(math.abs(after("shard", "starter") - GunRules.guns.lance.interval) < 0.03).toBe(true)
		end)
		t.it("have one pause for a change that was asked for, whenever the answer comes", function()
			-- the second shot, `answer` seconds after the request; steps of whole frames
			local function after(first, second, answer)
				local s = load({ wing = first })
				s.hold()
				s.controller.pause(GunRules.SWITCH)
				local waited = 0
				while #s.sent < 2 and waited < 3 do
					s.wait(1 / 60)
					waited += 1 / 60
					if s.character:GetAttribute("GunSlot") == 1 and waited >= answer then
						s.character:SetAttribute("GunWing", second)
						s.character:SetAttribute("GunSlot", 2)
					end
				end
				return waited, s.shots[2][1]
			end
			for _, answer in { 0.05, 0.2, 0.4 } do
				local waited, gunId = after("starter", "shard", answer)
				t.expect(math.abs(waited - GunRules.SWITCH) < 0.03).toBe(true)
				t.expect(gunId).toBe("lance") -- never the old one on the way
				t.expect(math.abs(after("shard", "starter", answer) - GunRules.guns.lance.interval) < 0.03).toBe(true)
			end
		end)
		t.it("wait for the answer after two hasty changes, which the server may spread out", function()
			local s = load()
			s.controller.pause(GunRules.SWITCH)
			s.wait(0.05)
			s.controller.pause(GunRules.SWITCH)
			s.wait(0.25)
			s.character:SetAttribute("GunWing", "shard")
			s.character:SetAttribute("GunSlot", 3)
			s.hold()
			s.wait(0.4)
			t.expect(#s.sent).toBe(0)
			s.wait(0.1)
			t.expect(#s.sent).toBe(1)
		end)
		t.it("end their burst as soon as another weapon is asked for, and nobody else's", function()
			local s = load({ wing = "pathfinder" })
			local other = s.fighter(2, V.new(50, 10, 0), nil, { Fighting = "crystal", GunWing = "pathfinder", GunSlot = 1 })
			local function blocks(x)
				local n = 0
				for _, part in s.shown() do
					local near = part.CFrame.Position.Z < 95 and math.abs(part.CFrame.Position.X - x) < 5
					n += if near and part.Shape == E.PartType.Block then 1 else 0
				end
				return n
			end
			s.input.InputEnded.fire(s.hold())
			s.fx.shot("carbine", "pathfinder", "normal", V.new(50, 10, 0), V.new(0, 0, 1), other, false)
			local one = blocks(0)
			t.expect(one > 0).toBe(true)
			s.controller.pause(GunRules.SWITCH)
			s.wait(0.25)
			t.expect(blocks(0)).toBe(one)
			t.expect(blocks(50)).toBe(3 * one)
		end)
		t.it("pause again for a later change that nobody asked for", function()
			local s = load()
			s.controller.pause(GunRules.SWITCH)
			s.wait(1.5)
			s.character:SetAttribute("GunWing", "shard")
			s.hold()
			t.expect(#s.sent).toBe(0)
			s.controller.pause(0.1) -- never makes a pause shorter
			s.wait(0.4)
			t.expect(#s.sent).toBe(0)
			s.wait(0.1)
			t.expect(#s.sent).toBe(1)
		end)
		t.it("wait for the end of a roll", function()
			local s = load()
			s.rolling = s.character
			s.hold()
			s.wait(0.5)
			t.expect(#s.sent).toBe(0)
			s.rolling = nil
			s.wait(0.02)
			t.expect(#s.sent).toBe(1)
		end)
		t.it("need no pause when the first weapon comes into the hands", function()
			local s = load()
			for _, name in { "GunWing", "GunSlot" } do
				s.character:SetAttribute(name, nil)
			end
			s.character:SetAttribute("GunWing", "shard")
			s.character:SetAttribute("GunSlot", 1)
			s.hold()
			t.expect(#s.sent).toBe(1)
		end)
		t.it("wait until the wings have become the gun, without bolt, sound or request", function()
			local s = load()
			local heard = 0
			s.controller.onFire(function()
				heard += 1
			end)
			s.character:SetAttribute("Fighting", nil)
			s.character:SetAttribute("Fighting", "volcanic")
			s.hold()
			s.wait(GunRules.FORM - 0.05)
			t.expect(#s.sent + #s.shots + #s.sounds + heard).toBe(0)
			s.wait(0.1)
			t.expect(#s.sent).toBe(1)
			t.expect(heard).toBe(1)
			-- from one fight straight into another the gun stays in the hands
			s.character:SetAttribute("Fighting", "crystal")
			s.wait(0.3)
			t.expect(#s.sent > 1).toBe(true)
		end)
		t.it("tell those who asked", function()
			local s = load()
			local heard = {}
			s.controller.onFire(function(gunId, target)
				table.insert(heard, { gunId, target })
			end)
			s.hold()
			t.expect(heard[1][1]).toBe("rifle")
			t.expect(heard[1][2]).toBe(s.sent[1])
		end)
	end)

	t.describe("Aim", function()
		t.it("is what is under the pointer, for the server and the picture alike", function()
			local s = load()
			s.mouse = roblox.Vector2.new(440, 300)
			s.hold()
			t.expect(math.abs(s.sent[1].X - 40) < 0.1 and math.abs(s.sent[1].Z - 100) < 0.1).toBe(true)
			local direction = s.shots[1][5]
			t.expect((direction - (s.sent[1] - ORIGIN).Unit).Magnitude < 1e-3).toBe(true)
			t.expect(s.shots[1][4]).toBe(ORIGIN)
			t.expect(s.shots[1][7]).toBe(true)
		end)
		t.it("is the middle of the screen for the fire button, which keeps firing until let go", function()
			local s = load({ touch = true })
			s.mouse = roblox.Vector2.new(0, 0)
			local finger = { UserInputType = E.UserInputType.Touch, UserInputState = E.UserInputState.Begin, Position = V.zero }
			s.controller.press(finger)
			t.expect(s.at).toBe(roblox.Vector2.new(400, 300))
			s.wait(0.5)
			t.expect(#s.sent).toBe(4)
			s.controller.release({ UserInputType = E.UserInputType.Touch })
			s.wait(0.2)
			t.expect(#s.sent).toBe(5) -- another finger
			s.controller.release(finger)
			s.wait(0.5)
			t.expect(#s.sent).toBe(5)
		end)
		t.it("ends for a finger that was cancelled", function()
			local s = load({ touch = true })
			local finger = { UserInputType = E.UserInputType.Touch, UserInputState = E.UserInputState.Begin, Position = V.zero }
			s.controller.press(finger)
			finger.UserInputState = E.UserInputState.Cancel
			s.wait(0.5)
			t.expect(#s.sent).toBe(1)
		end)
		t.it("helps within 12 degrees of the guardian, on touch only", function()
			local function aimed(touch, degrees)
				local s = load({ touch = touch })
				local way = V.new(math.sin(math.rad(degrees)), 0, math.cos(math.rad(degrees))) * 80
				s.addGuardian(V.new(0, 10, -10) + way, 10, 2)
				return s.controller.aim() == s.guardian.middle
			end
			t.expect(aimed(true, 11)).toBe(true)
			t.expect(aimed(true, 13)).toBe(false)
			t.expect(aimed(false, 11)).toBe(false)
		end)
		t.it("has a point on the screen, for the crosshair", function()
			local s = load()
			s.mouse = roblox.Vector2.new(440, 310)
			t.expect(s.controller.screenAim()).toBe(s.mouse)
			t.expect(load({ touch = true }).controller.screenAim()).toBe(roblox.Vector2.new(400, 300))
		end)
		t.it("helps with the nearest part of the Rift Leviathan, not with the middle of its arena", function()
			local function aimed(degrees)
				local s = load({ touch = true })
				local function at(turn)
					return V.new(0, 10, -10) + V.new(math.sin(math.rad(turn)), 0, math.cos(math.rad(turn))) * 80
				end
				s.addGuardian(at(0), 110, 0.1)
				s.guardian.solid = false
				s.guardian.model.Name = "Guardian_star_arena"
				s.character:SetAttribute("Fighting", "star_arena")
				s.leviathan = { { pos = at(degrees[1]), hitRadius = 6 }, { pos = at(degrees[2]), hitRadius = 6 } }
				local aim = s.controller.aim()
				for i, ball in s.leviathan do
					if aim == ball.pos then
						return i
					end
				end
				return nil
			end
			t.expect(aimed({ 9, -4 })).toBe(2)
			t.expect(aimed({ 3, -10 })).toBe(1)
			t.expect(aimed({ 30, -40 })).toBe(nil)
		end)
		t.it("is nowhere without a camera", function()
			local s = load()
			s.workspace.CurrentCamera = nil
			t.expect(s.controller.screenAim()).toBe(nil)
			t.expect(s.controller.aim()).toBe(nil)
			s.hold()
			t.expect(#s.sent).toBe(0)
		end)
	end)

	t.describe("Hits", function()
		t.it("show their damage and are told on", function()
			local s = load()
			local heard = {}
			s.controller.onHit(function(hit)
				table.insert(heard, hit.count)
			end)
			local event = s.remote("BlastHit").OnClientEvent
			event.fire({ planetId = "crystal", damage = 12, position = V.new(0, 10, 50), count = 2 })
			for _, bad in { 5, {}, { damage = 0 / 0, position = V.zero }, { damage = 3, position = "here" } } do
				event.fire(bad)
			end
			t.expect(table.concat(s.numbers, " ")).toBe("12")
			t.expect(table.concat(heard, " ")).toBe("2")
			-- the last hit, when the gun is a wing again already
			s.character:SetAttribute("GunWing", nil)
			event.fire({ planetId = "crystal", damage = 4, position = V.new(0, 10, 50), count = 1 })
			t.expect(#s.numbers).toBe(2)
			t.expect(#s.own.warnings).toBe(0)
		end)
	end)

	t.describe("Shots of others", function()
		local function shoot(s, x, change)
			local fx = { shooter = 2, origin = V.new(x, 10, -10), direction = V.new(0, 0, 1), gun = "launcher" }
			for key, value in change or {} do
				fx[key] = value
			end
			s.remote("BlastFx").OnClientEvent.fire(fx)
			return #s.shots
		end
		t.it("are drawn up to 600 studs from the camera, not further", function()
			local s = load()
			t.expect(shoot(s, 601)).toBe(0)
			t.expect(shoot(s, 599)).toBe(1)
			t.expect(#s.sounds).toBe(1)
			t.expect(#s.own.warnings).toBe(0)
		end)
		t.it("are left out while there is no camera", function()
			local s = load()
			s.workspace.CurrentCamera = nil
			t.expect(shoot(s, 0)).toBe(0)
		end)
		t.it("have the look of the shooter's gun, also when the shooter is not there", function()
			local s = load()
			shoot(s, 0)
			t.expect(s.shots[1][2]).toBe(nil)
			local other = s.fighter(2, ORIGIN, nil, { Fighting = "crystal", GunWing = "void", GunMutation = "shiny" })
			shoot(s, 0)
			t.expect(s.shots[2][1]).toBe("launcher")
			t.expect(s.shots[2][2]).toBe("void")
			t.expect(s.shots[2][3]).toBe("shiny")
			t.expect(s.shots[2][6]).toBe(other)
			t.expect(s.shots[2][7]).toBe(false)
		end)
		t.it("are not the own ones, nor broken ones", function()
			local s = load()
			for _, bad in { { shooter = 1 }, { gun = "cannon" }, { origin = 5 }, { direction = "up" } } do
				t.expect(shoot(s, 0, bad)).toBe(0)
			end
		end)
	end)
end

-- PickaxeFx: the light about held pickaxes, near the camera only, with one emitter and one trail at the most.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Shared = {
	Assets = require("../src/shared/Assets"),
	PickaxeLooks = require("../src/shared/PickaxeLooks"),
	TrailRules = require("../src/shared/TrailRules"),
}
local V, CF = roblox.Vector3, roblox.CFrame

local function setup()
	local s = { gui = { ReducedMotionEnabled = false }, input = { TouchEnabled = false }, players = {} }
	local shared = { WaitForChild = function(_, name)
		return Shared[name]
	end }
	local services = {
		GuiService = s.gui,
		UserInputService = s.input,
		ReplicatedStorage = { WaitForChild = function()
			return shared
		end },
		Players = {
			GetPlayers = function()
				return s.players
			end,
			GetPlayerFromCharacter = function(_, character)
				for _, player in s.players do
					if player.Character == character then
						return player
					end
				end
				return nil
			end,
			PlayerRemoving = { Connect = function(_, fn)
				s.leave = fn
			end },
		},
	}
	local env = {
		game = { GetService = function(_, name)
			return services[name]
		end },
		require = function(m)
			return m
		end,
		script = { Parent = { MiningPose = { onSwing = function(fn)
			s.swing = fn
		end } } },
		task = { spawn = function() end },
		workspace = { CurrentCamera = { CFrame = CF.new(0, 0, 10) } },
	}
	s.camera = env.workspace.CurrentCamera
	for _, name in { "Instance", "Vector2", "Vector3", "CFrame", "Color3", "UDim2", "ColorSequence", "NumberSequence", "NumberRange" } do
		env[name] = roblox[name]
	end
	s.Fx = luau.load(luau.compile(fs.readFile("src/client/PickaxeFx.luau")), { debugName = "PickaxeFx", environment = setmetatable(env, { __index = getfenv() }) })()
	function s.hold(player, id)
		local old = player.Character:FindFirstChild("Pickaxe")
		if old then
			old:Destroy()
		end
		local model = roblox.Instance.new("Model")
		model.Name = "Pickaxe"
		for name, y in { Handle = 0, Haft = 0.5, Head = 2 } do
			local part = roblox.Instance.new("Part")
			part.Name, part.CFrame, part.Parent = name, CF.new(player.at + V.new(0, y, 0)), model
		end
		model.Parent = player.Character
		player.Character:SetAttribute("Pickaxe", id)
	end
	function s.join(id, away)
		local player = { at = V.new(away, 0, 0), Character = roblox.Instance.new("Model") }
		s.hold(player, id)
		local head = roblox.Instance.new("Part")
		head.Name, head.CFrame, head.Parent = "Head", CF.new(player.at + V.new(0, 2, 0)), player.Character
		table.insert(s.players, player)
		return player
	end
	-- { halos, emitters, rate } at that player's pickaxe
	function s.seen(player)
		local halos, emitters, rate = 0, 0, 0
		for _, d in player.Character:GetDescendants() do
			if d.ClassName == "BillboardGui" then
				halos += 1
			elseif d.ClassName == "ParticleEmitter" then
				emitters += 1
				rate += d.Rate
			end
		end
		return { halos, emitters, rate }
	end
	function s.trail(player)
		return player.Character:FindFirstChild("Swing", true)
	end
	-- what is in the Handle of a pickaxe without any light
	function s.left(player)
		return #player.Character.Pickaxe.Handle:GetChildren()
	end
	s.me = s.join("supernova_hammer", 0)
	services.Players.LocalPlayer = s.me
	return s
end

return function(t)
	t.describe("PickaxeFx", function()
		t.it("puts a halo and one emitter at the head, once, and nothing about a plain one", function()
			local s = setup()
			local plain, halo = s.join("nova_hammer", 5), s.join("comet_hammer", 5)
			for _ = 1, 3 do
				s.Fx.update()
			end
			t.expect(s.seen(s.me)).toEqual({ 1, 1, 14 })
			t.expect(s.seen(plain)).toEqual({ 0, 0, 0 })
			t.expect(s.seen(halo)).toEqual({ 1, 0, 0 })
			local holder = s.me.Character:FindFirstChild("PickaxeFx", true)
			t.expect(holder.Parent.Name).toBe("Handle")
			t.expect(holder.Position.Y).toBeCloseTo(2, 1e-4)
		end)
		t.it("follows another pickaxe", function()
			local s = setup()
			s.Fx.update()
			s.hold(s.me, "eclipse_hammer")
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 1, 1, 3 })
			s.hold(s.me, "nova_hammer")
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 0, 0, 0 })
		end)
		t.it("has nothing for players far away", function()
			local s = setup()
			local far = s.join("supernova_hammer", 200)
			s.Fx.update()
			t.expect(s.seen(far)).toEqual({ 0, 0, 0 })
			far.at = V.new(20, 0, 0)
			s.hold(far, "supernova_hammer")
			s.Fx.update()
			t.expect(s.seen(far)).toEqual({ 1, 1, 14 })
			far.Character.Pickaxe.Handle.CFrame = CF.new(200, 0, 0)
			s.Fx.update()
			t.expect(s.seen(far)).toEqual({ 0, 0, 0 })
		end)
		t.it("takes the own light off while the player looks through their own eyes, and only that", function()
			local s = setup()
			local other = s.join("supernova_hammer", 1)
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 1, 1, 14 })
			s.camera.CFrame = CF.new(0, 2.3, 0.4)
			s.Fx.updateOwn()
			t.expect(s.seen(s.me)).toEqual({ 0, 0, 0 })
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 0, 0, 0 })
			t.expect(s.seen(other)).toEqual({ 1, 1, 14 })
			s.camera.CFrame = CF.new(0, 4, 5)
			s.Fx.updateOwn()
			t.expect(s.seen(s.me)).toEqual({ 1, 1, 14 })
		end)
		t.it("has fewer particles on touch, none of the others, and none under ReducedMotion", function()
			local s = setup()
			local other = s.join("mutant_drill", 10)
			s.input.TouchEnabled = true
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 1, 1, 7 })
			t.expect(s.seen(other)).toEqual({ 1, 0, 0 })
			s.gui.ReducedMotionEnabled = true
			s.Fx.update()
			t.expect(s.seen(s.me)).toEqual({ 1, 0, 0 })
		end)
		t.it("does not flicker while the camera rests about 2 studs away", function()
			local s = setup()
			local function at(studs)
				s.camera.CFrame = CF.new(0, 2, studs)
				s.Fx.updateOwn()
				return s.seen(s.me)[1]
			end
			t.expect(at(5)).toBe(1)
			t.expect(at(2.2)).toBe(1)
			t.expect(at(1.9)).toBe(0)
			t.expect(at(2.2)).toBe(0)
			t.expect(at(2.4)).toBe(0)
			t.expect(at(2.6)).toBe(1)
			t.expect(at(2.2)).toBe(1)
		end)
		t.it("has a trail from the second light on, seen only in a swing", function()
			local s = setup()
			s.Fx.start()
			local other, early = s.join("glacier_cutter", 5), s.join("blizzard_cutter", 5)
			s.Fx.update()
			t.expect(s.trail(early)).toBeNil()
			for _, player in { s.me, other } do
				t.expect(s.trail(player).Enabled).toBe(false)
				s.swing(player.Character, true)
				t.expect(s.trail(player).Enabled).toBe(true)
				s.swing(player.Character, false)
				t.expect(s.trail(player).Enabled).toBe(false)
			end
			s.swing(early.Character, true)
			s.swing(roblox.Instance.new("Model"), true) -- of nobody
		end)
		t.it("has no trail under ReducedMotion, and on touch only the own", function()
			local s = setup()
			local other = s.join("mutant_drill", 10)
			s.input.TouchEnabled = true
			s.Fx.update()
			t.expect(s.trail(s.me) ~= nil).toBe(true)
			t.expect(s.trail(other)).toBeNil()
			s.gui.ReducedMotionEnabled = true
			s.Fx.update()
			t.expect(s.trail(s.me)).toBeNil()
		end)
		t.it("leaves nothing in the pickaxe when it goes", function()
			local s = setup()
			s.Fx.start()
			local bare = s.left(s.me)
			s.Fx.update()
			t.expect(s.left(s.me)).toBe(bare + 3) -- the light and the two ends of the trail
			s.camera.CFrame = CF.new(0, 2, 1)
			s.Fx.updateOwn()
			t.expect(s.left(s.me)).toBe(bare)
			s.camera.CFrame = CF.new(0, 2, 9)
			s.Fx.updateOwn()
			s.leave(s.me)
			t.expect(s.left(s.me)).toBe(bare)
		end)
	end)
end

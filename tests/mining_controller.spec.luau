-- MiningController: what a held button sends and shows, and when; the other players' swings.
local roblox = require("@lune/roblox")
local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local Format = require("../src/shared/Format")
local MineRules = require("../src/shared/MineRules")
local Rig = require("./helpers/rig")

local V, CF, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local STRIKE = 0.18

local function setup(options)
	options = options or {}
	local s = { sent = {}, swings = {}, sounds = {}, watched = {}, forgotten = {}, notes = {}, rises = {}, heard = {}, bar = {} }
	local world
	local space = Rig.instance("Workspace")
	local input = { TouchEnabled = options.touch or false, InputBegan = Rig.signal(), InputChanged = Rig.signal(), InputEnded = Rig.signal() }
	local beat = Rig.signal()
	local node = Rig.instance("Part", "amethyst")
	node.CFrame, node.Size, node.Position = CF.new(0, 0, -6), V.new(4, 4, 4), V.new(0, 0, -6)
	node.Color, node.Material = roblox.Color3.fromRGB(150, 70, 225), Enum.Material.Neon
	node.Parent = Rig.instance("Folder", "Nodes")
	s.node = node
	local function somebody()
		local c = Rig.character("Motor6D", Rig.instance("Folder", "Characters"))
		local root = c:FindFirstChild("HumanoidRootPart")
		root.Position = V.zero
		function c.IsDescendantOf()
			return true
		end
		return c
	end
	local function person(name)
		local p = Rig.instance("Player", name)
		p.CharacterAdded = Rig.signal()
		p.Character = somebody()
		return p
	end
	s.me, s.other, s.somebody, s.leaving = person("Me"), person("Other"), somebody, Rig.signal()
	space.CurrentCamera = { CFrame = CF.new(0, 0, options.away or 10), ScreenPointToRay = function(_, x)
		s.beside = x >= 500 -- there the ground is under the finger
		return { Origin = V.zero, Direction = V.new(0, 0, -1) }
	end }
	local ground = Rig.instance("Part", "Ground")
	ground.Parent = Rig.instance("Folder", "Land")
	function space.Raycast()
		return { Instance = if s.beside then ground else node }
	end
	function space.GetServerTimeNow()
		return 1000 + world.now
	end
	local tags = {
		HasTag = function(_, inst, tag)
			return inst == node and (tag == "OreNode" or tag == "StarHeart" and s.star == true)
		end,
		GetTagged = function(_, tag)
			return if tag == "OreNode" then { node } else {}
		end,
	}
	local function waits(modules)
		return { WaitForChild = function(_, name)
			return modules[name]
		end }
	end
	local controller
	controller, world = Client.load("src/client/MiningController.luau", {
		workspace = space,
		services = {
			CollectionService = tags,
			GuiService = { ReducedMotionEnabled = options.reduced or false },
			Players = { LocalPlayer = s.me, PlayerAdded = Rig.signal(), PlayerRemoving = s.leaving, GetPlayers = function()
				return { s.me, s.other }
			end },
			ReplicatedStorage = { WaitForChild = function()
				return waits({ Assets = Assets, Catalog = Catalog, Format = Format, MineRules = MineRules })
			end },
			RunService = { Heartbeat = beat },
			UserInputService = input,
		},
		siblings = {
			Remotes = { event = function(name)
				s.heard[name] = s.heard[name] or Rig.signal()
				return {
					OnClientEvent = s.heard[name],
					FireServer = function(_, target)
						table.insert(s.sent, { world.now, target })
					end,
				}
			end },
			MineBar = {
				struck = function(target)
					table.insert(s.bar, { world.now, target })
				end,
				hide = function()
					table.insert(s.bar, { world.now, "hide", #s.rises })
				end,
			},
			MiningPose = {
				STRIKE = STRIKE,
				swing = function(character, at)
					table.insert(s.swings, { world.now, character, at })
					return not s.noSwing
				end,
				watch = function(character)
					table.insert(s.watched, character)
				end,
				forget = function(character)
					table.insert(s.forgotten, character)
				end,
			},
			Sounds = { play = function() end, playAt = function(name, _, props)
				table.insert(s.sounds, { world.now, name, props and props.volume })
			end },
			Toasts = { rise = function(part, art, text, props)
				table.insert(s.rises, { part = part, art = art, text = text, props = props })
			end },
			Ui = { anyOpen = function()
				return false
			end, notify = function(text)
				table.insert(s.notes, text)
			end },
			FlightController = { setCruise = function() end },
		},
		globals = {
			RaycastParams = { new = function()
				return {}
			end },
			Instance = { new = function(class)
				return Rig.instance(class)
			end },
		},
	})
	controller.start()
	s.controller = controller
	world.now = 10 -- a computer has been on for longer than the cooldown
	s.world, s.input = world, input
	function s.advance(seconds)
		world.advance(seconds, function()
			beat.Fire(1 / 20)
		end)
	end
	function s.press()
		local press = { UserInputType = Enum.UserInputType.MouseButton1, UserInputState = Enum.UserInputState.Begin, Position = V.zero }
		input.InputBegan.Fire(press, false)
		return function()
			input.InputEnded.Fire(press)
		end
	end
	function s.chips()
		local folder, n = space:FindFirstChild("MiningChips"), 0
		for _, chip in if folder then folder:GetChildren() else {} do
			if chip.CFrame.Position.Y > -1000 then
				n += 1
			end
		end
		return n
	end
	function s.flashes()
		return if node:FindFirstChildOfClass("Highlight") then 1 else 0
	end
	return s
end

return function(t)
	t.describe("MiningController", function()
		t.it("swings at once; hit, flash, chips and sound come together at the strike", function()
			local s = setup()
			s.press()()
			t.expect(#s.swings).toBe(1)
			t.expect(s.swings[1][2] == s.me.Character).toBe(true)
			t.expect(s.swings[1][3].Z).toBeCloseTo(-4, 1e-5) -- the near face
			s.advance(0.15)
			t.expect(#s.sent + #s.sounds + s.chips() + s.flashes()).toBe(0)
			s.advance(0.05)
			t.expect(#s.sent).toBe(1)
			t.expect(s.sent[1][2] == s.node).toBe(true)
			t.expect(#s.sounds).toBe(1)
			t.expect(s.flashes()).toBe(1)
			t.expect(s.chips()).toBe(6)
			t.expect(s.world.warnings).toEqual({})
			s.advance(1)
			t.expect(s.chips()).toBe(0)
			t.expect(#s.sent).toBe(1)
		end)
		t.it("says to step inside the ring to who clicks the Star Heart from outside, not at every click", function()
			local s = setup()
			s.star = true
			s.press()()
			t.expect(s.notes).toEqual({}) -- in reach
			s.node.CFrame, s.node.Position = CF.new(0, 0, -40), V.new(0, 0, -40)
			s.advance(1)
			s.press()()
			s.advance(1)
			s.press()()
			t.expect(s.notes).toEqual({ "Step inside the ring to mine" })
			s.advance(5)
			s.press()()
			t.expect(#s.notes).toBe(2)
			s.star = false -- any other mineral
			s.advance(10)
			s.press()()
			t.expect(#s.notes).toBe(2)
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("says it on a touch screen only for a tap, not for a finger that turns the camera", function()
			local s = setup({ touch = true })
			s.star = true
			s.node.CFrame, s.node.Position = CF.new(0, 0, -40), V.new(0, 0, -40)
			local function touch(by)
				local finger = { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = V.zero }
				s.input.InputBegan.Fire(finger, false)
				s.advance(0.1)
				t.expect(#s.notes).toBe(0)
				finger.UserInputState = Enum.UserInputState.Change
				for _, x in { by, 0 } do -- back to where it began is still a drag
					finger.Position = V.new(x, 0, 0)
					s.input.InputChanged.Fire(finger)
				end
				s.advance(0.1)
				finger.UserInputState = Enum.UserInputState.End
				s.input.InputEnded.Fire(finger)
			end
			touch(60)
			t.expect(#s.notes).toBe(0)
			touch(3)
			t.expect(s.notes).toEqual({ "Step inside the ring to mine" })
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("strikes what is seen of the mineral, in the reach of the node itself", function()
			local s = setup()
			local shape = Rig.instance("UnionOperation", "Shape")
			shape.CFrame, shape.ExtentsCFrame, shape.Size = CF.new(9, 9, 9), CF.new(0, -1, -6), V.new(2, 2, 2)
			shape.Parent = s.node
			s.press()()
			t.expect(s.swings[1][3].Z).toBeCloseTo(-5, 1e-5)
			t.expect(s.swings[1][3].Y <= 0).toBe(true)
			s.advance(0.2)
			t.expect(s.sent[1][2] == s.node).toBe(true)
			t.expect(s.chips()).toBe(6)
			t.expect(s.node:FindFirstChildOfClass("Highlight").Adornee == shape).toBe(true)
		end)
		t.it("keeps the pace of the cooldown while held", function()
			local s = setup()
			local release = s.press()
			s.advance(3)
			release()
			for i = 2, #s.sent do
				t.expect(s.sent[i][1] - s.sent[i - 1][1] >= Catalog.constants.mineCooldown).toBe(true)
			end
			t.expect(#s.sent >= 6).toBe(true)
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("ends the hold when the release of the button is another object, or never comes", function()
			local Began, End, Mouse, Touch = Enum.UserInputState.Begin, Enum.UserInputState.End, Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch
			for name, case in {
				["another object"] = { Mouse, function(s)
					s.input.InputEnded.Fire({ UserInputType = Mouse, UserInputState = End, Position = V.zero })
				end, true },
				["a cancelled touch"] = { Touch, function(_, held)
					held.UserInputState = Enum.UserInputState.Cancel
				end, true },
				["another finger"] = { Touch, function(s)
					s.input.InputEnded.Fire({ UserInputType = Touch, UserInputState = End, Position = V.zero })
				end, false },
				["the other button"] = { Mouse, function(s)
					s.input.InputEnded.Fire({ UserInputType = Enum.UserInputType.MouseButton2, UserInputState = End, Position = V.zero })
				end, false },
			} do
				local s = setup()
				local held = { UserInputType = case[1], UserInputState = Began, Position = V.zero }
				s.input.InputBegan.Fire(held, false)
				s.advance(1)
				case[2](s, held)
				s.advance(0.3) -- a swing under way still lands
				local before = #s.sent
				s.advance(2)
				t.expect(`{name}: {#s.sent == before}`).toBe(`{name}: {case[3]}`)
			end
		end)
		t.it("leaves the hold to the first finger", function()
			local s = setup()
			local function finger()
				return { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = V.zero }
			end
			local first, second = finger(), finger()
			s.input.InputBegan.Fire(first, false)
			s.input.InputBegan.Fire(second, false)
			s.advance(1)
			s.input.InputEnded.Fire(second)
			s.advance(0.3)
			local before = #s.sent
			s.advance(2)
			t.expect(#s.sent > before).toBe(true)
			s.input.InputEnded.Fire(first)
			s.advance(0.3)
			before = #s.sent
			s.advance(2)
			t.expect(#s.sent).toBe(before)
		end)
		t.it("mines with a finger while others hold the stick and turn the camera", function()
			local function finger(x)
				return { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin, Position = V.new(x, 0, 0) }
			end
			local s = setup({ touch = true })
			local stick, camera, mining = finger(500), finger(700), finger(0)
			s.input.InputBegan.Fire(stick, true)
			s.input.InputBegan.Fire(camera, false)
			s.advance(1)
			t.expect(#s.sent).toBe(0)
			s.input.InputBegan.Fire(mining, false)
			s.advance(3)
			t.expect(#s.sent >= 6).toBe(true)
			camera.Position = V.new(800, 0, 0)
			s.input.InputChanged.Fire(camera)
			s.input.InputEnded.Fire(camera)
			local before = #s.sent
			s.advance(2)
			t.expect(#s.sent >= before + 4).toBe(true)
			-- one that turns the camera never mines, also when it comes over a mineral
			s = setup({ touch = true })
			s.input.InputBegan.Fire(camera, false)
			camera.Position = V.zero
			s.input.InputChanged.Fire(camera)
			s.advance(2)
			t.expect(#s.sent).toBe(0)
			-- the first finger's mineral is broken: the second one is free to go on elsewhere
			s = setup({ touch = true })
			local first, second = finger(0), finger(0)
			s.input.InputBegan.Fire(first, false)
			s.advance(1)
			s.node:SetAttribute("Depleted", true)
			s.advance(0.3)
			s.input.InputBegan.Fire(second, false)
			s.node:SetAttribute("Depleted", false)
			s.input.InputEnded.Fire(first)
			before = #s.sent
			s.advance(2)
			t.expect(#s.sent >= before + 4).toBe(true)
		end)
		t.it("hits every 0.43 s while held, at 60 and at 30 frames a second", function()
			for _, rate in { 60, 30 } do
				local s = setup()
				local release = s.press()
				for _ = 1, 10 * rate do
					s.advance(1 / rate) -- one frame
				end
				release()
				local pace = (s.sent[#s.sent][1] - s.sent[1][1]) / (#s.sent - 1)
				if pace < 0.43 or pace > 0.44 then
					error(`a hit every {pace} s at {rate} frames a second`, 0)
				end
			end
		end)
		t.it("keeps the server's pace over a long frame before a strike", function()
			for _, hitch in { 0.1, 0.25, 0.7 } do
				local s = setup()
				local release = s.press()
				for _ = 1, 6 do
					s.advance(0.15)
					s.world.now += hitch -- the frame in which the strike would have been
					s.advance(0.5)
				end
				release()
				s.advance(0.5)
				t.expect(#s.sent >= 5).toBe(true)
				t.expect(#s.sent).toBe(#s.swings)
				for i = 2, #s.sent do
					local gap = s.sent[i][1] - s.sent[i - 1][1]
					if gap < Catalog.constants.mineCooldown then
						error(`hitch {hitch}: hits {gap} s apart`, 0)
					end
				end
			end
		end)
		t.it("mines nothing in a fight, and points at nothing the gun would have to wait for", function()
			local s = setup()
			t.expect(s.controller.isMiningTarget(V.zero)).toBe(true)
			s.me.Character:SetAttribute("Fighting", "crystal")
			t.expect(s.controller.isMiningTarget(V.zero)).toBe(false)
			local release = s.press()
			s.advance(1)
			t.expect(#s.swings + #s.sent + #s.sounds).toBe(0)
			-- afterwards the held button goes on mining
			s.me.Character:SetAttribute("Fighting", nil)
			s.advance(0.5)
			release()
			t.expect(#s.sent >= 1).toBe(true)
		end)
		t.it("lets a swing go that a fight or a step out of range cuts off", function()
			for _, how in { "fight", "range" } do
				local s = setup()
				s.press()()
				s.advance(0.05)
				if how == "fight" then
					s.me.Character:SetAttribute("Fighting", "crystal")
				else
					s.me.Character:FindFirstChild("HumanoidRootPart").Position = V.new(0, 0, 9)
				end
				s.advance(0.5)
				t.expect(#s.swings).toBe(1)
				t.expect(#s.sent + #s.sounds + s.chips() + s.flashes()).toBe(0)
			end
		end)
		t.it("only sends the hit when there was no swing (it ends the meditation)", function()
			local s = setup()
			s.noSwing = true
			s.press()()
			s.advance(0.2)
			t.expect(#s.sent).toBe(1)
			t.expect(#s.sounds + s.chips() + s.flashes()).toBe(0)
		end)
		t.it("sends nothing for somebody who died in the swing", function()
			local s = setup()
			s.press()()
			s.me.Character:FindFirstChildOfClass("Humanoid").Health = 0
			s.advance(0.5)
			t.expect(#s.sent).toBe(0)
		end)
		t.it("throws 3 chips on touch and none under ReducedMotion", function()
			for _, case in { { { touch = true }, 3 }, { { reduced = true }, 0 } } do
				local s = setup(case[1])
				s.press()()
				s.advance(0.2)
				t.expect(s.chips()).toBe(case[2])
				t.expect(#s.sent).toBe(1)
			end
		end)
	end)

	t.describe("What a broken node gave", function()
		t.it("rises over the node, with its picture", function()
			local s = setup()
			s.press()()
			s.advance(0.3)
			local mineral = next(Catalog.minerals)
			s.heard.MineResult.Fire({ mineralId = mineral, gained = 3, planetId = "crystal", fragment = true })
			s.heard.MineResult.Fire({ energy = 2, planetId = "crystal" })
			t.expect(#s.rises).toBe(3)
			t.expect({ s.rises[1].text, s.rises[2].text, s.rises[3].text }).toEqual({
				"+3 " .. Catalog.minerals[mineral].name, "Blueprint fragment!", "+2 Energy Crystal",
			})
			for _, rise in s.rises do
				t.expect(rise.part == s.node).toBe(true)
				t.expect(Assets.art[rise.art] or Assets.icons[rise.art]).toBeTruthy()
			end
			-- a line higher whatever the distance, not some studs
			t.expect(s.rises[2].props.above).toBe(s.rises[1].props.above)
			t.expect({ s.rises[1].props.line or 0, s.rises[2].props.line }).toEqual({ 0, 1 })
			t.expect(s.world.warnings).toEqual({})
		end)
	end)

	t.describe("The bar over the mineral", function()
		t.it("hears of each own strike as it lands, and is gone before the gain rises", function()
			local s = setup()
			s.press()()
			s.advance(0.15)
			t.expect(s.bar).toEqual({})
			s.advance(0.15)
			t.expect(#s.bar).toBe(1)
			t.expect(s.bar[1][1]).toBe(s.sent[1][1])
			t.expect(s.bar[1][2] == s.node).toBe(true)
			s.heard.MineResult.Fire({ mineralId = "quartz", gained = 1, planetId = "crystal" })
			t.expect(s.bar[2][2]).toBe("hide")
			t.expect(s.bar[2][3]).toBe(0) -- nothing had risen by then
			t.expect(#s.rises).toBe(1)
		end)
	end)

	t.describe("The other players' swings", function()
		local function hit(s, at)
			s.other.Character:SetAttribute("MineSpot", V.new(0, 0, -4))
			s.other.Character:SetAttribute("MineAt", at or 1000 + s.world.now)
		end
		t.it("are shown at the server's word, with chips and a quieter sound", function()
			local s = setup()
			t.expect(#s.watched).toBe(2)
			s.advance(1)
			hit(s)
			t.expect(#s.swings).toBe(1)
			t.expect(s.swings[1][2] == s.other.Character).toBe(true)
			s.advance(0.2)
			t.expect(s.chips()).toBe(6)
			t.expect(s.sounds[1][3]).toBe(0.45)
			t.expect(#s.sent).toBe(0)
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("throw their chips also from a shape that reaches far beyond the part it is clicked by", function()
			local s = setup()
			local shape = Rig.instance("UnionOperation", "Shape")
			shape.CFrame, shape.ExtentsCFrame, shape.Size = CF.new(), CF.new(5, 0, -6), V.new(4, 4, 4)
			shape.Parent = s.node
			s.other.Character:SetAttribute("MineSpot", V.new(7, 0, -6)) -- 5 studs from the node
			s.other.Character:SetAttribute("MineAt", 1000 + s.world.now)
			s.advance(0.2)
			t.expect(s.chips()).toBe(6)
		end)
		t.it("are not shown from afar, long afterwards, or twice for the own character", function()
			local s = setup({ away = 200 })
			hit(s)
			t.expect(#s.swings).toBe(0)
			s = setup()
			hit(s, 990)
			s.me.Character:SetAttribute("MineSpot", V.new(0, 0, -4))
			s.me.Character:SetAttribute("MineAt", 1000)
			t.expect(#s.swings).toBe(0)
		end)
		t.it("are not shown of a fighter, and without effects if there was no swing", function()
			local s = setup()
			s.other.Character:SetAttribute("Fighting", "crystal")
			hit(s)
			s.advance(0.3)
			t.expect(#s.swings + #s.sounds + s.chips()).toBe(0)
			s = setup()
			s.noSwing = true
			hit(s)
			s.advance(0.3)
			t.expect(#s.sounds + s.chips()).toBe(0)
			s = setup() -- the fight begins in the swing
			hit(s)
			s.other.Character:SetAttribute("Fighting", "crystal")
			s.advance(0.3)
			t.expect(#s.sounds + s.chips()).toBe(0)
		end)
		t.it("are watched on the character a player has now, and no longer once they are gone", function()
			local s = setup()
			local first, second = s.other.Character, s.somebody()
			local function live(character)
				return character:GetAttributeChangedSignal("MineAt").live + character.Destroying.live
			end
			t.expect(live(first)).toBe(2)
			s.other.Character = second
			s.other:GetPropertyChangedSignal("Character").Fire()
			s.other.CharacterAdded.Fire(second)
			t.expect({ live(first), live(second) }).toEqual({ 0, 2 })
			t.expect(#s.watched).toBe(3)
			t.expect(#s.forgotten == 1 and s.forgotten[1] == first).toBe(true)
			s.leaving.Fire(s.other)
			t.expect(live(second)).toBe(0)
			t.expect(#s.forgotten == 2 and s.forgotten[2] == second).toBe(true)
			s.me.Character:Destroy()
			t.expect(#s.forgotten).toBe(3)
			s.leaving.Fire(s.me)
			t.expect(#s.forgotten).toBe(3)
			t.expect(s.world.warnings).toEqual({})
		end)
		t.it("are silent while the own pickaxe sounds", function()
			local s = setup()
			s.press()()
			s.advance(0.2)
			hit(s)
			s.advance(0.3)
			t.expect(#s.sounds).toBe(1)
		end)
	end)
end

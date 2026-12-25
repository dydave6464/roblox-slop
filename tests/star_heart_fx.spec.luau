-- What a client shows of the Star Heart: its parts grow, crack, break off and burst; the line and the reward.
local roblox = require("@lune/roblox")
local Client = require("./helpers/map_client")

local V, CF = roblox.Vector3, roblox.CFrame
local FOOT = V.new(1000, 640, -2000)

local function start(options)
	options = options or {}
	local w = Client.new({ width = options.width or 1280, height = options.height or 662, touch = options.touch, stubs = {
		Sounds = { play = function(name)
			table.insert(options.heard or {}, name)
		end, playAt = function(name)
			table.insert(options.heard or {}, name)
		end },
		ArenaUi = { tell = function(_, _, say)
			options.say = say
		end },
	} })
	w.guiService.ReducedMotionEnabled = options.calm or false
	local env = getfenv(w.load("UiKit").text)
	env.workspace.GetServerTimeNow = function()
		return w.now
	end
	w.Ui = w.load("Ui")
	w.banners = {}
	w.Ui.banner = function(props)
		table.insert(w.banners, props)
	end
	w.fx = w.load("StarHeartFx")
	w.fx.start()
	-- the node as the server makes it, with two parts of each group
	function w.grow(attributes)
		local node = w.newInstance("Part", "StarHeart", w.newInstance("Folder", "World"))
		node.Size, node.CFrame, node.Position = V.new(12, 38, 12), CF.new(FOOT + V.new(0, 19, 0)), FOOT + V.new(0, 19, 0)
		local model = w.newInstance("Model", "StarHeart", node)
		w.parts = {}
		for _, name in { "Heart", "Piece1", "Piece2", "Piece3", "Crack" } do
			local group = if string.find(name, "Piece") then w.newInstance("Model", name, model) else model
			for i = 1, 2 do
				local part = w.newInstance("Part", if group == model then name else "Shard", group)
				part.CFrame, part.Size = CF.new(FOOT + V.new(i, 10 * i, 0)), V.new(2, 4, 2)
				part.Transparency = if name == "Crack" then 1 else 0
				table.insert(w.parts, { group = name, part = part, at = part.CFrame.Position })
			end
		end
		for name, value in { Left = 1, Stage = 0, Together = 0, StartsAt = w.now } do
			node:SetAttribute(name, if attributes and attributes[name] ~= nil then attributes[name] else value)
		end
		w.node = node
		getfenv(w.fx.start).task.spawn(function()
			w.collection:AddTag(node, "StarHeart")
		end)
		return node
	end
	function w.run(seconds)
		for _ = 1, math.ceil(seconds * 20) do
			w.advance(0.05)
			w.heartbeat:Fire(0.05)
		end
	end
	function w.seen(group)
		local n = 0
		for _, one in w.parts do
			n += if one.group == group and one.part.Transparency < 0.95 then 1 else 0
		end
		return n
	end
	return w
end

return function(t)
	local function clean(w)
		t.expect(w.warnings).toEqual({})
		t.expect(w.errors).toEqual({})
	end

	t.describe("StarHeartFx", function()
		t.it("grows from the floor to its own size and place", function()
			local w = start()
			w.grow()
			w.run(0.1)
			t.expect(w.parts[1].part.Size.Y < 2).toBe(true)
			w.run(3)
			for _, one in w.parts do
				t.expect((one.part.CFrame.Position - one.at).Magnitude < 0.01).toBe(true)
				if one.group ~= "Crack" then
					t.expect(one.part.Size.Y).toBeCloseTo(4, 1e-3)
				end
			end
			clean(w)
		end)

		t.it("is there at once for who comes later, without the pieces that are off", function()
			local w = start()
			w.grow({ Stage = 2, Left = 0.4, StartsAt = -100 })
			w.run(0.1)
			t.expect(w.parts[1].part.Size.Y).toBe(4)
			t.expect({ w.seen("Heart"), w.seen("Piece1"), w.seen("Piece2"), w.seen("Piece3") }).toEqual({ 2, 0, 0, 2 })
			t.expect(w.seen("Crack") >= 1).toBe(true)
		end)

		t.it("shows more cracks the less is left", function()
			local w = start()
			local node = w.grow({ StartsAt = -100 })
			t.expect(w.seen("Crack")).toBe(0)
			node:SetAttribute("Left", 0.6)
			t.expect(w.seen("Crack")).toBe(1)
			node:SetAttribute("Left", 0.1)
			t.expect(w.seen("Crack")).toBe(2)
		end)

		t.it("throws a piece off, and all of it at the end", function()
			local heard = {}
			local w = start({ heard = heard })
			local node = w.grow({ StartsAt = -100 })
			node:SetAttribute("Stage", 1)
			w.run(0.4)
			t.expect(w.seen("Piece1")).toBe(2)
			t.expect((w.parts[3].part.CFrame.Position - w.parts[3].at).Magnitude > 3).toBe(true)
			t.expect(table.find(heard, "ore_break") ~= nil).toBe(true)
			w.run(1.5)
			t.expect({ w.seen("Heart"), w.seen("Piece1"), w.seen("Piece2") }).toEqual({ 2, 0, 2 })
			node:SetAttribute("Broken", true)
			w.run(2)
			t.expect({ w.seen("Heart"), w.seen("Piece2"), w.seen("Piece3"), w.seen("Crack") }).toEqual({ 0, 0, 0, 0 })
			w.collection:RemoveTag(node, "StarHeart")
			w.run(0.5)
			clean(w)
		end)

		t.it("bursts in a light one can see through: it is as large as the arena's middle", function()
			local w, from = start(), {}
			local node = w.grow({ StartsAt = -100 })
			getfenv(w.fx.start).TweenInfo = { new = function()
				local ball = w.made.Part
				if ball and ball.Name == "StarHeartFlash" then
					table.insert(from, ball.Transparency)
				end
			end }
			node:SetAttribute("Broken", true)
			t.expect(#from).toBe(1)
			t.expect(from[1] >= 0.5).toBe(true)
			clean(w)
		end)

		t.it("sounds, flashes and counts once, however often the player has come back to it", function()
			local heard = {}
			local w = start({ heard = heard })
			local node = w.grow({ StartsAt = -100, Together = 2 })
			local function labels()
				local n = 0
				for _, child in node:GetChildren() do
					n += if child.Name == "Together" then 1 else 0
				end
				return n
			end
			for stage = 1, 3 do
				w.collection:RemoveTag(node, "StarHeart") -- too far away
				t.expect(labels()).toBe(0)
				node:SetAttribute("Left", 1 - stage / 10)
				w.run(0.2)
				getfenv(w.fx.start).task.spawn(function()
					w.collection:AddTag(node, "StarHeart")
				end)
				t.expect(labels()).toBe(1)
				table.clear(heard)
				node:SetAttribute("Stage", stage)
				w.run(0.2)
				t.expect(heard).toEqual({ "ore_break" })
			end
			table.clear(heard)
			node:SetAttribute("Broken", true)
			t.expect(heard).toEqual({ "meteor_impact", "ore_break" })
			clean(w)
		end)

		t.it("leaves its parts as the server made them when the player goes away, whatever they were doing", function()
			for _, case in {
				{ name = "growing", seconds = 0.5 },
				{ name = "a piece in the air", seconds = 0.3, Stage = 1, Left = 0.5, StartsAt = -100 },
				{ name = "sinking", seconds = 1, Gone = true, Left = 0.5, StartsAt = -100 },
				{ name = "broken", seconds = 3, Broken = true, Left = 0, StartsAt = -100 },
			} do
				local w = start()
				local node = w.grow({ StartsAt = case.StartsAt })
				for _, name in { "Left", "Stage", "Gone", "Broken" } do
					node:SetAttribute(name, if case[name] == nil then node:GetAttribute(name) else case[name])
				end
				w.run(case.seconds)
				w.collection:RemoveTag(node, "StarHeart")
				w.run(0.5)
				for _, one in w.parts do
					local part = one.part
					local whole = (part.CFrame.Position - one.at).Magnitude < 1e-3 and (part.Size - V.new(2, 4, 2)).Magnitude < 1e-3
						and part.Transparency == (if one.group == "Crack" then 1 else 0)
					t.expect(`{case.name}, {one.group}: {whole}`).toBe(`{case.name}, {one.group}: true`)
				end
				clean(w)
			end
		end)

		t.it("does not end a second time for who comes back, or only comes, when it is over", function()
			for _, how in { "Broken", "Gone" } do
				for _, back in { true, false } do
					local heard, options = {}, {}
					options.heard = heard
					local w = start(options)
					local node = w.grow({ StartsAt = -100, Together = 2 })
					local light = w.newInstance("PointLight", "PointLight", w.newInstance("Attachment", "Glow", node))
					light.Enabled = true
					if back then
						node:SetAttribute(how, true)
						w.run(1)
					end
					w.collection:RemoveTag(node, "StarHeart")
					node:SetAttribute(how, true)
					w.run(0.2)
					table.clear(heard)
					w.made.Part = nil
					getfenv(w.fx.start).task.spawn(function()
						w.collection:AddTag(node, "StarHeart")
					end)
					for _ = 1, 20 do
						for _, group in { "Heart", "Piece1", "Piece2", "Piece3", "Crack" } do
							t.expect(w.seen(group)).toBe(0)
						end
						w.run(0.1)
					end
					t.expect(heard).toEqual({})
					t.expect(w.made.Part).toBeNil() -- no flash
					t.expect(light.Enabled).toBe(false)
					t.expect(node:FindFirstChild("Together").Enabled).toBe(false)
					t.expect(options.say()).toBeNil()
					clean(w)
				end
			end
		end)

		t.it("sinks back when the time is over", function()
			local w = start()
			local node = w.grow({ StartsAt = -100 })
			node:SetAttribute("Gone", true)
			w.run(3)
			t.expect(w.parts[1].part.CFrame.Position.Y < FOOT.Y - 20).toBe(true)
			clean(w)
		end)

		t.it("moves nothing with Reduced Motion", function()
			local w = start({ calm = true })
			local node = w.grow()
			w.run(0.1)
			t.expect(w.parts[1].part.Size.Y).toBe(4)
			node:SetAttribute("Stage", 1)
			t.expect(w.seen("Piece1")).toBe(0)
			node:SetAttribute("Gone", true)
			t.expect(w.seen("Heart")).toBe(0)
			clean(w)
		end)

		t.it("says how many mine together, from two on", function()
			local options = {}
			local w = start(options)
			t.expect(options.say()).toBeNil()
			local node = w.grow({ StartsAt = -100, Together = 1 })
			local label = node:FindFirstChild("Together")
			t.expect(label.Enabled).toBe(false)
			t.expect(options.say()).toBe("Star Heart 100%")
			node:SetAttribute("Together", 3)
			node:SetAttribute("Left", 0.634)
			t.expect(label.Enabled).toBe(true)
			t.expect(label:FindFirstChild("Words").Text).toBe("Together x3")
			t.expect(options.say()).toBe("Star Heart 64% - Together x3")
			node:SetAttribute("Broken", true)
			t.expect(label.Enabled).toBe(false)
			t.expect(options.say()).toBeNil()
		end)

		t.it("finds the groups in an artist's model too", function()
			local w = start()
			local model = w.newInstance("Model", "StarHeart")
			local mesh = w.newInstance("MeshPart", "Piece2", model)
			local deep = w.newInstance("MeshPart", "Mesh", w.newInstance("Model", "Crack", model))
			local other = w.newInstance("MeshPart", "Base", model)
			local tip = w.newInstance("MeshPart", "Crack_Tip", model)
			local found = {}
			for _, part in { mesh, deep, tip, other } do
				table.insert(found, (w.fx.groupOf(part, model)))
			end
			t.expect(found).toEqual({ "Piece2", "Crack", "Crack", "Heart" })
		end)

		t.it("shows the artist's light from the start, brighter from the root to the tips as it wears down", function()
			local w = start()
			local node = w.newInstance("Part", "StarHeart", w.newInstance("Folder", "World"))
			node.Size, node.CFrame, node.Position = V.new(16, 38, 16), CF.new(FOOT + V.new(0, 19, 0)), FOOT + V.new(0, 19, 0)
			local model, parts = w.newInstance("Model", "StarHeart", node), {}
			for _, name in { "Crack_Tip", "Crack", "Heart", "Crack_Deep", "Piece1", "Piece2", "Piece3" } do
				local part = w.newInstance("MeshPart", name, model)
				part.CFrame, part.Size, part.Transparency = CF.new(FOOT + V.new(1, 10, 0)), V.new(20, 30, 20), 0
				parts[name] = part
			end
			for name, value in { Left = 1, Stage = 0, Together = 0, StartsAt = w.now } do
				node:SetAttribute(name, value)
			end
			getfenv(w.fx.start).task.spawn(function()
				w.collection:AddTag(node, "StarHeart")
			end)
			local function light()
				return { parts.Crack_Deep.Transparency, parts.Crack.Transparency, parts.Crack_Tip.Transparency }
			end
			local first = light()
			t.expect(first[1]).toBe(0)
			t.expect(first[2] > 0 and first[2] < first[3] and first[3] < 0.8).toBe(true)
			w.run(3)
			t.expect(parts.Crack_Tip.Size.Y).toBeCloseTo(30, 1e-3)
			node:SetAttribute("Left", 0.5)
			local half = light()
			t.expect(half[2] < first[2] and half[3] == first[3]).toBe(true)
			node:SetAttribute("Left", 0)
			t.expect(light()).toEqual({ 0, 0, 0 })
			node:SetAttribute("Broken", true)
			w.run(2)
			for _, part in parts do
				t.expect(part.Transparency).toBe(1)
			end
			clean(w)
		end)

		t.it("shows what was given", function()
			local w = start()
			w.fire("StarHeartPaid", { coins = 8200, mineralId = "glowing_crystal", minerals = 5, energy = 3, spins = 1, planetId = "crystal" })
			t.expect(w.banners[1].text).toBe("+8.2K Coins, 5 Glowing Crystal, 3 Energy Crystals, 1 spin")
			w.fire("StarHeartPaid", { coins = 100, mineralId = "glowing_crystal", minerals = 0, energy = 3, spins = 0, fragments = 1, planetId = "crystal" })
			t.expect(w.banners[2].title).toBe("Lucky find!")
			t.expect(w.banners[2].text).toBe("+100 Coins, 3 Energy Crystals, blueprint fragment")
			w.fire("StarHeartPaid", "nonsense")
			t.expect(#w.banners).toBe(2)
			clean(w)
		end)
	end)
end

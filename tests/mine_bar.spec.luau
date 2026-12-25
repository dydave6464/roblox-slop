-- The bar over the mineral being mined (src/client/MineBar), and what a node is for a player (MineRules).
local roblox = require("@lune/roblox")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local MineRules = require("../src/shared/MineRules")
local Profile = require("../src/shared/Profile")

local V, CF = roblox.Vector3, roblox.CFrame

local function setup(attributes, pickaxe, screen)
	screen = screen or { 1280, 662, false, 1 }
	local w = Client.new({ width = screen[1], height = screen[2], touch = screen[3] })
	w.load("Ui").setUiSize(screen[4])
	w.load("State").start()
	local MineBar = w.load("MineBar")
	MineBar.start()
	local profile = Profile.new()
	profile.pickaxe = pickaxe or "rusty"
	w.fire("Profile", profile)
	local root = w.newInstance("Part", "HumanoidRootPart", w.newInstance("Model", "Me"))
	root.Position = V.new(0, 3, 5)
	w.player.Character = root.Parent
	local s = { w = w, MineBar = MineBar, profile = profile, root = root }
	function s.node(given, size, at)
		local node = w.newInstance("Part", "Node")
		node.Size, node.CFrame = size or V.new(4, 6, 4), at or CF.new(0, 3, 0)
		for key, value in given do
			node:SetAttribute(key, value)
		end
		node.Position = node.CFrame.Position
		return node
	end
	s.target = s.node(attributes or { MineralId = "amethyst", PlanetId = "crystal" })
	function s.bar()
		local gui = w.find("MineBar")
		return if gui and gui.Enabled then gui else nil
	end
	function s.text(name)
		local label = w.find("MineBar", "Root", name)
		return if label.Visible then label.Text else nil
	end
	function s.share()
		return w.find("MineBar", "Root", "Health", "Fill").Size.X.Scale
	end
	-- a hit the server counts
	function s.hit(share, node)
		node = node or s.target
		MineBar.struck(node)
		node:SetAttribute("HealthFraction", share)
	end
	return s
end

local function clean(t, s)
	t.expect(table.concat(s.w.errors, "; ")).toBe("")
	t.expect(table.concat(s.w.warnings, "; ")).toBe("")
end

return function(t)
	t.describe("MineRules", function()
		t.it("says which pickaxe a node needs, when it takes longer than 45 seconds", function()
			local health = {}
			for id, mineral in Catalog.minerals do
				health[id] = mineral.health
			end
			t.expect(MineRules.betterPickaxe(health.quartz, "rusty")).toBeNil()
			t.expect(MineRules.seconds(health.amethyst, "rusty")).toBeCloseTo(69 * 0.43, 1e-6)
			t.expect(MineRules.betterPickaxe(health.amethyst, "rusty")).toBeNil()
			t.expect(MineRules.betterPickaxe(health.glowing_crystal, "rusty")).toBe("iron") -- too slow as well, but steel is locked
			t.expect(MineRules.betterPickaxe(health.glowing_crystal, "iron")).toBe("steel")
			t.expect(MineRules.betterPickaxe(health.glowing_crystal, "steel")).toBeNil()
		end)
		t.it("knows a pickaxe for everything there is: the next one that the shop sells the player", function()
			local all = {}
			for _, mineral in Catalog.minerals do
				table.insert(all, mineral.health)
			end
			for _, planet in Catalog.planets do
				table.insert(all, planet.energyNodeHealth)
			end
			for _, health in all do
				for i, own in Catalog.pickaxeOrder do
					local better = MineRules.betterPickaxe(health, own)
					if MineRules.seconds(health, own) > MineRules.HARD_SECONDS then
						t.expect(better).toBe(Catalog.pickaxeOrder[i + 1])
						t.expect(better ~= nil).toBe(true)
					else
						t.expect(better).toBeNil()
					end
				end
			end
		end)
		t.it("names a node, and nothing that does not exist", function()
			t.expect({ MineRules.health("crystal", "quartz") }).toEqual({ 20, "Quartz" })
			t.expect({ MineRules.health("crystal", nil) }).toEqual({ 40, "Energy Crystal" })
			t.expect(MineRules.health("crystal", "bogus")).toBeNil()
			t.expect(MineRules.health(nil, nil)).toBeNil()
		end)
		-- { x, mineral id or attributes }
		local function field(list)
			local nodes = {}
			for i, one in list do
				local given = if type(one[2]) == "string" then { MineralId = one[2], PlanetId = "crystal" } else one[2]
				nodes[i] = { CFrame = CF.new(one[1], 0, 0), Size = V.new(4, 4, 4), GetAttribute = function(_self, name)
					return given[name]
				end }
			end
			return nodes
		end
		local function easiest(pickaxe, most, list)
			local p = Profile.new()
			p.pickaxe = pickaxe
			local nodes = field(list)
			local node, mineral, nearest = MineRules.easiest(nodes, V.zero, p, most)
			return node and table.find(nodes, node), mineral, nearest
		end
		t.it("finds the nearest that breaks soon, and without one the quickest that is not too hard", function()
			local all = { { 10, "glowing_crystal" }, { 20, "amethyst" }, { 60, "quartz" }, { 50, "quartz" }, { 90, "quartz" } }
			t.expect({ easiest("rusty", nil, all) }).toEqual({ 4, "quartz", 8 })
			t.expect({ easiest("iron", nil, all) }).toEqual({ 2, "amethyst", 8 }) -- 7 seconds
			t.expect({ easiest("rusty", 40, all) }).toEqual({ 2, "amethyst", 8 }) -- 30 seconds
			t.expect({ easiest("rusty", 15, all) }).toEqual({ nil, nil, 8 })
			t.expect({ easiest("rusty", nil, { { 10, "glowing_crystal" } }) }).toEqual({ nil, nil, 8 })
			t.expect({ easiest("rusty", nil, {}) }).toEqual({ nil, nil, math.huge })
		end)
		t.it("offers nothing that is mined out, hidden, or on a planet that is locked", function()
			t.expect({ easiest("rusty", nil, {
				{ 10, { MineralId = "quartz", PlanetId = "crystal", Depleted = true } },
				{ 20, { MineralId = "quartz", PlanetId = "crystal", Hidden = true } },
				{ 15, { MineralId = "basalt", PlanetId = "volcanic" } },
				{ 70, { PlanetId = "crystal" } },
				{ 80, "quartz" },
			}) }).toEqual({ 4, nil, 8 }) -- an Energy Crystal; and they do stand at a mineral
		end)
		t.it("calls a mineral by its colour, one for each on a planet", function()
			t.expect(MineRules.called("quartz")).toBe("white Quartz")
			t.expect(MineRules.called("blue_ice")).toBe("Blue Ice")
			local seen = {}
			for id, mineral in Catalog.minerals do
				local name = MineRules.called(id)
				if name ~= mineral.name then
					local key = `{mineral.planet} {string.match(name, "^%S+")}`
					t.expect(seen[key]).toBeNil()
					seen[key] = true
				end
			end
		end)
	end)

	t.describe("The bar of the mineral being mined", function()
		t.it("comes with the server's first answer, names the mineral and follows", function()
			local s = setup()
			s.MineBar.struck(s.target)
			t.expect(s.w.find("MineBar")).toBeNil() -- a refused hit shows none
			s.hit(0.8)
			t.expect(s.bar().Adornee == s.target).toBe(true)
			t.expect(s.text("Name")).toBe("Amethyst")
			t.expect(s.text("Hard")).toBeNil()
			t.expect(s.share()).toBeCloseTo(0.8, 1e-6)
			s.hit(0.5)
			t.expect(s.share()).toBeCloseTo(0.5, 1e-6)
			clean(t, s)
		end)
		t.it("says what is too hard and which pickaxe comes next, until the player has one that fits", function()
			local s = setup({ MineralId = "glowing_crystal", PlanetId = "crystal" })
			s.hit(0.99)
			t.expect(s.text("Hard")).toBe("Too hard for your pickaxe")
			t.expect(s.text("Better")).toBe("Get the Iron Pickaxe")
			s.profile.pickaxe = "steel"
			s.w.fire("Profile", s.profile)
			s.hit(0.98)
			t.expect(s.text("Hard")).toBeNil()
			clean(t, s)
		end)
		t.it("a notice names what is easy there, at most once a minute", function()
			local s = setup({ MineralId = "glowing_crystal", PlanetId = "crystal" })
			local quartz = s.node({ MineralId = "quartz", PlanetId = "crystal" }, nil, CF.new(60, 3, 0))
			s.w.collection:AddTag(quartz, "OreNode")
			s.w.collection:AddTag(s.target, "OreNode")
			local told = {}
			s.w.load("Toasts").notify = function(text, kind)
				table.insert(told, { text, kind })
			end
			s.MineBar.struck(s.target)
			t.expect(#told).toBe(0) -- the server may refuse the hit
			s.hit(0.99)
			local first = { "Too hard for your pickaxe! Try the white Quartz.", "answer" }
			t.expect(told).toEqual({ first })
			for i = 1, 59 do
				s.w.advance(1)
				s.hit(0.99 - i / 1000)
			end
			t.expect(#told).toBe(1)
			quartz:SetAttribute("Depleted", true)
			s.w.advance(1.1)
			s.hit(0.9)
			t.expect(told[2]).toEqual({ "Too hard for your pickaxe! Get the Iron Pickaxe.", "answer" })
			clean(t, s)
			-- half a minute is long, but not too long
			s = setup()
			s.w.load("Toasts").notify = function(text)
				error(text)
			end
			s.hit(0.99)
			clean(t, s)
		end)
		t.it("is for the own target only", function()
			local s = setup()
			local other = s.node({ MineralId = "quartz", PlanetId = "crystal" })
			other:SetAttribute("HealthFraction", 0.5)
			t.expect(s.bar()).toBeNil()
			s.hit(0.8)
			s.hit(0.4, other)
			t.expect(s.bar().Adornee == other).toBe(true)
			t.expect(s.text("Name")).toBe("Quartz")
			s.target:SetAttribute("HealthFraction", 0.2) -- somebody else goes on there
			t.expect(s.share()).toBeCloseTo(0.4, 1e-6)
		end)
		t.it("listens to the message for a node each visitor has for themselves", function()
			local s = setup({ ByVisitor = true })
			s.w.fire("MineHealth", s.target, 0.7)
			t.expect(s.bar()).toBeNil()
			s.MineBar.struck(s.target)
			s.w.fire("MineHealth", s.target, 0.6)
			t.expect(s.text("Name")).toBe("Glowing Crystal")
			t.expect(s.share()).toBeCloseTo(0.6, 1e-6)
			s.w.fire("MineHealth", nil, 0.5)
			s.w.fire("MineHealth", s.target, "x")
			t.expect(s.share()).toBeCloseTo(0.6, 1e-6)
			clean(t, s)
		end)
		t.it("goes when the mineral breaks, also by somebody else, and stays away when it is back", function()
			local s = setup()
			s.hit(0.1)
			s.target:SetAttribute("HealthFraction", 0)
			t.expect(s.bar()).toBeNil()
			s.target:SetAttribute("HealthFraction", 1)
			t.expect(s.bar()).toBeNil()
			s.hit(0.9)
			t.expect(s.bar() ~= nil).toBe(true)
			s.MineBar.hide() -- the "+3" is on its way
			t.expect(s.bar()).toBeNil()
			clean(t, s)
		end)
		t.it("goes three seconds after the last own hit, not before", function()
			local s = setup()
			s.hit(0.9)
			s.w.advance(2)
			s.hit(0.8)
			s.w.advance(2.5)
			s.target:SetAttribute("HealthFraction", 0.7) -- others do not keep it
			t.expect(s.bar() ~= nil).toBe(true)
			s.w.advance(0.6)
			t.expect(s.bar()).toBeNil()
			s.hit(0.6)
			s.w.advance(2.9)
			t.expect(s.bar() ~= nil).toBe(true)
			s.w.advance(0.2)
			t.expect(s.bar()).toBeNil()
			clean(t, s)
		end)
		t.it("goes as soon as the player is out of reach, and comes again", function()
			local s = setup()
			s.hit(0.9)
			s.root.Position = V.new(0, 3, 13.9) -- 11.9 from its side
			s.w.advance(0.3)
			t.expect(s.bar() ~= nil).toBe(true)
			s.root.Position = V.new(0, 3, 14.1)
			s.w.advance(0.2)
			t.expect(s.bar()).toBeNil()
			s.root.Position = V.new(0, 3, 5)
			s.hit(0.8)
			t.expect(s.bar() ~= nil).toBe(true)
			s.w.player.Character = nil
			s.w.advance(0.2)
			t.expect(s.bar()).toBeNil()
			clean(t, s)
		end)
		t.it("is made once and costs a frame nothing", function()
			local s = setup()
			s.hit(0.9)
			local gui, made = s.w.find("MineBar"), #s.w.find("MineBar"):GetDescendants()
			for i = 1, 20 do
				local node = s.node({ MineralId = if i % 2 == 0 then "quartz" else "glowing_crystal", PlanetId = "crystal" })
				s.hit(0.9, node)
				s.hit(0.8, node)
			end
			local n = 0
			for _, child in gui.Parent:GetChildren() do
				n += if child.Name == "MineBar" then 1 else 0
			end
			t.expect(n).toBe(1)
			t.expect(#gui:GetDescendants()).toBe(made)
			local source = require("@lune/fs").readFile("src/client/MineBar.luau")
			t.expect(string.find(source, "Heartbeat") or string.find(source, "RenderStepped") or string.find(source, "Tween")).toBeNil()
		end)
		t.it("outlives the player's death, and is made again if it is gone all the same", function()
			local s = setup()
			s.hit(0.9)
			t.expect(s.bar().ResetOnSpawn).toBe(false)
			s.bar():Destroy()
			s.hit(0.8)
			t.expect(s.text("Name")).toBe(Catalog.minerals.amethyst.name)
			t.expect(s.share()).toBeCloseTo(0.8, 1e-6)
			clean(t, s)
		end)
		t.it("stands over the node, but in sight at a tall one", function()
			local s = setup()
			s.hit(0.9)
			t.expect(s.bar().StudsOffsetWorldSpace.Y).toBeCloseTo(5, 1e-4)
			local lying = s.node({ MineralId = "quartz", PlanetId = "crystal" }, V.new(8, 2, 2), CF.new(0, 4, 0) * CF.Angles(0, 0, math.pi / 2))
			s.hit(0.9, lying)
			t.expect(s.bar().StudsOffsetWorldSpace.Y).toBeCloseTo(6, 1e-4)
			local rock = s.node({ ByVisitor = "uncommon" }, V.new(20, 30, 20), CF.new(0, 6, 0))
			s.MineBar.struck(rock)
			s.w.fire("MineHealth", rock, 0.9)
			t.expect(s.bar().StudsOffsetWorldSpace.Y).toBeCloseTo(4, 1e-4)
			clean(t, s)
		end)
		for _, screen in { { 1280, 662, false, 1 }, { 1024, 710, true, 1 }, { 800, 302, true, 1 }, { 640, 302, true, 0.9 }, { 640, 302, true, 1.15 } } do
			t.it(`has room for every name at {screen[1]}, size {screen[4]}`, function()
				local s = setup(nil, "rusty", screen)
				local Ui = s.w.load("Ui")
				local view = Ui.view()
				for id in Catalog.minerals do
					s.hit(0.5, s.node({ MineralId = id, PlanetId = "crystal" }))
					local gui, root = s.bar(), s.w.find("MineBar", "Root")
					t.expect(math.abs(gui.Size.X.Offset - root.Size.X.Offset * view.scale) < 1).toBe(true)
					local last = 0
					for _, name in { "Hard", "Better", "Name", "Health" } do
						local line = root:FindFirstChild(name)
						if line.Visible then
							t.expect(line.Position.Y.Offset >= last).toBe(true)
							last = line.Position.Y.Offset + line.Size.Y.Offset
							if line.ClassName == "TextLabel" then
								t.expect(line.TextSize >= (if view.kind == "phone" then 16 else 18)).toBe(true)
								t.expect(Ui.textBounds(line.Text, "display", line.TextSize).X <= line.Size.X.Offset).toBe(true)
							end
						end
					end
					t.expect(last <= root.Size.Y.Offset).toBe(true)
				end
				clean(t, s)
			end)
		end
	end)
end

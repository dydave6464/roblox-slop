-- "Your Plot": the cubes, the wing for one of them, and the labels over the cubes in the world.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")
local roblox = require("@lune/roblox")
local V3, CF = roblox.Vector3, roblox.CFrame

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

-- The client with PlotUi started. w.added(tag, instance): it streams in.
local function start(size)
	size = size or SIZES[1]
	local visuals = {}
	local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = { Sounds = { play = function() end }, WingVisuals = visuals } })
	function visuals.onArrived(f)
		w.wingsArrived = f
	end
	function visuals.build()
		w.built = (w.built or 0) + 1
		local model = w.newInstance("Model")
		model.Clone = function()
			return model
		end
		model.Destroy, model.PivotTo, model.ScaleTo = function() end, function() end, function() end
		model.GetBoundingBox = function()
			return CF.new(), V3.new(12, 8, 3)
		end
		return model
	end
	w.visuals, w.build = visuals, visuals.build
	w.load("State").start()
	w.load("PlotUi").start()
	function w.added(tag, instance)
		w.collection:AddTag(instance, tag)
	end
	function w.use(owner, name)
		local plot = w.newInstance("Model", "Plot")
		w.collection:AddTag(plot, "Plot")
		plot:SetAttribute("OwnerUserId", owner)
		plot:SetAttribute("OwnerName", name)
		local platform = w.newInstance("Part", "Platform", plot)
		platform.CFrame, platform.Size = CF.new(0, 497, 0), V3.new(56, 2, 36)
		local board = w.newInstance("Part", "Board", plot)
		w.collection:AddTag(board, "PlotPanel")
		w.prompts.PromptTriggered:Fire(w.newInstance("ProximityPrompt", "Prompt", board), w.player)
		w.advance(0.05)
	end
	return w
end

local function open(size, change)
	local w = start(size)
	local p = Profile.new()
	for i, wingType in { "fire", "void", "nebula", "shard" } do
		table.insert(p.wings, { id = "w" .. i + 1, wingType = wingType, mutation = Catalog.mutationOrder[i + 1], stars = i % 4 })
	end
	p.plot = { ["1"] = "w2" }
	if change then
		change(p)
	end
	w.profile = p
	w.fire("Profile", p)
	w.player.UserId = 7
	w.use(7)
	function w.window()
		return w.find("Window_Plot")
	end
	function w.body()
		return w.find("Window_Plot", "Root", "Window", "Body")
	end
	function w.cells()
		local out = {}
		local holder = under(w.body(), "Canvas") or under(w.body(), "List")
		for _, cell in holder:GetChildren() do
			if cell.ClassName == "Frame" and cell.Visible then
				table.insert(out, cell)
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	function w.pick(n)
		for _, gui in w.cells()[n]:GetDescendants() do
			if gui.ClassName == "TextButton" then
				gui.Activated:Fire()
				break
			end
		end
		w.advance(0.02)
	end
	function w.press(name)
		(under(w.window(), name) or error("no " .. name)).Activated:Fire()
		w.advance(0.02)
	end
	function w.change()
		w.fire("Profile", w.profile)
		w.advance(0.02)
	end
	function w.title()
		return under(w.window(), "TitleText").Text
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local function words(cell)
	local label = under(cell, "Words")
	return if label then label.Text else nil
end

return function(t)
	t.describe("The cubes of a plot", function()
		t.it("show their wing, a plus, or a lock", function()
			for _, size in SIZES do
				local w = open(size)
				t.expect(w.title()).toBe("Your Plot")
				local cells = w.cells()
				t.expect(words(cells[1])).toBe("Fire")
				t.expect(under(cells[1], "Star") ~= nil).toBe(true)
				t.expect(words(cells[2])).toBe("Empty")
				t.expect(words(cells[7])).toBe("Second Row")
				clean(t, w)
			end
		end)
		t.it("have their note inside the window, above them", function()
			local w = open()
			local note
			for _, gui in w.window():GetDescendants() do
				if gui.ClassName == "TextLabel" and gui.Text == "You can still wear these wings." then
					note = w.box(gui)
				end
			end
			local frame, tile = w.box(w.find("Window_Plot", "Root", "Window")), w.box(under(w.cells()[1], "Tile"))
			t.expect(note.y >= frame.y and note.y + note.h <= tile.y).toBe(true)
			clean(t, w)
		end)
		t.it("open the Store when they are locked", function()
			for _, size in SIZES do
				local w = open(size)
				w.load("StoreUi").start()
				w.pick(7)
				w.advance(0.5)
				t.expect(w.find("Window_Store").Enabled).toBe(true)
				t.expect(under(w.find("Window_Store"), "TitleText").Text).toBe("Store")
				t.expect(w.find("Window_Plot").Enabled).toBe(false) -- one window at a time
				clean(t, w)
			end
		end)
		t.it("are twelve with the pass", function()
			local w = open(nil, function(p)
				p.passes.cubes = true
			end)
			t.expect(words(w.cells()[7])).toBe("Empty")
		end)
		t.it("let a wing out of a cube that is locked again", function()
			for _, size in { SIZES[1], SIZES[4] } do
				local w = open(size, function(p)
					p.plot = { ["8"] = "w3" }
				end)
				under(w.cells()[8], "TakeAway").Activated:Fire()
				w.advance(0.02)
				t.expect(w.invoked).toEqual({ { "ClearCube", 8 } })
				clean(t, w)
			end
		end)
		t.it("are not drawn again for other Coins", function()
			for _, size in { SIZES[1], SIZES[4] } do
				local w = open(size)
				local tile = under(w.cells()[1], "Tile")
				w.profile.coins += 100
				w.change()
				t.expect(under(w.cells()[1], "Tile") == tile).toBe(true)
			end
		end)
	end)

	t.describe("The wing for a cube", function()
		t.it("is chosen and placed", function()
			local w = open()
			w.pick(3)
			t.expect(w.title()).toBe("Cube 3")
			t.expect(#w.cells()).toBe(4) -- without the one on display
			t.expect(under(w.body(), "Place")).toBeNil()
			w.pick(1)
			t.expect(under(w.body(), "TakeAway")).toBeNil()
			w.press("Place")
			t.expect(w.invoked).toEqual({ { "PlaceWing", 3, "w4" } })
			t.expect(w.title()).toBe("Your Plot")
			w.profile.plot["3"] = "w4"
			w.change()
			t.expect(words(w.cells()[3])).toBe("Nebula")
			clean(t, w)
		end)
		t.it("is taken away or changed for another", function()
			local w = open()
			w.pick(1)
			t.expect(under(w.body(), "Name").Text).toBe("Fire Wings")
			t.expect(under(w.body(), "Place")).toBeNil()
			w.pick(2)
			t.expect(under(w.body(), "Place") ~= nil and under(w.body(), "TakeAway") ~= nil).toBe(true)
			w.press("TakeAway")
			t.expect(w.invoked).toEqual({ { "ClearCube", 1 } })
			clean(t, w)
		end)
		t.it("is no longer chosen when it leaves by a trade", function()
			local w = open()
			w.pick(3)
			w.pick(1)
			table.remove(w.profile.wings, 4)
			w.change()
			t.expect(#w.cells()).toBe(3)
			t.expect(under(w.body(), "Place")).toBeNil()
			clean(t, w)
		end)
		t.it("cannot be asked for twice while the server answers", function()
			local w = open()
			w.answer = function()
				w.wait(1)
				return nil, "too_far"
			end
			w.pick(3)
			w.pick(1)
			w.press("Place")
			w.pick(3)
			w.pick(2)
			t.expect(under(w.body(), "Place"):GetAttribute("UiEnabled")).toBe(false)
			w.press("Place")
			w.advance(2)
			t.expect(#w.invoked).toBe(1)
			t.expect(under(w.body(), "Place"):GetAttribute("UiEnabled")).toBe(true)
			clean(t, w)
		end)
		t.it("goes back with the arrow, and when the cube is locked meanwhile", function()
			local w = open(nil, function(p)
				p.passes.cubes = true
			end)
			w.pick(3)
			w.press("ToCubes")
			t.expect(w.title()).toBe("Your Plot")
			w.pick(8)
			t.expect(w.title()).toBe("Cube 8")
			w.profile.passes.cubes = nil
			w.change()
			t.expect(w.title()).toBe("Your Plot")
			clean(t, w)
		end)
		t.it("says so when every wing is on display", function()
			local w = open(nil, function(p)
				p.plot = { ["1"] = "w1", ["2"] = "w2", ["3"] = "w3", ["4"] = "w4", ["5"] = "w5" }
			end)
			w.pick(6)
			t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
			w.profile.plot["5"] = nil
			w.change()
			t.expect(under(w.body(), "Nothing")).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("Your Plot", function()
		t.it("has all its parts in the body, large enough to touch and to read, on all screens", function()
			for _, size in SIZES do
				local w = open(size)
				local least = if size[1] < 900 then 16 else 18
				local function check()
					local body = w.box(w.body())
					for _, gui in w.window():GetDescendants() do
						if gui.ClassName == "TextLabel" and gui.Text ~= "" then
							t.expect(gui.TextSize >= least).toBe(true)
						elseif gui.ClassName == "TextButton" then
							local at = w.box(gui)
							t.expect(not size[3] or (at.w >= 47.9 and at.h >= 47.9)).toBe(true)
							if gui.Name == "Place" or gui.Name == "TakeAway" then
								t.expect(at.x >= body.x and at.x + at.w <= body.x + body.w and at.y >= body.y and at.y + at.h <= body.y + body.h).toBe(true)
							end
						end
					end
					t.expect(cutText(w, w.window())).toEqual({})
				end
				check()
				w.pick(1)
				w.pick(1)
				check()
				clean(t, w)
			end
		end)
		t.it("shows the whole name of every wing, in its cube and beside the choice", function()
			for _, size in SIZES do
				for id in Catalog.wings do
					local w = open(size, function(p)
						p.wings[2].wingType, p.wings[2].mutation, p.wings[2].stars = id, "corrupted", 3
					end)
					t.expect(cutText(w, w.window())).toEqual({})
					w.pick(1)
					t.expect(cutText(w, w.window())).toEqual({})
				end
			end
		end)
		t.it("closes when the player leaves the plot, and stays away from the plots of others", function()
			local w = open()
			w.rendered:Fire(0.1)
			t.expect(w.window().Enabled).toBe(true)
			w.stand(0, 500, 60)
			w.rendered:Fire(0.1)
			t.expect(w.window().Enabled).toBe(false)
			w.stand(0, 500, 0)
			w.use(8, "Nova")
			t.expect(w.window().Enabled).toBe(false)
			w.change()
			clean(t, w)
		end)
	end)

	t.describe("The wing in a cube", function()
		t.it("is built again when its meshes are here, with one label, and no other wing", function()
			local w = start()
			local cubes = {}
			for i, wingType in { "fire", "void" } do
				local cube = w.newInstance("Part", "Cube")
				cube.Position, cube.CFrame, cube.Transparency = V3.new(i * 10, 500, 0), CF.new(V3.new(i * 10, 500, 0)), 0.8
				cube:SetAttribute("WingType", wingType)
				cube:SetAttribute("Cube", i)
				w.added("PlotCube", cube)
				cubes[i] = cube
			end
			w.rendered:Fire(0.02)
			t.expect(w.built).toBe(2)
			w.wingsArrived("fire")
			w.rendered:Fire(0.02)
			t.expect(w.built).toBe(3)
			local labels = 0
			for _, child in cubes[1]:GetChildren() do
				labels += if child.Name == "WingLabel" then 1 else 0
			end
			t.expect(labels).toBe(1)
			w.wingsArrived("phoenix")
			w.rendered:Fire(0.02)
			t.expect(w.built).toBe(3)
			clean(t, w)
		end)
	end)

	t.describe("The wings of many plots", function()
		-- n cubes in a line, `gap` studs apart, the first `from` studs from the camera. A wing takes 3 ms to build.
		local function many(n, gap, from)
			local w = start()
			local build, visuals = w.build, w.visuals
			w.order, w.models = {}, {}
			function visuals.build(wingType)
				w.now += 0.003
				local model = build(wingType)
				for name, class in { Glow = "ParticleEmitter", Orbiter1 = "WedgePart", body_R = "MeshPart" } do
					local d = w.newInstance(class, name, model)
					d.Enabled, d.LocalTransparencyModifier = true, 0
				end
				-- its copy is the model itself, and it is gone when both are destroyed
				local left = 2
				rawset(model, "Clone", function()
					return model
				end)
				rawset(model, "Destroy", function()
					left -= 1
					model.gone = left == 0
				end)
				table.insert(w.order, wingType)
				w.models[wingType] = model
				return model
			end
			w.camera.CFrame = CF.new(0, 500, 0)
			w.cubes = {}
			local kinds = { "fire", "void", "shard", "geode", "diamond", "ember", "magma", "phoenix" }
			for i = n, 1, -1 do -- the farthest streams in first
				local cube = w.newInstance("Part", "Cube", w.newInstance("Model", "Plot"))
				cube.Position, cube.CFrame, cube.Transparency = V3.new(from + (i - 1) * gap, 500, 0), CF.new(V3.new(from + (i - 1) * gap, 500, 0)), 0.8
				cube:SetAttribute("WingType", kinds[i])
				cube:SetAttribute("Cube", i)
				w.added("PlotCube", cube)
				w.cubes[i] = cube
			end
			function w.frames(count)
				for _ = 1, count do
					w.now += 0.02
					w.rendered:Fire(0.02)
				end
			end
			function w.go(x)
				w.camera.CFrame = CF.new(x, 500, 0)
				w.frames(30)
			end
			return w
		end
		t.it("are built a few in each frame, the nearest first", function()
			local w = many(8, 10, 20)
			t.expect(#w.order).toBe(0)
			w.frames(1)
			t.expect(#w.order).toBe(1)
			w.frames(8)
			t.expect(w.order).toEqual({ "fire", "void", "shard", "geode", "diamond", "ember", "magma", "phoenix" })
			clean(t, w)
		end)
		t.it("are there only as far as one can make them out, and come back", function()
			local w = many(2, 290, 20)
			w.frames(20)
			t.expect(w.order).toEqual({ "fire" })
			t.expect(under(w.cubes[2], "WingLabel")).toBeNil()
			w.go(300)
			t.expect(w.order).toEqual({ "fire", "void" })
			w.frames(1000) -- twenty seconds
			t.expect(w.models.fire.gone).toBe(true)
			t.expect(under(w.cubes[1], "WingLabel")).toBeNil()
			w.go(0)
			t.expect(w.order).toEqual({ "fire", "void", "fire" })
			t.expect(under(w.cubes[1], "WingLabel") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("do not come and go at the edge", function()
			local w = many(1, 0, 225)
			w.frames(20)
			for _ = 1, 5 do
				w.go(-20)
				w.go(0)
			end
			t.expect(w.order).toEqual({ "fire" })
		end)
		t.it("are not built again each time a camera circles far out", function()
			local w = many(3, 10, 200)
			for _ = 1, 6 do
				w.go(0)
				w.go(-250) -- 450 to 470 studs
				w.frames(300)
			end
			t.expect(#w.order).toBe(3)
			clean(t, w)
		end)
		t.it("come in the player's own cubes first, however near the others are", function()
			local w = many(4, 10, 20)
			w.player.UserId = 7
			w.cubes[4].Parent:SetAttribute("OwnerUserId", 7)
			w.cubes[1].Parent:SetAttribute("OwnerUserId", 8)
			w.frames(6)
			t.expect(w.order).toEqual({ "geode", "fire", "void", "shard" })
		end)
		-- the glows in cube i and the models of its wing: always one of the two
		local function glowsIn(w, i)
			local glows = {}
			local folder = w.made.Folder -- PlotWings, the only one
			for _, d in if folder then folder:GetChildren() else {} do
				if d.Name == "FarWing" and (d.CFrame.Position - w.cubes[i].Position).Magnitude < 0.1 then
					table.insert(glows, d)
				end
			end
			return glows
		end
		local function shown(w, i)
			return #glowsIn(w, i), if under(w.cubes[i], "WingLabel") then 1 else 0
		end
		t.it("have a glow for as long as the wing is not there, never both and never neither", function()
			local w = many(3, 10, 20)
			for frame = 0, 5 do
				for i = 1, 3 do
					local glows, models = shown(w, i)
					t.expect({ glows, models }).toEqual(if frame >= i then { 0, 1 } else { 1, 0 })
				end
				w.frames(1)
			end
			w.camera.CFrame = CF.new(-400, 500, 0)
			local gone = false
			for _ = 1, 1100 do
				w.frames(1)
				local glows, models = shown(w, 1)
				if glows + models ~= 1 or gone and models == 1 then
					error("both, neither, or back again")
				end
				gone = models == 0
			end
			t.expect(gone).toBe(true)
			clean(t, w)
		end)
		t.it("have it in the wing's own colour, as one plain part, and none when the cube is empty or gone", function()
			local w = many(2, 10, 400)
			w.frames(20)
			t.expect(#w.order).toBe(0)
			local looks = w.load("WingLooks")
			local function is(wingType, mutation)
				local glow, edge = glowsIn(w, 1)[1], select(3, looks.colors(wingType, mutation))
				return glow.Color == edge:Lerp(roblox.Color3.new(), 0.15)
			end
			t.expect(is("fire", "normal")).toBe(true)
			local glow = glowsIn(w, 1)[1]
			t.expect(#glow:GetDescendants()).toBe(0)
			t.expect({ glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch, glow.CastShadow }).toEqual({ true, false, false, false, false }) -- clicks go to the cube
			w.cubes[1]:SetAttribute("WingType", "void")
			w.cubes[1]:SetAttribute("Mutation", "corrupted")
			w.advance(0.02)
			w.frames(2)
			t.expect(is("void", "corrupted")).toBe(true)
			t.expect((shown(w, 1))).toBe(1)
			w.cubes[1]:SetAttribute("WingType", nil)
			w.advance(0.02)
			t.expect((shown(w, 1))).toBe(0)
			w.collection:RemoveTag(w.cubes[2], "PlotCube")
			w.frames(2)
			t.expect((shown(w, 2))).toBe(0)
			clean(t, w)
		end)
		t.it("keep the glow when a wing cannot be built", function()
			local w = many(1, 0, 20)
			w.visuals.build = function()
				error("no wing")
			end
			w.frames(40)
			t.expect({ shown(w, 1) }).toEqual({ 1, 0 })
		end)
		-- the wing's angle from the front of its cube
		local function yaw(at)
			return math.atan2(at.LookVector.X, at.LookVector.Z)
		end
		t.it("stand with the broad side to the front of the plot, sway round it, and do not jump", function()
			local w = many(1, 0, 40)
			local front = CF.new(40, 500, 0) * CF.Angles(0, 1, 0)
			w.cubes[1].CFrame = front
			local root, poses = w.newInstance("Part", "WingRoot"), {}
			local build = w.visuals.build
			function w.visuals.build(wingType)
				local model = build(wingType)
				rawset(model, "PivotTo", function(_, at)
					table.insert(poses, at)
				end)
				return model
			end
			w.now += 1.7 -- the sway is not at its middle
			w.frames(1)
			-- measured at the origin, put into its cube, turned: already right when it is put there
			t.expect(#poses).toBe(3)
			local last, most = yaw(front:Inverse() * poses[2]), 0
			t.expect(yaw(front:Inverse() * poses[3])).toBeCloseTo(last, 1e-6)
			w.models.fire.PrimaryPart = root
			local function follow(frames)
				for _ = 1, frames do
					w.frames(1)
					if root.CFrame then
						local now = yaw(front:Inverse() * root.CFrame)
						if math.abs(now - last) > 0.03 then
							error(string.format("from %.3f to %.3f in one frame", last, now))
						end
						last, most = now, math.max(most, math.abs(now))
					end
				end
			end
			t.expect(math.abs(last) > 0.05).toBe(true)
			follow(500)
			t.expect(most > 0.45 and most <= 0.5).toBe(true)
			-- flying away and back: it comes to rest facing the front
			for x = 0, -150, -1 do
				w.camera.CFrame = CF.new(x, 500, 0)
				follow(1)
			end
			t.expect(last).toBeCloseTo(0, 1e-6)
			for x = -150, 0 do
				w.camera.CFrame = CF.new(x, 500, 0)
				follow(1)
			end
		end)
		t.it("turn in every frame near the camera, in every second one further away, and not across the station", function()
			local function turns(from)
				local w = many(1, 0, from)
				w.frames(5)
				local root = w.newInstance("Part", "WingRoot")
				w.models.fire.PrimaryPart = root
				local n, last = 0, nil
				for _ = 1, 20 do
					w.frames(1)
					n += if root.CFrame ~= last then 1 else 0
					last = root.CFrame
				end
				return n
			end
			t.expect({ turns(40), turns(100), turns(170) }).toEqual({ 20, 10, 0 })
		end)
		t.it("sparkle only near the camera, and keep their body", function()
			local w = many(1, 0, 180)
			w.frames(20)
			local model = w.models.fire
			local function seen()
				return { model:FindFirstChild("Glow").Enabled, model:FindFirstChild("Orbiter1").LocalTransparencyModifier, model:FindFirstChild("body_R").LocalTransparencyModifier }
			end
			t.expect(seen()).toEqual({ false, 1, 0 })
			w.go(130)
			t.expect(seen()).toEqual({ true, 0, 0 })
			w.go(0)
			t.expect(seen()).toEqual({ false, 1, 0 })
		end)
		t.it("keep sparkling when another wing is put in between the two distances", function()
			local function sparkles(from)
				local w = many(1, 0, 180)
				w.go(from)
				w.go(40) -- 140 studs
				w.cubes[1]:SetAttribute("WingType", "aurora")
				w.advance(0.02)
				w.frames(1)
				return w.models.aurora:FindFirstChild("Glow").Enabled
			end
			t.expect({ sparkles(100), sparkles(0) }).toEqual({ true, false })
		end)
		t.it("do not sparkle near the camera when they were still from the start", function()
			local w = many(1, 0, 180)
			local build = w.visuals.build
			function w.visuals.build(wingType)
				local model = build(wingType)
				model:FindFirstChild("Glow").Enabled = false -- reduced motion
				return model
			end
			w.frames(20)
			w.go(130)
			t.expect(w.models.fire:FindFirstChild("Glow").Enabled).toBe(false)
		end)
		t.it("leave with a cube that streams out while they wait, and change at once when another is put in", function()
			local w = many(3, 10, 20)
			w.collection:RemoveTag(w.cubes[2], "PlotCube")
			w.frames(10)
			t.expect(w.order).toEqual({ "fire", "shard" })
			w.cubes[1]:SetAttribute("WingType", "aurora")
			w.advance(0.02)
			w.frames(2)
			t.expect(w.order).toEqual({ "fire", "shard", "aurora" })
			w.cubes[1]:SetAttribute("WingType", nil)
			w.advance(0.02)
			w.frames(2)
			t.expect(w.models.aurora.gone).toBe(true)
			t.expect(under(w.cubes[1], "WingLabel")).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("The label over a cube", function()
		local function label(wingType, mutation, stars, number)
			local w = start()
			local cube = w.newInstance("Part", "Cube")
			cube.Position, cube.CFrame, cube.Transparency = V3.new(0, 500, 0), CF.new(V3.new(0, 500, 0)), 0.8
			for key, value in { WingType = wingType, Mutation = mutation, Stars = stars, Cube = number or 1 } do
				cube:SetAttribute(key, value)
			end
			w.added("PlotCube", cube)
			w.rendered:Fire(0.02)
			clean(t, w)
			return under(cube, "WingLabel")
		end
		t.it("tells the name, the mutation and the stars, and leaves its lower third free", function()
			for id, def in Catalog.wings do
				local gui = label(id, "charged", 3)
				local texts, stars = {}, 0
				for _, part in gui:GetChildren() do
					t.expect(part.Position.Y.Scale + part.Size.Y.Scale <= 2 / 3).toBe(true)
					t.expect(part.Position.X.Scale + part.Size.X.Scale <= 1).toBe(true)
					if part.ClassName == "TextLabel" then
						table.insert(texts, part.Text)
					else
						stars += 1
					end
				end
				t.expect(texts).toEqual({ def.name, "Charged" })
				t.expect(stars).toBe(3)
			end
		end)
		t.it("tells the rarity of a wing without a mutation", function()
			local texts = {}
			for _, part in label("void", "normal", 0, 9):GetChildren() do
				table.insert(texts, part.Text)
			end
			t.expect(texts).toEqual({ "Void Wings", "Legendary" })
		end)
	end)
end

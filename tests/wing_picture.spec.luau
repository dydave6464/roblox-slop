-- WingPicture: each look is built once, a few a frame, and again when its meshes have arrived.
local Client = require("./helpers/map_client")
local roblox = require("@lune/roblox")

local Extent = require("./helpers/wing_extent")
local WingModels = require("../src/shared/WingModels")
local loadRig = require("./helpers/wing_rig")

return function(t)
	local function start(options)
		options = options or {}
		local built, arrived, gunArrived, asked = {}, nil, nil, {}
		local world
		local function model()
			local instance = world.newInstance("Model", "Wing")
			instance.props.GetBoundingBox = function()
				return roblox.CFrame.new(), roblox.Vector3.new(6, 4, 1)
			end
			instance.props.PivotTo = function(self, at)
				self.props.Pivot = at
			end
			instance.props.Clone = function(self)
				local copy = model()
				for _, name in { "SeenAt", "SeenSize" } do
					copy:SetAttribute(name, self:GetAttribute(name))
				end
				return copy
			end
			return instance
		end
		local function build(wingType, mutation, stars)
			table.insert(built, `{wingType} {mutation} {stars}`)
			if options.fails then
				error("no model")
			end
			local made = model()
			for name, value in options.seen or {} do
				made:SetAttribute(name, value)
			end
			return made
		end
		world = Client.new({
			stubs = {
				WingVisuals = { build = build, onArrived = function(f) arrived = f end },
				GunVisuals = { build = build, onArrived = function(f) gunArrived = f end, preload = function(guns) table.insert(asked, guns[1]) end },
				Sounds = { play = function() end },
			},
		})
		local root = world.load("UiScreen").layer("Test")
		return world, world.load("WingPicture"), root, built, function(wingType) arrived(wingType) end, model, function(gunId) gunArrived(gunId) end, asked
	end
	local function ready(views)
		local n = 0
		for _, view in views do
			n += if view:GetAttribute("Ready") then 1 else 0
		end
		return n
	end

	t.describe("WingPicture", function()
		t.it("builds a look once for ten pictures, two a frame", function()
			local world, WingPicture, root, built = start()
			local views = {}
			for _ = 1, 10 do
				table.insert(views, WingPicture.wing(root, { wingType = "angel", stars = 2 }))
			end
			t.expect(ready(views)).toBe(0)
			for frame = 1, 5 do
				world.heartbeat:Fire(1 / 60)
				t.expect(ready(views)).toBe(frame * 2)
			end
			t.expect(built).toEqual({ "angel normal 2" })
			t.expect(#world.heartbeat.handlers).toBe(0)
		end)
		t.it("builds each look, and a gun apart from its wings", function()
			local world, WingPicture, root, built = start()
			WingPicture.wing(root, { wingType = "angel" })
			WingPicture.wing(root, { wingType = "angel", mutation = "gold" })
			WingPicture.gun(root, { wingType = "angel" })
			world.heartbeat:Fire(1 / 60)
			world.heartbeat:Fire(1 / 60)
			t.expect(#built).toBe(3)
		end)
		t.it("draws a wing again when its meshes have arrived, and no other", function()
			local world, WingPicture, root, built, arrive = start()
			local angel = WingPicture.wing(root, { wingType = "angel" })
			WingPicture.wing(root, { wingType = "demon" })
			world.heartbeat:Fire(1 / 60)
			arrive("angel")
			world.heartbeat:Fire(1 / 60)
			t.expect(built).toEqual({ "angel normal 0", "demon normal 0", "angel normal 0" })
			local models = 0
			for _, child in angel:GetChildren() do
				models += if child.ClassName == "Model" then 1 else 0
			end
			t.expect(models).toBe(1)
		end)
		t.it("draws every gun of a kind again when its meshes have arrived, and nothing else", function()
			local world, WingPicture, root, built, _, _, gunArrive = start()
			WingPicture.gun(root, { wingType = "ember" })
			WingPicture.gun(root, { wingType = "inferno", mutation = "shiny" })
			WingPicture.gun(root, { wingType = "void" })
			WingPicture.wing(root, { wingType = "inferno" })
			world.heartbeat:Fire(1 / 60)
			world.heartbeat:Fire(1 / 60)
			t.expect(#built).toBe(4)
			gunArrive("rifle")
			world.heartbeat:Fire(1 / 60)
			world.heartbeat:Fire(1 / 60)
			t.expect(#built).toBe(6)
			local again = { built[5], built[6] }
			table.sort(again) -- pictures have no order
			t.expect(again).toEqual({ "ember normal 0", "inferno shiny 0" })
		end)
		t.it("asks again for the meshes of a gun it has a copy of, which may still be plain", function()
			local world, WingPicture, root, built, _, _, _, asked = start()
			WingPicture.gun(root, { wingType = "inferno" })
			world.heartbeat:Fire(1 / 60)
			t.expect(asked).toEqual({})
			WingPicture.gun(root, { wingType = "inferno" })
			world.heartbeat:Fire(1 / 60)
			t.expect(#built).toBe(1)
			t.expect(asked).toEqual({ "rifle" })
		end)
		t.it("forgets a picture that is gone before its turn", function()
			local world, WingPicture, root, built = start()
			WingPicture.wing(root, { wingType = "angel" }):Destroy()
			world.heartbeat:Fire(1 / 60)
			t.expect(#built).toBe(0)
			t.expect(#world.heartbeat.handlers).toBe(0)
		end)
		t.it("turns all pictures in one loop, and none that is not seen", function()
			local world, WingPicture, root = start()
			local views = {}
			for i = 1, 2 do
				views[i] = WingPicture.wing(root, { wingType = "angel" }, { turning = true })
			end
			world.heartbeat:Fire(1 / 60)
			t.expect(#world.rendered.handlers).toBe(1)
			views[1].Visible = false
			world.advance(0.6)
			local function pivots()
				return views[1]:FindFirstChildOfClass("Model").Pivot, views[2]:FindFirstChildOfClass("Model").Pivot
			end
			local a, b = pivots()
			world.rendered:Fire(0.1)
			local c, d = pivots()
			t.expect(a == c).toBe(true)
			t.expect(b == d).toBe(false)
			views[2].Visible = false
			world.advance(0.6)
			world.rendered:Fire(0.1)
			t.expect(#world.rendered.handlers).toBe(0)
		end)
		t.it("turns only while it exists and motion is wanted", function()
			local world, WingPicture, root = start()
			local view = WingPicture.wing(root, { wingType = "angel" }, { turning = true })
			world.heartbeat:Fire(1 / 60)
			t.expect(#world.rendered.handlers).toBe(1)
			local model = view:FindFirstChildOfClass("Model")
			local before = model.Pivot
			world.guiService.ReducedMotionEnabled = true
			world.rendered:Fire(0.5)
			t.expect(model.Pivot == before).toBe(true)
			world.guiService.ReducedMotionEnabled = false
			world.rendered:Fire(0.5)
			t.expect(model.Pivot == before).toBe(false)
			view:Destroy()
			world.rendered:Fire(0.1)
			t.expect(#world.rendered.handlers).toBe(0)
		end)
		t.it("stays empty when the model cannot be built", function()
			local world, WingPicture, root = start({ fails = true })
			local view = WingPicture.wing(root, { wingType = "angel" })
			world.heartbeat:Fire(1 / 60)
			t.expect(view:GetAttribute("Ready")).toBeNil()
			t.expect(#world.heartbeat.handlers).toBe(0)
		end)
		t.it("shows a model that is given to it at once", function()
			local _, WingPicture, root, _, _, model = start()
			local own = model()
			local view = WingPicture.model(root, own)
			t.expect(view:GetAttribute("Ready")).toBe(true)
			t.expect(own.Parent == view).toBe(true)
			view:Destroy()
		end)
		t.it("lays a model that is wider than tall on the diagonal too, when it is told to", function()
			local _, WingPicture, root, _, _, model = start()
			local function lean(props)
				local view = WingPicture.model(root, model(), props) -- 6 wide, 4 high
				local up = view.CurrentCamera.CFrame.UpVector
				view:Destroy()
				return math.round(math.deg(math.acos(math.clamp(up.Y, -1, 1))))
			end
			t.expect(lean({})).toBe(0)
			t.expect(lean({ slanted = true })).toBe(35)
		end)
		t.it("shows such a model whole, whatever stands out of it, and as large as the frame lets it be", function()
			local world, WingPicture, root, _, _, model = start()
			for _, long in { 3, 6 } do
				local own = model()
				for size, at in { [roblox.Vector3.new(0.3, long, 0.1)] = 0, [roblox.Vector3.new(4, 0.3, 0.1)] = long / 2 } do
					local part = world.newInstance("Part", "Piece")
					part.Size, part.CFrame, part.Parent = size, roblox.CFrame.new(0, at, 0), own
				end
				local view = WingPicture.model(root, own, { slanted = true, zoom = 0.9 })
				local camera, most = view.CurrentCamera.CFrame, 0
				for _, point in { { 0, -long / 2 }, { 0, long / 2 }, { -2, long / 2 }, { 2, long / 2 } } do
					local seen = camera:PointToObjectSpace(roblox.Vector3.new(point[1], point[2], 0))
					most = math.max(most, math.max(math.abs(seen.X), math.abs(seen.Y)) / -seen.Z / math.tan(math.rad(15)))
				end
				t.expect(most <= 0.95).toBe(true)
				t.expect(most >= 0.75).toBe(true)
			end
		end)
		-- real points of the meshes, on the bones as they are in a still picture
		t.it("fills the frame with wings that have bones, and cuts none of them, also while they turn", function()
			local names = {}
			for wingType in WingModels do
				table.insert(names, wingType)
			end
			local rigs = loadRig({ uploaded = names })
			local out = {}
			for _, size in { { 300, 300 }, { 600, 300 }, { 200, 300 } } do
				for _, turning in { false, true } do
					for _, wingType in names do
						rigs.module.ask(wingType)
						local rig = rigs.build(wingType)
						rigs.module.still(rig, 0.45)
						local at, box = rigs.module.box(rig)
						local world, WingPicture, root = start({ seen = { SeenAt = at, SeenSize = box } })
						local holder = world.newInstance("Frame", "Holder", root)
						holder.Size = roblox.UDim2.fromOffset(size[1], size[2])
						local view = WingPicture.wing(holder, { wingType = wingType }, { turning = turning })
						world.heartbeat:Fire(1 / 60)
						local camera, most = view.CurrentCamera.CFrame, 0
						local up = math.tan(math.rad(view.CurrentCamera.FieldOfView / 2))
						local aspect = view.AbsoluteSize.X / view.AbsoluteSize.Y
						for angle = 0, if turning then 330 else 0, 30 do
							local turn = roblox.CFrame.new(at) * roblox.CFrame.Angles(0, math.rad(angle), 0) * roblox.CFrame.new(-at)
							for _, p in Extent.points(rigs.module, rig, "out") do
								local seen = camera:PointToObjectSpace(turn * p)
								most = math.max(most, math.abs(seen.Y) / -seen.Z / up, math.abs(seen.X) / -seen.Z / up / aspect)
							end
						end
						if most < (if turning then 0.6 else 0.8) or most > 1.01 then
							table.insert(out, string.format("%s %d %s %.2f", wingType, size[1], tostring(turning), most))
						end
						view:Destroy()
					end
				end
			end
			t.expect(table.concat(out, ", ")).toBe("")
		end)
	end)
end

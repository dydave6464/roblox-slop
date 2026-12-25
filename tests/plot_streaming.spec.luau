-- Plots stream out and in again as the same instances: PlotUi must not pile up edges, wings and
-- connections on their cubes, and must write the owner's name again (blocks of PlotUi, run as they are).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")
local Extent = require("./helpers/wing_extent")
local WingModels = require("../src/shared/WingModels")
local loadRig = require("./helpers/wing_rig")
local Catalog = require("../src/shared/Catalog")

local source = fs.readFile("src/client/PlotUi.luau")

local function signals(inst)
	inst.live = 0
	local function signal(name)
		return {
			Connect = function(_, fn)
				local connection = { on = true }
				inst.live += 1
				inst.handlers = inst.handlers or {}
				inst.handlers[name] = inst.handlers[name] or {}
				inst.handlers[name][connection] = fn
				function connection.Disconnect()
					if connection.on then
						connection.on = false
						inst.live -= 1
						inst.handlers[name][connection] = nil
					end
				end
				return connection
			end,
		}
	end
	function inst.GetPropertyChangedSignal(_, name)
		return signal(name)
	end
	function inst.GetAttributeChangedSignal(_, name)
		return signal(name)
	end
	inst.DescendantAdded = signal("DescendantAdded")
	function inst.fire(name, ...)
		for _, fn in (inst.handlers or {})[name] or {} do
			fn(...)
		end
	end
	return inst
end

local function load()
	local w = { edges = 0, shown = {}, deferred = {} }
	local cubes = string.match(source, "\n(local function unwatchCube.-)\n%-%- What stays far away")
	local plots = string.match(source, "\n(local function refreshSign.-)\n%-%- Window %-")
	assert(cubes and plots, "PlotUi.luau blocks not found")
	local env = {
		Instance = {
			new = function()
				w.edges += 1
				return {
					Destroy = function()
						w.edges -= 1
					end,
				}
			end,
		},
		Color3 = { fromRGB = function() end },
		DISPLAY_FONT = "font",
		askCube = function(cube)
			w.shown[cube] = true
		end,
		removeDisplay = function(cube)
			w.shown[cube] = nil
		end,
		watchedCubes = {},
		updateGlow = function() end,
		task = {
			defer = function(fn, ...)
				table.insert(w.deferred, { fn, ... })
			end,
		},
	}
	w.ui = luau.load(luau.compile(cubes .. "\n" .. plots .. "\nreturn { watchCube = watchCube, unwatchCube = unwatchCube, watchPlot = watchPlot }"), {
		debugName = "PlotUi",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	function w.settle()
		for _, call in w.deferred do
			call[1](call[2])
		end
		w.deferred = {}
	end
	return w
end

-- The wings that WingVisuals really builds, on a cube at the origin by buildStatic and refreshCube as they are.
-- rigs: with these meshes; else of plain parts
local function still(wingType, mutation, stars, rigs)
	local shared = { Catalog = require("../src/shared/Catalog"), TrailRules = require("../src/shared/TrailRules"), GunRules = require("../src/shared/GunRules") }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	shared.Shared = shared
	local rig = rigs or loadRig({ meshes = "none" })
	local module = Client.load("src/client/WingVisuals.luau", {
		globals = { RaycastParams = { new = function()
			return {}
		end } },
		siblings = { WingLooks = rig.looks, WingMotion = rig.motion, WingRig = rig.module, WingAuras = rig.auras },
		services = { ReplicatedStorage = shared, GuiService = {}, Players = {}, RunService = {}, UserInputService = {} },
	})
	local model = module.build(wingType, mutation, stars or 0)
	model.Clone = function()
		return model
	end
	model.Destroy = function() end
	model.GetBoundingBox = function()
		return roblox.CFrame.new(), roblox.Vector3.new(12, 8, 3)
	end
	local on = { scale = 1, model = model }
	model.ScaleTo = function(_, scale)
		on.scale = scale
	end
	model.PivotTo = function(_, at)
		on.pivot = at
	end
	local cube = Client.instance("Part")
	cube.CFrame, cube.Position = roblox.CFrame.new(), roblox.Vector3.zero
	cube:SetAttribute("WingType", wingType)
	cube:SetAttribute("Mutation", mutation)
	cube:SetAttribute("Stars", stars)
	local block = string.match(source, "\n(local function buildStatic.-)\n%-%- While a cube has a wing")
	local fit = string.match(source, "\n(local FIT = .-)\nlocal TURN_WHOLE")
	luau.load(luau.compile(fit .. "\n" .. block .. "\nreturn refreshCube"), {
		debugName = "refreshCube",
		environment = setmetatable({
			CFrame = roblox.CFrame, Catalog = shared.Catalog, displays = {}, removeDisplay = function() end, makeLabel = function() end,
			getWingFolder = function()
				return Client.instance("Folder")
			end,
			WingPicture = Client.load("src/client/WingPicture.luau", { services = { ReplicatedStorage = shared, RunService = {} } }),
			WingVisuals = {
				build = function()
					return model
				end,
			},
		}, { __index = getfenv() }),
	})()(cube, 200)
	return on
end

return function(t)
	t.describe("Wings on a plot", function()
		t.it("shows every orbiting splinter from the front, turned in different ways", function()
			for wing, wanted in { crystal_wings = 6, galaxy = 13 } do
				local splinters, ways = 0, {}
				for _, part in still(wing, "celestial").model:GetChildren() do
					if string.find(part.Name, "^Orbiter") then
						splinters += 1
						local long = part:FindFirstChildOfClass("Weld").C0:VectorToWorldSpace(roblox.Vector3.zAxis)
						t.expect(math.abs(long.Z) < 0.6).toBe(true) -- four fifths of its length or more
						ways[string.format("%.2f %.2f %.2f", long.X, long.Y, long.Z)] = true
					end
				end
				t.expect(splinters).toBe(wanted)
				local n = 0
				for _ in ways do
					n += 1
				end
				t.expect(n).toBe(wanted)
			end
		end)
		-- real points of the meshes, and the ends of the splinters round them
		t.it("fills four fifths of its cube with every pair that has bones, in the middle, and never sticks out of it, however it is turned", function()
			local names, out = {}, {}
			for wingType in WingModels do
				table.insert(names, wingType)
			end
			local rigs = loadRig({ uploaded = names })
			for _, wingType in names do
				rigs.module.ask(wingType)
				for _, stars in { 0, 3 } do
					local on = still(wingType, "celestial", stars, rigs)
					local rig = rigs.build(wingType, "celestial", 1 + 0.05 * stars)
					rigs.module.still(rig, 0.45)
					local points = Extent.points(rigs.module, rig, "out")
					local meshes = #points
					for _, part in on.model:GetChildren() do
						if string.find(part.Name, "^Orbiter") then
							for _, z in { -0.5, 0.5 } do
								table.insert(points, part:FindFirstChildOfClass("Weld").C0 * roblox.Vector3.new(0, 0, z * part.Size.Z))
							end
						end
					end
					local round, high, left, right, low, top = 0, 0, 0, 0, 0, 0
					for i, p in points do
						local at = on.pivot * (p * on.scale)
						round, high = math.max(round, math.sqrt(at.X ^ 2 + at.Z ^ 2)), math.max(high, math.abs(at.Y))
						if i <= meshes then
							left, right, low, top = math.min(left, at.X), math.max(right, at.X), math.min(low, at.Y), math.max(top, at.Y)
						end
					end
					-- half of its 7 studs, and four fifths of them seen from the front (the points do not grow with the stars)
					local fills = math.max(right - left, top - low) / 7
					if math.max(round, high) > 3.5 or stars == 0 and fills < 0.8 or math.abs(top + low) / 2 > 0.2 then
						table.insert(out, string.format("%s %d: %.2f %.2f, fills %.2f, middle %.2f", wingType, stars, round, high, fills, (top + low) / 2))
					end
				end
			end
			t.expect(table.concat(out, ", ")).toBe("")
		end)
		t.it("frames a pair whose meshes are not here by its plain parts, whichever it is", function()
			for wingType in Catalog.wings do
				local on = still(wingType, "normal", 0)
				t.expect(if on.model:GetAttribute("SeenSize") then wingType else "").toBe("")
				t.expect(on.scale).toBeCloseTo(6.9 / math.sqrt(12 ^ 2 + 3 ^ 2), 1e-6) -- the box round its parts, as `still` gives it
			end
		end)
	end)

	t.describe("PlotUi and streaming", function()
		t.it("leaves one set of edges and connections after any number of visits", function()
			local w = load()
			local cube = signals({ Transparency = 0.85 })
			w.ui.watchCube(cube)
			local live = cube.live
			t.expect(live).toBe(4)
			for _ = 1, 3 do
				w.ui.unwatchCube(cube)
				t.expect(cube.live).toBe(0)
				t.expect(w.edges).toBe(0)
				t.expect(w.shown[cube]).toBeNil()
				w.ui.watchCube(cube)
				w.ui.watchCube(cube)
			end
			t.expect(cube.live).toBe(live)
			t.expect(w.edges).toBe(1)
			t.expect(w.shown[cube]).toBe(true)
		end)

		t.it("does not put a wing in a cube that left before the change was handled", function()
			local w = load()
			local cube = signals({ Transparency = 0.85 })
			w.ui.watchCube(cube)
			cube.fire("WingType")
			w.ui.unwatchCube(cube)
			w.settle()
			t.expect(w.shown[cube]).toBeNil()
		end)

		t.it("writes the owner's name again when the plot is back", function()
			local w = load()
			local label = { Text = "Empty plot" }
			local sign = {
				FindFirstChild = function()
					return label
				end,
			}
			local plot = signals({
				FindFirstChild = function()
					return sign
				end,
				GetAttribute = function()
					return "Nova"
				end,
			})
			w.ui.watchPlot(plot)
			t.expect(label.Text).toBe("Nova's plot")
			local live = plot.live
			label.Text = "Empty plot"
			w.ui.watchPlot(plot)
			t.expect(label.Text).toBe("Nova's plot")
			t.expect(plot.live).toBe(live)
			-- the sign's part arrives after the plot
			label.Text = "Empty plot"
			plot.fire("DescendantAdded", { Name = "Label" })
			w.settle()
			t.expect(label.Text).toBe("Nova's plot")
		end)
	end)
end

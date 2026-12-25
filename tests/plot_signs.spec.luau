-- The signs on the plots, as a client draws them: the income over a cube, the pile over the plate, and the
-- Coins that fly to the collector. What the numbers are: plot_income.spec.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Families = require("../src/shared/Families")
local UiTheme = require("../src/shared/UiTheme")
local roblox = require("@lune/roblox")
local V3, CF = roblox.Vector3, roblox.CFrame

-- The client with the signs running, the camera at the origin. w.space: attributes of the workspace.
local function start(width, height)
	local w = Client.new({ width = width or 1280, height = height or 662 })
	w.player.UserId = 7
	w.camera.CFrame = CF.new()
	w.signs = w.load("PlotSigns")
	getfenv(w.signs.start).task.spawn(w.signs.start)
	return w
end

-- A plot of `owner` with cubes and a plate, `far` studs before the camera.
local function plot(w, owner, far, wings)
	local model = w.newInstance("Model", "Plot")
	model:SetAttribute("OwnerUserId", owner)
	local cubes = {}
	for i, wingType in wings or { "fire" } do
		local cube = w.newInstance("Part", "Cube" .. i, model)
		cube.Position = V3.new(0, 0, -far)
		cube:SetAttribute("Cube", i)
		if wingType ~= "" then
			cube:SetAttribute("WingType", wingType)
			cube:SetAttribute("Income", 1200)
		end
		w.collection:AddTag(cube, "PlotCube")
		cubes[i] = cube
	end
	local plate = w.newInstance("Part", "CollectPlate", model)
	plate.Position = V3.new(0, 0, -far)
	w.collection:AddTag(plate, "PlotPlate")
	model:SetAttribute("Income", 1200)
	return model, plate, cubes
end

local function shown(gui, name)
	local part = gui and gui:FindFirstChild(name)
	return if part and part.Visible then part else nil
end

local function rgb(c)
	return roblox.Color3.fromRGB(c[1], c[2], c[3])
end

return function(t)
	t.describe("PlotSigns words", function()
		local signs = start().signs
		t.it("say what a wing earns and when the weather helps it", function()
			t.expect((signs.cubeText(1234, "fire", nil))).toBe("+1.23K/min")
			local text, family = signs.cubeText(2e6, "fire", "fire")
			t.expect(text).toBe("+2M/min (2x)")
			t.expect(family).toBe("fire")
			t.expect((signs.cubeText(nil, nil, "fire"))).toBeNil()
			t.expect((signs.cubeText(5, "unknown", nil))).toBe("+5/min")
		end)
		t.it("say what lies on the plot; the picture of a coin says of what", function()
			local function plate(...)
				return { signs.plateText(...) }
			end
			t.expect(plate(1500, 10, false, true)).toEqual({ "1.5K", "Step on the plate", false })
			t.expect(plate(1500, 10, false, false)).toEqual({ "1.5K", "+10/min", false })
			t.expect(plate(4800, 10, true, true)).toEqual({ "4.8K", "FULL! Step on the plate", true })
			t.expect(plate(4800, 10, true, false)).toEqual({ "4.8K", "FULL", true })
			t.expect(plate(1500, 10, false, true, true)).toEqual({ "1.5K", "+10/min", false })
			t.expect(plate(4800, 10, true, true, true)).toEqual({ "4.8K", "FULL", true })
			t.expect(plate(0, 0, false, true)).toEqual({ nil, "Put wings in the cubes", false })
			t.expect(plate(nil, nil, nil, false)).toEqual({})
		end)
	end)

	t.describe("PlotSigns", function()
		t.it("put the income into the free lower third of the wing's label", function()
			local w = start()
			local _, _, cubes = plot(w, 3, 20, { "fire", "", "", "", "", "", "void" })
			w.advance(1)
			for i, offset in { [1] = 5.2, [7] = 8.8 } do -- as the labels of PlotUi: front row, back row
				local gui = cubes[i]:FindFirstChild("IncomeSign")
				t.expect(gui.Size.X.Scale).toBeCloseTo(7.4, 1e-4)
				t.expect(gui.Size.Y.Scale).toBeCloseTo(3.2, 1e-4)
				t.expect(gui.StudsOffset.Y).toBeCloseTo(offset, 1e-4)
				local line = gui:FindFirstChild("Income")
				t.expect(line.Text).toBe("+1.2K/min")
				t.expect(line.Position.Y.Scale >= 0.66 and line.Position.Y.Scale + line.Size.Y.Scale <= 1).toBe(true)
			end
			t.expect(cubes[2]:FindFirstChild("IncomeSign")).toBeNil()
			t.expect(w.warnings).toEqual({})
		end)
		t.it("turn into the colour of the family while its weather helps", function()
			local w = start()
			local _, _, cubes = plot(w, 3, 20)
			w.advance(1)
			local line = cubes[1]:FindFirstChild("IncomeSign"):FindFirstChild("Income")
			t.expect(line.TextColor3).toEqual(rgb(UiTheme.light.number))
			w.space.SpaceWeather = "fire"
			w.advance(1)
			t.expect(line.Text).toBe("+1.2K/min (2x)")
			t.expect(line.TextColor3).toEqual(rgb(UiTheme.plates[w.load("FamilyLook").fire.color].top))
			w.space.SpaceWeather = "void"
			w.advance(1)
			t.expect(line.Text).toBe("+1.2K/min")
			t.expect(line.TextColor3).toEqual(rgb(UiTheme.light.number))
		end)
		t.it("show coin and pile over the plate, and a red tag when it is full", function()
			local w = start()
			local model, plate = plot(w, 7, 20)
			w.advance(1)
			local gui = plate:FindFirstChild("IncomeSign")
			t.expect(shown(gui, "Pile").Text).toBe("0")
			t.expect(shown(gui, "Coin") ~= nil).toBe(true)
			t.expect(shown(gui, "Words").Text).toBe("+1.2K/min")
			t.expect(shown(gui, "Tag")).toBeNil()
			model:SetAttribute("Pile", 1500)
			w.advance(1)
			t.expect(shown(gui, "Words").Text).toBe("Step on the plate")
			model:SetAttribute("PileFull", true)
			w.advance(1)
			t.expect(shown(gui, "Words")).toBeNil()
			t.expect(shown(gui, "Tag"):FindFirstChild("Text").Text).toBe("FULL! Step on the plate")
			t.expect(plate:FindFirstChild("IncomeSign")).toBe(gui) -- not made anew
			model:SetAttribute("Pile", 0)
			model:SetAttribute("Income", 0)
			model:SetAttribute("PileFull", false)
			w.advance(1)
			t.expect(shown(gui, "Coin")).toBeNil()
			t.expect(shown(gui, "Pile")).toBeNil()
			t.expect(shown(gui, "Words").Text).toBe("Put wings in the cubes")
			t.expect(w.warnings).toEqual({})
		end)
		t.it("tell a visitor what lies there, not to step on the plate", function()
			local w = start()
			local model, plate = plot(w, 3, 20)
			local _, own = plot(w, 7, 20)
			model:SetAttribute("Pile", 1500)
			own.Parent:SetAttribute("Pile", 1500)
			w.advance(1)
			local gui = plate:FindFirstChild("IncomeSign")
			t.expect(shown(gui, "Pile").Text).toBe("1.5K")
			t.expect(shown(gui, "Words").Text).toBe("+1.2K/min")
			t.expect(shown(own:FindFirstChild("IncomeSign"), "Words").Text).toBe("Step on the plate")
			model:SetAttribute("PileFull", true)
			w.advance(1)
			t.expect(shown(gui, "Tag"):FindFirstChild("Text").Text).toBe("FULL")
			model:SetAttribute("Pile", 0)
			model:SetAttribute("Income", 0)
			model:SetAttribute("PileFull", false)
			w.advance(1)
			t.expect(plate:FindFirstChild("IncomeSign")).toBeNil()
		end)
		t.it("stack their parts one in the other, as the kit does", function()
			local w = start()
			local _, plate, cubes = plot(w, 7, 20)
			w.advance(1)
			w.fire("PlotCollected", 5)
			for _, gui in { plate:FindFirstChild("IncomeSign"), cubes[1]:FindFirstChild("IncomeSign"), w.find("PlotCoin") } do
				t.expect(gui.ZIndexBehavior).toBe(roblox.Enum.ZIndexBehavior.Sibling)
			end
		end)
		t.it("keep every part of the plate's sign inside it, and coin and number side by side", function()
			local w = start()
			local model, plate = plot(w, 7, 20)
			local screen = w.newInstance("ScreenGui", "Flat", w.playerGui)
			for _, pile in { 5, 1500, 123456, 9.99e14 } do
				for _, full in { false, true } do
					model:SetAttribute("Pile", pile)
					model:SetAttribute("PileFull", full)
					w.advance(1)
					local gui = plate:FindFirstChild("IncomeSign")
					local frame = w.newInstance("Frame", "Board", screen)
					frame.Size = roblox.UDim2.fromOffset(800, 800 * gui.Size.Y.Scale / gui.Size.X.Scale)
					local outer = w.box(frame)
					local boxes = {}
					for _, part in gui:GetChildren() do
						part.Parent = frame
						if part.Visible then
							boxes[part.Name] = w.box(part)
						end
					end
					for _, at in boxes do
						t.expect(at.x >= outer.x - 0.01 and at.x + at.w <= outer.x + outer.w + 0.01).toBe(true)
						t.expect(at.y >= outer.y - 0.01 and at.y + at.h <= outer.y + outer.h + 0.01).toBe(true)
					end
					t.expect(boxes.Coin.x + boxes.Coin.w <= boxes.Pile.x).toBe(true)
					t.expect(boxes.Coin.w).toBeCloseTo(boxes.Coin.h, 1)
					for _, part in frame:GetChildren() do
						part.Parent = gui
					end
					frame:Destroy()
				end
			end
		end)
		t.it("stand only within 60 studs, and never on a plot without an owner", function()
			local w = start()
			local _, near, cubes = plot(w, 3, 55)
			local _, far, farCubes = plot(w, 4, 90)
			local _, empty = plot(w, nil, 20)
			w.advance(1)
			t.expect(near:FindFirstChild("IncomeSign").MaxDistance).toBe(60)
			t.expect(cubes[1]:FindFirstChild("IncomeSign").MaxDistance).toBe(60)
			t.expect(far:FindFirstChild("IncomeSign")).toBeNil()
			t.expect(farCubes[1]:FindFirstChild("IncomeSign")).toBeNil()
			t.expect(empty:FindFirstChild("IncomeSign")).toBeNil()
			w.collection:RemoveTag(cubes[1], "PlotCube") -- streamed out
			w.advance(1)
			t.expect(cubes[1]:FindFirstChild("IncomeSign")).toBeNil()
			w.collection:AddTag(cubes[1], "PlotCube") -- the same part comes back
			w.advance(1)
			t.expect(cubes[1]:FindFirstChild("IncomeSign") ~= nil).toBe(true)
			w.camera.CFrame = CF.new(0, 0, 300)
			w.advance(1)
			t.expect(near:FindFirstChild("IncomeSign")).toBeNil()
			t.expect(cubes[1]:FindFirstChild("IncomeSign")).toBeNil()
		end)
		t.it("make few parts and touch nothing while nothing changes", function()
			local w = start()
			local wings = {}
			for i = 1, Catalog.constants.plotCubesPass do
				wings[i] = "fire"
			end
			local _, plate, cubes = plot(w, 7, 20, wings)
			w.advance(1)
			local parts, writes = 0, 0
			local own = table.clone(cubes)
			table.insert(own, plate)
			for _, part in own do
				for _, gui in part:GetDescendants() do
					parts += 1
					for _, key in { "Text", "Size", "Position", "Thickness", "Visible", "TextColor3" } do
						gui:GetPropertyChangedSignal(key):Connect(function()
							writes += 1
						end)
					end
				end
			end
			t.expect(parts <= 12 * 4 + 15).toBe(true)
			w.advance(5)
			t.expect(writes).toBe(0)
		end)
		t.it("have an outline that gets thinner with the distance, like the words", function()
			local w = start()
			local _, _, cubes = plot(w, 3, 12)
			local function thick()
				w.advance(1)
				return cubes[1]:FindFirstChild("IncomeSign"):FindFirstChild("Income"):FindFirstChildOfClass("UIStroke").Thickness
			end
			local near = thick()
			w.camera.CFrame = CF.new(0, 0, 40)
			local far = thick()
			t.expect(near > far and far >= 1 and near <= 5).toBe(true)
		end)
		t.it("send Coins from the cubes to the collector, none with Reduced Motion", function()
			local w = start()
			local stranger = plot(w, 3, 45)
			stranger:SetAttribute("Pile", 900)
			plot(w, 7, 20)
			-- where each Coin sets off: the fake tween is at its goal at once
			local starts = {}
			local tweens = getfenv(w.signs.start).game:GetService("TweenService")
			local create = tweens.Create
			tweens.Create = function(self, gui, ...)
				table.insert(starts, gui.Adornee.Position + gui.StudsOffsetWorldSpace)
				return create(self, gui, ...)
			end
			w.fire("PlotCollected", 5)
			t.expect(#starts).toBe(12)
			for _, from in starts do -- the own cube, 20 studs away, not the stranger's at 45
				t.expect((from - V3.new(0, 0, -20)).Magnitude < 4).toBe(true)
			end
			local function flying()
				local n = 0
				for _, gui in w.playerGui:GetChildren() do
					n += if gui.Name == "PlotCoin" then 1 else 0
				end
				return n
			end
			t.expect(flying()).toBe(12)
			w.advance(3)
			t.expect(flying()).toBe(0)
			w.guiService.ReducedMotionEnabled = true
			w.fire("PlotCollected", 5)
			t.expect(flying()).toBe(0)
			t.expect(w.warnings).toEqual({})
			t.expect(w.errors).toEqual({})
		end)
	end)

	t.describe("FamilyLook", function()
		t.it("has a plate and a picture for every wing family", function()
			local look = start().load("FamilyLook")
			local Assets = require("../src/shared/Assets")
			for _, family in Families.order do
				t.expect(UiTheme.plates[look[family].color] ~= nil).toBe(true)
				t.expect(Assets.art[look[family].art] ~= nil).toBe(true)
			end
		end)
	end)
end

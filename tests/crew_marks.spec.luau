-- The crewmates in the world, in a fight and on the star map.
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")

local V, CF = roblox.Vector3, roblox.CFrame
local OPEN = V.new(1800, 600, 0)

local function start(options)
	local w = Client.new(options or {})
	w.Ui = w.load("Ui")
	w.load("State").start()
	w.View = w.load("CrewView")
	w.View.start()
	w.Marks = w.load("CrewMarks")
	w.Marks.start()
	w.fire("Profile", Profile.new())
	w.stand(OPEN.X, OPEN.Y, OPEN.Z)
	w.camera.CFrame = CF.lookAt(OPEN, OPEN + V.new(0, 0, -1))
	function w.crew(...)
		local members = { { userId = 1, name = "Me", slot = 1 } }
		for i, id in { ... } do
			table.insert(members, { userId = id, name = "Mate" .. id, slot = i + 1 })
		end
		w.fire("CrewState", { members = members, day = 0, count = 0, shares = {} })
	end
	function w.at(list)
		local spots = {}
		for id, at in list do
			table.insert(spots, { userId = id, x = at.X, y = at.Y, z = at.Z, fight = w.fighting, health = 0.5 })
		end
		w.fire("CrewSpots", spots)
		w.rendered:Fire(1 / 60)
	end
	function w.mark(id)
		local mark = w.find("CrewMarks", "Root", "Mate" .. id)
		return if mark and mark.Visible then mark else nil
	end
	return w
end

return function(t)
	t.describe("CrewMarks.place", function()
		local Marks = start().Marks
		local function place(rel, w, h, boxes)
			return Marks.place(rel, 70, 0, Marks.room({ w = w, h = h }, boxes or {}, 100, 60))
		end
		t.it("stands over somebody on the screen, and points down", function()
			local x, y, turn = place(V.new(0, 0, -100), 1280, 720)
			t.expect({ x, y, turn }).toEqual({ 640, 330, 180 })
			x, y, turn = place(V.new(20, 30, -100), 1280, 720)
			t.expect(x > 640 and y < 330 and turn == 180).toBe(true)
		end)
		t.it("points the way to turn to all others, at the edge of the screen", function()
			local x, y, turn = place(V.new(100, 0, 5), 1280, 720)
			t.expect({ x, y, turn }).toEqual({ 1280 - 57, 360, 90 })
			x, _, turn = place(V.new(-500, 0, -10), 1280, 720)
			t.expect({ x, turn }).toEqual({ 57, -90 })
			_, y, turn = place(V.new(0, 0, 50), 1280, 720) -- straight behind
			t.expect({ y, turn }).toEqual({ 720 - 37, 180 })
		end)
		t.it("stops at a part of the interface, also for somebody behind it", function()
			local boxes = { menu = { x = 1000, y = 200, w = 200, h = 300 } }
			local x, y, turn = place(V.new(100, 0, 5), 1280, 720, boxes)
			t.expect({ x, y, turn }).toEqual({ 1000 - 57, 360, 90 })
			x, _, turn = place(V.new(90, 0, -100), 1280, 720, boxes)
			t.expect(x).toBeCloseTo(1000 - 57)
			t.expect(turn > 80 and turn < 100).toBe(true)
			boxes = { boss = { x = 400, y = 250, w = 480, h = 100 } }
			x, y, turn = place(V.new(0, 0, -100), 1280, 720, boxes) -- no room over them, but below
			t.expect({ x, y, turn }).toEqual({ 640, 390, 0 })
		end)
	end)

	t.describe("Marks and the interface", function()
		local UiLayout = require("../src/shared/UiLayout")
		local Marks = start().Marks
		local STATES = {
			{ menu = 6 }, { flying = true, menu = 6 }, { bar = true, menu = 6 }, { bar = true, flying = true, menu = 6 },
			{ flying = true, flock = true, menu = 6 }, { flying = true, flock = true, bar = true, menu = 4 },
		}
		for _, screen in {
			{ 1280, 720, false }, { 1366, 768, false }, { 1920, 1080, false }, { 3440, 1440, false }, { 1024, 600, false }, { 900, 560, false },
			{ 1600, 560, false }, { 700, 400, false }, { 1024, 768, true }, { 1180, 820, true }, { 1366, 1024, true }, { 1000, 700, true },
			{ 960, 640, true }, { 1000, 600, true }, { 800, 360, true }, { 844, 390, true }, { 740, 360, true }, { 667, 375, true }, { 640, 360, true }, { 568, 320, true },
		} do
			t.it(`{screen[1]}x{screen[2]} {if screen[3] then "touch" else "mouse"}: a mark is never under a part of it, wherever the crewmate is`, function()
				for _, setting in { 0.9, 1, 1.15 } do
					local view = UiLayout.view(screen[1], screen[2], screen[3], setting)
					local phone = view.kind == "phone"
					local h = if phone then 50 else 61
					for number, state in STATES do
						for _, notices in { true, false } do -- a toast and a trade request, or none
						local boxes = UiLayout.boxes(view, state)
						boxes.title = nil -- passes in the middle for a moment
						if not notices then
							boxes.toasts, boxes.request = nil, nil
						end
						if screen[3] then
							boxes.jump = { x = view.w - view.jump.left, y = view.h - view.jump.top, w = view.jump.size, h = view.jump.size }
						end
						for _, w in { 40, if phone then 140 else 210 } do
							local room = Marks.room(view, boxes, w, h)
							local seen = {}
							for i = 0, 71 do
								local a = math.rad(i * 5)
								for _, z in { 60, 0, -20, -60, -130 } do
									local x, y, turn = Marks.place(V.new(math.sin(a) * 60, math.cos(a) * 60, z), 70, 58 / view.scale, room)
									local where = `setting {setting}, state {number}, {i * 5} degrees, {z} ahead: the mark`
									if x - w / 2 < 0 or y - h / 2 < 0 or x + w / 2 > view.w or y + h / 2 > view.h then
										error(`{where} leaves the screen`, 0)
									end
									for id, box in boxes do
										if x - w / 2 < box.x + box.w and box.x < x + w / 2 and y - h / 2 < box.y + box.h and box.y < y + h / 2 then
											error(`{where} lies on {id}`, 0)
										end
									end
									if z == 60 then
										t.expect(math.abs((turn - i * 5 + 180) % 360 - 180) < 0.01).toBe(true)
										seen[`{x // 20} {y // 20}`] = true
									end
								end
							end
							local places = 0
							for _ in seen do
								places += 1
							end
							t.expect(places >= 8).toBe(true) -- they do not all stand at one spot
						end
						end
					end
				end
			end)
		end
	end)

	t.describe("Marks of the crewmates", function()
		t.it("lead to each in space, in their colour, and go with them", function()
			local w = start()
			t.expect(#w.rendered.handlers).toBe(0)
			w.crew(2, 3)
			t.expect(#w.rendered.handlers).toBe(1)
			w.at({ [2] = OPEN + V.new(0, 0, -400), [3] = OPEN + V.new(0, 0, 400) })
			local ahead, behind = w.mark(2), w.mark(3)
			t.expect(ahead:FindFirstChild("PlayerName").Text).toBe("Mate2")
			t.expect(ahead:FindFirstChild("PlayerName").TextColor3).toBe(w.View.color(2))
			t.expect(ahead:FindFirstChild("Arrow").Rotation).toBe(180)
			t.expect(behind:FindFirstChild("Arrow").Rotation ~= 180).toBe(true)
			w.at({ [2] = OPEN + V.new(0, 0, -10) })
			t.expect(w.mark(2)).toBeNil() -- right beside
			t.expect(w.mark(3)).toBeNil() -- defeated
			w.crew(2)
			t.expect(w.find("CrewMarks", "Root", "Mate3")).toBeNil()
			w.fire("CrewState", nil)
			t.expect(#w.rendered.handlers).toBe(0)
			t.expect(w.find("CrewMarks", "Root", "Mate2")).toBeNil()
			t.expect(w.errors).toEqual({})
			t.expect(w.warnings).toEqual({})
		end)
		t.it("hide on the ground far from each other, behind a window and in a fight", function()
			local w = start()
			w.crew(2)
			local crystal, frozen = Layout.places.crystal.center, Layout.places.frozen.center
			w.stand(crystal.x, 510, crystal.z)
			w.at({ [2] = V.new(frozen.x, 510, frozen.z) })
			t.expect(w.mark(2)).toBeNil()
			w.at({ [2] = V.new(crystal.x + 200, 510, crystal.z) })
			t.expect(w.mark(2) ~= nil).toBe(true)
			w.Ui.setState({ fight = true })
			w.at({ [2] = V.new(crystal.x + 200, 510, crystal.z) })
			t.expect(w.mark(2)).toBeNil()
			w.Ui.setState({ fight = false })
			w.Ui.window("Test", { title = "Test" }).open()
			w.at({ [2] = V.new(crystal.x + 200, 510, crystal.z) })
			t.expect(w.mark(2)).toBeNil()
		end)
	end)

	t.describe("Marks on a wide planet", function()
		t.it("lead from one end of the land to the other, and to the station's other side", function()
			local w = start()
			w.crew(2)
			for id, P in Layout.planets do
				local c, far = P.center, P.landRadius - 20
				w.stand(c.x - far, 510, c.z)
				w.at({ [2] = V.new(c.x + far, 510, c.z) })
				t.expect(if w.mark(2) then id else `{id}: no mark`).toBe(id)
				w.at({ [2] = V.new(c.x - far + 60, 510, c.z) })
				t.expect(w.mark(2) ~= nil).toBe(true)
				w.at({ [2] = V.new(c.x - far + 20, 510, c.z) }) -- one sees them
				t.expect(w.mark(2)).toBeNil()
				w.at({ [2] = V.new(0, 510, 0) })
				t.expect(w.mark(2)).toBeNil()
			end
			w.stand(-200, 510, 0)
			w.at({ [2] = V.new(200, 510, 0) })
			t.expect(w.mark(2) ~= nil).toBe(true)
		end)
	end)

	t.describe("The crew in a fight", function()
		for _, size in { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 } } do
			t.it(`{size[1]}x{size[2]}: shows the health of those who fight here`, function()
				local w = start({ width = size[1], height = size[2], touch = size[3] })
				w.crew(2, 3, 4)
				w.Ui.setState({ fight = true })
				w.fighting = true
				w.at({ [2] = OPEN + V.new(50, 0, 0), [3] = OPEN + V.new(0, 0, 60), [4] = OPEN + V.new(5000, 0, 0) })
				w.advance(0.3)
				local holder = w.find("CrewHealth", "Root", "CrewHealth")
				t.expect(#holder:GetChildren()).toBe(2)
				local bar = holder:FindFirstChild("Mate2")
				t.expect(bar:FindFirstChild("Fill").Size.X.Scale).toBe(0.5)
				t.expect(bar:FindFirstChild("Text").Text).toBe("Mate2")
				t.expect(bar:FindFirstChild("Text").TextSize >= size[4]).toBe(true)
				w.Ui.setState({ fight = false })
				w.advance(0.3)
				t.expect(#holder:GetChildren()).toBe(0)
				t.expect(w.Ui.box("crew")).toBeNil()
				t.expect(w.errors).toEqual({})
				t.expect(w.warnings).toEqual({})
			end)
		end
	end)

	t.it("Marks make room for a notice as long as it shows", function()
		for _, size in { { 1280, 662, false, 40 }, { 800, 302, true, -49 }, { 640, 302, true, -75 } } do
			local w = start({ width = size[1], height = size[2], touch = size[3] })
			w.crew(2)
			local ahead = OPEN + V.new(0, size[4], -400)
			w.at({ [2] = ahead })
			t.expect(w.mark(2):FindFirstChild("Arrow").Rotation).toBe(180)
			local before = w.mark(2).Position
			w.Ui.notify("Something happened", "good")
			w.advance(0.3)
			w.at({ [2] = ahead })
			local mark, toast = w.box(w.mark(2)), nil
			for _, gui in w.playerGui:GetDescendants() do
				toast = if gui.Name == "Toast" then w.box(gui) else toast
			end
			t.expect(mark.x < toast.x + toast.w and toast.x < mark.x + mark.w and mark.y < toast.y + toast.h and toast.y < mark.y + mark.h).toBe(false)
			w.advance(6)
			w.at({ [2] = ahead })
			t.expect(w.mark(2).Position).toEqual(before)
			t.expect(w.errors).toEqual({})
			t.expect(w.warnings).toEqual({})
		end
	end)

	t.it("A long name ends in dots, in a mark and in a bar", function()
		for _, size in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			local w = start({ width = size[1], height = size[2], touch = size[3] })
			for _, name in { "WWWWWWWWWWWWWWWWWWWW", string.rep("\u{4E16}", 20) } do
				w.fire("CrewState", { members = { { userId = 1, name = "Me", slot = 1 }, { userId = 2, name = name, slot = 2 }, { userId = 3, name = "Bo", slot = 3 } }, day = 0, count = 0, shares = {} })
				w.fighting = true
				w.at({ [2] = OPEN + V.new(0, 0, -400), [3] = OPEN + V.new(50, 0, 0) })
				local label = w.mark(2):FindFirstChild("PlayerName")
t.expect(label.Text ~= name and string.sub(label.Text, -3) == "..." and utf8.len(label.Text) ~= nil).toBe(true)
				t.expect(w.Ui.textBounds(label.Text, "body", label.TextSize).X <= label.Size.X.Offset).toBe(true)
				w.Ui.setState({ fight = true })
				w.advance(0.3)
				local holder = w.find("CrewHealth", "Root", "CrewHealth")
				local text = holder:FindFirstChild("Mate2"):FindFirstChild("Text")
				t.expect(string.sub(text.Text, -3)).toBe("...")
				t.expect(w.Ui.textBounds(text.Text, "display", text.TextSize).X <= w.Ui.box("crew").w - 8).toBe(true)
				t.expect(holder:FindFirstChild("Mate3"):FindFirstChild("Text").Text).toBe("Bo")
				w.Ui.setState({ fight = false })
				w.advance(0.3)
			end
			t.expect(w.errors).toEqual({})
			t.expect(w.warnings).toEqual({})
		end
	end)

	t.describe("Crewmates on the star map", function()
		t.it("are where they are, move and go", function()
			local w = start({ width = 1280, height = 662 })
			w.load("Tracker").start()
			local map = w.load("StarMap")
			map.start()
			w.crew(2)
			w.at({ [2] = OPEN })
			w.fire("Profile", Profile.new())
			map.toggle()
			w.advance(0.3)
			local sky = w.find("Window_StarMap", "Root", "Window", "Body", "Map", "Face", "Sky")
			local dot, own = sky:FindFirstChild("Mate2"), nil
			for _, child in sky:GetChildren() do
				own = if child.Name == "Arrow" then child else own
			end
			t.expect(dot.Position).toEqual(own.Position) -- both stand at OPEN
			w.at({ [2] = V.new(0, 510, 0) })
			w.advance(0.3)
			t.expect(dot.Position ~= own.Position).toBe(true)
			w.at({})
			w.advance(0.3)
			t.expect(sky:FindFirstChild("Mate2")).toBeNil()
			t.expect(w.errors).toEqual({})
		end)
	end)
end

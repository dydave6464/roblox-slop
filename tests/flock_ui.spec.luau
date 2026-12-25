-- What a player sees of flying together: the ring of light and the words at the Boost button.
local Client = require("./helpers/map_client")

local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }

local function start(size)
	local flown = {}
	local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
		Sounds = { play = function() end },
		FlightController = { setFlock = function(level)
			table.insert(flown, level)
		end },
	} })
	w.flown = flown
	w.Ui = w.load("Ui")
	w.load("FlockUi").start()
	w.Ui.setState({ flying = true })
	function w.tag()
		local holder = w.find("FlockTag", "Root", "Holder")
		return holder and holder:FindFirstChild("Tag")
	end
	function w.said()
		for _, gui in if w.tag() then w.tag():GetDescendants() else {} do
			if gui.ClassName == "TextLabel" then
				return gui.Text, gui.TextSize
			end
		end
		return nil
	end
	function w.draw(seconds)
		for _ = 1, math.floor(seconds * 30) do
			w.rendered:Fire(1 / 30)
		end
	end
	return w
end

return function(t)
	t.describe("Flying together on the screen", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: says how much, in its box, readable`, function()
				for _, setting in if size[1] >= 1000 then { 0.9, 1, 1.15 } else { 1 } do
					local w = start(size)
					w.Ui.setUiSize(setting, true)
					t.expect(w.tag()).toBeNil()
					w.fire("Flock", 0.2, { 2, 3 })
					local text, textSize = w.said()
					t.expect(text).toBe("Together +20 %")
					t.expect(textSize >= 16).toBe(true)
					local at, s, box = w.Ui.box("flock"), w.Ui.view().scale, w.box(w.tag())
					t.expect(box.x >= at.x * s - 6 and box.x + box.w <= (at.x + at.w) * s + 0.1).toBe(true)
					w.fire("Flock", 0, {})
					t.expect(w.tag()).toBeNil()
					t.expect(w.Ui.box("flock")).toBeNil()
					t.expect(#w.errors + #w.warnings).toBe(0)
				end
			end)
		end

		t.it("flies what the server grants, and draws a ring to each partner that comes and goes softly", function()
			local w = start(SCREENS[1])
			local other = w.addPlayer(2, "Mia", 30, 500, 0)
			w.fire("Flock", 0.1, { 2 })
			t.expect(w.flown).toEqual({ 0.1 })
			local beam = w.made.Beam
			w.draw(0.1)
			local early = beam.Transparency.Keypoints[1].Value
			w.draw(1)
			local full = beam.Transparency.Keypoints[1].Value
			t.expect(early > full and full > 0.4 and full < 0.7).toBe(true)
			t.expect((beam.Attachment0.CFrame.Position - w.root.Position).Magnitude < 1e-3).toBe(true)
			t.expect((beam.Attachment1.CFrame.Position - other.Character:FindFirstChild("HumanoidRootPart").Position).Magnitude < 1e-3).toBe(true)
			-- the halves leave to the side, not toward the other one
			t.expect(math.abs(beam.Attachment0.CFrame.RightVector.X) < 1e-3).toBe(true)
			w.fire("Flock", 0, {})
			w.draw(0.2)
			t.expect(beam.Transparency.Keypoints[1].Value > full).toBe(true)
			w.draw(1)
			t.expect(beam.Parent).toBeNil()
			t.expect(#w.rendered.handlers).toBe(0)
		end)

		t.it("does without a partner who is not loaded, straight above, or gone", function()
			local w = start(SCREENS[1])
			w.fire("Flock", 0.2, { 2, 77 })
			w.draw(0.5)
			local other = w.addPlayer(2, "Mia", 0, 540, 0)
			w.draw(0.5)
			other.Character = nil
			w.draw(0.5)
			w.removePlayer(other)
			w.fire("Flock", 0, {})
			w.fire("Flock", "x")
			w.draw(1)
			t.expect(#w.rendered.handlers).toBe(0)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)
	end)
end

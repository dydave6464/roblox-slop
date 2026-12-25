-- What stands on the newer planets is spread over the whole of them, and the Celestial Planet's stone circle
-- keeps to its hours.
local Layout = require("../src/shared/Layout")
local World = require("./helpers/world")

local OBSTACLE = 0.46 -- a flat thing on the ground stays below it: more stops a Meteor Shower (Events)

return function(t)
	local world = World.build()

	local function decor(planetId, wanted)
		local list = {}
		for _, d in world.root[planetId].Decor:GetDescendants() do
			if d:IsA("BasePart") and wanted(d) then
				table.insert(list, d)
			end
		end
		return list
	end

	t.describe("The ground of the newer planets", function()
		t.it("has no quarter without something tall on it", function()
			for _, planetId in { "frozen", "toxic", "celestial" } do
				local P = Layout.planets[planetId]
				local quarters = { 0, 0, 0, 0 }
				for _, d in decor(planetId, function(d)
					return d.CanCollide and d.CFrame.Position.Y > P.groundY + 3
				end) do
					local x, z = d.CFrame.Position.X - P.center.x, d.CFrame.Position.Z - P.center.z
					local quarter = (if x > 0 then 1 else 2) + (if z > 0 then 2 else 0)
					quarters[quarter] += 1
				end
				for _, count in quarters do
					t.expect(`{planetId}: {if count >= 3 then "enough" else count}`).toBe(`{planetId}: enough`)
				end
			end
		end)

		t.it("shows the hour lines of the Celestial Planet over its patches, and they stop nobody", function()
			local P = Layout.planets.celestial
			local lines = decor("celestial", function(d)
				return d.Name == "HourLine"
			end)
			t.expect(#lines >= 10).toBe(true)
			for _, line in lines do
				local top = line.CFrame.Position.Y + line.Size.Y / 2 - P.groundY
				t.expect(top > 0.04 + 24 * 0.012 + 0.04 and top < OBSTACLE).toBe(true)
				t.expect(line.CanCollide or line.CanQuery or line.CanTouch).toBe(false)
				-- it points at the middle of the planet
				local toward = line.CFrame.LookVector
				local x, z = line.CFrame.Position.X - P.center.x, line.CFrame.Position.Z - P.center.z
				t.expect(math.abs(toward.X * z - toward.Z * x)).toBeCloseTo(0, 0.5)
			end
		end)
	end)
end

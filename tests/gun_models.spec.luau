-- The numbers that tools/gun_data.py takes over from Blender. The guns may be made anew, so this checks
-- what every version must keep: complete, turned into Roblox axes, the size of a gun.
local GunModels = require("../src/shared/GunModels")
local GunRules = require("../src/shared/GunRules")

local SLOTS = { body = true, second = true, metal = true, light = true, glass = true }

local function piece(gunId, name)
	for _, p in GunModels[gunId].pieces do
		if p.name == name then
			return p
		end
	end
	error(`no piece {gunId} {name}`)
end

return function(t)
	t.describe("GunModels", function()
		t.it("has every gun, in 10 to 24 pieces with a slot and a size", function()
			for gunId in GunRules.guns do
				local gun, slots, names = GunModels[gunId], {}, {}
				t.expect(#gun.pieces >= 10 and #gun.pieces <= 24).toBe(true)
				for _, p in gun.pieces do
					t.expect(SLOTS[p.slot] and not names[p.name]).toBe(true)
					names[p.name], slots[p.slot] = true, true
					t.expect(#p.centre).toBe(3)
					t.expect(math.min(table.unpack(p.size)) > 0 and #p.size == 3).toBe(true)
				end
				t.expect(slots).toEqual(SLOTS)
			end
			for gunId in GunModels do
				t.expect(GunRules.guns[gunId] ~= nil).toBe(true)
			end
		end)
		t.it("points the muzzle ahead, 3.5 to 6.5 studs long and longer than wide or high", function()
			for _, gun in GunModels do
				local low, high = { 0, 0, 0 }, { 0, 0, 0 }
				for _, p in gun.pieces do
					for i = 1, 3 do
						low[i] = math.min(low[i], p.centre[i] - p.size[i] / 2)
						high[i] = math.max(high[i], p.centre[i] + p.size[i] / 2)
					end
				end
				local length = high[3] - low[3]
				t.expect(length > 3.5 and length < 6.5).toBe(true)
				t.expect(length > high[1] - low[1] and length > high[2] - low[2]).toBe(true)
				local muzzle, left = gun.points.Muzzle, gun.points.LeftGrip
				t.expect(muzzle[1]).toBeCloseTo(0, 0.01)
				t.expect(math.abs(muzzle[3] - low[3]) < 0.3).toBe(true) -- at the front end
				t.expect(left[3] < -0.8 and left[3] > muzzle[3]).toBe(true) -- the left hand before the right one
				t.expect(#gun.points.Cell).toBe(3)
			end
		end)
		t.it("keeps left and right apart", function()
			t.expect(piece("gatling", "armour_left").centre[1] < 0).toBe(true)
			t.expect(piece("gatling", "armour_right").centre[1] > 0).toBe(true)
		end)
		t.it("lets only the barrels of the gatling turn", function()
			local turning = {}
			for gunId, gun in GunModels do
				t.expect(gun.points.Spin ~= nil).toBe(gunId == "gatling")
				for _, p in gun.pieces do
					if p.spin then
						table.insert(turning, `{gunId} {p.name}`)
					end
				end
			end
			table.sort(turning)
			t.expect(turning).toEqual({ "gatling barrel_clamps", "gatling barrel_glow", "gatling barrels" })
		end)
	end)
end

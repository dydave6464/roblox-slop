-- The numbers that tools/wing_data.py takes over from Blender: complete, and fit for the engine.
local fs = require("@lune/fs")

local Assets = require("../src/shared/Assets")
local WINGS = require("./helpers/coming_wings").all
local WingModels = require("../src/shared/WingModels")

return function(t)
	t.describe("WingModels", function()
		t.it("has wings of the catalogue or of a planet to come, with points on bones they have and parents before children", function()
			for wing, model in WingModels do
				t.expect(if WINGS[wing] then wing else `no wing {wing}`).toBe(wing)
				local seen = { root = true }
				for _, b in model.bones do
					t.expect(if seen[b.parent] and not seen[b.name] then "" else `{wing} {b.name}`).toBe("")
					t.expect(#b.rest).toBe(12)
					seen[b.name] = true
				end
				for _, name in { "Tip", "Aura" } do
					t.expect(model.points[name] ~= nil).toBe(true)
				end
				for name, point in model.points do
					t.expect(if seen[point.bone] then "" else `{wing} {name}`).toBe("")
				end
				for _, pair in model.pistons or {} do
					t.expect(seen[pair[1]] and seen[pair[2]]).toBe(true)
				end
				t.expect(#model.bones <= 34).toBe(true)
			end
		end)
		t.it("stays short enough for Roblox, which refuses a script of 200,000 characters", function()
			for _, name in { "WingModels", "WingModels2" } do
				local size = #fs.readFile(`src/shared/{name}.luau`)
				t.expect(if size < 200000 then "" else `{name}: {size}`).toBe("")
			end
		end)
		t.it("knows place and size of exactly the meshes that are uploaded", function()
			for wing, model in WingModels do
				t.expect((model.meshes ~= nil) == (Assets.wings[wing] ~= nil)).toBe(true)
				for name in model.meshes or {} do
					t.expect(if Assets.wings[wing][name] then "" else `{wing} {name}`).toBe("")
				end
				for name in Assets.wings[wing] or {} do
					t.expect(if model.meshes[name] then "" else `{wing} {name}`).toBe("")
				end
			end
		end)
	end)
end

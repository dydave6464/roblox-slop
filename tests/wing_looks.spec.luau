-- The colours that wings, guns and shots share.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local WINGS = require("./helpers/coming_wings").all
local written = require("./helpers/wing_colors")

return function(t)
	t.describe("WingLooks", function()
		local looks = Client.load("src/client/WingLooks.luau", { services = {} })
		local function hex(wingType, mutation)
			local list = { looks.colors(wingType, mutation) }
			for i, c in list do
				list[i] = c:ToHex()
			end
			return table.concat(list, " ")
		end
		t.it("keeps the colours every wing had, in every mutation", function()
			for wingType in WINGS do
				for mutation in Catalog.mutations do
					local key = `{wingType} {mutation}`
					t.expect(`{key}: {hex(wingType, mutation)}`).toBe(`{key}: {written[key]}`)
				end
			end
		end)
		t.it("gives a wing of a later version the look of the first one", function()
			t.expect(looks.of("from_a_later_version")).toBe(looks.of("starter"))
			t.expect(hex("from_a_later_version", "normal")).toBe(written["unknown_wing normal"])
			t.expect(hex("starter", nil)).toBe(written["starter normal"])
		end)
	end)
end

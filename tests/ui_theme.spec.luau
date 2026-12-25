-- Can every text of the interface be read? Contrast after WCAG: 4.5 for text, 3 for edges and large signs.
local UiTheme = require("../src/shared/UiTheme")

local function luminance(c)
	local part = {}
	for i = 1, 3 do
		local v = c[i] / 255
		part[i] = if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * part[1] + 0.7152 * part[2] + 0.0722 * part[3]
end
local function contrast(a, b)
	local x, y = luminance(a), luminance(b)
	return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end
local function over(color, alpha, under)
	local mixed = {}
	for i = 1, 3 do
		mixed[i] = color[i] * alpha + under[i] * (1 - alpha)
	end
	return mixed
end

return function(t)
	local function atLeast(least, what, a, b)
		local found = contrast(a, b)
		t.expect(if found >= least then "" else string.format("%s: %.2f", what, found)).toBe("")
	end

	t.describe("UiTheme contrast", function()
		t.it("lets ink be read on a window and on white plates, at both ends", function()
			for name, ink in UiTheme.ink do
				for _, ground in { UiTheme.body, UiTheme.plates.white } do
					atLeast(4.5, name, ink, ground.top)
					atLeast(4.5, name, ink, ground.bottom)
				end
			end
		end)
		t.it("carries light text by its outline, not by the plate", function()
			for name, light in UiTheme.light do
				atLeast(4.5, name, light, UiTheme.outline)
				atLeast(4.5, name .. " on a track", light, UiTheme.track.bottom)
			end
		end)
		t.it("lets a stat be read on its strip on every plate and on the rainbow", function()
			local grounds = table.clone(UiTheme.rainbow)
			for _, set in { UiTheme.rarity, UiTheme.plates } do
				for _, plate in set do
					table.insert(grounds, plate.top)
					table.insert(grounds, plate.bottom)
				end
			end
			for _, ground in grounds do
				atLeast(4.5, "strip", UiTheme.light.text, over(UiTheme.strip.color, UiTheme.strip.alpha, ground))
			end
		end)
		t.it("shows the outline of every plate but the dark one, and the ring of what is selected", function()
			for _, set in { UiTheme.rarity, UiTheme.plates } do
				for name, plate in set do
					if name ~= "night" then
						atLeast(3, name, UiTheme.outline, plate.top)
						atLeast(3, name, UiTheme.outline, plate.bottom)
					end
				end
			end
			atLeast(3, "ring", UiTheme.selected, UiTheme.outline)
		end)
		t.it("has a tag for every rarity and mutation", function()
			for _, set in { UiTheme.tag, UiTheme.mutation } do
				for name, plate in set do
					t.expect(if UiTheme.plates[plate] then name else "no plate " .. plate).toBe(name)
				end
			end
		end)
	end)
end

-- "Wing Lab": evolving, combining and crafting on a fake client, on every kind of screen.
local fs = require("@lune/fs")

local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")
local UiTheme = require("../src/shared/UiTheme")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

-- wings: { { type, mutation?, stars? } }, called w2, w3, ...
local function open(wings, change, size)
	size = size or SIZES[1]
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	w.load("State").start()
	w.load("LabUi").start()
	local p = Profile.new()
	for i, wing in wings do
		table.insert(p.wings, { id = "w" .. i + 1, wingType = wing[1], mutation = wing[2] or "normal", stars = wing[3] or 0 })
	end
	if change then
		change(p)
	end
	w.profile = p
	w.fire("Profile", p)
	w.prompt("Lab")
	w.advance(0.1)
	function w.window()
		return w.find("Window_Lab")
	end
	function w.body()
		return w.find("Window_Lab", "Root", "Window", "Body")
	end
	function w.press(name)
		(under(w.window(), name) or error("no " .. name)).Activated:Fire()
		w.advance(0.02)
	end
	function w.cells()
		local out = {}
		for _, cell in under(w.window(), "Canvas"):GetChildren() do
			if cell.Visible then
				table.insert(out, cell)
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	function w.pick(n)
		under(w.cells()[n], "Tile").Activated:Fire()
		w.advance(0.02)
	end
	function w.change()
		w.fire("Profile", w.profile)
		w.advance(0.02)
	end
	function w.says(text)
		for _, gui in w.window():GetDescendants() do
			if gui.ClassName == "TextLabel" and string.find(gui.Text, text, 1, true) then
				return gui
			end
		end
		return nil
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local function rich(p)
	p.coins, p.materials, p.minerals = 1e18, { golem_core = 9, titan_ember = 9, frozen_heart = 9, hydra_fang = 9 }, { glowing_crystal = 99, lava_mineral = 99, ancient_robot_part = 99, mutated_energy_stone = 99 }
	p.fragments = { crystal = 5, volcanic = 5 }
end

-- everything of the page is in the body, can be touched and read
local function fits(t, w, size, action)
	local body = w.box(w.body())
	local function inside(gui)
		local at = w.box(gui)
		t.expect(at.x >= body.x and at.x + at.w <= body.x + body.w and at.y >= body.y and at.y + at.h <= body.y + body.h).toBe(true)
		return at
	end
	local button = inside(under(w.window(), action))
	for _, name in { "Before", "After", "Slot1", "Slot2", "Slot3", "Result", "ToGroups", "Costs", "Hint" } do
		local gui = under(w.body(), name)
		if gui then
			inside(gui)
			local at = w.box(gui)
			t.expect(at.y + at.h <= button.y or at.x + at.w <= button.x).toBe(true) -- not under the button
		end
	end
	for _, gui in w.window():GetDescendants() do
		if gui.ClassName == "TextLabel" and gui.Text ~= "" then
			t.expect(gui.TextSize >= if size[1] < 900 then 16 else 18).toBe(true)
		elseif gui.ClassName == "TextButton" and size[3] and gui.Active ~= false then
			local at = w.box(gui)
			t.expect(at.w >= 47.9 and at.h >= 47.9).toBe(true)
		end
	end
	t.expect(cutText(w, w.window())).toEqual({})
	clean(t, w)
end

return function(t)
	t.describe("Evolve", function()
		t.it("waits for a choice, shows before and after, and evolves the chosen wing", function()
			local w = open({ { "fire", "shiny", 2 }, { "shard" } }, rich)
			t.expect(#w.cells()).toBe(1) -- only what can evolve
			t.expect(under(w.body(), "Evolve")).toBeNil()
			w.pick(1)
			t.expect(under(w.body(), "Before") ~= nil and under(w.body(), "After") ~= nil).toBe(true)
			t.expect(w.says("Solar Wings") ~= nil).toBe(true)
			t.expect(w.says("Speed 84 \u{2192} 94") ~= nil).toBe(true)
			w.answer = function()
				w.wait(0.5)
				return { id = "w2", wingType = "solar", mutation = "shiny", stars = 2 }
			end
			w.press("Evolve")
			t.expect(under(w.body(), "Evolve"):GetAttribute("UiEnabled")).toBe(false) -- waits for the answer
			w.press("Evolve")
			w.profile.wings[2].wingType = "solar"
			w.advance(1)
			t.expect(w.invoked).toEqual({ { "Evolve", "w2" } })
			w.change()
			t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("says what is missing and marks each cost", function()
			local w = open({ { "void" } }, function(p)
				p.materials = { golem_core = 5, titan_ember = 1 }
			end)
			w.pick(1)
			t.expect(under(w.body(), "Evolve"):GetAttribute("UiEnabled")).toBe(false)
			t.expect(under(under(w.body(), "Evolve"), "Need").Text).toBe("Need 4 Titan Ember")
			local ticks = {}
			for _, gui in under(w.body(), "Costs"):GetChildren() do
				if gui.Name == "Cost" then
					table.insert(ticks, under(gui, "Tick") ~= nil)
				end
			end
			t.expect(ticks).toEqual({ true, false, false }) -- Golem Core, Titan Ember, Coins
		end)
		t.it("does not evolve a wing on display", function()
			local w = open({ { "fire" } }, function(p)
				rich(p)
				p.plot = { ["2"] = "w2" }
			end)
			t.expect(under(w.cells()[1], "Corner"):GetAttribute("Shows")).toBe("plot")
			w.pick(1)
			t.expect(under(under(w.body(), "Evolve"), "Need").Text).toBe("On display")
			w.press("Evolve")
			t.expect(#w.invoked).toBe(0)
		end)
		t.it("chooses no other wing when the chosen one leaves by a trade", function()
			local w = open({ { "fire" }, { "fire" } }, rich)
			w.pick(1)
			table.remove(w.profile.wings, 2)
			w.change()
			t.expect(#w.cells()).toBe(1)
			t.expect(under(w.body(), "Evolve")).toBeNil()
			t.expect(w.says("Choose a wing") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("does not draw the wings again for other Coins", function()
			local w = open({ { "mechanical" } })
			w.pick(1)
			local before, tile = under(w.body(), "Before"), under(w.cells()[1], "Tile")
			w.profile.coins += 1e6
			w.change()
			t.expect(under(w.body(), "Before") == before and under(w.cells()[1], "Tile") == tile).toBe(true)
		end)
		t.it("names every wing that can evolve when the player has none, whole on all screens", function()
			for _, size in SIZES do
				local w = open({ { "shard" } }, nil, size)
				t.expect(w.says("Mechanical, Fire, Crystal, Inferno, Void, Frozen, Venom and Starlight Wings can") ~= nil).toBe(true)
				t.expect(cutText(w, w.window())).toEqual({})
				clean(t, w)
			end
		end)
		t.it("knows the effect of every evolved wing", function()
			-- the page of a limited wing says its limit instead: the list itself is asked too
			local list = string.match(fs.readFile("src/client/LabUi.luau"), "local EFFECTS = (%b{})")
			for id, evo in Catalog.evolutions do
				t.expect(if string.find(list, `\n\t{evo.to} = "%u`) then evo.to else "missing " .. evo.to).toBe(evo.to)
				local w = open({ { id } }, rich)
				w.pick(1)
				t.expect(w.says("Effect: none")).toBeNil()
				clean(t, w)
			end
		end)
		t.it("has all its parts in the body on all screens, for every wing that evolves", function()
			for _, size in SIZES do
				for id in Catalog.evolutions do
					for _, change in { rich, function() end } do
						local w = open({ { id, "corrupted", 3 } }, change, size)
						w.pick(1)
						fits(t, w, size, "Evolve")
					end
				end
			end
		end)
	end)

	t.describe("Combine", function()
		local FOUR = { { "fire", "charged", 1 }, { "fire", "corrupted", 1 }, { "fire", nil, 1 }, { "fire", "shiny", 1 }, { "shard" }, { "shard" } }
		local function group(wings, change, size)
			local w = open(wings or FOUR, change, size)
			w.press("Tab_combine")
			w.pick(1)
			return w
		end
		t.it("offers only kinds of which there are three", function()
			local w = open(FOUR)
			w.press("Tab_combine")
			t.expect(#w.cells()).toBe(1)
			t.expect(w.says("4 wings") ~= nil).toBe(true)
			clean(t, w)
			w = open({ { "fire" }, { "fire", nil, 1 }, { "fire" } })
			w.press("Tab_combine")
			t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("keeps the rarest mutation, or that of the wing tapped above", function()
			local w = group()
			t.expect(under(under(w.body(), "Combine"), "Need").Text).toBe("Pick 3 more")
			t.expect(under(w.body(), "Combine"):GetAttribute("UiEnabled")).toBe(false)
			for n = 1, 3 do
				w.pick(n) -- best first: corrupted, charged, shiny
			end
			t.expect(under(under(under(w.body(), "Result"), "Tag"), "Text").Text).toBe("Corrupted")
			w.pick(4)
			t.expect(under(w.cells()[4], "Ring")).toBeNil() -- a fourth does not go in
			w.press("Slot2")
			t.expect(under(under(under(w.body(), "Result"), "Tag"), "Text").Text).toBe("Charged")
			w.answer = function()
				return { id = "w9", wingType = "fire", mutation = "charged", stars = 2 }
			end
			w.press("Combine")
			t.expect(w.invoked).toEqual({ { "Combine", { "w3", "w2", "w5" }, "w2" } })
			t.expect(under(w.body(), "Slot1")).toBeNil() -- back at the kinds
			clean(t, w)
		end)
		t.it("marks picked wings by the ring, and the ones the player uses by tick and slot", function()
			local w = group(nil, function(p)
				p.equippedWing, p.gunSlots = "w2", { ["2"] = "w3", ["3"] = "w1" }
			end)
			w.pick(1)
			local seen = {}
			for i, cell in w.cells() do
				local ring, tick, corner = under(cell, "Ring"), under(cell, "Tick"), under(cell, "Corner")
				seen[i] = (if ring and ring.Visible then "ring " else "") .. (if tick and tick.Visible then "worn " else "") .. (if corner then corner:GetAttribute("Shows") else "")
			end
			t.expect(seen).toEqual({ "ring 2", "worn ", "", "" }) -- corrupted (w3), charged (w2), shiny, normal
		end)
		t.it("tells in the hint how many are missing where the button has no room, and draws the button once", function()
			for i, size in SIZES do
				local w = group(nil, nil, size)
				local narrow = i == 2 or i == 3
				t.expect(under(w.body(), "Hint").Text).toBe(if narrow then "Pick 3 more wings." else "Choose three wings.")
				local button = under(w.body(), "Combine")
				t.expect(under(button, "Need") == nil).toBe(narrow)
				t.expect(button:GetAttribute("UiEnabled")).toBe(false)
				local drawn = under(button, "Content"):GetChildren()[1]
				w.profile.coins += 5
				w.change()
				t.expect(under(under(w.body(), "Combine"), "Content"):GetChildren()[1] == drawn).toBe(true)
			end
		end)
		t.it("shows the mutation of the wings in the three places on every screen", function()
			for _, size in SIZES do
				local w = group(nil, nil, size)
				for n = 1, 3 do
					w.pick(n)
					local slot = under(w.body(), "Slot" .. n)
					t.expect(under(slot, "Tag") ~= nil or under(slot, "MutationMark") ~= nil).toBe(true)
				end
			end
		end)
		t.it("drops a picked wing that leaves, and goes back when fewer than three are left", function()
			local w = group()
			w.pick(1)
			w.pick(2)
			table.remove(w.profile.wings, 3) -- the corrupted one
			w.change()
			t.expect(under(under(w.body(), "Combine"), "Need").Text).toBe("Pick 2 more")
			table.remove(w.profile.wings, 2)
			w.change()
			t.expect(under(w.body(), "Combine")).toBeNil()
			t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("goes back with the arrow", function()
			local w = group()
			w.pick(1)
			w.press("ToGroups")
			t.expect(under(w.body(), "Slot1")).toBeNil()
			w.pick(1)
			t.expect(under(under(w.body(), "Combine"), "Need").Text).toBe("Pick 3 more")
			t.expect(under(w.body(), "Combine"):GetAttribute("UiEnabled")).toBe(false)
		end)
		t.it("warns before own wings are joined with one from a trade, and asks once more", function()
			for _, size in SIZES do
				for _, setting in { 0.9, 1.15 } do
					local w = group({ { "phoenix" }, { "phoenix" }, { "phoenix" }, { "phoenix" } }, function(p) -- with the longest limit note
						p.wings[2].traded = true
					end, size)
					w.load("Ui").setUiSize(setting, true)
					w.advance(0.1)
					for n = 1, 3 do
						w.pick(n)
					end
					local said = w.says("One is from a trade: the new wing counts as traded.") ~= nil
					t.expect(said).toBe(true)
					t.expect(cutText(w, w.window())).toEqual({})
					w.press("Combine")
					w.press("Combine") -- a double tap is one tap
					t.expect(under(w.body(), "Combine").Text).toBe("Sure?")
					t.expect(cutText(w, w.window())).toEqual({})
					t.expect(#w.invoked).toBe(0)
					w.advance(4.5)
					t.expect(under(w.body(), "Combine").Text).toBe("Combine")
					w.answer = function()
						return { id = "w3", wingType = "phoenix", mutation = "normal", stars = 1, traded = true }
					end
					w.press("Combine")
					w.advance(0.5)
					w.press("Combine")
					t.expect(#w.invoked).toBe(1)
					clean(t, w)
				end
			end
		end)
		t.it("does not ask when all three are from a trade, or none", function()
			for _, traded in { true, false } do
				local w = group({ { "fire" }, { "fire" }, { "fire" } }, function(p)
					for i = 2, 4 do
						p.wings[i].traded = if traded then true else nil
					end
				end)
				for n = 1, 3 do
					w.pick(n)
				end
				t.expect(w.says("from a trade")).toBeNil()
				w.answer = function()
					return { id = "w2", wingType = "fire", mutation = "normal", stars = 2 }
				end
				w.press("Combine")
				t.expect(#w.invoked).toBe(1)
			end
		end)
		t.it("has all its parts in the body on all screens", function()
			for _, size in SIZES do
				local w = group(nil, nil, size)
				fits(t, w, size, "Combine")
				for n = 1, 3 do
					w.pick(n)
				end
				fits(t, w, size, "Combine")
			end
		end)
	end)

	t.describe("Craft", function()
		t.it("shows the odds, or that there are none, and follows a late answer", function()
			for _, size in SIZES do
				local w = open({}, rich, size)
				w.press("Tab_craft")
				t.expect(string.find(under(w.body(), "Note").Text, "always Normal") ~= nil).toBe(true) -- no answer yet counts as restricted
				w.player:SetAttribute("PaidRandomRestricted", false)
				w.advance(0.1)
				local note = under(w.body(), "Note")
				t.expect(string.find(note.Text, "Corrupted 0.5%", 1, true) ~= nil).toBe(true)
				if size[1] < 900 then -- behind the "?"
					t.expect(under(w.body(), "Chances").Visible).toBe(false)
					w.press("Help")
					t.expect(under(w.body(), "Chances").Visible).toBe(true)
				end
				local at = w.box(note)
				local s = w.load("Ui").view().scale
				t.expect(w.load("Ui").textBounds(note.Text, "body", note.TextSize, at.w / s).Y * s <= at.h).toBe(true)
				clean(t, w)
			end
		end)
		t.it("fills a dot for each fragment and crafts with five", function()
			local w = open({}, function(p)
				p.fragments = { crystal = 5, volcanic = 2 }
			end)
			w.press("Tab_craft")
			local magenta = UiTheme.plates.magenta.lip
			local full, needs = {}, {}
			for _, card in under(w.body(), "List"):GetChildren() do
				if card.Name == "Card" then
					local n = 0
					for _, gui in card:GetDescendants() do
						if gui.Name == "Dot" and math.round(under(gui, "Lip").BackgroundColor3.R * 255) == magenta[1] then
							n += 1
						end
					end
					table.insert(full, n)
					local need = under(under(card, "Craft"), "Need")
					table.insert(needs, if need then need.Text else "ready")
				end
			end
			t.expect(full).toEqual({ 5, 2, 0, 0, 0 })
			t.expect(needs).toEqual({ "ready", "Need 3 more", "Need 5 more", "Need 5 more", "Need 5 more" })
			w.answer = function()
				return { id = "w9", wingType = "ancient_shard", mutation = "normal", stars = 0 }
			end
			w.press("Craft")
			t.expect(w.invoked).toEqual({ { "Craft", "crystal" } })
			clean(t, w)
		end)
		t.it("crafts once for two taps, also between the answer and the new profile", function()
			local w = open({}, function(p)
				p.fragments = { crystal = 10 }
			end)
			w.press("Tab_craft")
			w.answer = function()
				return { id = "w9", wingType = "ancient_shard", mutation = "normal", stars = 0 }
			end
			w.press("Craft")
			w.press("Craft")
			t.expect(#w.invoked).toBe(1)
			w.profile.fragments.crystal = 5
			w.change()
			w.press("Craft") -- the profile is here
			t.expect(#w.invoked).toBe(2)
			w.advance(1.1) -- none comes: not for ever
			w.press("Craft")
			t.expect(#w.invoked).toBe(3)
			clean(t, w)
		end)
		t.it("can be tried again at once after a refusal", function()
			local w = open({}, rich)
			w.press("Tab_craft")
			w.answer = function()
				return nil, "locked"
			end
			w.press("Craft")
			w.press("Craft")
			t.expect(#w.invoked).toBe(2)
		end)
		t.it("says when there is no room for another wing", function()
			local many = {}
			for i = 1, Catalog.constants.wingLimit - 1 do
				many[i] = { "shard" }
			end
			local w = open(many, rich)
			w.press("Tab_craft")
			t.expect(under(under(w.body(), "Craft"), "Need").Text).toBe("No room for wings")
		end)
		t.it("has its button in the body on all screens", function()
			for _, size in SIZES do
				local w = open({}, function() end, size)
				w.press("Tab_craft")
				fits(t, w, size, "Craft")
			end
		end)
	end)

	t.describe("Wing Lab", function()
		t.it("closes when the player walks away", function()
			local w = open({ { "fire" } })
			t.expect(w.window().Enabled).toBe(true)
			w.stand(0, 500, 29)
			w.heartbeat:Fire(0.1)
			t.expect(w.window().Enabled).toBe(true)
			w.stand(0, 500, 31)
			w.heartbeat:Fire(0.1)
			t.expect(w.window().Enabled).toBe(false)
			w.change()
			clean(t, w)
		end)
	end)
end

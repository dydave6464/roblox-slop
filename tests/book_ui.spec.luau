-- The page "Book" of "My Wings" on a fake client, on every kind of screen.
local Book = require("../src/shared/Book")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

-- found: keys of the book, or a number: so many entries
local function open(found, change, size)
	size = size or SIZES[1]
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	w.dots = {}
	w.load("Ui").setDot = function(button, source, on)
		w.dots[button .. ":" .. source] = on
	end
	w.load("State").start()
	w.load("BookUi").start() -- before the window is made: the modules start in any order
	w.load("Inventory").start()
	local p = Profile.new()
	if type(found) == "number" then
		local order = {}
		for wingType in Catalog.wings do
			for _, mutation in Book.mutations(wingType) do
				table.insert(order, Bonus.bookKey(wingType, mutation))
			end
		end
		table.sort(order)
		found = table.move(order, 1, found, 1, {})
	end
	for _, key in found or {} do
		p.book[key] = true
	end
	if change then
		change(p)
	end
	w.profile = p
	w.fire("Profile", p)
	w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
	w.advance(0.1)
	function w.window()
		return w.find("Window_Wings")
	end
	function w.body()
		return w.find("Window_Wings", "Root", "Window", "Body")
	end
	function w.press(name)
		(under(w.window(), name) or error("no " .. name)).Activated:Fire()
		w.advance(0.02)
	end
	w.press("Tab_book")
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
	function w.name()
		return under(under(w.body(), "Pane"), "Name").Text
	end
	-- "x--" for the parts of this name that are found
	function w.marks(gui, name)
		local parts = {}
		for _, part in gui:GetDescendants() do
			if part.Name == name then
				table.insert(parts, if part:GetAttribute("Found") then "x" else "-")
			end
		end
		return table.concat(parts)
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

return function(t)
	t.describe("The book", function()
		t.it("has a tile for each wing of a family with a dot for each mutation, dark until one is found", function()
			local w = open({ "shard:normal", "shard:shiny", "crystal_wings:corrupted" })
			w.press("Family_crystal")
			t.expect(#w.cells()).toBe(6)
			t.expect(w.marks(w.cells()[1], "Dot")).toBe("xx---")
			t.expect(w.marks(w.cells()[2], "Dot")).toBe("----x")
			t.expect(w.marks(w.cells()[3], "Dot")).toBe("-----")
			local function dark(cell)
				return under(cell, "Picture"):FindFirstChildOfClass("ViewportFrame").ImageColor3 ~= nil -- only a dark one is tinted
			end
			t.expect({ dark(w.cells()[1]), dark(w.cells()[3]) }).toEqual({ false, true })
			w.press("Family_void")
			t.expect(w.marks(w.cells()[3], "Dot")).toBe("-") -- Nebula Wings have no mutations
			clean(t, w)
		end)
		t.it("shows first a wing that is still to be found, then the chosen one with its mutations and where it is", function()
			local all = {}
			for _, mutation in Catalog.mutationOrder do
				table.insert(all, "shard:" .. mutation)
			end
			local w = open(all)
			w.press("Family_crystal")
			t.expect(w.name()).toBe("Crystal Wings")
			t.expect(under(w.body(), "Where").Text).toBe("Get it: Crystal Golem, " .. Catalog.planets.crystal.name)
			t.expect(under(under(w.body(), "All"), "Text").Text).toBe("All five: +5 %")
			t.expect(under(under(w.body(), "Entry"), "Gives").Text).toBe("+1 %")
			w.pick(1)
			t.expect(w.name()).toBe("Shard Wings")
			t.expect(w.marks(under(w.body(), "Pane"), "Entry")).toBe("xxxxx")
			t.expect(under(under(w.body(), "All"), "Text").Text).toBe("Complete!")
			t.expect(under(w.cells()[1], "Tick").Visible).toBe(true)
			clean(t, w)
		end)
		t.it("tells what is found and what it gives", function()
			local w = open({ "fire:normal", "fire:shiny", "fire:charged", "fire:celestial", "fire:corrupted", "shard:normal" })
			t.expect(under(w.body(), "Found").Text).toBe("6 found: ")
			t.expect(under(w.body(), "Bonus").Text).toBe("+11 % Coins")
		end)
		t.it("follows a new entry, and draws nothing again for other Coins", function()
			local w = open({ "starter:normal" })
			w.press("Family_fire")
			local tile, picture = under(w.cells()[1], "Tile"), under(w.body(), "Ground")
			w.profile.coins += 1000
			w.change()
			t.expect(under(w.cells()[1], "Tile") == tile and under(w.body(), "Ground") == picture).toBe(true)
			w.profile.book["fire:shiny"] = true
			w.change()
			t.expect(w.marks(w.cells()[1], "Dot")).toBe("-x---")
			t.expect(w.marks(under(w.body(), "Pane"), "Entry")).toBe("-x---")
			clean(t, w)
		end)
	end)

	t.describe("The rewards of the book", function()
		t.it("name the next step and everything it gives", function()
			for i, step in Book.steps do
				local found = step.entries - 1
				if step.entries > Book.total() then
					continue
				end
				local w = open(found, function(p)
					for before = 1, i - 1 do
						p.bookSteps[tostring(Book.steps[before].entries)] = true
					end
				end)
				t.expect(under(w.body(), "Claim")).toBeNil()
				local bar = under(under(w.body(), "Top"), "Bar")
				t.expect(under(bar, "Text").Text).toBe(found .. "/" .. step.entries)
				local goods, parts = 0, 0
				for _ in step.reward do
					parts += 1
				end
				for _, gui in under(w.body(), "Top"):GetDescendants() do
					goods += if gui.Name == "Good" then 1 else 0
				end
				t.expect(goods).toBe(parts)
				t.expect(w.dots["wings:book"]).toBe(false)
			end
		end)
		t.it("promise nothing that this version does not have wings for", function()
			for _, size in SIZES do
				local w = open(Book.total(), function(p)
					for _, step in Book.steps do
						p.bookSteps[tostring(step.entries)] = if step.entries <= Book.total() then true else nil
					end
				end, size)
				local text = if Book.steps[#Book.steps].entries > Book.total() then "More wings come with new planets" else "You have every reward of the book!"
				t.expect(under(w.body(), "Done").Text).toBe(text)
				local top = under(w.body(), "Top")
				t.expect(under(top, "Bar") == nil and under(top, "Good") == nil and under(top, "Next") == nil).toBe(true)
				t.expect(cutText(w, w.window())).toEqual({})
				clean(t, w)
			end
		end)
		t.it("keep everything clear of the button when much is found", function()
			for _, size in SIZES do
				for _, found in { 5, 45, 70, Book.total() } do
					local w = open(found, nil, size)
					local button = w.box(under(w.body(), "Claim"))
					for _, gui in under(w.body(), "Top"):GetDescendants() do
						if (gui.ClassName == "TextLabel" or gui.ClassName == "ImageLabel") and not gui:FindFirstAncestorOfClass("TextButton") then
							local at = w.box(gui)
							t.expect(at.x + at.w <= button.x).toBe(true)
						end
					end
					t.expect(cutText(w, under(w.body(), "Top"))).toEqual({})
				end
			end
		end)
		t.it("are claimed once for two taps, in order, and set the dot of the menu", function()
			local w = open(12)
			t.expect(w.dots["wings:book"]).toBe(true)
			w.answer = function()
				w.wait(0.3)
				return { auraPoints = 50 }
			end
			w.press("Claim")
			w.press("Claim")
			w.advance(0.5)
			w.press("Claim") -- the answer is here, the profile is not
			t.expect(w.invoked).toEqual({ { "BookClaim", 5 } })
			w.profile.bookSteps["5"] = true
			w.change()
			w.press("Claim")
			t.expect(w.invoked[2]).toEqual({ "BookClaim", 10 })
			w.advance(0.5)
			w.profile.bookSteps["10"] = true
			w.change()
			t.expect(under(w.body(), "Claim")).toBeNil()
			t.expect(w.dots["wings:book"]).toBe(false)
			clean(t, w)
		end)
		t.it("can be claimed again after a refusal, or when no profile comes", function()
			local w = open(5)
			w.answer = function()
				return nil, "inventory_full"
			end
			w.press("Claim")
			t.expect(under(w.body(), "Claim"):GetAttribute("UiEnabled")).toBe(true)
			w.answer = function()
				return { auraPoints = 50 }
			end
			w.press("Claim")
			t.expect(under(w.body(), "Claim"):GetAttribute("UiEnabled")).toBe(false)
			w.advance(1.1)
			t.expect(under(w.body(), "Claim"):GetAttribute("UiEnabled")).toBe(true)
			clean(t, w)
		end)
		t.it("end with a word when all are taken", function()
			local w = open(Book.total(), function(p)
				for _, step in Book.steps do
					p.bookSteps[tostring(step.entries)] = true
				end
			end)
			t.expect(under(w.body(), "Done") ~= nil).toBe(true)
			t.expect(cutText(w, w.window())).toEqual({})
			clean(t, w)
		end)
	end)

	t.describe("The page of the book", function()
		t.it("has all its parts in the body, large enough to touch and to read, for every wing on every screen", function()
			for _, size in SIZES do
				for _, found in { 0, 45 } do
					local w = open(found, nil, size)
					local body = w.box(w.body())
					local function inside(gui)
						local at = w.box(gui)
						t.expect(at.x >= body.x and at.x + at.w <= body.x + body.w and at.y >= body.y and at.y + at.h <= body.y + body.h).toBe(true)
						return at
					end
					for _, one in Book.pages(w.profile) do
						w.press("Family_" .. one.id)
						for n = 1, #w.cells() do
							w.pick(n)
							t.expect(cutText(w, w.window())).toEqual({})
							local where = inside(under(w.body(), "Where"))
							for _, gui in under(w.body(), "Pane"):GetDescendants() do
								if gui.Name == "Entry" or gui.Name == "Ground" then
									local at = inside(gui)
									t.expect(at.y + at.h <= where.y + 0.1).toBe(true)
									t.expect(at.h >= if gui.Name == "Ground" then 80 else 20).toBe(true)
								end
							end
						end
					end
					for _, gui in w.window():GetDescendants() do
						if gui.ClassName == "TextLabel" and gui.Text ~= "" then
							t.expect(gui.TextSize >= if size[1] < 900 then 16 else 18).toBe(true)
						elseif gui.ClassName == "TextButton" and size[3] then
							local at = w.box(gui)
							t.expect(at.w >= 47.9 and at.h >= 47.9).toBe(true)
						end
					end
					clean(t, w)
				end
			end
		end)
		t.it("keeps four columns beside a pane of 310 on a phone of 800x360, and a whole row in sight", function()
			local w = open(0, nil, SIZES[4])
			w.press("Family_fire")
			local s = w.load("Ui").view().scale
			local first, fourth, grid = w.box(under(w.cells()[1], "Tile")), w.box(under(w.cells()[4], "Tile")), w.box(under(w.body(), "Grid"))
			t.expect(first.y).toBe(fourth.y)
			t.expect(first.w / s).toBeCloseTo(100, 0.01)
			t.expect(w.box(under(w.body(), "Pane")).w / s).toBeCloseTo(310, 0.01)
			t.expect(first.y + first.h <= grid.y + grid.h).toBe(true)
		end)
		t.it("leaves room for sort, filter and count beside three tabs", function()
			for i = 4, 5 do
				local w = open(0, nil, SIZES[i])
				for _, id in { "wings", "auras", "book" } do
					w.press("Tab_" .. id)
					local last = w.box(under(w.window(), "Tab_book"))
					for _, name in { "Sort", "Count", "Families" } do
						local gui = under(w.window(), name)
						t.expect(gui == nil or last.x + last.w <= w.box(gui).x).toBe(true)
					end
					t.expect(under(w.window(), "Tab_" .. id).Text ~= "").toBe(true) -- the open one keeps its word
				end
				t.expect(under(w.window(), "Tab_wings").Text).toBe(if i == 4 then "Wings" else "")
			end
		end)
	end)
end

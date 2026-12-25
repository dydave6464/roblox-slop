-- The collection book: its pages and gifts (src/shared/Book.luau) and its server side.
local fs = require("@lune/fs")

local Bonus = require("../src/shared/Bonus")
local Book = require("../src/shared/Book")
local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local Families = require("../src/shared/Families")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local VISUALS = fs.readFile("src/client/WingVisuals.luau")

-- Fills the book up to `count` entries.
local function fill(profile, count)
	local ids = {}
	for id in Catalog.wings do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		for _, mutation in Book.mutations(id) do
			if Bonus.bookCount(profile) >= count then
				return
			end
			Book.add(profile, id, mutation)
		end
	end
end

local function serve()
	local w = Fakes.new()
	w.Data.start()
	local handlers, notes = {}, {}
	local service = w.load("src/server/Book.luau", {
		Remotes = {
			handle = function(name, f)
				handlers[name] = f
			end,
			event = function()
				return { FireClient = function(_, _, text)
					table.insert(notes, text)
				end }
			end,
		},
		ReplicatedStorage = { Shared = { Bonus = Bonus, Book = Book, Rewards = Rewards } },
	}, {})
	service.start()
	local player = w.join(1)
	w.settle()
	return w, player, w.Data.get(player), handlers, notes
end

return function(t)
	t.describe("Book", function()
		t.it("has every wing on exactly one page", function()
			local seen, total = {}, 0
			for _, page in Book.pages(Profile.new()) do
				total += page.total
				for _, wing in page.wings do
					t.expect(seen[wing.wingType]).toBeNil()
					seen[wing.wingType] = true
				end
			end
			for id in Catalog.wings do
				t.expect(if seen[id] then id else "no page").toBe(id)
			end
			t.expect(total).toBe(Book.total())
		end)
		t.it("leaves out the families of planets that are not built", function()
			for _, page in Book.pages(Profile.new()) do
				t.expect(page.id == Families.special.id or Families.isBuilt(page.id)).toBe(true)
			end
		end)
		t.it("says where each wing is to be found", function()
			for id in Catalog.wings do
				t.expect(Book.where(id) ~= "Not found yet").toBe(true)
			end
			t.expect(Book.where("geode")).toBe("Crystal Golem, Crystal Planet")
			t.expect(Book.where("mechanical")).toBe("Wing Shop, 25K Coins")
			t.expect(Book.where("pathfinder")).toBe("Star map: find 12 places") -- Explore's reward at 12
			t.expect(Book.where("solar")).toBe("Evolve Fire Wings in the Wing Lab")
		end)
		t.it("offers no mutation of a wing that never has one", function()
			for _, id in { "starter", "nebula", "pathfinder", "fortune" } do
				t.expect(#Book.mutations(id)).toBe(1)
			end
			t.expect(#Book.mutations("prismatic")).toBe(5)
		end)
		t.it("adds an entry once and refuses what does not exist", function()
			local p = Profile.new()
			t.expect(Book.add(p, "fire", "shiny")).toBe(true)
			t.expect(Book.add(p, "fire", "shiny")).toBe(false)
			t.expect(Book.add(p, "fire", "golden")).toBe(false)
			t.expect(Book.add(p, "bogus", "normal")).toBe(false)
			t.expect(Book.add(p, nil, nil)).toBe(false)
			t.expect((Bonus.bookCount(p))).toBe(1)
		end)
		t.it("marks a wing complete when the bonus does", function()
			local p = Profile.new()
			for i, mutation in Catalog.mutationOrder do
				t.expect(Book.isComplete(p, "fire")).toBe(false)
				Book.add(p, "fire", mutation)
				t.expect(Bonus.book(p)).toBeCloseTo(0.01 * i + (if i == 5 then 0.05 else 0))
			end
			t.expect(Book.isComplete(p, "fire")).toBe(true)
		end)
	end)

	t.describe("Book steps", function()
		t.it("give every gift once, when it is reached", function()
			local p = Profile.new()
			for _, step in Book.steps do
				local n = step.entries
				if n > Book.total() then
					continue -- comes with the next planets
				end
				fill(p, n - 1)
				t.expect(Book.stepState(p, n)).toBe("locked")
				t.expect(select(2, Book.claim(p, n))).toBe("locked")
				fill(p, n)
				t.expect(Book.stepState(p, n)).toBe("ready")
				local points = p.auraPoints
				local given = Book.claim(p, n)
				t.expect(given ~= nil).toBe(true)
				t.expect(p.auraPoints - points).toBe(step.reward.auraPoints or 0)
				points = p.auraPoints
				t.expect(select(2, Book.claim(p, n))).toBe("claimed")
				t.expect(p.auraPoints).toBe(points)
			end
			t.expect(p.trails.skyglow).toBe(true)
			t.expect(p.trail).toBe("skyglow") -- none was worn
		end)
		t.it("do not take off the trail that is worn", function()
			local p = Profile.new()
			p.trail, p.trails.stardust = "stardust", true
			fill(p, 20)
			t.expect(Book.claim(p, 20).trail).toBe("skyglow")
			t.expect(p.trail).toBe("stardust")
			t.expect(p.trails.skyglow).toBe(true)
		end)
		t.it("can all be given", function()
			for _, step in Book.steps do
				t.expect(Rewards.give(Profile.new(), step.reward) ~= nil).toBe(true)
			end
		end)
		t.it("give only trails that can be drawn", function()
			for _, step in Book.steps do
				local trail = step.reward.trail
				t.expect(trail == nil or string.find(VISUALS, `\n\t{trail} = {"{"}\n\t\tribbon`) ~= nil).toBe(true)
			end
		end)
		t.it("stay claimed after saving and loading", function()
			local p = Profile.new()
			fill(p, 5)
			Book.claim(p, 5)
			local again = Profile.reconcile(Profile.toSave(p))
			t.expect(select(2, Book.claim(again, 5))).toBe("claimed")
		end)
		t.it("refuse everything that is no step", function()
			local p = Profile.new()
			fill(p, 50)
			for _, bad in { 0, -5, 6, 5.5, 0 / 0, math.huge, "5", true, {} } do
				t.expect(select(2, Book.claim(p, bad))).toBe("unknown")
			end
			t.expect(select(2, Book.claim(p, nil))).toBe("unknown")
			t.expect(next(p.bookSteps)).toBeNil()
		end)
	end)

	t.describe("Book service", function()
		t.it("writes down gained wings and never traded ones", function()
			local w, player, profile, _, notes = serve()
			t.expect((Bonus.bookCount(profile))).toBe(1) -- the starter wings
			local wing = Rules.addWing(profile, "fire", 0.85)
			t.expect((Bonus.bookCount(profile))).toBe(1) -- in the storage only, as after a trade
			w.Progress.wing(player, wing, "shop")
			t.expect(Book.has(profile, "fire", "shiny")).toBe(true)
			t.expect(notes).toEqual({ "New in your collection: Shiny Fire Wings, +1 % Coins" })
			w.Progress.wing(player, wing, "shop")
			w.Progress.record(player, "mine", 5, { mineralId = "quartz" })
			t.expect(#notes).toBe(1)
			t.expect(#w.warnings).toBe(0)
		end)
		t.it("names the larger bonus of the last mutation", function()
			local w, player, _, _, notes = serve()
			for _, mutation in Catalog.mutationOrder do
				w.Progress.wing(player, { wingType = "fire", mutation = mutation }, "shop")
			end
			t.expect(notes[5]).toBe("New in your collection: Corrupted Fire Wings, +6 % Coins")
		end)
		t.it("gives a step by its remote, once", function()
			local w, player, profile, handlers = serve()
			fill(profile, 5)
			t.expect(handlers.BookClaim(player, 5).auraPoints).toBe(50)
			t.expect(select(2, handlers.BookClaim(player, 5))).toBe("cooldown")
			w.advance(1)
			t.expect(select(2, handlers.BookClaim(player, 5))).toBe("claimed")
			t.expect(profile.auraPoints).toBe(50)
			w.leave(player)
			w.advance(1)
			t.expect(select(2, handlers.BookClaim(player, 5))).toBe("no_profile")
			t.expect(w.record(1).profile.bookSteps["5"]).toBe(true)
		end)
	end)
end

-- One player at the last planet of all, through everything that goes by the planets: the ascension, the
-- quests, the collection book, the leaderboards, the plot's limit and the save.
local Ascension = require("../src/shared/Ascension")
local Boards = require("../src/shared/Boards")
local Book = require("../src/shared/Book")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local NOW = 1_700_000_000
local DAY = 86400

local function atTheEnd()
	local p = Profile.new()
	for _, id in Catalog.planetOrder do
		p.unlocked[id] = true
		Explore.discover(p, id)
	end
	p.pickaxe, p.upgrades.backpack = "nova_hammer", #Catalog.backpack.levels
	p.coins, p.earned = 5e30, 8e30
	p.defeated.star_warden, p.defeatedSince.star_warden = 2, 1
	return p
end

return function(t)
	t.describe("A player at the last planet", function()
		t.it("finds the five planets in the order they are reached, all built", function()
			t.expect(Catalog.planetOrder).toEqual({ "crystal", "volcanic", "frozen", "toxic", "celestial" })
			for _, id in Catalog.planetOrder do
				t.expect(Layout.planets[id] ~= nil).toBe(true)
			end
			t.expect(Explore.highestPlanet(atTheEnd())).toBe("celestial")
		end)

		t.it("ascends from Celestial, after its guardian, for 5No", function()
			t.expect(Ascension.planet()).toBe("celestial")
			local p = atTheEnd()
			local texts = {}
			for i, need in Ascension.needs(p).list do
				texts[i] = need.text
			end
			t.expect(texts).toEqual({ "Unlock the Celestial Planet", "Defeat the Star Warden", "Pay 5No Coins" })
			-- Toxic and its guardian were enough while it was the last one
			local before = atTheEnd()
			before.unlocked.celestial = nil
			t.expect(select(2, Ascension.ascend(before, 1, NOW))).toBe("planet")
			before = atTheEnd()
			before.defeatedSince = { blight_hydra = 3 }
			t.expect(select(2, Ascension.ascend(before, 1, NOW))).toBe("guardian")
			t.expect(Ascension.ascend(p, 1, NOW).ascension).toBe(1)
			t.expect(p.unlocked).toEqual({ crystal = true })
			t.expect(p.places.celestial).toBe(true)
			t.expect(p.defeated.star_warden).toBe(2)
		end)

		t.it("may get the Star Warden in a quest, and is paid by Celestial's mining", function()
			local p, seen = atTheEnd(), false
			for day = 0, 40 do
				Quests.refresh(p, 7, NOW + day * DAY, function()
					return 0.5
				end)
				for id in p.quests.progress do
					if string.find(id, "damage_", 1, true) then
						t.expect(string.find(id, "damage_celestial", 1, true) ~= nil).toBe(true)
						t.expect(string.find(Quests.text(p, id), "K damage to guardians", 1, true) ~= nil).toBe(true)
						seen = true
					end
				end
			end
			t.expect(seen).toBe(true)
			local toxic = atTheEnd()
			toxic.unlocked.celestial = nil
			t.expect(Rewards.preview(p, { minutes = 10 }).coins > 100 * Rewards.preview(toxic, { minutes = 10 }).coins).toBe(true)
			t.expect(Economy.activePerMinute(p) > 1e20).toBe(true)
		end)

		t.it("gets the week's wing from the Star Warden", function()
			local p, got = atTheEnd(), {}
			for i = 0, 99 do
				got[Rewards.guardianWing(p, i / 100, 0.5).wingType] = true
			end
			t.expect(got).toEqual({ comet = true, starlight = true }) -- the common and the rare one
		end)

		t.it("finds all wings in the book, and where each comes from", function()
			local pages, wings = Book.pages(atTheEnd()), 0
			t.expect(#pages).toBe(8) -- the seventh is the last family, then the wings of none
			for _, page in pages do
				for _, wing in page.wings do
					wings += 1
					t.expect(wing.where == "Not found yet").toBe(false)
				end
			end
			local all = 0
			for _ in Catalog.wings do
				all += 1
			end
			t.expect(wings).toBe(all)
			t.expect(pages[7].id).toBe("star")
			t.expect(#pages[7].wings).toBe(6)
			for _, step in Book.steps do
				t.expect(step.entries <= Book.total()).toBe(true)
			end
		end)

		t.it("stands on the leaderboards in order, up to the largest amount that has a name", function()
			local last = -1
			for _, coins in { 1e20, 110e24, 2e30, 8e30, 9e35 } do
				local value = Boards.value("coins", { earned = coins })
				t.expect(value % 1).toBe(0)
				t.expect(value > last and value < 2 ^ 53).toBe(true)
				t.expect(string.find(Boards.text("coins", value), "e", 1, true)).toBeNil()
				last = value
			end
			t.expect(Boards.value("guardians", atTheEnd())).toBe(2)
		end)

		t.it("comes back from a save as it was", function()
			local p = atTheEnd()
			p.minerals = { moon_silver = 3, star_glass = 2, meteor_fragment = 1 }
			p.materials, p.fragments = { wardens_light = 4 }, { celestial = 5 }
			Rules.addWing(p, "seraph", 0)
			local back = Profile.reconcile(p, NOW)
			t.expect(back.unlocked).toEqual(p.unlocked)
			t.expect(back.minerals).toEqual({ moon_silver = 3, star_glass = 2, meteor_fragment = 1 })
			t.expect(back.materials.wardens_light).toBe(4)
			t.expect(back.fragments.celestial).toBe(5)
			t.expect(back.defeated.star_warden).toBe(2)
			t.expect(back.wings[#back.wings].wingType).toBe("seraph")
			t.expect(back.coins).toBe(5e30)
		end)
	end)
end

-- The windows for a player at the last planet: its names and its long numbers have their room on every screen.
local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }
local LAST = Catalog.planetOrder[#Catalog.planetOrder]
local PLANET = Catalog.planets[LAST]

-- Somebody who has seen everything and only lacks the portal of the last planet.
local function late(coins)
	local p = Profile.new()
	for _, id in Layout.placeOrder do
		p.places[id] = true
	end
	for _, id in Layout.spotIds do
		p.discovered[id] = true
	end
	for id in Catalog.planets do
		p.unlocked[id] = if id == LAST then nil else true
	end
	p.coins, p.auraPoints, p.tracked = coins, 12345, LAST
	for id in Catalog.minerals do
		p.minerals[id] = 9999
	end
	for id in Catalog.materials do
		p.materials[id] = 9999
	end
	p.minerals[PLANET.minerals.special] = 77
	return p
end

local WINDOWS = {
	{ "its gate", { "ShopUi" }, function(w)
		w.prompt("PlanetGate", { PlanetId = LAST })
	end, { PLANET.name, "Guardian: " .. Catalog.bosses[PLANET.boss].name } },
	{ "the Merchant", { "ShopUi" }, function(w)
		w.prompt("Merchant")
	end, { "x9.99K", "x77" } }, -- a phone shows pictures without names
	{ "the star map", { "StarMap" }, function(w)
		w.load("StarMap").toggle()
	end, { PLANET.name, "24 of 24 found", "Starfall trail", "Moonlit Cave", "Fallen Star" } },
	{ "the Lab", { "LabUi" }, function(w)
		w.prompt("Lab")
	end, { "Starlight" } },
}

return function(t)
	t.describe("The last planet in the interface", function()
		for _, window in WINDOWS do
			for _, size in SIZES do
				t.it(`{window[1]} at {size[1]}x{size[2]}: names it, and cuts nothing`, function()
					for _, coins in { 0, 1.234e24, 888.8e24 } do
						local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
						w.load("State").start()
						for _, name in window[2] do
							w.spawn(w.load(name).start)
						end
						w.fire("Profile", late(coins))
						window[3](w)
						w.advance(0.3)
						local words = {}
						for _, gui in w.playerGui:GetDescendants() do
							if gui.ClassName == "TextLabel" then
								table.insert(words, gui.Text)
							end
						end
						local all, missing = table.concat(words, "\n"), {}
						for _, text in window[4] do
							if not string.find(all, text, 1, true) then
								table.insert(missing, text)
							end
						end
						t.expect(table.concat(missing, ", ")).toBe("")
						local cut = {}
						for _, line in cutText(w, w.playerGui) do
							if not string.find(line, "<font", 1, true) then -- on the map: map_view.spec looks after these
								table.insert(cut, line)
							end
						end
						t.expect(table.concat(cut, "; ")).toBe("")
						t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
					end
				end)
			end
		end
		t.it("its gate and its map say the same missing Coins, never too few", function()
			for _, window in { WINDOWS[1], WINDOWS[3] } do
				local w = Client.new({ width = 1280, height = 662 })
				w.load("State").start()
				w.load(window[2][1]).start()
				w.fire("Profile", late(46.234e24)) -- 63.766e24 are missing
				window[3](w)
				w.advance(0.3)
				local needs = {}
				for _, gui in w.playerGui:GetDescendants() do
					if gui.Name == "Need" and gui.ClassName == "TextLabel" then
						table.insert(needs, gui.Text)
					end
				end
				t.expect(needs).toEqual({ "Need 63.8Sp" })
			end
		end)
		t.it("everything of it has a picture", function()
			local ids = { LAST, PLANET.ancientWing, Catalog.bosses[PLANET.boss].material }
			for _, id in PLANET.minerals do
				table.insert(ids, id)
			end
			for _, id in ids do
				t.expect(if Assets.icons[Assets.items[id]] then id else "no picture of " .. id).toBe(id)
			end
		end)
	end)
end

-- The whole First Flight with the real server and the real interface (helpers/journey): a player alone, who does only
-- what the line, the arrow and the glowing button say, and one who logs out in the middle of each step.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local FirstFlight = require("../src/shared/FirstFlight")
local Journey = require("./helpers/journey")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local CF = roblox.CFrame

-- the interface under Roblox's top bar of 58: 1280x720, 640x360 and a tablet of 1024x768
local SCREENS = { { 1280, 662, false }, { 640, 302, true }, { 1024, 710, true } }
local LONGEST = 8 -- seconds without a line: a notice, a title, the green second
local MOST = 900 -- seconds for one part of the way

-- A saved player who has only the fight before them, and no crystals.
local function almost()
	local p = Profile.new()
	for _, step in FirstFlight.view(p) do
		p.firstFlight[step.id] = if step.id == "fight" then nil else true
	end
	Explore.discover(p, "crystal")
	p.tracked = nil
	return Profile.toSave(p)
end

return function(t)
	-- what the server said of the steps, as "3/8"
	local function paid(j)
		local list = {}
		for _, one in j.server.fired do
			local count = one.name == "Notify" and string.match(one.args[1], "^First Flight (%d/%d)")
			if count then
				table.insert(list, count)
			end
		end
		return list
	end
	-- Every text stands whole and large enough on the screen, at each moment it is followed.
	local function watch(j)
		local Ui = j.client.load("Ui")
		local least = if Ui.view().kind == "phone" then 16 else 18
		function j.onLine(text)
			local line = j.client.load("GoalLine").shown()
			local label = line:FindFirstChild("Text")
			local room = Ui.sizeOf(label)
			local bounds = Ui.textBounds(text, "body", label.TextSize, room.X)
			if label.TextSize < least or bounds.Y > room.Y or bounds.X > room.X then
				error(`"{text}" is cut`, 0)
			end
		end
		return j
	end

	t.describe("First Flight, played with the real modules", function()
		for _, size in SCREENS do
			local touch = size[3]
			local tap = if touch then "Tap" else "Click"
			local fly = if touch then "Tap Fly" else "Press F to fly"
			t.it(`{size[1]}x{size[2] + 58}: a player alone gets to the end by the line`, function()
				local j = watch(Journey.start(size))
				j.play(FirstFlight.isOver, MOST)
				j.wait(3)
				-- one flight, the first; then through the portals, there and back
				local ways = {}
				for _, text in j.seen do
					local way = string.match(text, "Fly and follow") or string.match(text, "F to fly") or string.match(text, "Use the %a+ portal")
					if way and way ~= ways[#ways] then
						table.insert(ways, way)
					end
				end
				t.expect(ways).toEqual({ if touch then "Fly and follow" else "F to fly", "Use the station portal", "Use the Crystal portal" })
				local trips = 0
				for _, state in j.server.told(j.player, "TravelState") do
					trips += if state.portal then 1 else 0
				end
				t.expect(trips).toBe(2)
				t.expect(paid(j)).toEqual({ "1/8", "2/8", "3/8", "4/8", "5/8", "6/8", "7/8", "8/8" })
				t.expect(j.offered).toBe("Rewards")
				t.expect(Rules.findWing(j.profile, j.profile.equippedWing).wingType).toBe("mechanical")
				t.expect(j.line()).toBeNil()
				t.expect(j.glowing()).toBeNil()
				t.expect(j.longest < LONGEST).toBe(true)
				t.expect(j.troubles()).toBe("")
			end)

			t.it(`{size[1]}x{size[2] + 58}: one who logs out in the middle of each step is told how to go on, and is paid once`, function()
				local function energy(profile)
					return profile.energy.crystal or 0
				end
				local function on(step)
					return function(profile)
						return FirstFlight.step(profile) == step
					end
				end
				local x = 0 -- how far they have got
				local j
				local STOPS = {
					{ "fly", on("fly"), `{fly} and follow the arrow to Crystal Planet` },
					{ "crystal, half way", function(profile)
						return on("crystal")(profile) and x > Layout.places.crystal.center.x / 2
					end, `{fly} and follow the arrow to Crystal Planet` },
					{ "mine", function(profile)
						return profile.firstFlight.mine == 2
					end, "Use the Crystal portal and mine: 2 of 5" },
					{ "sell", on("sell"), "Use the Crystal portal and sell crystals" },
					{ "pickaxe, half way", function(profile)
						return on("pickaxe")(profile) and profile.coins >= Catalog.pickaxes.iron.price and x < Layout.places.crystal.center.x / 2
					end, "Buy the Iron Pickaxe at the Pickaxe Shop" },
					{ "place", on("place"), `{tap} Plot and put a wing in one of your cubes` },
					{ "collect", on("collect"), `{tap} Plot and step on the plate to collect Coins` },
					{ "fight, mining", function(profile)
						return on("fight")(profile) and energy(profile) == 7
					end, "Use the Crystal portal for Energy: 7 of 10" },
					{ "fight, with all crystals", function(profile)
						return energy(profile) == 10
					end, "Use the Crystal portal to call a guardian" },
					-- the crystals are in the device of a server that is gone; what counts is what is in this one
					{ "fight, the guardian is on its way", function()
						return j.server.siblings.Boss.inside.planets.crystal.state == "warning"
					end, "Use the Crystal portal for Energy: 0 of 10" },
				}
				j = watch(Journey.start(size))
				local all = {}
				local function finish()
					for _, count in paid(j) do
						table.insert(all, count)
					end
					t.expect(j.longest < LONGEST).toBe(true)
					t.expect(j.troubles()).toBe("")
				end
				for _, stop in STOPS do
					j.play(function(profile)
						x = j.server.at(j.player).X
						return stop[2](profile)
					end, MOST)
					finish()
					local saved, clock = j.leave()
					j = watch(Journey.start(size, saved, clock + 30))
					local waited = 0
					while not j.line() and waited < 10 do -- the pay for the time away and the like come first
						j.client.Ui.closeAll()
						j.wait(0.5)
						waited += 0.5
					end
					t.expect(`{stop[1]}: {j.line()}`).toBe(`{stop[1]}: {stop[3]}`)
				end
				j.play(FirstFlight.isOver, MOST)
				finish()
				t.expect(all).toEqual({ "1/8", "2/8", "3/8", "4/8", "5/8", "6/8", "7/8", "8/8" })
				t.expect(j.profile.equippedWing).toBe(j.profile.wings[2].id)
			end)
		end

		t.it("crystals that were put in too early are there again after logging out, and the line counts on", function()
			local j = watch(Journey.start(SCREENS[2], almost()))
			local function energy()
				return j.profile.energy.crystal or 0
			end
			j.play(function()
				return energy() == 6
			end, MOST)
			j.use("SummonDevice")
			t.expect({ energy(), j.server.siblings.Boss.inside.planets.crystal.progress }).toEqual({ 0, 6 })
			local function seesLine()
				return j.line() ~= nil
			end
			j.play(seesLine, 10) -- the notice goes first
			t.expect(j.line()).toBe("Mine Energy Crystals: 6 of 10")
			local saved, clock = j.leave()
			t.expect(j.troubles()).toBe("")
			j = watch(Journey.start(SCREENS[2], saved, clock + 30))
			j.play(seesLine, 10)
			t.expect(j.line()).toBe("Use the Crystal portal for Energy: 6 of 10")
			j.play(FirstFlight.isOver, MOST)
			t.expect(paid(j)).toEqual({ "8/8" })
			t.expect(j.troubles()).toBe("")
		end)

		t.it("half of the crystals put in by others: the line counts them from the start", function()
			local j = watch(Journey.start(SCREENS[2], almost(), nil, function(server)
				server.siblings.Boss.inside.planets.crystal.progress = 5
			end))
			local most = 0
			j.play(function(profile)
				most = math.max(most, profile.energy.crystal or 0)
				return FirstFlight.isOver(profile)
			end, MOST)
			t.expect(j.seen[1]).toBe("Use the Crystal portal for Energy: 5 of 10")
			t.expect(table.find(j.seen, "Mine Energy Crystals: 9 of 10") ~= nil).toBe(true)
			t.expect(most).toBe(5)
			t.expect(j.troubles()).toBe("")
		end)

		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2] + 58}: one who tracks another planet is sent to the map, and then on their way`, function()
				local profile = Profile.new()
				profile.firstFlight.fly = 0
				profile.tracked = "toxic"
				local j = watch(Journey.start(size, Profile.toSave(profile)))
				j.play(function()
					return j.profile.tracked == "crystal"
				end, 60)
				t.expect(j.seen).toEqual({ "Track Crystal Planet on the map" })
				j.play(function(now)
					return FirstFlight.step(now) == "mine"
				end, 200)
				t.expect(j.troubles()).toBe("")
			end)
		end

		t.it("one who comes down anywhere on the planet finds the crystals, the Merchant and the way on", function()
			local planet = Layout.planets.crystal
			local spots = { planet.regions[1].middle, planet.wilds.pads[3].pos, { x = planet.center.x + 1540, z = planet.center.z } }
			local first = {}
			for _, spot in spots do
				local j = watch(Journey.start(SCREENS[2]))
				j.server.Flight.teleport(j.player, CF.new(spot.x, Layout.station.deckTopY + 60, spot.z))
				j.wait(1)
				t.expect(FirstFlight.step(j.profile)).toBe("mine")
				j.play(function(profile)
					return profile.firstFlight.pickaxe == true
				end, MOST)
				table.insert(first, j.seen[1])
				t.expect(j.longest < LONGEST).toBe(true)
				t.expect(j.troubles()).toBe("")
			end
			t.expect(first[3]).toBe("Fly to the crystals and mine: 0 of 5") -- nothing is near at the edge
		end)

		t.it("one who starts at a crystal of eleven minutes reads what is easy, and does that", function()
			local at = Layout.planets.crystal.regions[1].nodes.special[1]
			local j = watch(Journey.start(SCREENS[2]))
			j.server.Flight.teleport(j.player, CF.new(at.x + 5, at.y + 3, at.z))
			j.wait(1)
			local began, whole = j.time(), j.onLine
			function j.onLine(text) -- nobody who stands at a mineral is sent away
				whole(text)
				for _, node in j.server.things.OreNode do
					if string.find(text, "^Fly to") and (node.Position - j.server.at(j.player)).Magnitude < 12 then
						error(`"{text}" at a mineral`, 0)
					end
				end
			end
			j.play(function(profile)
				return profile.firstFlight.mine == true
			end, MOST)
			t.expect(j.easy).toBe("Quartz")
			t.expect(j.time() - began < 90).toBe(true)
			t.expect(j.troubles()).toBe("")
		end)

		t.it("joining the fight of somebody else ends it at once, without a crystal", function()
			local j = watch(Journey.start(SCREENS[2], almost()))
			j.play(function()
				return j.server.at(j.player).X > Layout.planets.crystal.pad.pos.x - 1500 -- still on the way
			end, 200)
			j.server.siblings.Boss.awaken("crystal")
			j.play(FirstFlight.isOver, 60)
			t.expect(j.seen[1]).toBe("Use the Crystal portal for Energy: 0 of 10")
			t.expect(table.find(j.seen, "A guardian is coming to Crystal Planet!") ~= nil).toBe(true)
			t.expect(j.profile.energy.crystal or 0).toBe(0)
			t.expect(j.troubles()).toBe("")
		end)
	end)
end

-- Uses a small stand-in for Roblox's data store that can be told to fail.
return function(Config, Session, _Guard, Store)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local clock = 0
	local function fakeData()
		local data = { values = {}, failing = 0 }
		function data:UpdateAsync(key, change)
			if self.failing > 0 then
				self.failing -= 1
				error("data store is down")
			end
			local new = change(self.values[key])
			if new ~= nil then
				self.values[key] = new
			end
			return new
		end
		return data
	end
	local function server(data, id)
		return Store.new(data, id, function() return clock end, function(seconds) clock += seconds end)
	end
	local ROBOTS = { scrap = { "a" }, starcore = { "z" } }
	local function session(lands)
		return Session.new(Config, ROBOTS, lands or { 1, 2 })
	end

	return {
		{ "a save brings back money, speed and robots on their docks", function()
			local s = session()
			s:addPlayer("p")
			s.players.p.money = 100
			s:buySpeed("p")
			s:grab("p", "z")
			s:plug("p", 1, 4)
			local saved = s:export("p")

			local later = session({ 2 })
			later:addPlayer("p", saved)
			eq(later:money("p"), 75, "money")
			eq(later:speedOf("p"), Config.Speeds[2], "speed")
			eq(later:robotAt(2, 4), "z", "robot on the new land")
			eq(later:incomeOf("p"), 2000, "income")
		end },
		{ "a carried core is not saved", function()
			local s = session()
			s:addPlayer("p")
			s:grab("p", "z")
			local later = session()
			later:addPlayer("p", s:export("p"))
			eq(later:carrying("p"), nil)
		end },
		{ "a save is a copy, not the live data", function()
			local s = session()
			s:addPlayer("p")
			local saved = s:export("p")
			s:grab("p", "a")
			s:plug("p", 1, 1)
			eq(next(saved.docks), nil)
		end },
		{ "a waiting player keeps their robots and sees them on their land later", function()
			local s = session({ 1 })
			s:addPlayer("first")
			s:addPlayer("p", { money = 5, upgrades = 0, docks = { ["2"] = "a" } })
			eq(s:export("p").docks["2"], "a", "saved while waiting")
			s:removePlayer("first")
			eq(s:robotAt(1, 2), "a", "on the land")
		end },
		{ "robots that no longer exist and too many upgrades are ignored", function()
			local s = session()
			s:addPlayer("p", { money = 5, upgrades = 999, docks = { ["1"] = "gone", ["2"] = "a" } })
			eq(s:robotAt(1, 1), nil, "unknown robot")
			eq(s:robotAt(1, 2), "a", "known robot")
			eq(s:speedOf("p"), Config.Speeds[#Config.Speeds], "speed")
			eq(s:incomeOf("p"), 1, "income")
		end },

		{ "robots of an old team move to the land with their level", function()
			local s = Session.new(Config, { scrap = { "a", "b" } }, { 1 })
			s:addPlayer("p", { docks = { ["1"] = "a" }, team = { ["1"] = "b", ["3"] = "b" }, teamLevels = { ["3"] = 4 } })
			eq(s:robotAt(1, 2), "b") eq(s:levelAt(1, 2), 1)
			eq(s:robotAt(1, 3), "b") eq(s:levelAt(1, 3), 4)
			eq(s:spacesOf("p"), Config.StartSpaces)
			eq(s:export("p").team, nil)
		end },
		{ "a full land gets free spaces for the old team, even above the maximum", function()
			local most = Config.StartSpaces + #Config.SpacePrices
			local docks = {}
			for i = 1, most do docks[tostring(i)] = "a" end
			local s = Session.new(Config, { scrap = { "a", "b" } }, { 1, 2 })
			s:addPlayer("p", { spaces = most, docks = docks, team = { ["1"] = "b", ["2"] = "b", ["3"] = "b" } })
			eq(s:spacesOf("p"), most + 3)
			eq(s:robotAt(1, most + 3), "b")
			eq(s:spacePrice("p"), nil, "nothing more to buy")
			s:addPlayer("again", s:export("p"))
			eq(s:robotAt(2, most + 3), "b", "still there after saving")
		end },
		{ "a new player loads as empty and can be saved", function()
			local store = server(fakeData(), "A")
			local ok, data = store:load("p")
			eq(ok, true)
			eq(data, nil)
			eq(store:save("p", { money = 7 }, true), true)
			local _, again = store:load("p")
			eq(again.money, 7)
		end },
		{ "a short outage is retried", function()
			local data = fakeData()
			data.failing = 2
			eq((server(data, "A"):load("p")), true)
		end },
		{ "a save that could not be loaded is never overwritten", function()
			local data = fakeData()
			local a = server(data, "A")
			a:load("p")
			a:save("p", { money = 500 }, true)
			data.failing = 1000
			local b = server(data, "B")
			eq((b:load("p")), false, "load")
			data.failing = 0
			eq(b:save("p", { money = 0 }, true), false, "save")
			local _, kept = server(data, "C"):load("p")
			eq(kept.money, 500)
		end },
		{ "a second server waits until the first one has saved", function()
			local data = fakeData()
			local a = server(data, "A")
			a:load("p")
			local waits = 0
			local b = Store.new(data, "B", function() return clock end, function(seconds)
				clock += seconds
				waits += 1
				if waits == 2 then
					a:save("p", { money = 9 }, true)
				end
			end)
			local ok, got = b:load("p")
			eq(ok, true)
			eq(got.money, 9)
		end },
		{ "a server that lost a player cannot overwrite the newer save", function()
			local data = fakeData()
			local a, b = server(data, "A"), server(data, "B")
			a:load("p")
			clock += 1000 -- A crashed long ago
			eq((b:load("p")), true, "B takes over")
			eq(a:save("p", { money = 1 }, false), false, "A is refused")
			eq(b:save("p", { money = 2 }, true), true, "B saves")
		end },
		{ "regular saves keep the player on this server", function()
			local data = fakeData()
			local a = server(data, "A")
			a:load("p")
			for _ = 1, 10 do
				clock += 60
				eq(a:save("p", { money = 3 }, false), true)
			end
			eq(data.values.p.server, "A")
		end },
		{ "the size of a hatching egg is kept, and a wrong one is forgotten", function()
			local s = Session.new(Config, { scrap = { "rollalog" } }, { 1 })
			local function load(size)
				s:addPlayer("p", { docks = { ["1"] = "rollalog" }, hatching = { ["1"] = { at = 103, x = 1, z = 2, size = size } } }, 100)
				local hatch = s:hatchingAt(s:landOf("p"), 1)
				local saved = s:export("p").hatching["1"].size
				s:removePlayer("p")
				return hatch.size, saved
			end
			local now, saved = load(3)
			assert(now == 3 and saved == 3)
			for _, wrong in { 9, 1.5, "large", false } do
				assert(load(wrong) == nil, tostring(wrong))
			end
			assert(load(nil) == nil, "a save from before the eggs")
		end },
		{ "the look of a hatching egg is kept, and a wrong one is forgotten", function()
			local s = Session.new(Config, { scrap = { "rollalog" } }, { 1 })
			local function load(look)
				s:addPlayer("p", { docks = { ["1"] = "rollalog" }, hatching = { ["1"] = { at = 103, x = 1, z = 2, look = look } } }, 100)
				local saved = s:export("p").hatching["1"].look
				s:removePlayer("p")
				return saved
			end
			assert(load(3) == 3)
			for _, wrong in { 0, 1.5, 1000, "acorn", false } do
				assert(load(wrong) == nil, tostring(wrong))
			end
			assert(load(nil) == nil, "a save from before the looks")
		end },
	}
end

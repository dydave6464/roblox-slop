-- The leaderboards: numbers and places (src/shared/Boards.luau), the service with a fake ordered
-- store, the boards as they are built. How a client draws them: board_view.spec.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Boards = require("../src/shared/Boards")
local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")

---------------------------------------------------------------- service
-- options: studio, enum, before = { [store name] = { [key] = value } }
local function serve(options)
	options = options or {}
	local w = Fakes.new({ studio = options.studio })
	w.Data.start()
	w.values, w.sets, w.removed, w.reads, w.budget, w.told, w.asked = options.before or {}, {}, {}, 0, 100, {}, {}
	local function storeOf(name)
		local values = w.values[name] or {}
		w.values[name] = values
		return {
			UpdateAsync = function(_, key, transform)
				w.budget -= 1
				assert(w.budget >= 0, "sent without budget")
				w.wait(w.slow or 0.1)
				if w.setsFail then
					error("503")
				end
				local value = transform(values[key])
				if value == nil then
					return
				end
				assert(type(key) == "string" and value == math.floor(value) and value >= 0 and value < 2 ^ 63)
				table.insert(w.sets, { store = name, key = key, value = value, at = w.now })
				values[key] = value
			end,
			RemoveAsync = function(_, key)
				w.budget -= 1
				w.wait(w.slow or 0.1)
				if w.setsFail then
					error("503")
				end
				table.insert(w.removed, name .. " " .. key)
				values[key] = nil
			end,
			GetSortedAsync = function(_, ascending, size)
				assert(ascending == false and size <= 100)
				w.reads += 1
				w.wait(0.1)
				if w.readsFail then
					error("503")
				end
				local rows = {}
				for key, value in values do
					table.insert(rows, { key = key, value = value })
				end
				table.sort(rows, function(a, b)
					return a.value > b.value
				end)
				return { GetCurrentPage = function()
					return table.move(rows, 1, size, 1, {})
				end }
			end,
		}
	end
	local Players = w.newPlayer(0).Parent -- the fake service
	table.clear(w.players)
	function Players.GetPlayerByUserId(_, id)
		for _, p in Players:GetPlayers() do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end
	local services = {
		Players = Players,
		RunService = { IsStudio = function()
			return w.studio
		end },
		DataStoreService = {
			GetOrderedDataStore = function(_, name)
				return storeOf(name)
			end,
			GetRequestBudgetForRequestType = function(_, kind)
				local kinds = roblox.Enum.DataStoreRequestType
				assert(kind == kinds.OrderedWrite or kind == kinds.OrderedRead or kind == kinds.OrderedRemove)
				return w.budget
			end,
		},
		UserService = { GetUserInfosByUserIdsAsync = function(_, ids)
			table.insert(w.asked, ids)
			w.wait(0.1)
			if w.namesFail then
				error("429")
			end
			local infos = {}
			for _, id in ids do
				table.insert(infos, { Id = id, DisplayName = "User " .. id })
			end
			return infos
		end },
		ReplicatedStorage = { Shared = { Boards = Boards } },
	}
	local game = {
		GetService = function(_, name)
			return services[name]
		end,
		BindToClose = function(_, f)
			w.closeBoards = f
		end,
	}
	local Remotes = { event = function()
		return { FireClient = function(_, player, boards)
			w.told[player] = boards
		end }
	end }
	w.load("src/server/Boards.luau", { Remotes = Remotes }, { Enum = options.enum or roblox.Enum, game = game }).start()
	function w.enter(id, coins)
		local p = w.join(id)
		p.DisplayName = "Here " .. id
		w.settle()
		local profile = w.Data.get(p)
		profile.earned = coins
		return p, profile
	end
	return w
end

local function stored(count, value)
	local out = {}
	for i = 1, count do
		out[tostring(1000 + i)] = value(i)
	end
	return out
end

---------------------------------------------------------------- the boards as built
local function build()
	local tags = {}
	local env = {
		game = { GetService = function(_, name)
			return if name == "ReplicatedStorage" then { Shared = { Layout = Layout } } else {
				AddTag = function(_, inst, tag)
					tags[inst] = tag
				end,
			}
		end },
		require = function(module)
			return module
		end,
	}
	for _, name in { "Instance", "Vector3", "CFrame", "Color3", "Enum" } do
		env[name] = roblox[name]
	end
	local builder = luau.load(luau.compile(fs.readFile("src/server/BoardBuilder.luau")), {
		debugName = "BoardBuilder",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	local root = roblox.Instance.new("Folder")
	return builder.build(root), tags
end

-- World's own numbers for walkways, lamps and lines.
local function placement()
	local world = fs.readFile("src/server/World.luau")
	local block = string.match(world, "%-%- BEGIN plot placement.-%-%- END plot placement")
	return luau.load(luau.compile(block .. "\nreturn { pointToSegment = pointToSegment, plotAngleOffset = plotAngleOffset, lampSpots = lampSpots, walkwayFrom = WALKWAY_FROM }"), {
		debugName = "placement",
		environment = setmetatable({ Catalog = require("../src/shared/Catalog"), Layout = Layout }, { __index = getfenv() }),
	})()
end

return function(t)
	t.describe("Boards numbers", function()
		t.it("store Coins of any size as whole numbers that keep their order", function()
			local last = -1
			for e = 0, 307 do
				for _, m in { 1, 2.5, 9.99 } do
					local value = Boards.encodeCoins(m * 10 ^ e)
					t.expect(value).toBe(math.floor(value))
					t.expect(value > last and value < 2 ^ 53).toBe(true)
					last = value
				end
			end
			for _, bad in { 0, -5, 0 / 0, math.huge, "5" } do
				t.expect(Boards.encodeCoins(bad)).toBe(0)
			end
			t.expect(Boards.encodeCoins(nil)).toBe(0)
		end)
		t.it("show Coins as they were", function()
			for coins = 1, 20000 do
				if Boards.decodeCoins(Boards.encodeCoins(coins)) ~= coins then
					t.expect(Boards.decodeCoins(Boards.encodeCoins(coins))).toBe(coins)
				end
			end
			for text, coins in { ["1K"] = 1e3, ["250K"] = 250e3, ["1M"] = 1e6, ["1.5T"] = 1.5e12, ["5Qa"] = 5e15, ["1Dc"] = 1e33 } do
				t.expect(Boards.text("coins", Boards.encodeCoins(coins))).toBe(text)
			end
			t.expect(Boards.text("coins", 0)).toBe("0")
		end)
		t.it("count guardians and entries from the profile", function()
			local p = Profile.new()
			t.expect(Boards.value("guardians", p)).toBe(0)
			p.defeated = { crystal_golem = 4, lava_titan = 2 }
			p.defeatedSince = { lava_titan = 1 }
			p.book = { ["fire:normal"] = true, ["fire:shiny"] = true, ["bogus:normal"] = true }
			p.coins, p.earned = 5, 1000
			t.expect(Boards.value("guardians", p)).toBe(6)
			t.expect(Boards.value("book", p)).toBe(2)
			t.expect(Boards.text("coins", Boards.value("coins", p))).toBe("1K")
		end)
		t.it("put present players at the values they have now", function()
			local rows, places = Boards.merge({ { id = 1, value = 9 }, { id = 2, value = 5 }, { id = 3, value = 4 } }, { { id = 3, value = 7 }, { id = 4, value = 5 }, { id = 5, value = 0 } }, 0)
			local ids = {}
			for _, row in rows do
				table.insert(ids, row.id)
			end
			t.expect(ids).toEqual({ 1, 3, 2, 4 })
			t.expect(places).toEqual({ [3] = 2, [4] = 4 })
		end)
		t.it("claim no place behind a full list", function()
			local full = {}
			for i = 1, Boards.fetched do
				full[i] = { id = 1000 + i, value = 1000 - i }
			end
			local rows, places = Boards.merge(full, { { id = 1, value = 10 }, { id = 2, value = 995 } }, 900)
			t.expect(places[1]).toBeNil()
			t.expect(places[2]).toBe(5)
			t.expect(#rows).toBe(Boards.fetched + 1)
		end)
	end)

	t.describe("Boards service", function()
		t.it("writes each value when it changed, every two minutes and on leaving", function()
			local w = serve()
			local p, profile = w.enter(1, 1000)
			w.advance(10)
			t.expect(w.values.BoardCoins1["1"]).toBe(Boards.encodeCoins(1000))
			t.expect(w.values.BoardBook1["1"]).toBe(1)
			t.expect(w.values.BoardGuardians1["1"]).toBeNil() -- nothing yet
			t.expect(#w.sets).toBe(2)
			for _ = 1, 100 do
				profile.earned += 50
				w.Data.changed(p)
				w.advance(1)
			end
			t.expect(#w.sets).toBe(2)
			w.advance(20)
			t.expect(#w.sets).toBe(3)
			w.advance(600)
			t.expect(#w.sets).toBe(3)
			profile.defeated.crystal_golem = 1
			w.leave(p)
			w.advance(5)
			t.expect(w.values.BoardGuardians1["1"]).toBe(1)
			t.expect(#w.sets).toBe(4)
			t.expect(#w.warnings + #w.errors).toBe(0)
		end)
		t.it("go on for everybody else when one player's profile breaks the count", function()
			local w = serve()
			local bad, broken = w.enter(1, 1000)
			local good, profile = w.enter(2, 2000)
			broken.defeated = false
			w.advance(10)
			t.expect(w.values.BoardCoins1["2"]).toBe(Boards.encodeCoins(2000))
			t.expect(w.told[good].coins.rows[1]).toEqual({ id = 2, name = "Here 2", text = Boards.text("coins", Boards.encodeCoins(2000)) })
			t.expect(w.told[bad] ~= nil).toBe(true)
			profile.earned = 5000
			w.advance(300)
			t.expect(w.values.BoardCoins1["2"]).toBe(Boards.encodeCoins(5000))
			t.expect(#w.warnings).toBe(1) -- told once, not in every round
			t.expect(string.find(w.warnings[1], "for 1,", 1, true) ~= nil).toBe(true)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("never writes from Studio, but shows who is there", function()
			local w = serve({ studio = true })
			w.readsFail = true
			local p = w.enter(-1, 500)
			w.advance(300)
			w.leave(p)
			w.advance(5)
			w.closeBoards()
			t.expect(#w.sets).toBe(0)
			t.expect(w.told[p].coins.rows).toEqual({ { id = -1, name = "Here -1", text = "500" } })
		end)
		t.it("never writes or shows a profile that Debug has changed, and takes its rows off", function()
			local w = serve({ before = {
				BoardCoins1 = { ["7"] = Boards.encodeCoins(1e30), ["1001"] = Boards.encodeCoins(1e6) },
				BoardGuardians1 = { ["7"] = 900 },
			} })
			local cheat, profile = w.enter(7, 1e30)
			profile.debugged = true
			local real = w.enter(1, 100)
			w.advance(4)
			w.setsFail = true
			w.advance(3)
			w.setsFail = false
			w.advance(10)
			t.expect(w.told[real].coins.rows[1].id).toBe(1001) -- although it was read before it was gone
			t.expect(w.told[real].coins.place).toBe(2)
			t.expect(w.told[cheat].coins.place).toBeNil()
			t.expect(w.values.BoardCoins1["7"]).toBeNil()
			t.expect(w.values.BoardGuardians1["7"]).toBeNil()
			w.advance(300)
			w.leave(cheat)
			w.advance(5)
			t.expect(#w.removed).toBe(3) -- once for each board
			for _, set in w.sets do
				t.expect(set.key).toBe("1")
			end
		end)
		t.it("removes nothing from Studio", function()
			local w = serve({ studio = true, before = { BoardCoins1 = { ["7"] = 5e6 } } })
			local p, profile = w.enter(7, 1000)
			profile.debugged = true
			w.advance(130)
			w.leave(p)
			w.advance(5)
			t.expect(#w.removed + #w.sets).toBe(0)
		end)
		t.it("never writes or shows the test players of Studio", function()
			local w = serve()
			local test, real = w.enter(-1, 5000), w.enter(1, 100)
			w.advance(130)
			w.leave(test)
			w.advance(5)
			for _, set in w.sets do
				t.expect(set.key).toBe("1")
			end
			t.expect(#w.told[real].coins.rows).toBe(1)
			t.expect(w.told[test].coins.place).toBeNil()
			t.expect(w.told[test].coins.text).toBe("5K")
		end)
		t.it("tries again when writing fails, and once more in the next round", function()
			local w = serve()
			w.enter(1, 1000)
			w.setsFail = true
			w.advance(8)
			w.setsFail = false
			w.advance(5)
			t.expect(#w.sets).toBe(2)
			w.setsFail = true
			w.Data.get(w.players[1]).earned = 2000
			w.advance(140)
			t.expect(#w.warnings).toBe(1)
			w.setsFail = false
			w.advance(120)
			t.expect(w.values.BoardCoins1["1"]).toBe(Boards.encodeCoins(2000))
			t.expect(#w.errors).toBe(0)
		end)
		t.it("waits for the budget", function()
			local w = serve()
			w.budget = 0
			w.enter(1, 1000)
			w.advance(15)
			t.expect(#w.sets).toBe(0)
			w.budget = 50
			w.advance(5)
			t.expect(#w.sets).toBe(2)
		end)
		t.it("loads and writes also when Roblox does not know a kind of request", function()
			local w = serve({ enum = { DataStoreRequestType = setmetatable({}, { __index = function(_, name)
				error(name .. " is not a valid member")
			end }) } })
			w.enter(1, 1000)
			w.advance(15)
			t.expect(#w.sets).toBe(2)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)
		t.it("never puts an old value over a newer one", function()
			local w = serve()
			local p, profile = w.enter(1, 1000)
			w.slow = 8
			w.advance(6) -- the first write is on its way
			profile.earned = 9000
			w.leave(p)
			w.advance(60)
			t.expect(w.values.BoardCoins1["1"]).toBe(Boards.encodeCoins(9000))
		end)
		t.it("leaves a higher value of another server alone", function()
			local w = serve()
			local p, profile = w.enter(1, 1000)
			w.advance(10)
			w.values.BoardCoins1["1"] = Boards.encodeCoins(5000)
			profile.earned = 2000
			w.leave(p)
			w.advance(5)
			t.expect(w.values.BoardCoins1["1"]).toBe(Boards.encodeCoins(5000))
			t.expect(#w.warnings + #w.errors).toBe(0)
		end)
		t.it("writes everything for 12 who leave at once without any budget", function()
			local w = serve()
			w.budget = 0
			local players = {}
			for id = 1, 12 do
				local p, profile = w.enter(id, id * 1000)
				profile.defeated.crystal_golem = id
				players[id] = p
			end
			for _, p in players do
				w.leave(p)
			end
			w.advance(5)
			t.expect(#w.sets).toBe(0)
			w.spawn(function() -- an empty server gets 30 writes a minute
				while true do
					w.wait(2)
					w.budget += 1
				end
			end)
			w.advance(80)
			for id = 1, 12 do
				t.expect(w.values.BoardCoins1[tostring(id)]).toBe(Boards.encodeCoins(id * 1000))
				t.expect(w.values.BoardGuardians1[tostring(id)]).toBe(id)
				t.expect(w.values.BoardBook1[tostring(id)]).toBe(1)
			end
			t.expect(#w.sets).toBe(36)
			t.expect(#w.warnings + #w.errors).toBe(0)
		end)
		t.it("does not hold up the save of a leaving player, and closes with everything written", function()
			local w = serve()
			w.slow = 3
			for id = 1, 12 do
				w.enter(id, id * 1000)
			end
			w.spawn(function()
				w.closeBoards()
				w.closed = w.now
			end)
			w.close()
			w.settle()
			w.advance(1)
			t.expect(w.finishedClose).toBe(true)
			t.expect(w.closed).toBeNil()
			w.advance(20)
			t.expect(w.closed ~= nil).toBe(true)
			for id = 1, 12 do
				t.expect(w.values.BoardCoins1[tostring(id)]).toBe(Boards.encodeCoins(id * 1000))
			end
		end)
		t.it("shows the best 50 with names, and everybody their own place", function()
			local w = serve({ before = { BoardCoins1 = stored(120, function(i)
				return Boards.encodeCoins(1e6 * i)
			end) } })
			local high, low = w.enter(1, 119.5e6), w.enter(2, 10)
			w.advance(10)
			local board = w.told[high].coins
			t.expect(#board.rows).toBe(50)
			t.expect(board.rows[1]).toEqual({ id = 1120, name = "User 1120", text = "120M" })
			t.expect(board.rows[2].name).toBe("Here 1")
			t.expect(board.place).toBe(2)
			t.expect(w.told[low].coins.place).toBeNil()
			t.expect(w.told[low].coins.text).toBe("10")
			t.expect(w.told[low].guardians.text).toBeNil()
			t.expect(#w.asked).toBe(1)
			t.expect(#w.asked[1]).toBe(49)
			w.advance(130)
			t.expect(#w.asked).toBe(1) -- known already
			t.expect(w.reads).toBe(6)
		end)
		t.it("knows a full page although one of its rows is left out", function()
			local before = stored(120, function(i)
				return 1e6 + i
			end)
			before["odd key"] = 2e6
			local w = serve({ before = { BoardCoins1 = before } })
			local low, cheat = w.enter(1, 5), w.enter(1119, 1e9)
			w.Data.get(cheat).debugged = true
			w.advance(10)
			t.expect(w.told[low].coins.place).toBeNil()
		end)
		t.it("tells a player who joins at once", function()
			local w = serve()
			w.advance(20)
			local p = w.join(5)
			p.DisplayName = "Here 5"
			w.settle()
			t.expect(w.told[p].book.place).toBe(1)
		end)
		t.it("keeps the last list when reading fails, and lives without names", function()
			local w = serve({ before = { BoardCoins1 = { ["1001"] = 5e6 } } })
			local p = w.enter(1, 10)
			w.namesFail = true
			w.advance(10)
			t.expect(w.told[p].coins.rows[1].name).toBe("Player")
			w.namesFail, w.readsFail = false, true
			w.advance(160)
			t.expect(w.told[p].coins.rows[1].name).toBe("User 1001")
			t.expect(#w.told[p].coins.rows).toBe(2)
		end)
		t.it("shows nothing rather than a wrong list when nothing was ever read", function()
			local w = serve()
			w.readsFail = true
			local p = w.enter(1, 10)
			w.advance(30)
			t.expect(w.told[p]).toEqual({})
		end)
	end)

	t.describe("Boards in the station", function()
		t.it("are the three of the rules, facing the spawn pad", function()
			local holder, tags = build()
			local models = holder:GetChildren()
			t.expect(#models).toBe(#Boards.order)
			for i, model in models do
				local screen = model:FindFirstChild("Screen")
				t.expect(tags[screen]).toBe("LeaderBoard")
				t.expect(screen:GetAttribute("Board")).toBe(Boards.order[i])
				local toPad = (roblox.Vector3.new(0, screen.CFrame.Position.Y, 0) - screen.CFrame.Position).Unit
				t.expect(screen.CFrame.LookVector:Dot(toPad) > 0.999).toBe(true)
				t.expect(screen.CFrame.Position.Y - screen.Size.Y / 2 > Layout.station.deckTopY + 2).toBe(true)
				-- the screen lies before its back plate
				local back = screen.CFrame:PointToObjectSpace(model:FindFirstChild("Back").CFrame.Position)
				t.expect(back.Z - 0.5 >= 0.1 - 1e-4).toBe(true)
			end
		end)
		t.it("stand clear of everything else on the deck", function()
			local S, P = Layout.station, placement()
			local half = S.boardSize.width / 2 + 0.2
			local function away(p, x, z)
				return math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2)
			end
			local free = {}
			local function near(what, d)
				free[what] = math.min(free[what] or math.huge, d)
			end
			for i, board in S.boards do
				local p = board.pos
				for j = i + 1, #S.boards do
					near("board", away(p, S.boards[j].pos.x, S.boards[j].pos.z) - 2 * half)
				end
				for _, gate in S.gates do
					near("gate", away(p, gate.pos.x, gate.pos.z) - 11 - half)
					near("walkToGate", P.pointToSegment(p.x, p.z, 0, 0, gate.pos.x, gate.pos.z) - half)
				end
				for _, shop in S.shops do
					near("shop", away(p, shop.pos.x, shop.pos.z) - 12.5 - half)
				end
				near("zone", away(p, S.auraZone.center.x, S.auraZone.center.z) - S.auraZone.radius - half)
				local a = math.rad(55) -- World's Aura Shop
				near("kiosk", away(p, S.auraZone.center.x + math.sin(a) * 32, S.auraZone.center.z + math.cos(a) * 32) - 4.5 - half)
				for _, lamp in P.lampSpots(Layout, (P.plotAngleOffset(Layout))) do
					near("lamp", away(p, lamp.x, lamp.z) - 0.85 - half)
				end
				near("walkway", P.walkwayFrom - away(p, 0, 0) - half)
			end
			if process.env.PLOT_REPORT then
				for what, d in free do
					print("boards free of", what, d)
				end
			end
			for what, d in free do
				t.expect(if d >= 3 then "clear" else `{what}: {d}`).toBe("clear")
			end
		end)
	end)
end

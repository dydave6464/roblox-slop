-- What a plot earns: the rules (src/shared/PlotIncome.luau), the service on the server and the plate. The
-- signs: plot_signs.spec, the weather for the player: weather_ui.spec.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Ascension = require("../src/shared/Ascension")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Fakes = require("./helpers/fakes")
local Families = require("../src/shared/Families")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local PlotIncome = require("../src/shared/PlotIncome")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local SpaceWeather = require("../src/shared/SpaceWeather")

local T0 = 1_766_534_400

-- A profile with these wings in its cubes, one after the other ("type" or "type:mutation").
local function withWings(...)
	local profile = Profile.new()
	for i, name in { ... } do
		local parts = string.split(name, ":")
		local wing = { id = "p" .. i, wingType = parts[1], mutation = parts[2] or "normal", stars = 0 }
		table.insert(profile.wings, wing)
		profile.plot[tostring(i)] = wing.id
	end
	return profile
end

local function close(t, a, b)
	t.expect(math.abs(a / b - 1) < 1e-9).toBe(true)
end

---------------------------------------------------------------- a server with plots
local function instance(name)
	local attributes = {}
	local i = { Name = name }
	function i.GetAttribute(_self, key)
		return attributes[key]
	end
	function i.SetAttribute(_self, key, value)
		attributes[key] = value
		i.writes = (i.writes or 0) + 1
	end
	return i
end

local function server()
	local w = Fakes.new()
	w.models, w.of, w.collected, w.space = {}, {}, {}, instance("Workspace")
	local storage = {
		Families = Families, Format = Format, Layout = Layout, Rules = Rules, SpaceWeather = SpaceWeather, PlotIncome = PlotIncome,
	}
	storage.WaitForChild = function(_, name)
		return storage[name]
	end
	local Shared = { WaitForChild = function()
		return storage
	end }
	w.Income = w.load("src/server/PlotIncome.luau", {
		ReplicatedStorage = Shared,
		Remotes = {
			event = function()
				return { FireClient = function(_, player, coins)
					table.insert(w.collected, { player = player, coins = coins })
				end }
			end,
		},
		Siblings = { Plots = { of = function(player)
			local model = w.of[player]
			if model then
				return model, model.cubes
			end
			return nil
		end } },
	}, { workspace = w.space })
	w.Data.start()
	w.spawn(w.Income.start)

	-- Lets the player have a plot; `plot` nil: a new one.
	function w.give(player, plot)
		if not plot then
			plot = instance("Plot")
			plot.cubes = {}
			for k = 1, 12 do
				plot.cubes[k] = instance("Cube" .. k)
			end
			plot.GetDescendants = function()
				return plot.cubes
			end
			plot.GetPivot = function()
				return { PointToObjectSpace = function(_, p)
					return p
				end }
			end
		end
		w.of[player] = plot
		return plot
	end
	function w.stand(player, x, y, z, health)
		player.Character = {
			FindFirstChild = function()
				return { Position = { X = x, Y = y, Z = z } }
			end,
			FindFirstChildOfClass = function()
				return { Health = health or 100 }
			end,
		}
	end
	function w.onPlate(player)
		w.stand(player, Layout.plotPlate.x, 3, Layout.plotPlate.z)
	end
	function w.offPlate(player)
		w.stand(player, 0, 3, 0)
	end
	return w
end

-- Somebody with fire wings in three cubes who has joined and got a plot. `away`: seconds since the pile
-- was settled; the wings may be others.
local function joined(away, ...)
	local w = server()
	local names = if select("#", ...) > 0 then { ... } else { "fire", "ember", "inferno" }
	local profile = withWings(table.unpack(names))
	profile.pile.at = if away then w.time() - away else 0
	w.seed(1, profile)
	local player = w.join(1)
	local plot = w.give(player)
	w.advance(0.1)
	return w, player, plot, w.Data.get(player)
end

return function(t)
	t.describe("Plot income", function()
		t.it("is the promised part of mining for six wings as good as the worn one", function()
			local profile = withWings("ember", "ember", "ember", "ember", "ember", "ember")
			profile.equippedWing = "p1"
			local incomes = PlotIncome.incomes(profile)
			close(t, incomes.total, Economy.PLOT_SHARE * Economy.activePerMinute(profile))
			t.expect(next(incomes.sets)).toBeNil() -- six times the same wing is no set
		end)

		t.it("counts mutation, stars and the 2x pass, not the aura, the worn wing or who is here", function()
			local plain = PlotIncome.incomes(withWings("geode")).total
			close(t, PlotIncome.incomes(withWings("geode:corrupted")).total, plain * 5)
			local starred = withWings("geode")
			starred.wings[2].stars = 2
			close(t, PlotIncome.incomes(starred).total, plain * 2.25)
			local other = withWings("geode")
			other.passes.coins2x = true
			close(t, PlotIncome.incomes(other).total, plain * 2)
			other.passes.coins2x = nil
			table.insert(other.auras, { id = "a9", auraType = "galaxy_aura" })
			other.equippedAura, other.equippedWing = "a9", "p1"
			other.live = { friends = 0.3, weather = 0.25 }
			close(t, PlotIncome.incomes(other).total, plain)
			t.expect(other.live.friends).toBe(0.3) -- the profile itself is untouched
			t.expect(other.equippedWing).toBe("p1")
		end)

		t.it("grows by the sets of different wings of one family, for that family alone", function()
			local three = PlotIncome.incomes(withWings("fire", "ember", "inferno", "shard"))
			local alone = PlotIncome.incomes(withWings("fire", "shard"))
			t.expect(three.sets).toEqual({ fire = 0.25 })
			close(t, three.cubes[1], alone.cubes[1] * 1.25)
			close(t, three.cubes[4], alone.cubes[2])
			local same = PlotIncome.incomes(withWings("fire", "fire", "ember"))
			t.expect(next(same.sets)).toBeNil()
			local six = PlotIncome.incomes(withWings("fire", "ember", "inferno", "solar", "magma", "phoenix"))
			t.expect(six.sets).toEqual({ fire = 0.5 })
			close(t, six.cubes[1], alone.cubes[1] * 1.5)
		end)

		t.it("gives the set bonus to the best wing of each kind only, wherever it stands", function()
			local alone = PlotIncome.incomes(withWings("fire", "fire:corrupted")).cubes
			local set = PlotIncome.incomes(withWings("fire", "fire:corrupted", "ember", "inferno", "fire"))
			t.expect(set.sets).toEqual({ fire = 0.25 })
			close(t, set.cubes[1], alone[1])
			close(t, set.cubes[2], alone[2] * 1.25)
			close(t, set.cubes[5], alone[1])
			local twins = PlotIncome.incomes(withWings("fire", "fire", "ember", "inferno"))
			close(t, twins.cubes[1], alone[1] * 1.25) -- equally good: one of them
			close(t, twins.cubes[2], alone[1])
		end)

		t.it("pays nothing for cubes that are locked, empty or hold a lost wing", function()
			local profile = withWings("fire")
			profile.plot = { ["7"] = "p1", ["2"] = "gone" }
			t.expect(PlotIncome.incomes(profile).total).toBe(0)
			profile.passes.cubes = true
			t.expect(PlotIncome.incomes(profile).cubes[7] > 0).toBe(true)
		end)

		t.it("shows twice the income for the family whose weather it is", function()
			local incomes = PlotIncome.incomes(withWings("fire", "shard"))
			local cubes, total = PlotIncome.present(incomes, "fire")
			t.expect(cubes[1]).toBe(incomes.cubes[1] * 2)
			t.expect(cubes[2]).toBe(incomes.cubes[2])
			close(t, total, incomes.total + incomes.cubes[1])
			t.expect(select(2, PlotIncome.present(incomes, nil))).toBe(incomes.total)
		end)
	end)

	t.describe("The pile", function()
		t.it("comes out the same settled once or often, with and without weather", function()
			for _, weather in { false, SpaceWeather.between } do
				for _, seconds in { 5000, 27000, 40000 } do -- not full, full by weather or nearly, long full
					local once, often = withWings("fire", "shard", "void"), withWings("fire", "shard", "void")
					once.pile.at, often.pile.at = T0 - 100, T0 - 100
					local at, step = T0 - 100, 1
					while at < T0 + seconds do
						at = math.min(at + step, T0 + seconds)
						step = step % 97 + 13
						PlotIncome.settle(often, at, weather or nil)
					end
					PlotIncome.settle(once, T0 + seconds, weather or nil)
					close(t, often.pile.coins, once.pile.coins)
					t.expect(often.pile.at).toBe(once.pile.at)
				end
			end
		end)

		t.it("stops at eight hours of income", function()
			local profile = withWings("fire")
			local incomes = PlotIncome.incomes(profile)
			profile.pile.at = T0
			PlotIncome.settle(profile, T0 + 8 * 3600 - 60)
			t.expect(PlotIncome.isFull(profile, incomes)).toBe(false)
			PlotIncome.settle(profile, T0 + 9 * 3600)
			close(t, profile.pile.coins, incomes.total * 480)
			t.expect(PlotIncome.isFull(profile, incomes)).toBe(true)
			PlotIncome.settle(profile, T0 + 99 * 3600, SpaceWeather.between)
			close(t, profile.pile.coins, incomes.total * 480)
		end)

		t.it("stays when the wings are taken out, but does not grow", function()
			local profile = withWings("fire")
			profile.pile = { coins = 5e9, at = T0 }
			profile.plot = {}
			PlotIncome.settle(profile, T0 + 3600)
			t.expect(profile.pile).toEqual({ coins = 5e9, at = T0 + 3600 })
			t.expect(PlotIncome.isFull(profile, PlotIncome.incomes(profile))).toBe(false)
		end)

		t.it("begins with the first look and pays nothing for a clock that runs back", function()
			local profile = withWings("fire")
			PlotIncome.settle(profile, T0)
			t.expect(profile.pile).toEqual({ coins = 0, at = T0 })
			PlotIncome.settle(profile, T0 - 500)
			t.expect(profile.pile).toEqual({ coins = 0, at = T0 })
			PlotIncome.settle(profile, T0 + 60)
			close(t, profile.pile.coins, PlotIncome.incomes(profile).total)
		end)

		t.it("uses the incomes that held until then", function()
			local profile = withWings("fire")
			local before = PlotIncome.incomes(profile)
			profile.pile.at = T0
			profile.plot = {}
			PlotIncome.settle(profile, T0 + 60, nil, before)
			close(t, profile.pile.coins, before.total)
		end)

		t.it("is paid in whole Coins, once", function()
			local profile = withWings("fire")
			profile.pile = { coins = 12.75, at = T0 }
			t.expect(PlotIncome.collect(profile)).toBe(12)
			t.expect(profile.coins).toBe(12)
			t.expect(profile.earned).toBe(12)
			t.expect(profile.pile.coins).toBe(0.75)
			t.expect(PlotIncome.collect(profile)).toBe(0)
			t.expect(profile.coins).toBe(12)
		end)

		t.it("is not lost when the Coins cannot be added", function()
			local profile = withWings("fire")
			profile.coins, profile.pile.coins = 1.7e308, 1.7e308
			t.expect(PlotIncome.collect(profile)).toBe(0)
			t.expect(profile.pile.coins).toBe(1.7e308)
		end)
	end)

	t.describe("Plot income on the server", function()
		t.it("pays for the time away without weather, and for the time here with it", function()
			local w, player, _, profile = joined(3600)
			local incomes = PlotIncome.incomes(profile)
			close(t, profile.pile.coins, incomes.total * 60)
			w.advance(3600)
			local now = profile.pile.at
			local expected = incomes.total * 60 + incomes.total * (now - w.time() + 3600) / 60
			expected += incomes.families.fire * (SpaceWeather.between(w.time() - 3600, now).fire or 0) / 60
			close(t, profile.pile.coins, expected)
			t.expect(#w.errors + #w.warnings).toBe(0)
			t.expect(w.Data.get(player)).toBe(profile)
		end)

		t.it("keeps what the old wings earned when a cube changes", function()
			local w, player, plot, profile = joined(0)
			local before = PlotIncome.incomes(profile).total
			w.advance(3) -- the signs are written every other second
			t.expect(plot.cubes[1]:GetAttribute("Income") > 0).toBe(true)
			w.Income.forceWeather("sky") -- none of these wings
			w.advance(1201)
			profile.plot = {}
			w.Data.changed(player)
			local pile = profile.pile.coins
			t.expect(pile >= before * 20).toBe(true)
			t.expect(plot.cubes[1]:GetAttribute("Income")).toBeNil()
			t.expect(plot:GetAttribute("Income")).toBe(0)
			w.advance(600)
			t.expect(profile.pile.coins).toBe(pile)
		end)

		t.it("is gone with an ascension, and earns the small income from there on", function()
			local w, player, plot, profile = joined(3600)
			profile.pickaxe, profile.unlocked.volcanic = "plasma", true
			w.Data.changed(player)
			w.advance(61)
			local before = plot:GetAttribute("Income")
			profile.unlocked[Ascension.planet()], profile.coins = true, 1e33
			profile.defeatedSince = { [Catalog.planets[Ascension.planet()].boss] = 1 }
			t.expect(profile.pile.coins > 0).toBe(true)
			t.expect(Ascension.ascend(profile, 1, w.time()) ~= nil).toBe(true)
			w.Data.changed(player)
			t.expect(profile.pile.coins).toBe(0)
			t.expect(plot:GetAttribute("Pile")).toBe(0)
			local now = plot:GetAttribute("Income")
			t.expect(now > 0 and now < before / 1e3).toBe(true)
			w.advance(60)
			t.expect(profile.pile.coins > 0 and profile.pile.coins <= 2 * now * 62 / 60).toBe(true) -- 2: weather
		end)

		t.it("takes nothing of the old income into the new pile, whatever the clock does meanwhile", function()
			local function ascended(late: number, weather)
				local w, player, plot, profile = joined(3600)
				profile.pickaxe, profile.unlocked.volcanic = "plasma", true
				w.Data.changed(player)
				w.advance(61)
				if weather then
					w.Income.forceWeather("fire")
				end
				for ascension = 1, 2 do -- the second one within the same moment as well
					profile.unlocked[Ascension.planet()], profile.coins, profile.pickaxe = true, 1e33, "plasma"
					profile.defeatedSince = { [Catalog.planets[Ascension.planet()].boss] = 1 }
					w.Data.changed(player)
					t.expect(Ascension.ascend(profile, ascension, w.time() - late) ~= nil).toBe(true)
					w.Data.changed(player)
					t.expect(profile.pile.coins).toBe(0)
					t.expect(profile.pile.at).toBe(w.time())
				end
				t.expect(plot:GetAttribute("Pile")).toBe(0)
				return w, player, profile
			end
			for _, late in { 0, 1, 2, 60 } do
				ascended(late)
				ascended(late, true)
			end
			-- also when leaving comes before any change was told
			local w, player, _, profile = joined(3600)
			w.advance(61)
			profile.unlocked[Ascension.planet()], profile.coins = true, 1e33
			profile.defeatedSince = { [Catalog.planets[Ascension.planet()].boss] = 1 }
			Ascension.ascend(profile, 1, w.time() - 1)
			w.leave(player)
			w.advance(3)
			t.expect(w.record(1).profile.pile.coins).toBe(0)
		end)

		t.it("pays the owner who steps on the plate", function()
			local w, player, plot, profile = joined(3600)
			local lying = profile.pile.coins
			w.stand(player, Layout.plotPlate.x, 30, Layout.plotPlate.z) -- flying over it
			w.advance(1)
			t.expect(profile.coins).toBe(0)
			w.stand(player, Layout.plotPlate.x, 3, Layout.plotPlate.z, 0) -- dead on it
			w.advance(1)
			t.expect(profile.coins).toBe(0)
			w.onPlate(player)
			w.advance(1)
			local coins = profile.coins
			t.expect(coins >= math.floor(lying)).toBe(true)
			t.expect(#w.collected).toBe(1)
			t.expect(w.collected[1]).toEqual({ player = player, coins = coins })
			t.expect(#w.reported("collect")).toBe(1)
			t.expect(w.reported("collect")[1].amount).toBe(coins)
			w.advance(5)
			t.expect(profile.coins).toBe(coins) -- still standing there
			w.offPlate(player)
			w.advance(1)
			w.onPlate(player)
			w.advance(1)
			t.expect(profile.coins > coins).toBe(true)
			t.expect(#w.collected).toBe(2)
			t.expect(plot:GetAttribute("Collecting")).toBe(true)
		end)

		t.it("pays nobody whom the server takes to be elsewhere, whatever the client says", function()
			local w, player, _, profile = joined(3600)
			local own = w.Flight.position
			w.Flight.position = function()
				return { X = 500, Y = 3, Z = 500 }
			end
			w.onPlate(player)
			w.advance(3)
			t.expect({ profile.coins, #w.collected }).toEqual({ 0, 0 })
			w.Flight.position = own
			w.advance(1)
			t.expect(profile.coins > 0).toBe(true)
		end)

		t.it("pays again every ten seconds to an owner who stays, without the flying Coins", function()
			local w, player, plot, profile = joined(3600)
			w.advance(3)
			t.expect(plot:GetAttribute("Collecting")).toBeNil()
			w.onPlate(player)
			w.advance(1)
			w.advance(60)
			local times = #w.reported("collect")
			t.expect(times >= 6 and times <= 7).toBe(true)
			t.expect(#w.collected).toBe(1)
			local sum = 0
			for _, report in w.reported("collect") do
				sum += report.amount
			end
			t.expect(sum).toBe(profile.coins)
			t.expect(plot:GetAttribute("Collecting")).toBe(true)
			w.offPlate(player)
			w.advance(1)
			t.expect(plot:GetAttribute("Collecting")).toBeNil()
			local coins = profile.coins
			w.advance(30)
			t.expect(profile.coins).toBe(coins)
			w.onPlate(player)
			w.advance(1)
			t.expect(#w.collected).toBe(2)
			w.leave(player)
			t.expect(plot:GetAttribute("Collecting")).toBeNil()
		end)

		t.it("does not pay a visitor, nor anybody without a plot", function()
			local w, player, plot, profile = joined(3600)
			local guest = w.join(2)
			w.advance(1)
			w.onPlate(guest)
			w.of[player], w.of[guest] = nil, nil
			w.onPlate(player)
			w.advance(2)
			t.expect(w.Data.get(guest).coins).toBe(0)
			t.expect(profile.coins).toBe(0)
			w.give(player, plot)
			w.advance(2)
			t.expect(profile.coins > 0).toBe(true)
			t.expect(w.Data.get(guest).coins).toBe(0)
		end)

		t.it("saves the pile on leaving, and the time after that counts as away", function()
			local w, player, plot, profile = joined(3600)
			w.advance(61)
			w.leave(player)
			w.advance(3)
			local saved = w.record(1).profile.pile
			t.expect(saved.at > 0 and saved.at <= w.time()).toBe(true)
			t.expect(saved.coins).toBe(profile.pile.coins)
			t.expect(plot:GetAttribute("Pile")).toBeNil()
			t.expect(plot:GetAttribute("Income")).toBeNil()
			t.expect(plot.cubes[1]:GetAttribute("Income")).toBeNil()
			w.advance(600)
			local again = w.join(1)
			w.advance(0.1)
			local back = w.Data.get(again)
			close(t, back.pile.coins, saved.coins + PlotIncome.incomes(back).total * (back.pile.at - saved.at) / 60)
			t.expect(#w.errors).toBe(0)
		end)

		t.it("leaves the signs of the next owner alone when the last one goes", function()
			local w, player, plot = joined(3600)
			local heir = w.join(2)
			w.advance(1)
			w.of[player] = nil
			w.give(heir, plot)
			w.advance(3)
			w.leave(player)
			t.expect(plot:GetAttribute("Pile")).toBe(0)
		end)

		t.it("gives the bonus for the worn wing only while its weather lasts, and says which it is", function()
			local w, player, plot, profile = joined(0)
			profile.equippedWing = "p1"
			w.Income.forceWeather("fire")
			t.expect(profile.live.weather).toBe(0.25)
			t.expect(w.space:GetAttribute("SpaceWeather")).toBe("fire")
			t.expect(w.space:GetAttribute("SpaceWeatherEnds")).toBe(w.time() + 600)
			t.expect(plot:GetAttribute("Income")).toBe(PlotIncome.incomes(profile).total * 2)
			profile.equippedWing = "w1"
			w.Data.changed(player)
			t.expect(profile.live.weather).toBeNil()
			profile.equippedWing = "p1"
			w.Data.changed(player)
			t.expect(profile.live.weather).toBe(0.25)
			w.Income.forceWeather("void")
			t.expect(profile.live.weather).toBeNil()
			w.advance(610)
			t.expect(w.space:GetAttribute("SpaceWeather")).toBe((SpaceWeather.at(w.time())))
			t.expect(w.Income.forceWeather("rain")).toBeNil()
		end)

		t.it("writes the pile only when the sign reads differently", function()
			local w, _, plot, profile = joined(3600)
			w.Income.forceWeather("sky")
			profile.pile.coins = 123.4e15 -- one of these Coins more changes nothing that is shown
			w.advance(4)
			local writes = plot.writes
			w.advance(20)
			t.expect(plot.writes).toBe(writes)
		end)

		t.it("fills the pile for a look in Studio", function()
			local w, player, plot, profile = joined(0)
			t.expect(w.Income.fill(player, 10)).toBe(PlotIncome.incomes(profile).total * 10)
			w.Income.fill(player)
			w.Data.changed(player)
			t.expect(plot:GetAttribute("PileFull")).toBe(true)
			profile.plot = {}
			t.expect((w.Income.fill(player))).toBeNil()
		end)
	end)

	t.describe("The plot income's loops", function()
		t.it("go on after a round that fails, which is told once", function()
			local w, player, _, profile = joined(3600)
			local get = w.space.GetAttribute
			function w.space.GetAttribute()
				error("no attributes")
			end
			w.advance(60)
			t.expect(#w.warnings).toBe(1)
			w.space.GetAttribute = get
			local at, pile = profile.pile.at, profile.pile.coins
			w.advance(60)
			t.expect(profile.pile.at >= at + 58).toBe(true)
			t.expect(profile.pile.coins > pile).toBe(true)
			w.onPlate(player)
			w.advance(1)
			t.expect(#w.collected).toBe(1)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("Plot income beside the other services", function()
		-- Coins that the pile gains in `seconds`, as Coins a minute.
		local function rate(w, player, seconds)
			local pile = w.Data.get(player).pile
			w.Data.changed(player)
			local coins, at = pile.coins, pile.at
			w.advance(seconds)
			w.Data.changed(player)
			return (pile.coins - coins) / (pile.at - at) * 60
		end
		-- A spare wing beside those on the plot.
		local function spare(profile, wingType)
			return assert(Rules.addWing(profile, wingType, 0)).id
		end
		local shared = { Catalog = Catalog, Rules = Rules, Purchases = require("../src/shared/Purchases"), Monetization = {
			packs = {},
			passes = { coins2x = { id = 101, name = "2x Coins" } },
		} }
		local function lab(w)
			return w.load("src/server/Lab.luau", {
				Siblings = { Policy = {}, Flight = { position = function()
					return roblox.Vector3.zero
				end } },
				CollectionService = { GetTagged = function()
					return { {
						IsDescendantOf = function()
							return true
						end,
						GetPivot = function()
							return { Position = roblox.Vector3.zero }
						end,
					} }
				end },
				ReplicatedStorage = { Shared = shared },
				Remotes = {},
			}, { workspace = w.space, Random = { new = function() end } })
		end

		t.it("keeps the pile through a trade, and earns with the new wing once it is displayed", function()
			local w, a, _, mine = joined(3600)
			local b = w.join(2)
			w.give(b)
			w.advance(1)
			local theirs = w.Data.get(b)
			w.Income.forceWeather("sky") -- helps none of these wings
			local players = a.Parent
			players.GetPlayerByUserId = function(_, id)
				return if id == 1 then a else b
			end
			local handler, state = nil, nil
			w.space.GetServerTimeNow = function()
				return w.now
			end
			local Trade = w.load("src/server/Trade.luau", {
				Siblings = { Policy = { tradingAllowed = function()
					return true
				end }, Fights = { planetOf = function()
					return nil
				end } },
				Players = players,
				ReplicatedStorage = { Shared = shared },
				Remotes = {
					event = function(name)
						return { FireClient = function(_, _, snapshot)
							state = if name == "TradeState" then snapshot else state
						end }
					end,
					on = function(_, f)
						handler = f
					end,
				},
			}, { workspace = w.space })
			w.spawn(Trade.start)
			for _, player in { a, b } do
				player.DisplayName = player.Name
				player.Character = {
					FindFirstChild = function()
						return { Position = roblox.Vector3.zero }
					end,
					FindFirstChildOfClass = function()
						return { Health = 100 }
					end,
				}
			end
			local given, got = spare(mine, "ember"), spare(theirs, "magma")
			local before = rate(w, a, 60)
			close(t, before, PlotIncome.incomes(mine).total)
			local function fire(player, ...)
				w.spawn(handler, player, ...)
				w.advance(0.3)
			end
			fire(a, "request", 2)
			fire(b, "answer", true)
			fire(a, "offer", "wing", "p1", true) -- displayed: refused
			fire(a, "offer", "wing", given, true)
			fire(b, "offer", "wing", got, true)
			fire(a, "ready", true, state.revision)
			fire(b, "ready", true, state.revision)
			w.advance(Catalog.constants.tradeCountdown + 0.5)
			local pile, at = mine.pile.coins, mine.pile.at
			fire(a, "confirm", state.revision)
			fire(b, "confirm", state.revision)
			w.advance(3)
			t.expect(state ~= nil).toBe(true)
			t.expect(Rules.findWing(mine, given)).toBeNil()
			t.expect(Rules.findWing(mine, "p1") ~= nil).toBe(true)
			local new = mine.wings[#mine.wings]
			t.expect(new.wingType).toBe("magma")
			t.expect(theirs.wings[#theirs.wings].wingType).toBe("ember")
			w.Data.changed(a)
			close(t, mine.pile.coins, pile + before * (mine.pile.at - at) / 60)
			close(t, rate(w, a, 60), before)
			t.expect(theirs.pile.coins).toBe(0)
			t.expect(Rules.placeWing(mine, 4, new.id)).toBe(true)
			local after = PlotIncome.incomes(mine).total
			t.expect(after > before).toBe(true)
			close(t, rate(w, a, 60), after)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)

		t.it("earns with an evolved wing from the moment it is back in its cube", function()
			local w, player, _, profile = joined(3600)
			local Lab = lab(w)
			w.Income.forceWeather("sky")
			profile.materials.titan_ember, profile.minerals.lava_mineral = 3, 10
			local before = rate(w, player, 60)
			t.expect(select(2, Lab.evolve(player, "p1"))).toBe("displayed")
			close(t, rate(w, player, 60), before)
			Rules.clearCube(profile, 1)
			local without = rate(w, player, 60)
			close(t, without, PlotIncome.incomes(profile).total)
			t.expect(Lab.evolve(player, "p1").wingType).toBe("solar")
			close(t, rate(w, player, 60), without)
			Rules.placeWing(profile, 1, "p1")
			local after = rate(w, player, 60)
			close(t, after, before + 2 * PlotIncome.incomes(profile).cubes[1] / 3) -- three times the Coins
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)

		t.it("does not change by combining spare wings until the star is on display", function()
			local w, player, _, profile = joined(3600)
			local Lab = lab(w)
			w.Income.forceWeather("sky")
			local two, three = spare(profile, "fire"), spare(profile, "fire")
			local four = spare(profile, "fire")
			local before = rate(w, player, 60)
			t.expect(select(2, Lab.combine(player, { "p1", two, three }, "p1"))).toBe("displayed")
			local star = Lab.combine(player, { two, three, four }, two)
			t.expect(star.stars).toBe(1)
			close(t, rate(w, player, 60), before)
			Rules.placeWing(profile, 1, two) -- in the place of the plain one
			local incomes = PlotIncome.incomes(profile)
			close(t, rate(w, player, 60), before + incomes.cubes[1] / 3)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)

		t.it("doubles with the 2x pass from its purchase on, not for the time before", function()
			local w, player, _, profile = joined(3600)
			w.Income.forceWeather("sky")
			local owns, finished = false, nil
			local Store = w.load("src/server/Store.luau", {
				Remotes = {
					event = function()
						return { FireClient = function() end }
					end,
					on = function() end,
					handle = function() end,
				},
				MarketplaceService = {
					UserOwnsGamePassAsync = function()
						return owns
					end,
					PromptGamePassPurchaseFinished = { Connect = function(_, f)
						finished = f
					end },
					PromptProductPurchaseFinished = { Connect = function() end },
				},
				ReplicatedStorage = { Shared = shared },
			}, { Enum = { ProductPurchaseDecision = {} } })
			w.spawn(Store.start)
			w.advance(1)
			local before = rate(w, player, 60)
			local pile, at = profile.pile.coins, profile.pile.at
			w.advance(60)
			owns = true
			w.spawn(finished, player, 101, true)
			w.settle()
			t.expect(profile.passes.coins2x).toBe(true)
			close(t, profile.pile.coins, pile + before * (profile.pile.at - at) / 60)
			close(t, rate(w, player, 60), before * 2)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)
	end)

	t.describe("The plate", function()
		t.it("lies on the platform, clear of cubes, post, way in and the arrival of the Plot button", function()
			local plate = Layout.plotPlate
			local r = plate.radius + 0.5 -- its rim
			t.expect(math.abs(plate.x) + r <= 27).toBe(true) -- the edge lights
			t.expect(plate.z - r >= -18 and plate.z + r <= -2 - 3.2).toBe(true) -- up to the first row's pedestals
			t.expect(math.abs(plate.x) - r > 5).toBe(true) -- the walkway, and { 0, -12 } where one arrives
			t.expect(plate.x < 0).toBe(true) -- the post stands at 14
			local world = fs.readFile("src/server/World.luau")
			t.expect(string.find(world, 'tag(payPlate, "PlotPlate"', 1, true) ~= nil).toBe(true)
		end)
	end)
end

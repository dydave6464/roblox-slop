-- The Policy service with a fake PolicyService, and the wing shop's restricted
-- path through the real Shop, Policy, Rules and Data modules.
local Fakes = require("./helpers/fakes")
local Catalog = require("../src/shared/Catalog")
local MutationNote = require("../src/shared/MutationNote")
local Rules = require("../src/shared/Rules")

local ALLOWED = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
local RESTRICTED = { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = false }

local function signal()
	local handlers = {}
	return {
		Connect = function(_self, f)
			table.insert(handlers, f)
		end,
		Fire = function(...)
			for _, f in handlers do
				f(...)
			end
		end,
	}
end

local function newPlayer(userId)
	local player = { UserId = userId, attributes = {} }
	player.Parent = player
	function player.SetAttribute(self, name, value)
		self.attributes[name] = value
	end
	return player
end

-- answer(w, calls) is what GetPolicyInfoForPlayerAsync does; it may error or yield.
local function setup(answer, options)
	local w = Fakes.new(options)
	local calls = { count = 0 }
	local players = { list = {}, PlayerAdded = signal(), PlayerRemoving = signal() }
	function players.GetPlayers(_self)
		return players.list
	end
	local Policy = w.load("src/server/Policy.luau", {
		Players = players,
		PolicyService = {
			GetPolicyInfoForPlayerAsync = function()
				calls.count += 1
				return answer(w, calls.count)
			end,
		},
	}, {})
	Policy.start()
	local s = { w = w, Policy = Policy, calls = calls, players = players }
	function s.join(player)
		table.insert(players.list, player)
		players.PlayerAdded.Fire(player)
		w.settle()
		return player
	end
	function s.leave(player)
		players.PlayerRemoving.Fire(player)
		player.Parent = nil
	end
	return s
end

-- A service with random rolls (Shop or Lab) for a player beside it whose policy answer is `answer`,
-- with a random number that would give the rarest mutation. Returns it, the player and the profile.
local function besides(name, answer)
	local w = Fakes.new()
	w.Data.start()
	local player = w.newPlayer(5)
	player.attributes = {}
	function player.SetAttribute(self, name, value)
		self.attributes[name] = value
	end
	local at = setmetatable({}, {
		__sub = function()
			return { Magnitude = 0 }
		end,
	})
	player.Character = {
		FindFirstChild = function()
			return { Position = at }
		end,
	}
	local shopModel = {
		IsDescendantOf = function()
			return true
		end,
		GetPivot = function()
			return { Position = at }
		end,
	}
	local services = {
		Players = {
			PlayerAdded = signal(),
			PlayerRemoving = signal(),
			GetPlayers = function()
				return { player }
			end,
		},
		PolicyService = {
			GetPolicyInfoForPlayerAsync = function()
				return answer(w)
			end,
		},
		CollectionService = {
			GetTagged = function()
				return { shopModel }
			end,
		},
		ReplicatedStorage = { Shared = { Rules = Rules } },
		Remotes = { handle = function() end },
	}
	local Policy = w.load("src/server/Policy.luau", services, {})
	local service = w.load(`src/server/{name}.luau`, services, {
		script = {
			Parent = {
				Data = w.Data,
				Remotes = services.Remotes,
				Policy = Policy,
				Flight = {
					position = function()
						return at
					end,
				},
			},
		},
		workspace = {},
		Random = {
			new = function()
				return {
					NextNumber = function()
						return 0.999
					end,
				}
			end,
		},
	})
	Policy.start()
	-- the same PlayerAdded Data listens to
	table.insert(w.players, player)
	w.Data.start()
	w.settle()
	return service, player, w.Data.get(player)
end

local function buyWing(answer)
	local Shop, player, profile = besides("Shop", answer)
	profile.coins = Catalog.wings.mechanical.price
	return Shop.buy(player, "wing", "mechanical"), profile
end

local function craftWing(answer)
	local Lab, player, profile = besides("Lab", answer)
	profile.fragments.crystal = Catalog.constants.fragmentsPerCraft
	return Lab.craft(player, "crystal"), profile
end

return function(t)
	t.describe("Policy", function()
		t.it("is restricted until the answer arrives, then follows it", function()
			local s = setup(function(w)
				w.wait(3)
				return ALLOWED
			end)
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.Policy.tradingAllowed(p)).toBe(false)
			t.expect(p.attributes.PaidRandomRestricted).toBe(true)
			t.expect(p.attributes.PaidTradingAllowed).toBe(false)
			s.w.advance(5)
			t.expect(s.Policy.randomRestricted(p)).toBe(false)
			t.expect(s.Policy.tradingAllowed(p)).toBe(true)
			t.expect(p.attributes.PaidRandomRestricted).toBe(false)
			t.expect(p.attributes.PaidTradingAllowed).toBe(true)
			t.expect(s.calls.count).toBe(1)
		end)

		t.it("reports a restricted answer", function()
			local s = setup(function()
				return RESTRICTED
			end)
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.Policy.tradingAllowed(p)).toBe(false)
		end)

		t.it("retries with backoff after failures and caches the answer", function()
			local s = setup(function(_w, n)
				if n <= 3 then
					error("HTTP 500")
				end
				return ALLOWED
			end)
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			s.w.advance(1)
			t.expect(s.calls.count).toBe(1)
			s.w.advance(60)
			t.expect(s.Policy.randomRestricted(p)).toBe(false)
			s.w.advance(600)
			t.expect(s.calls.count).toBe(4)
		end)

		t.it("stays restricted when the call never answers", function()
			local s = setup(function(w)
				w.wait(1e9)
				return ALLOWED
			end)
			local p = s.join(newPlayer(1))
			s.w.advance(600)
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.Policy.tradingAllowed(p)).toBe(false)
			t.expect(s.calls.count).toBe(1)
		end)

		t.it("treats an answer without the flags as unknown", function()
			local s = setup(function()
				return {}
			end)
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.Policy.tradingAllowed(p)).toBe(false)
		end)

		t.it("can be forced to restricted in Studio, and back", function()
			local s = setup(function()
				return ALLOWED
			end, { studio = true })
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.studioForceRestricted(p, true)).toBe(true)
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.Policy.tradingAllowed(p)).toBe(false)
			t.expect(p.attributes.PaidRandomRestricted).toBe(true)
			t.expect(p.attributes.PaidTradingAllowed).toBe(false)
			t.expect(s.Policy.studioForceRestricted(p, false)).toBe(true)
			t.expect(s.Policy.randomRestricted(p)).toBe(false)
			t.expect(s.Policy.tradingAllowed(p)).toBe(true)
			t.expect(p.attributes.PaidRandomRestricted).toBe(false)
			t.expect(p.attributes.PaidTradingAllowed).toBe(true)
		end)

		t.it("ignores the force outside Studio", function()
			local s = setup(function()
				return ALLOWED
			end)
			local p = s.join(newPlayer(1))
			t.expect(s.Policy.studioForceRestricted(p, true)).toBe(false)
			t.expect(s.Policy.randomRestricted(p)).toBe(false)
			t.expect(s.Policy.tradingAllowed(p)).toBe(true)
		end)

		t.it("forgets a player who left and stops asking", function()
			local s = setup(function()
				error("HTTP 500")
			end)
			local p = s.join(newPlayer(1))
			s.leave(p)
			s.w.advance(600)
			t.expect(s.calls.count).toBe(1)
			t.expect(s.Policy.randomRestricted(p)).toBe(true)
			t.expect(s.calls.count).toBe(1)
		end)
	end)

	t.describe("Wing shop policy", function()
		t.it("sells a restricted player the plain wing and takes the price", function()
			local wing, profile = buyWing(function()
				return RESTRICTED
			end)
			t.expect(wing.mutation).toBe("normal")
			t.expect(profile.coins).toBe(0)
		end)

		t.it("sells the plain wing while the answer is unknown", function()
			local wing = buyWing(function()
				error("HTTP 500")
			end)
			t.expect(wing.mutation).toBe("normal")
		end)

		t.it("rolls the mutation for everyone else", function()
			local wing = buyWing(function()
				return ALLOWED
			end)
			t.expect(wing.mutation).toBe("corrupted")
		end)
	end)

	t.describe("Lab.craft and the policy", function()
		t.it("rolls the mutation of somebody who may have random items", function()
			local wing, profile = craftWing(function()
				return ALLOWED
			end)
			t.expect(wing.wingType).toBe("ancient_shard")
			t.expect(wing.mutation).toBe("corrupted")
			t.expect(profile.fragments.crystal).toBe(0)
		end)
		t.it("always crafts a Normal wing for a restricted player, for the same price", function()
			local wing, profile = craftWing(function()
				return RESTRICTED
			end)
			t.expect(wing.wingType).toBe("ancient_shard")
			t.expect(wing.mutation).toBe("normal")
			t.expect(profile.fragments.crystal).toBe(0)
		end)
		t.it("treats a missing answer as restricted", function()
			for _, answer in {
				function()
					error("HTTP 500")
				end,
				function(w)
					w.wait(1e9)
					return ALLOWED
				end,
			} do
				t.expect((craftWing(answer)).mutation).toBe("normal")
			end
		end)
	end)

	t.describe("MutationNote", function()
		t.it("gives every chance, or says that there is none", function()
			t.expect(MutationNote.text("bought", false)).toBe(
				"Each bought wing rolls a mutation: Normal 80%, Shiny 12%, Charged 5%, Celestial 2.5%, Corrupted 0.5%."
			)
			t.expect(MutationNote.text("crafted", true)).toBe(
				"Wings crafted here are always Normal for your account: no random mutation."
			)
		end)
	end)
end

-- The limit on how often a client may ask, where it is used, and the client that waits for its turn.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local Rules = require("../src/shared/Rules")
local Storage = require("../src/shared/Storage")

-- One module of src/server with its remotes, and a player with a second wing and an aura.
local function serve(name)
	local w = Fakes.new()
	w.Data.start()
	local handlers = {}
	local signal = { Connect = function() end }
	local module = w.load(`src/server/{name}.luau`, {
		Siblings = { Policy = {} },
		CollectionService = {
			GetTagged = function()
				return {}
			end,
		},
		ReplicatedStorage = { Shared = { Catalog = Catalog, Explore = Explore, Layout = Layout, Rules = Rules, Storage = Storage } },
		Remotes = {
			event = function() end,
			handle = function(remote, f)
				handlers[remote] = f
			end,
		},
	}, { typeof = type, Random = { new = function() end } })
	local player = w.newPlayer(1)
	player.CharacterAdded = signal
	w.Data.start()
	w.settle()
	module.start()
	local profile = w.Data.get(player)
	local wing = Rules.addWing(profile, "shard", 0)
	table.insert(profile.auras, { id = "a9", auraType = "ember_aura" })
	return w, handlers, player, profile, wing
end

return function(t)
	t.describe("Limiter", function()
		t.it("lets each player do each thing five times a second", function()
			local w = Fakes.new()
			local calls = 0
			local ask = w.Limiter.wrap("Thing", function(_player, a, b)
				calls += 1
				return a, b
			end)
			local other = w.Limiter.wrap("Other", function()
				return true
			end)
			local p, q = {}, {}
			t.expect({ ask(p, 1, 2) }).toEqual({ 1, 2 })
			t.expect(select(2, ask(p, 1, 2))).toBe("cooldown")
			t.expect(ask(q, 1)).toBe(1)
			t.expect(other(p)).toBe(true)
			calls = 0
			for _ = 1, 1000 do
				w.advance(0.01)
				ask(p, 1)
			end
			t.expect(calls <= 50 and calls >= 45).toBe(true)
		end)
	end)

	t.describe("Limited remotes", function()
		t.it("Equip changes nothing on a refused call and works again right after", function()
			local w, handlers, p, profile, wing = serve("Shop")
			t.expect(handlers.Equip(p, wing.id)).toBe(true)
			t.expect(select(2, handlers.Equip(p, "w1"))).toBe("cooldown")
			t.expect(profile.equippedWing).toBe(wing.id)
			w.advance(0.21)
			t.expect(handlers.Equip(p, "w1")).toBe(true)
			t.expect(profile.equippedWing).toBe("w1")
		end)
		t.it("EquipAura too, also when taking one off", function()
			local w, handlers, p, profile = serve("Aura")
			t.expect(handlers.EquipAura(p, "a9")).toBe(true)
			t.expect(select(2, handlers.EquipAura(p, nil))).toBe("cooldown")
			t.expect(profile.equippedAura).toBe("a9")
			w.advance(0.21)
			t.expect(handlers.EquipAura(p, nil)).toBe(true)
			t.expect(profile.equippedAura).toBeNil()
		end)
		for name, remotes in {
			Shop = { "Buy" }, Lab = { "Evolve", "Combine", "Craft" }, Aura = { "BuyAura" }, Merchant = { "SellAll" }, Discovery = { "OpenChest" },
		} do
			t.it(`{name} answers {table.concat(remotes, ", ")} five times a second at most, each by itself`, function()
				local w, handlers, p = serve(name)
				for _ = 1, 2 do
					for _, remote in remotes do
						local _, reason = handlers[remote](p)
						t.expect(reason ~= nil and reason ~= "cooldown").toBe(true)
						t.expect({ handlers[remote](p) }).toEqual({ nil, "cooldown" } :: any)
					end
					w.advance(0.21)
				end
			end)
		end
		t.it("PlaceWing and ClearCube each have their own limit", function()
			local w, handlers, p = serve("Plots")
			for _, name in { "PlaceWing", "ClearCube" } do
				t.expect(select(2, handlers[name](p, 1, "w1"))).toBe("no_plot")
				t.expect(select(2, handlers[name](p, 1, "w1"))).toBe("cooldown")
			end
			w.advance(0.21)
			t.expect(select(2, handlers.PlaceWing(p, 1, "w1"))).toBe("no_plot")
		end)
	end)

	t.describe("Remotes.ask", function()
		local function client(answer)
			local remote = { ClassName = "RemoteFunction" }
			local s = { calls = 0 }
			function remote.InvokeServer(_, ...)
				s.calls += 1
				return answer(s.calls, ...)
			end
			local folder = { WaitForChild = function() return remote end }
			local Remotes, world = Client.load("src/client/Remotes.luau", {
				services = { ReplicatedStorage = { WaitForChild = function() return folder end } },
			})
			function s.ask(...)
				local args = table.pack(...)
				world.spawn(function()
					s.result = table.pack(Remotes.ask("Equip", table.unpack(args, 1, args.n)))
				end)
				world.advance(3)
				return s.result
			end
			return s
		end
		t.it("waits for its turn instead of failing a quick second click", function()
			local s = client(function(n, id)
				if n < 3 then
					return nil, "cooldown"
				end
				return id
			end)
			t.expect(s.ask("w2")[1]).toBe("w2")
			t.expect(s.calls).toBe(3)
		end)
		t.it("gives the seconds until a chest is full again back at once: that is no refusal", function()
			local s = client(function()
				return nil, "cooldown", 30
			end)
			t.expect({ s.ask("chest")[2], s.ask("chest")[3], s.calls }).toEqual({ "cooldown", 30, 2 } :: any)
		end)
		t.it("gives every other answer back at once, and gives up in the end", function()
			local s = client(function()
				return nil, "not_owned"
			end)
			t.expect(s.ask("w2")[2]).toBe("not_owned")
			t.expect(s.calls).toBe(1)
			s = client(function()
				return nil, "cooldown"
			end)
			t.expect(s.ask("w2")[2]).toBe("cooldown")
			t.expect(s.calls).toBe(5)
		end)
	end)
end

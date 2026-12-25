-- Friends in the same server, the group bonus and the columns of the player list.
local roblox = require("@lune/roblox")

local Bonus = require("../src/shared/Bonus")
local Fakes = require("./helpers/fakes")
local Format = require("../src/shared/Format")
local Social = require("../src/shared/Social")

-- friends: { ["1-2"] = true }; w.down makes Roblox fail
local function serve(module, friends, social)
	local w = Fakes.new()
	w.Data.start()
	w.asked = 0
	local service = w.load(`src/server/{module}.luau`, {
		ReplicatedStorage = { Shared = { Social = social or Social, Format = Format } },
	}, { Instance = roblox.Instance })
	service.start()
	local function answer(value)
		w.asked += 1
		w.wait(0.5)
		if w.down then
			error("HTTP 500")
		end
		return value
	end
	function w.enter(id)
		-- the methods must be there before PlayerAdded
		local p = w.newPlayer(id)
		p.IsFriendsWithAsync = function(_, other)
			return answer(friends[math.min(id, other) .. "-" .. math.max(id, other)] == true)
		end
		p.IsInGroupAsync = function(_, group)
			return answer(group == 77 and id == 1)
		end
		p.Parent.PlayerAdded.Fire(p)
		return p
	end
	return w
end

return function(t)
	t.describe("Friends", function()
		t.it("pay both sides, at most 30 %, and stop when they leave", function()
			local w = serve("Friends", { ["1-2"] = true, ["1-3"] = true, ["1-4"] = true, ["1-5"] = true })
			local p = {}
			for id = 1, 6 do
				p[id] = w.enter(id)
			end
			w.advance(2)
			local function bonus(id)
				return Bonus.live(w.Data.get(p[id]))
			end
			t.expect(bonus(1)).toBeCloseTo(0.3)
			t.expect(bonus(2)).toBeCloseTo(0.1)
			t.expect(bonus(6)).toBe(0)
			t.expect(w.asked).toBe(15) -- each pair once
			w.leave(p[5])
			t.expect(bonus(1)).toBeCloseTo(0.3)
			w.leave(p[4])
			t.expect(bonus(1)).toBeCloseTo(0.2)
			w.leave(p[1])
			t.expect(bonus(2)).toBe(0)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)
		t.it("are asked for again when Roblox fails, not after leaving", function()
			local w = serve("Friends", { ["1-2"] = true })
			w.down = true
			local a, b = w.enter(1), w.enter(2)
			w.advance(20)
			t.expect(Bonus.live(w.Data.get(a))).toBe(0)
			t.expect(w.asked < 6).toBe(true)
			w.down = false
			w.advance(60)
			t.expect(Bonus.live(w.Data.get(a))).toBeCloseTo(0.1)
			w.down = true
			w.enter(3)
			w.leave(a)
			w.leave(b)
			w.advance(2)
			local before = w.asked
			w.advance(600)
			t.expect(w.asked - before <= 2).toBe(true)
		end)
		t.it("do not count when the answer comes after one has left", function()
			local w = serve("Friends", { ["1-2"] = true })
			local a, b = w.enter(1), w.enter(2)
			w.advance(0.2)
			w.leave(b)
			w.advance(5)
			t.expect(Bonus.live(w.Data.get(a))).toBe(0)
		end)
		t.it("count when the profile loads later than the answer", function()
			local w = serve("Friends", { ["1-2"] = true })
			w.store.latency = function(key)
				return if key == "p_2" then 10 else 0
			end
			local a, b = w.enter(1), w.enter(2)
			w.advance(5)
			t.expect(Bonus.live(w.Data.get(a))).toBeCloseTo(0.1)
			t.expect(w.Data.get(b)).toBeNil()
			w.advance(10)
			t.expect(Bonus.live(w.Data.get(b))).toBeCloseTo(0.1)
			w.leave(b)
			w.advance(15)
			t.expect(w.record(2).profile.live).toBeNil() -- never saved
		end)
	end)

	t.describe("Group", function()
		t.it("is off while there is no group", function()
			t.expect(Social.groupId).toBe(0)
			local w = serve("Group", {})
			local a = w.enter(1)
			w.advance(5)
			t.expect(w.asked).toBe(0)
			t.expect(Bonus.live(w.Data.get(a))).toBe(0)
		end)
		t.it("pays members 10 %, also when Roblox answers late", function()
			local w = serve("Group", {}, { groupId = 77, groupBonus = Social.groupBonus })
			w.down = true
			local a, b = w.enter(1), w.enter(2)
			w.advance(1)
			w.down = false
			w.advance(10)
			t.expect(Bonus.live(w.Data.get(a))).toBeCloseTo(0.1)
			t.expect(Bonus.live(w.Data.get(b))).toBe(0)
		end)
	end)

	t.describe("PlayerList", function()
		t.it("shows Coins as short text and the ascension", function()
			local w = serve("PlayerList", {})
			local real = roblox.Instance.new("Folder")
			local p = w.newPlayer(1)
			local created
			function p.FindFirstChild(_, name)
				return if created and created.Name == name then created else nil
			end
			-- a player is a table here, so what would be parented to it is caught
			local Instance = {
				new = function(class)
					if class ~= "Folder" then
						return roblox.Instance.new(class)
					end
					created = real
					return setmetatable({}, {
						__index = function(_, k)
							return real[k]
						end,
						__newindex = function(_, k, v)
							if k ~= "Parent" then
								real[k] = v
							end
						end,
					})
				end,
			}
			local list = w.load("src/server/PlayerList.luau", { ReplicatedStorage = { Shared = { Format = Format } } }, { Instance = Instance }, { "value" })
			list.inside.value(p, "Folder", "leaderstats")
			t.expect(created.Name).toBe("leaderstats")
			list.start()
			w.players[1].Parent.PlayerAdded.Fire(p)
			w.settle()
			t.expect(real:FindFirstChild("Coins").Value).toBe("0")
			local profile = w.Data.get(p)
			profile.coins, profile.ascension = 1.2345e18, 3
			w.Data.changed(p)
			t.expect(real:FindFirstChild("Coins").Value).toBe("1.23Qi")
			t.expect(real:FindFirstChild("Ascension").Value).toBe(3)
			t.expect(#real:GetChildren()).toBe(2)
			t.expect(#w.warnings).toBe(0)
		end)
	end)
end

-- The fake world of the server specs is as strict as Roblox where a fault would else go unseen: errors in background
-- threads, and what a DataStore refuses to save.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local LeftErrors = require("./helpers/left_errors")
local Storable = require("./helpers/storable")

return function(t)
	t.describe("Errors in background threads", function()
		local function failing()
			local w = Fakes.new()
			w.spawn(function()
				w.wait(1)
				error("nobody hears this", 0)
			end)
			w.advance(2)
			return w
		end
		t.it("fail the test that leaves them in its world", function()
			local ok, why = LeftErrors.run(failing)
			t.expect(ok).toBe(false)
			t.expect(string.find(why, "^1 errors left in background threads, the first: .*nobody hears this") ~= nil).toBe(true)
			t.expect({ LeftErrors.run(function() end) }).toEqual({ true } :: any) -- not the next one
		end)
		t.it("stand beside its own error", function()
			local ok, why = LeftErrors.run(function()
				failing()
				error("its own", 0)
			end)
			t.expect(ok).toBe(false)
			t.expect(string.find(why, "its own.*%(1 errors left in background threads, the first: .*nobody hears this") ~= nil).toBe(true)
		end)
		t.it("are no fault when the test takes them out", function()
			local ok = LeftErrors.run(function()
				local w = failing()
				t.expect(#w.errors).toBe(1)
				table.clear(w.errors)
			end)
			t.expect(ok).toBe(true)
		end)
	end)

	t.describe("The fake DataStore", function()
		-- Saves it the way the game does, and answers what the store says; nothing is left in the world's errors.
		local function save(value, key)
			local w = Fakes.new()
			local ok, err
			w.spawn(function()
				ok, err = pcall(function()
					w.store:UpdateAsync(key or "p_1", function()
						return value
					end)
				end)
			end)
			local seen = #w.errors
			table.clear(w.errors)
			t.expect(seen).toBe(if ok then 0 else 1) -- also when the game catches it
			t.expect(#w.store.writes).toBe(if ok then 1 else 0)
			return if ok then "saved" else err
		end
		t.it("refuses what the real one refuses", function()
			local loop = {}
			loop.loop = loop
			for word, value in {
				["value.a.b is nan"] = { a = { b = 0 / 0 } },
				["value.a is inf"] = { a = math.huge },
				["value.a is -inf"] = { a = -math.huge },
				["value.a has gaps"] = { a = { [1] = 1, [3] = 3 } },
				["value.b has gaps"] = { b = { [2] = 1 } },
				["value has names and places as keys"] = { 1, a = 2 },
				["value has the key 1.5"] = { [1.5] = 1 },
				["value has the key 0"] = { [0] = 1 },
				["value has the key true"] = { [true] = 1 },
				["value.f is a function"] = { f = print },
				["value.v is a Vector3"] = { v = roblox.Vector3.zero },
				["value.i is a Instance"] = { i = roblox.Instance.new("Part") },
				["value.s is no valid UTF-8"] = { s = "\255" },
				["holds itself"] = loop,
				["characters"] = { s = string.rep("a", Storable.MOST) },
			} do
				local said = save(value)
				t.expect(if string.find(said, word, 1, true) then word else said).toBe(word)
			end
			for _, key in { "", string.rep("k", 51) } do
				t.expect(string.find(save({}, key), "is not 1 to 50 characters", 1, true) ~= nil).toBe(true)
			end
		end)
		t.it("saves the rest", function()
			t.expect(save({ a = { 1, 2.5, "x" }, b = {}, c = { d = true, e = "\u{2192}" }, n = -1e18 }, string.rep("k", 50))).toBe("saved")
			t.expect(save({ s = string.rep("a", Storable.MOST - 20) })).toBe("saved")
		end)
	end)
end

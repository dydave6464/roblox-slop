-- The client's copy of the profile (src/client/State.luau): whole at first, then put together from what has changed.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function load()
	local receive
	local State = luau.load(luau.compile(fs.readFile("src/client/State.luau")), {
		environment = {
			script = { Parent = { Remotes = {
				event = function(name)
					assert(name == "Profile")
					return { OnClientEvent = { Connect = function(_, f)
						receive = f
					end } }
				end,
			} } },
			require = function(module)
				return module
			end,
			task = { spawn = function(f, ...)
				f(...)
			end },
			table = table,
		},
		debugName = "State",
	})()
	State.start()
	return State, receive
end

return function(t)
	t.describe("The client's profile", function()
		t.it("is always whole, whatever of it has changed", function()
			local State, receive = load()
			local seen = {}
			State.onChange(function(profile)
				table.insert(seen, profile)
			end)
			receive({ coins = 1, trail = "stardust", wings = { "a" } })
			local first = State.get()
			receive({ coins = 5 }, {})
			t.expect(State.get()).toEqual({ coins = 5, trail = "stardust", wings = { "a" } })
			receive({ wings = { "b" } }, { "trail" })
			t.expect(State.get()).toEqual({ coins = 5, wings = { "b" } })
			t.expect(first).toEqual({ coins = 1, trail = "stardust", wings = { "a" } }) -- who kept it can compare
			t.expect(#seen).toBe(3)
			t.expect(seen[3]).toBe(State.get())
			receive({ coins = 9 })
			t.expect(State.get()).toEqual({ coins = 9 })
		end)
	end)
end

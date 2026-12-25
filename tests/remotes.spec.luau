-- The kinds of remotes both sides ask for: the server makes them, the client waits for them.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

-- A folder of remotes, and a module of `src` that uses it.
local function load(path, folder)
	function folder.FindFirstChild(_self, name)
		return folder[name]
	end
	function folder.WaitForChild(_self, name)
		return folder[name]
	end
	local storage = {
		FindFirstChild = function()
			return folder
		end,
		WaitForChild = function()
			return folder
		end,
	}
	local env = {
		game = {
			GetService = function()
				return storage
			end,
		},
		Instance = {
			new = function(class)
				return setmetatable({}, {
					__index = { ClassName = class },
					__newindex = function(self, key, value)
						rawset(self, key, value)
						if key == "Parent" then
							value[self.Name] = self
						end
					end,
				})
			end,
		},
	}
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = setmetatable(env, { __index = getfenv() }) })()
end

return function(t)
	t.describe("Remotes", function()
		t.it("are of the same kind on both sides, the fast ones unreliable", function()
			local folder = {}
			local server, client = load("src/server/Remotes.luau", folder), load("src/client/Remotes.luau", folder)
			for kind, class in { fast = "UnreliableRemoteEvent", event = "RemoteEvent", fn = "RemoteFunction" } do
				local made = server[kind](kind)
				t.expect(made.ClassName).toBe(class)
				t.expect(server[kind](kind)).toBe(made)
				t.expect(client[kind](kind)).toBe(made)
			end
			t.expect(function()
				client.event("fast")
			end).toThrow()
			t.expect(function()
				client.fast("event")
			end).toThrow()
		end)
	end)
end

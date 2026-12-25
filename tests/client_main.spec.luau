-- What starts the client: every module at once, whatever another one does.
local fs = require("@lune/fs")

local Client = require("./helpers/client")

return function(t)
	t.describe("The start of the client", function()
		t.it("starts every module in the first frame, though one waits, one fails and one does not load", function()
			local started, folder = {}, Client.instance("Folder")
			local function add(name, start)
				local module = Client.instance("ModuleScript", name)
				module.start = start or function()
					table.insert(started, name)
				end
				module.Parent = folder
			end
			add("Hud")
			add("SkyView", function()
				coroutine.yield(5)
				table.insert(started, "SkyView")
			end)
			add("Broken", function()
				error("no")
			end)
			add("Missing")
			add("FlightController")
			Client.instance("LocalScript", "Main").Parent = folder
			local loads = {}
			local _, world = Client.load("src/client/Main.client.luau", {
				siblings = folder,
				services = {}, -- it needs none: no ground, no frame to wait for
				globals = {
					require = function(module)
						assert(module.Name ~= "Missing", "does not load")
						table.insert(loads, module.Name)
						return { start = module.start }
					end,
				},
			})
			t.expect(started).toEqual({ "Hud", "FlightController" })
			t.expect(loads).toEqual({ "Hud", "SkyView", "Broken", "FlightController" })
			t.expect(#world.warnings).toBe(2)
			world.advance(5)
			t.expect(started).toEqual({ "Hud", "FlightController", "SkyView" })
		end)
		t.it("finds no start that needs something: it is called without anything, and for every module", function()
			for _, name in fs.readDir("src/client") do
				local source = fs.readFile("src/client/" .. name)
				local module = string.match(name, "^(.-)%.")
				local needs = string.match(source, `\nfunction {module}%.start%((.-)%)`) or ""
				t.expect(if needs == "" or name == "GunPose.luau" then "fine" else `{module}.start({needs})`).toBe("fine") -- GunPose does nothing without a character
				for other in string.gmatch(source, "[^%w_](%u%w+)%.start%(") do
					t.expect(if other == module or other == "GunPose" then "fine" else `{module} starts {other} again`).toBe("fine")
				end
			end
		end)
	end)
end

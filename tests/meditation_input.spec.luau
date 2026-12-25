-- What a press on the world means for somebody who meditates (a block of MeditationController, run as
-- it is).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local E = roblox.Enum
local source = fs.readFile("src/client/MeditationController.luau")

local function load()
	local block = string.match(source, "\n(local worldHolds.-)\nlocal function watchInput")
	assert(block, "MeditationController.luau block not found")
	local s = { mineral = false, open = false }
	s.holds, s.isMining = luau.load(luau.compile(block .. "\nreturn worldHolds, isMining"), {
		environment = setmetatable({
			Enum = E,
			Ui = { anyOpen = function()
				return s.open
			end },
			MiningController = { isMiningTarget = function()
				return s.mineral
			end },
		}, { __index = getfenv() }),
	})()
	return s
end

return function(t)
	t.describe("A refused meditation", function()
		t.it("has words for every reason that the server gives", function()
			local reasons = string.match(source, "\nlocal REASONS.-\n}")
			assert(reasons, "no reasons")
			local count = 0
			for id in string.gmatch(fs.readFile("src/server/Meditation.luau"), 'return false, "(%a+)"') do
				count += 1
				t.expect(string.find(reasons, `\t{id} = "%u`) ~= nil).toBe(true)
			end
			t.expect(count).toBe(4)
		end)
	end)

	t.describe("A press on the world during meditation", function()
		t.it("counts only when it mines", function()
			for _, kind in { E.UserInputType.MouseButton1, E.UserInputType.Touch } do
				local s = load()
				local input = { UserInputType = kind, UserInputState = E.UserInputState.Begin }
				s.holds[input] = roblox.Vector2.new(1, 1)
				t.expect(s.isMining()).toBe(false)
				s.mineral = true
				t.expect(s.isMining()).toBe(true)
				s.open = true
				t.expect(s.isMining()).toBe(false)
				s.open = false
				input.UserInputState = E.UserInputState.Cancel
				t.expect(s.isMining()).toBe(false)
				t.expect(next(s.holds)).toBeNil()
			end
		end)
	end)
end

-- The hidden places in play: src/server/Places.luau with the parts PlaceBuilder really builds.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local PlaceRules = require("../src/shared/PlaceRules")
local Places = require("./helpers/places")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local V = roblox.Vector3

-- The prompts' signals do not exist in Lune: one table of handlers per prompt.
local triggered = {}
roblox.implementProperty("ProximityPrompt", "Triggered", function(prompt)
	return { Connect = function(_, f)
		triggered[prompt.Parent:GetFullName() .. tostring(prompt.Parent.CFrame)] = f
	end }
end)

local function setup(studio, offset)
	table.clear(triggered)
	local w = Fakes.new({ studio = studio })
	local s = { w = w, profiles = {}, at = {}, sent = {}, teleports = {} }
	local parts = {}
	for _, id in PlaceRules.ids do
		local region = roblox.Instance.new("Model")
		Places.PlaceBuilder.build(id, region)
		for _, p in region:GetDescendants() do
			if p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
	end
	function s.tagged(tag)
		local out = {}
		for _, p in parts do
			if p:HasTag(tag) then
				table.insert(out, p)
			end
		end
		return out
	end
	local playersService = w.newPlayer(999).Parent
	w.players = {}
	local module = w.load("src/server/Places.luau", {
		CollectionService = {
			GetTagged = function(_, tag)
				return s.tagged(tag)
			end,
			GetInstanceAddedSignal = function()
				return { Connect = function() end }
			end,
		},
		TweenService = {
			Create = function(_, part, _, goal)
				return { Play = function()
					part.CFrame = goal.CFrame
				end }
			end,
		},
		ReplicatedStorage = {
			Shared = { Catalog = Catalog, Explore = Explore, Format = Format, Layout = Layout, PlaceRules = PlaceRules, Rules = Rules, WorldLight = require("../src/shared/WorldLight") },
		},
	}, {
		Vector3 = V,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Instance = roblox.Instance,
		TweenInfo = { new = function() end },
		workspace = { GetAttribute = function(_, name)
			return if name == "TestTimeOffset" then offset else nil
		end },
		Random = { new = function()
			return { NextNumber = function()
				return 0.99
			end }
		end },
		script = {
			Parent = {
				Data = {
					get = function(player)
						return s.profiles[player]
					end,
					changed = function() end,
				},
				Remotes = {
					event = function(name)
						return { FireClient = function(_, player, ...)
							table.insert(s.sent, { name = name, player = player, args = { ... } })
						end }
					end,
				},
				Trade = { heldAura = function() end },
				Flight = {
					position = function(player)
						if s.broken == player then
							error("no position today")
						end
						return s.at[player]
					end,
					teleport = function(player, cf)
						table.insert(s.teleports, player)
						s.at[player] = cf.Position
					end,
				},
			},
		},
	})
	module.start()

	function s.join(id)
		local player = w.newPlayer(id)
		player.Parent = playersService
		s.respawn(player)
		s.profiles[player] = Profile.new()
		return player
	end
	function s.respawn(player)
		local character = roblox.Instance.new("Model")
		local torso = roblox.Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Parent = character
		local humanoid = roblox.Instance.new("Humanoid")
		humanoid.Health = 100
		humanoid.Parent = character
		player.Character = character
	end
	function s.go(player, placeId, p)
		local at = PlaceRules.toWorld(placeId, p)
		s.at[player] = V.new(at.x, at.y, at.z)
		w.advance(0.5)
	end
	function s.part(tag, key, value)
		for _, p in s.tagged(tag) do
			if key == nil or p:GetAttribute(key) == value then
				return p
			end
		end
		error("no " .. tag)
	end
	-- uses the prompt, standing `off` studs away from it
	function s.use(player, tag, key, value, off)
		local p = s.part(tag, key, value)
		s.at[player] = p.CFrame.Position + V.new(0, off or 0, 0)
		triggered[p:GetFullName() .. tostring(p.CFrame)](player)
	end
	function s.count(name, player)
		local n = 0
		for _, m in s.sent do
			if m.name == name and m.player == player then
				n += 1
			end
		end
		return n
	end
	function s.load(player, from, to)
		for i = from, to do
			s.use(player, "PowerCell", "Cell", i)
			s.use(player, "CellSocket", "Socket", i)
		end
	end
	function s.enabled(tag, key, value)
		return s.part(tag, key, value):FindFirstChildOfClass("ProximityPrompt").Enabled
	end
	function s.sign()
		return s.part("ShipSign"):FindFirstChildOfClass("BillboardGui"):FindFirstChildOfClass("TextLabel").Text
	end
	function s.carried(player)
		return player.Character:FindFirstChild("PowerCell") ~= nil
	end
	return s
end

return function(t)
	t.describe("Places", function()
		t.it("discovers a place once and tells its name", function()
			local s = setup()
			local a = s.join(1)
			s.go(a, "hollow_moon", { 0, 0, -118 })
			s.go(a, "hollow_moon", { 0, 0, 0 })
			t.expect(s.profiles[a].places.hollow_moon).toBe(true)
			t.expect(s.count("Discovered", a)).toBe(1)
			t.expect(s.sent[1].args[1]).toEqual({ id = "hollow_moon", name = "Hollow Moon", kind = "hidden" })
			-- each arrival is a visit, staying is not
			s.go(a, "long_silence", { 0, -300, 0 }) -- out of it
			s.go(a, "hollow_moon", { 0, 0, 0 })
			local function visit(first)
				return { player = a, kind = "visit", amount = 1, detail = { placeId = "hollow_moon", kind = "hidden", first = first } }
			end
			t.expect(s.w.reported("visit")).toEqual({ visit(true), visit(false) })
			t.expect(#s.w.warnings).toBe(0)
		end)
		t.it("does not discover from below", function()
			local s = setup()
			local a = s.join(1)
			s.go(a, "long_silence", { 0, -300, 0 })
			t.expect(s.profiles[a].places.long_silence).toBeNil()
		end)
		t.it("gives the aura once at the nebula's heart only", function()
			local s = setup()
			local a = s.join(1)
			s.go(a, "whisper_nebula", { 0, 0, 0 })
			t.expect(#s.profiles[a].auras).toBe(0)
			s.go(a, "whisper_nebula", PlaceRules.nebula.heart)
			t.expect(#s.profiles[a].auras).toBe(1)
			t.expect(s.profiles[a].auras[1].auraType).toBe("whisper_aura")
			t.expect(s.count("Notify", a)).toBe(1)
		end)
		t.it("searches a wreck only from close by, once per ten minutes", function()
			local s = setup()
			local a = s.join(1)
			s.use(a, "PlaceWreck", "Wreck", 2, 40)
			t.expect(s.profiles[a].fragments.crystal or 0).toBe(0)
			s.use(a, "PlaceWreck", "Wreck", 2)
			s.use(a, "PlaceWreck", "Wreck", 2)
			t.expect(s.profiles[a].fragments.crystal).toBe(1)
			s.use(a, "PlaceWreck", "Wreck", 3)
			t.expect(s.profiles[a].fragments.crystal).toBe(2)
		end)
		t.it("gives nothing to a defeated player at a prompt", function()
			local s = setup()
			local a = s.join(1)
			for tag, key in { PlaceWreck = "Wreck", MoonChest = false, PowerCell = "Cell" } do
				local p = s.part(tag, key or nil, 1)
				s.at[a] = nil -- Flight.position while there is no live character
				triggered[p:GetFullName() .. tostring(p.CFrame)](a)
			end
			t.expect(s.profiles[a].fragments.crystal or 0).toBe(0)
			t.expect(s.profiles[a].coins).toBe(0)
			t.expect(s.carried(a)).toBe(false)
		end)
		t.it("opens the moon's chest once per visit", function()
			local s = setup()
			local a = s.join(1)
			s.use(a, "MoonChest")
			s.use(a, "MoonChest")
			t.expect(s.profiles[a].coins).toBe(math.floor(3 * Economy.activePerMinute(s.profiles[a])))
			t.expect(s.w.reported("chest")).toEqual({ { player = a, kind = "chest", amount = 1, detail = { kind = "moon", first = true } } })
			local cooldown = Catalog.constants.chestRepeatSeconds
			s.w.advance(cooldown - 30)
			s.use(a, "MoonChest")
			local text = s.sent[#s.sent].args[1]
			local seconds = tonumber(string.match(text, "^The chest is empty%. Try again in (%d+) s%.$"))
			t.expect(seconds ~= nil and seconds > 0 and seconds <= 30).toBe(true)
		end)
	end)

	t.describe("Places ship", function()
		t.it("opens for two players and pays each of them once", function()
			local s = setup()
			local a, b = s.join(1), s.join(2)
			t.expect(s.enabled("VaultClaim")).toBe(false)
			s.use(a, "PowerCell", "Cell", 1)
			t.expect(s.carried(a)).toBe(true)
			t.expect(s.enabled("PowerCell", "Cell", 1)).toBe(false)
			s.use(a, "PowerCell", "Cell", 2) -- only one at a time
			t.expect(s.enabled("PowerCell", "Cell", 2)).toBe(true)
			s.use(b, "PowerCell", "Cell", 2)
			s.use(a, "CellSocket", "Socket", 1)
			s.use(b, "CellSocket", "Socket", 1) -- already full
			t.expect(s.carried(b)).toBe(true)
			s.use(b, "CellSocket", "Socket", 2)
			t.expect(s.carried(a) or s.carried(b)).toBe(false)
			s.use(a, "VaultClaim") -- still shut
			t.expect(s.profiles[a].coins).toBe(0)
			s.w.advance(1)
			local teeth = {}
			for i, tooth in s.tagged("VaultTooth") do
				teeth[i] = tooth.CFrame.Position
			end
			t.expect(#teeth > 0).toBe(true)
			s.load(a, 3, 3)
			t.expect(s.part("VaultDoor", "Side", 1).CanCollide).toBe(false)
			for i, tooth in s.tagged("VaultTooth") do
				t.expect((tooth.CFrame.Position - teeth[i]).Magnitude > 8).toBe(true)
			end
			t.expect(s.enabled("VaultClaim")).toBe(true)
			for _, player in { a, b, a, b } do
				s.use(player, "VaultClaim")
			end
			for _, player in { a, b } do
				t.expect(s.profiles[player].materials.golem_core).toBe(1)
				t.expect(s.profiles[player].coins > 0).toBe(true)
			end
			local function vault(player)
				return { player = player, kind = "chest", amount = 1, detail = { kind = "vault" } }
			end
			t.expect(s.w.reported("chest")).toEqual({ vault(a), vault(b) }) -- once each, though they tried twice
			t.expect(#s.w.warnings).toBe(0)
		end)
		t.it("parts the leaves and their teeth, each to its own side", function()
			local s = setup()
			local a = s.join(1)
			local before = {}
			for _, tag in { "VaultDoor", "VaultTooth" } do
				for _, part in s.tagged(tag) do
					before[part] = part.CFrame.Position
				end
			end
			local right = (s.part("VaultDoor", "Side", 1).CFrame.Position - s.part("VaultDoor", "Side", -1).CFrame.Position).Unit
			s.load(a, 1, 3)
			local moved = { [-1] = 0, [1] = 0 }
			for part, from in before do
				local side = part:GetAttribute("Side")
				local way = part.CFrame.Position - from
				t.expect(way:Dot(right) * side > 8).toBe(true)
				t.expect(way.Magnitude).toBeCloseTo(way:Dot(right) * side, 1e-2) -- and nowhere else
				moved[side] += 1
			end
			t.expect(moved[1] >= 4 and moved[-1] >= 4).toBe(true)
		end)
		t.it("lets those aboard, and nobody else, hear the cells and the vault", function()
			local s = setup()
			local a, b, away = s.join(1), s.join(2), s.join(3)
			s.go(b, "long_silence", { 0, 4, 0 })
			s.go(away, "hollow_moon", { 0, 0, 0 })
			s.load(a, 1, 3)
			s.w.advance(70)
			local heard, door = {}, nil
			for _, m in s.sent do
				if m.name == "PlaceSound" then
					t.expect(m.player ~= away).toBe(true)
					if m.player == b then
						table.insert(heard, m.args[1])
						door = m.args[2]
					end
				end
			end
			t.expect(heard).toEqual({
				"cell_pickup", "cell_insert", "cell_pickup", "cell_insert", "cell_pickup", "cell_insert",
				"vault_open", "vault_close",
			})
			t.expect((door - s.part("VaultDoor", "Side", 1).CFrame.Position).Magnitude < 20).toBe(true)
			t.expect(#s.w.warnings).toBe(0)
		end)
		t.it("tells for how long its times are true", function()
			local s = setup()
			local a = s.join(1)
			local function old(text)
				local found = nil
				for _, m in s.sent do
					if m.name == "Notify" and string.find(m.args[1], text, 1, true) then
						found = m.args[3]
					end
				end
				return found
			end
			s.load(a, 1, 3)
			t.expect(old("The vault is open for 60 seconds!")).toBe(10)
			s.w.advance(65)
			t.expect(old("The vault is shut.")).toBe(30)
			s.go(s.join(2), "long_silence", { 0, 4, 0 })
			t.expect(old("power is spent")).toBe(30)
			while not string.find(s.sign(), "return in %d s$") do
				s.w.advance(1)
			end
			s.go(s.join(3), "long_silence", { 0, 4, 0 })
			t.expect(old("power is spent") < 10).toBe(true) -- never after the cells are back
			t.expect(old("Power cell 1 of 3")).toBeNil()
		end)
		t.it("puts out whoever is inside when it shuts, and starts again", function()
			local s = setup()
			local a, b = s.join(1), s.join(2)
			s.load(a, 1, 3)
			s.go(a, "long_silence", { 0, 4, 80 })
			s.go(b, "long_silence", { 0, 4, 61 })
			s.w.advance(50)
			t.expect(#s.teleports).toBe(0)
			t.expect(s.sign()).toBe("The vault is open")
			while #s.teleports == 0 do
				s.w.advance(0.2)
			end
			t.expect(s.part("VaultDoor", "Side", 1).CanCollide).toBe(false) -- still sliding
			s.w.advance(1.5)
			t.expect(#s.teleports).toBe(2)
			t.expect((s.at[a] - s.at[b]).Magnitude > 3).toBe(true)
			t.expect(s.part("VaultDoor", "Side", 1).CanCollide).toBe(true)
			t.expect(s.tagged("VaultTooth")[1].CanCollide).toBe(false)
			t.expect(s.enabled("VaultClaim")).toBe(false)
			t.expect(s.enabled("PowerCell", "Cell", 1)).toBe(false)
			-- somebody who comes now is told why, once
			local late = s.join(3)
			s.go(late, "long_silence", { 0, 4, 0 })
			s.w.advance(1)
			t.expect(s.count("Notify", late)).toBe(1)
			t.expect(string.find(s.sign(), "return in 4 min") ~= nil).toBe(true)
			-- camping behind the shut door does not work either
			s.go(b, "long_silence", { 0, 4, 80 })
			t.expect(#s.teleports).toBe(3)
			s.w.advance(195)
			local seconds = tonumber(string.match(s.sign(), "return in (%d+) s$"))
			t.expect(seconds ~= nil and seconds > 0 and seconds < 60).toBe(true)
			s.w.advance(45)
			t.expect(s.sign()).toBe("0 of 3 power cells")
			t.expect(s.enabled("PowerCell", "Cell", 1)).toBe(true)
			-- a second opening within half an hour pays only the one who has not claimed
			s.load(a, 1, 3)
			s.use(a, "VaultClaim")
			s.w.advance(300)
			s.load(b, 1, 3)
			s.use(a, "VaultClaim")
			s.use(b, "VaultClaim")
			t.expect(s.profiles[a].materials.golem_core).toBe(1)
			t.expect(s.profiles[b].materials.golem_core).toBe(1)
		end)
		t.it("sends the cell home on death, leaving, flying off and after two minutes", function()
			local s = setup()
			local a = s.join(1)
			local function home()
				return s.enabled("PowerCell", "Cell", 1)
			end
			s.use(a, "PowerCell", "Cell", 1)
			a.Character:FindFirstChildOfClass("Humanoid").Health = 0
			s.w.advance(0.5)
			t.expect(home()).toBe(true)
			s.respawn(a)
			s.use(a, "PowerCell", "Cell", 1)
			s.respawn(a)
			s.w.advance(0.5)
			t.expect(home()).toBe(true)
			s.use(a, "PowerCell", "Cell", 1)
			s.go(a, "long_silence", { 0, 0, -400 })
			t.expect(home()).toBe(true)
			t.expect(s.carried(a)).toBe(false)
			s.use(a, "PowerCell", "Cell", 1)
			s.w.advance(119)
			t.expect(home()).toBe(false)
			s.w.advance(2)
			t.expect(home()).toBe(true)
			t.expect(s.carried(a)).toBe(false)
			s.use(a, "PowerCell", "Cell", 1)
			s.w.leave(a)
			t.expect(home()).toBe(true)
			t.expect(#s.w.warnings).toBe(0)
		end)
	end)

	t.describe("Places guards", function()
		t.it("go on for everybody else when one player's step fails, and tell of it once", function()
			local s = setup()
			local bad, good = s.join(1), s.join(2)
			s.load(good, 1, 3)
			s.w.advance(200) -- open, shut and spent
			s.sent = {}
			s.broken = bad
			s.at[good] = nil
			s.w.advance(1)
			s.go(good, "hollow_moon", { 0, 0, 0 })
			t.expect(s.profiles[good].places.hollow_moon).toBe(true)
			s.sent = {}
			s.go(good, "long_silence", { 0, 0, 0 })
			local greeted = false
			for _, m in s.sent do
				greeted = greeted or (m.player == good and m.name == "Notify" and string.find(m.args[1], "power is spent", 1, true) ~= nil)
			end
			t.expect(greeted).toBe(true)
			local told = #s.w.warnings
			t.expect(told > 0 and told <= 3).toBe(true) -- one for each step
			s.w.advance(60)
			t.expect(#s.w.warnings).toBe(told)
			t.expect(#s.w.errors).toBe(0)
		end)
		t.it("bring back the cell of who is gone although another carrier's check fails", function()
			local s = setup()
			local a, b = s.join(1), s.join(2)
			s.use(a, "PowerCell", "Cell", 1)
			s.use(b, "PowerCell", "Cell", 2)
			for _, case in { { a, b, 2 }, { b, a, 1 } } do -- in whichever order they are looked at
				local bad, dead, cell = case[1], case[2], case[3]
				s.broken = bad
				dead.Character:FindFirstChildOfClass("Humanoid").Health = 0
				s.w.advance(0.5)
				t.expect(s.enabled("PowerCell", "Cell", cell)).toBe(true)
				s.broken = nil
				s.respawn(dead)
				s.use(dead, "PowerCell", "Cell", cell)
			end
		end)
		t.it("keep who uses a place with the test clock off the leaderboards, in Studio only", function()
			for _, case in { { true, 600, true }, { true, nil, false }, { false, 600, false } } do
				local s = setup(case[1], case[2])
				local a = s.join(1)
				s.use(a, "PlaceWreck", "Wreck", 2)
				t.expect(s.profiles[a].debugged == true).toBe(case[3])
			end
		end)
	end)
end

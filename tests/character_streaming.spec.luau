-- Far away characters stream out and in: WingVisuals and MeditationController must not pile up
-- connections or wings, and must put the wings, the aura and the seated pose back (blocks of the two
-- modules, run as they are).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local wingSource = fs.readFile("src/client/WingVisuals.luau")
local soundSource = fs.readFile("src/client/Sounds.luau")
local meditationSource = fs.readFile("src/client/MeditationController.luau")

-- signals by name on anything; `live` counts the connections
local function listener()
	local l = { live = 0, handlers = {} }
	function l.signal(name)
		return {
			Connect = function(_, fn)
				l.live += 1
				l.handlers[name] = l.handlers[name] or {}
				local connection = {}
				l.handlers[name][connection] = fn
				function connection.Disconnect()
					if l.handlers[name][connection] then
						l.handlers[name][connection] = nil
						l.live -= 1
					end
				end
				return connection
			end,
		}
	end
	function l.fire(name, ...)
		for _, fn in table.clone(l.handlers[name] or {}) do
			fn(...)
		end
	end
	return l
end

local WORLD = {}

local function newCharacter(attributes)
	local events = listener()
	local c = { Parent = WORLD, events = events, attributes = attributes, children = { UpperTorso = { Name = "UpperTorso" } } }
	function c.GetAttribute(_, name)
		return c.attributes[name]
	end
	function c.GetAttributeChangedSignal(_, name)
		return events.signal(name)
	end
	function c.IsDescendantOf(_, root)
		return c.Parent == root
	end
	function c.FindFirstChild(_, name)
		return c.children[name]
	end
	for _, name in { "ChildAdded", "Destroying", "AncestryChanged" } do
		c[name] = events.signal(name)
	end
	return c
end

local function newPlayer(character)
	local events = listener()
	local player = { Character = character, events = events }
	player.CharacterAdded = events.signal("CharacterAdded")
	player.CharacterRemoving = events.signal("CharacterRemoving")
	function player.GetPropertyChangedSignal(_, name)
		return events.signal(name)
	end
	-- the character arrives, by either signal or both
	function player.arrive(c)
		player.Character = c
		events.fire("Character")
		events.fire("CharacterAdded", c)
	end
	return player
end

local function run(source, name, env)
	return luau.load(luau.compile(source), {
		debugName = name,
		environment = setmetatable(env, { __index = getfenv() }),
	})()
end

local function scheduler()
	local queue = {}
	return {
		spawn = function(fn, ...)
			local thread = coroutine.create(fn)
			assert(coroutine.resume(thread, ...))
		end,
		defer = function(fn, ...)
			table.insert(queue, { fn, ... })
		end,
		wait = function()
			coroutine.yield()
		end,
	},
		function()
			while #queue > 0 do
				local call = table.remove(queue, 1)
				call[1](call[2])
			end
		end
end

local function wings()
	local block = string.match(wingSource, "%-+ per%-character management\n(.-)\nfunction WingVisuals%.start")
	assert(block, "WingVisuals.luau block not found")
	local task, settle = scheduler()
	local w = { settle = settle, live = 0, auras = 0 }
	local WingVisuals = {}
	function WingVisuals.detach(character)
		local worn = character.children.Wings
		if worn then
			worn:Destroy()
		end
	end
	function WingVisuals.build()
		w.live += 1
		local mount = listener()
		local model = { PrimaryPart = {} }
		function model.PrimaryPart.FindFirstChild()
			return {
				IsA = function()
					return true
				end,
				GetPropertyChangedSignal = function(_, name)
					return mount.signal(name)
				end,
			}
		end
		function model.Destroy(self)
			if self.destroyed then
				return
			end
			self.destroyed = true
			w.live -= 1
			if self.Parent and self.Parent.children.Wings == self then
				self.Parent.children.Wings = nil
			end
			self.Parent = nil
		end
		return model
	end
	function WingVisuals.attach(character, model)
		WingVisuals.detach(character)
		model.Parent = character
		character.children.Wings = model
	end
	function WingVisuals.attachAura(character, auraType)
		character.aura = auraType
	end
	function WingVisuals.attachTrail(character, trailType)
		character.trail = if character.children.UpperTorso then trailType else nil
	end
	local built = run(block .. "\nreturn { trackPlayer = trackPlayer, tracked = tracked, forgetPlayer = forgetPlayer }", "WingVisuals", {
		WingVisuals = WingVisuals,
		Catalog = { wings = { starter = {} } },
		torsoOf = function(character)
			return character.children.UpperTorso
		end,
		wornWings = function(character)
			return character.children.Wings
		end,
		task = task,
		warn = error,
	})
	for name, value in built do
		w[name] = value
	end
	return w
end

local function meditation()
	local block = string.match(meditationSource, "\n(local function clearPose%(.-)\n%-+ local effects")
	assert(block, "MeditationController.luau block not found")
	local w = { posed = {}, floats = {}, joint = { C0 = "rest", Parent = true } }
	local built = run(block .. "\nreturn { trackPlayer = trackPlayer, tracked = tracked, forgetPlayer = forgetPlayer }", "Meditation", {
		posed = w.posed,
		POSE_WAIT = 5,
		applyPose = function(character)
			if not w.posed[character] then
				w.posed[character] = { { joint = { instance = w.joint, property = "C0" }, original = w.joint.C0 } }
				w.joint.C0 = "seated"
			end
		end,
		WingVisuals = {
			float = function(character, on)
				w.floats[character] = on
			end,
		},
		localCharacter = function() end,
		refreshButton = function() end,
		workspace = WORLD,
		task = (scheduler()),
		warn = error,
	})
	for name, value in built do
		w[name] = value
	end
	return w
end

-- Sounds' watchCharacters with one player in the game
local function sounds(player)
	local block = string.match(soundSource, "\n(local function toEffects%(.-)\n%-+ settings")
	assert(block, "Sounds.luau block not found")
	local none = { Connect = function() end }
	run(block .. "\nreturn watchCharacters", "Sounds", {
		group = function(name)
			return name
		end,
		Players = {
			PlayerAdded = none,
			PlayerRemoving = none,
			GetPlayers = function()
				return { player }
			end,
		},
	})()
end

-- the entries of a table that should not outlive a character
local function count(entries)
	local n = 0
	for _ in entries do
		n += 1
	end
	return n
end

return function(t)
	t.describe("Entries of characters that are gone", function()
		t.it("go with a new character and with the player", function()
			for _, w in { wings(), meditation() } do
				local first = newCharacter({ WingType = "starter", Meditating = true })
				local second = newCharacter({ WingType = "starter", Meditating = true })
				local player = newPlayer(first)
				w.trackPlayer(player)
				t.expect(w.tracked[first] ~= nil).toBe(true)
				player.arrive(second)
				t.expect(w.tracked[first]).toBeNil()
				t.expect(count(w.tracked)).toBe(1)
				t.expect(count(w.posed or {}) <= 1).toBe(true)
				second.aura, second.trail = "ember_aura", "stardust"
				w.forgetPlayer(player)
				if w.settle then -- WingVisuals
					t.expect(second.aura or second.trail).toBeNil()
				end
				t.expect(count(w.tracked)).toBe(0)
				t.expect(count(w.posed or {})).toBe(0)
			end
		end)

		t.it("are dropped by both modules when a player leaves", function()
			for _, source in { wingSource, meditationSource } do
				t.expect(string.find(source, "Players.PlayerRemoving:Connect(forgetPlayer)", 1, true) ~= nil).toBe(true)
			end
		end)
	end)

	t.describe("Sounds and streaming", function()
		t.it("puts a character's own sounds in the effects group, by either signal", function()
			for _, signal in { "Character", "CharacterAdded" } do
				local character, player = newCharacter({}), newPlayer(nil)
				local function sound()
					return {
						IsA = function()
							return true
						end,
					}
				end
				local step, later = sound(), sound()
				character.DescendantAdded = character.events.signal("DescendantAdded")
				function character.GetDescendants()
					return { step }
				end
				sounds(player)
				player.Character = character
				player.events.fire(signal, if signal == "CharacterAdded" then character else nil)
				player.events.fire("Character")
				t.expect(step.SoundGroup).toBe("Effects")
				t.expect(character.events.live).toBe(1) -- one connection, however often it arrives
				character.events.fire("DescendantAdded", later)
				t.expect(later.SoundGroup).toBe("Effects")
			end
		end)
	end)

	t.describe("WingVisuals and streaming", function()
		local function worn()
			return newCharacter({ WingType = "starter", AuraType = "ember_aura", Trail = "stardust" })
		end

		t.it("does not add connections or wings when the same character arrives again", function()
			local w, character = wings(), worn()
			local player = newPlayer(character)
			w.trackPlayer(player)
			w.settle()
			local live = character.events.live
			t.expect(w.live).toBe(1)
			for _ = 1, 3 do
				player.events.fire("CharacterRemoving", character)
				t.expect(character.aura).toBeNil()
				t.expect(character.trail).toBeNil()
				player.arrive(character)
				w.settle()
				t.expect(character.events.live).toBe(live)
				t.expect(w.live).toBe(1)
				t.expect(character.children.Wings ~= nil).toBe(true)
				t.expect(character.aura).toBe("ember_aura")
			end
		end)

		t.it("puts the trail on when it is earned and when the body streams in", function()
			local w, character = wings(), newCharacter({ WingType = "starter" })
			w.trackPlayer(newPlayer(character))
			w.settle()
			t.expect(character.trail).toBeNil()
			character.attributes.Trail = "stardust"
			character.events.fire("Trail")
			t.expect(character.trail).toBe("stardust")
			local torso = character.children.UpperTorso
			character.children.UpperTorso, character.trail = nil, nil
			character.events.fire("Trail")
			t.expect(character.trail).toBeNil()
			character.children.UpperTorso = torso
			character.events.fire("ChildAdded", torso)
			w.settle()
			t.expect(character.trail).toBe("stardust")
		end)

		t.it("destroys wings that streamed out apart from the character", function()
			local w, character = wings(), worn()
			w.trackPlayer(newPlayer(character))
			w.settle()
			local old = character.children.Wings
			old.Parent, character.children.Wings = nil, nil
			character.events.fire("ChildAdded", character.children.UpperTorso)
			w.settle()
			t.expect(w.live).toBe(1)
			t.expect(character.children.Wings ~= nil and character.children.Wings ~= old).toBe(true)
		end)

		t.it("picks up a character that was missing at join", function()
			for _, signal in { "Character", "CharacterAdded" } do -- either one is enough
				local w, character = wings(), worn()
				local player = newPlayer(nil)
				w.trackPlayer(player)
				player.Character = character
				player.events.fire(signal, if signal == "CharacterAdded" then character else nil)
				w.settle()
				t.expect(w.live).toBe(1)
				t.expect(character.aura).toBe("ember_aura")
			end
		end)
	end)

	t.describe("MeditationController and streaming", function()
		t.it("undoes the pose when the character leaves and sets it again on return", function()
			local w, character = meditation(), newCharacter({ Meditating = true })
			w.trackPlayer(newPlayer(character))
			t.expect(w.joint.C0).toBe("seated")
			character.Parent = nil
			w.joint.Parent = nil
			character.events.fire("AncestryChanged")
			t.expect(w.joint.C0).toBe("rest")
			character.Parent = WORLD
			w.floats[character] = nil
			character.events.fire("AncestryChanged")
			t.expect(w.joint.C0).toBe("seated")
			t.expect(w.posed[character][1].original).toBe("rest")
			t.expect(w.floats[character]).toBe(true)
		end)

		t.it("does not add connections when the same character arrives again", function()
			local w, character = meditation(), newCharacter({ Meditating = true })
			local player = newPlayer(character)
			w.trackPlayer(player)
			local live = character.events.live
			for _ = 1, 3 do
				player.arrive(character)
			end
			t.expect(character.events.live).toBe(live)
			t.expect(w.posed[character][1].original).toBe("rest")
		end)

		t.it("poses a character that was missing at join", function()
			local w, character = meditation(), newCharacter({ Meditating = true })
			local player = newPlayer(nil)
			w.trackPlayer(player)
			player.Character = character
			player.events.fire("Character")
			t.expect(w.joint.C0).toBe("seated")
		end)

		t.it("leaves a character standing that is not meditating", function()
			local w, character = meditation(), newCharacter({})
			w.trackPlayer(newPlayer(character))
			character.events.fire("AncestryChanged")
			t.expect(w.joint.C0).toBe("rest")
		end)
	end)
end

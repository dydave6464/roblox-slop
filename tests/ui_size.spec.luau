-- The size of the interface and the sound a player chose: saved, set at the start, sent when it changes.
local Client = require("./helpers/map_client")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")

return function(t)
	t.describe("uiSize in the profile", function()
		t.it("is 1 at first, stays inside 0.9 to 1.15, and lasts", function()
			t.expect(Profile.new().uiSize).toBe(1)
			for value, clean in { [0.9] = 0.9, [1.15] = 1.15, [5] = 1.15, [-3] = 0.9, [1.0444] = 1.04 } do
				t.expect(Profile.reconcile({ version = 1, uiSize = value }, 1000).uiSize).toBeCloseTo(clean, 1e-9)
			end
			for _, bad in { "big", {}, true, 0 / 0, math.huge, -math.huge } do
				t.expect(Profile.reconcile({ version = 1, uiSize = bad }, 1000).uiSize).toBe(1)
			end
			local p = Profile.new()
			p.uiSize = 1.15
			t.expect(Profile.reconcile(Profile.toSave(p), 1000).uiSize).toBe(1.15)
		end)
	end)
	t.describe("soundMode in the profile", function()
		t.it("is all at first, also in a save without one, and lasts", function()
			t.expect(Profile.new().soundMode).toBe("all")
			t.expect(Profile.reconcile({ version = 1 }, 1000).soundMode).toBe("all")
			for _, bad in { "loud", "", 1, {}, true } do
				t.expect(Profile.reconcile({ version = 1, soundMode = bad }, 1000).soundMode).toBe("all")
			end
			for _, mode in { "all", "musicOff", "allOff" } do
				local p = Profile.new()
				p.soundMode = mode
				t.expect(Profile.reconcile(Profile.toSave(p), 1000).soundMode).toBe(mode)
			end
		end)
	end)

	t.describe("UiSize on the server", function()
		local function start()
			local w = Fakes.new()
			w.Data.start()
			local handlers = {}
			w.load("src/server/UiSize.luau", { Remotes = { handle = function(name, f)
				handlers[name] = f
			end } }, {}).start()
			local player = w.join(1)
			w.settle()
			return w, player, handlers.UiSize, handlers.SoundMode
		end
		t.it("saves what fits, refuses the rest, and lets nobody ask too often", function()
			local w, player, ask = start()
			local profile = w.Data.get(player)
			t.expect(ask(player, 1.15)).toBe(true)
			t.expect(profile.uiSize).toBe(1.15)
			t.expect(select(2, ask(player, 0.9))).toBe("cooldown")
			t.expect(profile.uiSize).toBe(1.15)
			w.advance(1)
			t.expect(ask(player, 100)).toBe(true)
			t.expect(profile.uiSize).toBe(1.15)
			for _, bad in { "1", {}, 0 / 0, math.huge, false } do
				w.advance(1)
				t.expect(select(2, ask(player, bad))).toBe("bad_request")
			end
			t.expect(profile.uiSize).toBe(1.15)
			w.leave(player)
			w.advance(1)
			t.expect(select(2, ask(player, 1))).toBe("no_profile")
		end)
		t.it("saves the three choices of sound and refuses the rest", function()
			local w, player, _, ask = start()
			local profile = w.Data.get(player)
			for _, mode in { "musicOff", "allOff", "all", "allOff" } do
				t.expect(ask(player, mode)).toBe(true)
				t.expect(select(2, ask(player, "all"))).toBe("cooldown")
				t.expect(profile.soundMode).toBe(mode)
				w.advance(1)
			end
			for _, bad in { "loud", 1, {}, 0 / 0, false } do
				t.expect(select(2, ask(player, bad))).toBe("bad_request")
				w.advance(1)
			end
			t.expect(profile.soundMode).toBe("allOff")
		end)
	end)

	t.describe("UiSize on the client", function()
		local function start()
			local w = Client.new({ width = 1280, height = 662, stubs = {} })
			w.load("State").start()
			w.load("UiSize").start()
			return w, w.load("Ui")
		end
		local function sent(w)
			local out = {}
			for _, call in w.invoked do
				if call[1] == "UiSize" then
					table.insert(out, call[2])
				end
			end
			return out
		end
		local function profile(size)
			local p = Profile.new()
			p.uiSize = size
			return p
		end
		t.it("takes the saved size once, without sending it back", function()
			local w, Ui = start()
			w.fire("Profile", profile(1.15))
			t.expect(Ui.uiSize()).toBe(1.15)
			w.fire("Profile", profile(0.9))
			t.expect(Ui.uiSize()).toBe(1.15)
			w.advance(1)
			t.expect(sent(w)).toEqual({})
		end)
		t.it("sends a choice, and of several quick ones the last", function()
			local w, Ui = start()
			w.fire("Profile", profile(1))
			function w.answer()
				w.wait(0.5)
				return true
			end
			Ui.setUiSize(0.9)
			Ui.setUiSize(1)
			Ui.setUiSize(1.15)
			w.advance(3)
			t.expect(sent(w)).toEqual({ 0.9, 1.15 })
		end)
		t.it("does not take back what the player chose before the profile came", function()
			local w, Ui = start()
			Ui.setUiSize(0.9)
			w.fire("Profile", profile(1.15))
			t.expect(Ui.uiSize()).toBe(0.9)
			w.advance(1)
			t.expect(sent(w)).toEqual({ 0.9 })
		end)
		t.it("sends a choice from before the profile when the profile is there, once and the last one", function()
			local w, Ui = start()
			local there = false
			function w.answer()
				if there then
					return true
				end
				return nil, "no_profile"
			end
			Ui.setUiSize(0.9)
			w.advance(1)
			Ui.setUiSize(1.15)
			w.advance(1)
			there = true
			table.clear(w.invoked)
			w.fire("Profile", profile(1))
			w.advance(1)
			w.fire("Profile", profile(1))
			w.advance(1)
			t.expect(sent(w)).toEqual({ 1.15 })
			t.expect(Ui.uiSize()).toBe(1.15)
		end)
		t.it("lives with a server that does not answer", function()
			local w, Ui = start()
			w.fire("Profile", profile(1))
			local broken = true
			function w.answer()
				return if broken then error("gone") else true
			end
			Ui.setUiSize(0.9)
			w.advance(1)
			broken = false
			Ui.setUiSize(1.15)
			w.advance(1)
			t.expect(sent(w)[#sent(w)]).toBe(1.15)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("The sound on the client", function()
		local function find(root, name)
			for _, gui in root:GetDescendants() do
				if gui.Name == name then
					return gui
				end
			end
			return nil
		end
		local function start()
			local w = Client.new({ width = 1280, height = 662, stubs = {} })
			local s = { w = w }
			for _, name in { "State", "Sounds", "UiSize" } do
				w.load(name).start()
			end
			function s.join(mode)
				local p = Profile.new()
				p.soundMode = mode
				w.fire("Profile", p)
			end
			function s.volumes()
				local service = w.made.SoundGroup.Parent
				return { service:FindFirstChild("Music").Volume, service:FindFirstChild("Effects").Volume }
			end
			-- whether any music has begun
			function s.plays()
				for _, sound in w.made.SoundGroup.Parent:FindFirstChild("PooledSounds"):GetChildren() do
					if string.find(sound.Name, "_music$") then
						return true
					end
				end
				return false
			end
			function s.sent()
				local out = {}
				for _, call in w.invoked do
					if call[1] == "SoundMode" then
						table.insert(out, call[2])
					end
				end
				return out
			end
			return s
		end
		t.it("is what was chosen the last time, before any music, and is marked", function()
			for mode, volumes in { all = { 1, 1 }, musicOff = { 0, 1 }, allOff = { 0, 0 } } do
				local s = start()
				s.w.advance(3)
				t.expect(s.plays()).toBe(false)
				s.join(mode)
				t.expect(s.volumes()).toEqual(volumes)
				local button = find(s.w.playerGui, "Hud_sound")
				t.expect(button:GetAttribute("Crossed")).toBe(mode == "allOff")
				button.Activated:Fire()
				t.expect(find(find(s.w.find("Window_Settings"), "Mode_" .. mode), "Ring").Visible).toBe(true)
				s.w.advance(1)
				t.expect(s.plays()).toBe(true)
				s.join("all") -- a later profile takes nothing back
				t.expect(s.volumes()).toEqual(volumes)
				t.expect(s.sent()).toEqual({})
				t.expect(table.concat(s.w.warnings, "; ") .. table.concat(s.w.errors, "; ")).toBe("")
			end
		end)
		t.it("is sent when the player chooses", function()
			local s = start()
			s.join("all")
			find(s.w.playerGui, "Hud_sound").Activated:Fire()
			find(s.w.find("Window_Settings"), "Mode_musicOff").Activated:Fire()
			t.expect(s.volumes()).toEqual({ 0, 1 })
			t.expect(s.sent()).toEqual({ "musicOff" })
		end)
		t.it("comes with the first profile, stays with the parts that follow, and lasts for the next visit", function()
			local server = Fakes.new()
			server.Data.start()
			local ask
			server.load("src/server/UiSize.luau", { Remotes = { handle = function(name, f)
				ask = if name == "SoundMode" then f else ask
			end } }, {}).start()
			-- a player with their own client, which hears what the server sends and is answered by it
			local function visit()
				local s, heard = start(), #server.sent
				local player = server.join(7)
				function s.w.answer(name, ...)
					return if name == "SoundMode" then ask(player, ...) else true
				end
				function s.pass(seconds)
					server.advance(seconds)
					for i = heard + 1, #server.sent do
						s.w.fire("Profile", server.sent[i].news, server.sent[i].gone)
					end
					heard = #server.sent
					s.w.advance(seconds)
				end
				s.pass(1)
				return s, player, s.w.load("State")
			end

			local s, player, State = visit()
			t.expect(State.get().soundMode).toBe("all")
			t.expect(s.plays()).toBe(true)
			find(s.w.playerGui, "Hud_sound").Activated:Fire()
			find(s.w.find("Window_Settings"), "Mode_musicOff").Activated:Fire()
			s.pass(1)
			t.expect(server.sent[#server.sent].news).toEqual({ soundMode = "musicOff" })
			t.expect(State.get().soundMode).toBe("musicOff")
			server.Data.get(player).coins += 5
			server.Data.changed(player)
			s.pass(1)
			t.expect(server.sent[#server.sent].news.soundMode).toBeNil()
			t.expect(State.get().soundMode).toBe("musicOff")
			t.expect(s.volumes()).toEqual({ 0, 1 })
			server.leave(player)
			server.advance(1)

			s, player, State = visit()
			t.expect(State.get().soundMode).toBe("musicOff")
			t.expect(s.volumes()).toEqual({ 0, 1 })
			t.expect(s.plays()).toBe(true) -- silent, and without the wait for a profile
			t.expect(s.sent()).toEqual({})
		end)
		t.it("has music also when no profile comes", function()
			local s = start()
			s.w.advance(11)
			t.expect(s.plays()).toBe(true)
		end)
	end)
end

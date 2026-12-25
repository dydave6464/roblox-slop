-- The page "Codes" of "Settings" on a fake client.
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

local function open(size)
	size = size or SIZES[1]
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	w.load("State").start()
	w.load("CodesUi").start()
	local Ui = w.load("Ui")
	Ui.addPage("Settings", { id = "sound", title = "Sound", art = "sound", order = 1, show = function() end, hide = function() end })
	w.fire("Profile", Profile.new())
	w.settings = Ui.window("Settings", { title = "Settings", w = 560, h = 420, phone = { w = 480, h = 280 } }) -- as Sounds makes it
	w.settings.setPage("codes")
	w.settings.open()
	w.advance(0.1)
	function w.window()
		return w.find("Window_Settings")
	end
	function w.type(text)
		under(w.window(), "Field").Text = text
	end
	function w.redeem()
		under(w.window(), "Redeem").Activated:Fire()
		w.advance(0.02)
	end
	function w.says()
		return under(w.window(), "Answer").Text
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

return function(t)
	t.describe("Codes", function()
		t.it("sends a code once, without spaces, says what it gave and empties the field", function()
			local w = open()
			w.answer = function()
				w.wait(1)
				return { coins = 8400, auraPoints = 50 }
			end
			w.type("  win gs ")
			w.redeem()
			w.redeem()
			under(w.window(), "Field").FocusLost:Fire(true)
			w.advance(1.1)
			t.expect(w.invoked).toEqual({ { "RedeemCode", "wings" } })
			t.expect(w.says()).toBe("You got 8.4K Coins, 50 Aura points!")
			t.expect(under(w.window(), "Field").Text).toBe("")
			t.expect(under(w.window(), "Redeem"):GetAttribute("UiEnabled")).toBe(true)
			clean(t, w)
		end)
		t.it("asks for nothing without a code", function()
			local w = open()
			w.type("   ")
			w.redeem()
			t.expect(#w.invoked).toBe(0)
			t.expect(w.says()).toBe("Type a code first.")
		end)
		t.it("is sent by Enter, not by a tap elsewhere", function()
			local w = open()
			w.answer = function()
				return nil, "unknown"
			end
			w.type("ABC")
			under(w.window(), "Field").FocusLost:Fire(false)
			t.expect(#w.invoked).toBe(0)
			under(w.window(), "Field").FocusLost:Fire(true)
			t.expect(w.invoked).toEqual({ { "RedeemCode", "ABC" } })
			t.expect(under(w.window(), "Field").Text).toBe("ABC") -- to be corrected
		end)
		t.it("has an answer in words for every refusal, whole on every screen", function()
			for _, size in SIZES do
				local w = open(size)
				local seen = {}
				for _, reason in { "unknown", "used", "over", "too_many", "inventory_full", "no_profile", "other" } do
					w.answer = function()
						return nil, reason
					end
					w.type("ABC")
					w.redeem()
					t.expect(w.says() ~= "" and seen[w.says()] == nil).toBe(true)
					seen[w.says()] = true
					t.expect(cutText(w, w.window())).toEqual({})
				end
				w.answer = function()
					error("lost")
				end
				w.redeem()
				t.expect(w.says()).toBe("Something went wrong. Try again.")
				w.answer = function()
					return { coins = 123e6, auraPoints = 2000, fragments = 5, planetId = "volcanic", wing = { wingType = "advanced_mechanical", mutation = "corrupted", stars = 0 } }
				end
				w.redeem()
				t.expect(cutText(w, w.window())).toEqual({})
				clean(t, w)
			end
		end)
		t.it("stands in the upper half of a phone, where the keyboard does not cover it, and can be touched", function()
			for _, size in SIZES do
				local w = open(size)
				local body = w.box(w.find("Window_Settings", "Root", "Window", "Body"))
				for _, name in { "FieldPlate", "Redeem", "Answer" } do
					local at = w.box(under(w.window(), name))
					t.expect(at.x >= body.x and at.x + at.w <= body.x + body.w and at.y >= body.y and at.y + at.h <= body.y + body.h).toBe(true)
					if name ~= "Answer" then
						t.expect(at.h >= 47.9).toBe(true)
						t.expect(size[1] > 900 or at.y + at.h <= (size[2] + 58) / 2).toBe(true)
					end
				end
				clean(t, w)
			end
		end)
		t.it("leaves in the field what was typed during the wait", function()
			local w = open()
			w.answer = function()
				w.wait(1)
				return { auraPoints = 50 }
			end
			w.type("FIRST")
			w.redeem()
			w.type("SECOND")
			w.advance(1.1)
			t.expect(w.says()).toBe("You got 50 Aura points!")
			t.expect(under(w.window(), "Field").Text).toBe("SECOND")
			clean(t, w)
		end)
		t.it("tells the answer as a message when the window was closed during the wait, and only there", function()
			for _, good in { true, false } do
				local w, told = open(), {}
				w.load("Ui").notify = function(text, kind)
					table.insert(told, { text, kind })
				end
				w.answer = function()
					w.wait(1)
					if good then
						return { auraPoints = 50 }
					end
					return nil, "used"
				end
				w.type("ABC")
				w.redeem()
				w.settings.close()
				w.advance(1.1)
				t.expect(told).toEqual({ if good then { "You got 50 Aura points!", "good" } else { "You have used this code already.", "bad" } })
				w.settings.open()
				t.expect(w.says()).toBe("")
				t.expect(under(w.window(), "Field").Text).toBe(if good then "" else "ABC")
				w.redeem()
				w.advance(1.1)
				t.expect(#told).toBe(1) -- the page is open: it says it itself
				clean(t, w)
			end
		end)
		t.it("forgets the answer, not what was typed, when the page is left", function()
			local w = open()
			w.answer = function()
				return nil, "unknown"
			end
			w.type("ABC")
			w.redeem()
			w.settings.setPage("sound")
			w.settings.setPage("codes")
			t.expect(w.says()).toBe("")
			t.expect(under(w.window(), "Field").Text).toBe("ABC")
			clean(t, w)
		end)
	end)
end

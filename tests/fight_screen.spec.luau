-- The parts of the screen together, on a fake client: what goes in a fight and comes back after it (counters, menu,
-- goal, map, sound, tracker, planet card, event button, banner, title), and what makes room for a trade request.
local Client = require("./helpers/map_client")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")

local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }
local GONE = {
	"Hud_inventory", "Hud_plot", "Hud_store", "Hud_meditate", "Hud_fly", "Hud_map", "Hud_sound", "Hud_event", "Hud_more",
	"aura", "pack", "planet", "Goal", "Pill", "Banner",
}

return function(t)
	t.describe("The screen in a fight", function()
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: everything else goes, and comes back`, function()
				local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
					Sounds = { play = function() end, playAt = function() end, attach = function() end },
					FlightController = { isFlying = function()
						return false
					end },
				} })
				local Ui = w.load("Ui")
				w.load("State").start()
				w.publish("SpaceEvent", "RemoteEvent")
				for _, id in { "inventory", "plot", "store", "meditate", "fly", "sound" } do
					Ui.hudButton(id, id, function() end)
				end
				for _, name in { "Hud", "GoalLine", "Tracker", "StarMap", "EventUi", "DiscoveryTitle" } do
					w.spawn(w.load(name).start)
				end
				local pad = Layout.planets.crystal.pad.pos
				w.stand(pad.x + 60, pad.y, pad.z)
				local profile = Profile.new()
				profile.tracked = "volcanic"
				w.fire("Profile", profile)
				w.advance(1)
				local function names()
					local out = {}
					for _, gui in w.playerGui:GetDescendants() do
						local node, shows = gui, gui:IsA("GuiObject")
						while shows and node.ClassName ~= "PlayerGui" do
							shows = if node.ClassName == "ScreenGui" then node.Enabled ~= false else node.Visible
							node = node.Parent
						end
						if shows then
							out[gui.Name] = true
						end
					end
					return out
				end
				local before = names()
				for _, name in { "Hud_map", "Hud_inventory", "aura", "pack", "planet", "Goal", "Pill" } do
					if not before[name] then
						error(name .. " does not show before the fight")
					end
				end
				w.fire("SpaceEvent", { kind = "meteor", startsAt = 1100, endsAt = 1400, planetId = "crystal" })
				w.advance(0.5)
				t.expect(names().Banner).toBe(true)
				Ui.setState({ fight = true, slots = 3 })
				for _ = 1, 2 do -- at once, and still after a while
					local shown = names()
					for _, name in GONE do
						if shown[name] and not (name == "Pill") then
							error(name .. " shows in the fight")
						end
					end
					t.expect(shown.coins).toBe(true)
					w.advance(1)
				end
				t.expect(names().Pill).toBeNil()
				w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				w.advance(3)
				t.expect(names().Kind).toBeNil()
				Ui.setState({ fight = false, slots = false })
				w.advance(20)
				local after = names()
				for name in before do
					if not after[name] then
						error(name .. " does not come back")
					end
				end
				t.expect(after.Hud_event).toBe(true)
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
			end)
		end
		t.it("a trade request is covered by nothing", function()
			for _, size in SCREENS do
				local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
					Sounds = { play = function() end },
					FlightController = { isFlying = function()
						return false
					end },
				} })
				local Ui = w.load("Ui")
				w.load("State").start()
				for _, name in { "TradeUi", "GoalLine", "Tracker", "DiscoveryTitle" } do
					w.spawn(w.load(name).start)
				end
				w.stand(20000, 500, 20000)
				w.fire("Profile", Profile.new())
				w.load("Tracker").set("crystal")
				w.fire("Discovered", { name = "Hollow Moon", kind = "hidden" })
				Ui.banner({ art = "star", color = "purple", title = "The Nomad", text = "Here." })
				Ui.notify("Sold!")
				w.advance(0.5)
				local function request(phase)
					w.fire("TradeState", {
						phase = phase, incoming = true, partnerName = "Somebody", partnerUserId = 5, requestEndsAt = 1000 + w.now + 20,
						myItems = {}, theirItems = {}, revision = 0,
					})
				end
				request("requested")
				Ui.notify("Another one!")
				w.advance(0.4)
				local toast = w.find("TradeRequest", "Root", "Toast")
				t.expect(toast.Visible).toBe(true)
				local own = w.box(toast)
				-- every other thing that shows and draws something
				local seen = {}
				local function look(gui)
					for _, child in gui:GetChildren() do
						if child.ClassName ~= "ScreenGui" or (child.Enabled ~= false and child.Name ~= "TradeRequest" and child.Name ~= "UiRuler") then
							if not child:IsA("GuiObject") or child.Visible then
								local text = child.ClassName == "TextLabel" and child.Text ~= ""
								if text then
									seen[child.Text] = true
									local box = w.box(child)
									if box.x < own.x + own.w and box.x + box.w > own.x and box.y < own.y + own.h and box.y + box.h > own.y then
										error(`{size[1]}x{size[2]}: "{child.Text}" lies over the request`)
									end
								end
								look(child)
							end
						end
					end
				end
				look(w.playerGui)
				t.expect(seen["Another one!"]).toBe(true)
				t.expect(seen["The Nomad"] or seen["Hollow Moon"]).toBeNil()
				w.fire("TradeState", { phase = "cancelled" })
				w.advance(3)
				seen = {}
				own = { x = -1, y = -1, w = 0, h = 0 }
				look(w.playerGui)
				t.expect(seen["The Nomad"]).toBe(true) -- with the rest of their time
				t.expect(seen["Hollow Moon"]).toBe(true)
				t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
			end
		end)
		t.it("on a narrow phone the tracker gives its place to a banner", function()
			local w = Client.new({ width = 640, height = 302, touch = true })
			local Ui = w.load("Ui")
			w.load("State").start()
			w.load("Tracker").start()
			w.stand(20000, 500, 20000)
			w.fire("Profile", Profile.new())
			w.load("Tracker").set("crystal")
			w.advance(0.5)
			local pill = w.find("Tracker", "Root", "Tracker", "Pill")
			t.expect(pill.Visible).toBe(true)
			Ui.banner({ art = "star", color = "purple", title = "The Nomad", text = "Here." })
			w.advance(0.5)
			t.expect(pill.Visible).toBe(false)
			w.advance(7)
			t.expect(pill.Visible).toBe(true)
		end)
	end)
end

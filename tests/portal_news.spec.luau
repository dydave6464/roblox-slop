-- The news about portals (src/client/PortalNews.luau), on a fake client.
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Profile = require("../src/shared/Profile")

local SCREENS = { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 } }

-- a gui of the window: by its name, or a label by a part of its text
local function find(w, name, text)
	local window = w.find("Window_PortalNews")
	for _, gui in if window then window:GetDescendants() else {} do
		if gui.Name == name and (not text or string.find(gui.Text, text, 1, true)) then
			return gui
		end
	end
	return nil
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

return function(t)
	t.describe("The news about portals", function()
		local function join(size, away, change)
			local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
			w.load("State").start()
			w.load("Hud").start()
			w.load("PortalNews").start()
			w.profile = Profile.reconcile({ version = 1, unlocked = { volcanic = true } }, 1000)
			if change then
				change(w.profile)
			end
			w.fire("Profile", w.profile)
			w.advance(1)
			if away then
				w.fire("AwayPay", 5000, 90)
			end
			w.advance(4)
			return w
		end
		local function shows(w)
			local gui = w.find("Window_PortalNews")
			return gui ~= nil and gui.Enabled
		end
		local function seen(w)
			local n = 0
			for _, post in w.posted do
				n += if post[1] == "PortalNewsSeen" then 1 else 0
			end
			return n
		end
		for _, size in SCREENS do
			t.it(`{size[1]}x{size[2]}: says why and where, whole, once`, function()
				local w = join(size, false, function(p)
					p.unlocked = {}
					for id in Catalog.planets do -- as many lines as there can be
						p.unlocked[id] = true
					end
				end)
				t.expect(shows(w)).toBe(true)
				t.expect(seen(w)).toBe(1)
				local label, body = find(w, "News", "Volcanic Planet: 3 min south-west"), find(w, "Body")
				local s = w.load("Ui").view().scale
				t.expect(label.TextSize >= size[4]).toBe(true)
				local box = w.box(label)
				local bounds = w.load("Ui").textBounds(label.Text, "body", label.TextSize, box.w / s)
				t.expect(bounds.Y * s <= box.h + 1).toBe(true)
				local all, planet, button = w.box(body), w.box(find(w, "Planet")), w.box(find(w, "GotIt"))
				for _, part in { box, planet, button } do
					t.expect(part.x >= all.x and part.x + part.w <= all.x + all.w and part.y >= all.y and part.y + part.h <= all.y + all.h).toBe(true)
				end
				t.expect(planet.x + planet.w <= box.x).toBe(true)
				t.expect(box.y + box.h <= button.y and button.h >= 48).toBe(true)
				t.expect(w.box(find(w, "Window")).h <= size[2]).toBe(true)
				find(w, "GotIt").Activated:Fire()
				w.profile.portalNews = nil
				w.fire("Profile", w.profile)
				w.advance(5)
				t.expect(shows(w)).toBe(false)
				clean(t, w)
			end)
		end
		t.it("waits behind the pay for the time away, and comes back when another window replaced it", function()
			local w = join({ 1089, 602 }, true)
			t.expect(shows(w)).toBe(false)
			t.expect(seen(w)).toBe(0)
			local Ui = w.load("Ui")
			Ui.closeAll()
			w.advance(1)
			t.expect(shows(w)).toBe(true)
			w.fire("AwayPay", 5000, 90)
			w.advance(1)
			t.expect(shows(w)).toBe(false)
			Ui.closeAll()
			w.advance(1)
			t.expect(shows(w)).toBe(true)
			clean(t, w)
		end)
		t.it("waits for the answer to a trade request", function()
			local w = join({ 1089, 602 }, true) -- the pay holds it back until the request is there
			w.load("Toasts").setRequest(true)
			w.load("Ui").closeAll()
			w.advance(3)
			t.expect(shows(w)).toBe(false)
			t.expect(seen(w)).toBe(0)
			w.load("Toasts").setRequest(false)
			w.advance(1)
			t.expect(shows(w)).toBe(true)
			clean(t, w)
		end)
		t.it("stays away from everybody else", function()
			t.expect(shows(join({ 1089, 602 }, false, function(p)
				p.portalNews = nil
			end))).toBe(false)
			t.expect(shows(join({ 1089, 602 }, false, function(p)
				p.places.crystal, p.places.volcanic = true, true
			end))).toBe(false)
		end)
	end)
end

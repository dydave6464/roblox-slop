-- The star map and the tracker, on a fake client.
local fs = require("@lune/fs")

local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Profile = require("../src/shared/Profile")

local function profileWith(places)
	local p = Profile.new()
	p.tracked = nil
	for _, id in places or {} do
		p.places[id] = true
	end
	return p
end

local function start(options, profile)
	local w = Client.new(options or {})
	w.map, w.tracker = w.load("StarMap"), w.load("Tracker")
	w.load("State").start()
	w.tracker.start()
	w.map.start()
	w.profile = profile or profileWith({ "crystal", "volcanic" })
	w.fire("Profile", w.profile)
	function w.content()
		return w.find("Window_StarMap", "Root", "Window", "Body")
	end
	-- something on the night plate: Sky, Tap
	function w.onMap(name)
		return w.content():FindFirstChild("Map"):FindFirstChild("Face"):FindFirstChild(name)
	end
	function w.texts()
		local out = {}
		for _, gui in w.content():GetDescendants() do
			if gui.Text ~= "" then
				table.insert(out, gui.Text)
			end
		end
		return table.concat(out, "\n")
	end
	function w.shows(text)
		return string.find(w.texts(), text, 1, true) ~= nil
	end
	function w.press(text)
		for _, gui in w.content():GetDescendants() do
			if gui.ClassName == "TextButton" and gui.Text == text then
				gui.Activated:Fire()
				return
			end
		end
		error("no button " .. text)
	end
	-- a tap where the map draws this point of the world, `off` design pixels beside it
	function w.tapAt(point, off)
		local s = w.load("Ui").view().scale
		local sky = w.box(w.onMap("Sky"))
		local look = MapView.LOOKS[if w.load("Ui").view().kind == "phone" then "phone" else "desktop"]
		local cx, cy, r = MapView.frame(math.floor(sky.w / s + 0.01), math.floor(sky.h / s + 0.01), look)
		local at = MapView.point(point)
		w.onMap("Tap").Activated:Fire({ Position = { X = sky.x + (cx + at.x * r + (off or 0)) * s, Y = sky.y + (cy + at.y * r) * s } })
	end
	function w.tapPlace(id, off)
		w.tapAt(Layout.places[id].center, off)
	end
	-- the uppermost card of the list with this title (the price of a planet has its name too)
	function w.card(title)
		local first = nil
		for _, gui in w.content():FindFirstChild("List"):GetChildren() do
			local plate = gui:FindFirstChild("Plate")
			if plate and plate:FindFirstChild("Face"):FindFirstChild("Title").Text == title then
				if not first or gui.LayoutOrder < first.LayoutOrder then
					first = gui
				end
			end
		end
		return first
	end
	-- the sign of the tracker while it shows, else nil
	function w.sign()
		local holder = w.find("Tracker", "Root", "Tracker")
		local pill = holder and holder.Visible and holder:FindFirstChild("Pill")
		return if pill and pill.Visible then pill:FindFirstChild("Words"):FindFirstChild("Face") else nil
	end
	function w.calls(name)
		local out = {}
		for _, call in w.invoked do
			if call[1] == name then
				table.insert(out, call[2] or "none")
			end
		end
		return out
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

local METEOR = { kind = "meteor", startsAt = 1000, endsAt = 1160, planetId = "crystal" }
local NOMAD = { kind = "nomad", startsAt = 1000, endsAt = 1200, pos = { x = 3000, y = 500, z = 900 } }

return function(t)
	t.describe("StarMap tracking", function()
		t.it("sends the latest wish, also when the server says wait", function()
			local w = start()
			local first = true
			w.answer = function()
				w.wait(0.2)
				if first then
					first = false
					return nil, "cooldown"
				end
				return true
			end
			w.map.toggle()
			w.tapPlace("crystal")
			w.tapPlace("volcanic")
			w.advance(2)
			local calls = w.calls("TrackPlace")
			t.expect(calls[1]).toBe("crystal")
			t.expect(calls[#calls]).toBe("volcanic")
			t.expect(#calls <= 3).toBe(true)
			t.expect(w.shows("Tracked. Planet") or w.shows("Tracked. 3:00")).toBe(true)
			clean(t, w)
		end)
		t.it("asks once more when the wish changed during the answer", function()
			local w = start()
			w.answer = function()
				w.wait(0.2)
				return true
			end
			w.map.toggle()
			w.tapPlace("crystal")
			w.tapPlace("crystal")
			w.advance(1)
			t.expect(w.calls("TrackPlace")).toEqual({ "crystal", "none" })
		end)
		t.it("goes back to the server's place when it refuses", function()
			local w = start()
			w.answer = function()
				return nil, "unknown"
			end
			w.map.toggle()
			w.tapPlace("crystal")
			w.advance(1)
			t.expect(#w.calls("TrackPlace")).toBe(1)
			t.expect(w.shows("Tracked")).toBe(false)
		end)
		t.it("cannot be chosen with a gamepad, which has no point to give", function()
			local w = start()
			w.map.toggle()
			t.expect(w.onMap("Tap").Selectable).toBe(false)
		end)
	end)

	t.describe("StarMap price", function()
		t.it("spends on the second tap only", function()
			local w = start()
			w.profile.coins = 40e9
			w.map.toggle()
			w.press("Unlock")
			w.press("Pay 11B") -- a double tap
			t.expect(#w.calls("UnlockFromMap")).toBe(0)
			w.advance(1)
			w.press("Pay 11B")
			t.expect(w.calls("UnlockFromMap")).toEqual({ "volcanic" })
			clean(t, w)
		end)
		t.it("forgets the first tap after a while and when the map closes", function()
			local w = start()
			w.profile.coins = 40e9
			w.map.toggle()
			w.press("Unlock")
			w.advance(MapView.CONFIRM_SECONDS + 0.1)
			w.press("Unlock")
			w.map.toggle()
			w.map.toggle()
			w.press("Unlock")
			t.expect(#w.calls("UnlockFromMap")).toBe(0)
		end)
		t.it("says what is missing", function()
			local w = start()
			w.profile.coins = 120e6
			w.map.toggle()
			w.press("Need 10.9B")
			t.expect(#w.calls("UnlockFromMap")).toBe(0)
		end)
	end)

	t.describe("StarMap reveals and events", function()
		t.it("shows a revealed direction, open or not", function()
			local w = start()
			w.fire("MapReveal", { "long_silence" })
			w.map.toggle()
			t.expect(w.shows("Direction known")).toBe(true)
			w.fire("MapReveal", "broken")
			t.expect(w.shows("Direction known")).toBe(true)
			clean(t, w)
		end)
		t.it("has a picture for every reward", function()
			local list = string.match(fs.readFile("src/client/StarMap.luau"), "local REWARD_ICONS = (%b{})")
			local steps = 0
			for slot in string.gmatch(list, '"([%w_]+)"') do
				steps += 1
				t.expect(if Assets.icons[slot] then slot else "missing " .. slot).toBe(slot)
			end
			t.expect(steps).toBe(6)
		end)
		t.it("names the trail that was claimed, not another one", function()
			for _, case in { { 20, "spores", "Spore" }, { 24, "starfall", "Starfall" } } do
				local profile = profileWith(Layout.placeOrder)
				for _, id in Layout.spotIds do
					profile.discovered[id] = true
				end
				for step = 4, case[1] - 4, 4 do
					profile.mapRewards[tostring(step)] = true
				end
				local w = start(nil, profile)
				w.answer = function()
					return { trail = case[2] }
				end
				w.map.toggle()
				w.press("Claim")
				w.advance(0.1)
				t.expect(w.calls("ClaimMapReward")).toEqual({ case[1] })
				local said = {}
				for _, gui in w.find("Toasts", "Holder"):GetDescendants() do
					table.insert(said, gui.Text or "")
				end
				t.expect(string.find(table.concat(said, "\n"), `Your wings now leave the {case[3]} trail.`, 1, true) ~= nil).toBe(true)
				clean(t, w)
			end
		end)
		t.it("works without the events of space", function()
			local w = start()
			w.map.toggle()
			w.advance(1)
			clean(t, w)
		end)
		t.it("shows an event, counts down and drops it at its end", function()
			local w = start()
			w.publish("SpaceEvent", "RemoteEvent")
			w.fire("SpaceEvent", NOMAD)
			w.map.toggle()
			t.expect(w.shows("The Nomad")).toBe(true)
			w.advance(1)
			t.expect(w.shows("1:39 left")).toBe(true)
			w.advance(101)
			t.expect(w.shows("The Nomad")).toBe(false)
			clean(t, w)
		end)
		t.it("leaves the received table as it was, others may hold it", function()
			local w = start()
			local pos = require("@lune/roblox").Vector3.new(3000, 500, 900)
			local sent = { kind = "nomad", startsAt = 1000, endsAt = 1200, pos = pos }
			w.publish("SpaceEvent", "RemoteEvent")
			w.fire("SpaceEvent", sent)
			w.map.toggle()
			t.expect(w.shows("The Nomad")).toBe(true)
			t.expect(sent.pos).toBe(pos)
		end)
		t.it("asks for an event that began before the player joined", function()
			local w = start()
			w.answer = function(name)
				return if name == "GetSpaceEvent" then METEOR else true
			end
			w.publish("SpaceEvent", "RemoteEvent")
			w.publish("GetSpaceEvent", "RemoteFunction")
			w.map.toggle()
			t.expect(w.shows("Meteor Shower")).toBe(true)
			t.expect(#w.calls("GetSpaceEvent")).toBe(1)
			clean(t, w)
		end)
		t.it("asks also when the question exists before the event", function()
			local w = start()
			w.answer = function()
				return METEOR
			end
			w.publish("GetSpaceEvent", "RemoteFunction")
			t.expect(#w.calls("GetSpaceEvent")).toBe(0)
			w.publish("SpaceEvent", "RemoteEvent")
			w.map.toggle()
			t.expect(w.shows("Meteor Shower")).toBe(true)
		end)
		t.it("believes live news more than a late answer", function()
			for _, news in { NOMAD, "over" } do
				local w = start()
				w.answer = function()
					w.wait(0.5)
					return METEOR
				end
				w.publish("SpaceEvent", "RemoteEvent")
				w.publish("GetSpaceEvent", "RemoteFunction")
				w.fire("SpaceEvent", if news == "over" then nil else news)
				w.advance(1)
				w.map.toggle()
				t.expect(w.shows("Meteor Shower")).toBe(false)
				t.expect(w.shows("The Nomad")).toBe(news == NOMAD)
				clean(t, w)
			end
		end)
	end)

	t.describe("Tracking the Nomad", function()
		local function withNomad(saved)
			local p = profileWith({ "crystal", "volcanic" })
			p.tracked = saved
			local w = start(nil, p)
			w.publish("SpaceEvent", "RemoteEvent")
			w.fire("SpaceEvent", NOMAD)
			w.map.toggle()
			function w.tapNomad()
				w.tapAt(NOMAD.pos)
			end
			-- the name on the tracker, or nil while it is hidden
			function w.leads()
				w.advance(1)
				local sign = w.sign()
				return if sign then sign:FindFirstChild("PlaceName").Text else nil
			end
			return w
		end
		t.it("leads to it from the map or the list, and stops at the second tap", function()
			local w = withNomad()
			w.tapNomad()
			w.advance(1)
			t.expect(w.shows("Tracked. Follow the arrow")).toBe(true)
			w.tapNomad() -- the map is not drawn anew in between: the tap must still find it
			w.advance(1)
			t.expect(w.shows("Tracked")).toBe(false)
			for _, gui in w.card("The Nomad"):GetDescendants() do
				if gui.ClassName == "TextButton" and gui.Text == "Track" then
					gui.Activated:Fire()
					break
				end
			end
			w.map.toggle()
			t.expect(w.leads()).toBe("The Nomad")
			clean(t, w)
		end)
		t.it("asks the server for no place it does not know, and takes the arrow of a place away", function()
			local w = withNomad("volcanic")
			w.tapNomad()
			w.advance(1)
			t.expect(w.calls("TrackPlace")).toEqual({ "none" })
			w.profile.tracked = nil
			w.fire("Profile", w.profile)
			w.map.toggle()
			t.expect(w.leads()).toBe("The Nomad")
			-- another place takes over
			w.map.toggle()
			w.tapPlace("crystal")
			w.map.toggle()
			t.expect(w.leads()).toBe("Crystal Planet")
			clean(t, w)
		end)
		t.it("ends when the ship leaves, with the map open or shut", function()
			for _, open in { true, false } do
				local w = withNomad()
				w.tapNomad()
				if not open then
					w.map.toggle()
					t.expect(w.leads()).toBe("The Nomad")
				end
				w.fire("SpaceEvent", nil)
				if open then
					t.expect(w.shows("The Nomad")).toBe(false)
					w.map.toggle()
				end
				t.expect(w.leads()).toBeNil()
				-- the next visit does not begin tracked
				w.fire("SpaceEvent", { kind = "nomad", startsAt = 2000, endsAt = 2300, pos = { x = 0, y = 500, z = 3000 } })
				t.expect(w.leads()).toBeNil()
				clean(t, w)
			end
		end)
		t.it("survives the same news twice, and a meteor shower cannot be tracked", function()
			local w = withNomad()
			w.tapNomad()
			w.fire("SpaceEvent", table.clone(NOMAD))
			w.map.toggle()
			t.expect(w.leads()).toBe("The Nomad")
			w.fire("SpaceEvent", METEOR)
			t.expect(w.leads()).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("StarMap closed", function()
		t.it("leaves nothing behind", function()
			local w = start()
			w.map.toggle()
			w.advance(1)
			w.map.toggle()
			w.advance(1)
			for _, gui in w.content():GetChildren() do
				t.expect(gui:IsA("UIComponent")).toBe(true)
			end
			clean(t, w)
		end)
	end)

	t.describe("The map on every screen", function()
		local function found()
			local p = profileWith(Layout.placeOrder)
			p.discovered.crystal_lab, p.discovered.volcanic_lab = true, true
			p.coins, p.tracked = 120e6, "volcanic"
			return p
		end
		t.it("hits the same place at every scale, and none far from all", function()
			for _, screen in { { 1024, 542, false, 0.9 }, { 1280, 662, false, 1 }, { 1920, 1022, false, 1.5 }, { 800, 302, true, 1 }, { 960, 374, true, 1.2 } } do
				local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
				t.expect(math.abs(w.load("Ui").view().scale - screen[4]) < 1e-6).toBe(true)
				w.map.toggle()
				w.tapPlace("crystal", 12)
				w.advance(1)
				t.expect(w.calls("TrackPlace")).toEqual({ "crystal" })
				w.tapAt({ x = 12000, y = 500, z = 12000 })
				w.advance(1)
				t.expect(#w.calls("TrackPlace")).toBe(1)
				clean(t, w)
			end
		end)
		for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: all in its place, large enough to read and to touch`, function()
				local w = start({ width = screen[1], height = screen[2], touch = screen[3] }, found())
				w.publish("SpaceEvent", "RemoteEvent")
				w.fire("SpaceEvent", NOMAD)
				w.map.toggle()
				w.advance(1)
				local body, sky, list = w.box(w.content()), w.box(w.onMap("Sky")), w.box(w.content():FindFirstChild("List"))
				t.expect(sky.x >= body.x and sky.y >= body.y and sky.y + sky.h <= body.y + body.h).toBe(true)
				t.expect(sky.x + sky.w <= list.x + 0.01 and list.x + list.w <= body.x + body.w + 0.01 and list.y + list.h <= body.y + body.h).toBe(true)
				local least = if w.load("Ui").view().kind == "phone" then 16 else 18
				for _, gui in w.find("Window_StarMap"):GetDescendants() do
					if gui.ClassName == "TextLabel" and gui.Text ~= "" and gui.TextSize < least then
						error(`{gui.Text}: {gui.TextSize}`, 0)
					elseif gui.ClassName == "TextButton" then
						local at = w.box(gui)
						t.expect(math.min(at.w, at.h) >= 48).toBe(true)
					end
				end
				for _, gui in w.onMap("Sky"):GetChildren() do
					if gui.Name == "Label" or gui.Name == "Ball" then
						local at = w.box(gui)
						t.expect(at.x >= sky.x - 0.6 and at.y >= sky.y - 0.6 and at.x + at.w <= sky.x + sky.w + 0.6 and at.y + at.h <= sky.y + sky.h + 0.6).toBe(true)
					end
				end
				-- inside a card nothing is over something else, and nothing sticks out
				for _, card in w.content():FindFirstChild("List"):GetChildren() do
					local plate = card:FindFirstChild("Plate")
					if plate then
						local face, boxes = plate:FindFirstChild("Face"), {}
						local outer = w.box(face)
						for _, gui in face:GetChildren() do
							if table.find({ "Title", "Detail", "Button", "Bar", "Ball", "Art" }, gui.Name) then
								local at = w.box(gui)
								if at.x < outer.x or at.x + at.w > outer.x + outer.w + 0.01 or at.y < outer.y or at.y + at.h > outer.y + outer.h + 0.01 then
									error(`{face:FindFirstChild("Title").Text}: {gui.Name} sticks out`, 0)
								end
								for _, other in boxes do
									if at.x < other.x + other.w and other.x < at.x + at.w and at.y < other.y + other.h and other.y < at.y + at.h then
										error(`{face:FindFirstChild("Title").Text}: {gui.Name} is over {other.name}`, 0)
									end
								end
								at.name = gui.Name
								table.insert(boxes, at)
							end
						end
					end
				end
				clean(t, w)
			end)
		end
		t.it("shows on a phone the card and the price of the tapped place first", function()
			local w = start({ width = 800, height = 302, touch = true }, found())
			w.map.toggle()
			w.tapPlace("volcanic") -- it was tracked
			w.advance(1)
			t.expect(w.card("Volcanic Planet").LayoutOrder).toBe(1)
			t.expect(w.shows("Need " .. Format.missing(Catalog.planets.volcanic.unlockCost - w.profile.coins))).toBe(true)
			w.tapPlace("hollow_moon")
			w.advance(1)
			t.expect(w.card("Hollow Moon").LayoutOrder).toBe(1)
		end)
		t.it("is drawn again when the screen changes, and stays open", function()
			local w = start({ width = 800, height = 302, touch = true })
			w.map.toggle()
			w.resize(1280, 662)
			t.expect(w.map.isOpen()).toBe(true)
			t.expect(w.box(w.content():FindFirstChild("List")).w).toBe(380)
			w.map.toggle()
			w.resize(800, 302)
			t.expect(w.content():FindFirstChild("List")).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("The land of a wide planet", function()
		local P = Layout.planets.crystal
		local region = P.regions[1]
		local function there(pos, options)
			local w = start(options)
			w.stand(pos.x, pos.y + 3, pos.z)
			w.map.toggle()
			w.advance(1)
			function w.tapLand(at)
				local s = w.load("Ui").view().scale
				local sky = w.box(w.onMap("Sky"))
				local look = MapView.LOOKS[if w.load("Ui").view().kind == "phone" then "phone" else "desktop"]
				local cx, cy, r = MapView.frame(math.floor(sky.w / s + 0.01), math.floor(sky.h / s + 0.01), look)
				local p = MapView.landPoint("crystal", at)
				w.onMap("Tap").Activated:Fire({ Position = { X = sky.x + (cx + p.x * r) * s, Y = sky.y + (cy + p.y * r) * s } })
				w.advance(1)
			end
			function w.count(name)
				local n = 0
				for _, gui in w.onMap("Sky"):GetChildren() do
					n += if gui.Name == name then 1 else 0
				end
				return n
			end
			return w
		end
		t.it("comes first out in a region, and the button leads to space and back", function()
			local w = there(region.middle)
			t.expect(w.count("Region")).toBe(#P.regions)
			t.expect(w.count("Merchant")).toBe(1)
			t.expect(w.count("Ball")).toBe(0)
			w.press("Space")
			t.expect(w.count("Region")).toBe(0)
			t.expect(w.count("Ball") > 0).toBe(true)
			w.press("This planet")
			t.expect(w.count("Region")).toBe(#P.regions)
			clean(t, w)
		end)
		t.it("is offered in the heartland, and nowhere in space", function()
			local w = there(P.center)
			t.expect(w.count("Region")).toBe(0)
			t.expect(w.onMap("Land").Visible).toBe(true)
			w.press("This planet")
			t.expect(w.count("Region")).toBe(#P.regions)
			clean(t, w)
			w = there(Layout.station.center)
			t.expect(w.onMap("Land").Visible).toBe(false)
			t.expect(w.count("Ball") > 0).toBe(true)
			clean(t, w)
		end)
		t.it("names a region only once it is found", function()
			local w = there(region.middle)
			t.expect(w.shows(region.name)).toBe(false)
			w.profile.regions = { [region.key] = true }
			w.fire("Profile", w.profile)
			w.advance(1)
			t.expect(w.shows(region.name)).toBe(true)
			clean(t, w)
		end)
		t.it("leads to a tapped region and to the merchant without naming it to the server, until the second tap", function()
			local w = there(P.regions[3].middle)
			w.tapLand(region.middle)
			w.map.toggle()
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("???")
			t.expect(w.calls("TrackPlace")).toEqual({ "none" }) -- as with the Nomad: for the server nothing is tracked
			w.map.toggle()
			w.fire("Profile", w.profile) -- news from the server leaves it
			w.tapLand(P.merchant.pos)
			w.map.toggle()
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Merchant")
			w.map.toggle()
			w.tapLand(P.merchant.pos)
			w.map.toggle()
			w.advance(1)
			local sign = w.sign()
			t.expect(sign ~= nil and sign.Visible and sign:FindFirstChild("PlaceName").Text == "Merchant").toBe(false)
			clean(t, w)
		end)
		for _, screen in { { 1280, 662, false }, { 800, 302, true }, { 640, 302, true } } do
			t.it(`{screen[1]}x{screen[2] + 58}: is large enough to read, with its button clear of all regions`, function()
				local w = there(region.middle, { width = screen[1], height = screen[2], touch = screen[3] })
				local least = if w.load("Ui").view().kind == "phone" then 16 else 18
				local button = w.box(w.onMap("Land"))
				t.expect(math.min(button.w, button.h) >= 48).toBe(true)
				for _, gui in w.onMap("Sky"):GetChildren() do
					if gui.ClassName == "TextLabel" and gui.Text ~= "" then
						t.expect(gui.TextSize >= least).toBe(true)
					elseif gui.Name == "Region" then
						local at = w.box(gui)
						local x, y = at.x + at.w / 2, at.y + at.h / 2
						t.expect(x < button.x or x > button.x + button.w or y < button.y or y > button.y + button.h).toBe(true)
					end
				end
				clean(t, w)
			end)
		end
	end)

	t.describe("Tracker", function()
		local function tracking(options)
			local p = profileWith({ "crystal", "volcanic" })
			p.tracked = "crystal"
			local w = start(options, p)
			w.advance(1)
			return w, p
		end
		t.it("shows the place, hides near it and behind a window, and takes no input", function()
			local w, p = tracking()
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Crystal Planet")
			t.expect(w.sign():FindFirstChild("Time").Text ~= "").toBe(true)
			for _, gui in w.find("Tracker"):GetDescendants() do
				t.expect(gui.ClassName).toBe(if gui.ClassName == "TextButton" then "no button" else gui.ClassName)
				t.expect(gui.Active == true).toBe(false)
			end
			w.map.toggle()
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			w.map.toggle()
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			w.stand(Layout.planets.crystal.pad.pos.x, 500, 0)
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			w.stand(0, 500, 0)
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			p.tracked = nil
			w.fire("Profile", p)
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			clean(t, w)
		end)
		t.it("leads where First Flight says while the player follows nothing, down to a few steps", function()
			local w, p = tracking()
			local merchant = { pos = { x = 0, y = 500, z = -1000 }, name = "Merchant", near = 14 }
			t.expect(w.tracker.isFree()).toBe(false)
			w.tracker.guide(merchant)
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Crystal Planet")
			p.tracked = nil
			w.fire("Profile", p)
			w.advance(1)
			t.expect(w.tracker.isFree()).toBe(true)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Merchant")
			w.stand(0, 500, -980)
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			w.stand(0, 500, -990)
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			w.stand(0, 500, 0)
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			w.tracker.guide(nil)
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			clean(t, w)
		end)
		t.it("leads where a region's compass says only when nothing else leads", function()
			local w, p = tracking()
			local pad = { pos = { x = 0, y = 500, z = -900 }, name = "Landing pad", near = 30 }
			w.tracker.help(pad)
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Crystal Planet")
			p.tracked = nil
			w.fire("Profile", p)
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Landing pad")
			t.expect(w.tracker.isFree()).toBe(true)
			w.tracker.guide({ pos = { x = 0, y = 500, z = -1000 }, name = "Merchant", near = 14 })
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Merchant")
			w.tracker.guide(nil)
			w.tracker.help(nil)
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			clean(t, w)
		end)
		t.it("stands in its box on every screen, only the arrow turns, and a fight hides it", function()
			for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
				local w = tracking({ width = screen[1], height = screen[2], touch = screen[3] })
				local Ui = w.load("Ui")
				local function arrow()
					return w.find("Tracker", "Root", "Tracker", "Pill"):FindFirstChild("Gold"):FindFirstChild("Face"):FindFirstChild("Arrow")
				end
				local before, turn = w.box(w.sign()), arrow().Rotation
				local at, s = Ui.box("tracker"), Ui.view().scale
				t.expect(math.abs(before.x - at.x * s) < 1 and math.abs(before.y - at.y * s) < 1 and math.abs(before.w - at.w * s) < 1).toBe(true)
				for _, name in { "PlaceName", "Time" } do
					local label = w.box(w.sign():FindFirstChild(name))
					t.expect(label.x >= before.x and label.x + label.w <= before.x + before.w and label.y >= before.y and label.y + label.h <= before.y + before.h).toBe(true)
				end
				w.camera.CFrame = require("@lune/roblox").CFrame.Angles(0, math.rad(90), 0)
				w.advance(0.2)
				t.expect(w.box(w.sign())).toEqual(before)
				t.expect(arrow().Rotation ~= turn).toBe(true)
				Ui.setState({ fight = true })
				w.advance(0.5)
				t.expect(w.sign()).toBeNil()
				Ui.setState({ fight = false })
				w.advance(0.5)
				t.expect(w.sign() ~= nil).toBe(true)
				clean(t, w)
			end
		end)
		t.it("names the planet of a hidden spot, and follows another screen", function()
			local p = profileWith({ "crystal", "volcanic" })
			p.discovered.volcanic_lab, p.tracked = true, "volcanic_lab"
			local w = start(nil, p)
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Laboratory")
			t.expect(w.sign():FindFirstChild("Planet").Text).toBe("Volcanic")
			w.resize(640, 302)
			w.advance(1)
			t.expect(w.sign():FindFirstChild("PlaceName").Text).toBe("Laboratory")
			t.expect(w.sign():FindFirstChild("Planet").Text).toBe("Volcanic")
			clean(t, w)
		end)
		t.it("has the full name after a fight in which it was built, and when its size comes late", function()
			for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
				for _, place in { { "crystal", "Crystal Planet" }, { "hollow_moon", "Hollow Moon" } } do
					local w = Client.new({ width = screen[1], height = screen[2], touch = screen[3] })
					local Ui = w.load("Ui")
					Ui.setState({ fight = true })
					w.load("State").start()
					w.load("Tracker").start()
					w.load("StarMap").start()
					local p = profileWith(Layout.placeOrder)
					p.tracked = place[1]
					w.fire("Profile", p)
					w.advance(1)
					local face = w.find("Tracker", "Root", "Tracker", "Pill", "Words", "Face")
					t.expect(face ~= nil).toBe(true) -- built, not shown
					Ui.setState({ fight = false })
					w.advance(1) -- no new profile
					t.expect(w.find("Tracker", "Root", "Tracker").Visible).toBe(true)
					t.expect(face:FindFirstChild("PlaceName").Text).toBe(place[2])
					t.expect(Ui.textBounds(place[2], "display", face:FindFirstChild("PlaceName").TextSize).X <= Ui.sizeOf(face:FindFirstChild("PlaceName")).X).toBe(true)
					clean(t, w)
				end
			end
		end)
		t.it("cuts no word, for every place on every screen, near and far, and tells all places apart", function()
			for _, screen in { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } } do
				local p = profileWith(Layout.placeOrder)
				for _, id in Layout.spotIds do
					p.discovered[id] = true
				end
				local w = start({ width = screen[1], height = screen[2], touch = screen[3] }, p)
				local Ui = w.load("Ui")
				local ids = table.clone(Layout.placeOrder)
				table.move(Layout.spotIds, 1, #Layout.spotIds, #ids + 1, ids)
				for _, away in { 1, 9 } do -- times as "1:20" and as "12:00"
					local seen = {}
					for _, id in ids do
						w.stand(0, 500 + 20000 * (away - 1), 0)
						p.tracked = id
						w.fire("Profile", p)
						w.advance(1)
						local sign = w.sign()
						for _, name in { "PlaceName", "Time", "Planet" } do
							local label = sign:FindFirstChild(name)
							local wide = Ui.textBounds(label.Text, "display", label.TextSize).X
							if wide > Ui.sizeOf(label).X then
								error(`{screen[1]} {id}: "{label.Text}" is {wide} wide, its room {Ui.sizeOf(label).X}`, 0)
							end
						end
						t.expect(sign:FindFirstChild("PlaceName").Text ~= "").toBe(true)
						local words = sign:FindFirstChild("PlaceName").Text .. "|" .. sign:FindFirstChild("Planet").Text
						t.expect(seen[words]).toBeNil()
						seen[words] = true
					end
				end
				clean(t, w)
			end
		end)
	end)

	t.describe("Tracker and the title", function()
		t.it("makes room for the title of a found place", function()
			local p = profileWith({ "crystal", "volcanic" })
			p.tracked = "volcanic"
			local showing = false
			local w = start({ stubs = {
				Sounds = { play = function() end },
				DiscoveryTitle = { isShowing = function() return showing end },
			} }, p)
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			showing = true
			w.advance(1)
			t.expect(w.sign()).toBeNil()
			showing = false
			w.advance(1)
			t.expect(w.sign() ~= nil).toBe(true)
			clean(t, w)
		end)
	end)
end

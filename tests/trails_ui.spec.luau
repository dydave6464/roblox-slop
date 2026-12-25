-- The wing trails in "My Wings": which there are (shared TrailList), and the tiles that wear them.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Ascension = require("../src/shared/Ascension")
local Book = require("../src/shared/Book")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Profile = require("../src/shared/Profile")
local TrailList = require("../src/shared/TrailList")
local UiTheme = require("../src/shared/UiTheme")

local SOURCE = fs.readFile("src/shared/TrailList.luau")
local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }

local function owning(...)
	local p = Profile.new()
	for _, id in { ... } do
		p.trails[id] = true
	end
	return p
end

-- "stardust Stardust", "aurora Aurora: Find 16 places", ...
local function said(entries)
	local out = {}
	for _, entry in entries do
		table.insert(out, `{entry.id} {entry.name}{if entry.worn then " worn" else ""}{if entry.where then ": " .. entry.where else ""}`)
	end
	return out
end

-- options: size, setting (the size of the interface), before and profile (change it before and after joining)
local function open(options)
	options = options or {}
	local size = options.size or SIZES[1]
	local w = Client.new({ width = size[1], height = size[2], touch = size[3] })
	w.load("State").start()
	if options.setting then
		w.load("Ui").setUiSize(options.setting, true)
	end
	w.load("Inventory").start()
	w.load("BookUi").start()
	local p = Profile.new()
	if options.profile then
		options.profile(p)
	end
	w.profile = p
	function w.change()
		w.fire("Profile", p)
		w.advance(0.02)
	end
	w.change()
	function w.toggle()
		w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
		w.advance(0.1)
	end
	function w.under(name, root)
		for _, gui in (root or w.find("Window_Wings")):GetDescendants() do
			if gui.Name == name then
				return gui
			end
		end
		return nil
	end
	function w.at(name, root)
		return w.box(w.under(name, root) or error("no " .. name))
	end
	function w.press(name)
		(w.under(name) or error("no " .. name)).Activated:Fire()
		w.advance(0.02)
	end
	-- the tiles by the name of their trail, and those names in their order
	function w.tiles()
		local cells, names, byName = {}, {}, {}
		for _, cell in w.under("Canvas"):GetChildren() do
			if cell.Visible then
				table.insert(cells, cell)
			end
		end
		table.sort(cells, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i, cell in cells do
			names[i] = w.under("TrailName", cell).Text
			byName[names[i]] = w.under("Tile", cell)
		end
		return byName, names
	end
	function w.tap(name)
		w.tiles()[name].Activated:Fire()
		w.advance(0.02)
	end
	function w.worn()
		local out = {}
		for name, tile in w.tiles() do
			local tick = w.under("Tick", tile)
			if tick and tick.Visible then
				table.insert(out, name)
			end
		end
		return table.concat(out, " ")
	end
	function w.toasts()
		local out = {}
		local holder = w.find("Toasts", "Holder")
		for _, toast in if holder then holder:GetChildren() else {} do
			for _, gui in toast:GetDescendants() do
				if gui.ClassName == "TextLabel" and gui.Text ~= "" then
					table.insert(out, gui.Text)
				end
			end
		end
		return out
	end
	function w.dot()
		return w.under("Badge", w.find("HudButtons", "Root", "Hud_inventory")) ~= nil
	end
	if not options.shut then
		w.toggle()
		w.press("Trails")
	end
	return w
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

return function(t)
	t.describe("The list of trails", function()
		t.it("has every one that the map, the book and the ascensions give, with where it comes from", function()
			t.expect(said(TrailList.of(owning()))).toEqual({
				"stardust Stardust: Find 8 places", "aurora Aurora: Find 16 places", "spores Spore: Find 20 places",
				"starfall Starfall: Find 24 places",
				"skyglow Skyglow: 20 found in the book", "prism Prism: 100 found in the book",
				"comet Comet: Ascension 1", "halo Halo: Ascension 5",
			})
		end)
		t.it("has the owned ones first, also those from elsewhere", function()
			local p = owning("comet", "aurora", "old_friend")
			p.trail = "comet"
			local list = said(TrailList.of(p))
			t.expect({ table.unpack(list, 1, 4) }).toEqual({ "aurora Aurora", "comet Comet worn", "old_friend Old friend", "stardust Stardust: Find 8 places" })
			t.expect(#list).toBe(9)
		end)
		t.it("says when a gift only waits to be taken", function()
			local p = owning()
			for _, id in Layout.placeOrder do
				p.places[id] = true
			end
			local i = 0
			while Explore.mapCount(p) < 8 do
				i += 1
				p.discovered[Layout.spotIds[i]] = true
			end
			for n = 1, 20 do
				p.book["x" .. n] = true
			end
			local list = said(TrailList.of(p))
			t.expect(list[1]).toBe("stardust Stardust: Waits on the star map")
			t.expect(list[2]).toBe("aurora Aurora: Find 16 places")
			t.expect(list[5]).toBe(if Book.stepState(p, 20) == "ready" then "skyglow Skyglow: Waits in the book" else "skyglow Skyglow: 20 found in the book")
		end)
		t.it("shows a new one of any source by itself", function()
			local own = {
				MapView = { rewards = function(p)
					local list = MapView.rewards(p)
					table.insert(list, { step = 99, name = "Meteor trail" })
					return list
				end },
				Explore = { mapCount = Explore.mapCount, claimMapReward = function(p, step)
					if step == 99 then
						return { trail = "meteor" }
					end
					return Explore.claimMapReward(p, step)
				end },
				Book = { stepState = Book.stepState, steps = { { entries = 40, reward = { trail = "deep_sea" } } } },
				Ascension = { trails = { [9] = { id = "crown", name = "Crown" }, [1] = Ascension.trails[1] } },
			}
			local fresh = luau.load(luau.compile(SOURCE), { environment = { require = function(path)
				local name = string.sub(path, 3)
				return own[name] or require(`../src/shared/{name}`)
			end } })()
			local list = said(fresh.of(owning()))
			t.expect({ table.unpack(list, 5) }).toEqual({
				"meteor Meteor: Find 99 places", "deep_sea Deep sea: 40 found in the book", "comet Comet: Ascension 1", "crown Crown: Ascension 9",
			})
		end)
		t.it("changes nothing in the profile it is asked about", function()
			local p, same = owning("comet"), owning("comet")
			TrailList.of(p)
			t.expect(p).toEqual(same)
		end)
	end)

	t.describe("The trails in My Wings", function()
		t.it("open beside Equip: None and one tile for each, the worn one marked, the others grey", function()
			local w = open({ profile = function(p)
				p.trails, p.trail = { stardust = true, comet = true }, "comet"
			end })
			local tiles, names = w.tiles()
			t.expect(names).toEqual({ "None", "Stardust", "Comet", "Aurora", "Spore", "Starfall", "Skyglow", "Prism", "Halo" })
			t.expect(w.worn()).toBe("Comet")
			t.expect(w.under("TrailNote", tiles.Comet).Text).toBe("Worn")
			t.expect(w.under("TrailNote", tiles.Stardust)).toBeNil()
			t.expect(w.under("TrailNote", tiles.Aurora).Text).toBe("Find 16 places")
			local grey = UiTheme.plates.grey.lip
			for name, tile in tiles do
				local lip = w.under("Lip", tile).BackgroundColor3
				t.expect(math.round(lip.R * 255) == grey[1] and math.round(lip.G * 255) == grey[2]).toBe(w.under("TrailNote", tile) ~= nil and name ~= "None" and name ~= "Comet")
			end
			t.expect(w.under("Text", w.under("Count")).Text).toBe("2/8")
			clean(t, w)
		end)
		t.it("show the colours in which they are drawn behind a player", function()
			local w = open({ profile = function(p)
				p.trails.spores = true
			end })
			local first = w.under("UIGradient", w.under("Ribbon", w.tiles().Spore)).Color.Keypoints
			t.expect(#first).toBe(3)
			t.expect(math.round(first[1].Value.G * 255)).toBe(240)
			t.expect(math.round(first[3].Value.B * 255)).toBe(205)
		end)
		t.it("are worn with one tap, and None takes them off", function()
			local w = open({ profile = function(p)
				p.trails = { stardust = true, comet = true }
			end })
			t.expect(w.worn()).toBe("None")
			w.tap("Comet")
			t.expect(w.invoked).toEqual({ { "WearTrail", "comet" } })
			w.profile.trail = "comet"
			w.change()
			t.expect(w.worn()).toBe("Comet")
			w.tap("None")
			t.expect(w.invoked[2]).toEqual({ "WearTrail", false })
			w.profile.trail = nil
			w.change()
			t.expect(w.worn()).toBe("None")
			clean(t, w)
		end)
		t.it("tell a refusal, and where a locked one comes from without asking the server", function()
			local w = open({ profile = function(p)
				p.trails.stardust = true
			end })
			w.answer = function()
				return nil, "not_owned"
			end
			w.tap("Stardust")
			t.expect(w.toasts()).toEqual({ "You do not own that trail." })
			w.tap("Halo")
			t.expect(#w.invoked).toBe(1)
			t.expect(table.find(w.toasts(), "Halo trail: Ascension 5") ~= nil).toBe(true)
		end)
		t.it("send the last of several quick taps", function()
			local w = open({ profile = function(p)
				p.trails = { stardust = true, comet = true, aurora = true }
			end })
			w.answer = function()
				w.wait(0.5)
				return true
			end
			w.tap("Stardust")
			w.tap("Comet")
			w.tap("Aurora")
			w.advance(2)
			t.expect(w.invoked).toEqual({ { "WearTrail", "stardust" }, { "WearTrail", "aurora" } })
		end)
		t.it("wear the marked one again when it is tapped while another is on its way, None too", function()
			for _, case in { { "Comet", "comet" }, { "None", nil } } do
				local w = open({ profile = function(p)
					p.trails, p.trail = { stardust = true, comet = true }, case[2]
				end })
				w.answer = function(_, id)
					w.wait(0.5)
					w.profile.trail = id or nil
					w.fire("Profile", w.profile)
					return true
				end
				w.tap("Stardust")
				t.expect(w.worn()).toBe(case[1]) -- the call still runs
				w.tap(case[1])
				w.advance(2)
				t.expect(w.invoked).toEqual({ { "WearTrail", "stardust" }, { "WearTrail", case[2] or false } })
				t.expect(w.profile.trail).toBe(case[2])
				t.expect(w.worn()).toBe(case[1])
				clean(t, w)
			end
		end)
		t.it("give the wings back with Back, on another tab and when the window opens anew", function()
			local w = open()
			w.press("ToWings")
			t.expect(w.under("Equip") ~= nil and w.under("Sort") ~= nil).toBe(true)
			t.expect(w.under("TrailName")).toBeNil()
			w.press("Trails")
			w.press("Tab_auras")
			t.expect(w.under("ToWings")).toBeNil()
			w.press("Tab_wings")
			t.expect(w.under("Equip") ~= nil).toBe(true)
			w.press("Trails")
			w.press("Tab_book")
			t.expect(w.under("ToWings")).toBeNil()
			w.press("Tab_wings")
			t.expect(w.under("Equip") ~= nil).toBe(true)
			t.expect(w.under("TrailName")).toBeNil()
			w.press("Trails")
			w.toggle()
			w.toggle()
			t.expect(w.under("Equip") ~= nil).toBe(true)
			w.press("Trails")
			w.resize(800, 302) -- a change of the screen keeps them
			w.advance(0.1)
			t.expect(w.under("TrailName") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("do not draw a tile again for other Coins", function()
			local w = open()
			local tile = w.tiles().Halo
			w.profile.coins = 5e6
			w.change()
			t.expect(w.tiles().Halo == tile).toBe(true)
		end)
	end)

	t.describe("A new trail", function()
		t.it("sets the red dot on Wings and on the way in until the trails were looked at", function()
			local w = open({ shut = true, profile = function(p)
				p.trails.stardust = true -- had it before
			end })
			t.expect(w.dot()).toBe(false)
			w.profile.trails.comet, w.profile.trail = true, "comet"
			w.change()
			t.expect(w.dot()).toBe(true)
			w.toggle()
			t.expect(w.under("Badge", w.under("Trails")) ~= nil).toBe(true)
			t.expect(w.dot()).toBe(true) -- the wings alone do not show it
			w.press("Trails")
			t.expect(w.dot()).toBe(false)
			w.press("ToWings")
			t.expect(w.under("Badge", w.under("Trails"))).toBeNil()
			w.change()
			t.expect(w.dot()).toBe(false)
			clean(t, w)
		end)
		t.it("sets none when it comes while they are looked at", function()
			local w = open()
			w.profile.trails.halo = true
			w.change()
			t.expect(w.dot()).toBe(false)
			t.expect(w.under("TrailNote", w.tiles().Halo)).toBeNil()
		end)
		t.it("leaves the dot of the book alone", function()
			local w = open({ shut = true })
			w.load("Ui").setDot("wings", "book", true)
			w.toggle()
			w.press("Trails")
			t.expect(w.dot()).toBe(true)
		end)
		t.it("the way in has the colours of the worn one", function()
			local w = open({ shut = true, profile = function(p)
				p.trails.spores = true
			end })
			w.toggle()
			local function green()
				return math.round(w.under("UIGradient", w.under("Ribbon", w.under("Trails"))).Color.Keypoints[1].Value.G * 255)
			end
			local before = green()
			w.profile.trail = "spores"
			w.change()
			t.expect(green()).toBe(240)
			w.profile.trail = nil
			w.change()
			t.expect(green()).toBe(before)
		end)
	end)

	t.describe("The trails on every screen", function()
		for _, size in SIZES do
			for _, setting in { 0.9, 1, 1.15 } do
				t.it(`fit, can be read and touched: {size[1]}x{size[2] + 58} at {math.round(setting * 100)} %`, function()
					for _, all in { false, true } do
						local w = open({ size = size, setting = setting, profile = function(p)
							if all then
								for _, entry in TrailList.of(p) do
									p.trails[entry.id] = true
								end
								p.trail = "halo"
							end
						end })
						local view = w.load("Ui").view()
						local s, least = view.scale - 0.002, (UiTheme.MIN_TEXT :: any)[view.kind]
						local window = w.find("Window_Wings")
						local body = w.box(w.find("Window_Wings", "Root", "Window", "Body"))
						local wrong = {}
						local function want(ok, text)
							if not ok then
								table.insert(wrong, text)
							end
						end
						local function look()
							for _, text in cutText(w, window) do
								want(false, text)
							end
							for _, gui in window:GetDescendants() do
								local at = if gui:IsA("GuiObject") then w.box(gui) else nil
								if gui.ClassName == "TextLabel" and gui.Text ~= "" then
									want(gui.TextSize >= least, `{gui.Text} is {gui.TextSize} high`)
								elseif gui.ClassName == "TextButton" and size[3] then
									want(at.w >= 48 * s and at.h >= 48 * s, `{gui.Name} is {at.w / s}x{at.h / s}`)
								end
							end
						end
						look()
						for name, tile in w.tiles() do
							local at, picture, words = w.box(tile), w.at("Trail", tile), w.at("TrailName", tile)
							want(at.x >= body.x and at.x + at.w <= body.x + body.w, name .. " is not inside")
							want(picture.h >= 24 * s and picture.y + picture.h <= words.y + 0.1, `the picture of {name} is {picture.h / s} high`)
						end
						-- title or tabs, Back, count and X one after the other
						local function after(left, right)
							local a, b = w.at(left), w.at(right)
							want(a.x + a.w <= b.x + 0.1, `{left} ends at {a.x + a.w}, {right} begins at {b.x}`)
						end
						after(if view.kind == "phone" then "Tab_auras" else "Title", "ToWings")
						after("ToWings", "Count")
						after("Count", "Close")
						-- the way in: inside the pane, beside Equip and the slots
						w.press("ToWings")
						look()
						after("Equip", "Trails")
						local way = w.at("Trails")
						want(way.x + way.w <= body.x + body.w and way.y + way.h <= body.y + body.h, "the way in is not inside")
						for _, name in { "Slot2", "Slot3" } do
							local slot = w.at(name)
							want(slot.y + slot.h <= way.y + 0.1 or way.x + way.w <= slot.x + 0.1, name .. " lies under the way in")
						end
						t.expect(table.concat(wrong, "; ")).toBe("")
						clean(t, w)
					end
				end)
			end
		end
	end)
end

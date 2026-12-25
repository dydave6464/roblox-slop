-- The window "Star Recycler": the wheel that shows what the server drew, the exchange, and putting wings in.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Profile = require("../src/shared/Profile")
local Recycler = require("../src/shared/Recycler")

-- name, width, height under the top bar, touch, UI size
local SCREENS = {
	{ "1280x720", 1280, 662, false },
	{ "1280x720 at 90 %", 1280, 662, false, 0.9 },
	{ "1280x720 at 115 %", 1280, 662, false, 1.15 },
	{ "1024x768 touch", 1024, 710, true },
	{ "1024x768 touch at 115 %", 1024, 710, true, 1.15 },
	{ "800x360 touch", 800, 302, true },
	{ "800x360 touch at 90 %", 800, 302, true, 0.9 },
	{ "667x375 touch", 667, 317, true },
	{ "667x375 touch at 90 %", 667, 317, true, 0.9 },
	{ "667x375 touch at 115 %", 667, 317, true, 1.15 },
	{ "640x360 touch", 640, 302, true },
	{ "640x360 touch at 115 %", 640, 302, true, 1.15 },
}
local DESKTOP, PHONE = SCREENS[1], SCREENS[11]

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return nil
end

local function add(p, wingType, mutation, stars)
	table.insert(p.wings, { id = "w" .. p.nextItemId, wingType = wingType, mutation = mutation or "normal", stars = stars or 0 })
	p.nextItemId += 1
	return "w" .. p.nextItemId - 1
end

-- w1 starter, w2 diamond (worn), w3 and w4 in the weapon slots, w5 to w8 shards, w9 and w10 crystals, one of them shiny
local function player()
	local p = Profile.new()
	p.equippedWing = add(p, "diamond")
	add(p, "void")
	add(p, "solar")
	for _ = 1, 4 do
		add(p, "shard")
	end
	add(p, "crystal_wings")
	add(p, "crystal_wings", "shiny")
	return p
end

local function open(change, screen, limited)
	screen = screen or DESKTOP
	local notes, effects = {}, {}
	local w = Client.new({ width = screen[2], height = screen[3], touch = screen[4], stubs = {
		Sounds = { play = function() end },
		RewardFx = { play = function(from, given)
			table.insert(effects, { from = from.Name, given = given })
		end },
	} })
	w.notes, w.effects = notes, effects
	local Ui = w.load("Ui")
	Ui.setUiSize(screen[5] or 1)
	Ui.notify = function(text)
		table.insert(notes, text)
	end
	if limited == nil then
		w.player:SetAttribute("PaidRandomRestricted", false)
	elseif limited then
		w.player:SetAttribute("PaidRandomRestricted", true)
	end
	w.load("State").start()
	w.load("RecyclerUi").start()
	local p = player()
	if change then
		change(p)
	end
	w.profile = p
	w.fire("Profile", p)
	w.prompt("Recycler")
	w.advance(0.1)
	function w.window()
		return w.find("Window_Recycler")
	end
	function w.body()
		return w.find("Window_Recycler", "Root", "Window", "Body")
	end
	function w.press(name)
		(under(w.window(), name) or error("no " .. name)).Activated:Fire()
		w.advance(0.02)
	end
	function w.text(name)
		local gui = under(w.body(), name)
		return if gui then gui.Text else nil
	end
	-- time goes on, and so does what moves
	function w.run(seconds)
		for _ = 1, math.ceil(seconds * 30) do
			w.advance(1 / 30)
			w.rendered:Fire(1 / 30)
		end
	end
	function w.change()
		w.fire("Profile", w.profile)
		w.advance(0.02)
	end
	function w.cells()
		local out = {}
		for _, cell in under(w.window(), "Canvas"):GetChildren() do
			if cell.Visible then
				table.insert(out, cell)
			end
		end
		table.sort(out, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		return out
	end
	function w.pick(n)
		under(w.cells()[n], "Tile").Activated:Fire()
		w.advance(0.02)
	end
	return w
end

local function spins(count)
	return function(p)
		p.spins = count
	end
end

local function clean(t, w)
	t.expect(table.concat(w.errors, "; ")).toBe("")
	t.expect(table.concat(w.warnings, "; ")).toBe("")
end

-- everything is in the body, can be read and can be touched
local function fits(t, w, screen)
	local body = w.box(w.body())
	local wrong = {}
	local function inside(gui)
		local at = w.box(gui)
		if at.x < body.x - 0.5 or at.x + at.w > body.x + body.w + 0.5 or at.y < body.y - 0.5 or at.y + at.h > body.y + body.h + 0.5 then
			table.insert(wrong, `{gui.Name} out of the body`)
		end
		return at
	end
	for _, name in { "WheelArea", "Chances", "Note", "More", "Spin", "PaneArea", "Grid", "Spare", "Put", "Result", "Nothing" } do
		local gui = under(w.body(), name)
		if gui then
			inside(gui)
		end
	end
	-- the lines of text and the buttons lie below each other
	local column = {}
	for _, name in { "Bar", "Worth", "Today", "Rates", "Stays", "Sum", "Spare", "Chances", "Note", "More", "Spin" } do
		local gui = under(w.body(), name)
		if gui then
			table.insert(column, { name = name, at = w.box(gui) })
		end
	end
	for i = 2, #column do
		if column[i].at.y < column[i - 1].at.y + column[i - 1].at.h - 0.5 then
			table.insert(wrong, `{column[i].name} over {column[i - 1].name}`)
		end
	end
	for _, gui in w.window():GetDescendants() do
		if gui.ClassName == "TextLabel" and gui.Text ~= "" and gui.TextSize < (if screen[2] < 900 then 16 else 18) then
			table.insert(wrong, `{gui.Name}: {gui.TextSize}`)
		elseif gui.ClassName == "TextButton" and screen[4] and gui.Active ~= false then
			local at = w.box(gui)
			if (at.w < 47.9 or at.h < 47.9) and (screen[5] or 1) >= 1 then
				table.insert(wrong, `{gui.Name} is small: {at.w} x {at.h}`)
			end
		end
	end
	for _, text in cutText(w, w.window()) do
		table.insert(wrong, text)
	end
	t.expect(table.concat(wrong, "; ")).toBe("")
	clean(t, w)
end

local WON = { wingType = "shard", mutation = "corrupted", stars = 0 }
local OLD = { wingType = "starlight", mutation = "celestial", stars = 0 }
-- what became of a wing that found no room, and the words for it
local FATES = {
	["It waits until you make room."] = { wing = WON, waits = true },
	["It waits until you make room. Too many wait: Celestial Starlight Wings sold for 123M Coins."] = { wing = WON, waits = true, gone = { wing = OLD, coins = 123450000 } },
	["No room, and ten wings wait: sold for 123M Coins."] = { wing = WON, sold = 123450000 },
}
local AURA = { prize = "aura", given = { auraPoints = 40 } }

return function(t)
	t.describe("Star Recycler, the wheel", function()
		t.it("shows every prize with the chance that is drawn", function()
			local w = open(function(p)
				p.recycler.dry = 46
			end)
			local texts, chances = {}, {}
			for _, gui in under(w.body(), "Chances"):GetChildren() do
				if gui.Name == "Prize" then
					table.insert(texts, gui.Text)
				elseif gui.Name == "Chance" then
					table.insert(chances, gui.Text)
				end
			end
			t.expect(#chances).toBe(#Recycler.prizes)
			for i, prize in Recycler.prizes do
				t.expect(chances[i]).toBe(prize.chance .. " %")
				t.expect(texts[i]).toBe(Recycler.text(w.profile, prize))
				t.expect(under(w.body(), "Place_" .. prize.id) ~= nil).toBe(true)
			end
			clean(t, w)
		end)
		t.it("shows the Fortune Wings themselves beside their chance, still and in the place of an icon", function()
			for _, screen in SCREENS do
				local w, turns = open(nil, screen), 0
				w.wingModel = function(wingType)
					local model = w.newInstance("Model", wingType)
					model.props.GetBoundingBox = function()
						return roblox.CFrame.new(), roblox.Vector3.new(6, 4, 1)
					end
					model.props.PivotTo = function()
						turns += 1
					end
					model.props.Clone = function()
						return w.wingModel(wingType)
					end
					return model
				end
				for _ = 1, 4 do
					w.heartbeat:Fire(0.03)
				end
				local list = under(w.body(), "Chances")
				local picture, icons = list:FindFirstChild("Goods"), 0
				t.expect(if picture then screen[1] else `{screen[1]}: no picture`).toBe(screen[1])
				local view = picture:FindFirstChildOfClass("ViewportFrame")
				t.expect(view ~= nil and view:GetAttribute("Ready") == true).toBe(true)
				t.expect(view:FindFirstChild("fortune") ~= nil).toBe(true)
				t.expect(w.pictures.fortune).toBe(1) -- built once for the wheel and the list
				local before = turns
				w.run(0.5)
				t.expect(turns).toBe(before)
				for _, gui in list:GetChildren() do
					icons += if gui.ClassName == "ImageLabel" then 1 else 0
				end
				t.expect(icons).toBe(#Recycler.prizes - 1)
				-- as high as its line, left of its words
				local at, words = w.box(picture), nil
				for _, gui in list:GetChildren() do
					if gui.Name == "Prize" and gui.Text == Recycler.text(w.profile, Recycler.prizes[#Recycler.prizes]) then
						words = w.box(gui)
					end
				end
				local beside = at.x + at.w <= words.x + 0.5 and at.y >= words.y - 0.5 and at.y + at.h <= words.y + words.h + 0.5
				t.expect(if beside then "" else `{screen[1]}: picture {at.x} {at.y} {at.w} {at.h}`).toBe("")
				clean(t, w)
			end
		end)
		t.it("says when the Fortune Wings are sure", function()
			local w = open(function(p)
				p.recycler.dry = 46
			end)
			t.expect(w.text("Note")).toBe("Fortune at the latest in 34 spins")
			clean(t, w)
		end)
		t.it("turns to the prize of the server, and shows it then", function()
			local w = open(spins(2))
			t.expect(w.text("Left")).toBe("2")
			w.answer = function()
				w.wait(0.5)
				w.profile.spins = 1
				w.fire("Profile", w.profile)
				return AURA
			end
			w.press("Spin")
			w.press("Spin")
			w.run(0.3)
			t.expect(w.invoked).toEqual({ { "RecyclerSpin", "wheel" } })
			t.expect(under(w.body(), "Wheel").Rotation ~= 0).toBe(true)
			w.run(1)
			t.expect(under(w.body(), "Result")).toBeNil()
			t.expect(w.text("Left")).toBe("2") -- nothing is told before the wheel tells it
			t.expect(#w.effects).toBe(0)
			w.run(4)
			t.expect(w.text("Left")).toBe("1")
			t.expect(w.text("What")).toBe("40 Aura points")
			t.expect(w.effects).toEqual({ { from = "Result", given = AURA.given } })
			-- the place of the Aura points stands under the pointer
			local up = (under(w.body(), "Wheel").Rotation + under(w.body(), "Place_aura").Rotation) % 360
			t.expect(up < 0.01 or up > 359.99).toBe(true)
			t.expect(#w.invoked).toBe(1)
			clean(t, w)
		end)
		t.it("never turns back and never jumps", function()
			local w = open(spins(1))
			w.answer = function()
				w.wait(0.4)
				return AURA
			end
			w.press("Spin")
			local wheel, last = under(w.body(), "Wheel"), 0
			for _ = 1, 160 do
				w.run(1 / 30)
				local on = (wheel.Rotation - last) % 360
				t.expect(on <= 18.1 or on > 359.99).toBe(true)
				last = wheel.Rotation
			end
			clean(t, w)
		end)
		t.it("ends the turning with a tap on the wheel or the button, which does not spin again", function()
			for _, name in { "Skip", "Spin" } do
				local w = open(spins(3))
				w.answer = function()
					return AURA
				end
				w.press("Spin")
				t.expect(under(w.body(), "Result")).toBeNil()
				w.press(name)
				t.expect(w.text("What")).toBe("40 Aura points")
				w.press("Spin")
				t.expect(#w.invoked).toBe(1)
				w.advance(0.5)
				w.press("Spin")
				t.expect(#w.invoked).toBe(2)
				w.run(6)
				t.expect(#w.effects).toBe(2)
				clean(t, w)
			end
		end)
		t.it("tells the prize also when the window closes before the answer or while it turns", function()
			for _, wait in { 0, 1 } do
				local w = open(spins(1))
				w.answer = function()
					w.wait(wait)
					return AURA
				end
				w.press("Spin")
				w.advance(0.3)
				w.press("Close")
				w.advance(5)
				t.expect(w.notes).toEqual({ "Star Recycler: 40 Aura points" })
				clean(t, w)
			end
		end)
		t.it("shows the prize at once with Reduced Motion", function()
			local w = open(spins(1))
			w.guiService.ReducedMotionEnabled = true
			w.answer = function()
				return AURA
			end
			w.press("Spin")
			t.expect(w.text("What")).toBe("40 Aura points")
			clean(t, w)
		end)
		t.it("says why there is no spin and can go on", function()
			local w = open(spins(1))
			w.answer = function()
				return nil, "too_far"
			end
			w.press("Spin")
			t.expect(w.notes).toEqual({ "Come closer to the machine." })
			t.expect(under(w.body(), "Spin").Text).toBe("Spin")
			w.answer = function()
				error("no answer")
			end
			w.press("Spin")
			t.expect(w.notes[2]).toBe("Something went wrong. Try again.")
			clean(t, w)
		end)
		t.it("leads to the wings without a spin, and tells of a used day", function()
			local w = open()
			t.expect(under(w.body(), "Spin").Text).toBe("Put wings in")
			w.press("Spin")
			t.expect(under(w.body(), "Put") ~= nil).toBe(true)
			w = open(function(p)
				p.recycler.dust, p.recycler.day, p.recycler.used = 25, 99999, 10
			end)
			t.expect(w.text("Need")).toBe("More spins tomorrow")
			clean(t, w)
		end)
		t.it("spins also with a full storage, and says what became of the wing", function()
			local function full(p)
				p.spins = 1
				while #p.wings < Catalog.constants.wingLimit do
					add(p, "shard")
				end
			end
			for words, given in FATES do
				local w = open(full)
				w.answer = function()
					return { prize = "wing", given = given }
				end
				t.expect(under(w.body(), "Spin").Text).toBe("Spin")
				w.press("Spin")
				w.press("Skip")
				t.expect(#w.invoked).toBe(1)
				t.expect(w.text("What")).toBe("Corrupted Shard Wings")
				t.expect(w.text("Fate")).toBe(words)
				clean(t, w)
				-- the window was closed: the notice says it too
				w = open(full)
				w.answer = function()
					return { prize = "wing", given = given }
				end
				w.press("Spin")
				w.press("Close")
				w.advance(5)
				t.expect(w.notes).toEqual({ `Star Recycler: Corrupted Shard Wings. {words}` })
				clean(t, w)
			end
		end)
		t.it("closes when the player goes away", function()
			local w = open()
			t.expect(w.window().Enabled).toBe(true)
			w.stand(40, 500, 0)
			w.heartbeat:Fire(0.03)
			t.expect(w.window().Enabled).toBe(false)
			clean(t, w)
		end)
	end)

	t.describe("Star Recycler, the exchange", function()
		t.it("stands in the place of the wheel, also while nothing is known, and is said before wings go in", function()
			for _, limited in { true, false } do -- false: no attribute at all
				local w = open(spins(1), DESKTOP, limited)
				t.expect(under(w.body(), "Wheel")).toBeNil()
				t.expect(under(w.body(), "Chance")).toBeNil()
				t.expect(string.find(w.text("Fixed"), "20 Aura points", 1, true) ~= nil).toBe(true)
				w.answer = function()
					return { given = { coins = 500, auraPoints = 20 } }
				end
				w.press("Spin")
				t.expect(w.invoked).toEqual({ { "RecyclerSpin", "exchange" } })
				t.expect(w.text("What")).toBe("500 Coins, 20 Aura points")
				t.expect(w.text("Head")).toBe("You got") -- nothing is won here
				w.press("Tab_wings")
				t.expect(string.find(w.text("Worth"), "20 Aura points", 1, true) ~= nil).toBe(true)
				t.expect(string.find(w.text("Worth"), "no wheel for your account", 1, true) ~= nil).toBe(true)
				clean(t, w)
			end
		end)
		t.it("gives way to the wheel once Roblox has answered", function()
			local w = open(spins(1), DESKTOP, false)
			t.expect(under(w.body(), "Wheel")).toBeNil()
			w.player:SetAttribute("PaidRandomRestricted", false)
			t.expect(under(w.body(), "Wheel") ~= nil).toBe(true)
			t.expect(under(w.body(), "Fixed")).toBeNil()
			clean(t, w)
		end)
	end)

	t.describe("Star Recycler, putting wings in", function()
		t.it("shows only what may go, and keeps one of each kind", function()
			local w = open()
			w.press("Tab_wings")
			t.expect(#w.cells()).toBe(6) -- four shards and two crystals
			for n = 1, 2 do
				w.pick(n)
			end
			t.expect(w.notes).toEqual({ "One of each kind stays with you." })
			t.expect(string.find(w.text("Sum"), "1 wing: +", 1, true)).toBe(1)
			clean(t, w)
		end)
		t.it("fills the bar up to the price of a spin", function()
			for dust, share in { [0] = 0, [4] = 4 / Recycler.COST, [Recycler.COST] = 1, [60] = 1 } do
				local w = open(function(p)
					p.recycler.dust = dust
				end)
				w.press("Tab_wings")
				t.expect(under(under(w.window(), "Bar"), "Fill").Size.X.Scale).toBeCloseTo(share, 1e-6)
				clean(t, w)
			end
		end)
		t.it("chooses the spare ones, puts them in once and clears the choice", function()
			local w = open()
			w.press("Tab_wings")
			w.press("Spare")
			local ids = Recycler.spare(w.profile)
			t.expect(#ids).toBe(4) -- three shards and the plain crystal
			t.expect(w.text("Sum")).toBe(`4 wings: +{3 * 2 + 4} Stardust`)
			w.answer = function(_, sent)
				w.wait(0.3)
				t.expect(sent).toEqual(ids)
				local done = Recycler.put(w.profile, sent)
				w.fire("Profile", w.profile)
				return done
			end
			w.press("Put")
			w.press("Put")
			w.advance(1)
			t.expect(#w.invoked).toBe(1)
			t.expect(w.notes).toEqual({ "+10 Stardust" })
			t.expect(w.text("Sum")).toBe("Tap wings to choose them.")
			t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
			clean(t, w)
		end)
		t.it("asks once more before a special wing goes", function()
			local w = open()
			w.press("Tab_wings")
			for n, cell in w.cells() do
				if under(cell, "Tag") then
					w.pick(n)
				end
			end
			w.answer = function()
				return { count = 1, dust = 8 }
			end
			w.press("Put")
			t.expect(#w.invoked).toBe(0)
			t.expect(under(w.body(), "Put").Text).toBe("Are you sure?")
			t.expect(w.text("Sum")).toBe("1 special wing will go!")
			w.advance(5)
			t.expect(under(w.body(), "Put").Text).toBe("Put in")
			w.press("Put")
			w.advance(0.5)
			w.press("Put")
			t.expect(w.invoked).toEqual({ { "RecyclerPut", { "w10" } } })
			clean(t, w)
		end)
		t.it("does not take a quick double tap for the answer", function()
			local w = open()
			w.press("Tab_wings")
			for n, cell in w.cells() do
				if under(cell, "Tag") then
					w.pick(n)
				end
			end
			w.answer = function()
				return { count = 1, dust = 8 }
			end
			w.press("Put")
			for _ = 1, 3 do -- at 0.12, 0.24 and 0.36 s
				w.advance(0.1)
				w.press("Put")
				t.expect(#w.invoked).toBe(0)
				t.expect(under(w.body(), "Put").Text).toBe("Are you sure?")
			end
			w.advance(0.1)
			w.press("Put")
			t.expect(#w.invoked).toBe(1)
			clean(t, w)
		end)
		t.it("says on every screen which wings are here, on phones while none is chosen", function()
			local STAYS = "Here are only wings you won and do not use."
			for _, limited in { false, true } do
				local w = open(nil, PHONE, if limited then true else nil)
				w.press("Tab_wings")
				t.expect(w.text("Worth")).toBe(STAYS)
				w.press("Spare")
				t.expect(string.find(w.text("Worth"), if limited then "no wheel for your account" else "1 spin of the wheel", 1, true) ~= nil).toBe(true)
				w.press("Spare") -- "Clear"
				t.expect(w.text("Worth")).toBe(STAYS)
				clean(t, w)
			end
			local w = open()
			w.press("Tab_wings")
			t.expect(w.text("Stays")).toBe(STAYS)
			t.expect(string.find(w.text("Worth"), "10 Stardust", 1, true)).toBe(1)
		end)
		t.it("lets go of a wing that is in use now", function()
			local w = open()
			w.press("Tab_wings")
			w.press("Spare")
			w.profile.plot["1"] = Recycler.spare(w.profile)[1]
			w.change()
			t.expect(string.find(w.text("Sum"), "3 wings", 1, true)).toBe(1)
			clean(t, w)
		end)
	end)

	t.describe("Star Recycler, on every screen", function()
		for _, screen in SCREENS do
			t.it("fits " .. screen[1], function()
				for _, id in { "crystal", "toxic", "celestial" } do
					local function far(p)
						p.spins, p.recycler.dust = 20, 1234567
						for _, planet in Catalog.planetOrder do
							p.unlocked[planet] = true
							if planet == id then
								break
							end
						end
					end
					local w = open(far, screen)
					fits(t, w, screen)
					local prizes: { any } = { { coins = 1.23e27 }, { fragments = 3, planetId = id }, { wing = WON }, { wing = { wingType = "fortune", mutation = "normal", stars = 0 } } }
					for _, given in FATES do
						table.insert(prizes, given)
					end
					for _, given in prizes do
						w.answer = function()
							return { prize = if given.wing then "fortune" else "coins", given = given }
						end
						w.advance(0.5)
						w.press("Spin")
						fits(t, w, screen)
						w.press("Skip")
						t.expect(under(w.body(), "Result") ~= nil).toBe(true)
						fits(t, w, screen)
					end
					w.press("Tab_wings")
					fits(t, w, screen)
					w.press("Spare")
					fits(t, w, screen)
				end
				local w = open(function(p)
					p.recycler.fortune, p.wings = true, { p.wings[1] }
				end, screen)
				fits(t, w, screen)
				w.press("Tab_wings")
				t.expect(under(w.body(), "Nothing") ~= nil).toBe(true)
				fits(t, w, screen)
				w = open(spins(20), screen, true)
				fits(t, w, screen)
				w.press("Tab_wings")
				fits(t, w, screen)
			end)
		end
	end)
end

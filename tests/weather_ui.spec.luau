-- The space weather for the player: a banner when it begins, after it the event button with the time left.
local Client = require("./helpers/map_client")
local Families = require("../src/shared/Families")
local SpaceWeather = require("../src/shared/SpaceWeather")

-- w.weather(family, seconds): what the server says; w.banners, w.events, w.log: what the module asked Ui for
local function start(options, before)
	local w = Client.new(options or { width = 1280, height = 662 })
	local env = getfenv(w.load("UiKit").text)
	local shared = env.game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
	w.newInstance("ModuleScript", "Families", shared).props.module = Families
	w.newInstance("ModuleScript", "SpaceWeather", shared).props.module = SpaceWeather
	local space, clock = {}, 0
	env.workspace.GetAttribute = function(_, name)
		return space[name]
	end
	env.workspace.GetServerTimeNow = function()
		return 5000 + w.now + clock
	end
	function w.jump(seconds)
		clock += seconds
	end
	function w.weather(family, seconds)
		space.SpaceWeather, space.SpaceWeatherEnds = family, if family then env.workspace:GetServerTimeNow() + seconds else nil
	end
	w.Ui = w.load("Ui")
	w.banners, w.events, w.sets = {}, {}, 0
	local banner, setEvent = w.Ui.banner, w.Ui.setEvent
	w.Ui.banner = function(props)
		table.insert(w.banners, props)
		banner(props)
	end
	w.Ui.setEvent = function(id, event)
		w.events[id] = event
		w.sets += if id == "weather" and event then 1 else 0
		setEvent(id, event)
	end
	-- the text of a label of the banner that stands, or nil
	function w.standing(name)
		local banner = w.find("Toasts", "Holder", "Banner")
		for _, label in if banner then banner:GetDescendants() else {} do
			if label.Name == (name or "Title") and label.ClassName == "TextLabel" then
				return label.Text, label
			end
		end
		return nil, nil
	end
	if before then
		before(w)
	end
	local module = w.load("WeatherUi")
	getfenv(module.start).task.spawn(module.start)
	return w
end

return function(t)
	local function clean(w)
		t.expect(w.warnings).toEqual({})
		t.expect(w.errors).toEqual({})
	end
	t.describe("WeatherUi", function()
		t.it("says it once when it begins and takes the button away at the end", function()
			local w = start()
			w.advance(3)
			t.expect(#w.banners).toBe(0)
			w.weather("fire", 600)
			w.advance(3)
			t.expect(#w.banners).toBe(1)
			t.expect(w.banners[1].title).toBe("Solar Storm")
			t.expect(string.find(w.banners[1].text, "Fire wings", 1, true) ~= nil and string.find(w.banners[1].text, "2x", 1, true) ~= nil).toBe(true)
			t.expect(string.find(w.banners[1].text, "+25%", 1, true) ~= nil).toBe(true)
			t.expect(w.standing()).toBe("Solar Storm")
			t.expect(w.events.weather).toBeNil() -- the button comes after the banner
			w.advance(5)
			t.expect(w.standing()).toBeNil()
			t.expect(w.events.weather.endsAt).toBe(w.banners[1].endsAt)
			t.expect(w.events.weather.color).toBe(w.banners[1].color)
			w.advance(300)
			t.expect(#w.banners).toBe(1)
			t.expect(w.sets).toBe(1) -- set once, not every second
			w.advance(300)
			t.expect(w.events.weather).toBeNil()
			w.weather(nil)
			w.advance(60)
			w.weather("void", 600)
			w.advance(9)
			t.expect(#w.banners).toBe(2)
			t.expect(w.events.weather ~= nil).toBe(true)
			clean(w)
		end)
		t.it("tells a player who joins in the middle of it, once", function()
			local w = start(nil, function(w)
				w.weather("crystal", 200)
			end)
			w.advance(5)
			t.expect(#w.banners).toBe(1)
			t.expect(w.banners[1].title).toBe("Crystal Rain")
			clean(w)
		end)
		t.it("stands beside a Nomad and leaves the Nomad's button alone", function()
			local w = start()
			local nomad = { art = "store", color = "purple", endsAt = 9e9, onClick = function() end }
			w.Ui.setEvent("nomad", nomad)
			w.weather("fire", 100)
			w.advance(9)
			t.expect(w.events.nomad).toBe(nomad)
			t.expect(w.events.weather ~= nil).toBe(true)
			w.advance(100)
			t.expect(w.events.nomad).toBe(nomad)
			t.expect(w.events.weather).toBeNil()
			clean(w)
		end)
		t.it("bears a clock that jumps", function()
			local w = start()
			w.weather("fire", 600)
			w.advance(9)
			t.expect(w.events.weather ~= nil).toBe(true)
			w.jump(700) -- ahead, over the end
			w.advance(2)
			t.expect(w.events.weather).toBeNil()
			w.jump(-700) -- and back: the button again, not the banner
			w.advance(2)
			t.expect(w.events.weather ~= nil).toBe(true)
			t.expect(#w.banners).toBe(1)
			w.jump(-50000) -- a clock that is not right yet: no "14 hours left"
			w.advance(2)
			t.expect(w.events.weather).toBeNil()
			w.jump(50000)
			w.advance(2)
			t.expect(w.events.weather ~= nil).toBe(true)
			t.expect(#w.banners).toBe(1)
			clean(w)
		end)
		t.it("follows a weather that is replaced by another at once", function()
			local w = start()
			w.weather("fire", 600)
			w.advance(2)
			w.weather("sky", 500)
			w.advance(2)
			t.expect(#w.banners).toBe(2) -- it waits for the first one
			w.advance(5)
			t.expect(w.standing()).toBe("Clear Skies")
			t.expect(w.events.weather).toBeNil() -- not the button of the weather that is gone
			w.advance(7)
			t.expect(w.events.weather.color).toBe(w.banners[2].color)
			t.expect(w.banners[2].title).toBe("Clear Skies")
		end)
		t.it("waits for the end of a fight, and says nothing when it is over by then", function()
			local w = start()
			w.Ui.setState({ fight = true })
			w.weather("fire", 600)
			w.advance(30)
			t.expect(w.standing()).toBeNil()
			w.Ui.setState({ fight = false })
			w.advance(1)
			t.expect(w.standing()).toBe("Solar Storm")
			w.advance(7)
			t.expect(w.events.weather ~= nil).toBe(true)
			w.weather(nil)
			w.advance(2)
			w.Ui.setState({ fight = true })
			w.weather("void", 60)
			w.advance(70)
			w.Ui.setState({ fight = false })
			w.advance(10)
			t.expect(w.standing()).toBeNil()
			t.expect(w.events.weather).toBeNil()
			clean(w)
		end)
		t.it("shows the button alone when the weather is about to end", function()
			local w = start(nil, function(w)
				w.weather("fire", 8)
			end)
			w.advance(2)
			t.expect(#w.banners).toBe(0)
			t.expect(w.events.weather ~= nil).toBe(true)
			w.advance(8)
			t.expect(w.events.weather).toBeNil()
			clean(w)
		end)
		t.it("shows nothing for a family or a time it does not know", function()
			local w = start()
			w.weather("rain", 600)
			w.advance(2)
			getfenv(w.load("WeatherUi").start).workspace.GetAttribute = function(_, name)
				return if name == "SpaceWeather" then "fire" else nil
			end
			w.advance(2)
			t.expect(#w.banners).toBe(0)
			t.expect(w.events.weather).toBeNil()
			clean(w)
		end)
		t.it("shows the banner again on a tap, but not one behind the other", function()
			local w = start()
			w.weather("fire", 600)
			w.advance(20)
			for _ = 1, 5 do
				w.events.weather.onClick()
			end
			t.expect(#w.banners).toBe(2)
			w.advance(10)
			w.events.weather.onClick()
			t.expect(#w.banners).toBe(3)
			clean(w)
		end)
		t.it("says the weather, whose wings, 2x and the +25% for wearing one, whole on every screen", function()
			for _, screen in { { 1280, 662, false, 18 }, { 1024, 710, true, 18 }, { 800, 302, true, 16 }, { 640, 302, true, 16 } } do
				for _, family in Families.order do
					local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
					w.weather(family, 600)
					w.advance(2)
					local title, words = w.standing("Title"), w.standing("Words")
					t.expect(title).toBe(Families.list[family].weather)
					for _, part in { Families.list[family].name .. " wings", "2x", "+25%" } do
						t.expect(string.find(words, part, 1, true) ~= nil).toBe(true)
					end
					for name, font in { Title = "display", Words = "body" } do
						local text, label = w.standing(name)
						local room = w.Ui.sizeOf(label)
						local bounds = w.Ui.textBounds(text, font, label.TextSize, room.X)
						if label.TextSize < screen[4] or bounds.X > room.X or bounds.Y > room.Y then
							error(`{screen[1]} {family}: "{text}" at {label.TextSize} needs {bounds.X}x{bounds.Y}, has {room.X}x{room.Y}`, 0)
						end
					end
					clean(w)
				end
			end
		end)
	end)
end

-- UiWindow: one window at a time, and pages from other modules.
local Client = require("./helpers/map_client")

return function(t)
	local function start(options)
		options = options or {}
		local played = {}
		local world = Client.new({
			width = options.width or 1280, height = options.height or 662, touch = options.touch,
			stubs = { Sounds = { play = function(name) table.insert(played, name) end } },
		})
		return world, world.load("Ui"), played
	end
	local function under(gui, name)
		for _, child in gui:GetDescendants() do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	local function page(id, order, log)
		return {
			id = id, title = id, art = "coins", order = order,
			show = function(body) table.insert(log, "show " .. id .. " " .. body.Name) end,
			hide = function() table.insert(log, "hide " .. id) end,
		}
	end

	t.describe("Ui.window", function()
		t.it("opens, tells, and closes with its X", function()
			local world, Ui, played = start()
			local window = Ui.window("shop", { title = "Shop", art = "store" })
			local opened, closed = 0, 0
			window.onOpen(function() opened += 1 end)
			window.onClose(function() closed += 1 end)
			t.expect(window.gui.Enabled).toBe(false)
			window.open()
			window.open()
			t.expect(opened).toBe(1)
			t.expect(window.isOpen() and window.gui.Enabled and Ui.anyOpen()).toBe(true)
			t.expect(world.find("WindowDim").Enabled).toBe(true)
			t.expect(under(window.gui, "TitleText").Text).toBe("Shop")
			under(window.gui, "Close").Activated:Fire()
			t.expect(closed).toBe(1)
			t.expect(window.isOpen() or window.gui.Enabled or Ui.anyOpen()).toBe(false)
			t.expect(world.find("WindowDim").Enabled).toBe(false)
			t.expect(played).toEqual({ "ui_open", "ui_close" })
		end)
		t.it("frees the mouse in first person while it is open, and only then", function()
			local world, Ui = start()
			local function modal() -- the buttons that hold the mouse free
				local names = {}
				for _, gui in world.playerGui:GetDescendants() do
					if gui.ClassName == "TextButton" and gui.Modal == true then
						table.insert(names, gui.Name .. (if gui:FindFirstAncestorWhichIsA("ScreenGui").Enabled then "" else " hidden"))
					end
				end
				return names
			end
			local window, other = Ui.window("shop", { title = "Shop" }), Ui.window("lab", { title = "Lab" })
			t.expect(modal()).toEqual({})
			window.open()
			t.expect(modal()).toEqual({ "Close" })
			window.setTitle("Sale")
			t.expect(modal()).toEqual({ "Close" })
			other.open() -- in its place
			t.expect(modal()).toEqual({ "Close" })
			under(other.gui, "Close").Activated:Fire()
			t.expect(modal()).toEqual({})
			window.open()
			t.expect(modal()).toEqual({ "Close" })
			window.close()
			t.expect(modal()).toEqual({})
		end)
		t.it("is the same one for the same name", function()
			local _, Ui = start()
			t.expect(Ui.window("shop", { title = "Shop" }) == Ui.window("shop", { title = "Other" })).toBe(true)
		end)
		t.it("takes the place of another one, and the other way round, without a second sound", function()
			local _, Ui, played = start()
			local window = Ui.window("shop", { title = "Shop" })
			local other = Ui.window("lab", { title = "Lab" })
			window.open()
			other.open()
			t.expect(window.isOpen()).toBe(false)
			t.expect(other.isOpen()).toBe(true)
			window.open()
			t.expect(window.isOpen()).toBe(true)
			t.expect(other.isOpen()).toBe(false)
			t.expect(table.find(played, "ui_close")).toBeNil()
			Ui.closeAll()
			t.expect(Ui.anyOpen()).toBe(false)
		end)
		t.it("has its own size on a phone when it names one, and else as much of its size as there is room", function()
			local function size(props)
				local _, Ui = start({ width = 800, height = 302, touch = true })
				props.title = "Pay"
				local window = Ui.window("pay", props)
				window.open()
				t.expect(Ui.view().kind).toBe("phone")
				return { window.frame.Size.X.Offset, window.frame.Size.Y.Offset }
			end
			t.expect(size({ w = 560, h = 340, phone = { w = 480, h = 270 } })).toEqual({ 480, 270 })
			t.expect(size({ w = 640, h = 560, phone = { w = 600 } })).toEqual({ 600, 296 })
			t.expect(size({ w = 560, h = 340 })).toEqual({ 560, 296 })
		end)
		t.it("stays inside the screen on every kind of screen", function()
			for _, size in { { 1920, 1022 }, { 1280, 662 }, { 780, 332, true }, { 1024, 710, true } } do
				local world, Ui = start({ width = size[1], height = size[2], touch = size[3] })
				local window = Ui.window("shop", { title = "Shop", tabs = true })
				window.open()
				local box = world.box(window.frame)
				t.expect(box.x >= -0.01 and box.x + box.w <= size[1] + 0.01).toBe(true)
				t.expect(box.y >= -58 and box.y + box.h <= size[2] + 0.01).toBe(true)
				local close = world.box(under(window.gui, "Close"))
				t.expect(close.x + close.w <= size[1] and close.y >= -58).toBe(true)
			end
		end)
	end)

	t.describe("Ui.addPage", function()
		t.it("takes pages before and after their window is made", function()
			local _, Ui = start()
			local log = {}
			Ui.addPage("index", page("late", 2, log))
			local window = Ui.window("index", { title = "Index" })
			Ui.addPage("index", page("first", 1, log))
			window.open()
			t.expect(log).toEqual({ "show first Body" })
			t.expect(under(window.gui, "Tab_first") ~= nil and under(window.gui, "Tab_late") ~= nil).toBe(true)
			under(window.gui, "Tab_late").Activated:Fire()
			t.expect(log).toEqual({ "show first Body", "hide first", "show late Body" })
			window.close()
			t.expect(log[4]).toBe("hide late")
			window.open()
			t.expect(log[5]).toBe("show late Body") -- where one was
		end)
		t.it("keeps the words of its tabs beside the window, not under it", function()
			local world, Ui = start()
			local window = Ui.window("index", { title = "Index" })
			Ui.addPage("index", page("Wings", 1, {}))
			Ui.addPage("index", page("Auras", 2, {}))
			window.open()
			for _, id in { "Wings", "Auras" } do
				local words = world.box(under(under(window.gui, "Tab_" .. id), "Text"))
				t.expect(words.x + words.w <= world.box(window.frame).x).toBe(true)
			end
		end)
		t.it("has no tabs for one page", function()
			local _, Ui = start()
			local window = Ui.window("index", { title = "Index" })
			Ui.addPage("index", page("one", 1, {}))
			window.open()
			t.expect(under(window.gui, "Tab_one")).toBeNil()
		end)
		t.it("draws the page again for another screen, not for another state", function()
			local world, Ui = start()
			local log = {}
			local window = Ui.window("index", { title = "Index" })
			Ui.addPage("index", page("one", 1, log))
			window.open()
			Ui.setState({ flying = true })
			t.expect(#log).toBe(1)
			world.resize(1920, 1022)
			t.expect(log).toEqual({ "show one Body", "hide one", "show one Body" })
		end)
		t.it("lives with a page that fails", function()
			local world, Ui = start()
			local window = Ui.window("index", { title = "Index" })
			Ui.addPage("index", { id = "bad", title = "bad", art = "coins", order = 1, show = function() error("no") end, hide = function() error("no") end })
			window.open()
			window.close()
			t.expect(window.isOpen()).toBe(false)
			t.expect(#world.warnings).toBe(2)
			t.expect(#world.errors).toBe(0)
		end)
	end)
end

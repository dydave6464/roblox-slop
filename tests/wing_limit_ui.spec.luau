-- "Full Coins from the Volcanic Planet on" (src/client/LimitNote.luau) in every window that shows or offers a wing from
-- a planet the player has never reached: there, whole, inside its window, and gone once the planet is reached.
local roblox = require("@lune/roblox")

local Client = require("./helpers/map_client")
local cutText = require("./helpers/cut_text")
local Catalog = require("../src/shared/Catalog")
local Profile = require("../src/shared/Profile")

local SIZES = { { 1280, 662 }, { 1024, 710, true }, { 960, 542 }, { 800, 302, true }, { 640, 302, true } }
local NOTE = "Full Coins from the Volcanic Planet on"

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return error("no " .. name)
end

-- The first tile of the grid; it keeps spare cells that do not show.
local function tap(window)
	for _, cell in under(window, "Canvas"):GetChildren() do
		if cell.Visible and cell:FindFirstChild("Tile") then
			cell:FindFirstChild("Tile").Activated:Fire()
			return
		end
	end
	error("no tile")
end

-- name = { modules, wings of the player, open(w), layer }
local WINDOWS = {
	{ "My Wings", { "Inventory" }, { "phoenix" }, function(w)
		w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
	end, "Window_Wings" },
	{ "Your Plot", { "PlotUi" }, { "phoenix" }, function(w)
		w.player.UserId = 7
		local plot = w.newInstance("Model", "Plot")
		w.collection:AddTag(plot, "Plot")
		plot:SetAttribute("OwnerUserId", 7)
		local platform = w.newInstance("Part", "Platform", plot)
		platform.CFrame, platform.Size = roblox.CFrame.new(0, 497, 0), roblox.Vector3.new(56, 2, 36)
		local board = w.newInstance("Part", "Board", plot)
		w.collection:AddTag(board, "PlotPanel")
		w.prompts.PromptTriggered:Fire(w.newInstance("ProximityPrompt", "Prompt", board), w.player)
		w.advance(0.1)
		under(w.find("Window_Plot"), "Plus").Parent.Activated:Fire()
		w.advance(0.1)
		tap(w.find("Window_Plot"))
	end, "Window_Plot" },
	{ "Wing Shop", { "ShopUi" }, {}, function(w)
		w.prompt("WingShop")
	end, "Window_WingShop" },
	{ "Evolve", { "LabUi" }, { "inferno" }, function(w)
		w.prompt("Lab")
		w.advance(0.1)
		tap(w.find("Window_Lab"))
	end, "Window_Lab" },
	{ "Combine", { "LabUi" }, { "inferno", "inferno", "inferno" }, function(w)
		w.prompt("Lab")
		w.advance(0.1)
		under(w.find("Window_Lab"), "Tab_combine").Activated:Fire()
		w.advance(0.1)
		tap(w.find("Window_Lab"))
	end, "Window_Lab" },
	{ "Craft", { "LabUi" }, {}, function(w)
		w.prompt("Lab")
		w.advance(0.1)
		under(w.find("Window_Lab"), "Tab_craft").Activated:Fire()
	end, "Window_Lab" },
	{ "Trade", { "TradeUi" }, {}, function(w)
		w.fire("TradeState", {
			phase = "open", partnerName = "Mia", partnerUserId = 7, incoming = true, revision = 1, mine = {},
			theirs = { { kind = "wing", id = "t1", wingType = "ancient_magma", mutation = "corrupted", stars = 3 } },
			myReady = false, theirReady = false, myConfirmed = false, theirConfirmed = false,
		})
	end, "Window_Trade" },
	{ "The Nomad", { "EventUi" }, {}, function(w)
		w.stand(0, 500, 0)
		w.fire("SpaceEvent", {
			kind = "nomad", visitId = "v1", startsAt = 1000, endsAt = 1400, pos = { x = 0, y = 500, z = 0 },
			offer = { kind = "wing", wingType = "inferno", name = "Inferno Wings", price = 5e9, currency = "coins" },
		})
		w.advance(0.1)
		w.prompt("NomadShip")
	end, "Window_Nomad" },
}

return function(t)
	t.describe("The limit of a wing", function()
		for _, window in WINDOWS do
			for _, size in SIZES do
				t.it(`shows whole in "{window[1]}" at {size[1]}, and goes with the planet`, function()
					local function silent() end
					local w = Client.new({ width = size[1], height = size[2], touch = size[3], stubs = {
						Sounds = { play = silent, playAt = silent, attach = silent },
					} })
					w.load("State").start()
					for _, name in window[2] do
						w.spawn(w.load(name).start)
					end
					local p = Profile.new()
					for i, wingType in window[3] do
						table.insert(p.wings, { id = "w" .. i + 1, wingType = wingType, mutation = "corrupted", stars = if #window[3] == 3 then 1 else 3 })
					end
					if window[1] == "My Wings" then
						p.equippedWing = "w2"
					end
					w.fire("Profile", p)
					window[4](w)
					w.advance(0.2)
					local gui = w.find(window[5])
					local function notes()
						local out = {}
						for _, label in gui:GetDescendants() do
							if label.ClassName == "TextLabel" and string.find(label.Text, "Full Coins from the ", 1, true) then
								table.insert(out, label)
							end
						end
						return out
					end
					local shown = notes()
					if #shown == 0 then
						local words = {}
						for _, label in gui:GetDescendants() do
							if label.ClassName == "TextLabel" then
								table.insert(words, label.Text)
							end
						end
						error("not there: " .. table.concat(words, " | "))
					end
					local body = w.box(w.find(window[5], "Root", "Window", "Body"))
					local volcanic = 0
					for _, label in shown do
						volcanic += if string.find(label.Text, NOTE, 1, true) then 1 else 0
						t.expect(label.TextSize >= if size[1] < 900 then 16 else 18).toBe(true)
						local box = w.box(label)
						if box.y < body.y - 0.5 or box.y + box.h > body.y + body.h + 0.5 then
							error(`outside: {box.y} {box.h} in {body.y} {body.h}`)
						end
					end
					t.expect(volcanic).toBe(1)
					t.expect(table.concat(cutText(w, gui), "; ")).toBe("")
					for id in Catalog.planets do
						p.unlocked[id] = true
					end
					w.fire("Profile", p)
					w.advance(0.2)
					t.expect(#notes()).toBe(0)
					t.expect(table.concat(cutText(w, gui), "; ")).toBe("")
					t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
				end)
			end
		end
	end)
end

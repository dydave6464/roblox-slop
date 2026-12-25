-- Pictures of wings in every window: the new models as soon as their meshes are here, and only those drawn again.
local roblox = require("@lune/roblox")

local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/map_client")
local Profile = require("../src/shared/Profile")

local function under(gui, name)
	for _, part in gui:GetDescendants() do
		if part.Name == name then
			return part
		end
	end
	return error("no " .. name)
end

local function owner()
	local p = Profile.new()
	for i, wingType in { "fire", "fire", "void", "phoenix" } do
		table.insert(p.wings, { id = "w" .. i + 1, wingType = wingType, mutation = "normal", stars = 0 })
	end
	p.book[Bonus.bookKey("fire", "normal")] = true
	p.plot = { ["1"] = "w2" }
	p.coins = 1e9
	return p
end


-- window: { modules, open(w), its layer, a wing that shows in it }
local WINDOWS = {
	["My Wings"] = { { "Inventory" }, function(w)
		w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
	end, "Window_Wings", "fire" },
	["Book"] = { { "BookUi", "Inventory" }, function(w)
		w.find("HudButtons", "Root", "Hud_inventory").Activated:Fire()
		w.advance(0.1)
		under(w.find("Window_Wings"), "Tab_book").Activated:Fire()
	end, "Window_Wings", "starter" },
	["Wing Shop"] = { { "ShopUi" }, function(w)
		w.prompt("WingShop")
	end, "Window_WingShop", "fire" },
	["Wing Lab"] = { { "LabUi" }, function(w)
		w.prompt("Lab")
	end, "Window_Lab", "fire" },
	["Your Plot"] = { { "PlotUi" }, function(w)
		w.player.UserId = 7
		local plot = w.newInstance("Model", "Plot")
		w.collection:AddTag(plot, "Plot")
		plot:SetAttribute("OwnerUserId", 7)
		local platform = w.newInstance("Part", "Platform", plot)
		platform.CFrame, platform.Size = roblox.CFrame.new(0, 497, 0), roblox.Vector3.new(56, 2, 36)
		local board = w.newInstance("Part", "Board", plot)
		w.collection:AddTag(board, "PlotPanel")
		w.prompts.PromptTriggered:Fire(w.newInstance("ProximityPrompt", "Prompt", board), w.player)
	end, "Window_Plot", "fire" },
	["Trade"] = { { "TradeUi" }, function(w)
		w.fire("TradeState", {
			phase = "open", partnerName = "Mia", partnerUserId = 7, incoming = true, revision = 1,
			mine = { { kind = "wing", id = "w2", wingType = "fire", mutation = "normal", stars = 0 } },
			theirs = { { kind = "wing", id = "t1", wingType = "phoenix", mutation = "shiny", stars = 1 } },
			myReady = false, theirReady = false, myConfirmed = false, theirConfirmed = false,
		})
	end, "Window_Trade", "phoenix" },
	["Reward"] = { { "BossFx" }, function(w)
		w.fire("BossRewards", { bossId = next(Catalog.bosses), share = 1, coins = 5, wing = { wingType = "fire", mutation = "charged" } })
		w.advance(2)
	end, "Window_BossRewards", "fire" },
	["Store"] = { { "StoreUi" }, function(w)
		w.load("StoreUi").open()
	end, "Window_Store", "nebula" },
}

return function(t)
	t.describe("Pictures of wings", function()
		local function start(modules, size)
			local function silent() end
			local w = Client.new({
				width = size[1], height = size[2], touch = size[3],
				stubs = { Sounds = { play = silent, playAt = silent, setBoss = silent }, FightController = { isFighting = function()
					return false
				end } },
			})
			w.answer = function()
				return { packs = {}, passes = {} }
			end
			-- each model knows of which wing it is and whether it is one of plain parts
			w.meshes = {}
			local function model(wingType, plain)
				local made = w.newInstance("Model", "Wings")
				made:SetAttribute("Of", wingType)
				made:SetAttribute("Plain", plain)
				made.props.GetBoundingBox = function()
					return roblox.CFrame.new(), roblox.Vector3.new(12, 8, 3)
				end
				made.props.PivotTo = silent
				made.props.Clone = function()
					return model(wingType, plain)
				end
				return made
			end
			w.wingModel = function(wingType)
				return model(wingType, not w.meshes[wingType])
			end
			w.load("State").start()
			for _, name in modules do
				w.load(name).start()
			end
			w.profile = owner()
			w.fire("Profile", w.profile)
			return w
		end
		-- the wings that show in the window: how many pictures of each, and whether plain ones are among them
		local function shown(gui)
			local count, plain, empty = {}, {}, 0
			for _, view in gui:GetDescendants() do
				if view.ClassName == "ViewportFrame" and view.Parent.Name ~= "GunPicture" then
					local model = view:FindFirstChildOfClass("Model")
					if model and model:GetAttribute("Of") then
						local of = model:GetAttribute("Of")
						count[of] = (count[of] or 0) + 1
						plain[of] = plain[of] or model:GetAttribute("Plain")
					elseif not model then
						empty += 1
					end
				end
			end
			return count, plain, empty
		end
		local function draw(w)
			for _ = 1, 60 do
				w.heartbeat:Fire(1 / 60)
			end
		end

		for name, window in WINDOWS do
			for _, size in { { 1280, 662 }, { 640, 302, true } } do
				t.it(`show the new model in "{name}" at {size[1]}, and draw no other wing again`, function()
					local w = start(window[1], size)
					window[2](w)
					w.advance(0.1)
					draw(w)
					local gui, of = w.find(window[3]), window[4]
					local before, plain, empty = shown(gui)
					t.expect(empty).toBe(0)
					t.expect((before[of] or 0) >= 1).toBe(true)
					t.expect(plain[of]).toBe(true)

					local asked = table.clone(w.pictures)
					w.meshes[of] = true
					w.wingsArrived(of)
					draw(w)
					local after, still = shown(gui)
					t.expect(after).toEqual(before)
					t.expect(still[of]).toBe(false)
					for other, times in w.pictures do
						t.expect(times - (asked[other] or 0) > 0).toBe(other == of)
					end
					t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
				end)
			end
		end

		t.it("ask for nothing while no window shows them", function()
			local w = start({ "ShopUi", "LabUi", "TradeUi" }, { 1280, 662 })
			draw(w)
			local asked = table.clone(w.pictures)
			w.meshes.phoenix = true
			w.wingsArrived("phoenix")
			draw(w)
			t.expect(w.pictures).toEqual(asked)
		end)
	end)
end

-- The Star Heart as a whole: the real Arena, Mining and Flight, players who swing at it, and what they get. Its
-- parts are checked at the end as StarHeartBuilder makes them.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Gather = require("../src/shared/Gather")
local GatherPaid = require("../src/shared/GatherPaid")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Space = require("./helpers/space")
local Spins = require("../src/shared/Spins")
local StarHeartRules = require("../src/shared/StarHeartRules")
local World = require("./helpers/world")

local V, CF = roblox.Vector3, roblox.CFrame
local spec = Layout.starArena
local MIDDLE = V.new(spec.center.x, spec.floorY, spec.center.z)

local function fakeNode()
	local attributes, size = {}, StarHeartRules.SIZE
	local node = {
		CFrame = CF.new(MIDDLE + V.new(0, size.y / 2, 0)), Size = V.new(size.x, size.y, size.z), CanCollide = true, CanQuery = true,
		attributes = attributes, tags = {}, Destroying = { Connect = function() end },
	}
	function node.IsA(_, class)
		return class == "BasePart"
	end
	function node.IsDescendantOf()
		return node.Parent ~= nil
	end
	function node.GetDescendants()
		return {}
	end
	function node.FindFirstChild() end
	function node.GetAttribute(_, name)
		return attributes[name]
	end
	function node.SetAttribute(_, name, value)
		attributes[name] = value
	end
	function node.Destroy()
		node.Parent, node.destroyed = nil, true
	end
	return node
end

-- count players stand round the middle, `away` studs from it, when it grows
local function setup(count, profiles, away)
	local s = Space.new()
	local w = s.w
	w.Data.saveNow = function()
		return true
	end
	local shared = s.services.ReplicatedStorage.Shared
	shared.Gather, shared.GatherPaid, shared.Spins, shared.StarHeartRules = Gather, GatherPaid, Spins, StarHeartRules
	local collection = s.services.CollectionService
	collection.HasTag = function(_, node, tag)
		return node.tags ~= nil and node.tags[tag] == true
	end
	collection.AddTag = function(_, node, tag)
		node.tags[tag] = true
	end
	collection.RemoveTag = function(_, node, tag)
		node.tags[tag] = nil
	end
	collection.GetInstanceAddedSignal = function()
		return { Connect = function() end }
	end
	s.siblings.Fights = { planetOf = function() end }
	s.siblings.Boss = { fights = function()
		return {}
	end }
	s.siblings.Places = { isCarrying = function()
		return false
	end }
	s.siblings.Meditation = { stop = function() end }
	s.siblings.StarHeartBuilder = { build = function()
		s.node = fakeNode()
		return s.node
	end }
	local more = {
		workspace = {
			GetAttribute = function() end,
			GetServerTimeNow = function()
				return w.now
			end,
		},
		typeof = function()
			return "Instance"
		end,
		Random = { new = function()
			return { NextNumber = function()
				return 0.99
			end, NextInteger = function(_, _, b)
				return b
			end }
		end },
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
	}
	for _, name in { "Mining", "Arena", "StarHeart" } do
		s.siblings[name] = s.load(name, more)
	end
	s.event = Gather.next(w.time(), "star_heart")
	w.advance(s.event.startsAt - w.time() - 100)
	s.start()
	s.siblings.Mining.start()
	s.siblings.StarHeart.start()
	s.siblings.Arena.start()
	s.players = {}
	for i = 1, count do
		local a = i / count * 2 * math.pi
		local newPlayer = w.newPlayer
		w.newPlayer = function(id)
			local p, attributes = newPlayer(id), {}
			p.DisplayName = "Player " .. id
			p.GetAttribute = function(_, name)
				return attributes[name]
			end
			p.SetAttribute = function(_, name, value)
				attributes[name] = value
			end
			return p
		end
		s.players[i] = s.join(MIDDLE + V.new(math.cos(a) * (away or 14), 3, math.sin(a) * (away or 14)), profiles and profiles[i])
		w.newPlayer = newPlayer
	end
	w.advance(s.event.startsAt - w.time() + 1)
	-- everybody in `who` swings for so many seconds
	function s.mine(who, seconds)
		for _ = 1, math.floor(seconds / 0.43) do
			for _, p in who do
				s.handlers.MineHit(p, s.node)
			end
			w.advance(0.43)
		end
	end
	function s.count(name)
		local n = 0
		for _, f in s.fired do
			n += if f.name == name then 1 else 0
		end
		return n
	end
	return s
end

return function(t)
	local function coins(s)
		local out = {}
		for i, p in s.players do
			out[i] = s.profiles[p].coins
		end
		return out
	end

	t.describe("The Star Heart", function()
		t.it("grows at its time, is mined by all, pays pieces and the whole, each once, and is gone", function()
			local s = setup(3)
			t.expect(s.node.tags).toEqual({ OreNode = true, StarHeart = true })
			local minute = Economy.activePerMinute(Profile.new())
			s.mine(s.players, 24)
			t.expect(s.node.attributes.Stage).toBe(1)
			t.expect(s.node.attributes.Together).toBe(3)
			t.expect(s.node.attributes.Left < 0.75 and s.node.attributes.Left > 0.5).toBe(true)
			t.expect(coins(s)).toEqual({ math.floor(minute), math.floor(minute), math.floor(minute) })
			s.mine(s.players, 80)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(s.node.tags.OreNode).toBeNil()
			t.expect(s.siblings.Arena.current()).toBeNil()
			local each = 3 * math.floor(minute) + math.floor(4 * minute)
			t.expect(coins(s)).toEqual({ each, each, each })
			local lucky = 0
			for _, p in s.players do
				local profile = s.profiles[p]
				t.expect(profile.minerals).toEqual({ [Catalog.planets.crystal.minerals.special] = 5 })
				t.expect(profile.energy.crystal).toBe(3)
				t.expect(profile.spins).toBe(1)
				lucky += profile.fragments.crystal or 0
			end
			t.expect(lucky).toBe(1)
			t.expect(s.count("StarHeartPaid")).toBe(3)
			t.expect(s.toAll[#s.toAll - 1].name).toBe("Notify") -- the last one: the event is over
			t.expect(string.find(s.toAll[#s.toAll - 1].args[1], "Player 3 found a blueprint fragment", 1, true) ~= nil).toBe(true)
			-- mining on changes nothing
			s.mine(s.players, 6)
			t.expect(coins(s)).toEqual({ each, each, each })
			t.expect(s.node.destroyed).toBe(true)
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
			t.expect(table.concat(s.w.warnings, "; ")).toBe("")
		end)

		t.it("counts for no quest", function()
			local s = setup(1)
			s.mine(s.players, 125)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(#s.w.progress).toBe(0)
		end)

		t.it("counts each hit the same, whatever the pickaxe and with a full backpack", function()
			local strong = Profile.new()
			strong.unlocked.volcanic, strong.pickaxe = true, "magma_drill"
			strong.minerals.quartz = 100000
			local s = setup(2, { strong })
			s.mine(s.players, 30)
			local left = s.node.attributes.Left
			local other = setup(2)
			other.mine(other.players, 30)
			t.expect(other.node.attributes.Left).toBe(left)
			s.mine(s.players, 90)
			t.expect(strong.minerals.quartz).toBe(100000)
			t.expect(strong.energy.volcanic).toBe(3)
			t.expect(strong.coins > s.profiles[s.players[2]].coins).toBe(true)
		end)

		t.it("lets nobody hit faster, from afar, in a fight or defeated", function()
			local s = setup(1)
			local p = s.players[1]
			for _ = 1, 200 do
				s.handlers.MineHit(p, s.node)
			end
			s.w.advance(1)
			t.expect(s.node.attributes.Left > 0.98).toBe(true)
			s.Flight.teleport(p, CF.new(MIDDLE + V.new(60, 3, 0)))
			s.mine(s.players, 20)
			t.expect(s.node.attributes.Left > 0.98).toBe(true)
			s.Flight.teleport(p, CF.new(MIDDLE + V.new(14, 3, 0)))
			p.Character:SetAttribute("Fighting", "crystal")
			s.mine(s.players, 20)
			t.expect(s.node.attributes.Left > 0.98).toBe(true)
			p.Character:SetAttribute("Fighting", nil)
			s.defeat(p)
			s.mine(s.players, 20)
			t.expect(s.node.attributes.Left > 0.98).toBe(true)
			t.expect(s.profiles[p].coins).toBe(0)
		end)

		t.it("leaves the pieces' Coins when it is not broken in time, and says so", function()
			local s = setup(1)
			s.mine(s.players, 60)
			local before = s.profiles[s.players[1]].coins
			t.expect(before > 0).toBe(true)
			s.w.advance(200)
			t.expect(s.node.attributes.Gone).toBe(true)
			t.expect(s.node.attributes.Broken).toBeNil()
			t.expect(s.node.destroyed).toBe(true)
			t.expect(s.profiles[s.players[1]].coins).toBe(before)
			t.expect(s.profiles[s.players[1]].spins).toBe(0)
			local told = s.told(s.players[1], "Notify")
			t.expect(string.find(told[#told], "is gone", 1, true) ~= nil).toBe(true)
		end)

		t.it("pays nothing to who did too little, and nothing for a piece to who had stopped", function()
			local s = setup(3)
			local a, b, idle = s.players[1], s.players[2], s.players[3]
			s.mine({ idle }, 1)
			s.mine({ a, b }, 130)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(s.profiles[idle].coins).toBe(0)
			t.expect(s.profiles[idle].spins).toBe(0)
			t.expect(s.profiles[a].coins > 0).toBe(true)
		end)

		t.it("does not pay a second time for the same event, as after a change of the server", function()
			local before = Profile.new()
			local event = Gather.next(1_700_000_000, "star_heart")
			before.gathered = { event.id, event.id .. "_p1" }
			local s = setup(2, { before })
			t.expect(s.event.id).toBe(event.id)
			s.mine(s.players, 125)
			t.expect(s.node.attributes.Broken).toBe(true)
			local minute = math.floor(Economy.activePerMinute(Profile.new()))
			t.expect(before.coins).toBe(2 * minute) -- the two other pieces
			t.expect(before.spins).toBe(0)
			t.expect(s.profiles[s.players[2]].fragments.crystal).toBe(1) -- the lucky one is one who was paid
		end)

		-- What one was told that has `text` in it.
		local function heard(s, player, text)
			local n = 0
			for _, said in s.told(player, "Notify") do
				n += if string.find(said, text, 1, true) then 1 else 0
			end
			return n
		end

		t.it("pays who has worked and was defeated or went away", function()
			local s = setup(3)
			s.mine(s.players, 90)
			s.Flight.teleport(s.players[1], CF.new(0, 504, 0))
			s.defeat(s.players[2])
			s.w.advance(1)
			s.mine({ s.players[3] }, 60)
			t.expect(s.node.attributes.Broken).toBe(true)
			for _, p in s.players do
				t.expect(s.profiles[p].spins).toBe(1)
			end
			t.expect(table.concat(s.w.warnings, "; ")).toBe("")
		end)

		t.it("pays who left after their work when they are back on this server, once, with the pieces they had earned", function()
			local s = setup(2)
			local stays, goes = s.players[1], s.players[2]
			local minute = math.floor(Economy.activePerMinute(Profile.new()))
			s.mine(s.players, 33)
			local profile = s.profiles[goes]
			t.expect(profile.coins).toBe(minute) -- the first piece
			s.w.leave(goes)
			s.profiles[goes] = nil
			s.mine({ stays }, 15) -- the second one breaks off while they still count as at work
			t.expect(s.node.attributes.Stage).toBe(2)
			s.mine({ stays }, 80)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(profile.spins).toBe(0)
			local back = s.join(nil, nil, goes)
			s.loaded(back, profile)
			s.w.advance(1)
			t.expect(profile.spins).toBe(1)
			t.expect(profile.energy.crystal).toBe(3)
			t.expect(profile.coins).toBe(2 * minute + math.floor(4 * Economy.activePerMinute(Profile.new())))
			t.expect(#s.told(back, "StarHeartPaid")).toBe(1)
			t.expect(heard(s, back, "Mine a little more")).toBe(0)
			-- and once more
			local coins = profile.coins
			s.w.leave(back)
			s.profiles[back] = nil
			s.loaded(s.join(nil, nil, goes), profile)
			s.w.advance(1)
			t.expect(profile.coins).toBe(coins)
			t.expect(table.concat(s.w.warnings, "; ")).toBe("")
		end)

		t.it("pays one that the Core has called like one of the timetable, also who left, once in its hour", function()
			local s = setup(2)
			local stays, goes = s.players[1], s.players[2]
			s.mine(s.players, 125)
			t.expect(s.profiles[goes].spins).toBe(1)
			local extra = s.siblings.Arena.extra("star_heart")
			s.w.advance(extra.startsAt - s.w.time() + 1)
			t.expect(s.siblings.Arena.current().id).toBe(extra.id)
			s.mine(s.players, 60)
			local profile = s.profiles[goes]
			s.w.leave(goes)
			s.profiles[goes] = nil
			s.mine({ stays }, 100)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(s.profiles[stays].spins).toBe(2)
			t.expect(profile.spins).toBe(1)
			t.expect(table.find(s.profiles[stays].gathered, extra.id) ~= nil).toBe(true)
			profile.spins = Spins.MOST -- no room for one more: the rest comes all the same
			local energy = profile.energy.crystal
			local back = s.join(nil, nil, goes)
			s.loaded(back, profile)
			s.w.advance(1)
			t.expect(profile.spins).toBe(Spins.MOST)
			t.expect(profile.energy.crystal).toBe(energy + 3)
			t.expect(#s.told(back, "StarHeartPaid")).toBe(1)
			-- another server's in the same hour has the same id
			t.expect(Gather.extra("star_heart", extra.opensAt).id).toBe(extra.id)
			t.expect(s.siblings.Arena.paid(stays, extra.id)).toBe(false)
			t.expect(table.concat(s.w.warnings, "; ") .. table.concat(s.w.errors, "; ")).toBe("")
		end)

		t.it("pays who is back but whose data is still loading when it breaks, and says so", function()
			local s = setup(2)
			local stays, goes = s.players[1], s.players[2]
			s.mine(s.players, 60)
			local profile = s.profiles[goes]
			s.w.leave(goes)
			s.profiles[goes] = nil
			s.mine({ stays }, 15)
			local back = s.join(nil, nil, goes)
			s.mine({ stays }, 30)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(heard(s, back, "Mine a little more")).toBe(0)
			t.expect(heard(s, back, "as soon as your data is loaded")).toBe(1)
			t.expect(profile.spins).toBe(0)
			s.loaded(back, profile)
			s.w.advance(1)
			t.expect(profile.spins).toBe(1)
			t.expect(#s.told(back, "StarHeartPaid")).toBe(1)
		end)

		t.it("keeps an owed reward for about an hour, then drops it", function()
			for minutes, spins in { [50] = 1, [65] = 0 } do
				local s = setup(2)
				local stays, goes = s.players[1], s.players[2]
				s.mine(s.players, 40)
				local profile = s.profiles[goes]
				s.w.leave(goes)
				s.profiles[goes] = nil
				s.mine({ stays }, 90)
				t.expect(s.node.attributes.Broken).toBe(true)
				s.w.advance(minutes * 60)
				local coins = profile.coins
				s.loaded(s.join(nil, nil, goes), profile)
				s.w.advance(1)
				t.expect(`{minutes} min: {profile.spins} {profile.coins > coins}`).toBe(`{minutes} min: {spins} {spins == 1}`)
				t.expect(table.concat(s.w.warnings, "; ")).toBe("")
			end
		end)

		t.it("can still be broken by one who begins with their first hit in the second half of its time", function()
			local s = setup(1)
			s.w.advance(150)
			s.mine(s.players, 85)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(s.profiles[s.players[1]].spins).toBe(1)
		end)

		t.it("does not pay later what another server has paid already, nor who did too little", function()
			local s = setup(3)
			local stays, goes, idle = s.players[1], s.players[2], s.players[3]
			s.mine({ idle }, 1)
			s.mine({ stays, goes }, 60)
			local kept = {}
			for _, p in { goes, idle } do
				kept[p] = s.profiles[p]
				s.w.leave(p)
				s.profiles[p] = nil
			end
			s.mine({ stays }, 80)
			t.expect(s.node.attributes.Broken).toBe(true)
			GatherPaid.take(kept[goes], s.event.id)
			local spins = kept[goes].spins
			for _, p in { goes, idle } do
				s.loaded(s.join(nil, nil, p), kept[p])
			end
			s.w.advance(1)
			t.expect(kept[goes].spins).toBe(spins)
			t.expect(kept[idle].spins).toBe(0)
			t.expect(kept[idle].coins).toBe(0)
		end)

		t.it("puts whoever stands in the middle beside it when it grows", function()
			local s = setup(1, nil, 0)
			local at = s.at(s.players[1])
			t.expect(V.new(at.X - MIDDLE.X, 0, at.Z - MIDDLE.Z).Magnitude).toBeCloseTo(14, 0.1)
			s.mine(s.players, 5)
			t.expect(s.node.attributes.Left < 1).toBe(true)
		end)

		t.it("holds with twelve for the whole time", function()
			local s = setup(12)
			s.mine(s.players, 125)
			t.expect(s.node.attributes.Broken).toBe(true)
			t.expect(s.count("StarHeartPaid")).toBe(12)
			t.expect(s.node.attributes.Together).toBe(12)
		end)
	end)

	t.describe("StarHeartBuilder", function()
		local w = World.build()
		t.it("has the named parts, few, and only the node can be hit", function()
			local node = w.load("StarHeartBuilder").build()
			local model = node:FindFirstChild("StarHeart")
			t.expect(node.Size.Y).toBe(StarHeartRules.SIZE.y)
			t.expect(node.CFrame.Position.Y - node.Size.Y / 2).toBeCloseTo(spec.floorY, 1e-3)
			for _, name in { "Heart", "Piece1", "Piece2", "Piece3", "Crack" } do
				t.expect(model:FindFirstChild(name) ~= nil).toBe(true)
			end
			local parts, top = 0, 0
			for _, d in node:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
					top = math.max(top, d.CFrame.Position.Y - spec.floorY)
					t.expect(d.Anchored and not d.CanCollide and not d.CanQuery).toBe(true)
				end
			end
			t.expect(parts < 160).toBe(true)
			t.expect(top > 30 and top < 42).toBe(true)
		end)

		t.it("puts the imported model in its place by itself: no rig, foot in the floor, front to the way in", function()
			local own = World.build()
			local builder = own.load("StarHeartBuilder")
			local new = roblox.Instance.new
			local function child(class, name, parent)
				local one = new(class)
				one.Name, one.Parent = name, parent
				return one
			end
			-- as tools/import_models.py leaves it, somewhere in the storage and leaning to one side
			local assets = child("Folder", "StoreAssets", getfenv(builder.build).game:GetService("ServerStorage"))
			local model = child("Model", "star_heart", assets)
			local at = V.new(50, 3, -70)
			local root = child("Part", "Root", model)
			root.Size, root.Transparency, root.Anchored, root.CFrame = V.new(1, 1, 1), 1, true, CF.new(at + V.new(0, 20, 0))
			local source = {
				Heart = { V.new(2, 16, -2), V.new(33, 32, 30) }, Piece1 = { V.new(-8, 27, -2), V.new(24, 25, 13) }, Piece2 = { V.new(11, 17, 5), V.new(30, 24, 27) },
				Piece3 = { V.new(-13, 9, 4), V.new(30, 18, 26) }, Crack = { V.new(-1, 16, 1), V.new(39, 31, 27) },
				Crack_Deep = { V.new(-1, 14, 0), V.new(26, 27, 19) }, Crack_Tip = { V.new(-1, 21, 1), V.new(45, 28, 30) },
			}
			for name, box in source do
				local part = child("MeshPart", name, model)
				part.CFrame, part.Size, part.CanQuery = CF.new(at + box[1]), box[2], true
				local motor = child("Motor6D", name, root)
				motor.Part0, motor.Part1 = root, part
			end
			local node = builder.build()
			local placed = node:FindFirstChild("StarHeart")
			local front = V.new(spec.pad.x - spec.center.x, 0, spec.pad.z - spec.center.z).Unit
			local right = front:Cross(V.new(0, 1, 0))
			local count = 0
			for _, d in placed:GetDescendants() do
				t.expect(d.ClassName).toBe("MeshPart")
				count += 1
				local box = source[d.Name]
				local want = MIDDLE + right * box[1].X - front * box[1].Z + V.new(0, box[1].Y - 1, 0)
				t.expect((d.CFrame.Position - want).Magnitude < 0.05).toBe(true)
				t.expect(d.Anchored and not d.CanCollide and not d.CanQuery and d.Transparency == 0).toBe(true)
			end
			t.expect(count).toBe(7)
			t.expect(#model:GetChildren()).toBe(8) -- the stored one stays as it was
			t.expect(node:FindFirstChild("Rubble")).toBeNil()
		end)
	end)
end

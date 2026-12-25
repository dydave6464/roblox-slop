-- The pickaxe on a character, in src/server/Mining.luau as it is: it stays in the hand when the avatar's
-- own body parts replace the first ones, which happens in the same moment as the spawn.
local roblox = require("@lune/roblox")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local MineRules = require("../src/shared/MineRules")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")
local Rig = require("./helpers/rig")
local Rules = require("../src/shared/Rules")

local function setup()
	local w = Fakes.new()
	local s = { w = w }
	local world = Rig.instance("Workspace", "Workspace")
	local never = { Connect = function() end }
	local player = { Character = nil, CharacterAdded = Rig.signal() }
	local profile = Profile.new()
	s.profile = profile
	local Instance = { new = function(class)
		return Rig.instance(class)
	end }
	local Mining = w.load("src/server/Mining.luau", {
		CollectionService = {
			GetTagged = function()
				return {}
			end,
			GetInstanceAddedSignal = function()
				return never
			end,
		},
		Players = {
			GetPlayers = function()
				return { player }
			end,
			PlayerAdded = never,
			PlayerRemoving = never,
		},
		ReplicatedStorage = {
			Shared = { Catalog = Catalog, Rules = Rules, MineRules = MineRules, PickaxeLooks = PickaxeLooks },
			FindFirstChild = function() end,
		},
	}, {
		workspace = world,
		Instance = Instance,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Random = { new = function() end },
		script = {
			Parent = {
				Data = {
					get = function()
						return profile
					end,
					onLoaded = function() end,
					onChanged = function(f)
						s.changed = f
					end,
				},
				Remotes = { on = function() end, event = function() end },
			},
		},
	})
	Mining.start()
	s.character = Rig.character("AnimationConstraint", world)
	function s.character.WaitForChild(self, name)
		return self:FindFirstChild(name)
	end
	player.Character = s.character
	player.CharacterAdded.Fire(s.character)
	s.player = player
	function s.pickaxes()
		local found = {}
		for _, child in s.character:GetChildren() do
			if child.Name == "Pickaxe" then
				table.insert(found, child)
			end
		end
		return found
	end
	function s.held()
		local all = s.pickaxes()
		return #all == 1 and all[1]:FindFirstChild("PickaxeGrip", true).Part0 == s.character:FindFirstChild("RightHand")
	end
	return s
end

return function(t)
	t.describe("The pickaxe on a character", function()
		t.it("is in the hand", function()
			t.expect(setup().held()).toBe(true)
		end)
		t.it("has its head on the haft by fixed offsets, which survive that the haft is put into the hand", function()
			local pickaxe = setup().pickaxes()[1]
			local handle, heads = pickaxe:FindFirstChild("Handle"), 0
			for _, d in pickaxe:GetDescendants() do
				t.expect(d.ClassName == "WeldConstraint").toBe(false)
				if d.ClassName == "Weld" and d.Name ~= "PickaxeGrip" then
					heads += 1
					t.expect(d.Part0 == handle).toBe(true)
					t.expect(d.C0.Position.Y).toBeCloseTo(1.4, 1e-5)
				end
			end
			t.expect(heads).toBe(3)
		end)
		t.it("goes over into a hand that replaces the first", function()
			local s = setup()
			s.character:FindFirstChild("RightHand"):Destroy()
			Rig.instance("MeshPart", "RightHand", s.character)
			s.w.advance(0.1)
			t.expect(s.held()).toBe(true)
			t.expect(s.w.errors).toEqual({})
		end)
		t.it("is not made anew when the profile changes, but for a new tier", function()
			local s = setup()
			local first = s.pickaxes()[1]
			s.changed(s.player)
			t.expect(s.pickaxes()[1] == first).toBe(true)
			s.profile.pickaxe = "iron"
			s.changed(s.player)
			t.expect(s.pickaxes()[1] == first).toBe(false)
			t.expect(s.held()).toBe(true)
		end)
	end)
end

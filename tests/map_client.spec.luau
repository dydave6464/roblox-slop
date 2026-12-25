-- The fake client itself: tags and what hears about them.
local Client = require("./helpers/map_client")

return function(t)
	t.describe("Fake client: tags", function()
		t.it("knows tagged things and tells when one comes or goes", function()
			local w = Client.new({})
			local tags = w.collection
			local log = {}
			tags:GetInstanceAddedSignal("Cube"):Connect(function(thing) table.insert(log, "+" .. thing.Name) end)
			tags:GetInstanceRemovedSignal("Cube"):Connect(function(thing) table.insert(log, "-" .. thing.Name) end)
			local a, b = w.newInstance("Part", "A"), w.newInstance("Part", "B")
			tags:AddTag(a, "Cube")
			tags:AddTag(a, "Cube")
			tags:AddTag(b, "Cube")
			tags:AddTag(b, "Other")
			t.expect(#tags:GetTagged("Cube")).toBe(2)
			t.expect(tags:HasTag(b, "Cube") and tags:HasTag(b, "Other")).toBe(true)
			tags:RemoveTag(a, "Cube")
			b:Destroy()
			t.expect(#tags:GetTagged("Cube") + #tags:GetTagged("Other")).toBe(0)
			t.expect(table.concat(log, " ")).toBe("+A +B -A -B")
		end)
		t.it("uses the prompt of a thing with several tags", function()
			local w = Client.new({})
			local has
			w.prompts.PromptTriggered:Connect(function(prompt)
				has = w.collection:HasTag(prompt.Parent, "Shop") and w.collection:HasTag(prompt.Parent, "Gate") and not w.collection:HasTag(prompt.Parent, "Lab")
			end)
			w.prompt({ "Shop", "Gate" })
			t.expect(has).toBe(true)
		end)
	end)
end

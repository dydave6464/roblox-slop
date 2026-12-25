-- BossBurst run on real (Lune) instances: the pieces fly from where this client sees them, once,
-- and nothing is left behind.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local CF, V3 = roblox.CFrame, roblox.Vector3

local function new(class, name, parent)
	local inst = roblox.Instance.new(class)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function signal()
	local s = { handlers = {}, count = 0 }
	function s:Connect(fn)
		local connection = {}
		self.handlers[connection] = fn
		self.count += 1
		function connection.Disconnect()
			if self.handlers[connection] then
				self.handlers[connection] = nil
				self.count -= 1
			end
		end
		return connection
	end
	function s:fire(...)
		for _, fn in table.clone(self.handlers) do
			fn(...)
		end
	end
	return s
end

local arrivals = {} -- [model] = signal: something came into it
local attributeSignals = {} -- [model] = signal
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(inst)
	attributeSignals[inst] = attributeSignals[inst] or signal()
	return attributeSignals[inst]
end)

roblox.implementProperty("Model", "DescendantAdded", function(model)
	arrivals[model] = arrivals[model] or signal()
	return arrivals[model]
end)

local function guardian()
	local model = new("Model", "Guardian_crystal", nil)
	local root = new("Part", "Root", model)
	root.Anchored = true
	root.CFrame = CF.new(0, 20, -50)
	model.PrimaryPart = root
	local torso, arm = new("MeshPart", "Torso", model), new("MeshPart", "LeftArm", model)
	torso.CFrame, arm.CFrame = CF.new(0, 22, -50), CF.new(-30, 45, -50) * CF.Angles(1, 0, 0)
	for part0, part1 in { [root] = torso, [torso] = arm } do
		part1.Anchored, part1.Transparency = false, 0
		local motor = new("Motor6D", part1.Name, part0)
		motor.Part0, motor.Part1 = part0, part1
	end
	new("PointLight", "Glow", arm)
	return model
end

local function world(existing)
	local w = { now = 500, tweens = {}, delayed = {}, added = signal(), removed = signal() }
	local space = new("Folder", "Workspace", nil)
	w.space = space
	w.camera = { CFrame = CF.new(0, 0, 0) }
	w.gui = { ReducedMotionEnabled = false }
	if existing then
		existing.Parent = space
	end
	local services = {
		GuiService = w.gui,
		TweenService = {
			Create = function(_, inst, info, goal)
				local tween = { inst = inst, seconds = info, goal = goal }
				function tween.Play()
					tween.from, tween.playing = if inst:IsA("BasePart") then inst.CFrame else nil, true
				end
				function tween.Cancel()
					tween.playing = false
				end
				table.insert(w.tweens, tween)
				return tween
			end,
		},
	}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		workspace = setmetatable({
			ChildAdded = w.added,
			ChildRemoved = w.removed,
			CurrentCamera = w.camera,
			GetServerTimeNow = function()
				return w.now
			end,
			GetChildren = function()
				return space:GetChildren()
			end,
		}, {}),
		Instance = {
			new = function(class)
				return roblox.Instance.new(class)
			end,
		},
		TweenInfo = {
			new = function(seconds)
				return seconds
			end,
		},
		Random = {
			new = function()
				return {
					NextNumber = function(_, a, b)
						return (a + b) / 2
					end,
				}
			end,
		},
		task = {
			delay = function(seconds, fn)
				table.insert(w.delayed, { seconds = seconds, fn = fn })
			end,
		},
		Enum = roblox.Enum,
		CFrame = CF,
		Vector3 = V3,
	}
	-- the module parents its folder to workspace, a table here: send it to the stand-in folder
	local source = string.gsub(fs.readFile("src/client/BossBurst.luau"), "%.Parent = workspace", ".Parent = SPACE")
	env.SPACE = space
	-- Lune has no LocalTransparencyModifier. As in the engine it is 0 at first, and so in a clone
	source = string.gsub(source, "(%w+)%.LocalTransparencyModifier", "MODIFIERS[%1]")
	w.modifiers = setmetatable({}, { __index = function()
		return 0
	end })
	env.MODIFIERS = w.modifiers
	luau.load(luau.compile(source), {
		debugName = "BossBurst",
		environment = setmetatable(env, { __index = getfenv() }),
	})().start()

	function w.add(model)
		model.Parent = space
		w.added:fire(model)
	end
	function w.remove(model)
		model.Parent = nil
		w.removed:fire(model)
	end
	-- what the server does at the defeat (Boss.breakApart); at: when
	function w.defeat(model, at)
		model:SetAttribute("Burst", at or w.now)
		for _, p in model:GetChildren() do
			if p.Name ~= "Root" then
				p:SetAttribute("Shown", p.Transparency)
				p.Transparency = 1
				for _, d in p:GetChildren() do
					if d:IsA("Light") then
						d.Enabled = false
					end
				end
			end
		end
		if attributeSignals[model] then
			attributeSignals[model]:fire()
		end
	end
	function w.pieces()
		local folder = space:FindFirstChild("BossBurst")
		return if folder then folder:GetChildren() else {}
	end
	function w.watching(model)
		return if attributeSignals[model] then attributeSignals[model].count else 0
	end
	return w
end

return function(t)
	t.describe("BossBurst", function()
		t.it("flies copies apart from the pose of the moment", function()
			local w = world()
			local model = guardian()
			local arm = model:FindFirstChild("LeftArm")
			w.add(model)
			local seen = arm.CFrame
			w.defeat(model)
			t.expect(#w.pieces()).toBe(2) -- not the Root
			t.expect(#w.tweens).toBe(2)
			for _, tween in w.tweens do
				local piece = tween.inst
				t.expect(piece.Parent ~= model).toBe(true)
				t.expect(piece.Transparency).toBe(0)
				t.expect(piece.Anchored).toBe(true)
				t.expect(piece.CanCollide or piece.CanQuery or piece.CanTouch).toBe(false)
				-- a joint in the copy would tie it to the original
				t.expect(piece:FindFirstChildWhichIsA("Motor6D", true)).toBeNil()
				t.expect(tween.playing).toBe(true)
				t.expect(tween.goal.Transparency).toBe(1)
				t.expect(tween.goal.CFrame.Position.Y > tween.from.Position.Y).toBe(true)
				if piece.Name == "LeftArm" then
					t.expect(tween.from).toBe(seen)
					t.expect(piece:FindFirstChild("Glow").Enabled).toBe(true)
				end
			end
			t.expect(arm.Transparency).toBe(1)
			t.expect(arm.CFrame).toBe(seen)
		end)

		t.it("does not bring back what is faded before this player's camera", function()
			local model = guardian()
			local w = world(model)
			w.modifiers[model:FindFirstChild("LeftArm")] = 0.85
			w.defeat(model)
			t.expect(#w.pieces()).toBe(2)
			for _, copy in w.pieces() do
				t.expect(`{copy.Name} {math.round(w.modifiers[copy] * 100)}`).toBe(`{copy.Name} {if copy.Name == "LeftArm" then 85 else 0}`)
			end
		end)

		t.it("bursts also when the parts are not hidden yet, and hides them", function()
			local w = world()
			local model = guardian()
			w.add(model)
			model:FindFirstChild("Torso").Transparency = 0.5
			model:SetAttribute("Burst", w.now)
			attributeSignals[model]:fire()
			t.expect(model:FindFirstChild("Torso").Transparency).toBe(1)
			for _, piece in w.pieces() do
				t.expect(piece.Transparency).toBe(if piece.Name == "Torso" then 0.5 else 0)
			end
		end)

		t.it("bursts once", function()
			local w = world(guardian()) -- one already out when this player joins
			local model = w.space:FindFirstChild("Guardian_crystal")
			w.defeat(model)
			attributeSignals[model]:fire()
			t.expect(#w.tweens).toBe(2)
			t.expect(w.watching(model)).toBe(0)
			w.remove(model)
			w.add(model)
			t.expect(#w.tweens).toBe(2)
		end)

		t.it("shows nothing to a player who joins or loads the guardian mid-burst", function()
			local joined = guardian()
			joined:SetAttribute("Burst", 499.5)
			local w = world(joined)
			t.expect(#w.tweens).toBe(0)
			t.expect(w.watching(joined)).toBe(0)
			-- one streamed out and in again: the change is noticed late
			local late = guardian()
			w.add(late)
			w.defeat(late, w.now - 2)
			t.expect(#w.tweens).toBe(0)
		end)

		t.it("bursts as far away as a guardian can be loaded", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.camera.CFrame = CF.new(1150, 0, 0) -- 1,024 from the character, and zoomed out
			w.defeat(model)
			t.expect(#w.tweens).toBe(2)
		end)

		t.it("finishes the burst of a guardian that streams out in the middle of it", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.defeat(model)
			for _, part in model:GetChildren() do
				part.Parent = nil
			end
			w.remove(model)
			t.expect(#w.pieces()).toBe(2)
			for _, tween in w.tweens do
				t.expect(tween.playing).toBe(true)
			end
			w.delayed[1].fn()
			t.expect(w.space:FindFirstChild("BossBurst")).toBeNil()
		end)

		t.it("does not burst again when the guardian streams back in as a new instance", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.defeat(model)
			w.remove(model)
			-- usually it comes with its mark
			local again = guardian()
			again:SetAttribute("Burst", w.now)
			w.add(again)
			t.expect(w.watching(again)).toBe(0)
			-- the mark might also follow the instance
			local late = guardian()
			w.add(late)
			w.now += 0.5
			w.defeat(late, w.now - 0.5)
			t.expect(#w.tweens).toBe(2)
			-- the next guardian there bursts as usual
			local next = guardian()
			w.now += 600
			w.add(next)
			w.defeat(next)
			t.expect(#w.tweens).toBe(4)
		end)

		t.it("shows nothing to a player on another planet", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.camera.CFrame = CF.new(1500, 0, 0)
			w.defeat(model)
			t.expect(#w.tweens).toBe(0)
			t.expect(w.space:FindFirstChild("BossBurst")).toBeNil()
		end)

		t.it("leaves nothing behind", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.defeat(model)
			w.remove(model) -- the server's model may go at any time
			t.expect(#w.pieces()).toBe(2)
			t.expect(#w.delayed).toBe(1)
			t.expect(w.delayed[1].seconds <= 2.6).toBe(true)
			w.delayed[1].fn()
			t.expect(w.space:FindFirstChild("BossBurst")).toBeNil()
			for _, tween in w.tweens do
				t.expect(tween.playing).toBe(false)
			end
		end)

		t.it("stops watching a guardian that vanishes, and does not burst it", function()
			local w = world()
			local model = guardian()
			w.add(model)
			t.expect(w.watching(model)).toBe(1)
			w.remove(model)
			t.expect(w.watching(model)).toBe(0)
			t.expect(#w.tweens).toBe(0)
			w.add(new("Model", "Somebody", nil))
			w.add(new("Part", "Guardian_part", nil))
		end)

		-- a guardian as the server sends it: each light with its full strength beside it
		local function lit()
			local model = guardian()
			local light = model:FindFirstChild("LeftArm"):FindFirstChild("Glow")
			light.Brightness = 4
			light:SetAttribute("FullBrightness", 4)
			return model, light
		end

		t.it("lets the lights of a guardian come up slowly, whenever it appears", function()
			for _, joined in { false, true } do
				local model, light = lit()
				local w = world(if joined then model else nil)
				if not joined then
					w.add(model)
				end
				t.expect(light.Brightness).toBe(0)
				t.expect(#w.tweens).toBe(1)
				t.expect(w.tweens[1].inst).toBe(light)
				t.expect(w.tweens[1].playing).toBe(true)
				t.expect(w.tweens[1].goal.Brightness).toBe(4)
			end
		end)

		t.it("raises a light that arrives after its guardian, and each light once", function()
			local w = world()
			local model, light = lit()
			w.add(model)
			local late = new("PointLight", "Late", model:FindFirstChild("Torso"))
			late.Brightness = 2
			late:SetAttribute("FullBrightness", 2)
			arrivals[model]:fire(late)
			arrivals[model]:fire(light)
			t.expect(late.Brightness).toBe(0)
			t.expect(#w.tweens).toBe(2)
			w.remove(model)
			t.expect(arrivals[model].count).toBe(0)
			t.expect(late.Brightness).toBe(2)
		end)

		t.it("ends at the right strength after streaming out twice in the middle of the rise", function()
			local w = world()
			local model, light = lit()
			for round = 1, 3 do
				w.add(model)
				t.expect(light.Brightness).toBe(0)
				t.expect(#w.tweens).toBe(round)
				t.expect(w.tweens[round].goal.Brightness).toBe(4)
				light.Brightness = 1.3 -- on its way
				w.remove(model)
				t.expect(w.tweens[round].playing).toBe(false)
				t.expect(light.Brightness).toBe(4)
			end
		end)

		t.it("bursts with full light when defeated during the rise", function()
			local w = world()
			local model, light = lit()
			w.add(model)
			light.Brightness = 1.3
			w.defeat(model)
			t.expect(w.tweens[1].playing).toBe(false)
			t.expect(#w.pieces()).toBe(2)
			local seen = 0
			for _, piece in w.pieces() do
				local glow = piece:FindFirstChild("Glow")
				if glow then
					seen += 1
					t.expect(glow.Enabled).toBe(true)
					t.expect(glow.Brightness).toBe(4)
				end
			end
			t.expect(seen).toBe(1)
		end)

		t.it("gives the full light at once under reduced motion", function()
			local w = world()
			w.gui.ReducedMotionEnabled = true
			local model, light = lit()
			light.Brightness = 1.3
			w.add(model)
			t.expect(light.Brightness).toBe(4)
			t.expect(#w.tweens).toBe(0)
		end)

		t.it("only fades with reduced motion", function()
			local w = world()
			local model = guardian()
			w.add(model)
			w.gui.ReducedMotionEnabled = true
			w.defeat(model)
			t.expect(#w.tweens).toBe(2)
			for _, tween in w.tweens do
				t.expect(tween.goal.CFrame).toBeNil()
				t.expect(tween.goal.Transparency).toBe(1)
			end
		end)
	end)
end

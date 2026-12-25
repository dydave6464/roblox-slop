-- The defeat of our own guardian models: they burst apart from the pose this player sees. Only the
-- client knows that pose (BossAnim), so the server just marks its model (the Burst attribute, the
-- server time of the defeat) and hides it; copies of the pieces, on this client only, fly apart.
-- The hand-built guardian is never marked: the server bursts that one itself (Boss.breakApart).
-- The other end is here too: the lights of either guardian come up slowly whenever it appears.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

-- From the camera: a guardian is loaded up to 1,024 studs from the character (StreamingTargetRadius
-- in tools/place_settings.luau), and the camera can stand up to 128 behind that.
local SIGHT = 1200
local LATE = 1 -- a burst noticed later than this (loaded in the middle of it) is not shown
local FLIGHT = 1.6
local KINDLE_SECONDS = 1.2

local BossBurst = {}

local watched = {} -- [model] = { connections, rising = { [light] = tween } }
local seen = {} -- [model name] = Burst of the last one: it can stream back in as a new instance
local random = Random.new()

-- The engine lights a new model a moment after it draws it, so with their full strength at once the
-- dark rock would jump to a bright red. `rising`: the lights of this model that were raised already.
local function kindle(light, rising)
	local full = light:IsA("Light") and light:GetAttribute("FullBrightness")
	if type(full) ~= "number" or rising[light] then
		return
	end
	if GuiService.ReducedMotionEnabled then
		light.Brightness = full
		return
	end
	light.Brightness = 0
	rising[light] = TweenService:Create(light, TweenInfo.new(KINDLE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = full })
	rising[light]:Play()
end

-- Its lights are left at their full strength: the same model can stream in again, or burst now.
local function unwatch(model)
	local entry = watched[model]
	if not entry then
		return
	end
	watched[model] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	for light, tween in entry.rising do
		tween:Cancel()
		light.Brightness = light:GetAttribute("FullBrightness")
	end
end

-- A copy of a piece where it is now, that nothing can touch.
local function copyOf(part)
	local copy = part:Clone()
	for _, d in copy:GetDescendants() do
		if d:IsA("Motor6D") then
			d:Destroy() -- it still leads to the original
		elseif d:IsA("Light") then
			d.Enabled = true
		end
	end
	copy.Anchored = true
	copy.CanCollide, copy.CanTouch, copy.CanQuery = false, false, false
	copy.LocalTransparencyModifier = part.LocalTransparencyModifier -- faded before the camera (SeeThrough): a clone is not
	if part.Transparency >= 1 then
		copy.Transparency = part:GetAttribute("Shown") or 0 -- hidden by the server already
	end
	return copy
end

local function burst(model)
	local root = model:FindFirstChild("Root")
	local camera = workspace.CurrentCamera
	if not root or not camera or (root.CFrame.Position - camera.CFrame.Position).Magnitude > SIGHT then
		return
	end
	local centre = root.CFrame.Position
	local still = GuiService.ReducedMotionEnabled
	local folder = Instance.new("Folder")
	folder.Name = "BossBurst"
	local tweens = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part ~= root then
			local copy = copyOf(part)
			part.Transparency = 1 -- the server's own hiding may come a moment later
			copy.Parent = folder
			local goal = { Transparency = 1 }
			if not still then -- the same flight as in Boss.breakApart
				local away = copy.CFrame.Position - centre
				away = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
				away = Vector3.new(away.X, math.abs(away.Y), away.Z) -- never down through the floor
				goal.CFrame = (copy.CFrame + away * random:NextNumber(15, 35) + Vector3.new(0, random:NextNumber(2, 10), 0))
					* CFrame.Angles(random:NextNumber(-2, 2), random:NextNumber(-2, 2), random:NextNumber(-2, 2))
			end
			table.insert(tweens, TweenService:Create(copy, TweenInfo.new(FLIGHT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal))
		end
	end
	folder.Parent = workspace
	for _, tween in tweens do
		tween:Play()
	end
	-- whatever happens to the player or the server's model meanwhile
	task.delay(FLIGHT + 0.1, function()
		for _, tween in tweens do
			tween:Cancel()
		end
		folder:Destroy()
	end)
end

local function watch(model)
	if watched[model] or not model:IsA("Model") or string.sub(model.Name, 1, 9) ~= "Guardian_" then
		return
	end
	if model:GetAttribute("Burst") then
		return -- over already, and hidden
	end
	local rising = {}
	local burstMark = model:GetAttributeChangedSignal("Burst"):Connect(function()
		local at = model:GetAttribute("Burst")
		if not watched[model] or type(at) ~= "number" then
			return
		end
		unwatch(model)
		if seen[model.Name] ~= at and workspace:GetServerTimeNow() - at <= LATE then
			seen[model.Name] = at
			burst(model)
		end
	end)
	local arrival = model.DescendantAdded:Connect(function(d)
		kindle(d, rising)
	end)
	watched[model] = { connections = { burstMark, arrival }, rising = rising }
	for _, d in model:GetDescendants() do
		kindle(d, rising)
	end
end

function BossBurst.start()
	workspace.ChildAdded:Connect(watch)
	workspace.ChildRemoved:Connect(unwatch)
	for _, child in workspace:GetChildren() do
		watch(child)
	end
end

return BossBurst

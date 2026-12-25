-- The big title when a place is found for the first time. The server fires "Discovered" with
-- { id, name, kind } once per place (kind: "planet", "hidden" or "region"); titles wait for each other, for the end of a
-- fight and until no window is open.
local GuiService = game:GetService("GuiService")

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)

local DiscoveryTitle = {}

local HOLD_SECONDS = 3.2
local FADE_SECONDS = 0.5
local LOOK_SECONDS = 0.3 -- between two looks whether there is room
local KIND = { planet = "New planet discovered", hidden = "Hidden place discovered", region = "Region discovered" }

local queue = {}
local running = false -- the queue is at work
local onScreen = false

local function draw(holder: Frame, info)
	local phone = Ui.view().kind == "phone"
	local first, second = 72, 28
	if phone then
		first, second = 38, 20
	end
	holder:ClearAllChildren()
	UiKit.text(holder, info.name, { name = "Name", size = if phone then 36 else 60, fit = true, box = UDim2.new(1, 0, 0, first) })
	UiKit.text(holder, KIND[info.kind] or "Discovered", {
		name = "Kind", size = if phone then 18 else 24, light = "number", fit = true, box = UDim2.new(1, 0, 0, second), position = UDim2.fromOffset(0, first),
	})
end

-- Not in a fight, nor under a trade request, nor over an open window.
local function hasPlace(): boolean
	return Ui.box("title") ~= nil and not Toasts.hasRequest() and not Ui.anyOpen()
end

local function present(info)
	while not hasPlace() do
		task.wait(LOOK_SECONDS)
	end
	local root = Ui.layer("DiscoveryTitle", 55)
	local holder = Instance.new("Frame")
	holder.Name = "Title"
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = root
	Ui.place(holder, "title")
	local content = Instance.new("Frame") -- grows out of the middle of the place
	content.Name = "Words"
	content.BackgroundTransparency = 1
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	content.Position = UDim2.fromScale(0.5, 0.5)
	content.Size = UDim2.fromScale(1, 1)
	content.Parent = holder
	local kind: string? = nil
	local stop = Ui.onLayout(function()
		if kind ~= Ui.view().kind then
			kind = Ui.view().kind
			draw(content, info)
		end
	end)

	Sounds.play("discovery")
	UiKit.pop(content, 0.6, 0.35)
	local seen, last = 0, os.clock()
	while seen < HOLD_SECONDS do -- a fight or a window that begins hides it: only the time in which it shows counts
		onScreen = hasPlace()
		content.Visible = onScreen
		task.wait(0.1)
		local now = os.clock()
		seen += if onScreen and hasPlace() then now - last else 0
		last = now
	end
	stop()
	Toasts.fade(content, FADE_SECONDS)
	if not GuiService.ReducedMotionEnabled then
		task.wait(FADE_SECONDS)
	end
	holder:Destroy()
end

-- Shows { name, kind } as one big title, after those already waiting.
function DiscoveryTitle.show(info)
	if type(info) ~= "table" or type(info.name) ~= "string" then
		return
	end
	table.insert(queue, info)
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			local ok, err = pcall(present, table.remove(queue, 1))
			if not ok then
				warn("DiscoveryTitle: " .. tostring(err))
			end
			onScreen = false
		end
		running = false
	end)
end

-- Whether a title is on the screen: the tracker leaves it the room.
function DiscoveryTitle.isShowing(): boolean
	return onScreen
end

function DiscoveryTitle.start()
	Remotes.event("Discovered").OnClientEvent:Connect(DiscoveryTitle.show)
end

return DiscoveryTitle

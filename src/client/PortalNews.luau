-- Tells a player from before the space update, once, why a portal they used is shut and where to fly.
-- profile.portalNews says that they still have to hear it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local Explore = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Explore"))

local FIRST_WAIT = 3 -- the pay for the time away opens its window at the start
local STEP = 0.5

local PortalNews = {}

local started = false

local window: any = nil

local function draw(body: Frame)
	local profile = State.get()
	local text = profile and Explore.portalNews(profile) or ""
	local phone = Ui.view().kind == "phone"
	local side, left, buttonHigh = 200, 16, 60
	if phone then
		side, left, buttonHigh = 120, 10, 50
	end
	-- a planet: a ball with a crystal on it
	local ball = UiKit.plate(body, "sky", {
		name = "Planet", size = UDim2.fromOffset(side, side), position = UDim2.fromOffset(left, if phone then 16 else 20), corner = side // 2, lip = if phone then 8 else 14, rays = true,
	})
	UiKit.icon(ball.face, "crystal", { size = UDim2.fromScale(0.62, 0.62), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), shadow = true })
	local x = left + side + (if phone then 16 else 24)
	local y = if phone then 6 else 58
	if not phone then
		UiKit.text(body, "Fly there first!", { name = "Title", size = 34, align = Enum.TextXAlignment.Left, box = UDim2.new(1, -x - 16, 0, 44), position = UDim2.fromOffset(x, 12) })
	end
	local label = UiKit.text(body, text, {
		name = "News", size = if phone then 18 else 22, ink = "text", wrap = true, fit = true, align = Enum.TextXAlignment.Left,
		box = UDim2.new(1, -x - 14, 1, -y - buttonHigh - (if phone then 8 else 24)), position = UDim2.fromOffset(x, y),
	})
	label.TextYAlignment = Enum.TextYAlignment.Top
	UiKit.button(body, {
		name = "GotIt", text = "Got it", color = "green", size = UDim2.new(0, if phone then 220 else 300, 0, buttonHigh),
		position = UDim2.new(1, -16, 1, if phone then -8 else -14), anchor = Vector2.new(1, 1),
		onClick = function()
			window.close()
		end,
	})
end

local function show()
	task.wait(FIRST_WAIT)
	while true do
		while Ui.anyOpen() or Toasts.hasRequest() or not Ui.box("title") do -- a fight has no place for it
			task.wait(STEP)
		end
		local profile = State.get()
		local text = profile and Explore.portalNews(profile)
		if not text then
			return -- been there in the meantime
		end
		if not window then
			window = Ui.window("PortalNews", { title = "Portals have changed", art = "map", w = 640, h = 420, phone = { w = 560, h = 280 } })
			Ui.addPage("PortalNews", { id = "news", title = "Portals have changed", art = "map", order = 1, hide = function() end, show = draw })
		end
		window.open()
		Remotes.event("PortalNewsSeen"):FireServer()
		while window.isOpen() do
			task.wait(0.1)
		end
		if not Ui.anyOpen() then
			return -- closed by the player, not by another window
		end
	end
end

function PortalNews.start()
	State.onChange(function(profile)
		if not started and profile.portalNews then
			started = true
			show() -- onChange runs this in its own thread
		end
	end)
end

return PortalNews

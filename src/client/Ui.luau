-- What the modules of the interface share, under one name: the buttons over the world, the
-- notices, the screen with its places, and the windows. The code stands in the modules required here; the pieces that
-- windows and buttons are made of are in UiKit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudButtons = require(script.Parent.HudButtons)
local Remotes = require(script.Parent.Remotes)
local Toasts = require(script.Parent.Toasts)
local UiScreen = require(script.Parent.UiScreen)
local UiWindow = require(script.Parent.UiWindow)
local EventRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EventRules"))

local Ui = {}

-- A ScreenGui without scale and places, for effects over the whole screen. Everything else stands in Ui.layer.
function Ui.screen(name: string, displayOrder: number?): ScreenGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild(name)
	if existing and existing:IsA("ScreenGui") then
		if displayOrder then
			existing.DisplayOrder = displayOrder
		end
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 1
	gui.Parent = playerGui
	return gui
end

Ui.hudButton = HudButtons.hudButton
Ui.hideHud = HudButtons.hideHud
Ui.setDot = HudButtons.setDot
Ui.setEvent = HudButtons.setEvent
Ui.pointAt = HudButtons.pointAt
Ui.isMoreOpen = HudButtons.isMoreOpen
Ui.toastArea = Toasts.toastArea
Ui.notify = Toasts.notify
Ui.banner = Toasts.banner

Ui.view = UiScreen.view
Ui.byTouch = UiScreen.byTouch
Ui.setState = UiScreen.setState
Ui.box = UiScreen.box
Ui.boxes = UiScreen.boxes
Ui.onLayout = UiScreen.onLayout
Ui.layer = UiScreen.layer
Ui.place = UiScreen.place
Ui.toDesign = UiScreen.toDesign
Ui.sizeOf = UiScreen.sizeOf
Ui.textSize = UiScreen.textSize
Ui.textBounds = UiScreen.textBounds
Ui.setUiSize = UiScreen.setUiSize
Ui.uiSize = UiScreen.uiSize
Ui.onUiSize = UiScreen.onUiSize

Ui.window = UiWindow.window
Ui.addPage = UiWindow.addPage
Ui.closeAll = UiWindow.closeAll
Ui.anyOpen = UiWindow.anyOpen

function Ui.start()
	-- The interface is laid out for landscape only. The engine copies StarterGui's
	-- orientation over PlayerGui's shortly after this runs, so it is set again on every change.
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local function keepLandscape()
		if playerGui.ScreenOrientation ~= Enum.ScreenOrientation.LandscapeSensor then
			playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
		end
	end
	playerGui:GetPropertyChangedSignal("ScreenOrientation"):Connect(keepLandscape)
	keepLandscape()
	Remotes.event("Notify").OnClientEvent:Connect(function(text, kind, old)
		if type(text) == "string" and not EventRules.isNotice(text) then
			Toasts.news(text, if type(kind) == "string" then kind else nil, if type(old) == "number" then old else nil)
		end
	end)
end

return Ui

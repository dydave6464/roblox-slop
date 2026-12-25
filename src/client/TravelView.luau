-- What a player sees of a trip (Travel on the server): a small sign while they are held for longer
-- than a moment, and on arrival the camera turned the way they face. The server fires TravelState with
-- { label, portal } when it starts to hold and {} or { look, tilt } when it lets go, however the hold ends.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlightController = require(script.Parent.FlightController)
local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.Ui)
local UiKit = require(script.Parent.UiKit)
local FlightRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlightRules"))

local SHOW_AFTER = 0.3
local LONGEST = FlightRules.HOLD_GROUND + FlightRules.HOLD_LOAD + 2 -- the server holds nobody longer; and the way of its word
local BAR_SHARE = 0.3 -- of the track, the part that moves
local SWEEP_SECONDS = 0.9 -- from one end to the other
local ORDER = -15 -- in the list of toasts

local TravelView = {}

local trip = 0 -- counts what the server said, so that a late timer does not touch a newer trip
local sign: Frame? = nil

local function hide()
	if sign then
		sign:Destroy()
		sign = nil
	end
end

-- Above the toasts: whatever comes meanwhile is stacked under it.
local function show(text: string)
	hide()
	sign = Toasts.add("TravelSign", ORDER, function(frame)
		local phone = Ui.view().kind == "phone"
		local wide, high, size, thick = 440, 72, 24, 14
		if phone then
			wide, high, size, thick = 320, 52, 18, 10
		end
		frame.Size = UDim2.fromOffset(math.min(wide, Ui.toastArea().Size.X.Offset), high)
		local look = { corner = if phone then 12 else 16, stroke = if phone then 3 else 4, lip = if phone then 5 else 7 }
		local face = UiKit.plate(frame, "blue", look).face
		UiKit.text(face, text, {
			size = size, fit = true, box = UDim2.new(1, -24, 1, -thick - (if phone then 8 else 16)), position = UDim2.fromOffset(12, if phone then 1 else 3),
		})
		local bar = UiKit.bar(face, "gold", {
			size = UDim2.new(1, -32, 0, thick), position = UDim2.new(0, 16, 1, -thick - (if phone then 7 else 10)), corner = thick // 2, stroke = 3,
		})
		bar.set(BAR_SHARE)
		-- the filled part runs from one end to the other and back
		local fill = bar.frame:FindFirstChild("Fill") :: Frame
		local time = 0
		local function put(at: number)
			fill.Position = UDim2.fromScale((1 - BAR_SHARE) * at, 0)
		end
		put(0.5)
		UiKit.animate(bar.frame, function(dt)
			time += dt
			put(0.5 + 0.5 * math.sin(time / SWEEP_SECONDS * math.pi))
		end, true, function()
			put(0.5)
		end)
	end)
end

-- Only the direction, once: the camera script goes on from there, with mouse lock and touch as usual.
-- A scripted camera, or one that watches something else, is not ours to turn.
-- tilt: degrees up; without it the camera stays as steep as it was.
local function turn(look: Vector3, tilt: any)
	local flat = Vector3.new(look.X, 0, look.Z)
	if not (flat.Magnitude > 1e-3) then
		return
	end
	flat = flat.Unit
	FlightController.face(flat)
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not camera or camera.CameraType ~= Enum.CameraType.Custom or not humanoid or camera.CameraSubject ~= humanoid then
		return
	end
	local at, steep = camera.CFrame.Position, camera.CFrame.LookVector.Y
	if type(tilt) == "number" and math.abs(tilt) <= 60 then
		steep = math.sin(math.rad(tilt))
	end
	local level = math.sqrt(math.max(1 - steep * steep, 0.01))
	camera.CFrame = CFrame.lookAt(at, at + flat * level + Vector3.new(0, steep, 0))
end

local function onTravel(state: any)
	if type(state) ~= "table" then
		return
	end
	trip += 1
	hide()
	if type(state.label) == "string" then
		if state.portal == true then
			Sounds.play("portal_enter") -- a respawn or a return from a fall stays quiet
		end
		local mine = trip
		task.delay(SHOW_AFTER, function()
			if trip == mine then
				show(state.label)
			end
		end)
		task.delay(LONGEST, function()
			if trip == mine then
				hide()
			end
		end)
	elseif typeof(state.look) == "Vector3" then
		turn(state.look, state.tilt)
	end
end

function TravelView.start()
	Remotes.event("TravelState").OnClientEvent:Connect(onTravel)
end

return TravelView

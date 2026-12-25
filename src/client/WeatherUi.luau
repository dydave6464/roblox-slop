-- The space weather for the player: a banner when it begins (or after joining in the middle of it), then
-- an event button with the time left. The server's PlotIncome says which it is (attributes of the workspace).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FamilyLook = require(script.Parent.FamilyLook)
local Ui = require(script.Parent.Ui)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Families = require(Shared:WaitForChild("Families"))
local SpaceWeather = require(Shared:WaitForChild("SpaceWeather"))

local EVENT = "weather" -- its button beside that of a Nomad or a Meteor Shower
local LONGEST = SpaceWeather.LENGTH + 60 -- more time left than this: the clock is not right yet
local WORTH_SAYING = 10 -- seconds: a weather about to end is not announced

local WeatherUi = {}

local shown: string? = nil -- family and end of the weather there is
local announced: number? = nil -- the end of the weather that had its banner
local underWay: number? = nil -- the end of the weather whose banner stands or waits for its turn

-- onDone: the banner is gone.
local function banner(family: string, ends: number, onDone: (() -> ())?)
	local def, look = Families.list[family], FamilyLook[family]
	local worn = "+" .. math.floor(SpaceWeather.WORN_BONUS * 100 + 0.5) .. "%"
	underWay = ends
	Ui.banner({
		art = look.art, color = look.color, title = def.weather, endsAt = ends,
		text = `{def.name} wings: 2x on plots. Worn: {worn} Coins`,
		short = `{def.name} wings: plot 2x, worn {worn}`,
		onDone = function()
			if underWay == ends then
				underWay = nil
			end
			if onDone then
				onDone()
			end
		end,
	})
end

local function refresh()
	local family, ends = workspace:GetAttribute("SpaceWeather"), workspace:GetAttribute("SpaceWeatherEnds")
	local left = if type(ends) == "number" then ends - workspace:GetServerTimeNow() else 0
	local now = if Families.list[family] and left > 0 and left <= LONGEST then family .. ends else nil
	if now == shown then
		return
	end
	shown = now
	Ui.setEvent(EVENT, nil)
	if not now then
		return
	end
	local function button() -- after the banner
		if shown == now then
			Ui.setEvent(EVENT, {
				art = FamilyLook[family].art, color = FamilyLook[family].color, endsAt = ends,
				onClick = function() -- what it is about, once more
					if underWay ~= ends then
						banner(family, ends)
					end
				end,
			})
		end
	end
	if announced ~= ends and left >= WORTH_SAYING then
		announced = ends
		banner(family, ends, button)
	else
		button()
	end
end

function WeatherUi.start()
	while true do
		local ok, err = pcall(refresh)
		if not ok then
			warn("WeatherUi: " .. tostring(err))
		end
		task.wait(1)
	end
end

return WeatherUi

-- The Coins that the wings on a plot earn: keeps the pile of every player here up to date, pays it out
-- on the plate in front of the cubes, and says what the signs show (attributes on plot and cubes).
-- Also the space weather of this server: the workspace attributes SpaceWeather (a family) and
-- SpaceWeatherEnds, and each player's own bonus for wearing such a wing.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Plots = require(script.Parent.Plots)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Families = require(Shared:WaitForChild("Families"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local SpaceWeather = require(Shared:WaitForChild("SpaceWeather"))
local Income = require(Shared:WaitForChild("PlotIncome"))

local PLATE_STEP = 0.25 -- seconds between looks at who stands on a plate
local PILE_STEP = 2 -- and between two amounts on the signs
local AGAIN = 10 -- seconds after which an owner who stays on the plate is paid again
local OFF_PLATE = 1.5 -- studs beyond the plate's edge that count as having left it

local PlotIncome = {}

local weak = { __mode = "k" }
-- player -> the incomes that hold since the pile was last settled. A player without them has just
-- joined: the time before that was spent away.
local rates = setmetatable({}, weak)
local ratesOf = setmetatable({}, weak) -- player -> the ascension they had with those incomes
local paid = setmetatable({}, weak) -- player -> os.clock() of the last pay, while on the plate
local writer = setmetatable({}, weak) -- plot model -> the player whose amounts it shows
local forced = nil -- { family, ends }: a weather made in Studio

---------------------------------------------------------------- weather
local function weatherNow(now: number): (string?, number?)
	if forced then
		return forced.family, forced.ends
	end
	return SpaceWeather.at(now)
end

local function weatherBetween(from: number, to: number)
	return if forced then { [forced.family] = to - from } else SpaceWeather.between(from, to)
end

-- The bonus for the worn wing; true when it changed.
local function setWorn(profile, now: number): boolean
	local wing = Rules.findWing(profile, profile.equippedWing)
	local family = weatherNow(now)
	local bonus = if family and wing and Families.of(wing.wingType) == family then SpaceWeather.WORN_BONUS else nil
	if profile.live.weather == bonus then
		return false
	end
	profile.live.weather = bonus
	return true
end

---------------------------------------------------------------- signs
local function write(inst, name: string, value)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

local function show(player, profile, now: number)
	local model, cubes = Plots.of(player)
	if not model then
		return
	end
	writer[model] = player
	local each, total = Income.present(rates[player], (weatherNow(now)))
	for k, cube in cubes do
		write(cube, "Income", each[k])
	end
	write(model, "Income", total)
	write(model, "PileFull", Income.isFull(profile, rates[player]))
	write(model, "Collecting", if paid[player] then true else nil)
	-- only when the sign would read differently
	local pile = profile.pile.coins
	if Format.short(model:GetAttribute("Pile") or -1) ~= Format.short(pile) or model:GetAttribute("Pile") == nil then
		model:SetAttribute("Pile", pile)
	end
end

local function clear(player)
	for model, who in writer do
		if who == player then
			writer[model] = nil
			for _, name in { "Income", "Pile", "PileFull", "Collecting" } do
				model:SetAttribute(name, nil)
			end
			for _, inst in model:GetDescendants() do
				if inst:GetAttribute("Income") ~= nil then
					inst:SetAttribute("Income", nil)
				end
			end
		end
	end
end

---------------------------------------------------------------- the pile
-- From now on the present incomes hold.
local function renew(player, profile)
	rates[player], ratesOf[player] = Income.incomes(profile), profile.ascension
end

-- Up to now, at the incomes that held until now. After an ascension those belong to a pile that is gone:
-- the new one begins now, whatever the clock has done since.
local function settle(player, profile, now: number)
	if not rates[player] then
		Income.settle(profile, now) -- the time away, without weather
		renew(player, profile)
	elseif ratesOf[player] ~= profile.ascension then
		profile.pile.at = math.max(profile.pile.at, now)
		renew(player, profile)
	else
		Income.settle(profile, now, weatherBetween, rates[player])
	end
end

-- After any change of the profile: what was earned so far stays, and from now on the new incomes hold.
local function changed(player, profile)
	local now = os.time()
	settle(player, profile, now)
	renew(player, profile)
	setWorn(profile, now)
	show(player, profile, now)
end

-- The player's own feet on the plate; `reach`: studs beyond its edge that still count.
local function onPlate(player, reach: number): boolean
	local model = Plots.of(player)
	-- required here, not at the top: Flight need not be loaded first
	local position = require(script.Parent.Flight).position(player) -- nil for the defeated
	if not model or not position then
		return false
	end
	local plate = Layout.plotPlate
	local at = model:GetPivot():PointToObjectSpace(position)
	local dx, dz = at.X - plate.x, at.Z - plate.z
	local radius = plate.radius + reach
	return dx * dx + dz * dz <= radius * radius and at.Y >= 0 and at.Y <= plate.height
end

-- Pays the pile out when the owner steps on the plate, and again every AGAIN seconds while there.
local function visit(player, profile)
	local last = paid[player]
	if not onPlate(player, if last then OFF_PLATE else 0) then
		if last then
			paid[player] = nil
			show(player, profile, os.time())
		end
		return
	end
	if last and os.clock() - last < AGAIN then
		return
	end
	settle(player, profile, os.time())
	local coins = Income.collect(profile)
	if coins <= 0 then
		return -- as soon as there is a Coin
	end
	paid[player] = os.clock()
	Data.changed(player)
	Progress.record(player, "collect", coins)
	if not last then -- the few Coins of ten seconds are not worth the flying ones
		Remotes.event("PlotCollected"):FireClient(player, coins)
	end
end

local function step(player, profile, now: number)
	settle(player, profile, now)
	if setWorn(profile, now) then
		Data.changed(player) -- also writes the signs
	else
		show(player, profile, now)
	end
end

-- Runs action(player, profile) for everybody whose profile is here; one broken profile must not stop
-- the others.
local function forEach(action, ...)
	for _, player in Players:GetPlayers() do
		local profile = Data.get(player)
		if profile then
			local ok, err = pcall(action, player, profile, ...)
			if not ok then
				warn("PlotIncome: " .. player.Name .. ": " .. tostring(err))
			end
		end
	end
end

local function tick()
	local now = os.time()
	forEach(step, now)
	if forced and now >= forced.ends then
		forced = nil
	end
	local family, ends = weatherNow(now)
	write(workspace, "SpaceWeatherEnds", ends)
	write(workspace, "SpaceWeather", family)
end

---------------------------------------------------------------- Studio (Debug)
-- Puts so many minutes of income on the plot, or as much as fits. Returns the Coins.
function PlotIncome.fill(player, minutes: number?)
	local profile = Data.get(player)
	local incomes = profile and Income.incomes(profile)
	if not incomes or incomes.total <= 0 then
		return nil, "no wings on the plot"
	end
	settle(player, profile, os.time())
	local most = Income.limit(incomes)
	profile.pile.coins = if type(minutes) == "number" then math.clamp(incomes.total * minutes, 0, most) else most
	return profile.pile.coins
end

-- Begins a family's weather, for as long as a real one lasts; nil: back to the clock.
function PlotIncome.forceWeather(family: string?)
	if family ~= nil and not Families.list[family] then
		return nil, "unknown family"
	end
	forEach(settle, os.time())
	forced = if family then { family = family, ends = os.time() + SpaceWeather.LENGTH } else nil
	tick()
	return family or "clock"
end

function PlotIncome.start()
	Remotes.event("PlotCollected") -- the client waits for it
	Data.onLoaded(function(player, profile)
		if not rates[player] then
			changed(player, profile)
		end
	end)
	Data.onChanged(changed)
	Data.onLeaving(function(player, profile)
		settle(player, profile, os.time())
	end)
	Players.PlayerRemoving:Connect(clear)
	task.spawn(function()
		while true do
			Guard.run("PlotIncome: the pile", nil, tick)
			task.wait(PILE_STEP)
		end
	end)
	while true do
		Guard.run("PlotIncome: the plates", nil, forEach, visit)
		task.wait(PLATE_STEP)
	end
end

return PlotIncome

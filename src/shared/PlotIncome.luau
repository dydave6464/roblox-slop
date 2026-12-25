-- What the wings on a plot earn, and the pile their Coins lie in until the owner collects it. Pure rules.
-- Friends, group and weather on the player do not count here (Bonus.lasting): the pile also grows while
-- the owner is away.
local Bonus = require("./Bonus")
local Economy = require("./Economy")
local Families = require("./Families")
local Rules = require("./Rules")

local PlotIncome = {}

-- For a family with this many different wings on the plot, the largest first; of each kind only the best
-- one gets it, so that variety pays and copies do not.
PlotIncome.SETS = { { wings = 6, bonus = 0.5 }, { wings = 3, bonus = 0.25 } }
PlotIncome.WEATHER = 2 -- times the income of the family whose weather it is

export type Incomes = {
	cubes: { [number]: number }, -- Coins a minute, by cube
	families: { [string]: number }, -- the same, by family
	familyOf: { [number]: string }, -- the family of each cube's wing
	sets: { [string]: number }, -- the set bonus of each family that has one
	total: number,
}

local function setBonus(different: number): number
	for _, set in PlotIncome.SETS do
		if different >= set.wings then
			return set.bonus
		end
	end
	return 0
end

-- Coins a minute without weather.
function PlotIncome.incomes(profile): Incomes
	local out = { cubes = {}, families = {}, familyOf = {}, sets = {}, total = 0 }
	local wings, best, different = {}, {}, {} -- best: the cube with the best wing of each kind
	for cube = 1, Rules.plotCubes(profile) do
		local id = profile.plot[tostring(cube)]
		local wing = id and Rules.findWing(profile, id)
		if wing then
			wings[cube] = wing
			local family, other = Families.of(wing.wingType), best[wing.wingType]
			if family and not other then
				different[family] = (different[family] or 0) + 1
			end
			if not other or Rules.wingStats(wing).coinMult > Rules.wingStats(wings[other]).coinMult then
				best[wing.wingType] = cube
			end
		end
	end
	if next(wings) == nil then
		return out
	end
	for family, count in different do
		local bonus = setBonus(count)
		if bonus > 0 then
			out.sets[family] = bonus
		end
	end
	local each = Economy.CUBE_SHARE * Economy.basePerMinute(Bonus.lasting(profile))
	for cube, wing in wings do
		local family = Families.of(wing.wingType)
		local bonus = if best[wing.wingType] == cube then out.sets[family or ""] or 0 else 0
		local income = each * Rules.wingCoins(profile, wing) * (1 + bonus)
		if income > 0 and income < math.huge then
			out.cubes[cube] = income
			out.total += income
			if family then
				out.familyOf[cube] = family
				out.families[family] = (out.families[family] or 0) + income
			end
		end
	end
	return out
end

-- The pile stops growing here; one that is larger already (a wing was taken out) stays as it is.
function PlotIncome.limit(incomes: Incomes): number
	return incomes.total * Economy.PILE_MINUTES
end

function PlotIncome.isFull(profile, incomes: Incomes): boolean
	return incomes.total > 0 and profile.pile.coins >= PlotIncome.limit(incomes)
end

-- Brings the pile up to `now`. `incomes`: those that held since the last time; nil for the present ones.
-- `weather(from, to)` gives the seconds of each family's weather (SpaceWeather.between); nil: none, as
-- for the time the owner was away. Often or once, the pile comes out the same.
function PlotIncome.settle(profile, now: number, weather: ((number, number) -> { [string]: number })?, incomes: Incomes?)
	local pile = profile.pile
	if pile.at == 0 then
		pile.at = now
		return
	end
	if not (now > pile.at) then
		return -- a clock that runs back pays nothing, and `at` waits for it
	end
	local from = pile.at
	pile.at = now
	local rates = incomes or PlotIncome.incomes(profile)
	local most = PlotIncome.limit(rates)
	if pile.coins >= most then
		return
	end
	if now - from >= Economy.PILE_MINUTES * 60 then
		pile.coins = most
		return
	end
	local minutes = (now - from) / 60
	local grown = rates.total * minutes
	if weather then
		for family, seconds in weather(from, now) do
			grown += (rates.families[family] or 0) * (PlotIncome.WEATHER - 1) * seconds / 60
		end
	end
	pile.coins = math.min(pile.coins + grown, most)
end

-- Coins a minute in this very moment, by cube and in all: `family` is the one whose weather it is.
function PlotIncome.present(incomes: Incomes, family: string?): ({ [number]: number }, number)
	local cubes, total = {}, 0
	for cube, income in incomes.cubes do
		cubes[cube] = if family and incomes.familyOf[cube] == family then income * PlotIncome.WEATHER else income
		total += cubes[cube]
	end
	return cubes, total
end

-- Gives the owner the settled pile in whole Coins and returns them; what is left of one stays.
function PlotIncome.collect(profile): number
	local coins = Rules.earn(profile, math.floor(profile.pile.coins))
	profile.pile.coins -= coins
	return coins
end

return PlotIncome

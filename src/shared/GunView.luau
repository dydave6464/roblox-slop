-- What the screen shows in a guardian fight, as plain numbers: how far the crosshair opens, how full the
-- rolls are, the own health. GunUi draws it; its places are in UiLayout.
local Catalog = require("./Catalog")
local GunRules = require("./GunRules")

local GunView = {}

-- The buttons over the world that make no sense in a fight. Cruise, Up and Down are not here:
-- FlightController takes them away itself.
function GunView.hiddenButtons(): { string }
	return { "fly", "meditate", "plot", "store", "inventory" }
end

---------------------------------------------------------------- slots
-- The slot one notch of the mouse wheel further; the last one is followed by the first.
function GunView.step(slot: number, count: number, up: boolean): number
	if count < 1 then
		return slot
	end
	return (slot - 1 + (if up then -1 else 1)) % count + 1
end

-- Seconds the gun chosen at `now` cannot shoot, when a wait of `seconds` has been running since `from`:
-- the time of a change, but never less than what is left.
function GunView.wait(now: number, from: number, seconds: number): number
	return math.max(GunRules.SWITCH, from + seconds - now)
end

-- The part of the chosen slot that is still covered, `since` seconds after a wait of `seconds` began.
function GunView.cover(since: number, seconds: number): number
	return if seconds > 0 then math.clamp(1 - since / seconds, 0, 1) else 0
end

---------------------------------------------------------------- rolls
-- How full each roll of the store is, and the seconds until the next one is back (nil: all there).
function GunView.rolls(count: number, progress: number): ({ number }, number?)
	local fills = {}
	for i = 1, GunRules.ROLL.charges do
		fills[i] = if i <= count then 1 elseif i == count + 1 then math.clamp(progress, 0, 1) else 0
	end
	if count >= GunRules.ROLL.charges then
		return fills, nil
	end
	return fills, (1 - math.clamp(progress, 0, 1)) * GunRules.ROLL.recharge
end

---------------------------------------------------------------- own health
local LOW = 0.3 -- below this part of it the bar is red

-- How full the bar is, its text, and whether it is low. Rounded up: who lives has at least 1.
function GunView.health(health: number, most: number): (number, string, boolean)
	if not (most > 0 and health > 0) then
		return 0, "0/" .. math.max(math.ceil(if most == most then most else 0), 0), true
	end
	local share = math.min(health / most, 1)
	return share, `{math.ceil(math.min(health, most))}/{math.ceil(most)}`, share < LOW
end

---------------------------------------------------------------- crosshair
local REST, KICK, CLOSE = 7, 12, 0.22 -- pixels, pixels for a shot of damage 1, seconds
local WIDE = 1.3 -- pixels for each degree of a gun's cone
local HIT = 0.25 -- seconds a hit is marked

-- Pixels from the middle to the lines, `since` seconds after the last shot. still: ReducedMotion.
function GunView.open(gunId: string, since: number, still: boolean): number
	local gun = GunRules.guns[gunId] or GunRules.guns.rifle
	local rest = REST + gun.spread * WIDE
	if still or since >= CLOSE then
		return rest
	end
	return rest + KICK * math.sqrt(gun.damage * gun.pellets) * (1 - since / CLOSE) ^ 2
end

-- How clearly the mark of a hit shows, 1 to 0.
function GunView.hitMark(since: number): number
	return math.clamp(1 - since / HIT, 0, 1)
end

---------------------------------------------------------------- the first fight
-- profile.gunsTold: the player has seen this line.
-- planetId: where the fight is; its guardian's hint ends the line.
function GunView.firstLine(profile, touch: boolean, planetId: string?): string?
	if not profile or profile.gunsTold then
		return nil
	end
	local planet = Catalog.planets[planetId]
	return (if touch
		then "Your wings are a gun now. Hold Fire to shoot, tap Roll to dodge"
		else "Your wings are a gun now. Hold to fire, Q to roll") .. (if planet then `. {Catalog.bosses[planet.boss].hint}` else "")
end

return GunView

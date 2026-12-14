-- What an event does to a core and its robot. A trait is the event and its tier: "gold4".
local Traits = {}

-- Everything about a trait, or nil if there is no such trait
function Traits.get(config, trait)
	if type(trait) ~= "string" then
		return nil
	end
	local id, number = string.match(trait, "^(%a+)(%d)$")
	local event, tier = config.Traits[id or ""], tonumber(number)
	local own, shared = event and event[tier], config.Tiers[tier or 0]
	if not own or not shared then
		return nil
	end
	return {
		event = id,
		tier = tier,
		name = own[1],
		income = own[2],
		size = shared.size,
		robot = event.robot,
		robotChance = shared.robot,
	}
end

-- How many times bigger a robot of this height becomes
function Traits.growth(config, trait, height)
	local info = Traits.get(config, trait)
	if not info then
		return 1
	end
	return math.max(1, math.min(config.Tiers[info.tier].grow, config.TallestRobot / height))
end

-- roll is a random number from 0 up to, but not including, 1
function Traits.pick(config, event, roll)
	local left = roll * 100
	for tier, shared in config.Tiers do
		left -= shared.chance
		if left < 0 then
			return event .. tier
		end
	end
	return event .. #config.Tiers
end

return Traits

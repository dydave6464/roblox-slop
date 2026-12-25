-- Who put how many Energy Crystals into a Summoning Device, as long as they lie in it. `p` is a device of Boss:
-- { state, progress, shares = { [Player] = count } }. By the player, not the user id: one who joins again before
-- their last visit is over is somebody else here.
local DeviceShares = {}

function DeviceShares.add(p, player: Player, count: number)
	p.progress += count
	p.shares[player] = (p.shares[player] or 0) + count
end

-- The guardian stands there: they are spent.
function DeviceShares.clear(p)
	p.shares = {}
end

function DeviceShares.empty(p)
	p.progress = 0
	DeviceShares.clear(p)
end

-- Takes a player's share out of an idle device; one that is not idle keeps it. Returns how many crystals that were.
function DeviceShares.takeOut(p, player: Player): number
	local count = if p.state == "idle" then math.min(p.shares[player] or 0, p.progress) else 0
	p.shares[player] = nil
	p.progress -= count
	return count
end

return DeviceShares

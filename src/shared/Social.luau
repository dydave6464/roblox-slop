-- Bonuses for playing with others: friends in the same server and the group of the game.
local Social = {}

Social.groupId = 0 -- 0: there is no group; nothing is checked and nothing is shown
Social.groupBonus = 0.1

local PER_FRIEND, MOST = 0.1, 0.3

function Social.friendBonus(friends: number): number
	return math.min(friends * PER_FRIEND, MOST)
end

return Social

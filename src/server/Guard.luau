-- One step of a loop that must go on for the others when it fails for one. Such loops run several times a
-- second, so a step that keeps failing is reported once for each player, not every time.
local Guard = {}

local reported = setmetatable({}, { __mode = "k" }) -- [player, or "" for no one] = { [what] = true }

-- Runs fn(...). `what`: the step, for the report; `player`: whom it is for, nil for a step for all.
function Guard.run(what: string, player: any, fn: (...any) -> ...any, ...: any)
	local ok, err = pcall(fn, ...)
	if ok then
		return
	end
	local whom = player or ""
	local told = reported[whom] or {}
	reported[whom] = told
	if not told[what] then
		told[what] = true
		warn(what .. " failed" .. (if player then " for " .. tostring(player.UserId) else "") .. ", reported once: " .. tostring(err))
	end
end

return Guard

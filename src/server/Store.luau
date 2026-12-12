-- Keeps players' saves in a Roblox data store.
-- Each save is marked with the server the player is on. Only that server may write it,
-- so two servers can't overwrite each other, and a save that failed to load stays safe.
local Store = {}
Store.__index = Store

local STALE = 75 -- seconds without a save before another server may take over
local BUSY_WAIT, BUSY_TRIES = 5, 16
local ERROR_TRIES = 4

-- now and wait are functions, so tests don't have to wait for real
function Store.new(data, serverId, now, wait)
	return setmetatable({ data = data, serverId = serverId, now = now, wait = wait, mine = {} }, Store)
end

-- Tries again after an error. Returns whether it worked.
function Store:_update(key, change)
	for try = 1, ERROR_TRIES do
		local ok, problem = pcall(function()
			self.data:UpdateAsync(key, change)
		end)
		if ok then
			return true
		end
		if try == ERROR_TRIES then
			warn("Saving: " .. tostring(problem))
		else
			self.wait(try)
		end
	end
	return false
end

-- Returns true and the player's data (nil for a new player), or false if it can't be loaded
function Store:load(key)
	for try = 1, BUSY_TRIES do
		local got, data = false, nil
		local worked = self:_update(key, function(save)
			save = save or {}
			if save.server and save.server ~= self.serverId and self.now() - save.time < STALE then
				got = false
				return nil -- still on another server
			end
			got, data = true, save.data
			return { data = save.data, server = self.serverId, time = self.now() }
		end)
		if not worked then
			return false
		end
		if got then
			self.mine[key] = true
			return true, data
		end
		if try < BUSY_TRIES then
			self.wait(BUSY_WAIT)
		end
	end
	return false
end

-- leaving: the player is going, so another server may load the save right away.
-- Returns whether it was saved. With no data, the old data is kept.
function Store:save(key, data, leaving)
	if not self.mine[key] then
		return false
	end
	if leaving then
		self.mine[key] = nil
	end
	local saved = false
	local worked = self:_update(key, function(save)
		if not save or save.server ~= self.serverId then
			saved = false
			return nil -- another server took over
		end
		saved = true
		return { data = data or save.data, server = if leaving then nil else self.serverId, time = self.now() }
	end)
	if worked and not saved then
		self.mine[key] = nil
	end
	return worked and saved
end

return Store

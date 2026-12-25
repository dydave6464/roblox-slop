-- profile.aside: what a save holds that this version does not know, because a newer one has written it. It waits
-- there, seen by nothing in the game, until a version loads the save that knows it. Each load puts everything back
-- first and then takes out again what it does not know (Profile.reconcile), so nothing is ever in both places.
-- Pure Luau, needs no other module; absent while there is nothing.
--   ascension                              the player's number of ascensions then: after another one what an ascension
--                                          takes is not given back
--   minerals, energy, unlocked, upgrades   by id; an ascension takes them
--   pickaxes                               [id] = true; an ascension takes them
--   fragments, materials, passes           by id
--   wings, waiting, auras                  lists of { at = the place in the whole list, item = the thing as it was }
--   plot, gunSlots                         [cube or slot] = wing id
--   equippedWing, equippedAura, tracked    what was worn, and where the arrow led
--   standIn                                id of the first wing that was lent because no other was known
-- It cannot grow without end: Aside.IDS ids of a kind, Aside.LISTS things in a list, and each thing at most
-- VALUES values and texts of TEXT letters.
local Aside = {}

Aside.IDS = 64
Aside.LISTS = { wings = 300, waiting = 50, auras = 100 } -- the largest storages hold 120 wings and 30 auras
Aside.NAME = 40 -- letters of an id
local VALUES, TEXT = 24, 60

local function isFinite(n): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Aside.isName(s): boolean
	return type(s) == "string" and s ~= "" and #s <= Aside.NAME
end

-- The entries of `tbl` that this version does not know, each as `clean` answers it (nil: broken, it goes). nil for none.
function Aside.unknown(tbl, known: (string) -> boolean, clean: (any) -> any): any
	local ids = {}
	for id, value in tbl do
		if Aside.isName(id) and not known(id) and clean(value) ~= nil then
			table.insert(ids, id)
		end
	end
	if #ids == 0 then
		return nil
	end
	table.sort(ids)
	local out = {}
	for i = 1, math.min(#ids, Aside.IDS) do
		out[ids[i]] = clean(tbl[ids[i]])
	end
	return out
end

-- A copy of an item without its broken values; nil when it is too large to be one.
function Aside.item(item): any
	local left = VALUES
	local function copy(value)
		left -= 1
		if type(value) == "table" then
			local out = {}
			for key, inner in value do
				if left <= 0 then
					break
				elseif Aside.isName(key) or isFinite(key) then
					out[key] = copy(inner)
				end
			end
			return out
		elseif type(value) == "boolean" or isFinite(value) or (type(value) == "string" and #value <= TEXT) then
			return value
		end
		return nil
	end
	local out = copy(item)
	return if left > 0 then out else nil
end

-- The whole list: `list` with the things of `kept` (as Aside.split has made it) at their old places. And whether
-- one of them is `known` now.
function Aside.merge(list, kept, known: (any) -> boolean): ({ any }, boolean)
	local back, returned = {}, false
	for i, entry in ipairs(kept) do
		if type(entry) == "table" and type(entry.item) == "table" then
			table.insert(back, { at = if isFinite(entry.at) then entry.at else math.huge, order = i, item = entry.item })
			returned = returned or known(entry.item)
		end
	end
	table.sort(back, function(a, b)
		return if a.at ~= b.at then a.at < b.at else a.order < b.order
	end)
	local out, following = {}, 1
	for _, item in list do
		while back[following] and back[following].at <= #out + 1 do
			table.insert(out, back[following].item)
			following += 1
		end
		table.insert(out, item)
	end
	for i = following, #back do
		table.insert(out, back[i].item)
	end
	return out, returned
end

-- What stays in the list, and the others as they are kept: at most `most` of them, the first ones. nil for none.
function Aside.split(list, stays: (any) -> boolean, most: number): ({ any }, any)
	local out, kept = {}, {}
	for at, item in list do
		if stays(item) then
			table.insert(out, item)
		elseif #kept < most then
			table.insert(kept, { at = at, item = item })
		end
	end
	return out, if #kept > 0 then kept else nil
end

return Aside

-- One place that hears what players do. Services report with Progress.record; quests, the first
-- flight, the collection book and the like listen with Progress.on.
--
-- kind      amount                detail
-- mine      minerals gained       { mineralId, planetId }
-- energy    Energy Crystals mined { planetId }; they are no minerals
-- sell      Coins gained          -
-- damage    damage to a guardian  { bossId, planetId }; a few times a second, not for each bolt
-- defeat    1                     { bossId, planetId, share }; for each player who did their share
-- chest     1                     { kind = "drift" | "planet" | "moon" | "vault", first }; first: of planet and moon
-- ring      1                     -  (Slipstream Ring)
-- evolve    1                     { wingType, mutation, stars } of the result
-- combine   1                     { wingType, mutation, stars } of the result
-- craft     1                     { wingType, mutation, stars }
-- wing      1                     { wingType, mutation, how = "shop" | "boss" | "craft" | "evolve" | "map" | "nomad" | "robux" | "recycler" }
--                                 every wing gained by own play or purchase, beside the kinds above; never by a trade
-- meditate  1 (a full minute)     -
-- dodge     1, once per roll      -  (a roll that an attack went through)
-- visit     1, on each arrival    { placeId, kind = "planet" | "hidden", first }
-- display   1                     { cube, wingType, mutation }  (a wing put in the plot)
-- pickaxe   1                     { pickaxe }
-- collect   Coins from the plot   -
-- ascend    1                     { ascension }  (the one reached)
local Progress = {}

local listeners = {}

-- callback(player, kind, amount, detail) runs after the profile has changed, in a thread of its own.
-- `detail` is shared by all listeners: only read it. Who changes the profile calls Data.changed.
function Progress.on(callback)
	table.insert(listeners, callback)
end

function Progress.record(player: Player, kind: string, amount: number, detail: { [string]: any }?)
	if not (amount > 0 and amount < math.huge) then
		return
	end
	for _, callback in listeners do
		task.spawn(function()
			local ok, err = pcall(callback, player, kind, amount, detail)
			if not ok then
				warn("Progress listener failed at " .. kind .. ": " .. tostring(err))
			end
		end)
	end
end

-- A wing gained, except by a trade.
function Progress.wing(player: Player, wing, how: string)
	Progress.record(player, "wing", 1, { wingType = wing.wingType, mutation = wing.mutation or "normal", how = how })
end

return Progress

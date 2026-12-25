-- All wing trails for the window that lets the player choose: which there are, what they are called and where they
-- come from. Read from what gives them (the star map, the book, the ascensions), so a new one is here by itself.
local Ascension = require("./Ascension")
local Book = require("./Book")
local Catalog = require("./Catalog")
local Explore = require("./Explore")
local Layout = require("./Layout")
local MapView = require("./MapView")
local Profile = require("./Profile")

local TrailList = {}

type Source = { id: string, name: string, from: string, at: number }
-- where: how to get it, only while it is not owned
export type Entry = { id: string, name: string, owned: boolean, worn: boolean, where: string? }

local function named(id: string): string
	return string.upper(string.sub(id, 1, 1)) .. string.gsub(string.sub(id, 2), "_", " ")
end

local sources: { Source }? = nil

local function allSources(): { Source }
	if sources then
		return sources
	end
	local out: { Source } = {}
	-- The map's gifts are functions: a player who has found everything takes each of them once.
	local finder = Profile.new()
	for _, id in Layout.placeOrder do
		finder.places[id] = true
	end
	for _, id in Layout.spotIds do
		finder.discovered[id] = true
	end
	for _, id in Catalog.planetOrder do
		finder.unlocked[id] = true
	end
	for _, reward in MapView.rewards(finder) do
		local given = Explore.claimMapReward(finder, reward.step)
		if given and given.trail then
			table.insert(out, { id = given.trail, name = (string.gsub(reward.name, " trail$", "")), from = "map", at = reward.step })
		end
	end
	for _, step in Book.steps do
		local id = (step.reward :: any).trail
		if id then
			table.insert(out, { id = id, name = named(id), from = "book", at = step.entries })
		end
	end
	local counts = {}
	for count in Ascension.trails do
		table.insert(counts, count)
	end
	table.sort(counts)
	for _, count in counts do
		table.insert(out, { id = Ascension.trails[count].id, name = Ascension.trails[count].name, from = "ascension", at = count })
	end
	sources = out
	return out
end

local function whereOf(profile, source: Source): string
	if source.from == "map" then
		return if Explore.mapCount(profile) >= source.at then "Waits on the star map" else `Find {source.at} places`
	elseif source.from == "book" then
		return if Book.stepState(profile, source.at) == "ready" then "Waits in the book" else `{source.at} found in the book`
	end
	return `Ascension {source.at}`
end

-- The owned ones first, each half in the order of the map, the book and the ascensions. An owned one from anywhere
-- else (a code, a newer version) comes last of its half.
function TrailList.of(profile): { Entry }
	local owned, locked, known = {}, {}, {}
	for _, source in allSources() do
		local has = profile.trails[source.id] == true
		known[source.id] = true
		table.insert(if has then owned else locked, {
			id = source.id, name = source.name, owned = has, worn = profile.trail == source.id,
			where = if has then nil else whereOf(profile, source),
		})
	end
	local others = {}
	for id in profile.trails do
		if not known[id] then
			table.insert(others, id)
		end
	end
	table.sort(others)
	for _, id in others do
		table.insert(owned, { id = id, name = named(id), owned = true, worn = profile.trail == id })
	end
	table.move(locked, 1, #locked, #owned + 1, owned)
	return owned
end

return TrailList

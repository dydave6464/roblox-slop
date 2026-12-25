-- Every planet of the design is built, but a later one may be reserved again: runs fn as if `planetId` were
-- not there yet, its place known and its gate "coming soon".
local Layout = require("../../src/shared/Layout")

return function(planetId: string, fn)
	local planet, place, gate = Layout.planets[planetId], Layout.places[planetId], nil
	for _, g in Layout.station.gates do
		if g.planetId == planetId then
			gate = g
		end
	end
	Layout.planets[planetId], place.soon, gate.soon = nil, true, true
	local ok, problem = pcall(fn)
	Layout.planets[planetId], place.soon, gate.soon = planet, false, false
	if not ok then
		error(problem, 0)
	end
end

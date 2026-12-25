-- How far the wings really reach, from points of the exported meshes (wing_outline.luau) on the bones as WingRig sets
-- them; not what a box round the parts says.
local roblox = require("@lune/roblox")
local OUTLINE = require("./wing_outline")

local CF, V = roblox.CFrame, roblox.Vector3
local TURN = CF.Angles(0, math.pi, 0)
local Extent = {}

-- points of one list ("out" or "some") of both wings in the axes of the root, as the bones are now
function Extent.points(module, rig, list)
	local all = {}
	for _, side in rig.sides do
		for _, row in OUTLINE[rig.wingType][list] do
			local joint = side.byName[row[1]]
			local place = if joint then module.place(joint, "now") * TURN else CF.new(0, -rig.sunk, 0)
			for i = 2, #row, 3 do
				-- the left wing is the mirror image, bone by bone
				local p = place * V.new(row[i] * side.side, row[i + 1], row[i + 2])
				table.insert(all, p)
			end
		end
	end
	return all
end

-- widest: studs to the side of the farther wing; round: farthest from the upright axis through the root; back: behind it
function Extent.of(module, rig)
	local widest, round, back = 0, 0, 0
	for _, p in Extent.points(module, rig, "out") do
		widest = math.max(widest, math.abs(p.X))
		round = math.max(round, math.sqrt(p.X * p.X + p.Z * p.Z))
		back = math.max(back, p.Z)
	end
	return { widest = widest, round = round, back = back }
end

-- share of the points above the shoulders that crossed over to the side of the other wing
function Extent.crossed(module, rig)
	local points, crossed = Extent.points(module, rig, "some"), 0
	for i, p in points do
		local own = rig.sides[if i <= #points / 2 then 1 else 2].side
		crossed += if p.Y > 0.6 and p.Z > -0.6 and p.X * own < -0.25 then 1 else 0
	end
	return crossed / #points
end

-- How near the bones come to the line on which one sees the middle of the head, from the player's own camera and
-- from straight behind, in studs. The points of the meshes are too far apart to say whether a band covers the head.
local HEAD = V.new(0, 1.35, -0.6)
local EYES = { V.new(0, 4.35, 11.6), V.new(0, 1.35, 20) }
function Extent.head(module, rig)
	local nearest = math.huge
	for _, side in rig.sides do
		for _, joint in side.byName do
			local at = module.place(joint, "now")
			local from, to = at.Position, (at * CF.new(0, joint.data.length, 0)).Position
			for i = 0, 8 do
				local p = from:Lerp(to, i / 8)
				if p.Z > -0.4 then
					for _, eye in EYES do
						local look = (HEAD - eye).Unit
						nearest = math.min(nearest, ((p - eye) - look * (p - eye):Dot(look)).Magnitude)
					end
				end
			end
		end
	end
	return nearest
end

-- share of the points in the lower third of the player's own view: the camera as it is after joining, 12.5 studs
-- behind the head, looking down by 15 degrees, 70 degrees high
local EYE = CF.new(0, 1.15, -0.5) * CF.Angles(math.rad(-15), 0, 0) * CF.new(0, 0, 12.5)
function Extent.low(module, rig)
	local low, all = 0, 0
	for _, p in Extent.points(module, rig, "some") do
		local seen = EYE:PointToObjectSpace(p)
		all += 1
		low += if seen.Z > -0.5 or seen.Y / -seen.Z / math.tan(math.rad(35)) < -1 / 3 then 1 else 0
	end
	return low / all
end

return Extent

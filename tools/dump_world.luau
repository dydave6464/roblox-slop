-- Builds the world outside Studio and prints each region's parts and digest; with a folder it also
-- writes one text file per region, so that two versions can be compared with diff:
--   lune run tools/dump_world.luau [folder]
local fs = require("@lune/fs")
local process = require("@lune/process")

local World = require("../tests/helpers/world")

local folder = process.args[1]
local w = World.build()
for _, region in w.root:GetChildren() do
	print(string.format("%-20s %5d parts  %s", region.Name, World.partCount(region), string.sub(World.digest(w, region), 1, 16)))
	local outlands = region:FindFirstChild("Outlands")
	for _, part in if outlands then outlands:GetChildren() else {} do
		local lights = 0
		for _, d in part:GetDescendants() do
			lights += if d:IsA("Light") then 1 else 0
		end
		print(string.format("    %-20s %5d parts, %d lights", part.Name, World.partCount(part), lights))
	end
	if folder then
		fs.writeFile(`{folder}/{region.Name}.txt`, World.lines(w, region))
	end
end
for _, text in w.warnings do
	print("warning: " .. text)
end

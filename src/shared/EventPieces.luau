-- The moving pieces an event adds: lightning, ice, neon, coins or burning rocks. Made in Blender
-- (cores/build/event_pieces.py). Only for looks, so every player's own device runs it.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Motion = require(script.Parent:WaitForChild("Motion"))
local EventPieces = {}

local designs = {} -- event -> its movement
local function designOf(source, scale)
	local key = source.Name .. scale
	if not designs[key] then
		local data = HttpService:JSONDecode(source.Data.Value)
		designs[key] = { motion = Motion.load(data, scale), until_ = data["until"], restart = {} }
		for _, name in data.restart do
			designs[key].restart[name] = true
		end
	end
	return designs[key]
end

local FAR_JUMP = 15 -- studs: a part that moves this far in one frame is hidden or starts anew

-- What an event adds to a core or a robot. Returns a folder and a function that moves it
-- (seconds, where its feet are), or nil without a model. scale 1 fits a thing of 4 studs.
function EventPieces.new(trait, scale)
	local CoreModels = ReplicatedStorage:FindFirstChild("CoreModels")
	local event, tier = string.match(trait or "", "^(%a+)(%d)$")
	if not event then
		return nil
	end
	local source = CoreModels and CoreModels:FindFirstChild("event-" .. event)
	if not source then
		return nil
	end
	tier = tonumber(tier)
	local design = designOf(source, scale)
	local folder, meshes, parts, rests = Instance.new("Folder"), {}, {}, {}
	folder.Name = "EventPiece"
	for _, mesh in source:GetChildren() do
		local part = mesh:GetAttribute("Part")
		if part then
			local first = tonumber(string.match(part, "^t(%d)_")) or 1
			if first <= tier and tier <= (design.until_[part] or 4) then
				local copy = mesh:Clone()
				copy.Size *= scale
				copy.Parent = folder
				table.insert(meshes, copy)
				table.insert(parts, part)
				table.insert(rests, design.motion.rest[mesh.Name])
			end
		end
	end
	local motion = design.motion
	local function place(name, t)
		local part, f = motion.parts[name], t * motion.fps % motion.frames
		local i = math.floor(f)
		local now, after = part.frames[i + 1], part.frames[(i + 1) % motion.frames + 1]
		local glides = not part.jumps and not (design.restart[name] and i == motion.frames - 1) and (after.Position - now.Position).Magnitude < FAR_JUMP * scale
		return (if glides then now:Lerp(after, f - i) else now) * part.back
	end
	local places = table.create(#meshes)
	return folder, function(t, base)
		local at = {}
		for i, name in parts do
			at[name] = at[name] or base * place(name, t)
			places[i] = at[name] * rests[i]
		end
		workspace:BulkMoveTo(meshes, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return EventPieces

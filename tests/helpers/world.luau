-- Runs src/server/World.luau whole under Lune's Roblox types, with a repeatable Random and no store
-- models, and writes what it built as text, so that two builds can be compared.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local World = {}

local function randomOf(seed)
	local state = math.floor(math.abs(seed)) % 2147483646 + 1
	local function roll()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	return {
		NextNumber = function(_, a, b)
			return if a then a + roll() * (b - a) else roll()
		end,
		NextInteger = function(_, a, b)
			return a + math.floor(roll() * (b - a + 1))
		end,
	}
end

-- What building one instance counts for on the clock the builders see, in seconds: about what this Mac needs. Real time
-- would measure whatever else the computer does.
local WORK = 1e-4

-- The corners of a piece, from its middle and in its own axes, that are part of its shape.
function World.cornersOf(class: string, size, round: boolean?)
	local list = {}
	for _, x in { -0.5, 0.5 } do
		for _, z in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				-- a WedgePart is high at its +Z, a CornerWedgePart at its +X, -Z
				if y < 0 or not ((class == "WedgePart" and z < 0) or (class == "CornerWedgePart" and (x < 0 or z > 0))) then
					local corner = roblox.Vector3.new(x, y, z)
					table.insert(list, size * (if round then corner.Unit * 0.5 else corner))
				end
			end
		end
	end
	return list
end

--[[ Stands in for the engine's GeometryService: one part as large as all of them together, in the axes of the first. What
it was melted from is remembered (World.piecesOf), and its attribute says it in short, so that a digest of the world sees
when a shape changes. ]]
local molten = {} -- the attribute -> { size, pieces = { { class, cf, size, color, shape } } }
World.geometry = {
	UnionAsync = function(_, first, others, options)
		assert(options.SplitApart == false, "loose pieces would come as parts of their own")
		local origin = first.CFrame:Inverse()
		local low, high = roblox.Vector3.one * math.huge, roblox.Vector3.one * -math.huge
		local pieces, told = {}, { first.Material.Name, options.CollisionFidelity.Name }
		for i, part in { first, table.unpack(others) } do
			local cf, shape = origin * part.CFrame, if part:IsA("Part") then part.Shape.Name else ""
			pieces[i] = { class = part.ClassName, cf = cf, size = part.Size, color = part.Color, shape = shape }
			for _, corner in World.cornersOf(part.ClassName, part.Size, shape == "Ball") do
				low, high = low:Min(cf * corner), high:Max(cf * corner)
			end
			local c = part.Color
			table.insert(told, string.format("%s%s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f", part.ClassName, shape, cf.X, cf.Y, cf.Z, part.Size.X, part.Size.Y, part.Size.Z, c.R, c.G, c.B))
		end
		local made = roblox.Instance.new("UnionOperation")
		made.Material, made.Size, made.CFrame = first.Material, high - low, roblox.CFrame.new((low + high) / 2)
		for _, piece in pieces do
			piece.cf = made.CFrame:Inverse() * piece.cf
		end
		local key = string.sub(serde.hash("sha256", table.concat(told, "\n")), 1, 12)
		molten[key] = { size = made.Size, pieces = pieces }
		made:SetAttribute("Melted", key)
		made.ExtentsCFrame = made.CFrame
		return { made }
	end,
}

-- What a part is drawn from, in the world: { { class, cf, size, color, shape } }; a part that was not melted is one piece.
function World.piecesOf(part)
	local from = molten[part:GetAttribute("Melted")]
	if not from then
		return { { class = part.ClassName, cf = part.CFrame, size = part.Size, color = part.Color, shape = if part:IsA("Part") then part.Shape.Name else "" } }
	end
	local scale, list = part.Size.X / from.size.X, {}
	for i, piece in from.pieces do
		local cf = piece.cf
		list[i] = { class = piece.class, cf = part.CFrame * (cf.Rotation + cf.Position * scale), size = piece.size * scale, color = if part.UsePartColor then part.Color else piece.color, shape = piece.shape }
	end
	return list
end

-- Where the corners of what a part is drawn from lie in the world. The box round a melted part is far larger than itself.
function World.placesOf(part)
	local list = {}
	for _, piece in World.piecesOf(part) do
		for _, corner in World.cornersOf(piece.class, piece.size, piece.shape == "Ball") do
			table.insert(list, piece.cf * corner)
		end
	end
	return list
end

-- { root = the World folder, tags = { [tag] = { instances } }, warnings, load = a server module by name, later(seconds) }.
-- geometry: another GeometryService than World.geometry. players: who is there from the start, as Players:GetPlayers answers.
function World.build(geometry, players)
	local w: any = { tags = {}, warnings = {}, workspace = roblox.Instance.new("Folder"), frames = 0, longest = 0, frameBegan = 0, delayed = {} }
	local clock = 0 -- seconds of work so far
	local tagsOf = {}
	local services = {
		Workspace = w.workspace,
		Lighting = roblox.Instance.new("Folder"),
		ServerStorage = roblox.Instance.new("Folder"),
		MaterialService = roblox.Instance.new("Folder"),
		GeometryService = geometry or World.geometry,
		Players = {
			GetPlayers = function()
				return players or {}
			end,
		},
		CollectionService = {
			AddTag = function(_, inst, tag)
				w.tags[tag] = w.tags[tag] or {}
				table.insert(w.tags[tag], inst)
				tagsOf[inst] = tagsOf[inst] or {}
				table.insert(tagsOf[inst], tag)
			end,
			HasTag = function(_, inst, tag)
				return tagsOf[inst] ~= nil and table.find(tagsOf[inst], tag) ~= nil
			end,
		},
	}
	local function names(kind)
		return setmetatable({
			FindFirstChild = function(_, name)
				return if fs.isFile(`src/{kind}/{name}.luau`) then { kind = kind, name = name } else nil
			end,
			WaitForChild = function(_, name)
				return { kind = kind, name = name }
			end,
		}, {
			__index = function(_, name)
				return { kind = kind, name = name }
			end,
		})
	end
	w.storage = services.ServerStorage
	services.ReplicatedStorage = { Shared = names("shared") }
	local env = {
		game = {
			ReplicatedStorage = services.ReplicatedStorage,
			GetService = function(_, name)
				return assert(services[name], "no service " .. name)
			end,
		},
		script = { Parent = names("server") },
		Random = { new = randomOf },
		OverlapParams = { new = function()
			return {}
		end },
		warn = function(text)
			table.insert(w.warnings, text)
		end,
		task = { wait = function() -- a frame goes by
			local root = w.workspace:FindFirstChild("World")
			assert(root and root:FindFirstChild("station"), "the station is not there yet")
			if w.frames > 0 then -- the first one is the station
				w.longest = math.max(w.longest, clock - w.frameBegan)
			end
			w.frames += 1
			w.frameBegan = clock
		end, spawn = function(f) -- a thread of its own: its work does not count as the builder's
			local began = clock
			local ok, problem = coroutine.resume(coroutine.create(f))
			clock = began
			assert(ok, problem)
		end, delay = function(seconds, f, ...) -- waits for w.later
			table.insert(w.delayed, { seconds = seconds, run = f, given = table.pack(...) })
		end },
	}
	for _, name in { "Instance", "CFrame", "Vector3", "Vector2", "Color3", "Enum", "UDim", "UDim2", "ColorSequence", "ColorSequenceKeypoint", "NumberRange", "NumberSequence", "PhysicalProperties", "NumberSequenceKeypoint", "Region3" } do
		env[name] = roblox[name]
	end
	env.Instance = { new = function(class)
		clock += WORK
		return roblox.Instance.new(class)
	end }
	env.os = setmetatable({ clock = function()
		return clock
	end }, { __index = os })
	local loaded = {}
	function env.require(what)
		if what.kind == "shared" then
			return require(`../../src/shared/{what.name}`)
		end
		if not loaded[what.name] then
			loaded[what.name] = luau.load(luau.compile(fs.readFile(`src/server/{what.name}.luau`)), {
				debugName = what.name,
				environment = setmetatable(env, { __index = getfenv() }),
			})()
		end
		return loaded[what.name]
	end
	function w.load(name)
		return env.require({ kind = "server", name = name })
	end
	-- the light and the sky are set on services that Lune does not have
	local source = fs.readFile("src/server/World.luau")
	local world = luau.load(luau.compile((string.gsub(source, "\n\tsetupLighting%(%)", "\n"))), {
		debugName = "World",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	world.start()
	w.longest = math.max(w.longest, clock - w.frameBegan) -- what came after the last pause
	-- lets pass what was put off by up to so many seconds
	function w.later(seconds)
		local now = w.delayed
		w.delayed = {}
		for _, one in now do
			if one.seconds <= seconds then
				one.run(table.unpack(one.given, 1, one.given.n))
			else
				table.insert(w.delayed, one)
			end
		end
	end
	w.root = w.workspace:FindFirstChild("World")
	w.tagsOf = tagsOf
	return w
end

local PROPERTIES = {
	BasePart = { "Size", "CFrame", "Color", "Material", "Transparency", "Reflectance", "CanCollide", "CanQuery", "CanTouch", "CastShadow", "Anchored" },
	Part = { "Shape" },
	UnionOperation = { "UsePartColor" },
	Light = { "Color", "Brightness", "Range", "Shadows" },
	SpecialMesh = { "MeshType" },
	ParticleEmitter = { "Color", "Rate", "Lifetime", "Speed", "SpreadAngle", "Size", "Transparency", "EmissionDirection" },
	BillboardGui = { "Size", "StudsOffset", "MaxDistance" },
	TextLabel = { "Text", "TextColor3", "Size", "Position" },
	ProximityPrompt = { "ActionText", "ObjectText", "MaxActivationDistance" },
	Model = { "ModelStreamingMode" },
}

local function written(value): string
	if typeof(value) == "CFrame" then
		local list = {}
		for i, n in { value:GetComponents() } do
			list[i] = string.format("%.3f", n)
		end
		return (string.gsub(table.concat(list, ","), "%-0%.000", "0.000"))
	elseif typeof(value) == "Vector3" then
		return string.format("%.3f,%.3f,%.3f", value.X, value.Y, value.Z)
	end
	return tostring(value)
end

-- One line per instance under `inst`, children in an order of their own: the order in which they
-- were made does not count.
function World.lines(w, inst, depth: number?): string
	local parts = { string.rep(" ", depth or 0) .. inst.ClassName .. " " .. inst.Name }
	for class, properties in PROPERTIES do
		if inst:IsA(class) then
			for _, property in properties do
				table.insert(parts, property .. "=" .. written(inst[property]))
			end
		end
	end
	for name, value in inst:GetAttributes() do
		table.insert(parts, "@" .. name .. "=" .. written(value))
	end
	for _, tag in w.tagsOf[inst] or {} do
		table.insert(parts, "#" .. tag)
	end
	local head = table.remove(parts, 1)
	table.sort(parts)
	local children = {}
	for _, child in inst:GetChildren() do
		table.insert(children, World.lines(w, child, (depth or 0) + 1))
	end
	table.sort(children)
	return head .. " " .. table.concat(parts, " ") .. "\n" .. table.concat(children)
end

function World.digest(w, inst): string
	return serde.hash("sha256", World.lines(w, inst))
end

-- The part a mineral or an Energy Crystal is clicked by is never drawn (NodeBuilder): what costs is its shape, which counts.
function World.isDrawn(d): boolean
	return d:IsA("BasePart") and not (d.Transparency == 1 and (d:GetAttribute("MineralId") ~= nil or d.Name == "EnergyNode"))
end

function World.partCount(inst): number
	local count = 0
	for _, d in inst:GetDescendants() do
		if World.isDrawn(d) then
			count += 1
		end
	end
	return count
end

return World

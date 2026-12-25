#!/usr/bin/env python3
"""Insert our uploaded boss and merchant models (assets/models/uploads.json) into the place
of a Studio window.

Each is loaded and cleaned by the same code and class whitelist as tools/import_assets.py, checked
against its JSON and GLB (names, part count, shape, mirroring, which way it faces; what the Roblox
importer ordinarily changes is put right: scale, up axis, any turn about the vertical, nesting and
suffixed names, anchoring, a dropped texture another part kept, the package link), coloured, rigged with Motor6Ds on an invisible
anchored Root and stored as ServerStorage.StoreAssets.<name>. A model that fails leaves its
earlier copy untouched. The place is not saved.

Usage: STUDIO_FILE=<name>.rbxl python3 -I tools/import_models.py [name ...]     (no name: all that are uploaded)
The window is said by STUDIO_FILE=<name>.rbxl, or STUDIO_MAIN=1 for the owner's place (tools/studio.py);
without either nothing happens. The first line of the output names it.
"""
import json, os, struct, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_assets  # noqa: E402
from studio import Studio, say_window  # noqa: E402
from upload_models import GUNS, MODELS, NAMES, WINGS, fbx_path, file_hash, load_uploads, text_of, verdict  # noqa: E402

# Neon parts and their colours; everything else keeps its texture. (Neon ignores a texture, so
# the golem's two-coloured crystals stay textured and are helped by lights.)
GLOW = {
    "crystal_golem": {"Eyes": (120, 235, 255), "Core": (100, 215, 255)},
    "lava_titan": {
        "Eyes": (255, 205, 60), "Core": (255, 165, 40), "Torso_Lava": (255, 100, 25),
        "Head_Lava": (255, 100, 25), "Jaw_Lava": (255, 130, 35), "LeftArm_Lava": (255, 100, 25),
        "RightArm_Lava": (255, 100, 25), "LeftForearm_Lava": (255, 100, 25),
        "RightForearm_Lava": (255, 100, 25), "LeftLeg_Lava": (255, 90, 20), "RightLeg_Lava": (255, 90, 20),
    },
    "frost_guardian": {
        "Eyes": (190, 240, 255), "Core": (110, 225, 255), "Torso_Ice": (110, 225, 255),
        "RightForearm_Ice": (110, 225, 255), "LeftLeg_Ice": (110, 225, 255), "RightLeg_Ice": (110, 225, 255),
    },
    "blight_hydra": {
        "Eyes": (240, 255, 110), "Core": (150, 255, 40), "Torso_Sacs": (150, 255, 40), "Tail_Sacs": (150, 255, 40),
        "Neck_Sacs": (150, 255, 40), "NeckTop_Sacs": (150, 255, 40), "Head_Sacs": (150, 255, 40),
        "Neck1_Sacs": (150, 255, 40), "Head1_Sacs": (150, 255, 40), "Neck2_Sacs": (150, 255, 40), "Head2_Sacs": (150, 255, 40),
        "Neck3_Sacs": (150, 255, 40), "Head3_Sacs": (150, 255, 40), "Neck4_Sacs": (150, 255, 40), "Head4_Sacs": (150, 255, 40),
    },
    "star_warden": {
        "Core": (255, 223, 152), "Torso_Light": (255, 223, 152), "Trail_Light": (255, 223, 152), "Head_Light": (255, 223, 152),
        "Eyes": (154, 216, 255), "Halo_Light": (154, 216, 255), "LeftArm_Light": (154, 216, 255), "RightArm_Light": (154, 216, 255),
        "LeftForearm_Light": (154, 216, 255), "RightForearm_Light": (154, 216, 255), "Sword1_Light": (154, 216, 255), "Sword2_Light": (154, 216, 255),
        "Sword3_Light": (154, 216, 255), "Sword4_Light": (154, 216, 255), "Sword5_Light": (154, 216, 255), "Sword6_Light": (154, 216, 255),
    },
    "rift_leviathan": {
        "Eyes": (255, 214, 250), "Core": (255, 120, 235), "Rift": (150, 60, 255), "Torso_Rift": (206, 92, 255),
        "Neck_Rift": (206, 92, 255), "Head_Rift": (206, 92, 255), "Coil_Rift": (206, 92, 255), "Tail_Rift": (206, 92, 255),
    },
    "star_heart": {"Crack_Deep": (255, 122, 20), "Crack": (255, 182, 54), "Crack_Tip": (255, 233, 160)},
    "alien_merchant": {
        "Eyes": (215, 255, 60), "Torso_Trim": (70, 210, 240), "RightForearm_Trim": (90, 225, 255),
        "LeftForearm_Trim": (70, 210, 240), "LeftLeg_Trim": (70, 210, 240), "RightLeg_Trim": (70, 210, 240),
    },
}
# How far a part is seen through; the others are solid. The rift behind the leviathan is a haze, not a wall.
CLEAR = {"rift_leviathan": {"Rift": 0.45}}
# (part, colour, brightness, range). Weak and short for the guardians: the glow is that of the neon, and
# the fighters at their feet must not burn out to white (GuardianModels.luau, LIGHT).
LIGHTS = {
    "crystal_golem": [
        ("Core", (110, 225, 255), 1.2, 20), ("Torso_Crystals", (225, 90, 255), 1, 18),
        ("LeftForearm_Crystals", (90, 220, 255), 0.8, 12), ("RightForearm_Crystals", (225, 90, 255), 0.8, 12),
    ],
    "lava_titan": [("Core", (255, 110, 30), 1.4, 24), ("Head", (255, 150, 40), 1, 16)],
    "frost_guardian": [("Core", (110, 225, 255), 1.4, 24), ("RightForearm_Ice", (110, 225, 255), 1, 16)],
    "blight_hydra": [("Core", (160, 255, 60), 0.7, 24), ("Head", (190, 255, 90), 0.5, 16)],
    "star_warden": [("Core", (255, 215, 130), 1.4, 24), ("Halo", (154, 216, 255), 1, 16)],
    "rift_leviathan": [("Core", (255, 120, 235), 1.2, 24), ("Head_Rift", (206, 92, 255), 1, 20)],
    "star_heart": [],  # StarHeartBuilder lights it, stronger with every piece that breaks off
    "alien_merchant": [("RightForearm_Trim", (90, 225, 255), 1, 7)],
}


def joints_of(name):
    with open(os.path.join(MODELS, name, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def glb_boxes(path):
    """{part name: (lo, hi)} in Roblox axes, feet at the origin, from the GLB exported with the FBX."""
    with open(path, "rb") as f:
        data = f.read()
    length = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + length])
    boxes = {}
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        if any(k in node for k in ("rotation", "scale", "matrix", "children")):
            raise SystemExit(path + ": expected flat, unrotated nodes")
        t = node.get("translation", [0, 0, 0])
        lo, hi = [float("inf")] * 3, [float("-inf")] * 3
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            for i in range(3):
                lo[i] = min(lo[i], t[i] + acc["min"][i])
                hi[i] = max(hi[i], t[i] + acc["max"][i])
        # glTF (x, y, z) is Roblox (-x, y, -z)
        boxes[node["name"]] = ((-hi[0], lo[1], -hi[2]), (-lo[0], hi[1], -lo[2]))
    return boxes


def lua_value(v):
    if isinstance(v, dict):
        return "{" + ", ".join("[%s] = %s" % (json.dumps(k), lua_value(x)) for k, x in v.items()) + "}"
    if isinstance(v, (list, tuple)):
        return "{" + ", ".join(lua_value(x) for x in v) + "}"
    if v is None:
        return "nil"
    return json.dumps(v)


def spec(name, asset_id):
    meta, boxes = joints_of(name), glb_boxes(os.path.join(MODELS, name, name + ".glb"))
    if set(boxes) != set(meta["joints"]):
        raise SystemExit(name + ": the GLB and the JSON name different parts")
    parts = {}
    for part, joint in meta["joints"].items():
        lo, hi = boxes[part]
        parts[part] = {
            "parent": joint["parent"],
            "joint": joint["roblox"],
            "centre": [(a + b) / 2 for a, b in zip(lo, hi)],
            "size": [b - a for a, b in zip(lo, hi)],
            "glow": GLOW[name].get(part),
            "clear": CLEAR.get(name, {}).get(part, 0),
        }
    return {"id": asset_id, "height": meta["height"], "parts": parts, "lights": LIGHTS[name]}


def shared_cleaning():
    """The whitelist, load() (which strips a model) and assertClean() of import_assets.py."""
    lua = import_assets.LUA

    def between(start, stop):
        a, b = lua.index(start), lua.index(stop)
        return lua[a:b]

    return (between("-- Exact class names", "-- A new model holding")
            + between("local function assertClean", "-- Non-colliding meshes"))


HEADER = r'''
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
'''

BODY = r'''
local C = Color3.fromRGB
local function vec(t)
	return Vector3.new(t[1], t[2], t[3])
end

-- the 24 ways an importer can have turned the axes
local TURNS = {}
do
	local axes = { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis }
	for _, x in axes do
		for _, y in axes do
			if math.abs(x:Dot(y)) < 0.5 then
				table.insert(TURNS, CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y)))
			end
		end
	end
end

local function build(name)
	local data = SPECS[name]
	local holder = load(name)

	-- the parts by name
	local found, count, wanted = {}, 0, 0
	-- the importer may suffix a name, or keep it on a model around the mesh ("<name>_Node")
	local function partName(p)
		local at = p
		while at and at ~= holder do
			local key = string.match(at.Name, "([^/]+)$") or at.Name
			key = string.gsub(key, "%.%d+$", "")
			for _, suffix in { "", "_Node", "_mesh", "_Mesh" } do
				local bare = if suffix == "" then key else string.match(key, "^(.*)" .. suffix .. "$")
				if bare and data.parts[bare] then
					return bare
				end
			end
			at = at.Parent
		end
		return nil
	end
	for _, p in partsOf(holder) do
		local key = partName(p)
		assert(key, "unexpected part " .. p.Name)
		assert(not found[key], "two parts named " .. key)
		assert(p:IsA("MeshPart"), key .. " is a " .. p.ClassName)
		found[key], count = p, count + 1
	end
	for key in data.parts do
		wanted += 1
		assert(found[key], "missing part " .. key)
	end
	assert(count == wanted, "part count " .. count .. ", expected " .. wanted)

	local model = Instance.new("Model")
	model.Name = name
	for key, p in found do
		p.Name = key
		p.Parent = model
	end
	for _, d in model:GetDescendants() do
		if d:IsA("Weld") or d:IsA("WeldConstraint") then
			d:Destroy() -- they would fight the rig
		end
	end
	holder:Destroy()

	-- scale, turn and position against the source file
	local expected, expectedMean = {}, Vector3.zero
	for key, info in data.parts do
		expected[key] = vec(info.centre)
		expectedMean += expected[key] / count
	end
	local mean = Vector3.zero
	for _, p in found do
		mean += p.CFrame.Position / count
	end

	-- The best way to lay the parts on the source (mirrored: on its mirror image). For each up
	-- axis the height gives the scale; the turn about the vertical, any angle, follows from where
	-- the parts are.
	local function fit(mirrored)
		local best = { miss = math.huge }
		local function goal(key)
			local off = expected[key] - expectedMean
			return if mirrored then Vector3.new(-off.X, off.Y, off.Z) else off
		end
		for _, turn in TURNS do
			local low, high = math.huge, -math.huge
			for _, p in found do
				local cf, half = turn * p.CFrame, p.Size / 2
				local reach = math.abs(cf.RightVector.Y) * half.X + math.abs(cf.UpVector.Y) * half.Y
					+ math.abs(cf.LookVector.Y) * half.Z
				low, high = math.min(low, cf.Position.Y - reach), math.max(high, cf.Position.Y + reach)
			end
			local scale = data.height / (high - low)
			local along, across = 0, 0
			for key, p in found do
				local d, f = turn * (p.CFrame.Position - mean), goal(key)
				along += f.X * d.X + f.Z * d.Z
				across += f.X * d.Z - f.Z * d.X
			end
			local yaw = math.atan2(across, along)
			local whole = CFrame.Angles(0, yaw, 0) * turn
			local miss = 0
			for key, p in found do
				local off = whole * ((p.CFrame.Position - mean) * scale) - goal(key)
				local cf, size = whole * p.CFrame, p.Size * scale
				local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
				local box = Vector3.new(
					math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
					math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
					math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z)
				miss = math.max(miss, off.Magnitude, (box - vec(data.parts[key].size)).Magnitude / 2)
			end
			if miss < best.miss then
				best = { miss = miss, whole = whole, scale = scale }
			end
		end
		return best
	end
	local best = fit(false)
	assert(not (best.miss > data.height * 0.002 and fit(true).miss < best.miss / 2), "the model arrived mirrored")
	assert(best.miss < data.height * 0.015, string.format("parts do not line up with the source (off by %.2f studs)", best.miss))
	for _, p in found do
		local at = expectedMean + best.whole * ((p.CFrame.Position - mean) * best.scale)
		p.Size = p.Size * best.scale
		p.CFrame = CFrame.new(at) * (best.whole * p.CFrame).Rotation
	end
	local lo, hi = bounds(partsOf(model))
	assert(math.abs((hi.Y - lo.Y) - data.height) < data.height * 0.01, "height " .. (hi.Y - lo.Y))
	assert(math.abs(lo.Y) < data.height * 0.01, "feet at " .. lo.Y)
	-- the features that tell the sides apart: the left arm at -X, the eyes toward -Z (the Star Heart has neither)
	assert(not data.parts.LeftArm or found.LeftArm.CFrame.Position.X < 0 and found.RightArm.CFrame.Position.X > 0, "left and right are swapped")
	assert(not data.parts.Eyes or found.Eyes.CFrame.Position.Z < found.Torso.CFrame.Position.Z, "the eyes do not face the front")

	-- materials. A part is textured by a SurfaceAppearance with a colour map, or by its TextureID;
	-- each model has one atlas, so a part that lost it takes another part's.
	local function surfaceOf(p)
		local surface = p:FindFirstChildOfClass("SurfaceAppearance")
		local ok, map = pcall(function()
			return surface.ColorMap
		end)
		return if ok and map ~= "" then surface else nil
	end
	local donor = nil
	for key, p in found do
		if not data.parts[key].glow and (surfaceOf(p) or p.TextureID ~= "") then
			donor = p
			break
		end
	end
	for key, p in found do
		local glow = data.parts[key].glow
		if glow then
			local surface = p:FindFirstChildOfClass("SurfaceAppearance")
			if surface then
				surface:Destroy()
			end
			p.TextureID = ""
			p.Color = C(glow[1], glow[2], glow[3])
			p.Material = Enum.Material.Neon
		else
			if not surfaceOf(p) and p.TextureID == "" then
				assert(donor, key .. " came without its texture")
				local empty = p:FindFirstChildOfClass("SurfaceAppearance")
				if empty then
					empty:Destroy()
				end
				if surfaceOf(donor) then
					surfaceOf(donor):Clone().Parent = p
				else
					p.TextureID = donor.TextureID
				end
				log(name .. ": " .. key .. " came without a texture, given " .. donor.Name .. "'s")
			end
			p.Color = Color3.new(1, 1, 1)
			p.Material = Enum.Material.SmoothPlastic
		end
		p.Transparency = data.parts[key].clear
		p.Anchored = false
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, true
		p.Massless = true
		p.CastShadow = false
		pcall(function()
			p.CollisionFidelity = Enum.CollisionFidelity.Box
		end)
	end
	for _, light in data.lights do
		local l = Instance.new("PointLight")
		l.Color = C(light[2][1], light[2][2], light[2][3])
		l.Brightness, l.Range, l.Shadows = light[3], light[4], false
		l.Parent = found[light[1]]
	end

	-- the rig: each joint's frame is square to the model, at the joint
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = false, false, false, false
	root.CFrame = CFrame.new(0, data.height / 2, 0)
	root.Parent = model
	model.PrimaryPart = root
	for key, info in data.parts do
		local part0, part1 = if info.parent then found[info.parent] else root, found[key]
		local at = CFrame.new(vec(info.joint))
		local motor = Instance.new("Motor6D")
		motor.Name = key
		motor.Part0, motor.Part1 = part0, part1
		motor.C0 = part0.CFrame:ToObjectSpace(at)
		motor.C1 = part1.CFrame:ToObjectSpace(at)
		motor.Parent = part0
	end

	-- only the whitelist and our own joints go in
	for _, d in model:GetDescendants() do
		if not d:IsA("Motor6D") then
			assert(ALLOWED[d.ClassName], "not allowed in the place: " .. d.ClassName)
		end
	end
	-- what the importer had done: the whole correction, not the part of it left over after the up axis
	local upright = best.whole.YVector.Y > 0.99
	local back = best.whole.ZVector
	local turned = math.floor(math.deg(math.atan2(back.X, back.Z)) + 0.5) % 360
	log(string.format("%s: %d parts, %.1f studs tall, scaled by %.4g, %s, turned %d degrees about the vertical (off by %.3f studs)",
		name, count, hi.Y - lo.Y, best.scale, if upright then "arrived upright" else "stood upright", turned, best.miss))
	return model
end

local folder = ServerStorage:FindFirstChild("StoreAssets")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "StoreAssets"
	folder.Parent = ServerStorage
end
local names, failed = {}, {}
for name in SPECS do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	local ok, result = pcall(build, name)
	if ok then
		local old = folder:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		result.Parent = folder
	else
		table.insert(failed, name)
		log("FAILED " .. name .. ": " .. tostring(result))
	end
end
log(if #failed == 0 then "OK" else "INCOMPLETE: " .. table.concat(failed, ", "))
return table.concat(report, "\n")
'''


def script(specs):
    ids = " ".join("%s = %d," % (name, s["id"]) for name, s in sorted(specs.items()))
    return (HEADER + "local IDS = { " + ids + " }\nlocal SPECS = " + lua_value(specs) + "\n"
            + shared_cleaning() + BODY)


def ready(uploads, argv):
    """The models to import: those named, or all that are uploaded and not held up by moderation."""
    names = argv or [n for n in NAMES if n not in GUNS and n not in WINGS and uploads.get(n, {}).get("assetId")]
    held = [n for n in names if verdict(uploads.get(n, {}).get("moderation")) in ("pending", "rejected")]
    for name in held:
        print("%s: moderation is %s (tools/upload_models.py looks again)" % (name, uploads[name]["moderation"]))
    if held and argv:
        raise SystemExit("Not approved: " + ", ".join(held))
    return [n for n in names if n not in held]


def main(argv):
    say_window()
    uploads = load_uploads()
    names = ready(uploads, argv)
    if not names:
        raise SystemExit("Nothing uploaded and approved yet (assets/models/uploads.json). Run tools/upload_models.py first.")
    specs = {}
    for name in names:
        entry = uploads.get(name, {})
        if name not in NAMES or not entry.get("assetId"):
            raise SystemExit("%s has no uploaded asset id" % name)
        if entry.get("sha256") != file_hash(fbx_path(name)):
            print("warning: %s.fbx changed since it was uploaded" % name)
        specs[name] = spec(name, entry["assetId"])
    studio = Studio()
    try:
        r = studio.call("execute_luau", {"code": script(specs), "datamodel_type": "Edit"}, timeout=600)
    finally:
        studio.close()
    text = text_of(r)
    print(text)
    return 1 if r.get("isError") or not text.rstrip().endswith("OK") else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

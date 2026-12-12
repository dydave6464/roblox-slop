"""Turn land_layout.json into plain boxes, shared by Blender and Roblox.

Output coordinates: x = right, y = forward along the road (0 = back edge of
the base), z = up (0 = top of the base floor). Each box has a centre and size.
"""
import json
import sys


def boxes(layout):
    n, size, gap = layout["lands_per_side"], layout["land_size"], layout["land_gap"]
    half, pad = layout["walkway_width"] / 2, layout["pad_height"]
    t, h, front = layout["wall_thickness"], layout["wall_height"], layout["front_wall_length"]
    s, sh = layout["slot_size"], layout["slot_height"]
    out = []
    for side in (-1, 1):
        for i in range(n):
            land = len(out) and out[-1]["land"] + 1 or 1
            y0 = i * (size + gap)

            def add(name, depth, across, dd, da, z, dz, slot=0):
                out.append({"land": land, "slot": slot, "name": name,
                            "center": [side * (half + depth + dd / 2), y0 + across + da / 2, z + dz / 2],
                            "size": [dd, da, dz]})

            add("Floor", 0, 0, size, size, 0, pad)
            add("WallBack", size - t, 0, t, size, pad, h)
            add("WallSideA", 0, 0, size - t, t, pad, h)
            add("WallSideB", 0, size - t, size - t, t, pad, h)
            add("WallFrontA", 0, t, t, front - t, pad, h)
            add("WallFrontB", 0, size - front, t, front - t, pad, h)
            for p in layout["slots"]:
                add(f"Slot{p['id']}", p["depth"], p["across"], s, s, pad, sh, p["id"])
    return out


if __name__ == "__main__":
    print(json.dumps(boxes(json.load(open(sys.argv[1])))))

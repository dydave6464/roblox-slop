"""Where the scenery goes. Run it to write biomes/layout.json.

x: across the road (0 = middle). y: 0 = end nearest home, 300 = far end.
The road is x -40 to 40, and nothing solid is ever placed on it."""
import json
import math
import pathlib
import random

INNER, OUTER = 41.5, 63.5  # scenery strip between the road and the wall
WALL_X, WALL_THICK = 66.5, 5
# prop: (how many, radius to keep free)
SCATTER = {
    "forest": {"pine": (18, 7.5), "round_tree": (10, 8), "bush": (12, 4.5), "mushroom": (8, 4.5), "log": (4, 6)},
    "lake": {"lake_rock": (8, 7.5), "boat": (4, 8), "buoy": (8, 4), "lily": (12, 6.5), "reeds": (14, 4)},
    "desert": {"cactus": (14, 6), "palm": (7, 9), "desert_rock": (8, 9.5), "buried_cog": (4, 10), "buried_robot": (3, 14)},
    "snow": {"snow_pine": (18, 7.5), "ice_crystal": (8, 6), "snow_bot": (6, 6), "igloo": (3, 12), "snow_drift": (7, 9)},
    "volcano": {"lava_pool": (7, 10), "spikes": (8, 8), "burnt_tree": (10, 6.5), "dark_crystal": (8, 6), "lava_rock": (8, 8)},
}
# prop, x, y, turn, space to keep free in the strip. The tall ones stand behind the wall.
LANDMARKS = {
    "forest": [("giant_tree", -92, 190, 0, 0)],
    "lake": [("lighthouse", 90, 170, 0, 0)],
    "desert": [("stone_arch", 0, 150, 0, 14)],
    "snow": [("ice_gate", 0, 150, 0, 16)],
    "volcano": [("big_volcano", 0, 385, 0, 0)],
}
DISPLAY_END = 90  # the robots on display stand right of the Forest, up to here


def walls(biome, rnd):
    """Boxes: centre x and y, size across and along the road, height."""
    out, end = [], 345 if biome == "volcano" else 300
    for side in (-1, 1):
        y = DISPLAY_END if biome == "forest" and side == 1 else 0
        while y < end:
            along = min(30, end - y)
            out.append({"x": side * WALL_X, "y": y + along / 2, "across": WALL_THICK, "along": along, "height": rnd.choice((15, 17, 19))})
            y += along
    if biome == "forest":
        out.append({"x": 54.5, "y": DISPLAY_END, "across": 29, "along": WALL_THICK, "height": 15})
    return out


def main():
    out = {}
    for n, (biome, props) in enumerate(SCATTER.items()):
        rnd, items, taken = random.Random(100 + n), [], []
        items.append({"prop": f"{biome}_road", "x": 0, "y": 150, "turn": 0, "scale": 1})
        for prop, x, y, turn, keep in LANDMARKS[biome]:
            items.append({"prop": prop, "x": x, "y": y, "turn": turn, "scale": 1})
            for s in ((-52, 52) if x == 0 else (x,)):
                taken += [(s, y, keep)] if keep else []
        if biome == "forest":  # the robots on display stand here
            taken += [(52, y, 12) for y in range(0, DISPLAY_END + 1, 10)]
        for prop, (count, radius) in sorted(props.items(), key=lambda p: -p[1][1]):
            for i in range(count):
                for _ in range(400):
                    side = 1 if i % 2 else -1
                    scale = round(rnd.uniform(.6, .85), 2)
                    q = min(radius * scale, (OUTER - INNER) / 2)
                    x, y = side * rnd.uniform(INNER + q, OUTER - q), rnd.uniform(radius, 300 - radius)
                    if all(math.hypot(x - a, y - b) > radius * scale * .9 + c * .9 for a, b, c in taken):
                        taken.append((x, y, radius * scale))
                        items.append({"prop": prop, "x": round(x, 1), "y": round(y, 1), "turn": rnd.randrange(360), "scale": scale})
                        break
        out[biome] = {"pieces": items, "walls": walls(biome, rnd)}
    path = pathlib.Path(__file__).resolve().parents[1] / "layout.json"
    path.write_text(json.dumps(out, indent=1))
    for biome, items in out.items():
        print(biome, len(items["pieces"]), "pieces", len(items["walls"]), "walls")


if __name__ == "__main__":
    main()

"""Which natural wall and ground each biome gets, and how much of it glows. The shapes are in wall_shapes.py.

Nothing glows in worlds 1 and 2 (the user: "earlier level is basic to see no glows"). World 1 has plain walls,
world 2 some crystals and ore that don't glow. From world 3 on there is more of it every world, from world 4
on it also gives light and smoke."""

FIRST_GLOW = 3  # the first world where something glows; tools/build_biomes.py keeps the scenery to it too
PART = (0, .2, .2, .35, .5, .65, .8, .9)  # part of the wall with something in it, world 1 to 8

# wall, what glows in it, colour of the glow, what lies on top, colour of the loose rocks
LOOK = {
    "forest": ("cliff", "shrooms", "#ffd76b", "#5fa653", "#8d949c"),
    "lake": ("boulders", "flow", "#8fe0ff", "#6dbb52", "#7f8791"),
    "swamp": ("roots", "moss", "#b6e85a", "#6f8a3c", "#5d5a48"),
    "jungle": ("roots", "shrooms", "#5ae0b0", "#49b04a", "#7a7a64"),
    "coral": ("boulders", "shrooms", "#ff9ad0", "#ff8f7a", "#3f95b8"),
    "desert": ("layers", "ore", "#ffc23d", "#efd39a", "#b8763f"),
    "canyon": ("layers", "crystals", "#ffb347", "#eba15c", "#a34a2a"),
    "junk": ("cliff", "flow", "#e0a03a", "#8a6a48", "#8f5a3a"),
    "power": ("cliff", "crystals", "#8dff6a", "#7c9a62", "#5f676c"),
    "neon": ("columns", "crystals", "#ff6ac8", "#4a5080", "#2f3554"),
    "race": ("cliff", "flow", "#8fe0ff", "#5fb04f", "#9aa0a6"),
    "clock": ("layers", "ore", "#ffc94d", "#c99a4a", "#6b4426"),
    "candy": ("boulders", "flow", "#ff8fcf", "#ffc9de", "#b8744a"),
    "mushroom": ("roots", "shrooms", "#c48bff", "#8a5fc4", "#574579"),
    "haunted": ("roots", "shrooms", "#9dff7a", "#4a5642", "#4a4456"),
    "pirate": ("layers", "ore", "#ffd24d", "#e8d3a2", "#7a7062"),
    "ruins": ("cliff", "moss", "#6affd0", "#8aa05b", "#c9bd9c"),
    "toxic": ("cliff", "flow", "#a8f03a", "#6f6a3c", "#5f5a42"),
    "snow": ("boulders", "crystals", "#8fe3ff", "#ffffff", "#c9e2f0"),
    "deep": ("columns", "crystals", "#6fe8ff", "#bfe6fa", "#3a6a98"),
    "crystal": ("cliff", "crystals", "#d07bff", "#5a5484", "#4a4570"),
    "sky": ("clouds", "flow", "#fff0a0", "#ffffff", "#e8f2fb"),
    "volcano": ("columns", "flow", "#ff6a1f", "#57494a", "#2f282c"),
    "under": ("columns", "flow", "#4fb8ff", "#4a2a2e", "#1f1012"),
    "dragon": ("cliff", "flow", "#ff5a2a", "#6a5358", "#4a3d42"),
    "moon": ("boulders", "crystals", "#9fe8ff", "#d5d9e0", "#8f95a2"),
    "mars": ("layers", "crystals", "#ffa04a", "#d67a4d", "#8f3d22"),
    "belt": ("boulders", "ore", "#a08bff", "#5a5570", "#4f4a63"),
    "nebula": ("clouds", "ore", "#ffb0f0", "#7a5ad0", "#4a3a80"),
    "time": ("columns", "flow", "#ffd24d", "#5a5288", "#3a3568"),
    "mirror": ("columns", "crystals", "#a8ecff", "#e8f1fa", "#8fa0b8"),
    "updown": ("roots", "shrooms", "#ffb85a", "#8fd06a", "#6a5f8a"),
    "tree": ("roots", "shrooms", "#ffd67a", "#6cc07a", "#7d8579"),
    "storm": ("cliff", "crystals", "#8fdcff", "#5f6f80", "#475366"),
    "shadow": ("roots", "moss", "#b45aff", "#3a2e4c", "#2b2138"),
    "titan": ("cliff", "flow", "#ff8a2b", "#7a6450", "#7b8188"),
    "gods": ("cliff", "flow", "#ffe07a", "#a8bf6a", "#fbf7ec"),
    "sun": ("columns", "flow", "#ffc22d", "#a8390f", "#5f1a08"),
    "horizon": ("boulders", "crystals", "#a86aff", "#3b3158", "#2a2340"),
    "first": ("cliff", "flow", "#6fe6ff", "#8fd0a0", "#a9b6cf"),
}
ALSO = {"first": "crystals", "sun": "crystals", "gods": "crystals", "titan": "ore", "horizon": "flow", "shadow": "crystals", "storm": "flow", "mirror": "flow", "tree": "moss", "updown": "moss"}  # a second thing that glows, worlds 7 and 8


def shade(color, k):
    """k < 1 darker, k > 1 lighter."""
    v = [int(color.strip("*#")[i:i + 2], 16) for i in (0, 2, 4)]
    return "#" + "".join(f"{round(min(255, c * k if k <= 1 else c + (255 - c) * (k - 1))):02x}" for c in v)


def tints(b):
    wall, _, glow, top, rocks = LOOK[b["id"]]
    dark = sum(int(b["ground"][i:i + 2], 16) for i in (1, 3, 5)) < 240
    glow = ("*" if b["world"] >= FIRST_GLOW else "") + glow
    return {"wall": {"Primary": b["wall"], "Secondary": shade(b["wall"], 1.14 if dark else .84), "White": top, "Dark": rocks, "Glow": glow},
            "ground": {"Primary": b["ground"], "Secondary": shade(b["ground"], .86 if not dark else 1.07), "White": shade(b["ground"], 1.12 if not dark else 1.13), "Dark": rocks, "Glow": glow}}


def nature(b, walls, end, rnd):
    """Pieces of wall and ground, lights and smoke. walls: the boxes that stop players (invisible)."""
    w, (wall, main, glow, _, _) = b["world"], LOOK[b["id"]]
    glows = [main] + ([ALSO[b["id"]]] if b["id"] in ALSO else [])
    pieces, smoke, lights = [], [], []
    for s in (-1, 1):
        side = [x for x in walls if x["along"] > x["across"] and (x["x"] > 0) == (s > 0)]
        n = len(side)
        order = list(range(n)); rnd.shuffle(order)
        lit = set(order[:round(n * PART[w - 1])])
        for i, x in enumerate(side):
            name = f"{wall}-{glows[i % len(glows)]}-{1 + (i + (s > 0)) % 2}" if i in lit else f"{wall}-plain-{1 + (i + (s > 0)) % 2}"
            size = x["along"] / 30
            pieces.append({"prop": name, "x": s * 66.5, "y": round(x["y"], 1), "turn": 90 if s < 0 else 270, "scale": 1, "stretch": [round(size * 1.0, 3), 1, round(x["height"] / 24, 3)], "tint": "wall"})
            if i in lit and w >= 4:
                lights.append({"at": [s * 59, round(x["y"], 1), 7], "color": glow, "far": 18 + w, "strength": round(w * .3, 2)})
                if w >= 5 or i % 2:  # it rises from what glows, close to the wall
                    smoke.append({"color": glow, "at": [s * 60.5, round(x["y"], 1), .6], "size": [4, 14, .4], "rate": round(1 + w * .25, 2), "clear": (.75, .7, .65, .6, .55)[w - 4], "light": .6, "rise": 2.2})
        start = side[0]["y"] - side[0]["along"] / 2
        y = start + 9
        while y < end - 6:
            def ground(kind, x, yy):
                pieces.append({"prop": f"ground_{kind}-{rnd.randint(1, 2)}", "x": round(x, 1), "y": round(yy, 1), "turn": rnd.randrange(360), "scale": 1, "tint": "ground"})
            ground("patch", s * 51, y)
            if rnd.random() < .6:
                ground("stones", s * 52, y + rnd.uniform(-6, 6))
            if w >= 2 and rnd.random() < .25 + w * .06:
                ground("tufts", s * 52, y + 10)
            y += 20
        for k in range(max(0, w - 3)):  # pools of it, worlds 4 and up
            if main in ("flow", "crystals", "moss"):
                yy = start + (end - start) * (k + rnd.uniform(.25, .75)) / (w - 3)
                pieces.append({"prop": f"ground_pool-{1 + k % 2}", "x": s * 55, "y": round(yy, 1), "turn": rnd.randrange(360), "scale": 1, "tint": "ground"})
    for x in walls:
        if x["across"] > x["along"]:  # the short wall behind the robots on display
            pieces.append({"prop": f"{wall}-plain-1", "x": x["x"], "y": x["y"], "turn": 0, "scale": 1, "stretch": [round(x["across"] / 30, 3), 1, round(x["height"] / 24, 3)], "tint": "wall"})
    return pieces, lights, smoke

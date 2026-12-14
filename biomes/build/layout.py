"""Where the scenery goes. Run it to write biomes/layout.json.

x: across the road (0 = middle). y: 0 = end nearest home, 300 = far end.
The road is x -40 to 40, and nothing solid is ever placed on it."""
import json
import math
import pathlib
import random

from nature import nature, tints

INNER, OUTER = 41.5, 63.5  # scenery strip between the road and the wall
WALL_X, WALL_THICK = 66.5, 5
# prop: (how many, radius to keep free)
SCATTER = {
    "forest": {"pine": (18, 7.5), "round_tree": (10, 8), "bush": (12, 4.5), "mushroom": (8, 4.5), "log": (4, 6)},
    "lake": {"lake_rock": (8, 7.5), "boat": (4, 8), "buoy": (8, 4), "lily": (12, 6.5), "reeds": (14, 4)},
    "desert": {"cactus": (14, 6), "palm": (7, 9), "desert_rock": (8, 9.5), "buried_cog": (4, 10), "buried_robot": (3, 14)},
    "snow": {"snow_pine": (18, 7.5), "ice_crystal": (8, 6), "snow_bot": (6, 6), "igloo": (3, 12), "snow_drift": (7, 9)},
    "volcano": {"lava_pool": (7, 10), "spikes": (8, 8), "burnt_tree": (10, 6.5), "dark_crystal": (8, 6), "lava_rock": (8, 8)},
    "jungle": {"jungle_tree": (16, 8), "banana": (9, 8), "fern": (14, 5), "snapper": (7, 5), "totem": (5, 5)},
    "swamp": {"willow": (12, 8), "glow_stump": (9, 5), "slime_pool": (6, 8), "swamp_lamp": (9, 4.5), "toad_rock": (5, 5), "reeds": (12, 4), "moss_rock": (7, 6)},
    "canyon": {"mesa_rock": (9, 9), "balance_rock": (8, 6), "mine_cart": (6, 7.5), "dry_bush": (12, 4), "gold_rock": (8, 6.5)},
    "mushroom": {"blue_shroom": (10, 8), "pink_shroom": (10, 7), "tall_shroom": (10, 5), "spore_puff": (10, 4), "shroom_house": (4, 8), "plain_shroom": (14, 4)},
    "coral": {"branch_coral": (9, 5.5), "blue_coral": (8, 5.5), "brain_coral": (7, 7), "tube_sponge": (9, 5), "kelp": (12, 4), "clam": (7, 5)},
    "junk": {"scrap_pile": (9, 8), "car_cube": (7, 6), "tire_stack": (9, 5.5), "ooze_barrel": (7, 6.5), "dead_arm": (5, 8)},
    "clock": {"brass_lamp": (9, 4), "gear_stack": (7, 7.5), "clock_house": (8, 8), "key_statue": (5, 5), "steam_pipes": (7, 6), "brass_crate": (8, 4.5), "low_gear": (8, 5)},
    "power": {"transformer": (7, 6), "power_pole": (8, 6), "reactor_tank": (6, 7), "hot_pipes": (6, 7.5), "cable_reel": (9, 5), "concrete_block": (10, 5)},
    "race": {"race_flag": (9, 7), "tire_wall": (12, 6), "traffic_cone": (12, 4), "race_car": (5, 8.5), "grandstand": (5, 10), "speed_sign": (7, 4.5)},
    "neon": {"neon_block": (9, 9), "neon_lamp": (8, 4.5), "holo_sign": (6, 5.5), "neon_palm": (9, 5.5), "vending": (6, 4), "hover_car": (4, 6.5), "city_planter": (9, 5), "city_bench": (8, 4.5)},
    "candy": {"lollipop": (10, 6), "candy_cane": (9, 5), "gumdrop": (11, 5.5), "cupcake": (7, 5), "ice_cream": (7, 4), "cookie_stack": (6, 6.5), "marshmallow": (9, 5)},
    "crystal": {"blue_shard": (9, 5), "pink_shard": (9, 5), "geode": (6, 6), "cave_lantern": (7, 4), "stalagmite": (10, 5.5), "cave_rock": (9, 7)},
    "haunted": {"spooky_tree": (12, 8), "pumpkin": (8, 5.5), "ghost": (6, 4), "cauldron": (5, 4.5), "grave": (12, 5.5), "dead_bush": (10, 4)},
    "sky": {"float_island": (8, 7), "windmill": (6, 7), "sky_balloon": (6, 6), "sky_pillar": (7, 4), "cloud_puff": (14, 5.5), "broken_pillar": (8, 7)},
    "dragon": {"dragon_nest": (6, 6), "dragon_skull": (5, 7.5), "brazier": (9, 4), "war_banner": (7, 4), "treasure": (6, 6), "peak_rock": (11, 7), "rib_bone": (8, 6)},
    "pirate": {"treasure_chest": (7, 6), "cannon": (6, 7), "rum_barrels": (7, 5.5), "pirate_flag": (6, 6), "palm": (7, 9), "sand_rock": (8, 6.5), "beach_grass": (12, 4)},
    "ruins": {"ruin_column": (9, 5), "broken_statue": (6, 7), "ruin_arch": (6, 6), "glyph_stone": (7, 4), "ruin_blocks": (11, 6), "fern": (10, 5)},
    "deep": {"ice_spire": (9, 6), "frozen_bot": (6, 6), "glow_kelp": (10, 4), "angler": (6, 6), "deep_rock": (9, 6.5), "ice_chunk": (9, 4.5)},
    "toxic": {"toxic_barrel": (8, 7.5), "mutant_tree": (9, 6.5), "gas_sign": (6, 4.5), "acid_pipe": (6, 7), "gas_mask": (5, 6), "dead_rock": (9, 6), "cracked_slab": (9, 5.5)},
    "under": {"soul_flame": (9, 4), "skull_pile": (7, 5.5), "hell_spike": (9, 6.5), "chain_post": (6, 4), "soul_lantern": (6, 4), "hell_rock": (9, 6.5), "old_bones": (8, 4.5)},
    "moon": {"moon_crater": (8, 6.5), "moon_flag": (6, 6), "moon_rover": (6, 6.5), "space_dome": (6, 7.5), "moon_rock": (9, 6), "moon_pebbles": (9, 4)},
    "mars": {"mars_spire": (9, 6), "solar_panel": (7, 6.5), "alien_plant": (9, 5), "mars_base": (6, 7), "mars_rock": (9, 6.5), "mars_crater": (7, 6)},
    "belt": {"floating_rock": (9, 6.5), "ore_rock": (8, 6), "mining_drone": (7, 7), "beacon": (7, 4), "space_rock": (9, 6.5), "small_rocks": (9, 4.5)},
    "nebula": {"pink_cloud": (9, 6), "blue_cloud": (9, 6), "star_lamp": (8, 4), "orbit_orb": (7, 5.5), "comet": (6, 6.5), "dark_cloud": (12, 5)},
    "time": {"hourglass": (8, 4.5), "melted_clock": (7, 5), "time_shard": (8, 5), "broken_gear": (6, 7.5), "time_door": (6, 5), "time_rock": (9, 6.5), "time_tile": (9, 5)},
    "mirror": {"mirror_shard": (9, 5), "standing_mirror": (7, 5), "mirror_ball": (8, 4.5), "twin_bot": (6, 5), "silver_tree": (9, 5.5), "mirror_rock": (8, 5.5)},
    "updown": {"flipped_house": (7, 6), "flipped_lamp": (8, 4), "flipped_tree": (9, 4.5), "small_tower": (7, 5), "lost_car": (7, 5.5), "city_rubble": (9, 5)},
    "tree": {"big_root": (8, 7), "giant_leaf": (8, 5), "sap_fruit": (9, 4.5), "acorn_hut": (6, 5), "big_fern": (10, 5.5), "moss_stone": (8, 5.5)},
    "storm": {"storm_cloud": (8, 6), "lightning_rod": (8, 4), "bent_tree": (9, 5.5), "wind_turbine": (6, 6), "storm_crystal": (8, 5), "storm_rock": (9, 6)},
    "shadow": {"shadow_tree": (11, 6), "eye_bush": (9, 5), "shadow_hand": (7, 5), "dark_lantern": (8, 4.5), "shadow_wisp": (6, 4.5), "shade_rock": (8, 6)},
    "titan": {"titan_skull": (7, 6.5), "titan_hand": (7, 6), "titan_sword": (8, 5), "titan_gear": (7, 6.5), "titan_core": (6, 6), "grave_rubble": (9, 5)},
    "gods": {"god_column": (9, 4.5), "god_statue": (7, 5.5), "god_bowl": (8, 4), "olive_tree": (8, 5), "god_cloud": (10, 5.5), "gold_lyre": (6, 5)},
    "sun": {"fire_arc": (7, 6), "sun_flame": (9, 4.5), "sun_crystal": (8, 5), "small_sun": (6, 5.5), "lava_boil": (8, 5.5), "sun_rock": (9, 6.5)},
    "horizon": {"pulled_rock": (9, 5.5), "small_hole": (6, 5.5), "broken_planet": (7, 5), "space_wreck": (6, 6.5), "void_crystal": (8, 5), "void_rock": (9, 6)},
    "first": {"first_pillar": (9, 4), "small_core": (8, 4.5), "first_bot": (7, 4.5), "light_tree": (8, 5.5), "first_shard": (8, 5), "first_tile": (8, 5.5)},
}
# prop, x, y, turn, space to keep free in the strip. The tall ones stand behind the wall.
LANDMARKS = {
    "forest": [("giant_tree", -92, 190, 0, 0)],
    "lake": [("lighthouse", 90, 170, 0, 0)],
    "desert": [("stone_arch", 0, 150, 0, 14)],
    "snow": [("ice_gate", 0, 150, 0, 16)],
    "volcano": [("big_volcano", -152, 180, 0, 0)],
    "jungle": [("jungle_temple", 104, 180, 0, 0)],
    "swamp": [("swamp_hut", -92, 170, 0, 0)],
    "canyon": [("canyon_bridge", 0, 150, 0, 15)],
    "mushroom": [("great_shroom", -100, 180, 0, 0)],
    "coral": [("whale_bones", 0, 150, 0, 36), ("shipwreck", 112, 215, 270, 0)],
    "junk": [("scrap_crane", 118, 170, 0, 0)],
    "clock": [("clock_tower", -92, 175, 0, 0)],
    "power": [("cooling_towers", 100, 140, 0, 0)],
    "race": [("start_arch", 0, 150, 0, 12)],
    "neon": [("neon_skyline", -100, 170, 90, 0)],
    "candy": [("candy_arch", 0, 150, 0, 16)],
    "crystal": [("giant_crystal", -108, 170, 0, 0)],
    "haunted": [("haunted_house", 106, 175, 0, 0)],
    "sky": [("rainbow", 0, 150, 0, 14)],
    "dragon": [("dragon_mountain", -158, 170, 90, 0)],
    "pirate": [("skull_rock", -104, 175, 0, 0)],
    "ruins": [("stone_giant", -96, 180, 90, 0)],
    "deep": [("ice_palace", -112, 170, 90, 0)],
    "toxic": [("toxic_tank", 100, 175, 0, 0)],
    "under": [("hell_gate", 0, 150, 0, 14)],
    "moon": [("moon_rocket", 102, 180, 0, 0)],
    "mars": [("mars_city", -120, 170, 0, 0)],
    "belt": [("rock_arch", 0, 150, 0, 14), ("ringed_planet", 140, 210, 0, 0)],
    "nebula": [("nebula_ring", 0, 150, 0, 14)],
    "time": [("great_clock", -122, 170, 90, 0)],
    "mirror": [("great_mirror", 116, 175, 270, 0)],
    "updown": [("sky_city", 0, 150, 0, 0)],
    "tree": [("world_tree", -114, 165, 90, 0)],
    "storm": [("tornado", 128, 170, 270, 0)],
    "shadow": [("shadow_beast", -124, 170, 90, 0)],
    "titan": [("fallen_titan", 130, 170, 270, 0)],
    "gods": [("god_temple", -112, 165, 90, 0)],
    "sun": [("phoenix", 122, 170, 270, 0)],
    "horizon": [("black_hole", -146, 170, 90, 0)],
    "first": [("first_core", 0, 396, 0, 0)],
}
BIGGER = {"haunted_house": 1.3, "fallen_titan": 1.35, "stone_giant": 1.15, "shadow_beast": 1.25}
LAST = ("first",)  # the road ends behind this one: ground and walls go on a bit
DISPLAY_END = 90  # the robots on display stand right of the Forest, up to here


def heights(world):
    low = 24 + (world - 1) * 3 / 7
    return [round(low + x, 1) for x in (0, 1.5, 3)]


def walls(biome, world, rnd):
    """Boxes: centre x and y, size across and along the road, height."""
    out, end = [], 345 if biome in LAST else 300
    for side in (-1, 1):
        y = DISPLAY_END if biome == "forest" and side == 1 else 0
        while y < end:
            along = min(30, end - y)
            out.append({"x": side * WALL_X, "y": y + along / 2, "across": WALL_THICK, "along": along, "height": rnd.choice(heights(world))})
            y += along
    if biome == "forest":
        out.append({"x": 54.5, "y": DISPLAY_END, "across": 29, "along": WALL_THICK, "height": heights(world)[0]})
    return out


def main():
    out, here = {}, pathlib.Path(__file__).resolve().parents[1]
    info = {b["id"]: b for b in json.loads((here / "biomes.json").read_text())}
    for n, (biome, props) in enumerate(SCATTER.items()):
        rnd, items, taken = random.Random(100 + n), [], []
        items.append({"prop": f"{biome}_road", "x": 0, "y": 150, "turn": 0, "scale": 1})
        for prop, x, y, turn, keep in LANDMARKS[biome]:
            items.append({"prop": prop, "x": x, "y": y, "turn": turn, "scale": BIGGER.get(prop, 1)})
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
        wall = walls(biome, info[biome]["world"], rnd)
        shapes, lights, smoke = nature(info[biome], wall, 300, rnd)
        out[biome] = {"pieces": items, "walls": wall, "nature": shapes, "tints": tints(info[biome]), "lights": lights, "smoke": smoke, **({"last": True} if biome in LAST else {})}
    (here / "layout.json").write_text(json.dumps(out, indent=1))
    for biome, items in out.items():
        print(biome, len(items["pieces"]), "pieces", len(items["walls"]), "walls", len(items["nature"]), "natural", len(items["lights"]), "lights", len(items["smoke"]), "smoke")


if __name__ == "__main__":
    main()

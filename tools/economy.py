"""How fast players get rich in World 1, with and without events.

Run after every change to income, prices, cores or events:
    python3 tools/economy.py
Reads today's numbers from src/shared/Config.luau. A player here never rests, never
fights with a team, and always takes the best core they can outrun. So compare the
columns with each other; real players are slower.
"""
import multiprocessing, random, re, statistics
from pathlib import Path

SRC = (Path(__file__).resolve().parent.parent / "src/shared/Config.luau").read_text()

def block(name):
    start = SRC.index(re.search(r"\n\t" + name + r" = \{", SRC).group(0))
    i = depth = SRC.index("{", start); depth = 0
    for j in range(i, len(SRC)):
        depth += {"{": 1, "}": -1}.get(SRC[j], 0)
        if depth == 0:
            return SRC[i:j + 1]

def pairs(text):
    return {a or b: float(n) for a, b, n in re.findall(r'(?:\["([\w-]+)"\]|(\w+)) = ([\d.]+)', text)}

def numbers(text):
    return [float(n) for n in re.findall(r"[\d.]+", text)]

def single(name):
    return float(re.search(r"\n\t" + name + r" = ([\d.]+)", SRC).group(1))

INCOME, GUARD = pairs(block("Income")), pairs(block("GuardSpeeds"))
BIOMES = [(name, [(r, float(w)) for r, w in re.findall(r'\{ "([\w-]+)", (\d+) \}', line)])
          for name, line in re.findall(r"\n\t\t(\w+) = (\{ \{.*)", block("Biomes"))]
SPEEDS, SPACE_PRICES, LEVELS = numbers(block("SpeedPrices")), numbers(block("SpacePrices")), numbers(block("LevelSeconds"))
START_SPACES, BONUS = int(single("StartSpaces")), single("LevelBonus")
STAY = int(single("CoreStaySeconds"))  # then a core nobody took makes room for a new one
WAKE, WAKE_STUDS, REACH = single("GuardWakeSeconds"), single("GuardWakeStuds"), single("GuardReach")

# The income bonus of tiers 1 to 4, and how many of 100 event cores have that tier
TIER_CHANCE = [float(n) for n in re.findall(r"chance = (\d+)", block("Tiers"))]
TRAIT = {name: [float(n) for n in re.findall(r'\{ "[^"]+", ([\d.]+) \}', line)]
         for name, line in re.findall(r"\n\t\t(\w+) = (\{ robot = .*)", block("Traits"))}
TITAN = TRAIT.pop("titan")
PLANNED_SPACES = [500, 2500, 10000, 50000, 300000, 1500000, 7500000]  # with events, see gameplay.md
BIOME_LENGTH = 300
BASE_WALK = 150  # studs from the start of the road to a dock, about

def play(hours, events, seed, flat=False, spaces_for_sale=None, level_trait=False, others=0.0):
    rng = random.Random(seed)
    SPACES = spaces_for_sale or SPACE_PRICES
    def core(b, double=False):
        kinds = BIOMES[b][1]
        weights = [w * (2 if double and i else 1) for i, (_, w) in enumerate(kinds)]
        return [b, rng.choices([k for k, _ in kinds], weights)[0], 1, rng.uniform(12, BIOME_LENGTH - 12), False]
    def bonus(name):
        tiers = TITAN if name == "titan" else TRAIT[name]
        return tiers[1] if flat else rng.choices(tiers, TIER_CHANCE)[0]
    road = [core(b) for b in range(5) for _ in range(6)]
    t = money = 0.0
    ups, spaces, robots, refill = 0, START_SPACES, [], []
    done, marks = {}, {}
    total = cheapest = 0
    order, last = [], None
    event = None
    worth = lambda r: INCOME[r[0]] * r[1] * (1 + BONUS * (r[2] - 1))
    target = None
    while t < hours * 3600:
        t += 1
        if t % STAY == 0:
            road = [core(c[0]) if c[2] == 1 and not c[4] else c for c in road]
        money += total
        for item in [x for x in refill if x[0] <= t]:
            refill.remove(item); road.append(core(item[1]))
        if events:
            slot, into = int(t // 600) % 6, t % 600
            if slot == 0 and into == 1:
                names = list(TRAIT); rng.shuffle(names)
                if names[0] == last: names[0], names[1] = names[1], names[0]
                order, last = names, names[-1]
            if slot and into <= 180:
                event = order[slot - 1]
                plain = [c for c in road if c[2] == 1]
                if event == "gold":
                    if into in (1, 90):
                        for b in range(5):
                            here = [c for c in plain if c[0] == b]
                            if here: rng.choice(here)[2] = bonus(event)
                elif into % 10 == 0:
                    if event == "meteor":
                        c = core(int(into // 10) % 5, True); c[2], c[4] = bonus(event), True; road.append(c)
                    elif plain:
                        rng.choice(plain)[2] = bonus(event)
            elif event:
                event = None
                road = [c for c in road if not c[4]]
                for c in road: c[2] = 1
            for c in [c for c in road if c[2] > 1 and rng.random() < others]:
                road.remove(c)
                if not c[4]: refill.append((t + 10, c[0]))
        # spend: always the cheapest thing that is for sale
        while money >= cheapest:
            speed = 16 + 2 * ups
            shop = []
            if ups < len(SPEEDS): shop.append((SPEEDS[ups], "speed", None))
            if spaces < START_SPACES + len(SPACES) and len(robots) == spaces:
                shop.append((SPACES[spaces - START_SPACES], "space", None))
            # the weakest robot of a full land will be replaced soon, so it gets no levels
            skip = min(robots, key=worth) if len(robots) == START_SPACES + len(SPACES) else None
            for r in robots:
                if r[2] <= len(LEVELS) and r is not skip:
                    shop.append((LEVELS[r[2] - 1] * INCOME[r[0]] * (r[1] if level_trait else 1), "level", r))
            cheapest = float('inf')
            if not shop: break
            price, what, r = min(shop, key=lambda s: s[0])
            cheapest = price
            if money < price: break
            money -= price
            cheapest = 0
            if what == "speed": ups += 1
            elif what == "space": spaces += 1
            else: r[2] += 1
        if ups == len(SPEEDS): done.setdefault("Top speed", t / 3600)
        for n in (8, 10, 11, 12):
            if spaces >= n: done.setdefault("%d spaces" % n, t / 3600)
        total = sum(map(worth, robots))
        for goal in (1000, 5000, 10000, 20000):
            if total >= goal: done.setdefault("$%s/s" % format(goal, ","), t / 3600)
        if t % 3600 == 0:
            plain = sum(worth(r) / r[1] for r in robots)
            marks[int(t // 3600)] = total, total / plain if plain else 1
        if target:
            if t < target[0]: continue
            new = [target[1], target[2], 1]
            if len(robots) >= spaces: robots.remove(min(robots, key=worth))
            robots.append(new); target = None; cheapest = 0; total = sum(map(worth, robots))
        speed = 16 + 2 * ups
        # Titan: once an hour, two minutes of work, the rarity of the best robot up to Fusion
        if events and t % 3600 == 60 and robots:
            rank = list(INCOME)
            best = min(max(rank.index(r[0]) for r in robots), rank.index("fusion"))
            target = (t + 120, rank[best], bonus("titan")); continue
        low = 0 if len(robots) < spaces else min(map(worth, robots))
        options = []
        for c in road:
            far, g = (c[0] + 1) * BIOME_LENGTH, GUARD[BIOMES[c[0]][0]]
            depth = c[0] * BIOME_LENGTH + c[3]
            if speed < g and far - g * max(0, depth / speed - min(WAKE, WAKE_STUDS / speed)) <= REACH + 5: continue
            gain = INCOME[c[1]] * c[2] - low
            trip = 2 * (depth + BASE_WALK) / speed + 3
            options.append((gain / trip, trip, c))
        # With nothing better on the road, it still swaps its weakest robot: a new core only
        # appears after one is plugged in, so this is how a player looks for a Starcore.
        if options:
            _, trip, c = max(options, key=lambda o: o[0])
            road.remove(c)
            if not c[4]: refill.append((t + trip + 10, c[0]))
            target = (t + trip, c[1], c[2])
    return done, marks

def one(job):
    hours, seed, options = job
    return play(hours, seed=seed, **options)

def table(columns, hours=20, runs=40):
    goals = ["Top speed", "8 spaces", "10 spaces", "11 spaces", "12 spaces", "$1,000/s", "$5,000/s", "$10,000/s", "$20,000/s"]
    with multiprocessing.Pool() as pool:
        results = {name: pool.map(one, [(hours, s, kw) for s in range(runs)]) for name, kw in columns.items()}
    def show(title, value):
        print("%-22s" % title + "".join("%16s" % value(results[c]) for c in columns))
    print("%-22s" % "Hours until" + "".join("%16s" % c for c in columns))
    for goal in goals:
        show(goal, lambda rs: "%.2f" % statistics.median(r[0].get(goal, float("inf")) for r in rs))
    for h in (1, 2, 5, 10, 20):
        if h <= hours:
            show("Income after %dh" % h, lambda rs: format(round(statistics.mean(r[1][h][0] for r in rs)), ","))
    for h in (1, 2, 5, 10, 20):
        if h <= hours:
            show("Trait bonus at %dh" % h, lambda rs: "x%.2f" % statistics.mean(r[1][h][1] for r in rs))

if __name__ == "__main__":
    events = dict(events=True, level_trait=True, spaces_for_sale=PLANNED_SPACES)
    table({"no events": dict(events=False), "events, alone": events, "events, busy": dict(events, others=1 / 45),
           "alone, no tiers": dict(events, flat=True), "busy, no tiers": dict(events, others=1 / 45, flat=True)})

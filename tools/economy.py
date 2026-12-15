"""How fast players get rich in World 1, with and without events and the night.

Run after every change to income, prices, cores or events:
    python3 tools/economy.py
Reads today's numbers from src/shared/Config.luau. A player here never rests, never
fights with a team, and always takes the best core they can outrun. They never level up the
robot they will replace next, and only replace a robot by a better one. So compare the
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
    return {a or b: float(n) for a, b, n in re.findall(r'(?:\["([\w -]+)"\]|(\w+)) = ([\d.]+(?:e\d+)?)', text)}

def numbers(text):
    return [float(n) for n in re.findall(r"[\d.]+(?:e\d+)?", text)]

def single(name):
    return float(re.search(r"\n\t" + name + r" = ([\d.]+)", SRC).group(1))

INCOME, GUARD, HATCH = pairs(block("Income")), pairs(block("GuardSpeeds")), pairs(block("HatchSeconds"))
EGGS = [(float(c) / 100, float(w), float(s or 1)) for c, w, s in
        re.findall(r"chance = (\d+), height = [\d.]+, weight = ([\d.]+)(?:, share = ([\d.]+))?", block("Eggs"))]
WEIGHT = [w for _, w, _ in EGGS]
NEST = 150  # studs from the start of a biome to its nest
BIOMES = [(quoted or plain, [(r, float(w)) for r, w in re.findall(r'\{ "([\w-]+)", ([\d.]+) \}', line)])
          for quoted, plain, line in re.findall(r'''\n\t\t(?:\["([^"]+)"\]|(\w+)) = (\{ \{.*)''', block("Biomes"))]
SPEEDS, SPACE_PRICES, LEVELS = numbers(block("SpeedPrices")), numbers(block("SpacePrices")), numbers(block("LevelSeconds"))
START_SPACES, BONUS = int(single("StartSpaces")), single("LevelBonus")
WALK = numbers(block("Speeds"))  # the speed after 0, 1, 2, ... upgrades
CORES, REFILL, STAY = int(single("CoresPerBiome")), single("CoreRespawnSeconds"), int(single("CoreStaySeconds"))
DAY, NIGHT, BEFORE = (int(pairs(block("Day"))[n]) for n in ("DaySeconds", "NightSeconds", "BeforeEvent"))
KEEPS_UP, WAIT, REACH = single("ModelKeepsUp"), single("ModelWaitSeconds"), single("ModelReach")

def sizes(kinds):
    """rarity -> how often it lies in a small, medium and large egg"""
    total = sum(w for _, w in kinds); left = [w / total for _, w in kinds]; out = [[0, 0, 0] for _ in kinds]
    for size in (2, 1):
        need = EGGS[size][0]
        for i in reversed(range(len(kinds))):
            take = min(need, left[i] * EGGS[size][2]); out[i][size] = take; left[i] -= take; need -= take
    for i, rest in enumerate(left): out[i][0] = rest
    return {kind: parts for (kind, _), parts in zip(kinds, out)}

SIZES = [sizes(kinds) for _, kinds in BIOMES]

def escapes(speed, biome, size, away):
    """Does a player alone get home with this egg from so many studs away? Alone, the guard always chases."""
    carry = speed * WEIGHT[size]
    guard = max(GUARD[BIOMES[biome][0]], KEEPS_UP * carry)
    gap = 10 + carry * WAIT - REACH  # the guard sleeps about 10 studs behind the egg
    return guard <= carry or (guard - carry) * away / carry < gap

# The income bonus of tiers 1 to 4, and how many of 100 event cores have that tier
TIER_CHANCE = [float(n) for n in re.findall(r"chance = (\d+)", block("Tiers"))]
TRAIT = {name: [float(n) for n in re.findall(r'\{ "[^"]+", ([\d.]+) \}', line)]
         for name, line in re.findall(r"\n\t\t(\w+) = (\{ title = .*)", block("Traits"))}
SMALL = int(numbers(block("Events").split("SmallSeconds")[1])[0])
GOLD_TURNS = [int(x) for x in re.search(r"GoldTurns = \{ (\d+), (\d+) \}", SRC).groups()]
TURN, MOST, GOLD = int(numbers(block("Events").split("TurnSeconds")[1])[0]), int(numbers(block("Events").split("MostCores")[1])[0]), int(numbers(block("Events").split("GoldCores")[1])[0])
BIOME_LENGTH = 300
BASE_WALK = 150  # studs from the start of the road to a dock, about

def play(hours, events, seed, flat=False, spaces_for_sale=None, level_trait=True, others=0.0, hatch=True, night=True):
    rng = random.Random(seed)
    SPACES = spaces_for_sale or SPACE_PRICES
    def core(b, double=False):
        kinds = BIOMES[b][1]
        weights = [w * (2 if double and i else 1) for i, (_, w) in enumerate(kinds)]
        kind = rng.choices([k for k, _ in kinds], weights)[0]
        return [b, kind, 1, NEST, False, rng.choices((0, 1, 2), SIZES[b][kind])[0]]
    def bonus(name):
        tiers = TRAIT[name]
        return tiers[1] if flat else rng.choices(tiers, TIER_CHANCE)[0]
    road = [core(b) for b in range(5) for _ in range(CORES)]
    t = money = 0.0
    ups, spaces, robots, refill = 0, START_SPACES, [], []  # a robot: rarity, event bonus, level, when it hatches
    done, marks = {}, {}
    total = cheapest = 0
    order, last = [], None
    event = place = None
    worth = lambda r: INCOME[r[0]] * r[1] * (1 + BONUS * (r[2] - 1))
    target = None
    while t < hours * 3600:
        t += 1
        if t % STAY == 0:
            road = [c if c[4] else core(c[0]) for c in road]
        clock = (t + BEFORE) % (DAY + NIGHT)  # the day starts BEFORE seconds before each event
        total = sum(worth(r) for r in robots if r[3] <= t)
        if any(t - 1 < r[3] <= t for r in robots): cheapest = 0  # its levels are for sale now
        money += total
        for item in [x for x in refill if x[0] <= t]:
            refill.remove(item); road.append(core(item[1]))
        if events:
            slot, into = int(t // 600) % len(TRAIT), t % 600  # an event every 10 minutes, each once a round
            if slot == 0 and into == 1:
                names = list(TRAIT); rng.shuffle(names)
                if names[0] == last: names[0], names[1] = names[1], names[0]
                order, last = names, names[-1]
            if order and into < SMALL:
                if not event:
                    # The arena: one random place, never twice in a row in the same biome
                    event = order[slot]
                    place = rng.choice([b for b in range(5) if not place or b != place[0]]), rng.uniform(41, 194)
                turn = into in GOLD_TURNS if event == "gold" else into % TURN == 0
                for _ in range((GOLD if event == "gold" else 1) if turn else 0):
                    if sum(c[4] for c in road) < MOST:
                        c = core(place[0], event == "meteor")
                        c[2], c[3], c[4], c[5] = bonus(event), place[1] + rng.uniform(-18, 18), True, 1
                        road.append(c)
            elif event:
                event = None
                road = [c for c in road if not c[4]]
            for c in [c for c in road if c[4] and rng.random() < others]:
                road.remove(c)
        # spend: always the cheapest thing that is for sale
        while money >= cheapest:
            speed = WALK[ups]
            shop = []
            if ups < len(SPEEDS): shop.append((SPEEDS[ups], "speed", None))
            if spaces < START_SPACES + len(SPACES) and len(robots) == spaces:
                shop.append((SPACES[spaces - START_SPACES], "space", None))
            # the weakest robot of a full land will be replaced soon, so it gets no levels
            skip = min(robots, key=worth) if len(robots) == spaces else None
            for r in robots:
                if r[3] <= t and r[2] <= len(LEVELS) and r is not skip:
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
        for n in (2, 5, 8, 10, 12):
            if spaces >= n: done.setdefault("%d spaces" % n, t / 3600)
        total = sum(worth(r) for r in robots if r[3] <= t)
        for goal, name in ((1e5, "$100K/s"), (1e6, "$1M/s"), (1e7, "$10M/s"), (5e7, "$50M/s")):
            if total >= goal: done.setdefault(name, t / 3600)
        if t % 3600 == 0:
            plain = sum(worth(r) / r[1] for r in robots if r[3] <= t)
            marks[int(t // 3600)] = total, total / plain if plain else 1
        if target:
            if t < target[0]: continue
            new = [target[1], target[2], 1, t + (HATCH[target[1]] if hatch else 0)]
            if len(robots) >= spaces: robots.remove(min([r for r in robots if r[3] <= t] or robots, key=worth))
            robots.append(new); target = None; cheapest = 0
        speed = WALK[ups]
        ready = [r for r in robots if r[3] <= t]
        if len(robots) >= spaces and not ready: continue  # everything hatches: wait
        low = 0 if len(robots) < spaces else min(map(worth, ready))
        options = []
        for c in road:
            depth = c[0] * BIOME_LENGTH + c[3]
            if not escapes(speed, c[0], c[5], depth): continue
            gain = INCOME[c[1]] * c[2] - low
            if gain <= 0: continue
            trip = (depth + BASE_WALK) / speed * (1 + 1 / WEIGHT[c[5]]) + 3
            if night and clock + trip > DAY: continue  # a trip must be over before night; the rest goes on at night
            options.append((gain / trip, trip, c))
        if options:
            _, trip, c = max(options, key=lambda o: o[0])
            road.remove(c)
            if not c[4]: refill.append((t + trip + REFILL, c[0]))
            target = (t + trip, c[1], c[2])
    return done, marks

def one(job):
    hours, seed, options = job
    return play(hours, seed=seed, **options)

def table(columns, hours=20, runs=40):
    goals = ["2 spaces", "5 spaces", "8 spaces", "10 spaces", "12 spaces", "$100K/s", "$1M/s", "$10M/s", "$50M/s"]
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
    busy = dict(events=True, others=1 / 45)
    table({"no hatching": dict(events=True, hatch=False), "no events": dict(events=False), "no night": dict(events=True, night=False), "alone": dict(events=True), "busy": busy})

"""Trial copy of economy.py with night and mutations, for steps 2 and 3. Its column "now" is the game before the nests.

Made the money table in docs/superpowers/specs/2026-12-14-nests-and-night-design.md:
    python3 tools/economy_nests.py
Move what is needed into economy.py when the nests are built, then delete this file.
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

INCOME, MODEL, HATCH = pairs(block("Income")), dict(scrap=25, battery=39, turbo=51, laser=64, fusion=79, starcore=96, **{"wind-up": 30}), pairs(block("HatchSeconds"))
BIOMES = [(quoted or plain, [(r, float(w)) for r, w in re.findall(r'\{ "([\w-]+)", ([\d.]+) \}', line)])
          for quoted, plain, line in re.findall(r'''\n\t\t(?:\["([^"]+)"\]|(\w+)) = (\{ \{.*)''', block("Biomes"))]
SPEEDS, SPACE_PRICES, LEVELS = numbers(block("SpeedPrices")), numbers(block("SpacePrices")), numbers(block("LevelSeconds"))
START_SPACES, BONUS = int(single("StartSpaces")), single("LevelBonus")
WALK = numbers(block("Speeds"))  # the speed after 0, 1, 2, ... upgrades
CORES, REFILL, STAY = 2, single("CoreRespawnSeconds"), int(single("CoreStaySeconds"))
KEEPS_UP, WAIT, REACH = single("ModelKeepsUp"), single("ModelWaitSeconds"), single("ModelReach")

SIZE_P=(75,20,5)
def sizes(kinds):
    """chance of each size given the rarity; overall rarity chances stay the same"""
    n=len(kinds); w=[x for _,x in kinds]; T=sum(w); p=[x/T for x in w]
    # rarest chance first: fill large, then medium, from the rarest rarity down
    left=p[:]; out=[[0,0,0] for _ in p]
    caps=[.05,.20]
    share=[.8,.5]  # at most this part of a rarity goes to large / medium
    for s,cap in ((2,.05),(1,.20)):
        need=cap
        for i in range(n-1,-1,-1):
            take=min(need,left[i]*share[2-s]); out[i][s]+=take; left[i]-=take; need-=take
    for i in range(n): out[i][0]=left[i]
    return {k:out[i] for i,(k,_) in enumerate(kinds)}
SIZEMAP=[sizes(k) for _,k in BIOMES]
def escapes_new(speed,b,size,away,guards,weights):
    carry=speed*weights[size]
    g=max(guards[b],KEEPS_UP*carry)
    gap=10+carry*WAIT-REACH
    return g<=carry or (g-carry)*away/carry<gap
def escapes(speed, rarity, away):
    """Does a player with this speed get home from so many studs away?"""
    model = max(MODEL[rarity], KEEPS_UP * speed)
    gap = 10 + speed * WAIT - REACH  # the model stands about 10 studs behind its core
    return model <= speed or (model - speed) * away / speed < gap

# The income bonus of tiers 1 to 4, and how many of 100 event cores have that tier
TIER_CHANCE = [float(n) for n in re.findall(r"chance = (\d+)", block("Tiers"))]
TRAIT = {name: [float(n) for n in re.findall(r'\{ "[^"]+", ([\d.]+) \}', line)]
         for name, line in re.findall(r"\n\t\t(\w+) = (\{ title = .*)", block("Traits"))}
SMALL = int(numbers(block("Events").split("SmallSeconds")[1])[0])
GOLD_TURNS = [int(x) for x in re.search(r"GoldTurns = \{ (\d+), (\d+) \}", SRC).groups()]
TURN, MOST, GOLD = int(numbers(block("Events").split("TurnSeconds")[1])[0]), int(numbers(block("Events").split("MostCores")[1])[0]), int(numbers(block("Events").split("GoldCores")[1])[0])
BIOME_LENGTH = 300
BASE_WALK = 150  # studs from the start of the road to a dock, about

def play(hours, events, seed, flat=False, spaces_for_sale=None, level_trait=True, others=0.0, hatch=True, nest=0, guards=None, weights=(1,1,1), night=0, mut=0, mutx=tuple(min(a, b) / 10 for a in range(11, 31) for b in range(11, 31))):
    rng = random.Random(seed)
    SPACES = spaces_for_sale or SPACE_PRICES
    def core(b, double=False):
        kinds = BIOMES[b][1]
        weights = [w * (2 if double and i else 1) for i, (_, w) in enumerate(kinds)]
        k = rng.choices([k for k, _ in kinds], weights)[0]
        return [b, k, 1, 150 if nest else rng.uniform(12, BIOME_LENGTH - 12), False, rng.choices((0,1,2), SIZEMAP[b][k])[0]]
    def bonus(name):
        tiers = TRAIT[name]
        return tiers[1] if flat else rng.choices(tiers, TIER_CHANCE)[0]
    road = [core(b) for b in range(5) for _ in range(nest or CORES)]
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
            road = [c if c[4] or c[2] > 1 else core(c[0]) for c in road]
        total = sum(worth(r) for r in robots if r[3] <= t)
        if any(t - 1 < r[3] <= t for r in robots): cheapest = 0  # its levels are for sale now
        money += total
        # day starts 2 minutes before each event; the night is the last `night` seconds of the 10 minutes
        clock = (t + 120) % 600; day = 600 - night
        if mut and clock == 1:
            road = [c if c[4] else core(c[0]) for c in road]
            for b in rng.sample(range(5), mut): rng.choice([c for c in road if c[0] == b] or [[0]*6])[2] = rng.choice(mutx)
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
                        c[2], c[3], c[4] = bonus(event), place[1] + rng.uniform(-18, 18), True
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
            if not (escapes_new(speed, c[0], c[5], depth, guards, weights) if guards else escapes(speed, c[1], depth)): continue
            gain = INCOME[c[1]] * c[2] - low
            if gain <= 0: continue
            trip = (depth + BASE_WALK) / speed * (1 + 1 / (weights[c[5]] if guards else 1)) + 3
            if night and clock + trip > day: continue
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
    import sys
    W=(1,.95,.9)
    print({BIOMES[i][0]:{k:[round(100*x,1) for x in v] for k,v in m.items()} for i,m in enumerate(SIZEMAP)})
    ev=dict(events=True)
    A=(26,36,47,61,80)
    table({"now":ev,"nests":dict(ev,nest=5,guards=A,weights=W),"nests+night":dict(ev,nest=5,guards=A,weights=W,night=300),
      "+mutations":dict(ev,nest=5,guards=A,weights=W,night=300,mut=3)},hours=20,runs=24)

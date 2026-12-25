"""How the wings move: plain functions, no Blender in here, so that Luau can have the same lines.

pose(data, clip, t, side) gives {bone: (x, y, z) degrees} (floating pieces: and 3 numbers in studs along the bone's own axes), in
right-hand angles; the left wing (side = -1) uses (x, -y, -z) and shifts (-x, y, z). data is the wing's JSON.
Each bone asks for the state `delay` seconds ago, so everything runs from the shoulder to the tips. The state (class State) says
how much the wing idles, walks, runs, flies; the style (one function each, table STYLES) turns it into shares of the poses
settle, up, down, fold and a few degrees on top. Pistons are left out: aim each pair at each other afterwards.
In the game: replace class Clip. at(t) reads a short memory (0.8 s) of the real state, wave(t, period) is 2 pi t / period.
"""
import math
from dataclasses import dataclass

TAU = 2 * math.pi


@dataclass
class State:
    idle: float = 0.0   # these five are shares 0..1; the game blends them over 0.25 to 0.4 s
    walk: float = 0.0
    run: float = 0.0
    fly: float = 0.0
    glide: float = 0.0
    fold: float = 0.0
    beat: float = 0.0   # phase of the wing beat, whole number = wings up
    steps: float = 0.0  # steps made, whole number = a foot touches the ground (from the legs or the distance)
    turn: float = 0.0   # -1 left .. 1 right
    push: float = 0.0   # 1 speeding up, below 0 stopping (let it swing out with spring())
    gesture: str = ""
    x: float = 0.0      # progress of the gesture 0..1, 0 when there is none
    one: int = 0        # side of a gesture made by one wing, 0 = both


# ---- curves
def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def bump(x):
    """0 -> 1 -> 0 for x = 0..1, nothing outside."""
    return math.sin(math.pi * x) ** 2 if 0 < x < 1 else 0.0


def snap(x, over=0.9):
    """0 -> 1, quick, 3 to 4 % too far and back: a joint of a machine that locks."""
    x = max(0.0, min(1.0, x)) - 1
    return 1 + (over + 1) * x ** 3 + over * x ** 2


def spring(s, half=0.5, over=0.08):
    """1 -> 0 from s = 0 seconds with one swing past the end: landing, stopping, opening."""
    return 1.0 if s <= 0 else math.exp(s / half * math.log(over)) * math.cos(math.pi * s / half)


def beat(phase, down):
    """Height of the wing: 1 at a whole phase, -1 after the down stroke (its share is `down`), then up again."""
    p = phase % 1
    return math.cos(math.pi * p / down) if p < down else -math.cos(math.pi * (p - down) / (1 - down))


def dip(steps):
    """Soft: 1 at each footfall, 0 between two."""
    return (0.5 + 0.5 * math.cos(TAU * steps)) ** 1.5


def shock(steps):
    """Shock absorber: pushed in at once at the footfall, held, back with a click."""
    f = steps % 1
    return ease(f / 0.14) - snap((f - 0.3) / 0.25)


def shiver(steps, count, fade):
    """Ringing that starts at each footfall and dies away."""
    f = steps % 1
    return math.sin(TAU * count * f) * math.exp(-fade * f)


def chance(seed, k):
    """0..1, always the same for the same numbers."""
    v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
    return v - math.floor(v)


# ---- flight: the same for all styles, with other numbers
# period and down stroke of a beat, wrist bend on the up stroke, how far feathers stay behind, blinds, flutter, steps (0: smooth)
FLIGHT = {
    "bird": dict(period=1.2, down=0.57, wrist=26, behind=34, blinds=16, air=1.2, step=0),
    "robot": dict(period=0.96, down=0.5, wrist=16, behind=30, blinds=0, air=0, step=0.24),
    "dragon": dict(period=1.28, down=0.6, wrist=36, behind=26, blinds=0, air=0.8, step=0),
    "crystal": dict(period=1.2, down=0.55, wrist=14, behind=14, blinds=8, air=0, step=0),
    "insect": dict(period=0.48, down=0.5, wrist=0, behind=10, blinds=0, air=0, step=0),
    "floating": dict(period=1.2, down=0.55, wrist=12, behind=30, blinds=6, air=0.6, step=0),
    "cloth": dict(period=1.44, down=0.57, wrist=20, behind=46, blinds=0, air=2.0, step=0),
}


def _level(state, how):
    return state.fly * beat(state.beat, how["down"]) + 0.28 * state.glide


def height(clip, how, t):
    """-1 wings down .. 1 wings up; a machine goes there in quick steps and waits after each."""
    if not how["step"]:
        return _level(clip.at(t), how)
    k = math.floor(t / how["step"] + 1e-6)
    a, b = (_level(clip.at((k + i) * how["step"]), how) for i in (0, 1))
    return a + (b - a) * snap((t / how["step"] - k) / 0.8)


def rising(clip, how, t):
    """-1 fast down .. 1 fast up."""
    v = (_level(clip.at(t + 0.07), how) - _level(clip.at(t - 0.07), how)) / 0.14  # over a moment, or the wrist jerks
    return max(-1.0, min(1.0, v * how["period"] / 6))


def flight(b, clip, how, t, late):
    kind, link, place = b["kind"], b["link"], b["place"]
    s, h, v = clip.at(late), height(clip, how, late), rising(clip, how, late)
    if s.fly + s.glide == 0 and v == 0:
        return [], (0, 0, 0)
    up = max(0.0, v)
    poses = [("up" if h > 0 else "down", abs(h))]
    if kind == "arm":  # forward on the down stroke; elbow and wrist bend on the way up
        return poses, ((-7 * v, 0, 0), (0, 0, how["wrist"] / 3 * up), (0, 0, -how["wrist"] * up))[min(link, 2)]
    if kind == "ribbon":  # streams low as long as the wings beat, so that it never covers them
        w = clip.wave(late, 1.0) - 0.9 * link
        return [("down", s.fly * (0.7 - 0.35 * h))], (3.5 * math.cos(w), 5 * math.sin(w), 3.5 * math.sin(w))
    if kind == "engine":
        return [], (0, 0, 0)
    # feathers, plates, fingers: what the parent has done and this bone has not yet
    soft = 1 - 0.6 * b["stiffness"]
    behind = h - height(clip, how, late - b["delay"] + b["before"])
    first = link == 0
    air = how["air"] * (link + 1) * math.sin(clip.wave(late, 0.45) + 1.9 * link + 10.7 * place) * (s.fly + s.glide)
    return [], (9 * soft * v * (how["behind"] > 20 and not how["step"]) + air / 2, how["blinds"] * up * first,
                how["behind"] * soft * behind + 6 * place * up * first + air)


# ---- styles on the ground: (shares of poses, degrees) or (shares, degrees, shift)
def bird(b, clip, t, late, s, side):
    kind, link, place, along = b["kind"], b["link"], b["place"], b["along"]
    wave, calm = clip.wave(late, 3.5), s.idle
    lazy = bump(s.x) if s.gesture == "flap" else 0
    reach = ease(s.x / 0.3) * (1 - ease((s.x - 0.55) / 0.45)) if s.gesture == "stretch" and s.one in (0, side) else 0
    ruffle = bump(s.x * 1.6 - 0.6 * along) * math.sin(TAU * 4 * s.x) if s.gesture == "ruffle" else 0
    d = dip(s.steps) * (s.walk + s.run)
    settle = s.idle * (1 - 0.42 * lazy - 0.85 * reach) + 0.94 * s.walk + s.run
    x = y = z = 0.0
    if kind == "arm":
        z = (2.0, 1.0, 0.8)[link] * math.sin(wave) * calm + (9, 4, 0)[link] * lazy + (-5, 2, -3)[link] * (d - 0.35 * (s.walk + s.run))
        z += 1.2 * side * math.cos(math.pi * s.steps) * s.walk * (link == 0) - 30 * s.run * (link == 2)
        x, y = 10 * s.run * (link == 0), 2.5 * ruffle
    elif kind == "ribbon":
        w = clip.wave(late, 3.5) - 0.9 * link
        z = 3 * math.sin(w) * calm + 3.5 * math.sin(math.pi * s.steps - 0.8 * link) * s.walk
        x = 2 * math.cos(w) * calm + 2.5 * math.cos(TAU * s.steps - 0.8 * link) * s.walk + 6 * s.run
    else:
        z = 2 * math.sin(wave - 2.2 * along - 0.5 * link) * calm - 5 * place * d * (link == 0) - 2.2 * (link + 1) * (d - 0.35 * (s.walk + s.run)) + 5 * ruffle
        y = 14 * ruffle * (link == 0)
        x = 2 * d * (link + 1) + (8 + 3 * math.sin(clip.wave(late, 0.2) + 5 * place + link)) * s.run
    return [("settle", settle)], (x, y, z)


def robot(b, clip, t, late, s, side):
    kind, link = b["kind"], b["link"]
    on = s.gesture == "check"
    k = 0.04 * b["order"]  # the blades one after the other
    sec = s.x * GESTURES["check"]
    open_ = (snap((sec - 0.1 - k) / 0.24) - snap((sec - 1.5 - k) / 0.24)) if on and s.x > 0 else 0
    turn = (snap(sec / 0.3) - snap((sec - 1.75) / 0.3)) if on and s.x > 0 else 0
    hit = shock(s.steps) * (s.walk + s.run)
    x = y = z = 0.0
    settle = s.idle + s.walk + s.run
    if kind == "arm":
        z = (0, 0.8 * math.sin(clip.wave(late, 3.2)) * s.idle, 15 * turn)[link] + (-5, 4, 0)[link] * hit - 10 * s.run * (link == 0)
        x = 12 * s.run * (link == 0)
    elif b["name"].startswith("rotor"):
        y = math.degrees(clip.wave(t, 0.6))
        settle = 0
    elif kind == "engine":
        x, z = 1.0 * math.sin(clip.wave(late, 0.19)) * s.idle, 0.7 * math.sin(clip.wave(late, 0.27)) * s.idle
    else:
        settle -= 0.6 * open_ + 0.35 * s.run
        z = -1.6 * hit * (link + 1)
    return [("settle", settle)], (x, y, z)


def dragon(b, clip, t, late, s, side):
    kind, link, place = b["kind"], b["link"], b["place"]
    wave = clip.wave(late, 4.5)
    threat = ease(s.x / 0.18) * (1 - ease((s.x - 0.42) / 0.58)) if s.gesture == "threat" else 0
    claw = bump(s.x * 1.3 - 0.1 * link) if s.gesture == "claws" else 0
    on_foot = s.walk + s.run
    tremble = math.sin(clip.wave(late, 0.3) + 7 * place) * (link >= 2)
    if kind == "arm":  # the shoulders roll in turn with the steps
        z = (1.8, 1.0, 0.8)[link] * math.sin(wave) * s.idle + (10, 4, 6)[link] * threat + (6, -2, -2)[link] * side * math.cos(math.pi * s.steps) * s.walk
        return [("settle", s.idle * (1 - 0.5 * threat) + s.walk), ("fold", s.run)], (0, 0, z)
    x = 2.5 * math.sin(wave - 0.6 * link) * s.idle - 12 * claw * (link + 1) * 0.5 + 3 * (link + 1) * dip(s.steps) * on_foot + 1.5 * tremble * s.idle
    return [("settle", s.idle * (1 - 0.7 * threat) + s.walk), ("fold", s.run)], (x + 4 * tremble * s.run, 0, -2 * (link + 1) * dip(s.steps) * on_foot)


def crystal(b, clip, t, late, s, side):
    # a second, smaller pair only needs bigger delays in its bones
    u = (clip.wave(late, 3.0) / TAU) % 1
    ripple = bump((u - 0.35 * b["along"]) / 0.22) * 2.6 * s.idle
    ring = math.sin(TAU * 5 * s.x + 6 * b["place"]) * bump(s.x) * 2.5 if s.gesture == "ring" else 0
    foot = shiver(s.steps, 4, 5) * 1.6 * (s.walk + s.run)
    if b["kind"] == "arm":
        return [("settle", s.idle + s.walk + s.run)], (0, 0, 0.5 * ripple - 1.5 * dip(s.steps) * s.walk)
    return [("settle", s.idle + s.walk + s.run)], (0, 2 * ring, ripple + ring + foot)


def insect(b, clip, t, late, s, side):
    arm, first = b["kind"] == "arm", b["link"] == 0
    if clip.name.startswith("prismatic"):  # opens and closes like a sitting butterfly
        twice = bump((s.x * 2) % 1) if s.gesture == "flap" else 0
        close = (20 - 20 * math.cos(clip.wave(late, 4.0))) * s.idle * (1 - twice) + (22 - 20 * bump((s.steps / 4) % 1 * 3)) * (s.walk + s.run)
        return [("settle", 0.7 * s.idle + s.walk + s.run)], ((close if first else close * 0.12) if arm else 2 * math.sin(clip.wave(late, 4.0) - 1) * s.idle, 0, 0)
    u = (clip.wave(late, 3.2) / TAU) % 1
    burst = bump(u * 8) * 5 * s.idle + 1.3 * (s.walk + s.run) + (4 * bump(s.x) if s.gesture else 0)
    return [("settle", s.idle + s.walk + s.run)], (0, 0, burst * math.sin(clip.wave(late, 1 / 14) + 0.8 * b["order"]) * (0.4 if arm else 1))


def floating(b, clip, t, late, s, side):
    if b["kind"] == "arm":
        return [("settle", s.idle + s.walk + s.run)], (0, 0, 1.2 * math.sin(clip.wave(late, 4.0)) * s.idle - 2 * dip(s.steps) * s.walk)
    r = [chance(clip.seed, 3 * b["order"] + b["link"] + 17 * i) for i in range(4)]
    free = 1 - (ease(s.x / 0.2) * (1 - ease((s.x - 0.55) / 0.45)) if s.gesture == "assemble" else 0)
    w = [clip.wave(late, 3.0 + 2.5 * r[i]) + TAU * r[i] for i in range(3)]
    shift = tuple(0.1 * math.sin(a) * free * (s.idle + 0.5 * (s.walk + s.run) + 0.4 * (s.fly + s.glide)) for a in w)
    lag = 0.12 * dip(s.steps - 0.12 * r[3]) * (s.walk + s.run)
    breathe = 0.12 * (0.5 - 0.5 * math.cos(clip.wave(late, 4.0))) * s.idle * free  # the gap that shows the glow
    return ([("settle", s.idle + s.walk + s.run)], (2.5 * math.sin(w[0]) * free * s.idle, 0, 3 * math.sin(w[1]) * free * s.idle),
            (shift[0], shift[1] - lag, shift[2] + breathe))


def cloth(b, clip, t, late, s, side):
    link = b["link"]
    w = clip.wave(late, 5.0) - 0.9 * link - 1.3 * b["place"]
    gust = bump(s.x * 1.4 - 0.12 * link) if s.gesture == "gust" else 0
    if b["kind"] == "arm":
        return [("settle", s.idle * (1 - 0.3 * gust) + s.walk + s.run)], (0, 0, 2 * math.sin(clip.wave(late, 5.0)) * s.idle + 8 * gust - 2 * dip(s.steps) * s.walk)
    grow = 1 + 0.2 * link
    step = math.pi * s.steps - 0.8 * link
    x = 3 * math.cos(w) * grow * s.idle + 10 * gust + (3 + 3 * math.cos(2 * step)) * s.walk + (10 + 4 * math.sin(2 * step)) * s.run
    return [("settle", s.idle * (1 - 0.3 * gust) + s.walk + s.run)], (x, 4 * math.sin(w) * s.idle, 4.5 * math.sin(w) * grow * s.idle + 4 * math.sin(step) * (s.walk + s.run))


STYLES = {"bird": bird, "robot": robot, "dragon": dragon, "crystal": crystal, "insect": insect, "floating": floating, "cloth": cloth}
# seconds of each gesture; the first of a style is the one in the preview
OWN = {"bird": ("flap", "ruffle", "stretch"), "robot": ("check",), "dragon": ("threat", "claws"), "crystal": ("ring",), "insect": ("flap",),
       "floating": ("assemble",), "cloth": ("gust",)}
GESTURES = {"flap": 1.6, "ruffle": 0.9, "stretch": 2.2, "check": 2.4, "threat": 1.6, "claws": 1.0, "ring": 0.5, "assemble": 1.4, "gust": 1.8}


# ---- turns: in Luau these are CFrame.Angles, ToAxisAngle + fromAxisAngle with a part of the angle, and *
def turn(x, y, z):
    q = (1.0, 0.0, 0.0, 0.0)
    for axis, a in enumerate((x, y, z)):
        r = [math.cos(math.radians(a) / 2), 0.0, 0.0, 0.0]
        r[1 + axis] = math.sin(math.radians(a) / 2)
        q = times(q, r)
    return q


def times(a, b):
    return (a[0] * b[0] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3], a[0] * b[1] + a[1] * b[0] + a[2] * b[3] - a[3] * b[2],
            a[0] * b[2] - a[1] * b[3] + a[2] * b[0] + a[3] * b[1], a[0] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[0])


def part(q, share):
    """A share of a turn about its own axis (may be below 0 or above 1)."""
    if q[0] < 0:
        q = tuple(-c for c in q)
    s = math.sqrt(max(0.0, 1 - q[0] ** 2))
    if s < 1e-6:
        return 1.0, 0.0, 0.0, 0.0
    half = math.atan2(s, q[0]) * share
    return (math.cos(half), *(c / s * math.sin(half) for c in q[1:]))


def degrees(q):
    w, x, y, z = q
    return (math.degrees(math.atan2(2 * (w * x - y * z), 1 - 2 * (x * x + y * y))), math.degrees(math.asin(max(-1, min(1, 2 * (x * z + w * y))))),
            math.degrees(math.atan2(2 * (w * z - x * y), 1 - 2 * (y * y + z * z))))


# ---- all bones
def bones(data):
    """The bones with what the formulas want to know. link: number in the chain; order: number of the chain among the feathers (0 the
    outermost); place: -1 outermost .. 1 innermost; along: 0 shoulder .. 1 tip of the wing; before: delay of the parent."""
    all_ = {b["name"]: dict(b, link=0, order=0, place=0.0, along=0.0) for b in data["bones"]}
    fan = [c for c, names in data["chains"].items() if all_[names[0]]["kind"] not in ("arm", "ribbon")]
    single = [b["name"] for b in all_.values() if b["kind"] == "plate" and not any(b["name"] in n for n in data["chains"].values())]
    for chain, names in data["chains"].items():
        for i, n in enumerate(names):
            b = all_[n]
            b["link"] = i
            if chain in fan:
                b["order"] = fan.index(chain)
                b["place"] = 2 * b["order"] / max(1, len(fan) - 1) - 1
                b["along"] = 0.5 - 0.5 * b["place"]
            elif b["kind"] == "ribbon":
                b["place"] = 0.35 * list(data["chains"]).index(chain)
            else:
                b["along"] = 0.3 * i
    for i, n in enumerate(single):
        all_[n]["order"], all_[n]["place"] = len(fan) + i, 1.0
    for b in all_.values():
        b["before"] = all_[b["parent"]]["delay"] if b["parent"] in all_ else 0.0
    return all_


def pose(data, clip, t, side=1):
    style = data["style"]
    how, own = FLIGHT[style], STYLES[style]
    result = {}
    late_side = 0.0 if side > 0 else (0.0 if how["step"] else 0.05)  # left and right are never quite the same
    for name, b in bones(data).items():
        if b["kind"] == "piston":
            continue
        late = t - b["delay"] - late_side
        s = clip.at(late)
        shares, extra, *shift = own(b, clip, t, late, s, side)
        more, fly = flight(b, clip, how, t, late)
        soft = (1 - b["stiffness"]) * (b["link"] + 1)  # turning swings the outer side out, speeding up pulls everything back
        swing = (14 * soft * s.push, 0, 16 * soft * max(0, -s.turn * side))
        q, move = (1.0, 0.0, 0.0, 0.0), list(shift[0]) if shift else [0.0, 0.0, 0.0]
        for which, share in [("fold", s.fold), *shares, *more]:
            angles = data["poses"].get(which, {}).get(name)
            if angles and share:
                q = times(q, part(turn(*angles[:3]), share))
                move = [m + share * a for m, a in zip(move, angles[3:] or (0, 0, 0))]
        k = 1.0 if side > 0 or how["step"] else 0.96  # not for machines: their rotors would drift apart
        q = times(q, turn(*(k * a + f + w for a, f, w in zip(extra, fly, swing))))
        result[name] = degrees(q) + (tuple(move) if any(move) else ())
    return result


class Clip:
    """A loop for a preview: idle (settled, one gesture), walk (8 steps), fly (two beats and a glide)."""
    STEP = 0.42

    def __init__(self, wing, style, what, gesture=None, seed=1):
        self.name, self.style, self.what, self.seed = wing, style, what, seed
        self.gesture = gesture or OWN[style][0]
        how = self.how = FLIGHT[style]
        self.frame = 0.06 if what == "walk" else 0.08
        if what == "walk":
            self.length = 8 * self.STEP
        elif what == "idle":
            self.length = {"bird": 7.04, "robot": 6.4, "dragon": 9.04, "cloth": 10.0}.get(style, 8.0)
        else:
            self.begin = 0.48
            beats = 6 if how["period"] < 0.8 else 2
            self.end = self.begin + beats * how["period"]
            self.length = {"robot": 3.36}.get(style, round((self.end + 1.2) / 0.08) * 0.08)
        self.start = 0.36 * self.length  # of the gesture

    def wave(self, t, period):
        """2 pi t / period, bent a little so that the loop closes."""
        return TAU * max(1, round(self.length / period)) * t / self.length

    def at(self, t):
        u = t % self.length
        if self.what == "walk":
            return State(walk=1.0, steps=u / self.STEP)
        if self.what == "idle":
            x = (u - self.start) / GESTURES[self.gesture]
            return State(idle=1.0, gesture=self.gesture, x=x if 0 < x < 1 else 0.0, one=1)
        fly = ease((u - self.begin) / 0.3) * (1 - ease((u - self.end) / 0.35))
        middle = self.how["down"] + (1 - self.how["down"]) / 2  # begin level, going up
        return State(fly=fly, glide=1 - fly, beat=middle + (u - self.begin) / self.how["period"])

"""How each guard moves. Every guard has two states: "chase" and "sleep".
Asleep it sinks down on its bent legs, hangs its head and breathes."""
import pathlib
import sys

from mathutils import Vector as V

# The robots' tools. This file is loaded as guard_motion, so "motion" is the robots' one.
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "robots/build"))
import motion as rm  # noqa: E402

Moves, S, X, Y, Z, mv, path, step, up = rm.Moves, rm.S, rm.X, rm.Y, rm.Z, rm.mv, rm.path, rm.step, rm.up
STATES = ("chase", "sleep")


def tagged(tag):
    return lambda p: p.tag == tag


def start(state, secs, go):
    asleep = state == "sleep"
    m = Moves("Sleeping" if asleep else "Chasing", 3.5 if asleep else secs, (0, 0) if asleep else (0, go))
    return m, asleep


def walk(m, asleep, name, hip, knee, foot, reach, lift, ph, duty=.5, bend=None):
    still = lambda t: V((0, 0, 0))
    if asleep:  # the knees go out to the sides, clear of the body
        side = 1 if hip[0] > 0 else -1
        bend = (side * 1.0, .5 * (knee[1] - hip[1]), 0)
    m.leg(name, tagged(name), tagged(name + "_low"), hip, knee, foot, still if asleep else path(reach, lift, ph, duty), bend, tagged(name + "_foot"))


def breathe(t, size=1):
    return size * S(t)


def timberjaw(r, state):
    m, asleep = start(state, .95, 7.5)
    # A gorilla's gallop: both fists, then both feet
    m.body((lambda t: mv([(X, -5 + .8 * breathe(t))], (0, 0, -1.55 + .1 * breathe(t)))) if asleep else
           (lambda t: mv([(X, 7 * S(t, 1, .1))], (0, 0, -.55 + .36 * S(t, 1, .3)))), (0, -.5, 5.4))
    for s in (-1, 1):
        walk(m, asleep, f"arm{s}", (s * 2.9, 1.5, 6.4), (s * 3.9, 1.0, 3.9), (s * 3.6, 2.2, 1.1), 1.5, 1.3, .06 * s, .4)
        walk(m, asleep, f"leg{s}", (s * 1.5, -2.2, 4.2), (s * 1.95, -1.2, 2.4), (s * 1.8, -2.2, .7), 1.5, .5, .5 + .06 * s, .4)
    m.add("head", tagged("head"), (0, 2.1, 6.7), (lambda t: mv([(X, -17 + breathe(t))])) if asleep else (lambda t: mv([(X, 4 - 6 * S(t, 1, .1))])))
    m.add("jaw", tagged("jaw"), (0, 2.5, 6.45), (lambda t: mv([(X, -4 - breathe(t))])) if asleep else (lambda t: mv([(X, -14 - 13 * S(t, 2))])), "head")
    m.sliding = {"jaw"}
    return m


def bulkhead(r, state):
    m, asleep = start(state, 1.15, 5.6)
    m.body((lambda t: mv([(X, -7 + breathe(t))], (0, 0, -.95 + .08 * breathe(t)))) if asleep else
           (lambda t: mv([(Y, 4 * S(t)), (X, -5)], (0, 0, -.36 + .14 * S(t, 2, .1)))), (0, 0, 3.7))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        walk(m, asleep, f"leg{s}", (s * 1.15, 0, 3.7), (s * 1.35, .35, 2.15), (s * 1.35, 0, .8), 1.4, .7, ph)
        swing = (lambda t, ph=ph: mv([(X, -26 * step(t, ph)[0])])) if s < 0 else (lambda t: mv([(X, 10 + 7 * S(t, 2))]))
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * 2.35, 0, 6.2), (lambda t, s=s: mv([(Y, 0 if s > 0 else 9), (X, (8 if s > 0 else -6) + breathe(t))])) if asleep else swing)
    m.add("head", tagged("head"), (0, 0, 7.3), (lambda t: mv([(X, -14 + breathe(t))])) if asleep else (lambda t: mv([(Z, 4 * S(t)), (X, 3 * S(t, 2))])))
    return m


def sphinxor(r, state):
    m, asleep = start(state, .85, 6.0)
    m.body((lambda t: mv([(X, breathe(t) * .6)], (0, 0, -1.7 + .09 * breathe(t)))) if asleep else
           (lambda t: mv([(X, 6 * S(t, 1, .1))], (0, 0, -.5 + .28 * S(t, 1, .3)))), (0, 0, 4.6))
    for s in (-1, 1):
        walk(m, asleep, f"front{s}", (s * 1.35, 1.6, 4.6), (s * 1.6, 2.05, 2.6), (s * 1.55, 1.7, .75), 1.2, 1.1, .07 * s, .4)
        walk(m, asleep, f"back{s}", (s * 1.2, -2.0, 4.6), (s * 1.5, -2.9, 2.6), (s * 1.45, -2.4, .75), 1.2, 1.0, .5 + .07 * s, .4)
    m.add("head", tagged("head"), (0, 1.8, 6.4), (lambda t: mv([(X, -13 + breathe(t))])) if asleep else (lambda t: mv([(X, -5 * S(t, 1, .1))])))
    m.add("tail", tagged("tail"), (0, -2.9, 5.2), (lambda t: mv([(Z, 8 * S(t)), (X, 26)])) if asleep else (lambda t: mv([(Z, 14 * S(t)), (X, 8 * S(t, 1, .3))])))
    return m


def rhinoberg(r, state):
    m, asleep = start(state, 1.0, 4.35)
    m.body((lambda t: mv([(X, .6 * breathe(t))], (0, 0, -1.2 + .08 * breathe(t)))) if asleep else
           (lambda t: mv([(X, 3.5 * S(t, 1, .1)), (Y, 1.5 * S(t))], (0, 0, -.3 + .16 * S(t, 2, .1)))), (0, 0, 4.6))
    for s in (-1, 1):
        for n, y, k, ph in (("front", 1.95, .4, 0), ("back", -2.6, -.4, .5)):
            walk(m, asleep, f"{n}{s}", (s * 1.5, y, 4.1), (s * 1.75, y + k, 2.4), (s * 1.7, y, .95), 1.0, .6, ph + (.5 if s > 0 else 0), .46)
    m.add("head", tagged("head"), (0, 2.6, 5.4), (lambda t: mv([(X, -8 + breathe(t))])) if asleep else (lambda t: mv([(X, -1 + 4 * S(t, 2, .2))])))
    m.add("tail", tagged("tail"), (0, -3.4, 5.4), (lambda t: mv([(Z, 5 * S(t))])) if asleep else (lambda t: mv([(Z, 20 * S(t, 2))])))
    return m


def cinderlord(r, state):
    m, asleep = start(state, 1.1, 6.6)
    m.body((lambda t: mv([(X, -6 + breathe(t))], (0, 0, -1.2 + .09 * breathe(t)))) if asleep else
           (lambda t: mv([(Y, 3 * S(t)), (X, -7)], (0, 0, -.45 + .16 * S(t, 2, .1)))), (0, 0, 4.4))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        walk(m, asleep, f"leg{s}", (s * 1.0, 0, 4.4), (s * 1.3, .3, 2.5), (s * 1.3, 0, .9), 1.65, 1.0, ph)
        swing = (lambda t, ph=ph: mv([(Y, 5), (X, -28 * step(t, ph)[0])])) if s < 0 else (lambda t: mv([(X, 12 + 8 * S(t, 2))]))
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * 2.45, 0, 7.0), (lambda t, s=s: mv([(Y, 0 if s > 0 else 9), (X, (7 if s > 0 else -5) + breathe(t))])) if asleep else swing)
    m.add("head", tagged("head"), (0, 0, 7.7), (lambda t: mv([(X, -22 + breathe(t))])) if asleep else (lambda t: mv([(Z, 5 * S(t)), (X, 4 + 2 * S(t, 2))])))
    return m


def croakmaw(r, state):
    m, asleep = start(state, .8, 3.5)
    # Hops: lands on its front legs, pushes off with the back ones
    m.body((lambda t: mv([(X, .6 * breathe(t))], (0, 0, -1.25 + .1 * breathe(t)))) if asleep else
           (lambda t: mv([(X, 5 * S(t, 1, .1))], (0, 0, -.42 + .3 * S(t, 1, .3)))), (0, -.5, 4.2))
    for s in (-1, 1):
        walk(m, asleep, f"front{s}", (s * 2.35, .1, 3.6), (s * 3.4, .5, 2.2), (s * 3.3, .8, .6), .7, .9, .04 * s, .4)
        walk(m, asleep, f"back{s}", (s * 2.0, -2.5, 3.5), (s * 3.7, -2.5, 2.6), (s * 3.4, -3.3, .6), .7, .7, .5 + .04 * s, .4)
    m.add("head", tagged("head"), (0, -.2, 5.2), (lambda t: mv([(X, breathe(t) * .5)])) if asleep else (lambda t: mv([(X, 5 + 4 * S(t, 2, .2))])))
    m.add("jaw", tagged("jaw"), (0, .2, 4.8), (lambda t: mv([(X, -1 - breathe(t))])) if asleep else (lambda t: mv([(X, -9 - 6 * S(t, 2, .2))])), "head")
    m.sliding = {"jaw", "head"}
    return m


def idolith(r, state):
    m, asleep = start(state, 1.2, 5.6)
    m.body((lambda t: mv([(X, -5 + breathe(t))], (0, 0, -1.15 + .08 * breathe(t)))) if asleep else
           (lambda t: mv([(Y, 4 * S(t)), (X, -5)], (0, 0, -.34 + .13 * S(t, 2, .1)))), (0, 0, 4.4))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        walk(m, asleep, f"leg{s}", (s * 1.05, 0, 4.4), (s * 1.35, .3, 2.5), (s * 1.35, 0, .9), 1.4, .95, ph)
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * 2.85, 0, 7.0), (lambda t, s=s: mv([(Y, -s * 9), (X, -4 + breathe(t))])) if asleep else (lambda t, ph=ph, s=s: mv([(Y, -s * 6), (X, 8 - 26 * step(t, ph)[0])])))
    m.add("head", tagged("head"), (0, 0, 7.7), (lambda t: mv([(X, -13 + breathe(t))])) if asleep else (lambda t: mv([(Z, 6 * S(t)), (X, 2 * S(t, 2))])))
    return m


def reefjaw(r, state):
    m, asleep = start(state, 1.0, 6.4)
    m.body((lambda t: mv([(X, -5 + breathe(t))], (0, 0, -1.1 + .09 * breathe(t)))) if asleep else
           (lambda t: mv([(Y, 3 * S(t)), (X, -7)], (0, 0, -.42 + .16 * S(t, 2, .1)))), (0, 0, 4.2))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        walk(m, asleep, f"leg{s}", (s * 1.0, 0, 4.2), (s * 1.3, .35, 2.4), (s * 1.3, 0, .9), 1.6, .95, ph)
        swing = (lambda t, ph=ph: mv([(Y, 5), (X, -28 * step(t, ph)[0])])) if s < 0 else (lambda t: mv([(X, 12 + 7 * S(t, 2))]))
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * 2.35, 0, 6.9), (lambda t, s=s: mv([(Y, 0 if s > 0 else 8), (X, (6 if s > 0 else -5) + breathe(t))])) if asleep else swing)
    m.add("head", tagged("head"), (0, 0, 7.7), (lambda t: mv([(X, -14 + breathe(t))])) if asleep else (lambda t: mv([(Z, 5 * S(t)), (X, 5 + 2 * S(t, 2))])))
    m.add("jaw", tagged("jaw"), (0, .3, 8.2), (lambda t: mv([(X, 4 - breathe(t))])) if asleep else (lambda t: mv([(X, -9 - 7 * S(t, 2))])), "head")
    m.add("tail", tagged("tail"), (0, -1.2, 4.5), (lambda t: mv([(Z, 6 * S(t))])) if asleep else (lambda t: mv([(Z, 16 * S(t))])))
    m.sliding = {"jaw"}
    return m

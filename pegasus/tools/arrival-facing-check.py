# By hand: reads the portal hub's world files, which are outside this repository
"""W281: each portal-hub world's arrival faces what the person came to see.

Reads the `start` arrival of each hub world file (at:, facing:, eye:) and checks that the look it asks for is within 15 degrees of
the direction from the eye to the attraction (the whole look, up and down included). A headset keeps its own pitch, so only the yaw
matters there; both are checked so the desktop is right too. The attractions are the world's own parts, by their placed positions.

  python arrival-facing-check.py [WORLD_DIR]            exit 0 when every arrival faces its attraction
  python arrival-facing-check.py [WORLD_DIR] --mutant   the arrivals turned about (facing reversed): must exit 1
"""
import math, os, re, sys

LIMIT = 15.0
# world file -> (the attractions: name, x, y, z), from the world files' own parts
ATTRACTIONS = {
    # the signpost's three cards (y 4.15, z 460.5) and the chessboard's centre (a1 at (-9.75, 468.75), 4 m square)
    'portalhub.ddd': [('signpost cards', -8.3, 4.15, 460.5), ('chessboard', -8.0, 3.02, 467.0)],
    # the flock: 50 birds from x -10 to 8, 6 to 9.6 m up, 7 to 2.2 m north of the origin
    'hubserver.ddd': [('flock', 0.0, 7.8, -4.0)],
    # the chessboard, a1's corner at (-1.75, 1.75): centre (0, 0.02, 0)
    'hubfirst.ddd': [('chessboard', 0.0, 0.02, 0.0)],
    # the pillars, 4 to 14 m north and 5 m high, and the home card ahead
    'hubdesert.ddd': [('pillars', 0.0, 2.6, -9.0), ('home card', 0.0, 1.12, 2.5)],
}

def vec(text):
    return [float(v) for v in text.split(',')]

def angle(a, b):
    dot = sum(x * y for x, y in zip(a, b))
    na = math.sqrt(sum(x * x for x in a)); nb = math.sqrt(sum(x * x for x in b))
    return math.degrees(math.acos(max(-1.0, min(1.0, dot / (na * nb)))))

def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    mutant = '--mutant' in sys.argv
    world_dir = args[0] if args else r'C:\src\zz-knight-world\portalhub'
    ok = True
    for name, things in ATTRACTIONS.items():
        text = open(os.path.join(world_dir, name), encoding='utf-8').read()
        m = re.search(r'(?:part|arrival) start, at: \(([^)]*)\), facing: \(([^)]*)\), eye: ([0-9.]+) m', text)
        if not m:
            print('check arrival facing: %s: no start arrival with a facing: FAILED' % name); ok = False; continue
        at, facing, eye = vec(m.group(1)), vec(m.group(2)), float(m.group(3))
        if mutant:
            facing = [-f for f in facing]
        for what, x, y, z in things:
            to = [x - at[0], y - (at[1] + eye), z - at[2]]
            off = angle(facing, to)
            good = off <= LIMIT
            print('check arrival facing: %s looks %.1f degrees from the %s: %s' % (name, off, what, 'ok' if good else 'FAILED'))
            ok = ok and good
    return 0 if ok else 1

sys.exit(main())

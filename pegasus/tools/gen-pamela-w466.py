#!/usr/bin/env python3
"""W466: writes the garden pieces of pegasus/worlds/pamela.ddd (heart maze, rose room, rainbow roses, butterflies, butterfly
house, orbs, fairy lights, stone paths, benches, koi pond) into the W458 world, between W466 markers.
usage: gen-pamela-w466.py <W458 pamela.ddd> <out pamela.ddd>
(the generated .ddd is the source of truth afterwards; this keeps how the numbers were made.)"""
import math, random, sys

random.seed(466)
def f(v): return ('%.3f' % v).rstrip('0').rstrip('.') if abs(v) >= 0.0005 else '0'
def pt(x, z): return '(%s, 0, %s)' % (f(x), f(z))

# ---------------------------------------------------------------- the heart (metres, relative to the maze centre)
def P(sc, t):
    return (16.32 * sc * math.sin(t) ** 3,
            -1.02 * sc * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)))

def arcs(sc, n=1600):
    ts = [-math.pi + 2 * math.pi * i / n for i in range(n + 1)]
    s = [0.0]
    for i in range(1, n + 1):
        a, b = P(sc, ts[i - 1]), P(sc, ts[i])
        s.append(s[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    return ts, s

def t_at(ts, s, sv):
    lo, hi = 0, len(s) - 1
    while hi - lo > 1:
        m = (lo + hi) // 2
        if s[m] <= sv: lo = m
        else: hi = m
    k = (sv - s[lo]) / max(1e-9, s[hi] - s[lo])
    return ts[lo] + k * (ts[hi] - ts[lo])

def s_of_t(ts, s, t):
    i = min(range(len(ts)), key=lambda j: abs(ts[j] - t))
    return s[i]

def hedge_segments(sc, gaps, step=1.1):
    """chord segments (x, z, angle, length) of the heart ring at scale sc with gaps [(t, width_m)]"""
    ts, s = arcs(sc)
    total = s[-1]
    cut = []
    for tc, w in gaps:
        c = s_of_t(ts, s, tc)
        if abs(abs(tc) - math.pi) < 1e-6:           # the tip is the seam of the curve: a gap at each end
            cut.append((0, w / 2)); cut.append((total - w / 2, total))
        else:
            cut.append((c - w / 2, c + w / 2))
    cut.sort()
    runs, pos = [], 0.0
    for a, b in cut:
        if a > pos + 0.3: runs.append((pos, a))
        pos = max(pos, b)
    if total > pos + 0.3: runs.append((pos, total))
    segs = []
    for a, b in runs:
        n = max(1, round((b - a) / step))
        pts = [P(sc, t_at(ts, s, a + (b - a) * i / n)) for i in range(n + 1)]
        for i in range(n):
            segs.append(chord(pts[i], pts[i + 1]))
    return segs

def chord(p, q, over=0.14):
    dx, dz = q[0] - p[0], q[1] - p[1]
    L = math.hypot(dx, dz)
    return ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, math.atan2(-dz, dx), L + over)

def spoke(sc1, sc2, t):
    return [chord(P(sc1, t), P(sc2, t), 0.5)]

def join_of(items, per=3):
    lines, cur = [], []
    for it in items:
        cur.append(it)
        if len(cur) == per: lines.append(', '.join(cur)); cur = []
    if cur: lines.append(', '.join(cur))
    return 'join([' + (',\n        '.join(lines)) + '])'

def hs_list(segs, h=1.6):
    return [('hs(%s, %s, %s, %s, %s)' % (f(x), f(z), f(a), f(L), f(h))) for x, z, a, L in segs]

out = []
def emit(s): out.append(s)

# ---------------------------------------------------------------- materials and shape functions
MATS = """    // ---- W466 materials ----
    part honey: physical(color: srgb(250, 236, 190), roughness: 0.7)
    part orbWarm: plain(srgb(255, 214, 140))
    part orbCyan: plain(srgb(150, 236, 255))
    part orbLilac: plain(srgb(214, 180, 255))
    part fairy: plain(srgb(255, 232, 170))
    part glass: [plain(srgb(200, 232, 240)), translucent(covers: 0.12)]
    part bfBlack: physical(color: srgb(24, 20, 22), roughness: 0.7)
    part bfRed: physical(color: srgb(200, 28, 36), roughness: 0.7)
    part bfPink: physical(color: srgb(240, 110, 150), roughness: 0.7)
    part bfOrange: physical(color: srgb(236, 120, 30), roughness: 0.7)
    part bfCream: physical(color: srgb(250, 232, 160), roughness: 0.7)
    part bfBlue: [physical(color: srgb(40, 120, 240), roughness: 0.3), reflective(amount: 0.3)]
    part bfWhite: physical(color: srgb(248, 246, 240), roughness: 0.7)
    part bfBrown: physical(color: srgb(120, 66, 40), roughness: 0.8)
    part bfRose: physical(color: srgb(214, 110, 104), roughness: 0.8)
    part bfPale: physical(color: srgb(246, 226, 200), roughness: 0.8)
    part pondLip: physical(color: srgb(58, 54, 52), roughness: 0.9)
    part pondWater: [plain(srgb(18, 66, 48)), translucent(covers: 0.55)]
    part pondBed: physical(color: srgb(14, 30, 24), roughness: 1)
    part flagBuff: physical(color: srgb(214, 188, 142), roughness: 0.95)
    part flagRust: physical(color: srgb(176, 106, 70), roughness: 0.95)
    part flagGrey: physical(color: srgb(160, 150, 138), roughness: 0.95)
    part lilypad: physical(color: srgb(70, 150, 62), roughness: 0.6)
    part arrow: physical(color: srgb(60, 140, 70), roughness: 0.6)
    part goldfish: physical(color: srgb(255, 120, 20), roughness: 0.4)
    part koiDark: physical(color: srgb(40, 34, 30), roughness: 0.4)
    part koiRed: physical(color: srgb(210, 60, 30), roughness: 0.4)
    part benchwood: physical(color: srgb(150, 104, 66), roughness: 0.8)
    part benchiron: physical(color: srgb(48, 44, 46), roughness: 0.5, metal: 0.8)
"""

FNS = """  // ---- W466: the garden pieces (made by pegasus/tools/gen-pamela-w466.py; this file is now the source) ----
  // A hedge chord: centre (x, z), turned by a, L long, h tall (a rounded top is a narrower box above)
  fn hs(x: number, z: number, a: number, L: number, h: number) shape {
    move(turn(join([box(x: -L / 2 ..= L / 2, y: 0 ..= h, z: -0.42 ..= 0.42), box(x: -L / 2 ..= L / 2, y: h ..= h + 0.22, z: -0.3 ..= 0.3)]), by: a, about: (0, 1, 0)), by: (x, 0, z))
  }
  // A flat slab from an outline drawn in x, z (the outline's y is world z), standing from y0 to y1
  fn slab(o: outline, y0: number, y1: number) shape {
    turn(loftAlong(profiles: [o, o], spine: spine.line(from: (0, 0, -y1), to: (0, 0, -y0))), by: 1.5708, about: (1, 0, 0))
  }
  // A flagstone: a quadrilateral slab
  fn flag(ax: number, az: number, bx: number, bz: number, cx: number, cz: number, dx: number, dz: number, h: number) shape {
    slab(outline.points([(ax, az), (bx, bz), (cx, cz), (dx, dz)]), 0, h)
  }
  // A paving stone: centre (x, z), turned by a, w by d, 5 cm thick
  fn pv(x: number, z: number, w: number, d: number, a: number) shape {
    move(turn(box(x: -w / 2 ..= w / 2, y: 0 ..= 0.05, z: -d / 2 ..= d / 2), by: a, about: (0, 1, 0)), by: (x, 0, z))
  }
  // A glowing bead
  fn bead(x: number, y: number, z: number) shape { uvSphere(center: (x, y, z), radius: 0.035, latitudes: 3, longitudes: 5) }
  // A butterfly's wing outline, a slab 2 mm thick lying in x, z (dy lifts it for a patch laid on the wing)
  fn wing(o: outline, dy: number) shape {
    turn(loftAlong(profiles: [o, o], spine: spine.line(from: (0, 0, -0.002 - dy), to: (0, 0, -dy))), by: 1.5708, about: (1, 0, 0))
  }
  // A butterfly's body, head towards +z; s scales
  fn body(s: number) shape {
    join([turn(lathe(profile: outline.points([(0, -0.03 * s), (0.005 * s, -0.026 * s), (0.0075 * s, -0.01 * s), (0.0065 * s, 0.012 * s), (0.005 * s, 0.026 * s), (0, 0.03 * s)])), by: 1.5708, about: (1, 0, 0)),
          uvSphere(center: (0, 0, 0.034 * s), radius: 0.0065 * s, latitudes: 3, longitudes: 6),
          move(turn(box(x: -0.0012 * s ..= 0.0012 * s, y: 0 ..= 0.002 * s, z: 0 ..= 0.05 * s), by: 0.45, about: (0, 1, 0)), by: (0, 0.002 * s, 0.038 * s)),
          move(turn(box(x: -0.0012 * s ..= 0.0012 * s, y: 0 ..= 0.002 * s, z: 0 ..= 0.05 * s), by: -0.45, about: (0, 1, 0)), by: (0, 0.002 * s, 0.038 * s))])
  }
  // A goldfish or koi, 14 cm long, nose towards +z
  fn fish(s: number) shape {
    join([turn(lathe(profile: outline.points([(0, -0.07 * s), (0.012 * s, -0.05 * s), (0.026 * s, -0.01 * s), (0.026 * s, 0.02 * s), (0.014 * s, 0.055 * s), (0, 0.07 * s)])), by: 1.5708, about: (1, 0, 0)),
          box(x: -0.003 * s ..= 0.003 * s, y: -0.03 * s ..= 0.03 * s, z: -0.115 * s ..= -0.06 * s),
          box(x: -0.003 * s ..= 0.003 * s, y: 0.02 * s ..= 0.045 * s, z: -0.03 * s ..= 0.03 * s),
          move(turn(box(x: 0 ..= 0.04 * s, y: -0.002 * s ..= 0.002 * s, z: -0.015 * s ..= 0.015 * s), by: 0.6, about: (0, 1, 0)), by: (0.02 * s, -0.01 * s, 0.03 * s)),
          move(turn(box(x: -0.04 * s ..= 0, y: -0.002 * s ..= 0.002 * s, z: -0.015 * s ..= 0.015 * s), by: -0.6, about: (0, 1, 0)), by: (-0.02 * s, -0.01 * s, 0.03 * s))])
  }
  // A lily pad: a disc with a notch not cut
  fn pad(r: number) shape { lathe(profile: outline.points([(0, 0), (r, 0), (r * 0.96, 0.012), (0, 0.012)]), steps: 9) }
  // An arrowhead plant: leaves like arrow heads on stalks
  fn arrowhead(k: number) shape {
    let a = k * 2.4;
    let h = 0.35 + 0.25 * q(k);
    move(turn(join([box(x: -0.006 ..= 0.006, y: 0 ..= h, z: -0.006 ..= 0.006),
                    move(turn(flag(0, 0.0, 0.07, -0.02, 0, 0.19, -0.07, -0.02, 0.01), by: 1.2, about: (1, 0, 0)), by: (0, h, 0.02))]), by: a, about: (0, 1, 0)), by: (0.12 * cos(a) * q(k + 3), 0, 0.12 * sin(a) * q(k + 3)))
  }
"""

# ---------------------------------------------------------------- designs (copied below)
DESIGNS = """  part designs
    part rainbowBush, inWorld: false
      part leaves: foliage(), material: materials.leaf
      part rb0: bloomsOfColour(0, 0.8), material: materials.rosered
      part rb1: bloomsOfColour(1, 0.8), material: materials.roseorange
      part rb2: bloomsOfColour(2, 0.8), material: materials.roseyellow
      part rb3: bloomsOfColour(3, 0.8), material: materials.rosegreen
      part rb4: bloomsOfColour(4, 0.8), material: materials.roseblue
      part rb5: bloomsOfColour(5, 0.8), material: materials.rosepurple
      part rb6: bloomsOfColour(6, 0.8), material: materials.rosepink
    part redBush, inWorld: false
      part leaves: foliage(), material: materials.leaf
      part blooms: blooms(0.8), material: materials.rosered
    part pinkBush, inWorld: false
      part leaves: foliage(), material: materials.leaf
      part blooms: blooms(0.8), material: materials.rosepink
    part bench, inWorld: false
      part seat: box(x: -0.8 ..= 0.8, y: 0.42 ..= 0.47, z: -0.22 ..= 0.22), material: materials.benchwood
      part back: box(x: -0.8 ..= 0.8, y: 0.62 ..= 0.9, z: 0.2 ..= 0.25), material: materials.benchwood
      part legs: join([box(x: -0.72 ..= -0.66, y: 0 ..= 0.42, z: -0.2 ..= 0.22), box(x: 0.66 ..= 0.72, y: 0 ..= 0.42, z: -0.2 ..= 0.22),
                       box(x: -0.72 ..= -0.66, y: 0.42 ..= 0.9, z: 0.18 ..= 0.25), box(x: 0.66 ..= 0.72, y: 0.42 ..= 0.9, z: 0.18 ..= 0.25)]), material: materials.benchiron
"""

# ---------------------------------------------------------------- the maze
def maze():
    emit('  part maze, at: (26, 0, -17)')
    # floor
    n = 72
    pts = [P(1.04, -math.pi + 2 * math.pi * i / n) for i in range(n)]
    emit('    part floor: slab(outline.points([%s]), 0, 0.03), material: materials.path' % ', '.join('(%s, %s)' % (f(x), f(z)) for x, z in pts))
    G = 2.5
    ring1 = hedge_segments(1.0, [(math.pi, 3.2), (2.2, G), (-2.2, G), (1.25, G)])
    ring2 = hedge_segments(0.8, [(2.3, G), (-0.9, G), (-1.05, 0.01), (0.2, G)])
    ring3 = hedge_segments(0.6, [(1.0, G), (-2.5, G), (0.2, G), (-1.05, G)])
    spokes = []
    for t in (2.0, -1.4, 0.45, -2.4): spokes += spoke(1.0, 0.8, t)
    for t in (-2.0, 0.2): spokes += spoke(0.8, 0.6, t)
    # the main route (tip -> corridor 1 -> gap in ring 2 at 2.3 -> corridor 2 -> gap in ring 3 at 1.0 -> corridor 3 -> rose-room doorway)
    # the first ring-1 gaps above were chosen so that no gap sits on a spoke
    emit('    part ring1: %s, material: materials.leaf' % join_of(hs_list(ring1)))
    emit('    part ring2: %s, material: materials.leaf' % join_of(hs_list(ring2)))
    emit('    part ring3: %s, material: materials.leaf' % join_of(hs_list(ring3)))
    emit('    part spokes: %s, material: materials.leaf' % join_of(hs_list(spokes)))
    # honeysuckle vines closing the hidden passages (a lighter hedge with cream blossom): nothing is solid yet, so they are only seen
    v1 = [chord(*[P(1.0, 1.25 + d) for d in (-0.1, 0.1)])]
    v2 = [chord(*[P(0.8, -1.05 + d) for d in (-0.1, 0.1)])]
    vs = hs_list(v1 + v2)
    emit('    part vines: %s, material: materials.leafLight' % join_of(vs))
    honey = []
    for segs in (ring1, ring2, ring3):
        for i, (x, z, a, L) in enumerate(segs):
            if i % 3 == 0: honey.append('uvSphere(center: (%s, 1.82, %s), radius: 0.11, latitudes: 3, longitudes: 5)' % (f(x), f(z)))
    for (x, z, a, L) in v1 + v2:
        for dy in (0.5, 1.1, 1.7): honey.append('uvSphere(center: (%s, %s, %s), radius: 0.12, latitudes: 3, longitudes: 5)' % (f(x), f(dy), f(z + 0.4)))
    emit('    part honeysuckle: %s, material: materials.honey' % join_of(honey, 4))
    # the rose room: a low hedge ring with a doorway at t = 0.85, red roses on it
    room = hedge_segments(0.44, [(0.85, 2.0)])
    emit('    part roomHedge: %s, material: materials.leaf' % join_of(hs_list(room, 0.75)))
    reds = ['uvSphere(center: (%s, 1.0, %s), radius: 0.13, latitudes: 3, longitudes: 5)' % (f(x), f(z)) for i, (x, z, a, L) in enumerate(room) if i % 2 == 0]
    emit('    part roomRoses: %s, material: materials.rosered' % join_of(reds, 4))
    # centre pool and rim
    emit('    part pool: lathe(profile: outline.points([(0, 0), (1.15, 0), (1.15, 0.28), (1.0, 0.28), (1.0, 0.05), (0, 0.05)])), material: materials.stone, at: %s' % pt(*P(0.28, 0.0)[:1] + (P(0.28, 0)[1] + 1.2,)))
    emit('    part poolWater: lathe(profile: outline.points([(0, 0.2), (1.0, 0.2), (1.0, 0.22), (0, 0.22)])), material: materials.water, at: %s' % pt(P(0.28, 0)[0], P(0.28, 0)[1] + 1.2))
    # the ring of bushes at sc 0.34: alternating rainbow and red, 9 of them
    k = 0
    names = ['rainbowBush', 'redBush']
    for i in range(10):
        t = 0.85 + 2 * math.pi * (i + 1) / 10
        t = (t + math.pi) % (2 * math.pi) - math.pi
        if abs(t - 0.85) < 0.3: continue
        x, z = P(0.34, t)
        emit('    part roomBush%d: designs.%s, at: %s' % (i, 'rainbowBush' if i % 2 == 0 else 'redBush', pt(x, z)))
    # benches (two, facing the pool) and an arch at the doorway
    for i, (t, ang) in enumerate([(-1.5, 0.0), (1.9, 3.14)]):
        x, z = P(0.3, t)
        emit('    part roomBench%d: designs.bench, at: %s, rotation: rotation(%s, about: (0, 1, 0))' % (i, pt(x, z), f(math.atan2(-(P(0.28, 0)[1] + 1.2 - z) * 0, 1) + (0 if i == 0 else 3.1416))))
    ax, az = P(0.44, 0.85)
    # arch: two posts and a half-ring of roses over the doorway; the doorway's direction is the chord's normal
    emit('    part archPosts: join([box(x: -1.0 ..= -0.9, y: 0 ..= 2.1, z: -0.06 ..= 0.06), box(x: 0.9 ..= 1.0, y: 0 ..= 2.1, z: -0.06 ..= 0.06), box(x: -1.0 ..= 1.0, y: 2.05 ..= 2.15, z: -0.06 ..= 0.06)]), material: materials.timber, at: %s' % pt(ax, az))
    emit('    part archRoses: join([%s]), material: materials.rosepink, at: %s' % (', '.join('uvSphere(center: (%s, %s, 0), radius: 0.11, latitudes: 3, longitudes: 5)' % (f(math.cos(a_) * 0.95), f(2.1 + 0.2 * math.sin(a_))) for a_ in [i * 0.4 for i in range(8)]), pt(ax, az)))
    emit('    part archLeaves: join([%s]), material: materials.leaf, at: %s' % (', '.join('uvSphere(center: (%s, %s, 0), radius: 0.14, latitudes: 3, longitudes: 5)' % (f(math.cos(a_) * 0.95), f(2.0 + 0.2 * math.sin(a_))) for a_ in [0.2 + i * 0.4 for i in range(7)]), pt(ax, az)))
    # rainbow roses along the main route: in corridors 1, 2, 3 on the inner side
    placements = [(0.9, 2.9), (0.9, 2.65), (0.9, 2.45), (0.7, 2.1), (0.7, 1.8), (0.7, 1.5), (0.7, 1.15), (0.52, 1.3), (0.52, 1.1)]
    for i, (sc, t) in enumerate(placements):
        x, z = P(sc, t)
        # slide the bush a little toward the ring inside it so the way stays open
        x2, z2 = P(sc - 0.07 if i % 2 else sc + 0.07, t)
        emit('    part routeRose%d: designs.%s, at: %s' % (i, 'rainbowBush' if i % 3 else 'pinkBush', pt(x2, z2)))
    return

# ---------------------------------------------------------------- butterflies
K = 0.01   # polygons are in centimetres
def mirror(poly): return [(-x, z) for x, z in reversed(poly)]
def ol(poly, sx=1.0):
    return 'outline.points([%s])' % ', '.join('(%s, %s)' % (f(x * K * sx), f(z * K * sx)) for x, z in poly)
def scaled(poly, k, about=None):
    cx = sum(p[0] for p in poly) / len(poly); cz = sum(p[1] for p in poly) / len(poly)
    return [(cx + (x - cx) * k, cz + (z - cz) * k) for x, z in poly]
def shift(poly, dx, dz): return [(x + dx, z + dz) for x, z in poly]
def circle(cx, cz, r, n=7): return [(cx + r * math.cos(2 * math.pi * i / n), cz + r * math.sin(2 * math.pi * i / n)) for i in range(n)]

# kind -> (span scale, [layers: (polys, material, dy)]); the first layer is the wing proper, right wing, x out, z to the head, in cm
FORE_L = [(0.3, -1.0), (0.2, 1.2), (1.5, 3.2), (3.4, 4.5), (5.4, 5.0), (7.0, 4.4), (7.3, 3.2), (6.2, 1.4), (4.4, -0.2), (2.2, -1.0)]
HIND_L = [(0.3, -0.6), (2.4, -0.9), (4.4, -1.4), (4.9, -3.0), (3.9, -4.4), (2.2, -4.6), (0.9, -3.3), (0.3, -2.0)]
FORE_M = [(0.3, -1.0), (0.2, 2.0), (1.6, 4.4), (3.6, 6.0), (5.4, 6.9), (7.0, 6.4), (7.9, 7.6), (8.4, 6.4), (7.9, 4.8), (7.2, 2.2), (5.6, -0.2), (3.0, -1.2)]
HIND_M = [(0.3, -0.6), (3.0, -1.0), (5.6, -1.6), (6.4, -3.6), (5.4, -6.0), (3.0, -6.6), (1.0, -4.8), (0.3, -2.4)]
FORE_K = [(0.3, -0.8), (0.2, 1.5), (1.4, 4.2), (3.4, 5.6), (5.6, 5.8), (7.2, 4.6), (7.6, 2.2), (6.4, 0.2), (4.2, -0.8), (2.0, -1.0)]
HIND_K = [(0.3, -0.5), (2.6, -0.8), (5.0, -1.4), (5.8, -3.0), (5.0, -5.0), (3.0, -5.4), (1.0, -4.0), (0.3, -2.2)]
FORE_S = [(0.3, -0.8), (0.2, 1.6), (1.6, 4.2), (3.8, 5.4), (6.2, 5.2), (7.6, 3.6), (7.4, 1.4), (5.6, -0.4), (3.0, -1.0)]
HIND_S = [(0.3, -0.5), (3.0, -0.8), (5.6, -1.6), (6.2, -3.4), (5.4, -5.0), (4.8, -8.4), (3.8, -8.8), (3.4, -5.6), (2.0, -4.6), (0.8, -3.2), (0.3, -2.0)]

def kinds():
    K_ = {}
    # atlas moth: brown with a rose band, pale windows, hooked fore tip
    K_['atlas'] = (0.0, 1.6, [([FORE_M, HIND_M], 'bfBrown', 0.0),
                    ([scaled(FORE_M, 0.62, None), scaled(HIND_M, 0.6)], 'bfRose', 0.001),
                    ([circle(4.4, 3.2, 0.9, 3), circle(3.6, -3.6, 0.9, 3)], 'bfPale', 0.002)])
    # postman longwing: black, red bands, cream spot
    K_['postman'] = (0.0, 1.0, [([FORE_L, HIND_L], 'bfBlack', 0.0),
                    ([[(1.2, 0.2), (2.4, 2.4), (4.4, 3.8), (5.6, 3.4), (4.0, 1.8), (2.6, 0.0)]], 'bfRed', 0.001),
                    ([[(0.8, -1.2), (2.6, -1.0), (3.2, -2.8), (1.8, -3.4)]], 'bfRed', 0.001)])
    # tiger longwing: black fore with a cream-yellow patch, orange hind with black rays
    K_['tiger'] = (0.0, 1.0, [([FORE_L], 'bfBlack', 0.0),
                    ([HIND_L], 'bfOrange', 0.0),
                    ([[(3.0, 2.0), (4.8, 3.6), (6.0, 3.0), (5.0, 1.2)]], 'bfCream', 0.001),
                    ([[(0.8, -1.6), (4.0, -1.8), (4.2, -2.2), (1.0, -2.2)], [(1.2, -2.8), (3.4, -3.4), (3.4, -3.8), (1.2, -3.2)]], 'bfBlack', 0.001)])
    # paper kite: white with black rim, black spots
    K_['kite'] = (0.0, 1.35, [([FORE_K, HIND_K], 'bfBlack', 0.0),
                    ([scaled(FORE_K, 0.86), scaled(HIND_K, 0.82)], 'bfWhite', 0.001),
                    ([circle(4.4, 3.0, 0.7), circle(3.0, 1.4, 0.55), circle(3.4, -3.0, 0.8), circle(1.6, -1.8, 0.5)], 'bfBlack', 0.002)])
    # blue clipper: black, a blue band, white panes
    K_['clipper'] = (0.0, 1.3, [([FORE_S, HIND_S], 'bfBlack', 0.0),
                    ([[(1.8, 0.4), (3.0, 3.0), (5.0, 3.4), (6.2, 2.4), (5.0, 0.4), (3.2, -0.2)], [(1.4, -2.0), (4.4, -2.2), (4.8, -3.8), (2.4, -4.0)]], 'bfBlue', 0.001),
                    ([[(4.2, 4.0), (5.6, 4.2), (6.4, 3.4), (5.2, 3.2)], [(3.4, -4.6), (4.4, -4.6), (4.4, -5.8), (3.8, -5.8)]], 'bfWhite', 0.002)])
    # king swallowtail: black with cream dashes, tailed hind wing
    K_['swallow'] = (0.0, 1.5, [([FORE_S, HIND_S], 'bfBlack', 0.0),
                    ([[(2.6, 2.4), (3.4, 3.2), (3.8, 2.8), (3.0, 2.0)], [(4.2, 3.4), (5.0, 4.0), (5.4, 3.4), (4.6, 2.8)], [(5.8, 2.4), (6.6, 2.8), (6.6, 2.0), (6.0, 1.6)],
                      [(1.4, -1.6), (2.4, -1.6), (2.6, -2.4), (1.4, -2.4)], [(3.2, -1.8), (4.2, -2.0), (4.4, -3.0), (3.4, -3.0)]], 'bfCream', 0.001)])
    return K_

KINDS = kinds()
rules = []

def drift_keys(name, R, period, phase, bob=0.12, n=8):
    """a slow circle round a flower bed: offset keys and heading (yaw) keys, both looping"""
    off = ['key(sim(%s s), (%s, %s, %s))' % (f(period * k / n), f(R * math.cos(phase + 2 * math.pi * k / n)), f(bob * math.sin(4 * math.pi * k / n)),
                                           f(R * math.sin(phase + 2 * math.pi * k / n))) for k in range(n + 1)]
    rot = ['key(sim(%s s), rotation(%s deg, about: (0, 1, 0)))' % (f(period * k / n), f(-math.degrees(phase) - 360.0 * k / n)) for k in range(n + 1)]
    rules.append('  on(created, start(keys(%s.offset, [%s], loop: loop, ease: linear)))' % (name, ', '.join(off)))
    rules.append('  on(created, start(keys(%s.rotation, [%s], loop: loop, ease: linear)))' % (name, ', '.join(rot)))

def butterfly(kind, name, at, R=0.0, period=40.0, phase=0.0, scale=1.0, half=0.1667, resting=False):
    """one butterfly: a body part (carries the drift keys) with a right and a left wing part (carry the flap keys)"""
    _, span, layers = KINDS[kind]
    s = span * scale
    ind = '  '
    if resting:
        emit('  part %sMount, at: (%s, %s, %s), rotation: rotation(90 deg, about: (1, 0, 0))' % ((name,) + tuple(f(v) for v in at)))
        emit('    part %s: body(%s), material: materials.benchiron, rotation: rotation(180 deg, about: (0, 1, 0))' % (name, f(s)))
        ind = '    '
    else:
        emit('  part %s: body(%s), material: materials.benchiron, at: (%s, %s, %s)' % ((name, f(s)) + tuple(f(v) for v in at)))
    for side in ('R', 'L'):
        sg = 1 if side == 'R' else -1
        for li, (polys, mat, dy) in enumerate(layers):
            exprs = ['wing(%s, %s)' % (ol(poly if sg == 1 else mirror(poly), s), f(dy)) for poly in polys]
            expr = exprs[0] if len(exprs) == 1 else 'join([%s])' % ', '.join(exprs)
            if li == 0: emit('%s  part wing%s: %s, material: materials.%s' % (ind, side, expr, mat))
            else: emit('%s    part p%s%d: %s, material: materials.%s' % (ind, side, li, expr, mat))
    path = '%sMount.%s' % (name, name) if resting else name
    for sd, sg in (('R', 1), ('L', -1)):
        if resting:
            rules.append('  on(created, start(keys(%s.wing%s.rotation, [key(sim(0 s), rotation(%d deg, about: (0, 0, 1))), key(sim(1.5 s), rotation(%d deg, about: (0, 0, 1)))], loop: pingpong, ease: linear)))' % (path, sd, 4 * sg, 14 * sg))
        else:
            rules.append('  on(created, start(keys(%s.wing%s.rotation, [key(sim(0 s), rotation(%d deg, about: (0, 0, 1))), key(sim(%s s), rotation(%d deg, about: (0, 0, 1)))], loop: pingpong, ease: linear)))' % (path, sd, -5 * sg, f(half), 50 * sg))
    if R > 0: drift_keys(name, R, period, phase)

def W(sc, t, y=0.0):
    x, z = P(sc, t)
    return (26 + x, y, -17 + z)

def butterflies():
    DOME = (7, 16)
    plan = [('postman', (DOME[0] - 0.4, 1.3, DOME[1] + 0.2), 1.5, 36, 0.0), ('tiger', (DOME[0] + 0.5, 1.7, DOME[1] - 0.3), 1.1, 30, 1.5),
            ('kite', (DOME[0], 1.1, DOME[1]), 2.1, 44, 3.0), ('clipper', (DOME[0] + 0.2, 1.9, DOME[1] + 0.3), 1.8, 38, 4.4), ('swallow', (DOME[0] - 0.3, 1.5, DOME[1]), 2.4, 52, 5.5),
            ('tiger', (DOME[0] + 0.3, 1.4, DOME[1] + 0.4), 0.8, 26, 2.2),
            ('kite', W(0.34, 1.6, 1.2), 1.4, 40, 0.5), ('postman', W(0.34, -1.5, 1.4), 1.3, 34, 2.8), ('clipper', W(0.34, 3.0, 1.0), 1.0, 32, 4.0),
            ('swallow', (-8.5, 1.3, -0.5), 2.2, 46, 0.8), ('tiger', (-0.6, 1.0, 0.8), 1.5, 36, 3.6), ('kite', (-12.0, 1.1, -0.8), 1.8, 42, 5.0)]
    for i, (kind, at, R, period, phase) in enumerate(plan):
        butterfly(kind, 'bf%d' % i, at, R, period, phase)
    butterfly('atlas', 'moth', (-14.2, 1.9, 3.1), resting=True, scale=1.9)

# ---------------------------------------------------------------- orbs and fairy lights
ORBS = [((6, 1.6, 2.3), 'orbWarm', 0), ((14, 1.5, 2.0), 'orbCyan', 1), ((21, 1.6, 2.6), 'orbLilac', 0),
        (W(0.9, 3.0, 1.5), 'orbWarm', 0), (W(0.9, 2.5, 1.7), 'orbCyan', 1), (W(0.7, 2.0, 1.5), 'orbLilac', 0), (W(0.7, 1.4, 1.6), 'orbWarm', 0),
        (W(0.52, 1.1, 1.5), 'orbCyan', 1), (W(0.9, -2.0, 1.6), 'orbLilac', 0), (W(0.9, -1.0, 1.5), 'orbWarm', 0),
        (W(0.28, 2.5, 1.7), 'orbWarm', 1), (W(0.28, -2.5, 1.5), 'orbLilac', 0),
        ((7, 1.7, 16), 'orbWarm', 1), ((9, 1.5, 14), 'orbCyan', 0), ((-22, 1.3, 13), 'orbLilac', 1),
        ((-1, 1.6, 9.5), 'orbCyan', 0), ((-8.5, 1.5, -3), 'orbWarm', 0), ((4, 1.6, 9), 'orbLilac', 0)]

def orbs():
    for i, ((x, y, z), mat, lit) in enumerate(ORBS):
        emit('  part orb%d: uvSphere(center: (0, 0, 0), radius: 0.13, latitudes: 5, longitudes: 8), material: materials.%s, at: (%s, %s, %s)' % (i, mat, f(x), f(y), f(z)))
        if lit:
            col = {'orbWarm': '1, 0.84, 0.55', 'orbCyan': '0.6, 0.92, 1', 'orbLilac': '0.84, 0.72, 1'}[mat]
            emit('    part orb%dLight: pointLight(reach: 5 m, color: color(%s), intensity: 160 candela, source: 0.08 m)' % (i, col))
        T = 2.0 + (i * 7 % 5) * 0.4
        rules.append('  on(created, start(keys(orb%d.offset, [key(sim(0 s), (0, 0, 0)), key(sim(%s s), (0, 0.25, 0))], loop: pingpong, ease: linear)))' % (i, f(T)))

def fairy():
    a, b, c = [], [], []
    x = 2.0; k = 0
    while x < 24.6:
        a.append('bead(%s, %s, %s)' % (f(x), f(0.35 + 0.08 * math.sin(k)), f(2.5 + (0.55 if k % 2 else -0.45)))); x += 0.55; k += 1
    for (sc, t0, t1, dst, lst) in [(0.9, math.pi - 0.12, 2.3, 0.55, b), (0.7, 2.3, 1.0, 0.55, b), (0.52, 1.0, 0.85, 0.55, c)]:
        n = 80
        pts = [P(sc, t0 + (t1 - t0) * i / n) for i in range(n + 1)]
        acc, k = 0.0, 0
        for i in range(1, n + 1):
            acc += math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])
            if acc >= dst:
                acc = 0.0; k += 1
                x_, z_ = pts[i]; lst.append('bead(%s, %s, %s)' % (f(26 + x_ + (0.3 if k % 2 else -0.3)), f(0.35 + 0.08 * math.sin(k)), f(-17 + z_ + (0.25 if k % 2 else -0.25))))
    emit('  part fairyApproach: %s, material: materials.fairy' % join_of(a, 6))
    emit('  part fairyMaze: %s, material: materials.fairy' % join_of(b, 6))
    emit('  part fairyRoom: %s, material: materials.fairy' % join_of(c, 6))

# ---------------------------------------------------------------- paths, benches, butterfly house
def pave(x0, z0, x1, z1, width=1.0, step=0.8):
    n = int(math.hypot(x1 - x0, z1 - z0) / step)
    ang = math.atan2(-(z1 - z0), (x1 - x0))
    items = []
    nx, nz = -(z1 - z0), (x1 - x0)
    L = math.hypot(nx, nz); nx, nz = nx / L, nz / L
    for i in range(n + 1):
        t = i / max(n, 1)
        cx, cz = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        o = random.uniform(-0.12, 0.12)
        items.append('pv(%s, %s, %s, %s, %s)' % (f(cx + nx * o), f(cz + nz * o), f(random.uniform(0.55, 0.8)), f(random.uniform(0.5, 0.85) * width), f(ang + random.uniform(-0.2, 0.2))))
    return items

def paths():
    p = pave(2.0, 3.3, 24.5, 3.3) + pave(25.2, 3.0, 26.0, 0.9) + pave(-0.9, 8.4, 4.2, 14.0) + pave(-11.6, 8.4, -18.6, 12.2)
    emit('  part flagstones: %s, material: materials.flagGrey' % join_of(p, 4))
    for i, (x, z, a) in enumerate([(9, 4.4, 0.0), (19, 1.8, 3.14), (-6, 4.4, 0.0), (-17.5, 8.9, 3.9)]):
        emit('  part bench%d: designs.bench, at: (%s, 0, %s), rotation: rotation(%s, about: (0, 1, 0))' % (i, f(x), f(z), f(a)))

def dome():
    R = 3.4
    arc = [i * math.pi / 2 / 8 for i in range(9)]
    outer = [(R * math.cos(a), 3.0 * math.sin(a)) for a in arc]
    inner = [(0.97 * x, 0.97 * y) for x, y in reversed(outer)]
    emit('  part dome, at: (7, 0, 16)')
    emit('    part floor: lathe(profile: outline.points([(0, 0), (3.4, 0), (3.4, 0.04), (0, 0.04)])), material: materials.path')
    emit('    part baseRing: lathe(profile: outline.points([(3.3, 0), (3.55, 0), (3.55, 0.25), (3.3, 0.25)])), material: materials.stoneB')
    ribs = []
    for r in range(4):
        ang = r * math.pi / 4
        for (x0, y0), (x1, y1) in zip(zip([R * math.cos(a) for a in arc], [3.0 * math.sin(a) for a in arc]), zip([R * math.cos(a) for a in arc[1:]], [3.0 * math.sin(a) for a in arc[1:]])):
            L = math.hypot(x1 - x0, y1 - y0)
            ribs.append('turn(move(turn(box(x: -%s ..= %s, y: -0.03 ..= 0.03, z: -0.03 ..= 0.03), by: %s, about: (0, 0, 1)), by: (%s, %s, 0)), by: %s, about: (0, 1, 0))'
                        % (f(L / 2 + 0.02), f(L / 2 + 0.02), f(math.atan2(y1 - y0, x1 - x0)), f((x0 + x1) / 2), f((y0 + y1) / 2), f(-ang)))
            ribs.append('turn(move(turn(box(x: -%s ..= %s, y: -0.03 ..= 0.03, z: -0.03 ..= 0.03), by: %s, about: (0, 0, 1)), by: (%s, %s, 0)), by: %s, about: (0, 1, 0))'
                        % (f(L / 2 + 0.02), f(L / 2 + 0.02), f(-math.atan2(y1 - y0, x1 - x0)), f(-(x0 + x1) / 2), f((y0 + y1) / 2), f(-ang)))
    emit('    part ribs: %s, material: materials.stoneB' % join_of(ribs, 2))
    emit('    part glass: lathe(profile: outline.points([%s])), material: materials.glass' % ', '.join('(%s, %s)' % (f(x), f(y)) for x, y in outer + inner))
    emit('    part lavL: lavender(40), material: materials.lav, at: (-1.6, 0, -0.4)')
    emit('    part lavR: lavender(40), material: materials.lav, at: (1.8, 0, 0.9)')
    emit('    part dBush1: designs.rainbowBush, at: (-1.2, 0, 1.2)')
    emit('    part dBush2: designs.rainbowBush, at: (1.0, 0, -1.2)')
    emit('    part dBush3: designs.pinkBush, at: (0.2, 0, 2.0)')
    emit('    part dBench: designs.bench, at: (0, 0, -2.3), rotation: rotation(3.1416, about: (0, 1, 0))')

# ---------------------------------------------------------------- the koi pond
PX, PZ, PA, PB = -22.0, 13.0, 3.0, 2.0
def se(a, b, t, e=0.5):
    c, s = math.cos(t), math.sin(t)
    return (a * math.copysign(abs(c) ** e, c), b * math.copysign(abs(s) ** e, s))

def pond():
    emit('  part pond, at: (%s, 0, %s)' % (f(PX), f(PZ)))
    n = 48
    inner = [se(PA, PB, 2 * math.pi * i / n) for i in range(n)]
    outer = [se(PA + 0.28, PB + 0.28, 2 * math.pi * i / n) for i in range(n)]
    lip = []
    for i in range(n):
        p, q_ = (inner[i], inner[(i + 1) % n])
        o, o2 = outer[i], outer[(i + 1) % n]
        lip.append('flag(%s, %s, %s, %s, %s, %s, %s, %s, 0.22)' % tuple(f(v) for v in (p[0], p[1], o[0], o[1], o2[0], o2[1], q_[0], q_[1])))
    emit('    part lip: %s, material: materials.pondLip' % join_of(lip, 3))
    emit('    part bed: slab(outline.points([%s]), 0, 0.05), material: materials.pondBed' % ', '.join('(%s, %s)' % (f(x), f(z)) for x, z in inner))
    emit('    part water: slab(outline.points([%s]), 0.05, 0.14), material: materials.pondWater' % ', '.join('(%s, %s)' % (f(x), f(z)) for x, z in inner))
    cells = {'flagBuff': [], 'flagRust': [], 'flagGrey': []}
    step = 0.62
    xs = [-PA - 1.5 + step * i for i in range(int((2 * PA + 3.0) / step) + 2)]
    zs = [-PB - 1.5 + step * j for j in range(int((2 * PB + 3.0) / step) + 2)]
    V = {(i, j): (x + random.uniform(-0.13, 0.13), z + random.uniform(-0.13, 0.13)) for i, x in enumerate(xs) for j, z in enumerate(zs)}
    def inside(x, z, ma, mb): return abs(x / ma) ** 4 + abs(z / mb) ** 4 < 1
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            q4 = [V[(i, j)], V[(i + 1, j)], V[(i + 1, j + 1)], V[(i, j + 1)]]
            cx = sum(p[0] for p in q4) / 4; cz = sum(p[1] for p in q4) / 4
            if inside(cx, cz, PA + 0.5, PB + 0.5) or not inside(cx, cz, PA + 1.45, PB + 1.45): continue
            q4 = [(cx + (x - cx) * 0.93, cz + (z - cz) * 0.93) for x, z in q4]
            mat = random.choice(['flagBuff', 'flagBuff', 'flagRust', 'flagGrey'])
            cells[mat].append('flag(%s, %s, %s, %s, %s, %s, %s, %s, 0.04)' % tuple(f(v) for p in q4 for v in p))
    for m, lst in cells.items():
        if lst: emit('    part paving_%s: %s, material: materials.%s' % (m, join_of(lst, 3), m))
    emit('    part arrowheads: %s, material: materials.arrow, at: (%s, 0.05, %s)' % (join_of(['arrowhead(%d)' % k for k in range(7)], 4), f(-PA + 0.9), f(-PB + 0.55)))
    pads = []
    for x, z, r in [(0.2, 0.3, 0.22), (-0.6, 0.9, 0.18), (1.0, -0.4, 0.2), (-1.4, -0.5, 0.17), (1.6, 0.8, 0.15), (-0.2, -1.0, 0.2), (0.6, 1.2, 0.16), (-1.9, 0.4, 0.14)]:
        pads.append('move(pad(%s), by: (%s, 0.14, %s))' % (f(r), f(x), f(z)))
    emit('    part pads: %s, material: materials.lilypad' % join_of(pads, 3))
    emit('    part padBlooms: join([move(flower(0.7), by: (0.2, 0.17, 0.3)), move(flower(0.6), by: (1.0, 0.17, -0.4))]), material: materials.rosepink')
    spec = [('goldfish', 1.0)] * 33 + [('koiDark', 1.35)] * 4 + [('koiRed', 1.3)]
    for fi, (mat, sc) in enumerate(spec):
        cx = random.uniform(0.2, 1.9) if fi % 5 else random.uniform(-1.4, 0.4)       # most on the east side, where the path comes in
        cz = random.uniform(-0.5, 0.6)
        rx = max(0.3, min(random.uniform(0.5, 1.3), PA - 0.5 - abs(cx))) if abs(cx) < PA - 0.7 else 0.3
        rz = max(0.25, min(random.uniform(0.35, 0.8), PB - 0.55 - abs(cz)))
        T = random.uniform(14, 30); phase = random.uniform(0, 2 * math.pi)
        d = random.choice([1, -1])
        n_ = 8
        off, rot = [], []
        ang0 = None
        for k in range(n_ + 1):
            ph = phase + d * 2 * math.pi * k / n_
            x_, z_ = cx + rx * math.cos(ph), cz + rz * math.sin(ph)
            tx, tz = -rx * math.sin(ph) * d, rz * math.cos(ph) * d
            a = math.degrees(math.atan2(tx, tz))
            if ang0 is not None:
                while a - ang0 > 180: a -= 360
                while a - ang0 < -180: a += 360
            ang0 = a
            sway = 8 if k % 2 == 0 else -8
            off.append('key(sim(%s s), (%s, 0, %s))' % (f(T * k / n_), f(x_ - (cx + rx * math.cos(phase))), f(z_ - (cz + rz * math.sin(phase)))))
            rot.append('key(sim(%s s), rotation(%s deg, about: (0, 1, 0)))' % (f(T * k / n_), f(a + (sway if k < n_ else 8))))
        y = 0.08 + 0.02 * random.random()
        emit('    part fish%d: fish(%s), material: materials.%s, at: (%s, %s, %s)' % (fi, f(sc), mat, f(cx + rx * math.cos(phase)), f(y), f(cz + rz * math.sin(phase))))
        rules.append('  on(created, start(keys(pond.fish%d.offset, [%s], loop: loop, ease: linear)))' % (fi, ', '.join(off)))
        rules.append('  on(created, start(keys(pond.fish%d.rotation, [%s], loop: loop, ease: linear)))' % (fi, ', '.join(rot)))

def main():
    import pathlib
    base = pathlib.Path(sys.argv[1]).read_text()
    maze()
    mazeblock = '\n'.join(out); out.clear()
    butterflies(); orbs(); fairy(); paths(); dome(); pond()
    if len(sys.argv) > 3 and sys.argv[3] == 'lineup':       # a scratch world for pictures: each kind laid flat in a row, nothing moving
        for i, kd in enumerate(['atlas', 'postman', 'tiger', 'kite', 'clipper', 'swallow']):
            butterfly(kd, 'ls%d' % i, (40 + i * 0.45, 0.5, 30), scale=0.85 if kd == 'atlas' else 1.0)
        rules[:] = [r for r in rules if '.wing' in r and ('(ls' in r or 'moth' in r)]
    rest = '\n'.join(out)
    body = FNS + DESIGNS + '  // ---- W466 begin ----\n' + mazeblock + '\n' + rest + '\n  // ---- W466 end ----\n'
    base = base.replace("    part trunk: physical(color: srgb(84, 60, 44), roughness: 0.95)\n", "    part trunk: physical(color: srgb(84, 60, 44), roughness: 0.95)\n" + MATS, 1)
    i = base.index('  part pondA')
    j = base.index('  // ---- cottage B')
    base = base[:i] + '\n' + base[j:]
    base = base.replace('by: (9, 0, -12)', 'by: (4, 0, -13)').replace('by: (4, 0, 14)', 'by: (15, 0, 22)').replace('by: (-26, 0, 14)', 'by: (-31, 0, 17)')
    k = base.index('  part sun:')
    base = base[:k] + body + base[k:]
    base = base.rstrip('\n') + '\n\n  // ---- W466: what moves (a butterfly flaps 3 times a second and drifts round its bed; orbs bob; fish swim) ----\n' + '\n'.join(rules) + '\n'
    pathlib.Path(sys.argv[2]).write_text(base, newline='\n')

main()

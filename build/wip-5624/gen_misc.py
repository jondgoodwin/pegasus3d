import sys, math
# rook, ball, pots, rocking chair, lanterns: printed as designs (p_misc.txt), plus m_misc.txt materials and pl_misc.txt placements
def f(v): return ('%.4f' % v).rstrip('0').rstrip('.') if '.' in ('%.4f' % v) else '%.4f' % v
def bx(x0, x1, y0, y1, z0, z1, mat):
    return 'part b%d: box(width: %s, height: %s, depth: %s), at: (%s, %s, %s), material: materials.%s;' % (
        bx.n, f(x1 - x0), f(y1 - y0), f(z1 - z0), f((x0 + x1) / 2), f(y0), f((z0 + z1) / 2), mat)
def boxes(lst):
    out = []
    for i, a in enumerate(lst):
        bx.n = i
        out.append('      ' + bx(*(a if len(a) == 7 else a + ('wood',))))
    return '\n'.join(out)
def bxs(x0, x1, y0, y1, z0, z1):  # a box as a shape expression
    return 'move(box(width: %s, height: %s, depth: %s), by: (%s, %s, %s))' % (f(x1 - x0), f(y1 - y0), f(z1 - z0), f((x0 + x1) / 2), f(y0), f((z0 + z1) / 2))

o = []
# ---- rook and ball (sculptures.cone 18-45, ball 0.5 radius)
o.append('''
    part rook, inWorld: false {                          // after sculptures.cone rookMesh: a lathed body, a hollow and two crenel bars cut with difference(); 0.56 m tall (scale 0.32)
      part body: scale(difference([lathe(profile: [(0, 0), (0.9, 0), (0.9, 0.15), (0.75, 0.25), (0.6, 0.35), (0.55, 1.2), (0.7, 1.35), (0.7, 1.7), (0, 1.7)], steps: 96), lathe(profile: [(0, 1.45), (0.5, 1.45), (0.5, 2), (0, 2)], steps: 96), %s, %s]), by: 0.32), material: materials.ivory;
    }
    part ball, inWorld: false {                          // after sculptures.cone: a 0.5 m ball
      part sphere: uvSphere(center: (0, 0.5, 0), radius: 0.5, latitudes: 24, longitudes: 48), material: materials.orange;
    }
''' % (bxs(-1, 1, 1.5, 2, -0.12, 0.12), bxs(-0.12, 0.12, 1.5, 2, -1, 1)))

# ---- pots with flower clumps (porch.cone 22-37, 98-120)
def pot(name, n, petal, centre, seed):
    stems = []
    rnd = lambda k: (math.sin((k + seed) * 12.9898) * 43758.5453) % 1.0
    for i in range(n):
        a = 2 * math.pi * i / n + rnd(i)
        rr = 0.1 * (0.4 + 0.6 * rnd(i + 31))
        h = 0.32 * (0.8 + 0.2 * rnd(i + 57))
        x, z = rr * math.cos(a), rr * math.sin(a)
        stems.append((x, z, h))
    s = []
    for i, (x, z, h) in enumerate(stems):
        s.append('      part stem%d: loftAlong(profiles: [outline.ellipse(width: 0.012, height: 0.012, segments: 6), outline.ellipse(width: 0.008, height: 0.008, segments: 6)], spine: spine.line(from: (%s, 0.3, %s), to: (%s, %s, %s))), material: materials.stalk;' % (i, f(x * 0.3), f(z * 0.3), f(x), f(0.3 + h), f(z)))
        s.append('      part head%d: lathe(profile: [(0, 0), (0.05, 0.0), (0.05, 0.008), (0, 0.012)], steps: 12), material: materials.%s, at: (%s, %s, %s);' % (i, petal, f(x), f(0.3 + h), f(z)))
        s.append('      part eye%d: lathe(profile: [(0, 0.008), (0.018, 0.008), (0.018, 0.016), (0, 0.016)], steps: 8), material: materials.%s, at: (%s, %s, %s);' % (i, centre, f(x), f(0.3 + h), f(z)))
    return '''
    part %s, inWorld: false {                            // after porch.cone clayPotMesh: a clay pot 0.345 m tall with a clump of %d flowers (leafrosette's own clump is not callable: my own thin stems and discs)
      part pot: lathe(profile: [(0, 0), (0.10, 0), (0.11, 0.015), (0.14, 0.08), (0.17, 0.17), (0.185, 0.26), (0.19, 0.31), (0.20, 0.325), (0.20, 0.345), (0.18, 0.345), (0.17, 0.31), (0, 0.31)], steps: 48), material: materials.clay;
%s
    }
''' % (name, n, '\n'.join(s))
o.append(pot('potPurple', 6, 'petalPurple', 'eyePale', 140))
o.append(pot('potYellow', 8, 'petalYellow', 'eyeBrown', 149))

# ---- rocking chair (porch.cone 56-90): front toward -z
ch = []
for x in (-0.27, 0.27):
    pts = []
    for i in range(11):
        z = -0.46 + 0.92 * i / 10
        pts.append('(%s, %s, %s)' % (f(x), f(0.032 + 0.07 * (z / 0.46) ** 2), f(z)))
    ch.append('      part runner%s: loftAlong(profiles: [outline.rectangle(width: 0.035, height: 0.04), outline.rectangle(width: 0.035, height: 0.04)], spine: spine.through(points: [%s], segments: 10)), material: materials.wood;' % ('L' if x < 0 else 'R', ', '.join(pts)))
parts = []
for x in (-0.27, 0.27):
    parts += [(x - 0.02, x + 0.02, 0.04, 0.43, -0.22, -0.18), (x - 0.02, x + 0.02, 0.04, 0.43, 0.18, 0.22)]
parts += [(-0.29, 0.29, 0.41, 0.45, -0.26, 0.24), (-0.27, -0.23, 0.45, 1.08, 0.17, 0.23), (0.23, 0.27, 0.45, 1.08, 0.17, 0.23)]
for k in range(4):
    y = 0.56 + 0.12 * k
    parts.append((-0.23, 0.23, y, y + 0.07, 0.185, 0.205))
parts += [(-0.28, 0.28, 1.04, 1.10, 0.16, 0.24), (-0.31, -0.25, 0.65, 0.68, -0.25, 0.20), (0.25, 0.31, 0.65, 0.68, -0.25, 0.20),
          (-0.30, -0.26, 0.45, 0.65, -0.25, -0.21), (0.26, 0.30, 0.45, 0.65, -0.25, -0.21)]
o.append('''
    part rockingChair, inWorld: false {                  // after porch.cone rockingChairMesh: front toward -z; runners are one swept bar each (the old code used ten sloped boxes)
%s
%s
    }
''' % ('\n'.join(ch), boxes(parts)))

# ---- lanterns (cottage.cone path lantern, LT_HEIGHT 0.462)
def head():
    L = []
    B = lambda *a: L.append(a)
    B(-0.07, 0.07, 0.24, 0.26, -0.07, 0.07, 'bronze')
    for sx in (-1, 1):
        for sz in (-1, 1):
            cx, cz = sx * 0.057, sz * 0.057
            B(cx - 0.005, cx + 0.005, 0.26, 0.38, cz - 0.005, cz + 0.005, 'bronze')
    B(-0.062, 0.062, 0.292, 0.30, -0.062, 0.062, 'bronze')
    B(-0.062, 0.062, 0.371, 0.38, -0.062, 0.062, 'bronze')
    B(-0.054, 0.054, 0.26, 0.38, -0.054, 0.054, 'glass')
    B(-0.095, 0.095, 0.38, 0.388, -0.095, 0.095, 'bronze')
    B(-0.05, 0.05, 0.42, 0.44, -0.05, 0.05, 'bronze')
    B(-0.004, 0.004, 0.30, 0.37, -0.004, 0.004, 'bulb')
    return L
def hb(L, s=1.0, dy=0.0, dz=0.0):
    return '\n'.join('      part h%d: box(width: %s, height: %s, depth: %s), at: (%s, %s, %s), material: materials.%s;' % (
        i, f(s * (b[1] - b[0])), f(s * (b[3] - b[2])), f(s * (b[5] - b[4])), f(s * (b[0] + b[1]) / 2), f(s * b[2] + dy), f(s * (b[4] + b[5]) / 2 + dz), b[6]) for i, b in enumerate(L))
def roofs(s, dy, dz):
    return 'part roof: loftAlong(profiles: [outline.rectangle(width: %s, height: %s), outline.rectangle(width: %s, height: %s), outline.rectangle(width: %s, height: %s)], spine: spine.through(points: [(0, %s, %s), (0, %s, %s), (0, %s, %s)], segments: 2)), material: materials.bronze;' % (
        f(0.19 * s), f(0.19 * s), f(0.28 * s), f(0.28 * s), f(0.104 * s), f(0.104 * s),
        f(0.388 * s + dy), f(dz), f(0.402 * s + dy), f(dz), f(0.438 * s + dy), f(dz))
roof = 'part roof: loftAlong(profiles: [outline.rectangle(width: 0.19, height: 0.19), outline.rectangle(width: 0.28, height: 0.28), outline.rectangle(width: 0.104, height: 0.104)], spine: spine.through(points: [(0, 0.388, 0), (0, 0.402, 0), (0, 0.438, 0)], segments: 2)), material: materials.bronze;'
o.append('''
    part lanternHead, inWorld: false {                   // after cottage.cone's lantern head: a plinth, a glowing glass cage, a flared roof and a top block (origin = the post's foot level)
%s
      %s
    }
    part pathLantern, inWorld: false {                   // after cottage.cone's path lantern: 0.462 m, a round post and the head
      part post: lathe(profile: [(0, -0.22), (0.018, -0.22), (0.018, 0.244), (0, 0.244)], steps: 16), material: materials.bronze;
      part lantern: designs.lanternHead();
    }
    part wallLantern, inWorld: false {                   // after cottage.cone's wall lantern: the head at 0.7 hung from a bracket (z = 0 is the wall; the top of the head is at y = 0)
      part plate: box(width: 0.08, height: 0.14, depth: 0.015), at: (0, -0.07, 0.0075), material: materials.bronze;
      part arm: box(width: 0.03, height: 0.03, depth: 0.155), at: (0, -0.03, 0.0925), material: materials.bronze;
%s
      %s
    }
''' % (hb(head()), roof, hb(head(), 0.7, -0.3234, 0.17), roofs(0.7, -0.3234, 0.17)))
sys.stdout.write(''.join(o))

import math
# the horn-flower (hornflower.cone, sculptures.cone 155-219): a curved horn stalk, seven petals, a yellow heart, five leaves
L, BEND, CUT = 2.4, 0.9, 0.9
rho = L / BEND
tmax = BEND * CUT                 # arc angle at the cut, 0.81
def pt(t): return (rho * (1 - math.cos(t)), rho * math.sin(t), 0.0)
def rad(u): return 0.12 * L * (0.03 + 0.97 * (1 - 0.9 * u))
n = 12
profs, pts = [], []
for i in range(n + 1):
    u = i / n
    r = rad(u)
    profs.append('outline.ellipse(width: %.4f, height: %.4f, segments: 14)' % (2 * r * 1.118, 2 * r / 1.118))
    pts.append('(%.4f, %.4f, %.4f)' % pt(tmax * u))
stalk = 'loftAlong(profiles: [%s], spine: spine.through(points: [%s], segments: %d))' % (', '.join(profs), ', '.join(pts), n)
# petal in the head's frame (axis +y, outward +x): the old slab outline's Bezier (0.1,0) (0.4,0.3) (0.9,0.45) (1.2,0.35), scale 0.4
def bez(p, t):
    a = (1 - t) ** 3; b = 3 * (1 - t) ** 2 * t; c = 3 * (1 - t) * t * t; d = t ** 3
    return (a * p[0][0] + b * p[1][0] + c * p[2][0] + d * p[3][0], a * p[0][1] + b * p[1][1] + c * p[2][1] + d * p[3][1])
PB = [(0.1, 0), (0.4, 0.3), (0.9, 0.45), (1.2, 0.35)]
pp = [bez(PB, i / 6) for i in range(7)]
petal_pts = ', '.join('(%.4f, %.4f, 0)' % (0.4 * x, 0.4 * y) for x, y in pp)
petal_prof = ', '.join('outline.rectangle(width: %.4f, height: 0.02)' % (0.18 * (0.55 + 0.45 * math.sin(math.pi * (0.1 + 0.8 * i / 6)))) for i in range(7))
petal = 'loftAlong(profiles: [%s], spine: spine.through(points: [%s], segments: 6))' % (petal_prof, petal_pts)
tip = pt(tmax)
head = ('join([' + ', '.join('turn(petal(), by: %.4f, about: (0, 1, 0))' % (2 * math.pi * k / 7) for k in range(7)) +
        '])')
# leaf: 1.1 long, 0.34 wide, outline Bezier (0,0) (0.35,0.3) (0.75,0.42) (1.1,0.28)
LB = [(0, 0), (0.35, 0.3), (0.75, 0.42), (1.1, 0.28)]
lp = [bez(LB, i / 8) for i in range(9)]
leaf_pts = ', '.join('(%.4f, %.4f, 0)' % p for p in lp)
def wid(u): return 0.34 * max(0.04, 0.12 * (1 - u) + math.sin(math.pi * u) * (1 - 0.35 * u) + 0.02 * u)
leaf_prof = ', '.join('outline.rectangle(width: %.4f, height: 0.012)' % wid(i / 8) for i in range(9))
leaf = 'loftAlong(profiles: [%s], spine: spine.through(points: [%s], segments: 8))' % (leaf_prof, leaf_pts)
LEAVES = [(0.16, 0.4, 0.7), (0.3, 2.7, 0.64), (0.44, 4.9, 0.58), (0.58, 1.7, 0.52), (0.72, 3.9, 0.46)]
lines = []
for i, (share, ang, sc) in enumerate(LEAVES):
    t = tmax * share
    p = pt(t)
    lines.append('      part leaf%d: move(turn(turn(scale(leaf(), by: %.2f), by: %.2f, about: (0, 1, 0)), by: %.4f, about: (0, 0, 1)), by: (%.4f, %.4f, %.4f)), material: materials.leafGreen;' % (i, sc, ang, -t, p[0], p[1], p[2]))
print('''
    part hornFlower, inWorld: false {                    // after hornflower.cone: a 2.4 m curved horn (cut at 0.9), seven petals, a yellow heart, five leaves; the stalk's ribs and the petals' ruffle need displace (not callable)
      fn petal() shape { %s }
      fn leaf() shape { %s }
      part stalk: %s, material: materials.stalkGreen;
      part crown: move(turn(%s, by: %.4f, about: (0, 0, 1)), by: (%.4f, %.4f, %.4f)), material: materials.petalPink;
      part heart: lathe(profile: [(0, 0), (0.055, 0), (0.055, 0.03), (0, 0.03)], steps: 16), material: materials.heartYellow, at: (%.4f, %.4f, %.4f);
%s
    }
''' % (petal, leaf, stalk, head.replace('petal()', 'petal()'), -tmax, tip[0], tip[1], tip[2], tip[0], tip[1], tip[2], '\n'.join(lines)))

import math
# the bridge of bridge.cone: road along x, 7.8 m long, 2 m wide, brook level -0.5 (water level is not in the file: my choice)
HALF_W, CREST, END, UP, SPAN, RISE = 1.0, 0.5, 3.9, 0.85, 1.5, 0.55
PT, PH = 0.30, 0.55
water = -0.5
spring = water + 0.28
foot = water - 0.5
r = (SPAN * SPAN + RISE * RISE) / (2 * RISE)
yc = spring + RISE - r
def deck(x):
    x = abs(x)
    return UP if x <= CREST else UP * (END - x) / (END - CREST)
def P(pts): return '[' + ', '.join('(%.4f, %.4f)' % p for p in pts) + ']'
def loftZ(pts, z0, z1):
    return 'loftAlong(profiles: [outline.points(%s), outline.points(%s)], spine: spine.line(from: (0, 0, %.4f), to: (0, 0, %.4f)))' % (P(pts), P(pts), z0, z1)
xs = [-END, -CREST, CREST, END]
# body: the silhouette seen from the side, deck over a segmented arch
arch = []
n = 24
for i in range(n + 1):
    x = SPAN - 2 * SPAN * i / n
    arch.append((x, yc + math.sqrt(r * r - x * x)))
body = [(-END, 0.0), (-CREST, UP), (CREST, UP), (END, 0.0), (END, foot), (SPAN, foot)] + arch + [(-SPAN, foot), (-END, foot)]
# the arch's springing: the arch starts at y = spring at |x| = SPAN, the abutment walls go down to foot
body = [(-END, 0.0), (-CREST, UP), (CREST, UP), (END, 0.0), (END, foot), (SPAN, foot)] + arch + [(-SPAN, foot), (-END, foot)]
par = [(-END, 0.0), (-CREST, UP), (CREST, UP), (END, 0.0), (END, PH), (CREST, UP + PH), (-CREST, UP + PH), (-END, PH)]
out = []
out.append('      part body: %s, material: materials.bridgeStone;' % loftZ(body, -HALF_W, HALF_W))
out.append('      part parapetNorth: %s, material: materials.bridgeWall;' % loftZ(par, HALF_W - PT, HALF_W))
out.append('      part parapetSouth: %s, material: materials.bridgeWall;' % loftZ(par, -HALF_W, -HALF_W + PT))
# copings: capstones along both parapets, 0.35-0.55 long, wider than the wall by 0.05-0.09, 0.15-0.19 thick, 0.03 apart
def q(k): return 0.5 + 0.5 * math.sin(k * 12.9898)
caps = []
x = -END + 0.02
k = 0
while True:
    ln = 0.35 + 0.2 * q(k)
    if x + ln > END - 0.02: break
    caps.append((x, x + ln, 0.05 + 0.04 * q(k + 7), 0.15 + 0.04 * q(k + 3)))
    x += ln + 0.03
    k += 1
def top(x): return deck(x) + PH
for i, (xa, xb, ov, t) in enumerate(caps):
    pts = [(xa, top(xa)), (xa, top(xa) + t), (xb, top(xb) + t), (xb, top(xb))]
    out.append('      part capN%d: %s, material: materials.bridgeDressed;' % (i, loftZ(pts, HALF_W - PT - ov, HALF_W + ov)))
    out.append('      part capS%d: %s, material: materials.bridgeDressed;' % (i, loftZ(pts, -HALF_W - ov, -HALF_W + PT + ov)))
# voussoirs: 13 wedges round the arch on each face, 0.22 deep (keystone 0.29), standing 0.05 proud
a = math.asin(SPAN / r)
m = 13
for k in range(m):
    c = -a + (k + 0.5) * 2 * a / m
    h = 0.46 * 2 * a / m
    d = 0.29 if k == m // 2 else 0.22
    pts = []
    for rr, th in ((r, c - h), (r + d, c - h), (r + d, c + h), (r, c + h)):
        pts.append((rr * math.sin(th), yc + rr * math.cos(th)))
    out.append('      part vouN%d: %s, material: materials.bridgeDressed;' % (k, loftZ(pts, HALF_W, HALF_W + 0.05)))
    out.append('      part vouS%d: %s, material: materials.bridgeDressed;' % (k, loftZ(pts, -HALF_W - 0.05, -HALF_W)))
print('''
    part bridge, inWorld: false {                        // after bridge.cone: road along x, 7.8 m long, 2 m wide, 0.85 m crest, one 3 m arch; flat greys, no joint pattern. Brook level -0.5 is my choice
%s
    }
''' % '\n'.join(out))

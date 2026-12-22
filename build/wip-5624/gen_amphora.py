import re, math
src = open('C:/src/pegasus3d-wt-5608/browser/src/bakedworld/amphora.cone').read().split('\n')
txt = '\n'.join(src[37:74])
nums = [float(x) for x in re.findall(r'-?\d+\.\d+|-?\d+', txt)]
# the array literal starts after 'let AMPHORA_OUTLINE: Array[f32, 430] = [' : the "430" and "32" are in the header line, which is src[36]
pairs = [(nums[2*i], nums[2*i+1]) for i in range(len(nums)//2)]
assert len(pairs) == 215, len(pairs)
out = [(0.0, 0.0), (0.1448, 0.0)]
for i, (r, y) in enumerate(pairs):
    if 1.243 < y < 1.286:
        r = 0.25 * pairs[i-1][0] + 0.5 * r + 0.25 * pairs[i+1][0]
    out.append((r, y))
out.append((0.0, 1.484))
prof = ', '.join('(%.4f, %.4f)' % p for p in out)
# handle: Catmull-Rom through the traced centreline, 10 points (radius, height)
H = [(0.1418, 1.1306), (0.1589, 1.1478), (0.1847, 1.1589), (0.2105, 1.1495), (0.2165, 1.1263), (0.2165, 1.0962),
     (0.2165, 1.0447), (0.2148, 0.9931), (0.2105, 0.9716), (0.1933, 0.9519)]
# ends carried on 3 cm into the jar: extend along the end tangents
def ext(a, b):
    dx, dy = a[0]-b[0], a[1]-b[1]; l = math.hypot(dx, dy)
    return (a[0] + 0.03*dx/l, a[1] + 0.03*dy/l)
P = [ext(H[0], H[1])] + H + [ext(H[-1], H[-2])]
def cr(p0, p1, p2, p3, t):
    return tuple(0.5*((2*p1[i]) + (-p0[i]+p2[i])*t + (2*p0[i]-5*p1[i]+4*p2[i]-p3[i])*t*t + (-p0[i]+3*p1[i]-3*p2[i]+p3[i])*t*t*t) for i in range(2))
pts = []
for i in range(len(P)-3):
    for s in range(4):
        pts.append(cr(P[i], P[i+1], P[i+2], P[i+3], s/4))
pts.append(P[-2])
hp = ', '.join('(%.4f, %.4f, 0)' % p for p in pts)
print('''
    part amphora, inWorld: false {                       // after amphora.cone: 1.5 m tall, lidded neck amphora, the traced outline, black glaze; the painted bands and panels wait on painted surfaces
      part jar: lathe(profile: [@PROF@], steps: 128), material: materials.glaze;
      fn handle() shape {
        let o = outline.ellipse(width: 0.0532, height: 0.0532, segments: 10);
        loftAlong(profiles: [o, o], spine: spine.through(points: [@HP@], segments: 2))
      }
      part handleEast: handle(), material: materials.glaze;
      part handleWest: mirror(handle(), normal: (1, 0, 0)), material: materials.glaze;
    }
'''.replace('@PROF@', prof).replace('@HP@', hp))

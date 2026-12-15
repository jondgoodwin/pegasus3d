import re, sys, math, struct
import numpy as np
sys.path.insert(0, 'C:/src/zz-w273')
from peek import load

DDD = 'C:/src/zz-w273/knight8h.ddd'
A = 'C:/src/knight-inspector/bundle/'

def parse_tracks():
    txt = open(DDD).read()
    i = txt.index('let faceHalf = sweepMesh')
    j = txt.index('rings: 29', i)
    body = txt[i:j]
    tr = []
    for m in re.finditer(r'sweepTrack\(x: \[([^\]]*)\](?:, y: \[([^\]]*)\])?(?:, crease: \[([^\]]*)\])?\)', body):
        f = lambda s: [float(v) for v in s.split(',')] if s and s.strip() else []
        tr.append((f(m.group(1)), f(m.group(2)), f(m.group(3))))
    return tr

def basis(n, t):
    u = t * (n - 3)
    seg = min(int(math.floor(u)), n - 4)
    if seg < 0: seg = 0
    s = u - seg
    return seg, [(1 - s) ** 3 / 6, (3 * s ** 3 - 6 * s ** 2 + 4) / 6, (-3 * s ** 3 + 3 * s ** 2 + 3 * s + 1) / 6, s ** 3 / 6]

def ev(c, t):
    n = len(c)
    if n == 0: return 0.0
    if n == 1: return c[0]
    if n == 2: return c[0] + (c[1] - c[0]) * min(1, max(0, t))
    seg, b = basis(n, t)
    return sum(b[k] * c[seg + k] for k in range(4))

def design(n, ts):
    M = np.zeros((len(ts), n))
    for i, t in enumerate(ts):
        seg, b = basis(n, t)
        for k in range(4): M[i, seg + k] = b[k]
    return M

if __name__ == '__main__':
    tr = parse_tracks()
    print('tracks', len(tr), 'coef counts', sorted(set(len(t[0]) for t in tr)), sorted(set(len(t[1]) for t in tr)))
    V, F, _ = load(A + 's_faceHalf.poly')
    print(len(V))
    worst = 0
    for r in (0, 1, 14, 28):
        t = r / 28
        e = 0
        for k, (cx, cy, cr) in enumerate(tr):
            v = V[r * 89 + k]
            e = max(e, abs(v[0] - ev(cx, t)), abs(v[2] - ev(cy, t)), abs(v[1] - (17.5 - 6.6 * t)))
        print('ring', r, 'max err', e)

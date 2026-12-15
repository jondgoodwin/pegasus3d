import sys, math
import numpy as np
sys.path.insert(0, 'C:/src/zz-w273')
from fitlib import *

def band_loops(V, F, h):
    """Closed loops of the section of the polygon mesh at plane y=h (vertices as (x,y,z))."""
    pts = {}   # edge key -> point
    segs = []
    def cross(a, b):
        key = (min(a, b), max(a, b))
        if key not in pts:
            ya, yb = V[a][1], V[b][1]
            s = (h - ya) / (yb - ya)
            pts[key] = tuple(V[a][c] + s * (V[b][c] - V[a][c]) for c in range(3))
        return key
    for f in F:
        vs = f[1:]
        n = len(vs)
        cr = []
        for i in range(n):
            a, b = vs[i], vs[(i + 1) % n]
            if (V[a][1] - h) * (V[b][1] - h) < 0:
                cr.append(cross(a, b))
        if len(cr) == 2:
            segs.append((cr[0], cr[1]))
        elif len(cr) == 4:
            segs.append((cr[0], cr[1])); segs.append((cr[2], cr[3]))
    adj = {}
    for a, b in segs:
        adj.setdefault(a, []).append(b)
        adj.setdefault(b, []).append(a)
    seen = set(); loops = []
    for s in adj:
        if s in seen: continue
        loop = [s]; seen.add(s); cur = s; prev = None
        while True:
            nxt = [q for q in adj[cur] if q != prev and q not in seen]
            if not nxt: break
            prev, cur = cur, nxt[0]
            loop.append(cur); seen.add(cur)
        loops.append([pts[k] for k in loop])
    return loops

def half_arc(loop):
    """x>=0 half of a loop as an open polyline from front centre (min z at x=0) to back centre (max z at x=0)."""
    P = np.array(loop)
    # rotate so the loop starts at the point nearest x=0 with min z, direction toward +x
    n = len(P)
    idx0 = None
    best = 1e9
    for i in range(n):
        # edge crossing x=0
        a, b = P[i], P[(i + 1) % n]
        if a[0] * b[0] <= 0 and a[0] != b[0]:
            s = a[0] / (a[0] - b[0])
            q = a + s * (b - a)
            yield_ = q
    crossings = []
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]
        if a[0] * b[0] < 0 or (a[0] == 0 and b[0] != 0):
            s = a[0] / (a[0] - b[0]) if a[0] != b[0] else 0
            q = a + s * (b - a); q[0] = 0.0
            crossings.append((i, q))
    return crossings

def arc_sample(loop, fracs, side=+1):
    """Sample the x*side>=0 half of the loop at arc fractions fracs, front centre (min z) to back centre."""
    P = [np.array(p) for p in loop]
    n = len(P)
    cr = []
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]
        if a[0] * b[0] < 0:
            s = a[0] / (a[0] - b[0]); q = a + s * (b - a); q[0] = 0.0
            cr.append((i, q))
    if len(cr) != 2:
        return None
    (i0, q0), (i1, q1) = cr
    # choose start = crossing with smaller z; walk toward the x>=0 side
    if q0[2] > q1[2]:
        (i0, q0), (i1, q1) = (i1, q1), (i0, q0)
    # walk from q0 forward along loop or backward: find direction whose next vertex has x*side>0
    def walk(fwd):
        pl = [q0]
        i = i0
        while True:
            if fwd:
                j = (i + 1) % n
                pl.append(P[j])
                if j == i1: break
                i = j
            else:
                pl.append(P[i])
                if i == (i1 + 1) % n: break
                i = (i - 1) % n
        pl.append(q1)
        return pl
    # forward: q0 lies on edge i0->i0+1, first vertex P[i0+1]
    pf = walk(True)
    pb = walk(False)
    pl = pf if pf[1][0] * side > 0 else pb
    pl = [pl[0]] + [p for p in pl[1:-1]] + [pl[-1]]
    A_ = np.array(pl)
    seg = np.linalg.norm(np.diff(A_[:, [0, 2]], axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)])
    tot = cum[-1]
    out = []
    for f in fracs:
        d = f * tot
        k = min(int(np.searchsorted(cum, d, side='right')) - 1, len(seg) - 1)
        k = max(k, 0)
        s = (d - cum[k]) / seg[k] if seg[k] > 0 else 0
        out.append(A_[k] + s * (A_[k + 1] - A_[k]))
    return np.array(out), tot

if __name__ == '__main__':
    V, F, _ = load(A + 's_bandOnly.poly')
    print('bandOnly', len(V), len(F), 'y range', min(v[1] for v in V), max(v[1] for v in V))
    tr = parse_tracks()
    ring0 = np.array([[ev(cx, 0), 17.5, ev(cy, 0)] for cx, cy, cr in tr])
    seg = np.linalg.norm(np.diff(ring0[:, [0, 2]], axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)]); fr = cum / cum[-1]
    print('ring0 arc length', cum[-1], 'x range', ring0[:, 0].min(), ring0[:, 0].max(), 'z', ring0[:, 2].min(), ring0[:, 2].max())
    for h in (17.6, 18.0, 19.0, 20.0, 20.3, 20.7):
        L = band_loops(V, F, h)
        print('h', h, 'loops', [len(l) for l in L])
        if L:
            big = max(L, key=len)
            r = arc_sample(big, fr)
            if r is None: print('  no 2 crossings'); continue
            s, tot = r
            print('  arc total', round(tot, 3), 'x max', round(s[:, 0].max(), 3), 'z', round(s[:, 2].min(), 3), round(s[:, 2].max(), 3))
            if h == 17.6:
                print('  diff to ring0: max', np.abs(s[:, [0, 2]] - ring0[:, [0, 2]]).max(), 'mean', np.abs(s[:, [0, 2]] - ring0[:, [0, 2]]).mean())

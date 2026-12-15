import sys, math
import numpy as np
sys.path.insert(0, 'C:/src/zz-w273')
from fitlib import *
from slices import band_loops

def arc_sample(loop, fracs, side=+1, quiet=False):
    P = np.array(loop); n = len(P)
    on = [i for i in range(n) if abs(P[i][0]) < 1e-5]
    if len(on) != 2:
        if not quiet: print('  centre points', len(on))
        return None
    i0, i1 = sorted(on, key=lambda i: P[i][2])
    def walk(step):
        pl = [P[i0]]; i = i0
        while i != i1:
            i = (i + step) % n; pl.append(P[i])
        return pl
    pf = walk(1); pb = walk(-1)
    pl = pf if pf[1][0] * side > 0 else pb
    A_ = np.array(pl)
    seg = np.linalg.norm(np.diff(A_[:, [0, 2]], axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)]); tot = cum[-1]
    out = []
    for f in fracs:
        d = f * tot
        k = min(max(int(np.searchsorted(cum, d, side='right')) - 1, 0), len(seg) - 1)
        s_ = (d - cum[k]) / seg[k] if seg[k] > 0 else 0
        out.append(A_[k] + s_ * (A_[k + 1] - A_[k]))
    return np.array(out), tot

def ring_fracs():
    tr = parse_tracks()
    ring0 = np.array([[ev(cx, 0), 17.5, ev(cy, 0)] for cx, cy, cr in tr])
    seg = np.linalg.norm(np.diff(ring0[:, [0, 2]], axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)])
    return cum / cum[-1], ring0

if __name__ == '__main__':
    V, F, _ = load(A + 's_bandOnly.poly')
    fr, ring0 = ring_fracs()
    for h in (17.6, 18.0, 19.0, 20.0, 20.3, 20.6):
        L = band_loops(V, F, h)
        big = max(L, key=len)
        print('h', h, 'loops', [len(l) for l in L])
        r = arc_sample(big, fr)
        if r is None: continue
        s, tot = r
        print('  arc', round(tot, 3), 'x max', round(s[:, 0].max(), 3), 'z', round(s[:, 2].min(), 3), round(s[:, 2].max(), 3))
        if h == 17.6:
            d = np.abs(s[:, [0, 2]] - ring0[:, [0, 2]])
            print('  diff to ring0 (y17.5): max', d.max(), 'mean', d.mean())

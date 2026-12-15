import sys, math, json
import numpy as np
sys.path.insert(0, 'C:/src/zz-w273')
from fitlib import *
from slices import band_loops
from slices2 import arc_sample, ring_fracs

YTOP = 20.3
YBOT = 10.9
TOL = 0.015
NRINGS = 42

def tfor(y): return (YTOP - y) / (YTOP - YBOT)

def fit(ts, vals):
    vals = np.array(vals)
    if np.abs(vals - vals.mean()).max() <= TOL:
        return [round(float(vals.mean()), 4)], float(np.abs(vals - vals.mean()).max())
    best = None
    for n in range(4, 70):
        M = design(n, ts)
        c, *_ = np.linalg.lstsq(M, vals, rcond=None)
        err = float(np.abs(M @ c - vals).max())
        best = (n, c, err)
        if err <= TOL: break
    n, c, err = best
    c = [round(float(v), 4) for v in c]
    # re-evaluate with rounded coefficients
    M = design(n, ts)
    err = float(np.abs(M @ np.array(c) - vals).max())
    return c, err

def main():
    tr = parse_tracks()
    fr, ring0 = ring_fracs()
    V, F, _ = load(A + 's_bandOnly.poly')
    rows_t = []; rows_x = [[] for _ in tr]; rows_z = [[] for _ in tr]
    # old rings, exact
    for r in range(29):
        y = 17.5 - 6.6 * r / 28
        for k, (cx, cy, cr) in enumerate(tr):
            rows_x[k].append(ev(cx, r / 28)); rows_z[k].append(ev(cy, r / 28))
        rows_t.append(tfor(y))
    # slices of the band above
    hs = [17.6 + 0.1 * i for i in range(28)] + [YTOP]
    hs = sorted(set(round(h, 4) for h in hs if h <= YTOP + 1e-9))
    sl = {}
    for h in hs:
        L = band_loops(V, F, h)
        big = max(L, key=len)
        s, tot = arc_sample(big, fr)
        sl[h] = (s, big)
        for k in range(len(tr)):
            rows_x[k].append(float(s[k, 0])); rows_z[k].append(float(s[k, 2]))
        rows_t.append(tfor(h))
    ts = np.array(rows_t)
    out = []; worst = 0; ncoef = 0; hist = {}
    for k, (cx, cy, cr) in enumerate(tr):
        fx, ex = fit(ts, rows_x[k]); fz, ez = fit(ts, rows_z[k])
        if k in (0, len(tr) - 1): fx, ex = [0.0], 0.0
        worst = max(worst, ex, ez); ncoef += len(fx) + len(fz)
        hist[k] = (len(fx), len(fz), round(ex, 4), round(ez, 4))
        t = 'sweepTrack(x: [%s], y: [%s]' % (', '.join('%g' % v for v in fx), ', '.join('%g' % v for v in fz))
        if cr: t += ', crease: [%s]' % ', '.join('%g' % v for v in cr)
        out.append(t + ')')
    print('rows', len(ts), 'worst fit error', round(worst, 4), 'total coefs', ncoef)
    print('coef counts x:', sorted(set(v[0] for v in hist.values())), 'z:', sorted(set(v[1] for v in hist.values())))
    bad = [(k, v) for k, v in hist.items() if v[2] > TOL or v[3] > TOL]
    print('tracks over tolerance:', bad[:10])
    # corner points at the cut (YTOP): body side from the slice, face side from the fit
    s, big = sl[YTOP]
    P = np.array(big)
    on = [p for p in P if abs(p[0]) < 1e-5]
    back_b = max(on, key=lambda p: p[2]); front_b = min(on, key=lambda p: p[2])
    wide_b = P[np.argmax(P[:, 0])]
    # face ring 0 after the fit: evaluate fitted tracks at t=0
    parsed = []
    for t in out:
        import re
        m = re.match(r'sweepTrack\(x: \[([^\]]*)\], y: \[([^\]]*)\]', t)
        parsed.append(([float(v) for v in m.group(1).split(',')], [float(v) for v in m.group(2).split(',')]))
    r0 = np.array([[ev(a, 0.0), YTOP, ev(b, 0.0)] for a, b in parsed])
    back_f = r0[-1]; front_f = r0[0]; wide_f = r0[np.argmax(r0[:, 0])]
    info = dict(back_b=back_b.tolist(), front_b=front_b.tolist(), wide_b=wide_b.tolist(), back_f=back_f.tolist(), front_f=front_f.tolist(), wide_f=wide_f.tolist())
    print(json.dumps({k: [round(x, 3) for x in v] for k, v in info.items()}))
    # the new .ddd
    txt = open(DDD).read()
    i = txt.index('let faceHalf = sweepMesh'); j = txt.index('rings: 29, between: 0, uvByLength: false, caps: false);', i)
    j2 = j + len('rings: 29, between: 0, uvByLength: false, caps: false);')
    new = ('let faceHalf = sweepMesh(spine: [[0.0],\n           [%g, 10.9],\n           [0.0]],\n          up: (0.0, 0.0, 1.0), closedFrom: 1.0,\n          tracks: [' % YTOP
           + ',\n             '.join(out) + '],\n          rings: %d, between: 0, uvByLength: false, caps: false);' % NRINGS)
    txt = txt[:i] + new + txt[j2:]
    old_cut = 'bisect(bandOnly, point: (0, 17.6, -16), normal: (0, -1, 0), capped: false)'
    assert old_cut in txt
    txt = txt.replace(old_cut, 'bisect(bandOnly, point: (0, %g, -16), normal: (0, -1, 0), capped: false)' % YTOP)
    # bridge1 lines
    a = txt.index('let bridge1A = nearestBoundaryVertex'); b = txt.index('let bridge1 = bridgeLoopsMatched')
    lo, hi = YTOP - 0.03, YTOP + 0.03
    def nb(name, p, first, last):
        return ('      let %s = nearestBoundaryVertex(parts, point: (%.3f, %.3f, %.3f), first: %s, last: %s, yMin: %.3f, yMax: %.3f);\n'
                % (name, p[0], YTOP, p[2], first, last, lo, hi))
    lines = (nb('bridge1A', back_b, '0', 'nB') + nb('bridge1B', back_f, 'nB', 'nB + nR')
             + nb('bridge1m0a', wide_b, '0', 'nB') + nb('bridge1m0b', wide_f, 'nB', 'nB + nR')
             + nb('bridge1m1a', front_b, '0', 'nB') + nb('bridge1m1b', front_f, 'nB', 'nB + nR')
             + nb('bridge1m2a', [-wide_b[0], 0, wide_b[2]], '0', 'nB') + nb('bridge1m2b', [-wide_f[0], 0, wide_f[2]], 'nB', 'nB + nR'))
    a0 = txt.rfind('\n', 0, a) + 1
    txt = txt[:a0] + lines + '      ' + txt[b:]
    open('C:/src/zz-w273/knight8hC.ddd', 'w').write(txt)
    print('wrote knight8hC.ddd')

main()

# Measures tests/bittable.out against mpmath (200 bits): each routine's largest error in ulps and the share not
# correctly rounded. Reads the table the Cone test records; needs mpmath (pip install mpmath).
#   python check_ulp.py [tests/bittable.out]
import struct, sys, math
import mpmath
mpmath.mp.prec = 200

def f(b): return struct.unpack('<d', struct.pack('<Q', b))[0]
def bits(x): return struct.unpack('<Q', struct.pack('<d', x))[0]

MAXD = mpmath.mpf(2) ** 1024 - mpmath.mpf(2) ** 970   # the rounding limit to infinity

def ulp_of(e):
    # spacing of doubles around the exact value e (mp)
    if e == 0: return mpmath.mpf(2) ** -1074
    ex = int(mpmath.floor(mpmath.log(abs(e), 2)))
    ex = max(ex, -1022)
    return mpmath.mpf(2) ** (ex - 52)

def exact(name, a):
    if name == 'exp':
        return mpmath.exp(a[0])
    if name == 'ln':
        return mpmath.log(a[0])
    if name == 'sin':
        return mpmath.sin(a[0])
    if name == 'cos':
        return mpmath.cos(a[0])
    if name == 'atan2':
        return mpmath.atan2(a[0], a[1])
    if name == 'pow':
        return mpmath.power(a[0], a[1])

def special(name, a, r):
    """IEEE-defined special cases: returns None when mpmath's answer applies, else (ok, why)."""
    x = a[0]; y = a[1] if len(a) > 1 else None
    if name == 'atan2': y, x = a[0], a[1]      # atan2(y, x)
    if any(v != v for v in a):
        if name == 'pow' and ((name == 'pow' and y == 0) or x == 1): return (r == 1.0, 'nan')
        return (r != r, 'nan in')
    if name in ('sin', 'cos') and abs(x) == math.inf: return (r != r, 'inf')
    if name == 'exp' and x == math.inf: return (r == math.inf, '')
    if name == 'exp' and x == -math.inf: return (r == 0.0, '')
    if name == 'ln':
        if x == 0: return (r == -math.inf, '')
        if x < 0: return (r != r, '')
        if x == math.inf: return (r == math.inf, '')
    if name == 'atan2':
        if x == 0 or y == 0 or abs(x) == math.inf or abs(y) == math.inf:
            # the C99 table, computed here by the other route of its definition
            return (r == math.atan2(y, x), 'C99 table')
    if name == 'pow':
        if y == 0 or x == 1: return (r == 1.0, '')
        if x < 0 and abs(x) != math.inf and abs(y) != math.inf and y != math.floor(y): return (r != r, 'domain')
        if x == 0 or abs(x) == math.inf or abs(y) == math.inf:
            return (r == math.pow(x, y) if not (x == 0 and y < 0) else abs(r) == math.inf, 'C99 table')
    return None

def main():
    path = sys.argv[1] if len(sys.argv) > 1 else 'tests/bittable.out'
    stats = {}
    for line in open(path):
        p = line.split()
        name = p[0]
        a = [f(int(h, 16)) for h in p[1:-1]]
        r = f(int(p[-1], 16))
        s = stats.setdefault(name, dict(n=0, worst=0.0, notcr=0, special=0, bad=[], worstarg=None))
        s['n'] += 1
        sp = special(name, a, r)
        if sp is not None:
            s['special'] += 1
            if not sp[0]: s['bad'].append((a, r, sp[1]))
            continue
        e = exact(name, [mpmath.mpf(v) for v in a])
        if isinstance(e, mpmath.mpc):
            s['bad'].append((a, r, 'complex')); continue
        if abs(e) >= MAXD:
            if r != math.copysign(math.inf, float(e)): s['bad'].append((a, r, 'overflow'))
            continue
        if r != r or abs(r) == math.inf:
            s['bad'].append((a, r, 'nan/inf for a finite result')); continue
        u = ulp_of(e)
        err = float(abs(mpmath.mpf(r) - e) / u)
        if err > s['worst']: s['worst'] = err; s['worstarg'] = a
        # correctly rounded: within half a ulp of e (ties aside)
        if err > 0.5000001: s['notcr'] += 1
    ok = True
    print('%-6s %6s %8s %9s %9s %s' % ('func', 'calls', 'special', 'max ulp', 'not-CR', 'worst argument'))
    for name, s in stats.items():
        print('%-6s %6d %8d %9.4f %8.2f%% %s' % (name, s['n'], s['special'], s['worst'], 100.0 * s['notcr'] / max(1, s['n'] - s['special']),
                                                  [hex(bits(v)) for v in s['worstarg']] if s['worstarg'] else ''))
        for b in s['bad'][:5]:
            print('   WRONG', name, [hex(bits(v)) for v in b[0]], hex(bits(b[1])), b[2]); ok = False
        if s['worst'] >= 1.0: print('   ERROR over 1 ulp'); ok = False
    sys.exit(0 if ok else 1)

main()

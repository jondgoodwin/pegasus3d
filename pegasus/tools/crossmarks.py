#!/usr/bin/env python
# Reads the output of pegasus runs made with PEGASUS_MARKS=1 that cross a portal (--cross-at, no proximity, nothing prepared) and
# prints, for each phase of the crossing, the median and the range over the runs, in ms from the step that sensed the mouth.
# Usage:  python crossmarks.py FILE...   (one pegasus output per file)      (W157)
import re, sys, statistics

MARK = re.compile(r'^mark (\d+) (\d+) (.*)$')
FIRST = re.compile(r'first frame drawn from zone \d+: (\d+) us after the mouth')

def phases(text):
    marks = []
    first = None
    for line in text.splitlines():
        m = MARK.match(line.strip())
        if m:
            marks.append((int(m.group(1)), int(m.group(2)), m.group(3)))
        f = FIRST.search(line)
        if f:
            first = int(f.group(1)) / 1000.0
    t0 = None
    for ns, d, what in marks:
        if what.startswith('the mouth is sensed'):
            t0 = ns          # the mark's own time: when Player took the step, a little after Sim sensed it
            sensed = d
    if t0 is None or first is None:
        return None
    b = [(ns, d, w) for ns, d, w in marks if ns >= t0]   # zone B's marks: A's all came before the mouth
    def ms(ns): return (ns - sensed) / 1e6
    def at(what, which=0, key=None):
        xs = [ns for ns, d, w in b if w.startswith(what)]
        return ms(xs[which]) if len(xs) > which else None
    def last(what):
        xs = [ns for ns, d, w in b if w.startswith(what)]
        return ms(xs[-1]) if xs else None
    r = {}
    r['Player enter (mouth to Player)'] = ms(t0)
    r['zone start ends (loader+sim made, world asked for)'] = at('zone start ends')
    r['world file fetch begins'] = at('world file fetch begins')
    r['world file fetch ends (TLS, GET)'] = at('world file fetch ends')
    r['workers open begin (first)'] = at('worker open begins')
    r['world image read ends, sent to Sim'] = at('world image read ends')
    r['Sim has the world image'] = at('Sim has the world image')
    r['workers open end (last)'] = last('worker open ends')
    r['first mesh cache read begins'] = at('mesh cache read begins')
    r['last mesh cache read ends'] = last('mesh cache read ends')
    r['first mesh build begins'] = at('mesh build begins')
    r['last mesh build ends'] = last('mesh build ends')
    r['last mesh sent to Render'] = last('mesh sent to Render')
    r['ready (near builds delivered)'] = at('the builds near the arrival')
    r['Player told ready'] = at('Player is told the zone is ready')
    r['Player sends welcome'] = at('Player sends welcome')
    r['Sim B receives welcome'] = at('Sim receives welcome')
    r['Sim B admits'] = at('Sim admits')
    r['Player told admitted'] = at('Player is told the far zone admitted')
    r['Player inhabits, Render told'] = at('Player inhabits')
    r['first frame of B'] = first
    # total time spent in cache reads (sum over reads, which overlap across workers)
    reads = [ns for ns, d, w in b if w.startswith('mesh cache read begins')]
    ends = [ns for ns, d, w in b if w.startswith('mesh cache read ends')]
    r['cache reads, count'] = float(len(ends))
    # the Loader's own cache bookkeeping (a touch of a hit, a store of a build): the Loader is one actor, so begin and end pair in order
    bb = [ns for ns, d, w in b if w.startswith('cache bookkeeping (touch')]
    be = [ns for ns, d, w in b if w.startswith('cache bookkeeping ends')]
    if bb and len(bb) == len(be):
        r['Loader cache bookkeeping, sum (ms)'] = sum(e - s for s, e in zip(bb, be)) / 1e6
        r['Loader cache bookkeeping, longest one (ms)'] = max(e - s for s, e in zip(bb, be)) / 1e6
    # pair by order within a worker is not known; the sum of the gaps is shown by the first/last lines instead
    return r

def main(files):
    runs = []
    for f in files:
        p = phases(open(f, encoding='utf-8', errors='replace').read())
        if p: runs.append(p)
    print('runs read: %d of %d' % (len(runs), len(files)))
    if not runs: return
    for k in runs[0]:
        v = [r[k] for r in runs if r.get(k) is not None]
        if not v: print('%-52s -' % k); continue
        print('%-52s %8.1f  (%.1f..%.1f)' % (k, statistics.median(v), min(v), max(v)))

if __name__ == '__main__':
    main(sys.argv[1:])

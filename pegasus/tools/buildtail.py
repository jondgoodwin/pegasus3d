#!/usr/bin/env python
# For runs made with PEGASUS_MARKS=1 on a cold cache: the time from the end of the last mesh build to the last mesh sent to Render
# (the Loader's tail, W164), per file and the median and range; also the span of the whole build burst (first build begins to the last
# mesh sent) and, when the Writer's marks are there, when its last store ended after the last mesh was sent.
# Usage:  python buildtail.py FILE...   (one pegasus output per file)
import re, sys, statistics

MARK = re.compile(r'^mark (\d+) (\d+) (.*)$')

def one(text):
    ev = {}
    for line in text.splitlines():
        m = MARK.match(line.strip())
        if not m:
            continue
        ns, what = int(m.group(1)), m.group(3)
        for key, start in (('build_begin', 'mesh build begins'), ('build_end', 'mesh build ends'),
                           ('sent', 'mesh sent to Render for upload'), ('store_end', 'cache store ends (the Writer)')):
            if what.startswith(start):
                ev.setdefault(key, []).append(ns)
    if 'build_end' not in ev or 'sent' not in ev:
        return None
    r = {'n': len(ev['build_end']),
         'tail': (max(ev['sent']) - max(ev['build_end'])) / 1e6,
         'span': (max(ev['sent']) - min(ev['build_begin'])) / 1e6}
    if 'store_end' in ev:
        r['store_after_sent'] = (max(ev['store_end']) - max(ev['sent'])) / 1e6
    return r

def stat(xs):
    xs = sorted(xs)
    return '%.2f (%.2f..%.2f)' % (statistics.median(xs), xs[0], xs[-1])

rows = []
for f in sys.argv[1:]:
    r = one(open(f, encoding='utf-8', errors='replace').read())
    if r:
        rows.append(r)
        print('%s: builds %d, last build end -> last mesh sent %.2f ms, first build -> last sent %.2f ms%s' % (
            f, r['n'], r['tail'], r['span'], (', last store ends %.2f ms after last sent' % r['store_after_sent']) if 'store_after_sent' in r else ''))
    else:
        print('%s: no builds' % f)
if rows:
    print('runs %d, builds per run %s' % (len(rows), sorted(set(r['n'] for r in rows))))
    print('last build end -> last mesh sent, ms: ' + stat([r['tail'] for r in rows]))
    print('first build begins -> last mesh sent, ms: ' + stat([r['span'] for r in rows]))
    if all('store_after_sent' in r for r in rows):
        print('last store ends after last mesh sent, ms: ' + stat([r['store_after_sent'] for r in rows]))

#!/usr/bin/env python
# Reads pegasus outputs made with PEGASUS_MARKS=1 (tools\stress-test.ps1 -Keep DIR) and prints, per block of an arrival, the
# median over the runs, in ms from the world's opening: where the time goes (W182).
# Blocks: fetch (opened to the whole text in), parse (text in to parts declared and Sim holding the world image), build (first
# mesh build begins to the last ends; and the sum of the builds' own times, which is the work across the workers), upload
# (the first mesh sent to Render to the last; Render's uploads follow), draw (last mesh sent to every part drawn), and Sim start.
# Usage:  python stressmarks.py FILE...
import re, sys, statistics

MARK = re.compile(r'^mark (\d+) (\d+) (.*)$')
LINE = re.compile(r'arrival: (opened|first part drawn|ten parts drawn|all parts drawn) at (\d+) ns')
NEAR = re.compile(r'parts within 10 m of the arrival drawn at (\d+) ns')


def one(text):
    marks = []
    t = {}
    for line in text.splitlines():
        line = line.strip()
        m = MARK.match(line)
        if m:
            marks.append((int(m.group(1)), int(m.group(2)), m.group(3)))
            continue
        m = LINE.search(line)
        if m:
            t[m.group(1)] = int(m.group(2))
        m = NEAR.search(line)
        if m:
            t['near'] = int(m.group(1))
    if 'opened' not in t:
        return None
    t0 = t['opened']
    def ms(ns): return (ns - t0) / 1e6
    def first(what):
        xs = [ns for ns, d, w in marks if w.startswith(what)]
        return ms(xs[0]) if xs else None
    def last(what):
        xs = [ns for ns, d, w in marks if w.startswith(what)]
        return ms(xs[-1]) if xs else None
    r = {}
    r['manifest fetch ends'] = first('manifest fetch ends')
    r['last file fetch ends'] = last('file fetch ends')
    r['world text whole'] = first('world text whole')
    r['world image read ends, sent to Sim'] = first('world image read ends')
    r['Sim has the world image'] = first('Sim has the world image')
    r['first worker open begins'] = first('worker open begins')
    r['last worker open ends'] = last('worker open ends')
    r['first mesh cache read begins'] = first('mesh cache read begins')
    r['first mesh build begins'] = first('mesh build begins')
    r['last mesh build ends'] = last('mesh build ends')
    r['first mesh sent to Render'] = first('mesh sent to Render')
    r['last mesh sent to Render'] = last('mesh sent to Render')
    r['near builds delivered (ready)'] = first('the builds near the arrival')
    r['Sim admits'] = first('Sim admits')
    r['first part drawn'] = ms(t['first part drawn']) if 'first part drawn' in t else None
    r['parts within 10 m drawn'] = ms(t['near']) if 'near' in t else None
    r['all parts drawn'] = ms(t['all parts drawn']) if 'all parts drawn' in t else None
    # the work: the builds' own times summed over the workers (slot is the mark's detail; begins and ends pair by slot)
    begins = {}
    total = 0.0
    n = 0
    for ns, d, w in marks:
        if w.startswith('mesh build begins'):
            begins[d] = ns
        elif w.startswith('mesh build ends') and d in begins:
            total += (ns - begins.pop(d)) / 1e6
            n += 1
    r['builds: sum of their own times (ms of work)'] = total if n else None
    r['builds: count'] = float(n)
    return r


def main():
    rows = []
    for p in sys.argv[1:]:
        r = one(open(p, encoding='utf-8', errors='replace').read())
        if r:
            rows.append(r)
    print('%d runs' % len(rows))
    for k in rows[0]:
        xs = [r[k] for r in rows if r.get(k) is not None]
        if xs:
            print('%-48s median %9.1f  (%.1f .. %.1f)' % (k, statistics.median(xs), min(xs), max(xs)))


main()

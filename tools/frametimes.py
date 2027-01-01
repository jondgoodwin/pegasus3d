"""Where pictures' time went, from the times lines Pegasus writes every 90 pictures (pegasus/src/frametimes.cone).

    python tools/frametimes.py LOG

LOG is a headset's pegasus-xr.log, or a window's captured output (PEGASUS_FRAME_TIMES). Prints the lines by minute from
the file's first stamped line, then by place (the zone and the feet rounded to 5 m). Each group gives its lines, the
median of their median picture times, the periods missed, and the stages by cost, largest first (a stage's cost is the
median of the lines' medians), the processor's and the card's apart. Other lines are ignored; with no times line it says
so and exits 1.
"""
import re
import statistics
import sys

STAMP = re.compile(r'^(?:render: )?(\d+\.\d+) ')
TIMES = re.compile(
    r'(\d+\.\d+) frame \d+: times over \d+ pictures, ms median/longest: picture ([\d.]+)/[\d.]+; '
    r'missed (\d+) periods of [\d.]+ ms; cpu: (.*?); card: (.*?); busy: .*?; '
    r'at zone (\d+) feet \((-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\)')


def stages(text):
    """'name median/longest, ...' as {name: median}; a median never read back ('-') is left out."""
    out = {}
    for part in text.split(', '):
        name, pair = part.rsplit(' ', 1)
        median = pair.split('/')[0]
        if median != '-':
            out[name] = float(median)
    return out


def read(path):
    first = None
    lines = []
    with open(path, encoding='utf-8-sig', errors='replace') as log:
        for text in log:
            stamp = STAMP.match(text)
            if stamp and first is None:
                first = float(stamp[1])
            found = TIMES.search(text)
            if not found:
                continue
            at = float(found[1])
            feet = tuple(5 * round(float(found[i]) / 5) for i in (7, 8, 9))
            lines.append({
                'minute': int((at - (at if first is None else first)) // 60),
                'place': (int(found[6]),) + feet,
                'picture': float(found[2]),
                'missed': int(found[3]),
                'cpu': stages(found[4]),
                'card': stages(found[5]),
            })
    return lines


def costs(group, kind):
    names = []
    for line in group:
        names += [n for n in line[kind] if n not in names]
    found = [(statistics.median(line[kind][n] for line in group if n in line[kind]), n) for n in names]
    found.sort(key=lambda c: -c[0])
    return ', '.join('%s %.1f' % (name, cost) for cost, name in found) or 'none read back'


def table(title, lines, key, label):
    groups = {}
    for line in lines:
        groups.setdefault(line[key], []).append(line)
    print(title)
    for name in sorted(groups):
        group = groups[name]
        print('%s: %d lines, median picture %.1f ms, %d periods missed' % (
            label(name), len(group), statistics.median(l['picture'] for l in group), sum(l['missed'] for l in group)))
        print('    processor (ms): ' + costs(group, 'cpu'))
        print('    card (ms):      ' + costs(group, 'card'))


def main():
    if len(sys.argv) != 2:
        print('usage: python tools/frametimes.py LOG')
        return 2
    lines = read(sys.argv[1])
    if not lines:
        print('%s: no times line' % sys.argv[1])
        return 1
    table('BY MINUTE', lines, 'minute', lambda m: 'minute %d' % m)
    print()
    table('BY PLACE', lines, 'place', lambda p: 'zone %d at (%d, %d, %d)' % p)
    return 0


if __name__ == '__main__':
    sys.exit(main())

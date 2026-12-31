#!/usr/bin/env python3
"""W466: pamela-night.ddd is pamela.ddd with a moonlight sun and a camera opened less (ConeScript has no file import, so the
night world is this copy, made by script: edit pamela.ddd, then run this).
usage: make-pamela-night.py            writes pegasus/worlds/pamela-night.ddd
       make-pamela-night.py --check    exits 1 if the committed night file is not what this makes from pamela.ddd"""
import pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / 'worlds'
# (pamela.ddd is in the form of Guide 1: `light`, `material` and `arrival` words, each line ending `;` or `{`)
SUN = '  light sun: sunLight(direction: (0.4, 1, 0.3), color: color(1, 0.96, 0.9), lux: 40000 lux, castsShadow: true);'
MOON = '  light sun: sunLight(direction: (0.35, 0.55, 0.25), color: color(0.55, 0.65, 1), lux: 0.6 lux, castsShadow: true);   // the moon: low, cool, dim'
START = 'waypoint start, at: (-8, 0, 3.3), facing: (0, 0, -1);'
# What gives off light at night: the material line, the colour it glows and how strongly (nits). By day they stay plain.
GLOWS = [
    ('glow', 'srgb(255, 200, 112)', 120),
    ('orbWarm', 'srgb(255, 214, 140)', 8),
    ('orbCyan', 'srgb(150, 236, 255)', 8),
    ('orbLilac', 'srgb(214, 180, 255)', 8),
    ('fairy', 'srgb(255, 232, 170)', 150),
]
# The orbs' glow is a deeper shade of their colour than their surface: the tone mapping pales a bright light, so a pastel glow
# comes out nearly white
ORB_GLOW = {'orbWarm': 'srgb(255, 176, 60)', 'orbCyan': 'srgb(40, 214, 255)', 'orbLilac': 'srgb(176, 110, 255)'}
LAMP_DIVISOR = 8
ORB_DIVISOR = 0.8
ORB_BASE = 1.0
ORB_LAT = 12
ORB_LON = 20

def make():
    s = (HERE / 'pamela.ddd').read_text()
    if SUN not in s or START not in s: raise SystemExit('pamela.ddd: the sun or start line is not as expected')
    s = s.replace(SUN, MOON, 1)
    for name, c, nits in GLOWS:
        old = f'    material {name}: matte({c});'
        if old not in s: raise SystemExit(f'pamela.ddd: the {name} material is not as expected')
        base = c
        if name.startswith('orb'):
            # an orb's own surface is dark: the sky's light on a bright surface would wash out the colour its glow gives it
            rgb = [round(int(x) * ORB_BASE) for x in re.findall(r'\d+', c)]
            base = 'srgb(%d, %d, %d)' % tuple(rgb)
        g = ORB_GLOW.get(name, c)
        s = s.replace(old, f'    material {name}: [matte({base}), glowing(color: {g}, strength: {nits} nits)];', 1)
    # The night's exposure is set about 480 times more open than the day's, so every lamp is that much dimmer in the world's
    # units: its candela is divided by LAMP_DIVISOR (a porch light's 400 become 50)
    # (the orbs' lights are the garden's own light, so they keep ORB_DIVISOR of theirs: pools on the path and hedges round each orb)
    def dim(line):
        d = ORB_DIVISOR if re.match(r'\s+light orb\d+Light:', line) else LAMP_DIVISOR
        return re.sub(r'intensity: (\d+) candela', lambda m: 'intensity: %d candela' % max(1, round(int(m.group(1)) / d)), line)
    s = '\n'.join(dim(l) for l in s.split('\n'))
    # Round orbs: the day's 5 by 8 facets show corners against a dark sky; the night's are finer (the day world stays as it is)
    s = re.sub(r'(part orb\d+: uvSphere\(.*?)latitudes: 5, longitudes: 8\)', r'\1latitudes: ORB_LAT, longitudes: ORB_LON)', s)
    s = s.replace('ORB_LAT', str(ORB_LAT)).replace('ORB_LON', str(ORB_LON))
    return '// pamela-night.ddd: made by pegasus/tools/make-pamela-night.py from pamela.ddd (do not edit by hand)\n' + s

if '--check' in sys.argv:
    want = make()
    have = (HERE / 'pamela-night.ddd').read_text() if (HERE / 'pamela-night.ddd').exists() else ''
    if want != have:
        print('pamela-night.ddd is not what make-pamela-night.py makes from pamela.ddd: run it'); sys.exit(1)
    print('pamela-night.ddd matches pamela.ddd'); sys.exit(0)
(HERE / 'pamela-night.ddd').write_text(make(), newline='\n')

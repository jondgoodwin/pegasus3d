#!/usr/bin/env python3
"""W542: lodge-hearth-evening.ddd is lodge-hearth.ddd with a moonlight sun, dimmed glows, a dark-blue glowing window and the fire's one
point light (ConeScript has no file import, so the evening world is this copy, made by script, as make-pamela-night.py does for pamela).
usage: make-lodge-hearth-evening.py            writes pegasus/worlds/lodge-hearth-evening.ddd
       make-lodge-hearth-evening.py --check    exits 1 if the committed evening file is not what this makes from lodge-hearth.ddd"""
import pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / 'worlds'
SUN = '  light sun: sunLight(direction: (0.35, 0.65, -0.55), color: color(1, 0.96, 0.9), lux: 40000 lux, castsShadow: true);'
MOON = '  light sun: sunLight(direction: (0.35, 0.55, 0.25), color: color(0.55, 0.65, 1), lux: 0.6 lux, castsShadow: true);   // the moon: low, cool, dim'
MARK = '  // @EVENING-LIGHTS (the evening copy puts the fire\'s one light here; by day there are no lamps)'
FIRE = ('  // the evening: the fire is the one real light; everything else only glows\n'
        '  light fireLight: pointLight(reach: 9 m, color: color(1, 0.62, 0.32), intensity: 400 candela, source: 0.1 m), at: (0, 0.85, 0.7);')
# (material line in the day file, its evening line): the flames glow far less in the evening's wide-open exposure; the window is a dusk blue
SWAPS = [
    ('    material flameOuter: [matte(srgb(255, 128, 36)), glowing(color: srgb(255, 112, 20), strength: 2000 nits)];',
     '    material flameOuter: [matte(srgb(255, 128, 36)), glowing(color: srgb(255, 112, 20), strength: 120 nits)];'),
    ('    material flameInner: [matte(srgb(255, 214, 90)), glowing(color: srgb(255, 190, 60), strength: 2400 nits)];',
     '    material flameInner: [matte(srgb(255, 214, 90)), glowing(color: srgb(255, 190, 60), strength: 150 nits)];'),
    ('    material ember: [matte(srgb(200, 60, 16)), glowing(color: srgb(255, 70, 12), strength: 900 nits)];',
     '    material ember: [matte(srgb(200, 60, 16)), glowing(color: srgb(255, 70, 12), strength: 60 nits)];'),
    ('    material glass: [matte(srgb(200, 232, 240)), translucent(covers: 0.12)];',
     '    material glass: [matte(srgb(24, 34, 60)), glowing(color: srgb(40, 60, 120), strength: 20 nits), translucent(covers: 0.12)];'),
]

def make():
    s = (HERE / 'lodge-hearth.ddd').read_text(encoding='utf-8')
    for old, new in [(SUN, MOON), (MARK, FIRE)] + SWAPS:
        if old not in s: raise SystemExit('lodge-hearth.ddd: this line is not as expected: ' + old.strip()[:70])
        s = s.replace(old, new, 1)
    return '// lodge-hearth-evening.ddd: made by pegasus/tools/make-lodge-hearth-evening.py from lodge-hearth.ddd (do not edit by hand)\n' + s

if '--check' in sys.argv:
    want = make()
    f = HERE / 'lodge-hearth-evening.ddd'
    have = f.read_text(encoding='utf-8') if f.exists() else ''
    if want != have:
        print('lodge-hearth-evening.ddd is not what make-lodge-hearth-evening.py makes from lodge-hearth.ddd: run it'); sys.exit(1)
    print('lodge-hearth-evening.ddd matches lodge-hearth.ddd'); sys.exit(0)
(HERE / 'lodge-hearth-evening.ddd').write_text(make(), encoding='utf-8', newline='\n')

#!/usr/bin/env python3
"""W573: lodge-evening.ddd is lodge.ddd at dusk (ConeScript has no file import, so the evening world is this copy, made by
script: edit lodge.ddd, then run this), the way make-pamela-night.py makes pamela-night.ddd.
The dusk sun is low and blue and dim; the things that give light by day only look warm (lamp shades, pendants, lanterns,
the window glass, the flames) glow; and ONE real light stands in each room where the eye should go (W494 trial room: more
lamps flood a room and cost about 1.2 ms each): the great room's fire, one over the kitchen island, a bedside lamp in each
bedroom, and the fire pit outside.
usage: make-lodge-evening.py            writes pegasus/worlds/lodge-evening.ddd
       make-lodge-evening.py --check    exits 1 if the committed evening file is not what this makes from lodge.ddd"""
import pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / 'worlds'
SUN = '  light sun: sunLight(direction: (-0.4, 0.8, 0.45), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);'
DUSK = '  light sun: sunLight(direction: (-0.55, 0.12, 0.8), color: color(0.45, 0.55, 1), lux: 0.9 lux, castsShadow: true);   // dusk: the sun just below the western ridge, low, cool, dim'
MARK = '    // @lights\n'
# What gives off light at dusk: the material, its surface and the colour and strength (nits) it glows. By day they stay plain.
WINDOW_NITS = 12
GLOWS = [
    ('windowGlow', 'matte(srgb(70, 54, 40))', 'srgb(255, 176, 88)', WINDOW_NITS),
    ('lampGlow', 'matte(srgb(255, 214, 140))', 'srgb(255, 200, 112)', 120),
    ('lanternGlow', 'matte(srgb(255, 214, 140))', 'srgb(255, 200, 112)', 120),
    ('fireGlow', 'matte(srgb(255, 150, 60))', 'srgb(255, 140, 50)', 200),
    ('flameOuter', 'matte(srgb(255, 128, 36))', 'srgb(255, 120, 30)', 300),
    ('flameInner', 'matte(srgb(255, 214, 90))', 'srgb(255, 210, 90)', 400),
    ('ember', 'matte(srgb(200, 60, 16))', 'srgb(255, 70, 16)', 150),
]
# The window glass is one material by day; at dusk its panes are lit from inside: the glass material becomes the glowing one
GLASS = '    material glass: [matte(srgb(200, 232, 240)), translucent(covers: 0.1)];'
GLASS_DUSK = '    material glass: [matte(srgb(70, 54, 40)), glowing(color: srgb(255, 176, 88), strength: %d nits), translucent(covers: 0.1)];' % WINDOW_NITS
# The one real light of each room: where the eye should go. Plan coordinates (lx, lz map them), height up from the ground floor.
LIGHTS = '''    // the evening's real lights, one to a room: the great room's fire, over the kitchen island, a lamp by each bed, the fire pit
    light fireLight: pointLight(reach: 9 m, color: color(1, 0.55, 0.25), intensity: 260 candela, source: 0.15 m), at: (lx(1.4), 0.9, lz(5));
    light islandLight: pointLight(reach: 6 m, color: color(1, 0.8, 0.5), intensity: 170 candela, source: 0.08 m), at: (lx(13.6), 1.9, lz(2.95));
    light mainBedLamp: pointLight(reach: 5 m, color: color(1, 0.78, 0.48), intensity: 130 candela, source: 0.06 m), at: (lx(10.72), 3.9, lz(2.22));
    light guestBedLamp: pointLight(reach: 5 m, color: color(1, 0.78, 0.48), intensity: 130 candela, source: 0.06 m), at: (lx(13.28), 3.9, lz(6.52));
    light firePitLight: pointLight(reach: 10 m, color: color(1, 0.55, 0.25), intensity: 240 candela, source: 0.15 m), at: (lx(24), 0.3, lz(19));
'''

def make():
    s = (HERE / 'lodge.ddd').read_text()
    for need in (SUN, GLASS, MARK):
        if need not in s: raise SystemExit('lodge.ddd: a line this script changes is not as expected: ' + need.strip()[:60])
    s = s.replace(SUN, DUSK, 1).replace(GLASS, GLASS_DUSK, 1).replace(MARK, LIGHTS, 1)
    for name, base, g, nits in GLOWS:
        old = f'    material {name}: {base};'
        if name == 'windowGlow': old = '    material windowGlow: [matte(srgb(200, 232, 240)), translucent(covers: 0.1)];'
        if old not in s: raise SystemExit(f'lodge.ddd: the {name} material is not as expected')
        s = s.replace(old, f'    material {name}: [{base}, glowing(color: {g}, strength: {nits} nits)];', 1)
    return '// lodge-evening.ddd: made by pegasus/tools/make-lodge-evening.py from lodge.ddd (do not edit by hand)\n' + s

if '--check' in sys.argv:
    want = make()
    have = (HERE / 'lodge-evening.ddd').read_text() if (HERE / 'lodge-evening.ddd').exists() else ''
    if want != have:
        print('lodge-evening.ddd is not what make-lodge-evening.py makes from lodge.ddd: run it'); sys.exit(1)
    print('lodge-evening.ddd matches lodge.ddd'); sys.exit(0)
(HERE / 'lodge-evening.ddd').write_text(make(), newline='\n')

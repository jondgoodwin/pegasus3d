#!/usr/bin/env python3
"""W574: lighthouse-evening.ddd is lighthouse.ddd at dusk with each lamp lit (ConeScript has no file import, so the evening world is
this copy, made by script: edit lighthouse.ddd, then run this).
usage: make-lighthouse-evening.py            writes pegasus/worlds/lighthouse-evening.ddd
       make-lighthouse-evening.py --check    exits 1 if the committed evening file is not what this makes from lighthouse.ddd"""
import pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / 'worlds'
SUN = '  light sun: sunLight(direction: (-0.4, 0.8, 0.45), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);'
# dusk: the sun just above the sea, low, orange and weak
DUSK = '  light sun: sunLight(direction: (-0.4, 0.12, 0.45), color: color(1, 0.5, 0.35), lux: 1.5 lux, castsShadow: true);   // dusk: low, orange, weak'
LAMP_GLASS = '    material lampGlass: matte(srgb(255, 236, 190));'
LAMP_GLASS_LIT = '    material lampGlass: [matte(srgb(255, 236, 190)), glowing(color: srgb(255, 214, 140), strength: 400 nits)];'
# the panes of the lantern room glow as well, from the lamp behind them
PANE = '    material glassPane: [matte(srgb(160, 196, 204)), translucent(covers: 0.3)];'
PANE_LIT = '    material glassPane: [matte(srgb(160, 196, 204)), translucent(covers: 0.3), glowing(color: srgb(255, 200, 120), strength: 60 nits)];'
# one real light inside each lantern room: the marker line sits inside the lamp part, whose origin is the tower's foot; the lamp's height
# is the tower's h + 1.77 (see `lighthouse` in lighthouse.ddd): stone h 12, bands h 11 (the gallery floor, h + 0.12, plus 1.65). The candela is the day's units divided by the
# night's exposure, which is much more open (as make-pamela-night.py's LAMP_DIVISOR).
LAMPS = {'stone': 13.77, 'bands': 12.77}
CANDELA = 150
REACH = '40 m'
LIGHT = 'light lamp: pointLight(reach: %s, color: color(1, 0.8, 0.5), intensity: %d candela, source: 0.2 m), at: (0, %s, 0);'

def make():
    s = (HERE / 'lighthouse.ddd').read_text()
    if SUN not in s or LAMP_GLASS not in s: raise SystemExit('lighthouse.ddd: the sun or lampGlass line is not as expected')
    s = s.replace(SUN, DUSK, 1).replace(LAMP_GLASS, LAMP_GLASS_LIT, 1)
    if PANE not in s: raise SystemExit('lighthouse.ddd: the glassPane line is not as expected')
    s = s.replace(PANE, PANE_LIT, 1)
    for name, y in LAMPS.items():
        marker = '// @lamp-light ' + name
        if marker not in s: raise SystemExit('lighthouse.ddd: no marker ' + marker)
        s = s.replace(marker, LIGHT % (REACH, CANDELA, y), 1)
    return '// lighthouse-evening.ddd: made by pegasus/tools/make-lighthouse-evening.py from lighthouse.ddd (do not edit by hand)\n' + s

if '--check' in sys.argv:
    want = make()
    out = HERE / 'lighthouse-evening.ddd'
    have = out.read_text() if out.exists() else ''
    if want != have:
        print('lighthouse-evening.ddd is not what make-lighthouse-evening.py makes from lighthouse.ddd: run it'); sys.exit(1)
    print('lighthouse-evening.ddd matches lighthouse.ddd'); sys.exit(0)
(HERE / 'lighthouse-evening.ddd').write_text(make(), newline='\n')

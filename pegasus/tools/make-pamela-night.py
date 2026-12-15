#!/usr/bin/env python3
"""W466: pamela-night.ddd is pamela.ddd with a moonlight sun and a camera opened less (ConeScript has no file import, so the
night world is this copy, made by script: edit pamela.ddd, then run this).
usage: make-pamela-night.py            writes pegasus/worlds/pamela-night.ddd
       make-pamela-night.py --check    exits 1 if the committed night file is not what this makes from pamela.ddd"""
import pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent.parent / 'worlds'
SUN = '  part sun: sunLight(direction: (0.4, 1, 0.3), color: color(1, 0.96, 0.9), lux: 40000 lux, castsShadow: true)'
MOON = '  part sun: sunLight(direction: (0.35, 0.55, 0.25), color: color(0.55, 0.65, 1), lux: 0.6 lux, castsShadow: true)   // the moon: low, cool, dim'
START = 'part start, at: (-8, 0, 3.3), facing: (0, 0, -1)'
NIGHT_START = 'part start, at: (-8, 0, 3.3), facing: (0, 0, -1), camera: camera(lens: 35 mm, exposure: -2.5)'

def make():
    s = (HERE / 'pamela.ddd').read_text()
    if SUN not in s or START not in s: raise SystemExit('pamela.ddd: the sun or start line is not as expected')
    s = s.replace(SUN, MOON, 1).replace(START, NIGHT_START, 1)
    s = s.replace('intensity: 160 candela', 'intensity: 700 candela')           # the orbs' lights count for more in the dark
    return '// pamela-night.ddd: made by pegasus/tools/make-pamela-night.py from pamela.ddd (do not edit by hand)\n' + s

if '--check' in sys.argv:
    want = make()
    have = (HERE / 'pamela-night.ddd').read_text() if (HERE / 'pamela-night.ddd').exists() else ''
    if want != have:
        print('pamela-night.ddd is not what make-pamela-night.py makes from pamela.ddd: run it'); sys.exit(1)
    print('pamela-night.ddd matches pamela.ddd'); sys.exit(0)
(HERE / 'pamela-night.ddd').write_text(make(), newline='\n')

#!/usr/bin/env python3
"""Tests of convert-world.py: one small old-form world for each rule, and the whole thing run twice (a converted world is left
as it is). Run: python pegasus/tools/convert-world-test.py   (exit 0 when all pass)."""
import importlib.util
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('convert_world', HERE / 'convert-world.py')
cw = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cw)

failed = []


def check(name, got, want):
    if got != want:
        failed.append(name)
        print('FAIL %s\n--- got\n%s--- want\n%s' % (name, got, want))
    else:
        print('ok   ' + name)


def conv(text):
    return cw.convert(text, 'test.ddd')


OLD = '''part town
  part materials
    part red: plain(srgb(200, 0, 0))   // the roof
    part fire: [plain(srgb(255, 200, 100)), glowing(color: srgb(255, 200, 100), strength: 5 nits)]
  part sun: sunLight(direction: (0, 1, 0))
  part arrivals
    part start, at: (-8, 0, 3.3),
      facing: (0, 0, -1)
  part house, at: (2, 0, 3), material: materials.red
    part wall: box(x: -1 ..= 1, y: 0 ..= 2, z: -0.5 ..= 0.5), material: materials.red
    solid(self, derived)
  part flame: sphere(radius: 0.2), at: (1, 1, 1), material: materials.glow   // fire
'''

NEW = '''world town {
  folder materials {
    material red: matte(srgb(200, 0, 0));  // the roof
    material fire: [matte(srgb(255, 200, 100)), glowing(color: srgb(255, 200, 100), strength: 5 nits)];
  }
  light sun: sunLight(direction: (0, 1, 0));
  folder arrivals {
    arrival start, at: (-8, 0, 3.3),
      facing: (0, 0, -1);
  }
  part house, at: (2, 0, 3), material: materials.red {
    part wall: box(width: 2, height: 2, depth: 1), material: materials.red;
  }
  part flame: sphere(radius: 0.2), at: (1, 1, 1), material: materials.glow, solid: false;  // fire
}
'''


def test_whole_world():
    new, notes = conv(OLD)
    check('the whole small world', new, NEW)
    check('no notes', notes, [])
    again, _ = conv(new)
    check('a converted world is left as it is', again, new)


def test_rule_0():
    new, _ = conv('part w\n  part sea: islandSea()   // wide\n  part pond: water(size: 3)\n  part grass: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1), material: materials.sky\n')
    check('rule 0: solid: false after the settings, before the comment; grass left alone',
          new.split('\n')[1:3], ['  part sea: islandSea(), solid: false;  // wide', '  part pond: water(size: 3), solid: false;'])
    new2, _ = conv('part w\n  part materials\n    part fall: water(kind: fall)\n    part rock: plain(srgb(1, 1, 1))\n  part a: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1), material: materials.fall\n  part b: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1), material: materials.rock\n')
    check('rule 0: a material the world defines with water(...) is water; others are not',
          [('solid: false' in l) for l in new2.split('\n') if l.strip().startswith('part a') or l.strip().startswith('part b')], [True, False])
    check('rule 0: a part named grass is left alone', 'grass: box(width: 1, height: 1, depth: 1), material: materials.sky, at: (0.5, 0, 0.5);' in new, True)


def test_rule_4_box_arithmetic():
    new, _ = conv('part w\n  part b: box(x: -1.5 ..= 2, y: 1 ..= 4, z: 0 ..= 0.5), at: (1, 1, 1)\n')
    check('rule 4: the bottom centre is added to at', new.split('\n')[1],
          '  part b: box(width: 3.5, height: 3, depth: 0.5), at: (1.25, 2, 1.25);')
    new, notes = conv('part w\n  part b: box(x: 0 ..= n, y: 0 ..= 1, z: 0 ..= 1)\n')
    check('rule 4: a range that is not plain numbers stays old, with a note', (new.split('\n')[1], len(notes)),
          ('  part b: box(x: 0 ..= n, y: 0 ..= 1, z: 0 ..= 1);', 1))


def test_rule_4_card_keeps_box():
    new, notes = conv('part w\n  part c: box(x: -0.2 ..= 0.2, y: -0.1 ..= 0.1, z: 0 ..= 0.02), at: (0, 1, 0)\n'
                      '    portal(self, to: far, as: card, title: "Far")\n')
    check('rule 4: a portal card keeps its centred box, with a note', (new.split('\n')[1].startswith('  part c: box(x: -0.2 ..= 0.2, y: -0.1'), len(notes)),
          (True, 1))


def test_rule_5_solid():
    new, _ = conv('part w\n  part a: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1)\n    solid(self, derived)\n  part b\n    solid(self, hull)\n')
    check('rule 5: solid(self, derived) goes, other solid lines stay', new.count('solid(self'), 1)
    check('rule 5: the other solid line stays', 'solid(self, hull)' in new, True)


for t in (test_whole_world, test_rule_0, test_rule_4_box_arithmetic, test_rule_4_card_keeps_box, test_rule_5_solid):
    t()
if failed:
    print('%d failed: %s' % (len(failed), ', '.join(failed)))
    sys.exit(1)
print('all passed')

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
    new, notes = conv('part w\n  part b: box(x: 2 ..= 1, y: 0 ..= 1, z: 0 ..= 1)\n')
    check('rule 4: a backward range stays old, with a note', (new.split('\n')[1], len(notes)),
          ('  part b: box(x: 2 ..= 1, y: 0 ..= 1, z: 0 ..= 1);', 1))


def test_rule_4_card_converts():
    # real line: pegasus/worlds/cardsb.ddd:30 (cardHome); a card's box converts like any other, the middle of the face is the box's
    new, notes = conv('part w\n  part cardHome: box(x: -0.21 ..= 0.21, y: -0.15 ..= 0.15, z: -0.012 ..= 0.012), material: materials.frame, at: (0, 1.12, 2.5)\n'
                      '    portal(self, to: far, as: card, title: "Far")\n')
    check('rule 4: a portal card box converts, centred (cardsb.ddd:30)', (new.split('\n')[1], notes),
          ('  part cardHome: box(width: 0.42, height: 0.3, depth: 0.024), material: materials.frame, at: (0, 0.97, 2.5) {', []))


def test_rule_4_expressions():
    # real lines: pegasus/worlds/chess.ddd:125-127 (a square of the board, a bracketed if after it)
    new, notes = conv('part w\n  part sq[8 * rank + file]: box(x: 0.5 * file - 0.25 ..= 0.5 * file + 0.25, y: 0 ..= 0.08,\n'
                      '                                z: -0.5 * rank - 0.25 ..= -0.5 * rank + 0.25),\n'
                      '                            material: (if (file + rank) % 2 == 0 { materials.walnut } else { materials.maple })\n')
    check('rule 4: expression ranges become width/height/depth and at (chess.ddd:125); the bracketed if is unwrapped (rule 6)',
          (new.split('\n', 1)[1].rsplit('}\n', 1)[0], notes),
          ('  part sq[8 * rank + file]: box(width: 0.5, height: 0.08, depth: 0.5),\n'
           '                            material: if (file + rank) % 2 == 0 { materials.walnut } else { materials.maple }, at: (0.5 * file, 0, -0.5 * rank);\n', []))
    # real line: pegasus/worlds/pamela.ddd:290 (ridge)
    new, _ = conv('part w\n  part ridge: box(x: -0.12 ..= 0.12, y: 2.3 + 2.7 ..= 2.3 + 2.82, z: -3.3 ..= 3.3), material: materials.straw\n')
    check('rule 4: constants are folded exactly (pamela.ddd:290)', new.split('\n')[1],
          '  part ridge: box(width: 0.24, height: 0.12, depth: 6.6), material: materials.straw, at: (0, 5, 0);')
    new, _ = conv('part w\n  part r: box(x: 0 ..= n, y: 0 ..= 1, z: 0 ..= 1)\n')
    check('rule 4: a range with a variable bound is converted as an expression', new.split('\n')[1],
          '  part r: box(width: n, height: 1, depth: 1), at: (n / 2, 0, 0.5);')


def test_rule_4_rotation():
    # real lines: guidebrowser/worlds/home.ddd:7-8 (block, turned about its own vertical axis)
    new, notes = conv('part w\n  part block: box(x: -0.3 ..= 0.3, y: 0.4 ..= 1, z: -0.3 ..= 0.3), material: materials.slate,\n'
                      '              at: (0, 0, 0), rotation: rotation(30 deg)\n')
    check('rule 4: a centre on the rotation axis is not moved by it (home.ddd:7)', (new.split('\n', 1)[1].rsplit('}\n', 1)[0], notes),
          ('  part block: box(width: 0.6, height: 0.6, depth: 0.6), material: materials.slate,\n'
           '              at: (0, 0.4, 0), rotation: rotation(30 deg);\n', []))
    new, notes = conv('part w\n  part b: box(x: 1 ..= 2, y: 0 ..= 1, z: 0 ..= 1), rotation: rotation(30 deg)\n')
    check('rule 4: a rotation that would move the centre inexactly leaves the box old, with a note',
          (new.split('\n')[1].startswith('  part b: box(x: 1 ..= 2'), len(notes)), (True, 1))


def test_idempotent_over_all_worlds():
    import subprocess
    root = HERE.parent.parent
    files = subprocess.run(['git', 'ls-files', '*.ddd'], cwd=root, capture_output=True, text=True, check=True).stdout.split()
    bad = []
    for f in files:
        once, _ = cw.convert((root / f).read_text(encoding='utf-8'), f)
        twice, _ = cw.convert(once, f)
        if once != twice:
            bad.append(f)
    check('converting twice changes nothing, over %d tracked .ddd files' % len(files), bad, [])


def test_rule_5_solid():
    new, _ = conv('part w\n  part a: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1)\n    solid(self, derived)\n  part b\n    solid(self, hull)\n')
    check('rule 5: solid(self, derived) goes, other solid lines stay', new.count('solid(self'), 1)
    check('rule 5: the other solid line stays', 'solid(self, hull)' in new, True)


for t in (test_whole_world, test_rule_0, test_rule_4_box_arithmetic, test_rule_4_card_converts, test_rule_4_expressions, test_rule_4_rotation, test_rule_5_solid,
          test_idempotent_over_all_worlds):
    t()
if failed:
    print('%d failed: %s' % (len(failed), ', '.join(failed)))
    sys.exit(1)
print('all passed')

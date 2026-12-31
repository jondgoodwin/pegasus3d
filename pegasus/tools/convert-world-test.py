#!/usr/bin/env python3
"""Tests of convert-world.py: one small old-form world for each rule, and the whole thing run twice (a converted world is left
as it is), without and with --guide2. Run: python pegasus/tools/convert-world-test.py   (exit 0 when all pass)."""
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
  waypoint start, at: (-8, 0, 3.3),
    facing: (0, 0, -1);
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
    # real line: pegasus/tools/fixtures/cardsb.ddd:30 (cardHome); a card's box converts like any other, the middle of the face is the box's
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
    # a rotation that would move the centre inexactly: wrapped in move (rule 9), the part keeps its own rotation
    new, notes = conv('part w\n  part b: box(x: 1 ..= 2, y: 0 ..= 1, z: 0 ..= 1), rotation: rotation(30 deg)\n')
    check('rule 9: an inexact rotation wraps the box in move, no note', (new.split('\n')[1], notes),
          ('  part b: move(box(width: 1, height: 1, depth: 1), by: (1.5, 0, 0.5)), rotation: rotation(30 deg);', []))


def test_rule_9_nested_and_leftovers():
    # real line: pegasus/worlds/chess.ddd:47 (a box nested in a join/union)
    new, notes = conv('part w\n  part p: union(box(x: -0.03 ..= 0.03, y: 0.515 ..= 0.6, z: -0.2 ..= 0.2), sphere(radius: 1))\n')
    check('rule 9: a nested range box is a move of the sized box (chess.ddd:47)', (new.split('\n')[1], notes),
          ('  part p: union([move(box(width: 0.06, height: 0.085, depth: 0.4), by: (0, 0.515, 0)), sphere(radius: 1)]);', []))
    # real line: pegasus/worlds/pamela-night.ddd:150 (a var, bounds with names)
    new, _ = conv('part w\n  fn f(x0, y0) {\n    var acc = box(x: x0 ..= x0 + 0.01, y: y0 ..= y0 + 0.01, z: 0 ..= 0.01);\n  }\n')
    check('rule 9: bounds that are expressions stay expressions (pamela-night.ddd:150)', 'var acc = move(box(width: 0.01, height: 0.01, depth: 0.01), by: (x0 + 0.005, y0, 0.005));' in new, True)
    # real line: guidebrowser/worlds/board.ddd:159 (a box turned inside a let)
    new, _ = conv('part w\n  let notch = move(turn(box(x: -0.02 ..= 0.02, y: -0.02 ..= 0.02, z: 0.08 ..= 0.16), by: 45 deg), by: (0, 1, 0))\n')
    check('rule 9: a box inside turn and move (board.ddd:159)',
          'turn(move(box(width: 0.04, height: 0.04, depth: 0.08), by: (0, -0.02, 0.12)), by: 45 deg)' in new, True)
    # real line: guidebrowser/worlds/unchecked.ddd:12 (a unit bound is the deliberate mistake) and a backward range
    new, _ = conv('part w\n  part f: box(x: 0 ..= 1 lux, y: 0 ..= 1, z: 0 ..= 1)\n  part g: join([box(x: 2 ..= 1, y: 0 ..= 1, z: 0 ..= 1)])\n')
    check('rule 9: a unit bound and a backward range stay old', new.count('box(x:'), 2)
    # a part with scale: wrapped, keeps its setting
    new, notes = conv('part w\n  part s: box(x: 0 ..= 2, y: 0 ..= 1, z: 0 ..= 2), scale: 2\n')
    check('rule 9: a part-level box on a scaled part is wrapped, no note', (new.split('\n')[1], notes),
          ('  part s: move(box(width: 2, height: 1, depth: 2), by: (1, 0, 1)), scale: 2;', []))


def test_rule_8_shape_at():
    # real line: pegasus/tools/fixtures/shapes.ddd:12 (a sphere carrying at: on a part with its own at:)
    new, _ = conv('part w\n  part ball: sphere(radius: 1 m, at: (0, 1, 0)), material: materials.rock, at: (1.5, 0, 0)\n')
    check('rule 8: a shape\'s at: becomes move(shape, by: p) (shapes.ddd:12)', new.split('\n')[1],
          '  part ball: move(sphere(radius: 1 m), by: (0, 1, 0)), material: materials.rock, at: (1.5, 0, 0);')


def test_rule_7_zone():
    # real lines: pegasus/worlds/lamp.ddd:24 and riddle.ddd:18 (area of a sphere carrying at:)
    new, notes = conv('part w\n  part lamp, at: (0, 0, 0)\n    field near: bool = false, lives: client\n    area(self, sphere(radius: 2.5 m, at: (0, 1, 0)))\n'
                      '    derive(near, occupied(self, by: me))\n')
    check('rule 7: area(self, SHAPE) becomes a zone line, the at: on the zone (lamp.ddd:24)', (new.split('\n')[3], notes),
          ('    zone lampZone: sphere(radius: 2.5 m), at: (0, 1, 0);', []))
    new, _ = conv('part w\n  part door\n    area(self, sphere(radius: 3 m))   // no at\n')
    check('rule 7: a shape without at: gives a zone without at:, comment kept', new.split('\n')[2], '    zone doorZone: sphere(radius: 3 m);  // no at')


def guide2(name, old, want, notes_want):
    "The Guide 2 rules (--guide2) on a small old-form world: the text, what is listed, and a second run changing nothing."
    new, notes = cw.convert(old, 'test.ddd', guide2=True)
    check('guide 2 %s: converted' % name, new, want)
    check('guide 2 %s: what is listed' % name, [n.split(': ', 1)[1] for n in notes], notes_want)
    check('guide 2 %s: a second run changes nothing' % name, cw.convert(new, 'test.ddd', guide2=True)[0], new)
    return new


def test_guide2_field():
    guide2('field',
           'part w\n  part lamp\n    field near: bool = false, mutable: true, lives: client\n    field tag: number = 3   // kept\n    field odd: bool = true, shared: x\n',
           'world w {\n  part lamp {\n    var near: bool = false, lives: client;\n    let tag: number = 3;  // kept\n    field odd: bool = true, shared: x;\n  }\n}\n',
           ['field line not of the form `field N: T = V, mutable:, lives:`, left'])


def test_guide2_derive():
    two = 'derive(tint, ...): more than one derive writes it, left'
    guide2('derive',
           'part w\n  part lamp: sphere(radius: 1)\n    field near: bool = false, lives: client\n    derive(near, occupied(self, by: me))   // who is here\n'
           '    derive(tint, if near { srgb(1, 0, 0) } else { srgb(0, 0, 0) })\n  part twice: sphere(radius: 1)\n    derive(tint, a)\n    derive(tint, b)\n',
           'world w {\n  part lamp: sphere(radius: 1), tint: if near { srgb(1, 0, 0) } else { srgb(0, 0, 0) } {\n'
           '    calc near: bool = occupied(self, by: me), lives: client;  // who is here\n  }\n'
           '  part twice: sphere(radius: 1) {\n    derive(tint, a);\n    derive(tint, b);\n  }\n}\n',
           [two, two])


def test_guide2_pbr():
    guide2('pbr', 'part w\n  part a: sphere(radius: 1), material: physical(base: srgb(1, 1, 1))   // physical( stays in a comment\n',
           'world w {\n  part a: sphere(radius: 1), material: pbr(base: srgb(1, 1, 1));  // physical( stays in a comment\n}\n', [])


def test_guide2_on():
    guide2('on',
           'part w\n  part lamp: sphere(radius: 1)\n    field lit: bool = false, mutable: true\n  on(clicked(lamp), set(lamp.lit, true))\n'
           '  each p in lamp.parts\n    on(clicked(p), set(lamp.lit, false))\n',
           'world w {\n  part lamp: sphere(radius: 1) {\n    var lit: bool = false;\n    on clicked() { lamp.lit = true; }\n  }\n'
           '  each p in lamp.parts\n    on(clicked(p), set(lamp.lit, false));\n}\n',
           ['on(clicked(p), ...) left: not a click that only sets values, on one named part of this file'])


def test_guide2_keys():
    guide2('keys (spin, drift, hop, two axes)',
           'part w\n  part wheel: sphere(radius: 1)\n  part pole: sphere(radius: 1), at: (0, 1, 0)\n  part toy: sphere(radius: 1), at: (0, 0.4, 0)\n  part fish: sphere(radius: 1)\n'
           '  on(created, start(keys(wheel.rotation, [key(sim(0 s), rotation(0 deg)), key(sim(12 s), rotation(360 deg))], loop: loop, ease: linear)))\n'
           '  on(created, start(keys(pole.offset, [key(sim(0 s), (0, 0, 0)), key(sim(2 s), (0, 0.2, 0))], loop: pingpong, ease: linear)))\n'
           '  on(clicked(toy), start(keys(toy.offset, [key(sim(0 s), (0, 0, 0)), key(sim(0.3 s), (0, 30 cm, 0)), key(sim(0.6 s), (0, 0, 0))])))\n'
           '  on(created, start(keys(fish.offset, [key(sim(0 s), (0, 0, 0)), key(sim(1 s), (1, 1, 0))], loop: loop)))\n',
           'world w {\n  part wheel: sphere(radius: 1), rotation: rotation(now(world) * 30 deg/s);\n'
           '  part pole: sphere(radius: 1), at: (0, 1 + drift, 0) {\n'
           '    let driftCurve: curve = curve(0 s: 0 m, 2 s: 0.2 m, repeat: forever, direction: alternate, ease: linear);\n'
           '    calc drift: length = driftCurve(now(world));\n  }\n'
           '  part toy: sphere(radius: 1), at: (0, 0.4 + hop, 0) {\n    var hoppedAt: time = never;\n'
           '    let hopCurve: curve = curve(0 s: 0 m, 0.3 s: 0.3 m, 0.6 s: 0 m, ease: linear);\n'
           '    calc hop: length = hopCurve(since(hoppedAt));\n    on clicked() { hoppedAt = now(); }\n  }\n'
           '  part fish: sphere(radius: 1);\n  on(created, start(keys(fish.offset, [key(0 s, (0, 0, 0)), key(1 s, (1, 1, 0))], loop: loop)));\n}\n',
           ['keys(fish.offset) left: an offset along more than one axis (or none): no calc of a place, and no spelling for adding places',
            'offset left: not an animated offset a rule can turn into a var'])


def test_guide2_transition():
    guide2('transition',
           'part w\n  part lift: sphere(radius: 1)\n  on(clicked(lift), [start(transition(lift.offset, by: (0, 1, 0), over: sim(2 s)))])\n',
           'world w {\n  part lift: sphere(radius: 1);\n  on(clicked(lift), [start(transition(lift.offset, by: (0, 1, 0), over: 2 s))]);\n}\n',
           ['on(clicked(lift), ...) left: not a click that only sets values, on one named part of this file',
            'transition(...) left: no exact approach(...) form',
            'offset left: not an animated offset a rule can turn into a var'])


def test_guide2_offset():
    guide2('offset', 'part w\n  part a: sphere(radius: 1), offset: (0, 1, 0)\n',
           'world w {\n  part a: sphere(radius: 1), offset: (0, 1, 0);\n}\n',
           ['offset left: not an animated offset a rule can turn into a var'])


def test_guide2_sim():
    guide2('sim', 'part w\n  part a: sphere(radius: 1)\n    field wait: number = sim(4 s)   // sim(1 s) in a comment\n    field real: number = real(2 s)\n',
           'world w {\n  part a: sphere(radius: 1) {\n    let wait: number = 4 s;  // sim(1 s) in a comment\n    let real: number = real(2 s);\n  }\n}\n', [])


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
    bad = []
    for f in files:
        once, _ = cw.convert((root / f).read_text(encoding='utf-8'), f, guide2=True)
        if cw.convert(once, f, guide2=True)[0] != once:
            bad.append(f)
    check('converting twice with --guide2 changes nothing, over them too', bad, [])


def test_rule_5_solid():
    new, _ = conv('part w\n  part a: box(x: 0 ..= 1, y: 0 ..= 1, z: 0 ..= 1)\n    solid(self, derived)\n  part b\n    solid(self, hull)\n')
    check('rule 5: solid(self, derived) goes, other solid lines stay', new.count('solid(self'), 1)
    check('rule 5: the other solid line stays', 'solid(self, hull)' in new, True)


def test_waypoint_folder_on_one_line():
    old = 'world w {\n  folder arrivals { arrival start, at: (0, 0, 3), facing: (0, 0, -1); }\n}\n'
    check('waypoint: a folder on one line', conv(old)[0], 'world w {\n  waypoint start, at: (0, 0, 3), facing: (0, 0, -1);\n}\n')


def test_waypoint_folder_with_comment():
    old = ('world w {\n  folder arrivals {  // where visitors stand\n    arrival start, at: (0, 0, 3),\n'
           '      facing: (0, 0, -1);  // the arrival\n    // an arrival: by the pier\n'
           '    arrival pier, at: (9, 0, 3), facing: (0, 0, -1), title: "The arrival";\n  }\n'
           '  part d: box(width: 1, height: 2, depth: 1) {\n    portal(self, to: far, arrival: pier);  // arrival: kept\n  }\n}\n')
    want = ('world w {\n  // where visitors stand\n  waypoint start, at: (0, 0, 3),\n    facing: (0, 0, -1);  // the arrival\n'
            '  // an arrival: by the pier\n  waypoint pier, at: (9, 0, 3), facing: (0, 0, -1), title: "The arrival";\n'
            '  part d: box(width: 1, height: 2, depth: 1) {\n    portal(self, to: far, waypoint: pier);  // arrival: kept\n  }\n}\n')
    new, notes = conv(old)
    check("waypoint: a folder with a comment, two waypoints, a portal's label, comments and texts left as they were", new, want)
    check('waypoint: nothing to tell', str(notes), '[]')
    check('waypoint: a second run changes nothing', conv(new)[0], want)


def test_waypoint_from_the_old_form():
    old = 'part w\n  part arrivals\n    part start, at: (0, 0, 3), facing: (0, 0, -1)\n'
    check('waypoint: the indented form', conv(old)[0], 'world w {\n  waypoint start, at: (0, 0, 3), facing: (0, 0, -1);\n}\n')


def test_waypoint_left_alone():
    clash = 'world w {\n  part pier: sphere(radius: 1);\n  folder arrivals { arrival pier, at: (0, 0, 3); }\n}\n'
    new, notes = conv(clash)
    check('waypoint: a clash of names leaves the file alone', new, clash)
    check('waypoint: and says so', str(notes), str(["left alone: a waypoint's name is also the name of something else in the world: pier"]))
    other = 'world w {\n  folder arrivals {\n    arrival a, at: (0, 0, 3);\n    part b: sphere(radius: 1);\n  }\n}\n'
    new, notes = conv(other)
    check('waypoint: a folder holding something else leaves the file alone', new, other)
    check('waypoint: and says so too', str(notes), str(["left alone: 'folder arrivals' holds something other than waypoints"]))


def test_waypoint_folder_with_imports():
    old = ('world w {\n  folder arrivals {\n    arrival lodge, at: (0, 0, 5);\n    import "east";\n'
           '    import far: "maps/far.ddd";\n    arrival tower, at: (9, 0, 5);\n  }\n}\n')
    want = ('world w {\n  waypoint lodge, at: (0, 0, 5);\n  import "east";\n  import far: "maps/far.ddd";\n'
            '  waypoint tower, at: (9, 0, 5);\n}\n')
    new, notes = conv(old)
    check("waypoint: a folder's imports move out with its waypoints, in order", new, want)
    check('waypoint: imports, nothing to tell', str(notes), '[]')
    check('waypoint: imports, a second run changes nothing', conv(new)[0], want)
    clash = 'world w {\n  part east: sphere(radius: 1);\n  folder arrivals { import "maps/east.ddd"; }\n}\n'
    new, notes = conv(clash)
    check('waypoint: an import named for its file that clashes leaves the file alone', new, clash)
    check('waypoint: and names it', str(notes), str(["left alone: a waypoint's name is also the name of something else in the world: east"]))


def test_waypoints_alone():
    old = 'world w {\n  template t {\n    part a: sphere(radius: 1);\n  }\n  folder arrivals { arrival start, at: (0, 0, 3); }\n}\n'
    want = 'world w {\n  template t {\n    part a: sphere(radius: 1);\n  }\n  waypoint start, at: (0, 0, 3);\n}\n'
    check('--waypoints changes nothing but the waypoints', cw.convert(old, 'test.ddd', only_waypoints=True)[0], want)


def test_folder_argument():
    import contextlib
    import io
    import tempfile
    old = 'world w {\r\n  folder arrivals { arrival start, at: (0, 0, 3); }\r\n}\r\n'
    want = 'world w {\r\n  waypoint start, at: (0, 0, 3);\r\n}\r\n'
    with tempfile.TemporaryDirectory() as d:
        root = pathlib.Path(d)
        for sub in ('a/deep', '.git'):
            (root / sub).mkdir(parents=True)
            (root / sub / 'x.ddd').write_bytes(old.encode())
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cw.main(['convert-world.py', '--folder', d])
        check('--folder converts what is under it, keeping line endings', (root / 'a/deep/x.ddd').read_bytes().decode(), want)
        check('--folder leaves .git out', (root / '.git/x.ddd').read_bytes().decode(), old)
        check('--folder says what it did', '%d %s' % (code, out.getvalue()), '0 1 world file(s) found\n1 file(s) changed, 0 left alone\n')
        with contextlib.redirect_stdout(io.StringIO()) as again:
            cw.main(['convert-world.py', '--folder', d])
        check('--folder run again changes nothing', again.getvalue().split('\n')[1], '0 file(s) changed, 0 left alone')


for t in (test_waypoint_folder_on_one_line, test_waypoint_folder_with_comment, test_waypoint_from_the_old_form, test_waypoint_left_alone,
          test_folder_argument, test_waypoint_folder_with_imports, test_waypoints_alone, test_whole_world, test_rule_0, test_rule_4_box_arithmetic, test_rule_4_card_converts, test_rule_4_expressions, test_rule_4_rotation, test_rule_9_nested_and_leftovers,
          test_rule_8_shape_at, test_rule_7_zone, test_rule_5_solid,
          test_guide2_field, test_guide2_derive, test_guide2_pbr, test_guide2_on, test_guide2_keys, test_guide2_transition, test_guide2_offset,
          test_guide2_sim, test_idempotent_over_all_worlds):
    t()
if failed:
    print('%d failed: %s' % (len(failed), ', '.join(failed)))
    sys.exit(1)
print('all passed')

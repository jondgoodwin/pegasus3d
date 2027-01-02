"""The speed lab: what costs the most frame time, and what a simpler lodge from afar would save.

It copies the Island (read only) into a work folder, edits the copy for each case, and runs Pegasus's eye bench (the headset's
picture of each eye, off screen, no headset) on each. It starts no window, waits while another pegasus.exe is open and stops none
it did not start.

    python speedlab.py island --work DIR          take-outs on the Island, five views
    python speedlab.py forms  --work DIR          a small world: the lodge in five forms, at 10, 30, 70 and 150 m, sun shadows on and off
    python speedlab.py light  --work DIR          the same world: the sun's shadow softening, and 0 to 16 lamps
    python speedlab.py pictures --work DIR        the forms' pictures set against the furnished one (needs `forms` run first)
    python speedlab.py tables --work DIR          what every run so far measured, as Markdown

Before a timed run: the same command with --prepare makes the copies, then with --prepared runs on them.

Options: --peg PEGASUS.EXE (default C:/src/pegasus-hub/pegasus.exe, the installed one), --island CHECKOUT (default
C:/src/island-worlds), --cases a,b (only those), --frames N (timed pictures a view, lab build only), --env NAME=VALUE,
--pictures (keep each view's picture for every case). Needs Python with psutil, and numpy and Pillow for `pictures`.

With a pegasus.exe built from master the bench gives the card's median and longest of 40 pictures, and no 95th percentile or
processor figures. The lab build (branch lane-6825-lab-switches, not merged) gives 300 pictures' median, 95th percentile and
longest, for the card and the processor, and has the switches that the cases noLamps and noContentShadows of `island`, and the
lamp shadows of `light` (its cases ending in s), need: with master's build those cases fail and record nothing.
"""
import argparse, json, os, re, shutil, statistics, subprocess, sys, time

NOWIN = 0x08000000                                   # CREATE_NO_WINDOW
HERE = os.path.dirname(os.path.abspath(__file__))
MARK = '0.998'                                       # the tint put on the lodge's contents: 0.2 % darker, and how they are found
SHADOW_OFF = {'PEGASUS_SHADOW_TUNE': 'off'}

# ---- views: eye then the point looked at, in cm; the bench adds its 96 degrees ----------------------------------------------
ISLAND_VIEWS = [('beach', '-2089,230,49971,-1500,500,33700'),
                ('horse', '-606,620,35393,-1100,590,33900'),
                ('greatEast', '-2454,680,32360,-1200,640,32550'),
                ('greatSouth', '-2454,680,32360,-2600,640,33600'),
                ('from70m', '-1940,1600,40000,-1900,550,33000')]
DISTANCES = [10, 30, 70, 150]
def form_view(d):                                    # 30 degrees east of south, d metres from the middle of the south wall (z 6.25 m)
    return '%d,170,%d,0,300,0' % (round(d * 100 * 0.5), round(625 + d * 100 * 0.866))
FORM_VIEWS = [('%dm' % d, form_view(d)) for d in DISTANCES]
LIGHT_VIEWS = [('greatEast', '-504,220,-190,750,180,0'), ('greatSouth', '-504,220,-190,-650,180,1050'), ('10m', form_view(10))]

CONTENTS = ['floorSlab', 'upperFloor', 'balconyRailNorth', 'balconyRailSouth', 'kitchenCabinets', 'kitchenCounters', 'range',
            'rangeHood', 'powderToilet', 'powderVanity', 'powderBasin', 'mainVanity', 'mainVanityTop', 'mainBasin', 'mainMirror',
            'mainTub', 'mainToilet', 'guestVanity', 'guestVanityTop', 'guestBasin', 'guestTub', 'guestToilet', 'powderDoor',
            'mainBedroomDoor', 'guestBedroomDoor', 'mainBathDoor', 'guestBathDoor', 'lift']
LODGE = 'parts/buildings/lodge/lodge.ddd'
DOORS = 'parts/buildingParts/hingedDoorPair/hingedDoorPair.ddd'


# ---- editing copies ----------------------------------------------------------------------------------------------------------
def edit(root, rel, change):
    path = os.path.join(root, rel)
    old = open(path, encoding='utf-8').read()
    new = change(old)
    assert new != old, (rel, 'nothing changed')
    open(path, 'w', encoding='utf-8', newline='').write(new)


def statement(text, start):
    """The end of the part statement that begins at `start`: where its `{` is (or -1), and one past its last character."""
    depth, i, brace = 0, start, -1
    while i < len(text):
        c = text[i]
        if text.startswith('//', i):
            i = text.index('\n', i)
            continue
        if c == '"':
            i = text.index('"', i + 1) + 1
            continue
        if c in '([{':
            if c == '{' and depth == 0 and brace < 0:
                brace = i
            depth += 1
        elif c in ')]}':
            depth -= 1
            if c == '}' and depth == 0 and brace >= 0:
                return brace, i + 1
        elif c == ';' and depth == 0:
            return brace, i + 1
        i += 1
    raise ValueError('no end of statement')


def named(text, name):
    m = re.search(r'(?m)^[ \t]*part %s\b' % re.escape(name), text)
    assert m, ('no part', name)
    return m.start()


def without(names):
    def change(text):
        for name in names:
            at = named(text, name)
            _, end = statement(text, at)
            text = text[:at] + text[end:]
        return text
    return change


def holder(name, material, body):
    """A part of its own round `body`, tinted MARK: only a shape takes a tint, so it is a speck of a box, at the origin of its holder."""
    return ('part %s: box(width: 0.001, height: 0.001, depth: 0.001), material: %s, tint: %s {\n%s\n}\n'
            % (name, material, MARK, body))


def cut(text, at):
    """The statement beginning at `at` taken out of `text`: (what is left, the statement)."""
    _, end = statement(text, at)
    return text[:at] + text[end:], text[at:end]


def hold_contents(text):
    held = []
    for name in CONTENTS:
        text, said = cut(text, named(text, name))
        held.append(said)
    m = re.search(r'(?m)^ *each i in 0 \.\.< 18 \{ part partitions.*\n', text)
    assert m, 'no partitions'
    held.append(m.group(0))
    text = text[:m.start()] + text[m.end():]
    _, end = statement(text, named(text, 'house'))
    return text[:end - 1] + holder('labHeld', 'materials.iron', '\n'.join(held)) + text[end - 1:]


def hold_furnishings(text):
    held = []
    text, said = cut(text, named(text, 'hearthFireOne'))
    held.append(said)
    for piece in ('lodgeGround', 'lodgeUpstairs'):
        line = '  import "%s";\n' % piece
        assert line in text, piece
        text = text.replace(line, '')
        held.append(line)
    add = '  material labHold: physical(color: srgb(10, 10, 10), roughness: 1);\n  ' + holder('labFurnished', 'labHold', '\n'.join(held))
    at = text.index('  import "lodgeOutside";')
    return text[:at] + add + text[at:]


def drop_lines(pattern):
    return lambda text: re.sub(pattern, '', text, flags=re.M)


def contents_out(root):
    edit(root, LODGE, without(['labHeld']))


def glass_out(root):
    edit(root, LODGE, drop_lines(r'^ *part glass(\[i\])?: .*material: materials\.glass;.*\n'))
    edit(root, DOORS, drop_lines(r'^ *part pane: leafLight.*\n'))


def dark_panes(root):
    dark = 'physical(color: srgb(14, 16, 20), roughness: 0.15);'
    edit(root, LODGE, lambda s: re.sub(r'(?m)^( *material glass: ).*$', r'\g<1>' + dark, s))
    edit(root, LODGE, drop_lines(r'^ *part lit(\[i\])?: .*material: materials\.paneGlow.*\n'))
    edit(root, DOORS, lambda s: re.sub(r'(?m)^( *material glass: ).*$', r'\g<1>' + dark, s))


def copy_tree(island, root):
    if os.path.isdir(root):
        shutil.rmtree(root)
    for d in ('parts', 'worlds'):
        shutil.copytree(os.path.join(island, d), os.path.join(root, d))
    for f in os.listdir(island):
        if os.path.isfile(os.path.join(island, f)):
            shutil.copy(os.path.join(island, f), os.path.join(root, f))
    edit(root, LODGE, hold_contents)
    edit(root, HOME, hold_furnishings)


# ---- the Island's cases ------------------------------------------------------------------------------------------------------
ISLAND = 'worlds/island/island.ddd'
HOME = 'worlds/island/lodgeHome.ddd'


def island_case(root, name):
    env = {}
    if name == 'noLodge':
        edit(root, ISLAND, drop_lines(r'^ *import "lodgeHome";.*\n'))
    elif name == 'noInside':
        contents_out(root)
        edit(root, HOME, without(['labFurnished']))
    elif name == 'noGlass':
        glass_out(root)
    elif name == 'noSunShadow':
        env = dict(SHADOW_OFF)
    elif name == 'noContentShadows':
        env = {'PEGASUS_LAB_NOCAST_TINT': '998'}
    elif name == 'noDaylight':
        edit(root, HOME, drop_lines(r'^ *import "lodgeDaylight";.*\n'))
    elif name == 'noLamps':
        env = {'PEGASUS_LAB_NO_LAMPS': '1'}
    elif name == 'noTrees':
        edit(root, ISLAND, drop_lines(r'^ *import "islandTrees";.*\n'))
    elif name == 'noCover':      # the eye bench draws no grass (only the window's path does), so this takes nothing out until it does
        env = {'PEGASUS_COVER': 'off'}
    elif name == 'noPlants':
        edit(root, ISLAND, drop_lines(r'^ *import "islandPlants";.*\n'))
    elif name == 'noClouds':
        edit(root, 'worlds/island/islandSky.ddd', lambda s: re.sub(r'  part clouds:.*?;\n', '', s, flags=re.S))
    else:
        assert name == 'base', name
    return ISLAND, env


ISLAND_CASES = ['base', 'noLodge', 'noInside', 'noGlass', 'noSunShadow', 'noContentShadows', 'noDaylight', 'noLamps', 'noTrees',
                'noCover', 'noPlants', 'noClouds', 'base']

# ---- the small world -----------------------------------------------------------------------------------------------------
FURNISHED = '''part lodgeOne: buildings.lodge(night: true, level: lamps), at: (0, 0, 0) {
    material labHold: physical(color: srgb(10, 10, 10), roughness: 1);
    part labFurnished: box(width: 0.001, height: 0.001, depth: 0.001), material: labHold, tint: 0.998 {
      part hearthFireOne: buildingParts.hearthFire(night: true, level: fires), at: (-10.2, 1.036, 0), rotation: rotation(90 deg, about: (0, 1, 0));
      import "lodgeGround";
      import "lodgeUpstairs";
    }
  }'''
BARE = 'part lodgeOne: buildings.lodge(night: true, level: lamps), at: (0, 0, 0);'


def lab_world(root, lodge, fires, lamps):
    folder = os.path.join(root, 'worlds/speedlab')
    os.makedirs(folder, exist_ok=True)
    for f in ('lodgeGround.ddd', 'lodgeUpstairs.ddd'):
        shutil.copy(os.path.join(root, 'worlds/island', f), folder)
    text = open(os.path.join(HERE, 'lab.ddd'), encoding='utf-8').read()
    text = text.replace('//FIRES//', str(fires)).replace('//LODGE//', lodge).replace('//LAMPS//', '\n  '.join(lamps))
    open(os.path.join(folder, 'speedlab.ddd'), 'w', encoding='utf-8', newline='').write(text)
    return 'worlds/speedlab/speedlab.ddd'


FORMS = ['full', 'library', 'noContents', 'shellDark', 'absent']


def forms_case(root, name):
    form, shadows = name.rsplit('-', 1)
    env = dict(SHADOW_OFF) if shadows == 'off' else {}
    if form in ('noContents', 'shellDark'):
        contents_out(root)
    if form == 'shellDark':
        dark_panes(root)
    lodge = {'full': FURNISHED, 'absent': ''}.get(form, BARE)
    return lab_world(root, lodge, 399.0, []), env


FORM_CASES = ['full-on'] + ['%s-%s' % (f, s) for s in ('on', 'off') for f in FORMS if not (f == 'full' and s == 'on')] + ['full-on']

# The lamps stand in a grid 3.8 m up in the great room (x -10 .. -1.5, z -4.5 .. 4.5); "far" ones 200 m east, lighting nothing seen
GRID = {1: ([-5.75], [0.0]), 4: ([-7.9, -3.6], [-2.25, 2.25]), 8: ([-9.0, -6.8, -4.6, -2.4], [-2.25, 2.25]),
        16: ([-9.0, -6.8, -4.6, -2.4], [-4.5, -1.5, 1.5, 4.5])}


def lamp_lines(kind, count, shadows, far):
    xs, zs = GRID[count]
    lines = []
    for i, (x, z) in enumerate([(x, z) for x in xs for z in zs]):
        aim = ', aim: (0, -1, 0), cone: 1.2 rad, softEdge: 0.3 rad' if kind == 'spot' else ''
        cast = ', castsShadow: true' if shadows else ''
        lines.append('light lab%d: %sLight(reach: 6 m, intensity: 20000 candela, temperature: 3000 K, source: 0.05 m%s%s), at: (%s, 3.8, %s);'
                     % (i, kind, aim, cast, x + (200 if far else 0), z))
    return lines


def light_case(root, name):
    env, lamps = {}, []
    if name.startswith('soft'):
        env = {'PEGASUS_SHADOW_TUNE': '120,0.75,150,%s,1.5' % name[4:]}
    elif name != 'lamps0':
        m = re.match(r'(spot|point|far)(\d+)(s?)$', name)
        assert m, name
        kind, count, shadows = m.group(1), int(m.group(2)), m.group(3) == 's'
        lamps = lamp_lines('spot' if kind == 'far' else kind, count, shadows, kind == 'far')
        if shadows:
            env = {'PEGASUS_LAB_LAMP_SHADOWS': '1'}
    return lab_world(root, FURNISHED, 0.0, lamps), env


LIGHT_CASES = ['lamps0', 'soft12', 'soft4', 'soft1', 'spot1', 'spot4', 'spot8', 'spot16', 'point1', 'point4', 'spot1s', 'spot4s',
               'spot8s', 'spot16s', 'point1s', 'point4s', 'far16', 'far16s', 'lamps0']

SETS = {'island': (island_case, ISLAND_CASES, ISLAND_VIEWS), 'forms': (forms_case, FORM_CASES, FORM_VIEWS),
        'light': (light_case, LIGHT_CASES, LIGHT_VIEWS)}


# ---- running -----------------------------------------------------------------------------------------------------------------
def pegasus_running():
    import psutil
    return [p.pid for p in psutil.process_iter(['name']) if (p.info['name'] or '').lower() in ('pegasus.exe',)]


def heavy_processes():
    """The processes taking over 5 % of one core just now, as 'name pid NN%'."""
    import psutil
    procs = []
    for p in psutil.process_iter(['name']):
        try:
            p.cpu_percent(None)
            procs.append(p)
        except psutil.Error:
            pass
    time.sleep(1.0)
    seen = []
    for p in procs:
        try:
            c = p.cpu_percent(None)
        except psutil.Error:
            continue
        if c > 5 and p.pid not in (0, os.getpid()):
            seen.append((c, '%s %d %d%%' % (p.info['name'], p.pid, c)))
    return [s for _, s in sorted(seen, reverse=True)][:6]


def card():
    try:
        out = subprocess.run(['nvidia-smi', '--query-gpu=clocks.gr,utilization.gpu,temperature.gpu', '--format=csv,noheader,nounits'],
                             capture_output=True, text=True, creationflags=NOWIN, timeout=10).stdout.strip()
        return [int(v) for v in out.split(',')]
    except Exception:
        return None


def parse(line):
    """One of the bench's "bench: view" lines, the lab build's or master's."""
    out = {}
    for key in ('frames', 'reach', 'calls', 'triangles', 'left', 'right'):
        m = re.search(r'\b%s ([0-9.]+)' % key, line)
        if m:
            out[key] = float(m.group(1))
    m = re.search(r'\bshadows (on|off)', line)
    if m:
        out['shadows'] = m.group(1)
    for key in ('gpu_us', 'list_us', 'eyes_us', 'cpu_us'):
        m = re.search(r'%s median (\d+) p95 (\d+) max (\d+)' % key, line)
        if m:
            out[key] = [int(v) for v in m.groups()]
    if 'gpu_us' not in out:                          # master's bench: median, min, max of 40
        m = re.search(r'gpu_us median (\d+) min (\d+) max (\d+)', line)
        if m:
            out['gpu_us'] = [int(m.group(1)), None, int(m.group(3))]
            out['frames'] = 40
    return out


def run_case(args, setname, name, rep, views):
    case, _, _ = SETS[setname]
    root = os.path.join(args.work, 'trees', setname, name)
    made = os.path.join(root, 'case.json')
    if not args.prepared or not os.path.exists(made):
        copy_tree(args.island, root)
        world, extra = case(root, name)
        json.dump([world, extra], open(made, 'w'))
    world, extra = json.load(open(made))
    if args.prepare:
        return True
    runs = os.path.join(args.work, 'runs', setname)
    os.makedirs(runs, exist_ok=True)
    person = os.path.join(args.work, 'person.txt')
    if os.path.exists(person):
        os.remove(person)
    env = {k: v for k, v in os.environ.items() if not k.startswith('PEGASUS_')}
    env['PATH'] = os.pathsep.join([env.get('PATH', ''), r'C:\libs\SDL3-3.4.16\lib\x64', os.path.dirname(args.peg)])
    env.update(extra)
    env.update(e.split('=', 1) for e in args.env)
    env.update(PEGASUS_BROWSER_FILE=os.path.abspath(person), PEGASUS_TEST_WINDOW='away',
               PEGASUS_EYE_BENCH=';'.join(v for _, v in views))
    if args.frames:
        env['PEGASUS_LAB_FRAMES'] = str(args.frames)
    tag = '%s-%d' % (name, rep)
    if setname == 'forms' or (setname == 'island' and name == 'base' and rep == 0) or args.pictures:
        env['PEGASUS_EYE_SHOT'] = os.path.abspath(os.path.join(runs, tag))
    log = os.path.join(runs, tag + '.log')
    waited = time.time()
    while pegasus_running():
        if time.time() - waited > args.wait:
            sys.exit(75)                              # loaded-run: ask for the run again
        time.sleep(5)
    before = heavy_processes()
    started = time.time()
    samples = []
    with open(log, 'w') as out:
        p = subprocess.Popen([args.peg, '--no-audio', '--world', os.path.abspath(os.path.join(root, world)), '--shot',
                              os.path.abspath(os.path.join(runs, tag + '-window.bmp')), '--shot-after', '60'],
                             env=env, cwd=args.work, stdout=out, stderr=subprocess.STDOUT, creationflags=NOWIN)
        while p.poll() is None:
            if time.time() - started > args.limit:
                p.kill()
                print(name, 'stopped after %d s' % args.limit)
                break
            time.sleep(1)
            c = card()
            if c:
                samples.append(c)
    try:
        os.remove(os.path.join(runs, tag + '-window.bmp'))
    except OSError:
        pass
    lines = open(log, errors='replace').read().splitlines()
    # a case with a PEGASUS_LAB_ switch run on a build without them would measure the unchanged world under the case's name
    if any(k.startswith('PEGASUS_LAB_') for k in extra) and not any(l.startswith('bench: lamps ') for l in lines):
        print('## %s %s: needs the lab build of Pegasus; nothing recorded (%s)' % (setname, name, log), flush=True)
        return False
    got = [parse(l) for l in lines if l.startswith('bench: view') and 'gpu_us' in l]
    busy = [s[0] for s in samples if s[1] >= 50]
    loader = [m for m in (re.search(r'loader: world .*?: (\d+) parts, .*?(\d+) problems, (\d+) parts dropped', l) for l in lines) if m]
    rec = {'world': [int(v) for v in loader[-1].groups()] if loader else None, 'set': setname, 'case': name, 'rep': rep, 'exit': p.returncode, 'seconds': round(time.time() - started),
           'at': time.strftime('%Y-%m-%d %H:%M:%S'), 'views': {v: g for (v, _), g in zip(views, got)},
           'card_mhz_busy_median': statistics.median(busy) if busy else None,
           'card_temp_max': max((s[2] for s in samples), default=None), 'busy_before': before, 'busy_after': heavy_processes(),
           'other_pegasus': pegasus_running(),
           'said': [l for l in lines if l.startswith('bench:') and 'gpu_us' not in l], 'env': dict(extra, **dict(e.split('=', 1) for e in args.env)),
           'peg': args.peg}
    with open(os.path.join(args.work, 'results.jsonl'), 'a', encoding='utf-8') as f:
        f.write(json.dumps(rec) + '\n')
    print('## %s %s rep %d: exit %s, %d s, card %s MHz (busy median), %s C; busy: %s' %
          (setname, name, rep, p.returncode, rec['seconds'], rec['card_mhz_busy_median'], rec['card_temp_max'], '; '.join(before)),
          flush=True)
    print('   world: parts, problems, dropped %s' % rec['world'], flush=True)
    for (v, _), g in zip(views, got):
        print('   %-10s %s' % (v, short(g)), flush=True)
    for l in lines:
        if ' overdraw ' in l:
            print('   ' + l, flush=True)
    if len(got) != len(views):
        print('   only %d of %d views; the log ends:\n' % (len(got), len(views)) + '\n'.join(lines[-15:]), flush=True)
        return False
    return p.returncode == 0


def ms(us):
    return '-' if us is None else '%.2f' % (us / 1000.0)


def triple(g, key):
    return ' / '.join(ms(v) for v in g[key]) if key in g else '-'


def short(g):
    return 'card %s ms  processor %s ms  (list %s, eyes %s)  %s pictures, reach %s, %s triangles' % (
        triple(g, 'gpu_us'), triple(g, 'cpu_us'), triple(g, 'list_us'), triple(g, 'eyes_us'), int(g.get('frames', 0)),
        g.get('reach', '-'), int(g.get('triangles', 0)))


# ---- tables and pictures -------------------------------------------------------------------------------------------------
def records(work):
    path = os.path.join(work, 'results.jsonl')
    return [json.loads(l) for l in open(path, encoding='utf-8')] if os.path.exists(path) else []


def tables(args):
    for setname, (_, _, views) in SETS.items():
        recs = [r for r in records(args.work) if r['set'] == setname and r['exit'] == 0]
        if not recs:
            continue
        print('\n## %s\n' % setname)
        for v, _ in views:
            base = [r['views'][v] for r in recs if r['case'] == recs[0]['case'] and v in r['views']]
            mid = statistics.mean(g['gpu_us'][0] for g in base)
            spread = (max(g['gpu_us'][0] for g in base) - min(g['gpu_us'][0] for g in base)) / 1000.0
            print('**%s** (unchanged case %s: %.2f ms of card, repeats apart %.2f ms)\n' % (v, recs[0]['case'], mid / 1000.0, spread))
            print('| case | card ms: median / p95 / longest | saved (median) | processor ms: median / p95 / longest | of it list | of it eyes | triangles, thousand |')
            print('|---|---|---|---|---|---|---|')
            for r in recs:
                g = r['views'].get(v)
                if g:
                    print('| %s | %s | %.2f | %s | %s | %s | %d |' % (r['case'], triple(g, 'gpu_us'), (mid - g['gpu_us'][0]) / 1000.0,
                          triple(g, 'cpu_us'), triple(g, 'list_us'), triple(g, 'eyes_us'), g.get('triangles', 0) / 1000))
            print()


def pictures(args):
    import numpy as np
    from PIL import Image
    runs = os.path.join(args.work, 'runs', 'forms')

    def load(case, k, right=''):
        return np.asarray(Image.open(os.path.join(runs, '%s-%d%s.bmp' % (case, k, right))).convert('RGB')).astype(np.int16)

    def diff(a, b):
        d = np.abs(a - b).max(axis=2)
        where = np.argwhere(d > 8)
        box = '-' if where.size == 0 else '%dx%d' % tuple(where.max(axis=0)[::-1] - where.min(axis=0)[::-1] + 1)
        return int((d > 0).sum()), int((d > 8).sum()), int((d > 32).sum()), box

    print('| shadows | distance | form set against full | pixels differing at all | by over 8 of 255 | by over 32 | box of those over 8 |')
    print('|---|---|---|---|---|---|---|')
    for s in ('on', 'off'):
        others = ['library', 'noContents', 'shellDark', 'absent'] + (['full-again'] if s == 'on' else [])
        for k, d in enumerate(DISTANCES):
            full = load('full-%s-0' % s, k)
            for f in others:
                other = load('full-on-1', k) if f == 'full-again' else load('%s-%s-0' % (f, s), k)
                print('| %s | %d m | %s | %d | %d | %d | %s |' % ((s, d, f) + diff(full, other)))
    os.makedirs(os.path.join(args.work, 'pictures'), exist_ok=True)
    for s in ('on', 'off'):
        for f in FORMS:
            for k, d in enumerate(DISTANCES):
                source = os.path.join(runs, '%s-%s-0-%d.bmp' % (f, s, k))
                Image.open(source).save(os.path.join(args.work, 'pictures', '%s-%s-%dm.png' % (f, s, d)))


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('what', choices=['island', 'forms', 'light', 'pictures', 'tables'])
    a.add_argument('--work', required=True)
    a.add_argument('--peg', default='C:/src/pegasus-hub/pegasus.exe')
    a.add_argument('--island', default='C:/src/island-worlds')
    a.add_argument('--cases')
    a.add_argument('--env', action='append', default=[], help='NAME=VALUE passed to Pegasus as well (as often as needed)')
    a.add_argument('--frames', type=int)
    a.add_argument('--prepare', action='store_true', help='only copy and edit the worlds (before a timed run, so that the copying is not in it)')
    a.add_argument('--prepared', action='store_true', help='use the copies --prepare made')
    a.add_argument('--pictures', action='store_true', help='write each view as a picture, for every case')
    a.add_argument('--limit', type=int, default=400, help='seconds one case may take')
    a.add_argument('--wait', type=int, default=900, help="seconds to wait for another pegasus.exe to end, then exit 75")
    args = a.parse_args()
    args.work = os.path.abspath(args.work)
    os.makedirs(args.work, exist_ok=True)
    if args.prepare:
        args.prepared = False
    if args.what == 'tables':
        return tables(args)
    if args.what == 'pictures':
        return pictures(args)
    case, cases, views = SETS[args.what]
    names = args.cases.split(',') if args.cases else cases
    seen = {}
    for r in records(args.work):                     # a second run of a case keeps the first's files
        if r['set'] == args.what:
            seen[r['case']] = max(seen.get(r['case'], 0), r['rep'] + 1)
    failed = []
    for n in names:
        rep = seen.get(n, 0)
        if not run_case(args, args.what, n, rep, views):
            failed.append(n)
        seen[n] = rep + 1
    if failed:
        print('FAILED:', ' '.join(failed))
        sys.exit(1)


if __name__ == '__main__':
    main()

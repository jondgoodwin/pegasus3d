"""Conformance run: every world in guidebrowser/worlds, loaded in pegasus.exe and compared with the guide browser.

    python pegasus/tools/conformance.py                 run all, print the table; exit 1 on any difference in loads or meshes
    python pegasus/tools/conformance.py knight board    only these worlds
    python pegasus/tools/conformance.py --steps 600     steps pegasus runs every world (default: see STEPS_CLICKED)
    python pegasus/tools/conformance.py --pegasus PATH --guide PATH     (or the GUIDE_EXE environment variable; the default
                                                                         is this tree's own guide browser build)

The programs of up to AT_ONCE worlds run at once; the worlds are compared and printed one at a time, in name order.

Per world:
  loads      the problem lines pegasus prints (loader) against `guidebrowser --check-world` (tools/checkworlds-expected is
             the same list, kept by tools/checkworlds.py); the guide browser's exit code says whether it found problems.
  meshes     the "meshhash NAME HASH" lines of `pegasus --world W --steps N` with PEGASUS_MESH_HASHES=1 against the
             guide browser's baselines tools/mesh-hashes/NAME.txt (what `guidebrowser --mesh-hashes` prints, held current
             by tools/checkhashes.py). Parts only the guide has and parts only pegasus has are listed with the counts.
  behaviour  the world's event lines ("created: ...", "X is now V") in tools/behaviour-baseline/NAME.log (the guide
             browser, driven by W119's clicks) against pegasus's "sim: step N, ..." lines (driven by pegasus's own
             script: walk, then a press at step 240). The two scripts differ, so only events in both are "same"; events
             only the guide has are reported (the guide's click is not reproduced), and pegasus-only ones likewise.
  checks     pegasus's own "check ..." lines and its final "pegasus: ok" (the worlds in EXPECT_FAILED must end FAILED).
Needs SDL3 and the CEF runtime on PATH for the guide browser (SDL3_LIB, CEF_RELEASE override the folders).
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(REPO / "tools"))
import timedrun
WORLDS = REPO / "guidebrowser" / "worlds"
TOOLS = REPO / "tools"
SDL3 = os.environ.get("SDL3_LIB", r"C:\libs\SDL3-3.4.16\lib\x64")
CEF = os.environ.get("CEF_RELEASE", r"C:\src\cef\cef_binary_156.0.28+g57389f0+chromium-156.0.8078.88_windows64_minimal\Release")
GUIDE = Path(os.environ.get("GUIDE_EXE") or REPO / "guidebrowser" / "build" / "release" / "guidebrowser.exe")
# The clicks of W119's behaviour baselines (tools/behaviour-logs.py) as presses on named parts: (step, part path). The
# guide clicked at screen fractions; pegasus presses along the ray from its own eye to the part's middle, so picking decides
# what is hit. board: a piece, then a square; guide2: the block; the knight and rook worlds have no click rule. The square
# is one no piece hides from pegasus's eye (the guide's sq[36] is behind the white king there), so the glide's target
# compares as 'sq[*]' (MASKED).
CLICKS = {
    "board": [(200, "pieces.whiteRook1"), (300, "squares.sq[35]")],
    "guide2": [(300, "block")],
    "knight": [(300, "knight")], "knightalone": [(300, "knight")], "knightclose": [(300, "knight")],
    "rook": [(300, "rooks")],
}
MASKED = {"board"}
# Steps pegasus runs, for a world with clicks above and for any other. Too few steps can pass while checking less: at 330
# board's glide is unfinished and it fails, but at 60 guide3 silently loses an event.
STEPS_CLICKED, STEPS_OTHER = 420, 240
AT_ONCE = 8     # worlds whose programs run at once (they mostly wait: pegasus steps at 60 a second)
# Events pegasus rightly has that the guide's baseline lacks, because the baseline's click (screen centre, measured 28 Nov
# also at y 0.62) did not reach the block, while pegasus's press on the block does: the world's own rule is
# on(clicked(block), start(keys(block.offset, ...))).
GUIDE_CLICK_MISSED = {"guide2": ["block clicked: keys on block.offset started"]}
MASK = [False]          # set per world: glide targets compare as one
PROBLEM = re.compile(r"^[^\s:][^:]*\.ddd:\d+:\d+: ")


def env(extra=None):
    e = dict(os.environ, PATH=os.pathsep.join([os.environ.get("PATH", ""), SDL3, CEF]))
    e["PEGASUS_TRACE_VALUES"] = "1"      # the behaviour comparison reads the "is now" lines
    # W479: never the person's own history and bookmarks (these worlds filled it, and its oldest place is their Home)
    e.setdefault("PEGASUS_BROWSER_FILE", os.path.join(tempfile.gettempdir(), f"pegasus-test-person-{os.getpid()}.txt"))
    e.update(extra or {})
    return e


def guide_problems(exe: Path, world: str):
    code, out, why = timedrun.run([str(exe), "--check-world", world + ".ddd"], 120, cwd=WORLDS, env=env())
    lines = out.decode("utf-8", "replace").splitlines()
    return code, lines + ([why] if why else [])      # a killed run is a problem line, so the loads column shows the difference


def pegasus_run(exe: Path, world: str, steps: int, clicks, person: Path, cache: dict):
    """(exit code, output lines, error output lines) of pegasus run in the worlds folder, so problem lines name the file as the guide's do.
    The Loader's workers print a hash line in several writes, so two workers' lines can tear into each other; a run with a
    torn line is repeated (up to 5 times)."""
    for _ in range(5):
        cmd = [str(exe), "--no-audio", "--world", world + ".ddd", "--steps", str(steps)]
        for step, path in clicks:
            cmd += ["--press-part", f"{step},{path}"]
        with tempfile.TemporaryFile() as errfile:
            code, out, why = timedrun.run(cmd, 300, cwd=WORLDS, stderr=errfile,
                                          env=env({"PEGASUS_MESH_HASHES": "1", "PEGASUS_BROWSER_FILE": str(person), **cache}))
            errfile.seek(0)
            errors = errfile.read().decode("utf-8", "replace").splitlines()
        lines = out.decode("utf-8", "replace").splitlines()
        if why:
            return code, lines + ["KILLED: " + why], errors      # a hang is not repeated: it is a failure with its reason
        if all(re.match(r"^meshhash \S+ \d+$", l) for l in lines if "meshhash" in l):
            break
    return code, lines, errors


def hashes(lines, prefix=""):
    """(name, hash) pairs; a name can repeat (board has many parts called body)."""
    out = []
    for l in lines:
        m = re.match(r"^" + prefix + r"(\S+) (\d+)$", l)
        if m:
            out.append((m.group(1), m.group(2)))
    return out


def events_guide(name):
    f = TOOLS / "behaviour-baseline" / (name + ".log")
    out = []
    for l in f.read_text(encoding="utf-8").splitlines() if f.exists() else []:
        m = re.match(r"^world: step N(?: \([^)]*\))?, (.*)$", l)
        if m:
            out.append(norm_event(m.group(1)))
    return out


def events_pegasus(lines):
    out = []
    for l in lines:
        m = re.match(r"^sim: step \d+, (.*)$", l)
        if m and not m.group(1).startswith(("react:", "glide from")):     # pegasus's own diagnostics, not events
            out.append(norm_event(m.group(1)))
    return out


def norm_event(e):
    e = re.sub(r"\b\w+\.(\w+ is now)", r"\1", e)         # the guide names 'block.near', pegasus 'near'
    if MASK[0]:
        e = re.sub(r"glides to sq\[\d+\]", "glides to sq[*]", e)
    return e.replace(" is now true", " is now 1.0").replace(" is now false", " is now 0.0")


# --look: a picture of each world from the world's own first arrival, by the guide browser (its frame LOOK_FRAME) and by
# pegasus (--shot --shot-view EXCM,EYCM,EZCM,LXCM,LYCM,LZCM,FOVDEG: the arrival's eye, a point 2 m along its facing, the
# lens's vertical field in whole degrees). A world not listed (the guide browser of incubator never reaches a shot in this
# setup) is not compared.
LOOK_VIEWS = {
    "studio": "0,55,340,0,41,140,16",
    "knight": "0,55,340,0,41,140,16",
    "lineup": "0,75,460,0,63,260,27",
    "home": "0,160,300,0,100,100,60",
    "guide3": "0,160,300,0,160,100,60",
}
LOOK_FRAME = 400        # past the guide's settling: its auto-exposure has come up by then, and a big world has arrived
# Worlds broken on purpose, whose driven run must end FAILED (W248): (problems in the loader line, parts left out after the
# builds; broken builds nothing, and since W252 its run still says the after-build line)
EXPECT_FAILED = {"broken": (12, 8), "unchecked": (14, 13)}

LOOK_CELL_LIMIT = 40.0 # a 3 x 3 cell's mean colour that differs from the guide's by more than this (of 255) is a look difference


def bmp_cells(path: Path):
    """The picture resized to a common 240 x 135, and the mean colour of its 3 x 3 cells."""
    from PIL import Image
    import numpy as np
    a = np.asarray(Image.open(path).convert("RGB").resize((240, 135), Image.BOX), float)
    return a, [a[r * 45:(r + 1) * 45, c * 80:(c + 1) * 80].mean((0, 1)) for r in range(3) for c in range(3)]


def look_compare(name: str, guide: Path, pegasus: Path):
    """Pictures of one world from the guide browser and pegasus: (text, differs). The text gives each picture's mean
    colour, the mean absolute difference per pixel and the largest 3 x 3 cell difference (of 255); `differs` is that
    cell difference over LOOK_CELL_LIMIT. Needs Pillow and numpy."""
    import tempfile
    import time
    import numpy as np
    work = Path(tempfile.mkdtemp(prefix="look-"))
    (work / "build").mkdir()
    gbmp, pbmp = work / "build" / "shot.bmp", work / "p.bmp"
    proc = subprocess.Popen([str(guide), "--world", name, "--shot", "--shot-at", str(LOOK_FRAME)], cwd=work, env=env(),
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:                                        # the guide browser does not exit after its shot: stop the one started here
        for _ in range(120):
            time.sleep(0.5)
            if gbmp.exists():
                time.sleep(1.0)                 # written whole
                break
    finally:
        proc.kill()
        proc.wait()
    if not gbmp.exists():
        return "no guide picture", True
    _, _, why = timedrun.run([str(pegasus), "--world", name + ".ddd", "--shot", str(pbmp), "--shot-view", LOOK_VIEWS[name]],
                             180, cwd=WORLDS, env=env())
    if not pbmp.exists():
        return "no pegasus picture" + (f" ({why})" if why else ""), True
    ga, gc = bmp_cells(gbmp)
    pa, pc = bmp_cells(pbmp)
    per_pixel = float(np.abs(ga - pa).mean())
    worst = max(float(np.abs(g - p).max()) for g, p in zip(gc, pc))
    text = (f"mean colour guide {tuple(int(x) for x in ga.mean((0, 1)))} pegasus {tuple(int(x) for x in pa.mean((0, 1)))}; "
            f"per pixel {per_pixel:.1f}, worst 3x3 cell {worst:.1f}")
    return text, worst > LOOK_CELL_LIMIT


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--look", action="store_true", help="also take a picture pair of each world and compare mean colours")
    ap.add_argument("worlds", nargs="*")
    ap.add_argument("--steps", type=int)
    ap.add_argument("--pegasus", default=str(REPO / "pegasus" / "build" / "release" / "pegasus.exe"))
    ap.add_argument("--guide", default=str(GUIDE))
    args = ap.parse_args()
    names = args.worlds or [p.stem for p in sorted(WORLDS.glob("*.ddd"))]
    rows, bad, behdiff = [], 0, 0
    # each world has its own person file: programs running at once must not share one
    people = tempfile.TemporaryDirectory(prefix="pegasus-conformance-", ignore_cleanup_errors=True)
    # and one mesh cache of their own, empty at first: the person's, once full of another build's meshes, loads a world of 1301 parts in
    # 7 s instead of 1, so a run of 240 steps ended before its world was in and failed
    cache = {"PEGASUS_MESH_CACHE": str(Path(people.name) / "mesh")}

    def run_programs(name):
        _, gprob = guide_problems(Path(args.guide), name)
        steps = args.steps or (STEPS_CLICKED if name in CLICKS else STEPS_OTHER)
        return (gprob,) + pegasus_run(Path(args.pegasus), name, steps, CLICKS.get(name, ()), Path(people.name) / f"{name}.txt", cache)

    pool = ThreadPoolExecutor(AT_ONCE)
    runs = [pool.submit(run_programs, name) for name in names]
    for name, run in zip(names, runs):
        try:
            gprob, pcode, plines, perrors = run.result()
        except BaseException:       # interrupted, or a program could not be started: start no more
            pool.shutdown(cancel_futures=True)
            raise
        pprob = [l for l in plines if PROBLEM.match(l)]
        loads = "ok" if pprob == gprob else f"DIFF: guide {len(gprob)} problem(s), pegasus {len(pprob)}"
        loader = next((l for l in plines if l.startswith("loader: world")), "")
        m = re.search(r": (\d+) parts, (\d+) distinct mesh keys, (\d+) distinct material keys, (\d+) problems", loader)
        counts = f"{m.group(1)} parts, {m.group(4)} problems" if m else "no loader line"
        # what the builds left out (W236b): the last such line counts; none at all is a fault, as is a part left out
        built = [b for l in plines if (b := re.search(r"after the builds: (\d+) parts left out, (\d+) refusals", l))]
        leftout = int(built[-1].group(1)) if built else None
        counts += f", {leftout} left out, {built[-1].group(2)} refusals" if built else ", no after-build line"
        base = TOOLS / "mesh-hashes" / (name + ".txt")
        want = hashes(base.read_text(encoding="utf-8").splitlines()) if base.exists() else []
        got = hashes(plines, "meshhash ")
        # pegasus builds one mesh per distinct content key and names it by the first part, so parts the guide builds
        # twice (equal meshes) appear once: a guide part matches when pegasus built a mesh with its hash
        gotvals = {h for _, h in got}
        wantvals = {h for _, h in want}
        same = [k for k, h in want if h in gotvals]
        differ = [f"{k}={h}" for k, h in want if h not in gotvals]
        onlyg = []
        onlyp = [f"{k}={h}" for k, h in got if h not in wantvals]
        meshes = f"{len(same)}/{len(want)} match ({len(got)} distinct built)"
        if differ or onlyg or onlyp:
            meshes += f"; differ {differ}; guide only {onlyg}; pegasus only {onlyp}"
        MASK[0] = name in MASKED
        ge, pe = events_guide(name), events_pegasus(plines)
        missed = GUIDE_CLICK_MISSED.get(name, [])
        both = [e for e in ge if e in pe]
        clicked = name in CLICKS
        nopart = [l for l in plines if "press-part: no part" in l]
        behav = (f"{len(CLICKS[name])} click(s): " if clicked else "no clicks: ") + f"{len(both)} shared event(s)"
        same = ge == [e for e in pe if e not in missed]
        if clicked and same and not nopart:
            behav += ", identical in order" + (f" (pegasus also: {missed}, the guide's baseline click missed)" if missed else "")
        if clicked and (not same or nopart):
            behdiff += 1
            # actors print a line in several writes, so another's line can tear it and an event goes unread: keep the output to tell
            raw = Path(tempfile.gettempdir()) / f"conformance-{name}-{os.getpid()}.txt"
            raw.write_text("\n".join(plines), encoding="utf-8")
            behav += f" (pegasus's output: {raw})"
        behav += "".join(f"; {l}" for l in nopart)
        if [e for e in ge if e not in pe]:
            behav += f"; guide only {[e for e in ge if e not in pe]}"
        if [e for e in pe if e not in ge]:
            behav += f"; pegasus only {[e for e in pe if e not in ge]}"
        checks = [l for l in plines if l.startswith("check ") and "FAILED" in l]
        okline = any(l == "pegasus: ok" for l in plines)
        killed = [l for l in plines if l.startswith("KILLED: ")]
        chk = "ok" if okline and not checks and not killed else f"FAILED exit {pcode}: {checks + killed}"
        clean = chk == "ok" and leftout == 0
        if name in EXPECT_FAILED:
            # the run must end FAILED, for the parts left out and nothing else, with exactly these counts
            asked = (m is not None and (int(m.group(4)), leftout) == EXPECT_FAILED[name])
            clean = asked and pcode == 1 and not okline and not checks and not killed
            chk = "FAILED, as expected" if clean else f"NOT as expected {EXPECT_FAILED[name]}: exit {pcode}, {checks + killed}"
        if loads != "ok" or (differ or onlyg or onlyp) or not clean:
            bad += 1
        rows.append(name)
        print(f"{name}: [{counts}] loads {loads} | meshes {meshes} | behaviour {behav} | pegasus checks {chk}", flush=True)
        if pcode != 0 and not clean and not checks and not killed:     # the row names no reason
            print(f"  pegasus exited {pcode} with no FAILED check or KILLED line; its output ends:")
            for l in plines[-15:]:
                print(f"    {l}")
            print("  and its error output ends:")
            for l in perrors[-15:]:
                print(f"    {l}")
    pool.shutdown()
    people.cleanup()
    lookdiff = 0
    if args.look:
        for name in names:
            if name in LOOK_VIEWS:
                text, differs = look_compare(name, Path(args.guide), Path(args.pegasus))
                lookdiff += 1 if differs else 0
                print(f"look {name}: {text}{' DIFFERS' if differs else ''}")
    print(f"{len(rows)} world(s), {bad} with a difference in loads, meshes or checks; "
          f"{sum(1 for r in rows if r in CLICKS)} with replayed clicks, {behdiff} of them with a different event list"
          + (f"; {lookdiff} with a look difference" if args.look else ""))
    return 1 if bad or behdiff or lookdiff else 0


if __name__ == "__main__":
    sys.exit(main())

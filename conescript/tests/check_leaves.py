# Checks from the compiled code that every helper native code calls through IR_LEAF is a true leaf (W226; codegen's ir.cone,
# THE LEAF HELPERS). A testing tool only: it reads a build's object files with llvm-objdump.
#
#   python check_leaves.py [BUILD_DIR ...]     the folders holding a build's package objects (conescript.obj, detmath.obj);
#                                              default: this package's build\release-nolto, or build\release with a
#                                              Cone from before row 1775
#
# The helpers are those 'mathLeaves' puts in the table (src\maths.cone). For each, and everything it can reach:
#   - every call or jump out of a function goes to a function in these objects (so no panic, no allocator, no __chkstk,
#     no memset, nothing in the runtime or interpreter), and none is indirect (a compiler's jump table inside a function
#     is allowed);
#   - no instruction that can raise an exception of its own: int, int3, ud*, hlt, div, idiv;
#   - the stack pointer moves only by push, pop and constants; each frame is under a page; no recursion;
#   - the whole depth is at most LEAF_STACK (read from codegen\src\ir.cone) less a margin.
# A control must fail, or the script is not seeing what it should: detmath's full 'sin', whose large arguments reach a
# checked array. Exit code 0 when every helper passes and the control fails.
import os, re, subprocess, sys, glob

here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.dirname(os.path.dirname(here))
OBJDUMP = os.environ.get('LLVM_OBJDUMP', r'C:\LLVM\23\bin\llvm-objdump.exe')
MARGIN = 512
PAGE = 4096
BAD = re.compile(r'^(int|int1|int3|into|ud0|ud1|ud2|hlt|div|idiv|syscall|sysenter)$')


def leaf_stack():
    text = open(os.path.join(repo, 'codegen', 'src', 'ir.cone'), encoding='utf-8').read()
    return int(re.search(r'LEAF_STACK = (\d+)u32', text).group(1))


def helper_names():
    text = open(os.path.join(repo, 'conescript', 'src', 'maths.cone'), encoding='utf-8').read()
    body = re.search(r'fn mathLeaves\(\)[^{]*\{(.*?)\n\}', text, re.S).group(1)
    return re.findall(r'l\.push\(&(\w+) as usize\)', body)


def load(dirs):
    funcs = {}                                  # symbol -> [[mnemonic, operands, reloc or None]]
    for d in dirs:
        objs = sorted(glob.glob(os.path.join(d, '*.obj')))
        if not objs:
            sys.exit('no object files in ' + d)
        for obj in objs:
            out = subprocess.run([OBJDUMP, '-d', '-r', '--no-show-raw-insn', '--x86-asm-syntax=intel', obj],
                                 capture_output=True, text=True, check=True).stdout
            cur, here_ = None, None
            for line in out.splitlines():
                m = re.match(r'^[0-9a-f]+ <(.+)>:$', line)
                if m:
                    name = m.group(1)
                    if name in funcs:
                        cur = None              # the same function in another object (a shared instantiation)
                    else:
                        cur = funcs[name] = []
                    here_ = name
                    continue
                m = re.match(r'^\s+[0-9a-f]+:\s+IMAGE_REL_\w+\s+(\S+)', line)
                if m:
                    if cur:
                        cur[-1][2] = m.group(1)
                    continue
                m = re.match(r'^\s*[0-9a-f]+:\s+(\S+)\s*(.*)$', line)
                if m and cur is not None:
                    cur.append([m.group(1), m.group(2).strip(), None, here_])
    # (a reloc line follows its instruction; the entries are [mnemonic, operands, reloc, function])
    return funcs


def target_of(ins):
    """The symbol a direct call or jump goes to, or None when it is indirect."""
    mnemonic, operands, reloc, owner = ins
    if reloc is not None:
        return None if 'ptr' in operands else reloc
    m = re.match(r'^0x[0-9a-f]+ <(.+?)(\+0x[0-9a-f]+)?>$', operands)
    return m.group(1) if m else None


def frame_and_callees(name, ins, problems):
    frame, callees = 8, []                      # the return address
    for k, i in enumerate(ins):
        mnemonic, operands, reloc, owner = i
        if BAD.match(mnemonic):
            problems.append('%s: %s %s' % (name, mnemonic, operands))
        if mnemonic == 'push':
            frame += 8
        elif operands.startswith('rsp,') and mnemonic not in ('cmp', 'test'):
            m = re.match(r'^rsp, (0x[0-9a-f]+|\d+)$', operands)
            if mnemonic == 'sub' and m:
                frame += int(m.group(1), 0)
            elif not (mnemonic == 'add' and m):
                problems.append('%s: the stack pointer is changed by "%s %s"' % (name, mnemonic, operands))
        if mnemonic == 'call' or mnemonic.startswith('j'):
            t = target_of(i)
            if t is None:
                table = (mnemonic == 'jmp' and k >= 2 and ins[k - 1][0] == 'add' and ins[k - 2][0] == 'movsxd'
                         and re.match(r'^[a-z0-9]+$', operands))
                if not table:
                    problems.append('%s: an indirect %s %s %s' % (name, mnemonic, operands, reloc or ''))
            elif t != name:
                callees.append(t)
            elif mnemonic == 'call':
                problems.append('%s: calls itself' % name)
    if frame >= PAGE:
        problems.append('%s: a frame of %d bytes, a page or more' % (name, frame))
    return frame, callees


def depth(name, funcs, problems, seen, path):
    if name in path:
        problems.append('recursion through ' + name)
        return 0
    if name in seen:
        return seen[name]
    if name not in funcs:
        problems.append('%s reaches %s, which is not in these objects' % (path[-1] if path else '?', name))
        return 0
    frame, callees = frame_and_callees(name, funcs[name], problems)
    deepest = 0
    for c in callees:
        deepest = max(deepest, depth(c, funcs, problems, seen, path + [name]))
    seen[name] = frame + deepest
    return seen[name]


def find(funcs, package, short):
    if short in funcs:                          # an 'fn @c' keeps its bare name
        return short
    want = re.compile(r'%d%s.*%d%s$' % (len(package), package, len(short), short))
    found = [s for s in funcs if want.search(s)]
    return found[0] if len(found) == 1 else None


def check(dirs):
    funcs = load(dirs)
    limit = leaf_stack() - MARGIN
    failed = 0
    names = helper_names()
    if len(names) < 6:
        print('FAILED: only %d helpers found in mathLeaves' % len(names))
        failed = 1
    for short in names:
        sym = find(funcs, 'conescript', short)
        if sym is None:
            print('FAILED %s: not found in the objects' % short)
            failed = 1
            continue
        problems, seen = [], {}
        d = depth(sym, funcs, problems, seen, [])
        if d > limit:
            problems.append('takes %d bytes of stack, over %d (LEAF_STACK %d less a margin of %d)' % (d, limit, leaf_stack(), MARGIN))
        if problems:
            failed = 1
            print('FAILED %s:' % short)
            for p in problems:
                print('    ' + p)
        else:
            print('leaf %-10s ok: %4d bytes of stack, %d function(s) reached' % (short, d, len(seen)))
    control = find(funcs, 'detmath', 'sin')
    problems = []
    if control is not None:
        depth(control, funcs, problems, {}, [])
    if control is None or not any('panic' in p for p in problems):
        print('FAILED: the control (detmath.sin, which reaches a checked array) was not refused for its panic path')
        failed = 1
    else:
        print('control detmath.sin refused, as it must be (%d reason(s), e.g. %s)' % (len(problems), next(p for p in problems if 'panic' in p)))
    return failed


if __name__ == '__main__':
    # congo test --release puts the objects in build\release-nolto from Cone row 1775 on, and in build\release before it
    built = os.path.join(repo, 'conescript', 'build')
    nolto = os.path.join(built, 'release-nolto')
    dirs = sys.argv[1:] or [nolto if os.path.isdir(nolto) else os.path.join(built, 'release')]
    failed = 0
    for d in dirs:
        print('== ' + d)
        failed |= check([d])
    print('check_leaves: ' + ('FAILED' if failed else 'all leaf helpers are true leaves'))
    sys.exit(failed)

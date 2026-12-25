# W657 handover (lane 6294, 25 Dec)

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-deep-nesting-is-told-2026-12-25.md`. Fix work (`scripts\work\fix.md`, then `code.md` from step 3).
Cause and figures: `C:\src\zz-lane-checkpoints\row-W657-design.md`. Scratch: `C:\src\zz-lanes\6294\deep` (all scripts there).

## Done
- Seen crashing on master: `C:\src\zz-lanes\6294\master-before.log`; overflow depths `bisect-master-client.log`; master exe copied to `zz-lanes\6294\master-exe\`.
- Stacks traced (lldb, `deep\bt3.ps1 -Cases <name>`, names a file made by `deep\mk.py shape:N`).
- `parser.cone`: MAX_NEST, MAX_PART_NEST, `tooDeep`; counted in part/loop, unary, statement, operator chains, 'else if'.
- `parser.cone`: `binary` is now precedence climbing (parens overflow 128 -> 240).
- `expand.cone`: part depth held in `copied`; design branch moved to `madeCopy` (copied 22.9K -> 12.2K frame; parts overflow 29 -> 43).
- Deepest in pegasus\worlds (probes, `deep\probe3.py on|off` + `depths3.py`, probes now off): parts 4 under the world, expression `D` 21 / `H` 23 (island).
- Bisect after the two splits, client (`bisect-new-client.log`): parens 240, calls 104, sum 672, parts 42, neg 1792, elseif 400, ifs 240, sumfn 672, funchain 4224.

## Numbers
MAX_PART_NEST = 20 (>= 4x4, <= half of 42; check the server). MAX_NEST must be >= 88-92 (4x22/23) and <= half the smallest overflow.
The committed MAX_NEST = 88 does NOT yet hold: calls overflow at 104.

## Next
1. `understand.cone` `stepExpr` has an 8.2K frame (calls of `max(` recurse stepExpr -> stepMath, 9K a level). Run `deep\split2.py` (not yet run; it
   splits the Path, Binary and Call arms). It writes `&PathExpr`, `&BinaryExpr`, `&CallExpr`: the payload types are in `parser.cone` as `Path`, `Binary`, `Call`
   (use `&Expr.Path` or whatever spelling Cone takes for a variant's type), so fix that first. Need calls overflow >= 176.
2. Build, then: `python -I deep\limits.py 100000 100000`, build, `loaded-run ... python deep\bisect.py <pegasus.exe> client <shapes>`; build pegasusserver and
   bisect with `server`; put the limits back (`limits.py 88 20`). If they can't hold, end `blocked` with the figures (brief: stop and report).
3. funchain (a chain of fn calls, flat text) overflows at 4224 and no text limit bounds it: check it (and derive chains, long `a.b.c...` paths, a long import chain).
   `designs` shape in shapes.py never crashed: check it really nests (designs past the limit must be told: acceptance 3).
4. Tests in `conescript\tests` (at the limit, one past, 20000; through import), message has its line; run `pegasus.exe` and `pegasus-server.exe` on them.
   Show the test fails on master. Also a `--shot` run at the limit (windowed loader thread).
5. Docs: `pegasus\doc\design\strangers-worlds.md`, `content-language.md`. `conescript\test.ps1`, `tools\meshhash` on every world, `tools\merge-checks.ps1 -Since master`.
6. An earlier probe run gave exit 1 for lodge-decor* and stress where a later one gave 0: compare against master before trusting meshhash/exit codes.
New public names: MAX_NEST, MAX_PART_NEST, tooDeep.

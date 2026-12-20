# W501 partbuild docs - HANDOVER (lane 5000)
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-pegasus-library-docs-2026-12-20.md (group C, partbuild only). Worktree C:\src\pegasus3d-wt-5000, branch lane-5000-docs-partbuild-documents-itsel. Lane folder C:\src\zz-lanes\5000.

## Done (committed)
- Every public item in partbuild/src/*.cone got a `///` by a patch tool: C:\src\zz-lanes\5000\t\patch.py with specs s_*.py (the specs hold the doc text). Files: builder, handles, helpers, openpatch, tools, edgepatch, meshfile, meshtools, partbuild (root).
- Root partbuild.cone opens with a `//!` guide with an example (mod buildone); the old header's how-it-works is kept as `//` below it.
- gen/vocabgen.cone: its two pub fns (vocabulary, toolShims) are documented by editing the generator gen_vocab.py and re-running it (`python partbuild/gen_vocab.py`; `--check` says current). Report this: generated file changed only through its generator, comments only.
- Baseline (master 81219dc3): doc 0 documented / 207 missing.

## Left (in this order)
1. partbuild/src/meshtools.cone line 6 (header list) says `deleteFacesWhere     delete the faces a FaceRule picks`; the code takes five limits (centroid y and z, normal z). Change that `//` line with the Edit tool (in-place sed is blocked by a hook) and list it as a comment/code disagreement in the report.
2. Run `lib.ps1 -Tree C:\src\pegasus3d-wt-5000 -Verb doc -Libs partbuild -Log C:\src\zz-lanes\5000` (in C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\pegasus-docs-tools\) as ONE call of loaded-run.ps1 -LrBuild -LrLane 5000 (do not nest another loaded-run inside; an earlier nested try was refused). Want 0 missing and no warning 3011; check the guide's [`links`] resolve (e.g. [`PartBuilder.make`], [`readPieces`]) and fix any.
3. Example check: copy the guide example word for word (with `mod buildone;`) into a scratch test or package, compile it with congo, keep the log in C:\src\zz-lanes\5000, remove the scratch file. It needs no window or network. It has not been compiled yet.
4. `python code-same.py C:\src\pegasus3d-wt-5000 81219dc3 partbuild` (same tools folder): must end `0 to explain`.
5. lib.ps1 -Verb test for partbuild (tests: deletefaces detaillevel holeextras meshfile openpatch written). Logs go in result.json `checks`.
6. Read the docs through once for quality: no `///` that says how it works, no fragment or lower-case start. Wording to double-check: LampRec cone/softEdge units (radians assumed, vocab type `Angle`), CameraRec aperture/exposure (the library only carries them; wording hedged), WATER_POOL ("a pool that a fall lands in"; toolWater at tools.cone ~295 maps kinds 0 fall, 2 mist).
7. quality-pass.md, commit (Co-Authored-By trailer), result.json outcome report with branch/head/worktree/checks/tests/left []. tests: repo-root commands only, e.g. `python partbuild/gen_vocab.py --check`. Say "merge-checks: left to the merge".

## Report notes
- Row numbers (W154, W165, W190a, W203, W214, W227, W235, W261, W446) are not in any `///`.
- Left out: nothing public skipped; private items untouched. Design questions: PartBuilder.keepsFirst is a test-mutant switch as a public field; PartProducts.island is a u32 code rather than an enum.

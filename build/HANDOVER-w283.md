# W283 handover (worktree C:\src\pegasus3d-wt-w283, branch w283-chess-hover; scratch C:\src\zz-w283)

Built and tested 2 Dec 18:38-19:12 (continuation lane). Rulings applied: `by:` relative to where a running transition of the field is heading, else to its value now; `to:` remembers nothing; chess.state.ddd place = `to: s` then `by: (0,-0.04,0)`.
Mutants: no-hover, no-drop (simrules.startLift). Language field names are dx,dy,dz (`by` is a Cone keyword).
Tests: conescript 17/17, partbuild 5/5, --checks 0, chess-test pass, no-hover and no-drop fail, gallery pass, conformance identical to an a4fad40 baseline.
Hub copies regenerated in C:\src\zz-knight-world\portalhub (backups *.before-w283); NOT installed.
Docs: C:\src\conescript-manual\animators.html (uncommitted in that repo), pegasus\doc\actors\sim.md.
Not done: guidebrowser\worlds\board.ddd unchanged; the guide browser's `by:` path is built but not run.
Full report: Incubator\3D Web\Sessions\lane-w283-chess-hover-report-2026-12-02.md, "Second try".

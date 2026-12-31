# W738 handover (lane 6705), 31 Dec

**State:** the code, checks, script test, fixtures and design notes are written and committed (head 2cd465cc plus this note).
Items 1 to 8 of the brief are all built; nothing is dropped.

**Run so far** (`C:\src\zz-lanes\6705\bc.ps1` = build + `pegasus --checks` plain and two mutants): the build passes; plain `--checks` exits 0;
`sound-any-world` and `sound-in-step` exit 1 on the expected lines. Logs: `C:\src\zz-lanes\6705\checks-plain.log`,
`checks-sound-any-world.log`, `checks-sound-in-step.log`, `c.log`. Command form:
`pwsh -NoProfile -File C:\src\zz-tmp\browser-turn.ps1 pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 6705 -LrCores 2 <cmd>`
(background; wait in 220 s loops).

**Not yet run:**
1. `pegasus\tools\sound-portal-test.ps1` (never run; expect to fix something), then `-Mutant sound-any-world` (must FAIL).
   Set PEGASUS_BROWSER_FILE is done inside the script. The server must be built for some picked scripts.
2. `tools\merge-checks.ps1 -Since master` (picks: build pegasus, server, accountservice, both --checks, ~37 scripts, worldlint/test.ps1).
   This covers the brief's "portal and places scripts pass as before" (places-test, portal-server-test, sound-test).
3. `quality-pass.md` (its fresh agent), report file, result.json with `checks` rows, `land.ps1 -Lane 6705`.

**Checks to list in result.json:** checkAudio (two zones; shown 0.5/0/crossing space; two noise copies; zone gone; 200 parts < 6000; device choice),
the two mutants, sound-portal-test (and its mutant), places-test, portal-server-test, sound-test, merge-checks.

**Judgement calls, for the report:**
- `zonerender.cone` -> `zonesinks.cone` with TWO actors, `ZoneRender` and `ZoneAudio`: `RenderSink.snapshot` and `AudioSink.snapshot` have one
  signature and Sim sends both, so one actor could not tell which call it was sent.
- A wave is (key, content sum): two worlds' different `sounds/glide.wav` (keyed by name) no longer share one slot (the design check's point).
- A later zone's Loader now gets `sounds(url, za)` as the first zone's does: with waves leaving, its rook glide would else be silent.
- `zoneGone` of the zone still drawn keeps it heard until the frame turns (Render is a frame or so behind Player).
- `shown` is `fadeLevel()` read once per frame in `finish`, so headless frames dim too.
- `headsetChoice` is Pegasus's own function (the package's match is private), so the made-up-names check drives the real choice.
- Item 8b: `soundJob` asks `SoundMaker.make` one recording at a time and forgets a refused key; SoundMaker itself is unchanged.
  Note: today a reload starts a new zone with a new Loader, so the mended-file test passes through that; no path re-reads on one Loader,
  so 8b has no driven mutant. Say so.
- The headset's device was not tried with a headset.
- Test lines Audio and the Loader print: `audio: the sound turns to zone N; T sounds in the mixer`, `audio: zone N hears sound K`,
  `audio: N sounds left the mixer; T in it`, `audio: the mix fell to M with the picture and is back`, `loader: sound NAME is sound K`.
- The two-noise check's sample is 46368 long (0.618034 of it is a whole sample): read between samples, white noise loses level (1.23x, not 1.41x).

**New public names:** `DrawnFrame.shown`; actor `ZoneAudio`; `Audio.zoneSnapshot/zoneSample/zonePlayOn/zoneGone`; `AudioMix.see/zoneGone/hears/tableSounds`
and fields `anyWorld`, `inStep`, `compares`, `left`, `started`; mutants `sound-any-world`, `sound-in-step`; env `PEGASUS_XR_AUDIO_DEVICE` (the old
browser's, now also Pegasus's); `pegasus\tools\sound-portal-test.ps1`, fixtures `sounddoora.ddd`, `sounddoorb.ddd`.
Design page: `C:\src\zz-lane-checkpoints\row-W738-design.md`.

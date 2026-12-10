# W319 handover (lane 3302, 8 Dec). Read the brief, then this.

## Done
- Worktree C:\src\pegasus3d-wt-w319, branch w319-laptop-strip, from master 7971759; w277-browser-menu merged and committed (cb20971).
  Conflicts: pegasus.cone `--checks` AND (both sides' checks kept); renderactor.cone RenderCore fields and constructor (both: HEAD's
  picks/wantsOut/loaders/drawnHeight, then chromeArt/xrSummons); Render.faceTo (W281) and Render.chrome (W262) both kept.
  playeractor.cone and messages.cone auto-merged. Took a few minutes.
- Builds first try: `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane <N> pwsh -NoProfile -File C:\src\pegasus3d-wt-w319\pegasus\build.ps1`
  (compiler C:\src\cone). `--checks` exit 0 (C:\src\zz-lanes\3302\checks-merge2.log): run pegasus\build\release\pegasus.exe --checks
  from pegasus\ with C:\libs\SDL3-3.4.16\lib\x64 on PATH.
- No strip/stop/full-view code written yet. A hook blocks python/shell write-mode edits: use the Edit tool.

## Findings and design (not yet built)
### Stop
- `Player.cancelCrossing` (playeractor.cone ~462) already undoes a crossing until the far zone admits: drops the far zone, resumes Sim A,
  render.crossCancelled. Watchdog and `refused` use it. `cancelNow` is the other path.
- GAP, Loader (pegasuscore/src/loaderactor.cone): `retireWorld` (~420) releases only keys already built; queued/in-flight builds still
  deliver to Render afterwards, so the second world's keys stay resident. Fix (~8 lines): field `gone: bool` (add to `init`'s Self list;
  note a field `retired` already exists for a check); retireWorld sets it; `pump` (~1013) returns if gone; `deliver` (~1180) delivers only
  if `verdict == DONE_DELIVER && !gone`; `tick` stops. Well under the brief's 50 lines.
- GAP, before cross.live: `Player.enter` (~416) awaits `loader.serverOf`. Add `entering`/`stopped` flags: travelTo and enter set entering;
  stop during it sets stopped; enter returns after the await (and at its early returns clears entering; resume Sim A for a mouth crossing).
- ✕ shows while `entering || (cross.live && !cross.admitted)`. Proximity `prepare` is not the person's crossing: shows ⟳ (judgement).
- History: `Chrome.back()/forward()` move `chrome.at` BEFORE travel (inside `click`). Save `atWas` before click; if the crossing is cancelled
  (stop, watchdog, refused, travelTo refusing because cross.live) restore `chrome.at`, bump, save. Clear it at DO_INHABIT.
  Have a `Player.stop` / goBack / goForward / reload that strip and menu both use.

### Travel location bug for local files (from reading, not run)
- history/marks hold resolved zone URLs, but `travelTo` (~910) resolves them again (`farWorld(urlOfZone(current), url)`), and `enter`,
  `startZone`, serverOf resolve `to` against worldUrl. For a local file path `resolveUrl` takes it as a sibling, so it likely doubles the
  folder. Fix: travelTo uses `url` as is and records `located = url`; `fn locate(to) String { if to == located {to} else {farWorld(worldUrl,to)} }`
  used in enter, startZone and the placeUrl compare.

### Reload
- Cross to the current URL with a FRESH zone (skip `zoneFor` in enter, a `reloading` flag), person kept at the same feet and yaw
  (placeUrl/placeFeet/placeYaw -> sim.placeAt, as W198 does). visit() of the same URL leaves history alone.

### Back's arrival
- Keep per-URL "where left" (struct `Back(url, feet, yaw)` exists, used by cards as `backs`). Pending record: panel travel = exact feet
  (drawn.newest().eye.y - eyeHeight or EYE_HEIGHT) and yaw; card = its existing out point; mouth portal = 0.7 m back from where they stand
  (so it does not re-trigger). Commit at DO_INHABIT; on back/forward set placeUrl/Feet/Yaw from it; else arrival point.

### Strip and full view (drawing)
- drawWith (renderactor.cone ~1291) renders with g.fx.render into the swapchain texture. gpu has `CommandEncoder.blitTexture`
  (C:\src\cone\packages\gpu\src\commands.cone:235; source needs COPY_SRC, destination swapchain from `createMirrorSwapChain` or COPY_DST).
  Plan: in the windowed, strip-shown case render the world into an offscreen texture (w, h-STRIP) and blit below, strip texture blitted at top.
  Check what swapchain makeGfx makes (~1659) and the --shot path (~1375/1432, offscreen g.color RGBA8 with COPY_SRC). Writing strip pixels
  with queue.writeTextureRegion (queue.cone:225) is the simplest "own top layer" (no depth at all). render has no noDepth draw flag
  (only dontCastShadow), so say so in the report. Paint the strip with ChromeCanvas (chromeart.cone), frame colour FRAME_R/G/B, so
  check trust (cardart.cone checkTrust) covers it; mutant trust-frame-open already exists. Strip pixel layout and hit test go in chrome.cone
  (pure). Address = origin (`originOf`/`siteOf` in pegasuscore/src/cards.cone); identity "GUEST".
- The mouse is in SDL relative mode (pointer held) in the window: the strip can only be clicked once released. First Esc releases
  (pegasus.cone window loop; W277 removed Esc-quits, Esc tap = `browser.menu` in data\input-bindings.map). Full view: F11 toggle in the
  shell; "Esc to leave full view" line (names the world) 3 s, again at each release; second Esc leaves full view. Esc/F11 reserved:
  see inputmap.cone `worldBind` refusals and inputcheck.cone mutant `input-world-reaches-reserved`; add key.f11 to the reserved set,
  and extend checkTrust (it already binds key.escape). SDL window fullscreen not required by the brief.
- Probes for --shot like W262/W277's PEGASUS_MENU_AT (chrome.cone ChromeProbe, playeractor.cone ~830; --shot writes a BMP under .png: convert).
  Crossing test worlds: worlds\portala.ddd / portalb.ddd, flags --cross-at / --prepare-at / --card-press (pegasus.cone ~360-390).

## Remaining
Loader fix, stop, strip, full view, back arrival, tests with mutants, 3 PNGs, --checks, commit (no push), report
Sessions\lane-w319-laptop-strip-report-2026-12-07.md (list new pub names).

## Lane 3306 (8 Dec): done, committed, builds (build exit 0; --checks NOT rerun)
- Loader `gone` fix (retireWorld stops pump/tick/deliver); mutant `retired-world-delivers`.
- pegasus/src/strip.cone (new): StripView, noStrip, stripButtonAt, STRIP_* , STRIP_PX, paint, StripArt compose pass
  (own shader data/strip.slang -> strip.spv embedded as STRIP_SPIRV; blit can't target a sub-rect, hence a pipeline), checkStripLayout
  (mutant name `strip-not-frame`, NOT yet wired into --checks at pegasus.cone ~523).
- renderactor.cone: drawWorld (all draw paths), stripArt, message Render.strip. Nothing calls it yet, so none of it has run.

## Left, with the design settled
1. Player: `stop` (flags entering/stopped around enter's `await loader.serverOf`; cancelCrossing when cross.live && !admitted; restore chrome.at from
   an `atWas` saved before back/forward; also on watchdog/refused), goBack/goForward/reload shared by strip and menu; back arrival (list of Back(url,feet,yaw)
   committed at DO_INHABIT) and the travelTo/locate fix above. Send StripView on change (address originOf(urlOfZone(current)), "this computer" for a file;
   identity "GUEST"; stop = entering || (cross.live && !cross.admitted)), from input AND script ticks.
2. Shell (pegasus.cone window loop ~660): owns pointerHeld and fullView; InputSample gets defaulted fields (pointerFree, fullView, px, py, winW).
   F11 (scancode 68) toggles full view, never forwarded as a world input. Esc: if held -> release pointer (not forwarded to the map); else if fullView ->
   leave (not forwarded); else forwarded (menu). Judgement: brief's "next Esc leaves full view" beats design section 2's "or opens menu if from F11" (report it);
   in a window Esc therefore releases first and opens the menu second. Click on world while free recaptures and is consumed; click on strip -> stripButtonAt.
   While free and menu closed, Player ignores dx/dy. lineNo bumps on entering full view and on each release in full view; lineName = world's name.
3. Reserved: key.f11 already bound `reserved` in data/input-bindings.map; add it to checkTrust's (cardart.cone ~312) slot list; mutant input-world-reaches-reserved
   covers it. Extend checkTrust to say the strip is covered (call/check paintStrip frame colour); trust-frame-open mutant.
4. Probes for headless/--shot: env PEGASUS_STRIP=1|full (strip on in a shot/headless; full pins the line), PEGASUS_STOP_AT=STEP (Player.stop),
   PEGASUS_HOLD_ADMIT=1 (Player.admitted ignores, so a crossing stays open: ✕ picture with --cross-at/--shot-after, and the cancel test: check
   "loader: world retired" and residents; `--shot` is drawn at step > --shot-after, writes BMP under .png: convert). Stop mutant: `stop-does-nothing`.
5. --checks, 3 PNGs, commit (no push), report Sessions\lane-w319-laptop-strip-report-2026-12-07.md (new pub names, how F11/Esc are reserved,
   render has no noDepth flag so the strip is its own pass, merge conflicts above).

# W322 handover (lane 3345, 8 Dec 2026). STILL NOTHING BUILT OR TESTED: expect compile errors.
Report goes to `Incubator\3D Web\Sessions\lane-w322-portal-doorway-report-2026-12-08.md`. Don't push.
A hook refuses `sed -i` and python writes: edit with Read + Edit.

## Done (lanes 3339 + 3345)
- Merge of w271 with -X ours (conflicts: chrome.cone, chromeart.cone, pegasus.cone, playeractor.cone: W277 rebuilt the menu
  W271 added to). Report them.
- chrome.cone: complete (portal, scroll, standing, places, Doorway, DoorView, ChromeProbe portal/tab/scroll/doorAt/padAt,
  checkChrome updated with scroll/store/doorway checks, takes a 4th filter-mutant arg).
- playeractor.cone: complete (Back moved to chrome; chrome.places; padStep wired + walkOk bit 4; doorChoose, openAhead,
  doorStep, doorShut, wholeOf, travelWhole, resumeAt; SHELL_DOOR_UP/DOWN; stick scroll; door script PEGASUS_DOOR_AT /
  PEGASUS_DOOR_SLOW; probe portal page; keepPlace in quit; standing from NEWS_PRIVATE/INVITED).
- pegasus.cone: SHELL_DOOR_*, Esc goes to the map when a door is up, wheel -> CK_SCROLL_*, `scripted` env, checkChrome arg.
- signin.cone: NEWS_INVITED + statedInvited (uses j.boolOr; check that spelling compiles against json).

## Left
1. renderactor.cone ~line 1885, beside `pad`: `pub async fn door(self, view: DoorView) { core.chromeArt.tellDoor(view); }`.
2. chromeart.cone:
   - struct ChromeArt (~323) lacks the pad fields the merge dropped: add `pad: PadView; padMesh: MeshHandle; padMat, padLitMat:
     MaterialHandle; padMade: bool` (init PadView(false, Vec3(0.,0.,0.), 1., false), none..., false); tellPad/drawPad/the
     draw() call are already there.
   - add `door: DoorView; doorMat: MaterialHandle; doorMade: bool`, tellDoor, drawDoor (call next to drawPad in draw, before
     `if !view.open`): own Mesh.plane(1,1.), glowing material from FRAME_R/G/B (a `pub fn doorColour()`), two posts and a
     lintel via CardArt.place(right, up, normal, centre, halfW, halfH) with right=(cos yaw,0,-sin yaw), normal=(sin yaw,0,
     cos yaw), DOOR_HALF_W/DOOR_HIGH; brighter when held; list.dontCastShadow() after each add.
   - paintPortal (~260): widen filter box and rows to x 592 (portalButtonAt already does), show v.rowStands[i] at the right,
     "n more" from v.scrollAt/v.rowsAll, end with c.strip(v.owner.view(), v.hover == BTN_CLOSE); c.frame().
     Also check the menu paints a PORTAL button where buttonAt gives BTN_PORTAL (500,222); the merge may have dropped it.
3. cardart.cone checkTrust (line 294): assert nearFrame of doorColour (world card pictures are refused it; world geometry
   is NOT checked: say so in the report).
4. Build (see how tools\sheet-test.ps1 finds it; builds through loaded-run.ps1 -LrBuild -LrLane <N>), `pegasus.exe --checks`
   exit 0 (313 ok lines on W320).
5. New tools\door-test.ps1 (model sheet-test.ps1): seed PEGASUS_BROWSER_FILE with "bookmark <url>" + "place x y z yaw <url>"
   (mm, mrad; check chrome.load), run with PEGASUS_DOOR_AT=STEP, expect "player: door run: arrived, feet X Z cm" near the
   seeded place; PEGASUS_DOOR_SLOW=MS makes stepping in early (expect "stepped into the doorway" then "through the doorway"
   and a "ready" crossing). Mutants resume-at-arrival and door-lets-in-early must fail. The script ends the door run only
   when current != 0.
6. Two PNGs into Sessions: portal scrolled (PEGASUS_CHROME_AT=5 PEGASUS_CHROME_PAGE=portal PEGASUS_CHROME_TAB=2
   PEGASUS_CHROME_SCROLL=n, --stand --shot-after N --shot FILE gives BMP; convert) and the doorway (PEGASUS_DOOR_AT with
   PEGASUS_DOOR_SLOW large so it stays open; note the script walks into it, so shoot early).
7. Report.

## For the report
- Resume for server worlds WAITS: W313 not merged; no flag added.
- "shared" standing has no source yet.
- Judgement calls: choosing the world you are in just closes the panel; the menu's own mark/history rows travel at once
  (with resume), only the portal page opens a doorway; a doorway held longer than the crossing limit closes.
- New public names: BTN_PORTAL/BROWSER/QUERY/TAB/ROW, PAGE_*, TAB_*, MOST_ROWS, MOST_DIRECTORY, PAD_*, CK_SCROLL_*,
  STAND_*, standingWord, WorldStanding(s), Back/Backs (moved), DOOR_*, Doorway, DoorView, PadView, portalButtonAt,
  Chrome.{openPortal,hit,portalRows,scrollBy,standingOf,noteStanding,keepPlace}, SHELL_DOOR_UP/DOWN, NEWS_INVITED,
  Render.pad/door, ChromeArt.tellPad/tellDoor, Player.openAhead (check against git diff).

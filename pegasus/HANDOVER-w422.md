# W422 handover (lane 4106 -> successor), nothing built yet; design settled after reading the code

Brief: Sessions\brief-w422-headset-panels-and-keyboard-2026-12-11.md (items 3-5 only, per browser-chain-split). Worktree C:/src/pegasus3d-wt-4106, branch w422-headset-screens, from master 7b2b7c7.
Master already has: W428 scaffold `pegasus/src/xrpanel.cone` (XrPanels: wrist + keyboard, no-depth pass, checkXrPanels, mutants panel-depth-on/wrist-always,
--panel-proof), shared `vkeys/` package (kbLayout, kbKeyAt, kbPress, kbFind; studio uses it), W420 desksheet.cone (DeskForm, deskGeo, paintDeskSheet, pieceAt),
W427 overlay.cone (desktop menu/portal painters), surface.cone KitSurface (button(id,label,x,y,w,h,primary,hot) x,y top-left; hitRect; hitAt; card; field).
So W422 item 4's "move vkeys" is DONE by W428: say so in the report.

## Design chosen (all in Player/Render; a new file pegasus/src/xrscreens.cone)
- xrscreens.cone: XS_DEG_PER_PX = 0.10 (a 42-px field = 4.2 deg, 15-px body = 1.5 deg). Kinds MENU 540x430 @0.8 m, SHEET 472x540 @0.9 m (deskGeo(form,stage,472,540,0): winH 540 = tier 1; check
  card fits and each control min side >= 4 deg), PORTAL 640x~500 @0.9 m. Pure fns: xsSized(place: PanelPlace, kind) -> PanelPlace with halfW/halfH by angle (Player and Render both use it, so hits agree),
  xsPlace(eye,yaw,kind) chest height (menu eye.y-0.3, sheet eye.y-0.12), facing the eye; xsKeysPlace(screen) below the screen same orientation; xsPixel(place,wpx,hpx,from,along) via chrome.cone panelHit
  (it returns px in PANEL_W x PANEL_H: scale by wpx/PANEL_W); xsKeyAt(keys,px,py) via kbKeyAt with ux=(px-24)/48 (keys drawn at 24+k.x*48 in xrpanel buildKeyboard).
- Own kit painters from ChromeView (view.open && !view.desk && isXr): MENU = header button BTN_GUEST (guest: "Sign in", else name "Signed in") + 3x3 buttons with ids BTN_PORTAL, BTN_HOME, BTN_ADD, BTN_HISTORY,
  BTN_WORLD_MENU, BTN_BUILDING, BTN_MUTE, BTN_SAFE, BTN_PROFILES (chrome.press(id) does them all; toggles show On/Off from v.mode==2, v.muted, v.safe); body OV_BODY_PROFILES = list BTN_MARK+i + back BTN_BROWSER.
  PORTAL = title, search BTN_QUERY, 4 tabs BTN_TAB+tab (tabAt/tabLabel in overlay.cone), 5 rows BTN_ROW+n with mark/name/address (rowTitles/rowAddrs, scrollAt), Up/Down buttons (synthetic ids; add chrome.scrollWithin(steps, shown=5) since scrollBy is bounded by MOST_ROWS).
  SHEET = deskGeo + paintDeskSheet (hits via pieceAt on panel px) with a PointerSample built from the beam.
- Render (renderactor.cone `chrome(view)` ~l.1909): in xr, send the view to xrPanels.tell(view) and chromeArt.tell(blankView()) (stop the old bitmap panel). XrPanels (xrpanel.cone) gets a third Kit `kitScreen`
  (own text slots), three surfaces (menu/sheet/portal; mark dirty on kind switch, stamp = rev+hover+kind), drawn in drawEye through drawPanel (g.kit.bindSurface works for surfaces of other kits, as the keyboard does);
  place from xsSized(view.place, kind). Keyboard shown when Player says so: new `pub async fn keys(self, up: bool, hot: i32, shift: bool)` -> xrPanels.setKeyboard; keyboard place = xsKeysPlace(sized screen place) (Player and Render compute the same).
- Player (playeractor.cone): xr menu opens (l.~1979 and the summon l.~2011) with xsPlace instead of wristPlace; hits: replace chrome.hit/click xr calls with my layout (p.x/PANEL_W*wpx). Pointing away + pull (ray.pulls != seenPulls and no hit) closes the menu.
  Sheet: sheetStep xr -> use sheetDeskStep with a PointerSample from the beam (refactor it to take ptr and fullView), drop the keypad (sheet.cone's SHEET_NAME band flow): `NEWS_NEW && xr` special case at ~l.424 removed,
  openSign opens SHEET_REGISTER in xr when not knownBefore, remove the `!xr` guards at ~l.750-800 scripted paths as needed. sheetPlace = xsPlace(...) (l.358). Keyboard: Player hit-tests the keys panel (ray -> xsPixel -> xsKeyAt), kbPress -> text into i.text/sheet.d.typeText or chrome.typeByte (portal query), sc 42 backspace=CK_BACKSPACE, 40 enter, 43 tab (CK_TAB), 79/80/81/82 arrows; scroll the date list with ray.walk (stick) -> sheet.d.scrollDrop.
  HandRay carries ONE ray: the hand that pressed, else right, else left; say that "either beam points" is that.
- Checks (add xrscreens check into `pegasus --checks`, pegasus.cone ~l.593 next to checkXrPanels): layouts inside their panel at texture size; every hit rect >= 4 deg min side & body text >= 1.0 deg; beam on key "m" via the Player path types "m" (pure fn); menu 3x3 ids and sheet pieceAt agree with painted hits.
  Mutant `panel-depth-on` already exists: the brief wants a check that draws a part between eye and panel and finds pixels hidden — xrpanel.cone's check 5 uses panelPixelShown (CPU model); strengthen only if cheap.
  Mutant `wrist-always` exists with pose check. Shots: w422-*.png in Sessions\ (texture dump of each panel + one composed view each with PEGASUS_TEST_WINDOW=away; --panel-proof exists for wrist|keys|both on the desktop frame: extend with menu|sheet|portal).
- Build/test only through `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 4106 pwsh -NoProfile -File pegasus\build.ps1`; studio checks (guidebrowser) must still pass.
- Report to Sessions\lane-w422-headset-report-2026-12-11.md: sizes in degrees, wrist test (W428's 45 deg cone), where keyboard lives (vkeys/ package), shots, Jon's three first steps, pushed hash. Merge yourself, no force push.

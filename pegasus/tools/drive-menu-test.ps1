# Covers: pegasus/src/chrome.cone, pegasus/src/menuscreens.cone, pegasus/src/menuicons.cone, pegasus/src/overlay.cone, pegasus/src/surface.cone, pegasus/src/theme.cone, pegasus/src/drive.cone, pegasus/src/playeractor.cone
# Covers: pegasus/tools/drive-lib.ps1, pegasus/tools/drive/back.drive, pegasus/tools/drive/menu*.drive, pegasus/tools/drive/portal.drive, pegasus/tools/fixtures/first.ddd, pegasus/tools/fixtures/portal*.ddd
# W427, W584: the menu and the portal by the mouse and the keys, in real windows (pegasus.exe): Back, the portal page, the menu's shortcuts.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-menu-test.ps1 [-Mutants]
# -Mutants adds the runs broken on purpose (menu-shortcut-dead: Ctrl+L ignored; menu-sky-unread: the menu is told no time;
# menu-done-stays: Done building leaves the person building), each of which must fail its check. A merge does not run them:
# whoever changes this test runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$out = Join-Path (Split-Path -Parent $PSScriptRoot) 'build\drive-menu'
. (Join-Path $PSScriptRoot 'testenv.ps1')
. (Join-Path $PSScriptRoot 'drive-lib.ps1')

$first = 'tools\fixtures\first.ddd'
$portala = 'tools\fixtures\portala.ddd'
$back = "$here\drive\back.drive"
$portal = "$here\drive\portal.drive"
$menu = "$here\drive\menu.drive"
# The portal page: bookmarks (portalb first, then 13 more so the list scrolls), the wheel, a row, the doorway
$portalPerson = @('bookmark tools/fixtures/portalb.ddd', 'place 3000 0 2000 0 tools/fixtures/portalb.ddd') + (1..13 | ForEach-Object { "bookmark worlds/filler$_.ddd" })
$windows = @(
  @{ Name = 'back'; World = $portala; Script = $back }
  @{ Name = 'portal'; World = $portala; Script = $portal; Person = $portalPerson }
  @{ Name = 'menu'; World = $first; Script = $menu; Person = @('bookmark worlds/filler1.ddd') }
  # W680: a world that keeps a time (its sky's clock stands at 12.0): the title bar's When, and the name's switch both ways
  @{ Name = 'menu-time'; World = 'worlds\island-sky.ddd'; Script = "$here\drive\menu-time.drive" }
  # W680: Build this world and Done building, by the mouse: the mode goes to building and back
  @{ Name = 'menu-build'; World = $first; Script = "$here\drive\menu-build.drive" }
)
# the modes the input map's lines named, in order, each once until it changes
function Modes($log) { ((Lines $log '^input: (using|building):') | ForEach-Object { $_ -replace '^input: (\w+):.*', '$1' } | Get-Unique) -join ',' }
if ($Mutants) {
  $windows += @{ Name = 'menu-build-mutant'; World = $first; Script = "$here\drive\menu-build.drive"; Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-done-stays' } }
  $windows += @{ Name = 'menu-mutant'; World = $first; Script = $menu; Person = @('bookmark worlds/filler1.ddd'); Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-shortcut-dead' } }
  $windows += @{ Name = 'menu-time-mutant'; World = 'worlds\island-sky.ddd'; Script = "$here\drive\menu-time.drive"; Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-sky-unread' } }
}
$r = Run-Script $windows

$l = $r['back'].Log
Check 'back: the person crossed to portalb' ((Lines $l 'player: crossing to').Count -ge 1)
Check 'back: the menu opened Travel, where Back is' ((Lines $l 'browser: menu Travel').Count -ge 1)
Check 'back: arriving shut the menu' ((Lines $l '^shell: menu shut').Count -ge 1)   # (anchored: the run's own "drive: FAILED: ... shell: menu shut" line must not count)
Check 'back: Ctrl+L in the open menu opened no portal' ((Lines $l 'browser: portal opened').Count -eq 0)
Check 'back: Alt+Right and Alt+Left crossed again (four crossings in all)' ((Lines $l 'player: crossing to').Count -eq 4)
Check 'back: and the person came back to portala' ((Lines $l 'player: crossing to') -join ',' -match 'portalb.*portala')

$l = $r['portal'].Log
Check 'portal: a doorway opened to portalb' ((Lines $l 'a doorway opens to tools/fixtures/portalb.ddd').Count -ge 1)
Check 'portal: the person stepped into it and went through' ((Lines $l 'through the doorway').Count -ge 1)

$l = $r['menu'].Log
Check 'menu: as the character the world strip listed this world''s places, and picking one asked for the jump and shut the menu' ((Lines $l 'browser: menu Waypoints').Count -ge 1 -and (Lines $l 'browser: jump to lodge').Count -eq 1)
Check 'menu: as the person the click on the world strip and Ctrl+H each opened Travel' ((Lines $l 'browser: menu Travel').Count -ge 2)
Check 'menu: Ctrl+L opened the portal' ((Lines $l 'browser: portal opened').Count -ge 1)
Check 'menu: Ctrl+D bookmarked the world' ((Lines $l 'browser: bookmarked').Count -eq 1)
Check 'menu: a click off the card shut the menu' ((Lines $l 'shell: menu shut').Count -ge 4)

$l = $r['menu-time'].Log
Check "menu-time: the menu had the world's own time from its sky (12:00)" ((Lines $l "menu: the world's time 12:00").Count -ge 1)
Check 'menu-time: a click on When opened the When screen' ((Lines $l 'browser: menu When').Count -ge 1)
Check 'menu-time: the name switched to the person''s screen and back' (((Lines $l 'browser: menu (You|Here)') -join ',') -match 'menu You.*menu Here')
Check 'menu-time: Tab in the open menu switched to the person, and with it shut did nothing' (((Lines $l 'browser: menu (You|Here)') -join ',') -eq 'browser: menu You,browser: menu Here,browser: menu You' -and (Lines $l '^shell: menu open').Count -eq 1 -and (Lines $l '^input: building:').Count -eq 0)

$m = Modes $r['menu-build'].Log
Check "menu-build: Build this world turned building on and Done building turned it off ($m)" ($m -eq 'using,building,using')
if ($Mutants) {
  $m = Modes $r['menu-build-mutant'].Log
  Check "menu-build: with menu-done-stays the person is left building ($m)" ($m -eq 'using,building')
  $m = $r['menu-mutant']
  Check 'menu: with menu-shortcut-dead the script FAILS (Ctrl+L opens nothing)' ($m.Proc.ExitCode -ne 0 -or -not (Select-String -Path $m.Log -Pattern 'drive: done' -Quiet))
  $m = $r['menu-time-mutant']
  Check 'menu-time: with menu-sky-unread the script FAILS (the menu is told no time)' ($m.Proc.ExitCode -ne 0 -or -not (Select-String -Path $m.Log -Pattern 'drive: done' -Quiet))
}
Finish-Test

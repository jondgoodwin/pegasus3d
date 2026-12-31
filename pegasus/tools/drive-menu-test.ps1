# Covers: pegasus/src/chrome.cone, pegasus/src/menuscreens.cone, pegasus/src/menuicons.cone, pegasus/src/overlay.cone, pegasus/src/surface.cone, pegasus/src/theme.cone, pegasus/src/drive.cone, pegasus/src/playeractor.cone
# Covers: pegasus/tools/drive-lib.ps1, pegasus/tools/drive/back.drive, pegasus/tools/drive/menu*.drive, pegasus/tools/drive/portal.drive, pegasus/tools/fixtures/first.ddd, pegasus/tools/fixtures/portal*.ddd, pegasus/tools/fixtures/places-menu.ddd, pegasus/tools/fixtures/places-far.ddd
# W427, W584: the menu and the portal by the mouse and the keys, in real windows (pegasus.exe): Back, the portal page, the menu's
# shortcuts, and the page of places (by the mouse, and in a headset with none, PEGASUS_XR_SIM, by the beam and the trigger).
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-menu-test.ps1 [-Mutants]
# -Mutants adds the runs broken on purpose (menu-shortcut-dead: Ctrl+L ignored; menu-sky-unread: the menu is told no time;
# menu-done-stays: Done building leaves the person building; place-pick-dead: picking a place does nothing), each of which must
# fail its check. A merge does not run them:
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
  # the page of places: three titled arrivals, the middle one imported
  @{ Name = 'menu-places'; World = 'tools\fixtures\places-menu.ddd'; Script = "$here\drive\menu-places.drive" }
)
$places = 'tools\fixtures\places-menu.ddd'
# the modes the input map's lines named, in order, each once until it changes
function Modes($log) { ((Lines $log '^input: (using|building):') | ForEach-Object { $_ -replace '^input: (\w+):.*', '$1' } | Get-Unique) -join ',' }
if ($Mutants) {
  $windows += @{ Name = 'menu-build-mutant'; World = $first; Script = "$here\drive\menu-build.drive"; Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-done-stays' } }
  $windows += @{ Name = 'menu-mutant'; World = $first; Script = $menu; Person = @('bookmark worlds/filler1.ddd'); Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-shortcut-dead' } }
  $windows += @{ Name = 'menu-time-mutant'; World = 'worlds\island-sky.ddd'; Script = "$here\drive\menu-time.drive"; Broken = $true; Env = @{ PEGASUS_MUTANT = 'menu-sky-unread' } }
  $windows += @{ Name = 'menu-places-mutant'; World = $places; Script = "$here\drive\menu-places.drive"; Broken = $true; Env = @{ PEGASUS_MUTANT = 'place-pick-dead' } }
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
Check 'menu: as the person the click on the world strip and Ctrl+H each opened Travel' ((Lines $l 'browser: menu Travel').Count -ge 2)
Check 'menu: Ctrl+L opened the portal' ((Lines $l 'browser: portal opened').Count -ge 1)
Check 'menu: Ctrl+D bookmarked the world' ((Lines $l 'browser: bookmarked').Count -eq 1)
Check 'menu: a click off the card shut the menu' ((Lines $l 'shell: menu shut').Count -ge 4)

$l = $r['menu-time'].Log
Check "menu-time: the menu had the world's own time from its sky (12:00)" ((Lines $l "menu: the world's time 12:00").Count -ge 1)
Check 'menu-time: a click on When opened the When screen' ((Lines $l 'browser: menu When').Count -ge 1)
Check 'menu-time: the name switched to the person''s screen and back' (((Lines $l 'browser: menu (You|Here)') -join ',') -match 'menu You.*menu Here')
Check 'menu-time: Tab in the open menu switched to the person, and with it shut did nothing' (((Lines $l 'browser: menu (You|Here)') -join ',') -eq 'browser: menu You,browser: menu Here,browser: menu You' -and (Lines $l '^shell: menu open').Count -eq 1 -and (Lines $l '^input: building:').Count -eq 0)

# a pick of the second place: it was listed in the author's order, the menu shut as the fade began, and the person is there
function Get-LineNumber($log, $pattern) { (Select-String -Path $log -Pattern $pattern | Select-Object -First 1).LineNumber }
function Test-Pick($log, $how) {
  $listed = "lists 3 places: 'The lodge' \(arrivals.lodge\) 'The pier' \(arrivals.places-far.pier\) 'The tower' \(arrivals.tower\)"
  $opened = Get-LineNumber $log 'browser: menu Waypoints'
  $there = Get-LineNumber $log "the person arrives at 'arrivals.places-far.pier' \(60"
  $jumped = Get-LineNumber $log '^player: jumped'   # (anchored: a drive script's own "never held" line must not count)
  $shut = @(Select-String -Path $log -Pattern '^shell: menu shut' | Where-Object { $_.LineNumber -gt $opened -and (-not $jumped -or $_.LineNumber -lt $jumped) })
  Check "${how}: the page of places opened, and the world's three were listed in the author's order" ($opened -and (Lines $log $listed).Count -ge 1)
  Check "${how}: picking the second put the person there" ($there -and $jumped -and $opened -lt $there)
  Check "${how}: and the menu shut as the view faded" ($shut.Count -ge 1)
}
Test-Pick $r['menu-places'].Log 'places, by the mouse'

# the same in a headset with none: the beam on the top bar's middle and on the second place, and the trigger (the menu shuts)
function Invoke-Headset($name, $mutant) {
  $script = Join-Path $out "$name.xrsim"
  Set-Content $script @('wait 2500', 'menu', 'wait 800', 'aim menu Travel', 'wait 300', 'pull', 'wait 800', "shot $out\$name.bmp", 'wait 300',
    'aim menu The pier', 'wait 300', 'pull', 'wait 1500', 'expect closed')   # (the file's end quits; a 'done' line would not)
  $log = Join-Path $out "$name.log"
  $env:PEGASUS_XR_SIM = $script
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $person = Join-Path $out "$name-person.txt"
  Remove-Item $person -ErrorAction SilentlyContinue
  $env:PEGASUS_BROWSER_FILE = $person
  try {
    $p = Start-Process -NoNewWindow -PassThru $exe -ArgumentList @('--no-audio', '--world', $places) -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: $name"; Stop-Process -Id $p.Id -Force }
  } finally {
    Remove-Item Env:PEGASUS_XR_SIM, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
    $env:PEGASUS_BROWSER_FILE = $testPerson
  }
  $log
}
$h = Invoke-Headset 'places-xr' ''
Check 'places, in the headset: the script ran to its end with the menu closed' ((Lines $h 'xrsim: done').Count -eq 1 -and (Lines $h 'xrsim: FAILED').Count -eq 0)
Test-Pick $h 'places, in the headset'
if ($Mutants) {
  $l = $r['menu-places-mutant'].Log
  Check 'places, by the mouse: with place-pick-dead the page opens, the row is pressed and nobody jumps' ((Lines $l 'browser: menu Waypoints').Count -ge 1 -and (Lines $l '^player: jumped').Count -eq 0 -and (Lines $l '^drive: FAILED: the log never held: player: jumped').Count -eq 1)
  $l = Invoke-Headset 'places-xr-mutant' 'place-pick-dead'
  # the one failure must be the script's last line: the page opened, the beam found the second place, and the menu stayed open
  Check 'places, in the headset: with place-pick-dead nobody jumps and the menu stays' ((Lines $l 'browser: menu Waypoints').Count -ge 1 -and (Lines $l '^player: jumped').Count -eq 0 -and (Lines $l '^xrsim: FAIL closed').Count -eq 1 -and (Lines $l '^xrsim: FAILED \(1\)').Count -eq 1)
}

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

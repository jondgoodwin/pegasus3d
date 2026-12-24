# W333: the shell driven in a real window by injected SDL events (--drive, tools\drive\*.drive). Runs each script, reads the result from the log.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-test.ps1     (opens a real 1280x720 window for each script)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$env:PEGASUS_UI_SCALE = '1.0'   # W427: the scripts click at absolute points of the menu and the portal (drive\menu.drive)
$testPerson = $env:PEGASUS_BROWSER_FILE   # W490: what the tests go back to after a script's own person file (never unset: unset is the person's own)
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Run-Script($name, $world, $extra, $cwd = $pg, $script = (Join-Path $here "drive\$name.drive")) {
  $log = Join-Path $out "$name.log"
  # (a path with a space is quoted: Start-Process joins the list into one line)
  $argList = @('--no-audio', '--world', $world, '--drive', $script, '--drive-log', $log, '--drive-dir', $out) + $extra | ForEach-Object { if ("$_" -match ' ') { "`"$_`"" } else { $_ } }
  $p = Start-Process -NoNewWindow $exe -ArgumentList $argList `
    -WorkingDirectory $cwd -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $name" }
  Check "$name ran to its end" ((Test-Path $log) -and (Select-String -Path $log -Pattern 'drive: done' -Quiet) -and $p.ExitCode -eq 0)
  Check "${name}: the window's Vulkan run printed no validation error" (-not (Select-String -Path "$log.err" -Pattern 'Vulkan error' -Quiet))
  $log
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }

$l = Run-Script 'fullview' 'tools\fixtures\first.ddd' @()
Check 'fullview: shot 0 is 1280x720' ((Lines $l 'fullview-0-normal.bmp \(1280x720\)').Count -eq 1)
Check 'fullview: F11 went to full view' ((Lines $l 'shell: full view on').Count -eq 1)
Check 'fullview: Esc left full view' ((Lines $l 'shell: esc does [34]') -join ',' -match 'does 4')
Check 'fullview: the window is 1280x720 again' ((Lines $l 'fullview-4-back.bmp \(1280x720\)').Count -eq 1)
# the line shows, then fades: the shots 1 and 2 differ in the line's box (top centre), shot 2 matches the world only
Add-Type -AssemblyName System.Drawing
function Box-Sum($file) {
  $b = [System.Drawing.Bitmap]::FromFile($file); $s = 0
  for ($x = 760; $x -lt 1160; $x += 4) { for ($y = 24; $y -lt 80; $y += 4) { $c = $b.GetPixel($x, $y); $s += $c.R + $c.G + $c.B } }
  $b.Dispose(); $s
}
$a = Box-Sum (Join-Path $out 'fullview-1-line.bmp'); $b2 = Box-Sum (Join-Path $out 'fullview-2-faded.bmp')
Check 'fullview: the line is drawn, then gone after its fade' ($a -ne $b2)

$l = Run-Script 'esc' 'tools\fixtures\first.ddd' @()
Check 'esc: the menu opens, then closes (in that order)' ((Lines $l 'shell: (menu open|menu shut)') -join ',' -match 'menu open.*menu shut')
Check 'esc: the first Esc is 5 (open), the second 2 (close)' ((Lines $l 'shell: esc does') -join ',' -match 'does 5.*does 2')
# W407: the mouse stays free. Motion with no button held does not turn (the yaw in the step lines stays 0 up to "look on"); a right-drag does, and the release gives it back.
# (The shots are not compared by hash: the scene itself moves a little.)
function Yaws($log, $stopAt) {
  $y = @()
  foreach ($line in (Get-Content $log)) { if ($stopAt -and $line -match $stopAt) { break }; if ($line -match '^step \d+ feet .* yaw (-?[\d.]+)') { $y += [double]$Matches[1] } }
  $y
}
$l = Run-Script 'look' 'tools\fixtures\first.ddd' @()
$free = @(Yaws $l 'shell: look on')
Check 'look: free motion did not turn the view (yaw 0 until the look began)' ($free.Count -ge 2 -and @($free | Where-Object { $_ -ne 0 }).Count -eq 0)
Check 'look: the right-drag turned it' (@(Yaws $l $null | Where-Object { $_ -ne 0 }).Count -ge 1)
Check 'look: the look began and ended' ((Lines $l 'shell: look (on|off)') -join ',' -match 'look on.*look off')
$env:PEGASUS_MUTANT = 'pointer-captured'
$keep = $fail
$l = Run-Script 'look' 'tools\fixtures\first.ddd' @()      # (its wait-log for "look on" gives up: the run's own checks are not the test's)
$fail = $keep
Remove-Item Env:PEGASUS_MUTANT
Check 'look MUTANT pointer-captured: free motion turned the view, and the test sees it' (@(Yaws $l $null | Where-Object { $_ -ne 0 }).Count -ge 1)
$clicks = Join-Path $here 'fixtures\clicks.ddd'
$l = Run-Script 'click' $clicks @()
Check 'click: the left box, away from the centre, was pressed' ((Lines $l 'lift by \(0\.000, 0\.010, 0\.000\)').Count -ge 1)
Check 'click: the right box was pressed' ((Lines $l 'lift by \(0\.000, 0\.020, 0\.000\)').Count -ge 1)
$env:PEGASUS_MUTANT = 'pick-centre'
$keep = $fail
$l = Run-Script 'click' $clicks @()      # (its wait-log gives up after 60 s and the run is stopped: its own run checks are not the test's)
$fail = $keep
Remove-Item Env:PEGASUS_MUTANT
Check 'click MUTANT pick-centre: the run does not press the boxes (the test sees it)' ((Lines $l '^sim: step .*lift by').Count -eq 0)
$l = Run-Script 'back' 'tools\fixtures\portala.ddd' @()
Check 'back: the person crossed to portalb' ((Lines $l 'player: crossing to').Count -ge 1)
Check 'back: the menu opened Travel, where Back is' ((Lines $l 'browser: menu Travel').Count -ge 1)
Check 'back: arriving shut the menu' ((Lines $l '^shell: menu shut').Count -ge 1)   # (anchored: the run's own "drive: FAILED: ... shell: menu shut" line must not count)
Check 'back: Ctrl+L in the open menu opened no portal' ((Lines $l 'browser: portal opened').Count -eq 0)
Check 'back: Alt+Right and Alt+Left crossed again (four crossings in all)' ((Lines $l 'player: crossing to').Count -eq 4)
Check 'back: and the person came back to portala' ((Lines $l 'player: crossing to') -join ',' -match 'portalb.*portala')
$env:PEGASUS_INPUT_WORLD = 'key.escape=world.x;key.f11=world.x;primary=world.jump'
$l = Run-Script 'reserved' 'tools\fixtures\first.ddd' @()
Remove-Item Env:PEGASUS_INPUT_WORLD
Check 'reserved: the world was refused Esc' ((Lines $l 'input: refused: key.escape is a reserved input').Count -eq 1)
Check 'reserved: and F11 (not a slot)' ((Lines $l 'input: refused: key.f11').Count -eq 1)
Check 'reserved: a slot was bound' ((Lines $l 'input: the world binds primary').Count -eq 1)
Check 'reserved: Esc and F11 still did the shell''s' ((Lines $l 'shell: (esc does|full view)') -join ',' -match 'does 5.*does 2.*full view on.*does 4')

# The portal page: bookmarks (portalb first, then 13 more so the list scrolls), the wheel, a row, the doorway
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'portal-person.txt'
Set-Content $env:PEGASUS_BROWSER_FILE (@('bookmark tools/fixtures/portalb.ddd', 'place 3000 0 2000 0 tools/fixtures/portalb.ddd') + (1..13 | ForEach-Object { "bookmark worlds/filler$_.ddd" }))
$l = Run-Script 'portal' 'tools\fixtures\portala.ddd' @()
$env:PEGASUS_BROWSER_FILE = $testPerson
Check 'portal: a doorway opened to portalb' ((Lines $l 'a doorway opens to tools/fixtures/portalb.ddd').Count -ge 1)
Check 'portal: the person stepped into it and went through' ((Lines $l 'through the doorway').Count -ge 1)

# W427: the menu and the portal by the mouse and the keys; the mutant menu-shortcut-dead (Ctrl+L ignored) must fail the same script
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'menu-person.txt'
Set-Content $env:PEGASUS_BROWSER_FILE @('bookmark worlds/filler1.ddd')
$l = Run-Script 'menu' 'tools\fixtures\first.ddd' @()
Check 'menu: Esc opened the menu, and the click on the world strip and Ctrl+H each opened Travel' ((Lines $l 'browser: menu Travel').Count -ge 2)
Check 'menu: Ctrl+L opened the portal' ((Lines $l 'browser: portal opened').Count -ge 1)
Check 'menu: Ctrl+D bookmarked the world' ((Lines $l 'browser: bookmarked').Count -eq 1)
Check 'menu: a click off the card shut the menu' ((Lines $l 'shell: menu shut').Count -ge 4)
$env:PEGASUS_MUTANT = 'menu-shortcut-dead'
$mlog = Join-Path $out 'menu-mutant.log'
$p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd', '--drive', (Join-Path $here 'drive\menu.drive'), '--drive-log', $mlog, '--drive-dir', $out) `
  -WorkingDirectory $pg -RedirectStandardOutput $mlog -RedirectStandardError "$mlog.err" -PassThru
if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
Remove-Item Env:PEGASUS_MUTANT
$env:PEGASUS_BROWSER_FILE = $testPerson
Check 'menu: with menu-shortcut-dead the script FAILS (Ctrl+L opens nothing)' ($p.ExitCode -ne 0 -or -not (Select-String -Path $mlog -Pattern 'drive: done' -Quiet))

# W628: the menu's cards open their worlds wherever Pegasus was started, and a full path typed in the address field opens that world.
# The start folder is empty (no worlds in it); the web world is served by worldserve over https with a throwaway certificate.
$empty = Join-Path $out 'empty-start'
New-Item -ItemType Directory -Force $empty | Out-Null
$first = Join-Path $here 'fixtures\first.ddd'
function Door($log) { (Lines $log 'a doorway opens to') -join ',' }
foreach ($card in 'showcase', 'home') {
  $l = Run-Script $card $first @() $empty
  Check "${card} from an empty start folder: a doorway to the island, and through it" ((Door $l) -match 'opens to [A-Za-z]:.*island\.ddd' -and (Lines $l '^player: through the doorway').Count -ge 1)
}
$certs = Join-Path $out 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$sOut = Join-Path $out 'serve.out'
$there = Join-Path $out 'a world\there.ddd'     # a world on this computer, in a folder with a space in its name
New-Item -ItemType Directory -Force (Split-Path $there) | Out-Null
Copy-Item (Join-Path $here 'fixtures\portalb.ddd') $there -Force
$typed = $there -replace '\\', '/'
# the served folder: first.ddd, and portala.ddd with its door's 'to' naming that file on this computer
$webRoot = Join-Path $out 'webroot'
New-Item -ItemType Directory -Force $webRoot | Out-Null
Copy-Item (Join-Path $here 'fixtures\first*.ddd') $webRoot -Force
$portal = Get-Content (Join-Path $here 'fixtures\portala.ddd') -Raw
$portal.Replace('to: portalb', "to: `"$typed`"") | Set-Content (Join-Path $webRoot 'local-door.ddd')
$portal.Replace('to: portalb', "to: `"file:///$typed`"") | Set-Content (Join-Path $webRoot 'local-door-file.ddd')
$portal.Replace('to: portalb', "to: `"$there`"") | Set-Content (Join-Path $webRoot 'local-door-backslash.ddd')
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $webRoot, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $sOut -RedirectStandardError (Join-Path $out 'serve.err') -PassThru -NoNewWindow
try {
  $port = $null
  for ($i = 0; $i -lt 50 -and -not $port; $i++) { Start-Sleep -Milliseconds 200; if ((Get-Content $sOut -Raw -ErrorAction SilentlyContinue) -match ' on (\d{3,5})') { $port = $Matches[1] } }
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  $web = "https://127.0.0.1:$port/first.ddd"
  $l = Run-Script 'showcase-web' $web @() $empty (Join-Path $here 'drive\showcase.drive')
  Check 'showcase from a web world: the doorway is to the island file on this computer, and through it' ((Door $l) -match 'opens to [A-Za-z]:.*island\.ddd' -and (Lines $l '^player: through the doorway').Count -ge 1)
  # A: a full path, in a folder with a space in its name, typed in the menu's address field; then Back
  $steps = Join-Path $out 'typed-path.drive'
  Set-Content $steps @('wait-log arrival: all parts drawn', 'wait 300', 'key esc', 'wait-log shell: menu open', 'wait 400', 'key ctrl-l', 'wait 500',
    "type $typed", 'wait 300', 'shot typed-path.bmp', 'key enter', 'wait-log player: the person inhabits zone 1', 'wait 2000',
    'key esc', 'wait 800', 'click 640 182', 'wait 600', 'click 352 250', 'wait 6000', 'shot typed-back.bmp')
  $l = Run-Script 'typed-path' $web @() $empty $steps
  $went = Lines $l "browser's panel travels to"
  Check 'typed path: the person went to the local world and arrived' (($went -join ',') -match ([regex]::Escape($typed)) -and (Lines $l '^player: the person inhabits zone 1').Count -ge 1)
  Check 'typed path: Back returned to the web world' ($went.Count -eq 2 -and $went[-1] -match [regex]::Escape($web))
  # a typed path that is not there says what a missing local world says
  $steps = Join-Path $out 'typed-missing.drive'
  Set-Content $steps @('wait-log arrival: all parts drawn', 'wait 300', 'key esc', 'wait-log shell: menu open', 'wait 400', 'key ctrl-l', 'wait 500',
    "type $($typed -replace 'there\.ddd', 'gone.ddd')", 'wait 300', 'key enter', 'wait-log cannot be opened', 'wait 1000')
  $l = Run-Script 'typed-missing' $web @() $empty $steps
  Check 'typed path that is not there: it cannot be opened' ((Lines $l 'loader: .*gone\.ddd cannot be opened').Count -ge 1)
  # a web world's own door to a file on this computer (it is there): the loader asks the web for it and opens no local file
  $steps = Join-Path $out 'local-door.drive'
  Set-Content $steps @('wait-log arrival: all parts drawn', 'wait 1500', 'key right down', 'wait 800', 'key right up', 'wait 500', 'key w down',
    'wait-log could not be fetched', 'key w up', 'wait 2000')
  foreach ($door in 'local-door', 'local-door-file', 'local-door-backslash') {     # the drive path with '/', the file:/// form, and with '\'
    $l = Run-Script $door "https://127.0.0.1:$port/$door.ddd" @() $empty $steps
    Check "${door}: a web world's door to a local file is fetched from the web, which fails" ((Lines $l 'https://127\.0\.0\.1:\d+/.*there\.ddd could not be fetched').Count -ge 1)
    # (the sim's own line names the door's 'to' as written; what matters is what the loader and the zone were given)
    $asked = @(Lines $l '^(player: zone|loader:|fetch:).*there\.ddd')
    Check "${door}: the file on this computer was not opened" ($asked.Count -ge 1 -and @($asked | Where-Object { $_ -notmatch 'https://127\.0\.0\.1' }).Count -eq 0 -and (Lines $l '^player: the person inhabits zone').Count -eq 0)
  }
  # the mutant portal-opens-local (a portal's 'to' is taken as written): the loader is given the file on this computer, and the check above sees it
  $steps = Join-Path $out 'local-door-mutant.drive'
  Set-Content $steps @('wait-log arrival: all parts drawn', 'wait 1500', 'key right down', 'wait 800', 'key right up', 'wait 500', 'key w down', 'wait-log player: crossing to', 'wait 5000', 'key w up')
  $env:PEGASUS_MUTANT = 'portal-opens-local'
  $keep = $fail
  $l = Run-Script 'local-door-mutant' "https://127.0.0.1:$port/local-door.ddd" @() $empty $steps
  $fail = $keep
  Remove-Item Env:PEGASUS_MUTANT
  Check 'local-door MUTANT portal-opens-local: the loader was given the local file, and the test sees it' (@(Lines $l '^(player: zone|loader:|fetch:).*there\.ddd' | Where-Object { $_ -notmatch 'https://' }).Count -ge 1)
} finally {
  Stop-Process -Id $server.Id -ErrorAction SilentlyContinue
  Remove-Item Env:PEGASUS_TEST_TRUST_CA -ErrorAction SilentlyContinue
}

# The sign-in sheet, typed on the desktop sheet: its own test
& pwsh -NoProfile -File (Join-Path $here 'sheet-desk-test.ps1')
Check 'the desktop sheet test (sheet-desk-test.ps1) passed' ($LASTEXITCODE -eq 0)
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

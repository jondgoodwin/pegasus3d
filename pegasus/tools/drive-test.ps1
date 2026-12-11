# W333: the shell driven in a real window by injected SDL events (--drive, tools\drive\*.drive). Runs each script, reads the result from the log.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-test.ps1     (opens a real 1280x720 window for each script)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$env:PEGASUS_UI_SCALE = '1.0'   # W427: the scripts click at absolute points of the menu and the portal (drive\menu.drive)
$exe = Join-Path $pg 'build\release\pegasus.exe'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Run-Script($name, $world, $extra) {
  $log = Join-Path $out "$name.log"
  $p = Start-Process $exe -ArgumentList (@('--no-audio', '--world', $world, '--drive', (Join-Path $here "drive\$name.drive"), '--drive-log', $log, '--drive-dir', $out) + $extra) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $name" }
  Check "$name ran to its end" ((Test-Path $log) -and (Select-String -Path $log -Pattern 'drive: done' -Quiet) -and $p.ExitCode -eq 0)
  Check "${name}: the window's Vulkan run printed no validation error" (-not (Select-String -Path "$log.err" -Pattern 'Vulkan error' -Quiet))
  $log
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }

$l = Run-Script 'fullview' 'worlds\first.ddd' @()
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

$l = Run-Script 'esc' 'worlds\first.ddd' @()
Check 'esc: the menu opens, then closes (in that order)' ((Lines $l 'shell: (menu open|menu shut)') -join ',' -match 'menu open.*menu shut')
Check 'esc: the first Esc is 5 (open), the second 2 (close)' ((Lines $l 'shell: esc does') -join ',' -match 'does 5.*does 2')
# W407: the mouse stays free. Motion with no button held does not turn (the yaw in the step lines stays 0 up to "look on"); a right-drag does, and the release gives it back.
# (The shots are not compared by hash: the scene itself moves a little.)
function Yaws($log, $stopAt) {
  $y = @()
  foreach ($line in (Get-Content $log)) { if ($stopAt -and $line -match $stopAt) { break }; if ($line -match '^step \d+ feet .* yaw (-?[\d.]+)') { $y += [double]$Matches[1] } }
  $y
}
$l = Run-Script 'look' 'worlds\first.ddd' @()
$free = @(Yaws $l 'shell: look on')
Check 'look: free motion did not turn the view (yaw 0 until the look began)' ($free.Count -ge 2 -and @($free | Where-Object { $_ -ne 0 }).Count -eq 0)
Check 'look: the right-drag turned it' (@(Yaws $l $null | Where-Object { $_ -ne 0 }).Count -ge 1)
Check 'look: the look began and ended' ((Lines $l 'shell: look (on|off)') -join ',' -match 'look on.*look off')
$env:PEGASUS_MUTANT = 'pointer-captured'
$keep = $fail
$l = Run-Script 'look' 'worlds\first.ddd' @()      # (its wait-log for "look on" gives up: the run's own checks are not the test's)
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
$l = Run-Script 'back' 'worlds\portala.ddd' @()
Check 'back: the person crossed to portalb' ((Lines $l 'player: crossing to').Count -ge 1)
Check 'back: the click on the strip went to Back (button 1)' ((Lines $l 'shell: strip button 1').Count -ge 1)
Check 'back: and the person came back to portala' ((Lines $l 'player: crossing to') -join ',' -match 'portalb.*portala')
$env:PEGASUS_INPUT_WORLD = 'key.escape=world.x;key.f11=world.x;primary=world.jump'
$l = Run-Script 'reserved' 'worlds\first.ddd' @()
Remove-Item Env:PEGASUS_INPUT_WORLD
Check 'reserved: the world was refused Esc' ((Lines $l 'input: refused: key.escape is a reserved input').Count -eq 1)
Check 'reserved: and F11 (not a slot)' ((Lines $l 'input: refused: key.f11').Count -eq 1)
Check 'reserved: a slot was bound' ((Lines $l 'input: the world binds primary').Count -eq 1)
Check 'reserved: Esc and F11 still did the shell''s' ((Lines $l 'shell: (esc does|full view)') -join ',' -match 'does 5.*does 2.*full view on.*does 4')

# The portal page: bookmarks (portalb first, then 13 more so the list scrolls), the wheel, a row, the doorway
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'portal-person.txt'
Set-Content $env:PEGASUS_BROWSER_FILE (@('bookmark worlds/portalb.ddd', 'place 3000 0 2000 0 worlds/portalb.ddd') + (1..13 | ForEach-Object { "bookmark worlds/filler$_.ddd" }))
$l = Run-Script 'portal' 'worlds\portala.ddd' @()
Remove-Item Env:PEGASUS_BROWSER_FILE
Check 'portal: a doorway opened to portalb' ((Lines $l 'a doorway opens to worlds/portalb.ddd').Count -ge 1)
Check 'portal: the person stepped into it and went through' ((Lines $l 'through the doorway').Count -ge 1)

# W427: the menu and the portal by the mouse and the keys; the mutant menu-shortcut-dead (Ctrl+L ignored) must fail the same script
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'menu-person.txt'
Set-Content $env:PEGASUS_BROWSER_FILE @('bookmark worlds/filler1.ddd')
$l = Run-Script 'menu' 'worlds\first.ddd' @()
Check 'menu: the menu opened under Esc and the click on Go to a world opened the portal' ((Lines $l 'browser: portal opened').Count -ge 4)
Check 'menu: Ctrl+D bookmarked the world' ((Lines $l 'browser: bookmarked').Count -eq 1)
Check 'menu: a click off the card shut the menu' ((Lines $l 'shell: menu shut').Count -ge 4)
$env:PEGASUS_MUTANT = 'menu-shortcut-dead'
$mlog = Join-Path $out 'menu-mutant.log'
$p = Start-Process $exe -ArgumentList @('--no-audio', '--world', 'worlds\first.ddd', '--drive', (Join-Path $here 'drive\menu.drive'), '--drive-log', $mlog, '--drive-dir', $out) `
  -WorkingDirectory $pg -RedirectStandardOutput $mlog -RedirectStandardError "$mlog.err" -PassThru
if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
Remove-Item Env:PEGASUS_MUTANT
Remove-Item Env:PEGASUS_BROWSER_FILE
Check 'menu: with menu-shortcut-dead the script FAILS (Ctrl+L opens nothing)' ($p.ExitCode -ne 0 -or -not (Select-String -Path $mlog -Pattern 'drive: done' -Quiet))

# The sign-in sheet, by clicks and keys, against a local account service and a server that takes guests
$root = Split-Path -Parent $pg
foreach ($need in 'pegasusserver\build\release\pegasusserver.exe', 'accountservice\build\debug\accountservice.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $root $need) -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $(Join-Path $root $need) (build it)"; exit 1 }
}
$procs = @()
try {
  $aport = Get-Random -Minimum 8500 -Maximum 8900
  $port = Get-Random -Minimum 47200 -Maximum 48900
  $st = Join-Path $out 'signin'
  Remove-Item $st -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $st | Out-Null
  Remove-Item (Join-Path $out 'signin-more.txt') -ErrorAction SilentlyContinue
  Set-Content "$st\first-party.txt" @('test-world')
  function Start-P($name, $file, $argv) {
    $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$st\$name.log" -RedirectStandardError "$st\$name.err" -PassThru -WindowStyle Hidden
    $script:procs += $p; $p
  }
  $acc = Start-P 'account' (Join-Path $root 'accountservice\build\debug\accountservice.exe') @("$aport", "$st\accounts.db", '--first-party', "$st\first-party.txt")
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$st\jwks.json" -UseBasicParsing } catch {} } until ((Test-Path "$st\jwks.json") -or (Get-Date) -gt $end)
  $srv = Start-P 'server' (Join-Path $root 'pegasusserver\build\release\pegasusserver.exe') @('--port', "$port", '--loopback', '--world', 'worlds\first.ddd', '--world-id', 'test-world', '--account-keys', "$st\jwks.json", '--allow-guests', '--steps', '9000')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not ((Test-Path "$st\server.log") -and (Select-String -Path "$st\server.log" -Pattern 'Serving on UDP port' -Quiet))) { Start-Sleep -Milliseconds 200 }
  $log = Join-Path $out 'signin.log'
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "drive-test-cache-$PID"
  $p = Start-Process $exe -ArgumentList @('--no-audio', '--join', "127.0.0.1:$port", '--world', 'worlds\first.ddd', '--world-id', 'test-world', '--account-url', $url, '--signin-dir', "$st\dir", '--drive', (Join-Path $here 'drive\signin.drive'), '--drive-log', $log, '--drive-dir', $out) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $procs += $p
  $end = (Get-Date).AddSeconds(100)
  $code = $null
  while ((Get-Date) -lt $end -and -not $p.HasExited -and -not $code) {
    $m = if (Test-Path "$st\account.log") { Select-String -Path "$st\account.log" -Pattern 'the code for ada@example.org is (\d{6})' } else { $null }
    if ($m) { $code = $m.Matches[0].Groups[1].Value } else { Start-Sleep -Milliseconds 200 }
  }
  if ($code) {
    # the keypad: digit d is the button at sheet (380 + 70 * (i % 3), 100 + 56 * (i / 3)), 64x50, with i = d - 1 (0 is 10); OK is i = 11; the sheet's corner is (340, 32)
    $lines = @()
    foreach ($ch in $code.ToCharArray()) {
      $d = [int][string]$ch; $i = if ($d -eq 0) { 10 } else { $d - 1 }
      $lines += "click $(340 + 380 + 70 * ($i % 3) + 32) $(32 + 100 + 56 * [math]::Floor($i / 3) + 25)"
    }
    $lines += "click $(340 + 380 + 70 * 2 + 32) $(32 + 100 + 56 * 3 + 25)"
    Set-Content (Join-Path $out 'signin-more.txt') $lines
  }
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host 'TIMEOUT: signin' }
  Check 'signin ran to its end' ((Select-String -Path $log -Pattern 'drive: done' -Quiet) -and $p.ExitCode -eq 0)
  Check 'signin: the sheet asked the service for a code' ($null -ne $code)
  Check 'signin: the badge reads private, with the alias' ((Lines $log 'browser: badge: Ada private').Count -ge 1)
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($q in $procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

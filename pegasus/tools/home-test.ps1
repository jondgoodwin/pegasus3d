# W490: Home is the island, from any world, whatever the person's file holds. From tools\fixtures\first.ddd the menu's Home row (tools\drive\home.drive)
# must take the person to worlds\island.ddd, and the island must be let in (ready) though nothing is built within 30 m of the beach where the
# person arrives. Run twice: with an empty person file, and with a file full of other history. Then once more with the mutants:
# (the menu's Travel, its Home tab, the card there, then the door it opens) `home-is-history` (Home is the oldest line of the history) must go elsewhere, `far-never-ready` (a world with nothing near its arrival is never
# ready) must never let the person in. Each run's own person file is its own: never the person's (testenv.ps1).
# Usage: pwsh -NoProfile -File tools\home-test.ps1   (exit 0 = all ok)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$env:PEGASUS_UI_SCALE = '1.0'
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\home'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Run-Home($name, $lines, $mutant, $wait) {
  $log = Join-Path $out "$name.log"
  Remove-Item "$out\home-?-*.bmp" -ErrorAction SilentlyContinue
  $env:PEGASUS_BROWSER_FILE = Join-Path $out "$name-person.txt"
  if ($lines.Count -gt 0) { Set-Content $env:PEGASUS_BROWSER_FILE $lines } else { Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue }
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant } else { Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd', '--drive', (Join-Path $here 'drive\home.drive'), '--drive-log', $log, '--drive-dir', $out) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit($wait)) { Stop-Process -Id $p.Id -Force; $timedOut = $true } else { $timedOut = $false }
  Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  Remove-Item Env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
  . (Join-Path $here 'testenv.ps1')      # (the next run's own person file)
  Get-ChildItem "$out\home-?-*.bmp" -ErrorAction SilentlyContinue | ForEach-Object { Copy-Item $_.FullName (Join-Path $out ("$name-" + $_.Name)) -Force }
  [pscustomobject]@{ Log = $log; Timed = $timedOut; Code = if ($timedOut) { -1 } else { $p.ExitCode } }
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }
$island = 'player: crossing to [^ ]*island\.ddd'
$ready = 'loader: the builds within .* of the arrival are delivered'
$other = @('history worlds/filler3.ddd', 'history worlds/filler2.ddd', 'history tools/fixtures/portalb.ddd', 'bookmark tools/fixtures/portala.ddd', 'place 3000 0 2000 0 tools/fixtures/portalb.ddd')

foreach ($case in @(@('empty', @()), @('full', $other))) {
  $r = Run-Home "home-$($case[0])" $case[1] '' 180000
  Check "$($case[0]) person file: the run ran to its end" ((Select-String -Path $r.Log -Pattern 'drive: done' -Quiet) -and $r.Code -eq 0)
  Check "$($case[0]) person file: Home crossed to the island" ((Lines $r.Log $island).Count -ge 1)
  Check "$($case[0]) person file: the person was let into the island (zone 1 inhabited)" ((Lines $r.Log 'player: the person inhabits zone 1').Count -eq 1)
  Check "$($case[0]) person file: the loader said the island was ready, its nearest key far off" ((Lines $r.Log $ready).Count -ge 1 -and (Lines $r.Log 'nearest key asked for is [1-9][0-9][0-9]\.').Count -ge 1)
}
# mutant home-is-history: with a history whose oldest line is not the island, Home goes there instead
$r = Run-Home 'home-mutant-history' $other 'home-is-history' 60000
Check 'MUTANT home-is-history: Home did not go to the island (the test sees it)' ((Lines $r.Log $island).Count -eq 0)
# mutant far-never-ready: the island 's door opens but it never lets the person in
$r = Run-Home 'home-mutant-far' @() 'far-never-ready' 60000
Check 'MUTANT far-never-ready: the island is never ready, so its door closes (the test sees it)' ((Lines $r.Log 'a doorway opens to [^ ]*island\.ddd').Count -ge 1 -and (Lines $r.Log 'player: the person inhabits zone 1').Count -eq 0 -and (Lines $r.Log $ready).Count -eq 0)
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

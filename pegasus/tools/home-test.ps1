# Covers: pegasus/src/chrome.cone, pegasus/src/menuscreens.cone, pegasus/src/playeractor.cone, pegasus/tools/drive/home.drive, pegasus/tools/fixtures/first.ddd, pegasus/tools/fixtures/home-list.txt, pegasus/worlds/island.ddd
# W490: Home is the island, from any world, whatever the person's file holds. From tools\fixtures\first.ddd the menu's Home row (tools\drive\home.drive)
# must take the person to worlds\island.ddd, and the island must be let in (ready) though nothing is built within 30 m of the beach where the
# person arrives (the menu's Travel, its Home tab, the card there, then the door it opens). Two runs side by side, one with an empty person
# file and one with a file full of other history, each with its own person file, log and picture folder (never the person's file, testenv.ps1).
# The two faults this guards against (mutants `home-is-history` and `far-never-ready`) also fail Pegasus's own --checks, so no run here uses them.
# Usage: pwsh -NoProfile -File tools\home-test.ps1   (exit 0 = all ok)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$env:PEGASUS_UI_SCALE = '1.0'
$env:PEGASUS_DIRECTORY = Join-Path $here 'fixtures\home-list.txt'   # the home is the list's: worlds/island.ddd
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\home'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
# Start one run: its own person file, log and picture folder. The $env: values are this process's, so they are set for this start only.
function Start-Home($name, $lines) {
  $log = Join-Path $out "$name.log"
  $shots = Join-Path $out $name
  New-Item -ItemType Directory -Force $shots | Out-Null
  Remove-Item $log, "$shots\*" -ErrorAction SilentlyContinue
  $env:PEGASUS_BROWSER_FILE = Join-Path $out "$name-person.txt"
  if ($lines.Count -gt 0) { Set-Content $env:PEGASUS_BROWSER_FILE $lines } else { Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue }
  $p = Start-Process -WindowStyle Hidden $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd', '--drive', (Join-Path $here 'drive\home.drive'), '--drive-log', $log, '--drive-dir', $shots) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $script:procs += $p
  $null = $p.Handle
  Remove-Item Env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
  [pscustomobject]@{ Log = $log; Proc = $p; Code = -1 }
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }
$island = 'player: crossing to [^ ]*island\.ddd'
$ready = 'loader: the builds within .* of the arrival are delivered'
$other = @('history worlds/filler3.ddd', 'history worlds/filler2.ddd', 'history tools/fixtures/portalb.ddd', 'bookmark tools/fixtures/portala.ddd', 'place 3000 0 2000 0 tools/fixtures/portalb.ddd')

$procs = @()
try {
  $empty = Start-Home 'home-empty' @()
  $full = Start-Home 'home-full' $other
  foreach ($r in $empty, $full) { if ($r.Proc.WaitForExit(180000)) { $r.Code = $r.Proc.ExitCode } }   # (180 s is a ceiling: one still running is stopped below)
} finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
}

foreach ($case in @(@('empty', $empty), @('full', $full))) {
  $r = $case[1]
  Check "$($case[0]) person file: the run ran to its end" ((Select-String -Path $r.Log -Pattern 'drive: done' -Quiet) -and $r.Code -eq 0)
  Check "$($case[0]) person file: Home crossed to the island" ((Lines $r.Log $island).Count -ge 1)
  Check "$($case[0]) person file: the person was let into the island (zone 1 inhabited)" ((Lines $r.Log 'player: the person inhabits zone 1').Count -eq 1)
  Check "$($case[0]) person file: the loader said the island was ready, its nearest key far off" ((Lines $r.Log $ready).Count -ge 1 -and (Lines $r.Log 'nearest key asked for is [1-9][0-9][0-9]\.').Count -ge 1)
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

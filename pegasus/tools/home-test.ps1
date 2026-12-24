# W490: Home is the island, from any world, whatever the person's file holds. From tools\fixtures\first.ddd the menu's Home row (tools\drive\home.drive)
# must take the person to worlds\island.ddd, and the island must be let in (ready) though nothing is built within 30 m of the beach where the
# person arrives. Run twice: with an empty person file, and with a file full of other history. Then once more with the mutants:
# (the menu's Travel, its Home tab, the card there, then the door it opens) `home-is-history` (Home is the oldest line of the history) must go elsewhere, `far-never-ready` (a world with nothing near its arrival is never
# ready) must never let the person in. The four runs go side by side, each with its own person file, log and picture folder (never
# the person's file, testenv.ps1). A mutant run ends once its doorway has closed; 60 s is its ceiling.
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
# Start one run: its own person file, log and picture folder. The $env: values are this process's, so they are set for this start only.
function Start-Home($name, $lines, $mutant, $wait) {
  $log = Join-Path $out "$name.log"
  $shots = Join-Path $out $name
  New-Item -ItemType Directory -Force $shots | Out-Null
  Remove-Item $log, "$shots\*" -ErrorAction SilentlyContinue
  $env:PEGASUS_BROWSER_FILE = Join-Path $out "$name-person.txt"
  if ($lines.Count -gt 0) { Set-Content $env:PEGASUS_BROWSER_FILE $lines } else { Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue }
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant } else { Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue }
  $p = Start-Process -WindowStyle Hidden $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd', '--drive', (Join-Path $here 'drive\home.drive'), '--drive-log', $log, '--drive-dir', $shots) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $script:procs += $p
  $null = $p.Handle
  Remove-Item Env:PEGASUS_MUTANT, Env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
  [pscustomobject]@{ Log = $log; Proc = $p; Mutant = $mutant; Limit = $wait; Clock = [Diagnostics.Stopwatch]::StartNew(); Done = $false; Code = -1 }
}
# Wait for every run to end: by itself, or (a mutant run) once its doorway has closed, or at its limit
function Wait-Homes($runs) {
  while (@($runs | Where-Object { -not $_.Done }).Count) {
    foreach ($r in @($runs | Where-Object { -not $_.Done })) {
      if ($r.Proc.HasExited) { $r.Code = $r.Proc.ExitCode }
      else {
        $closed = $r.Mutant -and (Test-Path $r.Log) -and (Select-String -Path $r.Log -Pattern 'the doorway closes' -Quiet)
        if (-not $closed -and $r.Clock.Elapsed.TotalMilliseconds -lt $r.Limit) { continue }
        Stop-Process -Id $r.Proc.Id -Force -ErrorAction SilentlyContinue
        $null = $r.Proc.WaitForExit(10000)
      }
      $r.Done = $true
    }
    Start-Sleep -Milliseconds 150
  }
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }
$island = 'player: crossing to [^ ]*island\.ddd'
$ready = 'loader: the builds within .* of the arrival are delivered'
$other = @('history worlds/filler3.ddd', 'history worlds/filler2.ddd', 'history tools/fixtures/portalb.ddd', 'bookmark tools/fixtures/portala.ddd', 'place 3000 0 2000 0 tools/fixtures/portalb.ddd')

$procs = @()
try {
  $empty = Start-Home 'home-empty' @() '' 180000
  $full = Start-Home 'home-full' $other '' 180000
  # mutant home-is-history: with a history whose oldest line is not the island, Home goes there instead
  $mh = Start-Home 'home-mutant-history' $other 'home-is-history' 60000
  # mutant far-never-ready: the island 's door opens but it never lets the person in
  $mf = Start-Home 'home-mutant-far' @() 'far-never-ready' 60000
  Wait-Homes @($empty, $full, $mh, $mf)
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
Check 'MUTANT home-is-history: Home did not go to the island (the test sees it)' ((Lines $mh.Log $island).Count -eq 0)
Check 'MUTANT far-never-ready: the island is never ready, so its door closes (the test sees it)' ((Lines $mf.Log 'a doorway opens to [^ ]*island\.ddd').Count -ge 1 -and (Lines $mf.Log 'player: the person inhabits zone 1').Count -eq 0 -and (Lines $mf.Log $ready).Count -eq 0)
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

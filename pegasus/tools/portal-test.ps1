# Crossing a portal: how long it takes (W151). Serves portala.ddd and portalb.ddd over https (loopback with a self-signed certificate,
# or -Url BASE for a server on the internet), walks the headless person into portala's door, and reads from Render's lines the time from
# the step that sensed the mouth to the first frame that is not portala (the crossing space or portalb), and to the first frame drawn
# from portalb (where the person controls). Four ways of being ready, each -Runs times:
#   cold       nothing fetched, nothing built before: the crossing prepares portalb itself        (--no-proximity)
#   ask        the person clicks the door 10 s ahead: portalb is prepared on the ask            (--no-proximity --prepare-at)
#   proximity  the person comes within the door's near area: portalb is prepared on proximity   (the default)
#   warm       the mesh cache kept from an earlier run of portala alone, nothing prepared ahead   (--no-proximity); portalb's meshes
#              are in the cache only from the second run on (each run stores them)
#   warmb      the same, but the cache is filled by a run that crosses (portalb's meshes and files are in it from the first run)
#   -Marks DIR sets PEGASUS_MARKS=1 and saves each run's whole output as DIR\MODE-N.txt, for crossmarks.py (W157)
# Prints each run's figures, then the median and range of each. Run from anywhere:  pwsh tools\portal-test.ps1 [-Runs 5] [-Url https://host/dir]
param([int]$Runs = 5, [string]$Url = '', [string[]]$Modes = @('cold', 'ask', 'proximity', 'warm'), [string]$Marks = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$worlds = Join-Path $here '..\worlds'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }

$tmp = Join-Path $env:TEMP "portal-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$cache = Join-Path $tmp 'cache'
$env:PEGASUS_MESH_CACHE = $cache
if ($Marks) { $env:PEGASUS_MARKS = '1' }
$server = $null
try {
  if ($Url) { $base = $Url.TrimEnd('/') }
  else {
    $certs = Join-Path $tmp 'certs'
    $null = & (Join-Path $here 'selfsigned.ps1') $certs
    $out = Join-Path $tmp 's.out'; $err = Join-Path $tmp 's.err'
    $server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), (Resolve-Path $worlds).Path, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
      -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
    $port = 0
    for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
      Start-Sleep -Milliseconds 100
      if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
    }
    if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }
    $base = "https://127.0.0.1:$port"
    $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  }
  Write-Output "worlds from $base"

  function Median($v) { $s = @($v | Sort-Object); if ($s.Count -eq 0) { return [double]::NaN }; $s[[int][math]::Floor(($s.Count - 1) / 2)] }
  function Figure($text, $pat) { $m = [regex]::Match($text, $pat); if ($m.Success) { [double]$m.Groups[1].Value } else { [double]::NaN } }

  $table = @()
  foreach ($mode in $Modes) {
    $flags = switch ($mode) {
      'cold'      { @('--no-proximity', '--cross-at', '60') }
      'ask'       { @('--no-proximity', '--prepare-at', '120', '--cross-at', '60') }
      'proximity' { @('--cross-at', '60') }
      'warm'      { @('--no-proximity', '--cross-at', '60') }
      'warmb'     { @('--no-proximity', '--cross-at', '60') }
    }
    $first = @(); $space = @(); $gap = @(); $released = @(); $bad = 0
    if ($mode -eq 'warm') { Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue; $null = & $exe --no-audio --world "$base/portala.ddd" --steps 900 @flags 2>&1 }   # fills the cache
    if ($mode -eq 'warmb') { Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue; $null = & $exe --no-audio --world "$base/portala.ddd" --steps 1500 @flags 2>&1 }   # fills it, portalb's too
    for ($r = 1; $r -le $Runs; $r++) {
      if ($mode -ne 'warm' -and $mode -ne 'warmb') { Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue }
      $o = & $exe --no-audio --world "$base/portala.ddd" --steps 1500 @flags 2>&1 | Out-String
      if ($Marks) { New-Item -ItemType Directory -Force $Marks | Out-Null; Set-Content -Path (Join-Path $Marks "$mode-$r.txt") -Value $o }
      $f = (Figure $o 'first frame drawn from zone 1: (\d+) us') / 1000
      $s = (Figure $o 'first frame that is not the zone left: [a-z ]+, (\d+) us') / 1000
      $g = (Figure $o 'longest gap between frames from the mouth to \d+ frames after the first of the zone crossed into: (\d+) us') / 1000
      $rel = Figure $o 'world retired: (\d+) keys released'
      $prep = if ($o -match 'crossing to portalb(\.ddd)? \(prepared, ready\)') { 'prepared+ready' } elseif ($o -match 'crossing to portalb(\.ddd)? \(prepared, not ready\)') { 'prepared, not ready' } else { 'not prepared' }
      if ([double]::IsNaN($f) -or $LASTEXITCODE -ne 0) { $bad++ }
      Write-Output ("  {0,-9} run {1}: first non-A frame {2,7:N1} ms, first frame of B {3,7:N1} ms, longest frame gap {4,6:N1} ms, A's keys released {5}, {6}, exit {7}" -f $mode, $r, $s, $f, $g, $rel, $prep, $LASTEXITCODE)
      $first += $f; $space += $s; $gap += $g; $released += $rel
    }
    $table += [pscustomobject]@{ mode = $mode; runs = $Runs; failed = $bad
      firstNonA = ('{0:N1} ({1:N1}..{2:N1})' -f (Median $space), ($space | Measure-Object -Minimum).Minimum, ($space | Measure-Object -Maximum).Maximum)
      firstB = ('{0:N1} ({1:N1}..{2:N1})' -f (Median $first), ($first | Measure-Object -Minimum).Minimum, ($first | Measure-Object -Maximum).Maximum)
      gap = ('{0:N1} ({1:N1}..{2:N1})' -f (Median $gap), ($gap | Measure-Object -Minimum).Minimum, ($gap | Measure-Object -Maximum).Maximum)
      released = (Median $released) }
  }
  Write-Output ''
  Write-Output 'ms from the step that sensed the mouth: median (min..max)'
  $table | Format-Table -AutoSize | Out-String | Write-Output
} finally {
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

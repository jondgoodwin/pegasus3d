# The arrival stress test (W182): open a world by URL, draw it for real off screen (--shot: the GPU draws and uploads, the frame loop
# is on its 72 Hz timer), with PEGASUS_MARKS=1, and print per run and as medians the times from the world's opening to
#   first part drawn, the parts within 10 m of the arrival drawn, ten parts, every part drawn, the longest frame gap up to every
#   part drawn, and the frames over 8.3 / 11.1 / 13.9 / 16.7 ms up to every part drawn (Render's "frame times" line).
#   pwsh tools\stress-test.ps1 -Condition cold|warm|slowed [-Runs 5] [-Url URL] [-Mbit 2 -LatencyMs 150] [-Keep DIR]
#  cold   : an empty mesh and file cache for every run; -Url is fetched (default: Jon's server over the real internet).
#  warm   : the cache an unmeasured run filled is kept for the measured runs.
#  slowed : the world's folder is served on loopback https by tools\worldserve.py (ONE shared pipe of -Mbit megabits a second and
#           -LatencyMs before each response's first byte; the client's own test switch trusts its self-signed certificate), cold.
# -Keep DIR keeps each run's whole output (with the marks) as DIR\CONDITION-N.txt, for tools\stressmarks.py.
# Prints MEDIAN and the range. The headset check first: it does not run while a browser outside the lane worktrees is running.
param(
  [ValidateSet('cold', 'warm', 'slowed')][string]$Condition = 'cold',
  [int]$Runs = 5,
  [string]$Url = 'https://ddd.jondgoodwin.com/pegasus/worlds/stress/stress.world',
  [string]$World = '',      # the local copy of the manifest, which the key count is read from (default: worlds\stress\stress.world)
  [double]$Mbit = 2,
  [double]$LatencyMs = 150,
  [string]$Keep = '',
  [switch]$Headless         # --steps 900 instead of --shot: nothing is drawn (the arrival times only)
)
$here = Split-Path -Parent $PSCommandPath
$exe = Join-Path $here '..\build\release\pegasus.exe'
if (-not $World) { $World = Join-Path $here '..\worlds\stress\stress.world' }
$worldPath = (Resolve-Path $World).Path
$root = Split-Path -Parent $worldPath
$name = Split-Path -Leaf $worldPath
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$env:PEGASUS_MARKS = '1'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }
if ($Keep) { $null = New-Item -ItemType Directory -Force $Keep }

$server = $null
if ($Condition -eq 'slowed') {
  $certs = Join-Path $env:TEMP "stress-certs-$PID"
  $null = & (Join-Path $here 'selfsigned.ps1') $certs
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  $outLog = Join-Path $env:TEMP "stress-serve-$PID.out"
  $errLog = Join-Path $env:TEMP "stress-serve-$PID.err"
  $server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $root, '--port', '0', '--mbit', $Mbit, '--latency-ms', $LatencyMs,
    '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) -RedirectStandardOutput $outLog -RedirectStandardError $errLog -PassThru -WindowStyle Hidden
}
try {
  if ($server) {
    $port = 0
    for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
      Start-Sleep -Milliseconds 100
      if ((Test-Path $outLog) -and ((Get-Content $outLog -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
    }
    if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }
    $Url = "https://127.0.0.1:$port/$name"
  }
  $cacheDir = Join-Path $env:TEMP "stress-cache-$PID"
  $env:PEGASUS_MESH_CACHE = $cacheDir
  $bmp = Join-Path $env:TEMP "stress-shot-$PID.bmp"
  function Run-Once([string]$save) {
    if ($Headless) { $out = & $exe --world $Url --keys-from $worldPath --steps 900 --no-audio 2>&1 | Out-String }
    else { $out = & $exe --world $Url --keys-from $worldPath --shot $bmp --no-audio 2>&1 | Out-String }
    if ($save) { Set-Content -Path $save -Value $out }
    $ns = { param($pat) if ($out -match $pat) { [double]$Matches[1] } else { [double]::NaN } }
    $t0 = & $ns 'arrival: opened at (\d+) ns'
    $row = [ordered]@{}
    $row.firstMs = [math]::Round(((& $ns 'arrival: first part drawn at (\d+) ns') - $t0) / 1e6, 1)
    $row.nearMs = [math]::Round(((& $ns 'parts within 10 m of the arrival drawn at (\d+) ns') - $t0) / 1e6, 1)
    $row.tenMs = [math]::Round(((& $ns 'arrival: ten parts drawn at (\d+) ns') - $t0) / 1e6, 1)
    $row.allMs = [math]::Round(((& $ns 'arrival: all parts drawn at (\d+) ns') - $t0) / 1e6, 1)
    $row.gapMs = [math]::Round((& $ns 'longest gap between frames up to then (\d+) us') / 1000, 1)
    $row.o83 = & $ns 'up to every part drawn: 8\.3 ms (\d+)'
    $row.o111 = & $ns 'up to every part drawn: 8\.3 ms \d+, 11\.1 ms (\d+)'
    $row.o139 = & $ns 'up to every part drawn: 8\.3 ms \d+, 11\.1 ms \d+, 13\.9 ms (\d+)'
    $row.o167 = & $ns 'up to every part drawn: 8\.3 ms \d+, 11\.1 ms \d+, 13\.9 ms \d+, 16\.7 ms (\d+)'
    $row.manifestMs = & $ns 'arrival: manifest of \d+ files in at \+(\d+) ms'
    $row.textMs = & $ns 'arrival: \d+ bytes of world in at \+(\d+) ms'
    $row.readyMs = & $ns 'loader: the builds within [\d.]+ m of the arrival are delivered (\d+) ms'
    $row.landedMs = & $ns 'all \d+ keys landed (\d+) ms'
    $row.ok = ($out -match 'pegasus: ok')
    [pscustomobject]$row
  }
  if ($Condition -eq 'warm') { Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue; $null = Run-Once '' }
  $rows = @()
  for ($r = 0; $r -lt $Runs; $r++) {
    if ($Condition -ne 'warm') { Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue }
    $save = ''
    if ($Keep) { $save = Join-Path $Keep ("$Condition-" + ($r + 1) + '.txt') }
    $row = Run-Once $save
    $rows += $row
    Write-Output ("run {0}: first {1}, near {2}, ten {3}, all {4} ms; gap {5} ms; over 8.3/11.1/13.9/16.7: {6}/{7}/{8}/{9}; manifest {10}, text {11}, ready {12}, landed {13} ms; ok {14}" -f `
      ($r + 1), $row.firstMs, $row.nearMs, $row.tenMs, $row.allMs, $row.gapMs, $row.o83, $row.o111, $row.o139, $row.o167, $row.manifestMs, $row.textMs, $row.readyMs, $row.landedMs, $row.ok)
  }
  function Median($v) { $s = @($v | Sort-Object); $s[[int][math]::Floor(($s.Count - 1) / 2)] }
  $line = "MEDIAN $Condition ($Url)"
  foreach ($k in 'firstMs', 'nearMs', 'tenMs', 'allMs', 'gapMs', 'o83', 'o111', 'o139', 'o167', 'manifestMs', 'textMs', 'readyMs', 'landedMs') {
    $v = @($rows | ForEach-Object { $_.$k })
    $s = @($v | Sort-Object)
    $line += "; $k " + (Median $v) + " (" + $s[0] + ".." + $s[-1] + ")"
  }
  Write-Output $line
  Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue
}
finally {
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
}

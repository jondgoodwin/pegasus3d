# By hand: a timed measuring run that needs -Condition, and fetches from the live server by default
# The arrival stress test (W182): open a world by URL and take a shot of it off screen (--shot: the frame loop is on its 72 Hz
# timer), with PEGASUS_MARKS=1, and print per run and as medians the times from the world's opening to
#   first part drawn, the parts within 10 m of the arrival drawn, ten parts, every part drawn, the longest frame gap up to every
#   part drawn, and the frames over 8.3 / 11.1 / 13.9 / 16.7 ms up to every part drawn (Render's "frame times" line).
#   pwsh tools\stress-test.ps1 -Condition cold|warm|slowed [-Runs 5] [-Url URL] [-Mbit 2 -LatencyMs 150] [-Keep DIR] [-NoDraw]
#  cold   : an empty mesh and file cache for every run; -Url is fetched (default: Jon's server over the real internet).
#  warm   : the cache an unmeasured run filled is kept for the measured runs.
#  slowed : the world's folder is served on loopback https by tools\worldserve.py (ONE shared pipe of -Mbit megabits a second and
#           -LatencyMs before each response's first byte; the client's own test switch trusts its self-signed certificate), cold.
# Without a shot in hand Render draws nothing off screen, so the frames before the shot only upload. PEGASUS_DRAW_EVERY_FRAME=1
# (set here unless -NoDraw) has every frame drawn off screen too, with no present: the frame times then hold the drawing.
# "Drawn" in the arrival marks means resident in Render (its mesh and material uploaded), whether or not a frame was drawn.
# Each run records the share of the machine's processors that other processes used just before it and during it, and which
# used most; a run over -LoadPct is marked LOADED and left out of the medians, and another is run (at most twice -Runs).
# A run still going after -TimeoutSec is stopped (a hang); a run whose keys do not all land is marked KEYS.
# -Keep DIR keeps each run's whole output (with the marks) as DIR\CONDITION-N.txt, for tools\stressmarks.py.
# The headset check before every run: it does not run while a browser outside the lane worktrees is running.
param(
  [ValidateSet('cold', 'warm', 'slowed')][string]$Condition = 'cold',
  [int]$Runs = 5,
  [string]$Url = 'https://ddd.jondgoodwin.com/pegasus/worlds/stress/stress.world',
  [string]$World = '',      # the local copy of the manifest, which the key count is read from (default: worlds\stress.ddd, cut when the test runs)
  [double]$Mbit = 2,
  [double]$LatencyMs = 150,
  [string]$Keep = '',
  [switch]$Headless,        # --steps 900 instead of --shot: nothing is drawn (the arrival times only)
  [switch]$NoDraw,          # only the shot is drawn
  [double]$LoadPct = 15,
  [int]$TimeoutSec = 90
)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
if (-not $World) {
  # the world is cut from worlds\stress.ddd as the test starts, into a folder of this test's own under the build folder (its state
  # file beside the pieces, as the published copy has it)
  $cutDir = Join-Path $here '..\build\tests\stress-test-cut'
  Remove-Item -Recurse -Force $cutDir -ErrorAction SilentlyContinue
  python (Join-Path $here 'splitworld.py') (Join-Path $here '..\worlds\stress.ddd') $cutDir stress | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Output 'FAIL: splitworld.py could not cut worlds\stress.ddd'; exit 1 }
  Copy-Item (Join-Path $here '..\worlds\stress.state.ddd') $cutDir
  $World = Join-Path $cutDir 'stress.world'
  Write-Output "cut worlds\stress.ddd into $(@(Get-Content $World | Where-Object { $_ -match '^\S+ \d+ ' }).Count) files in $((Resolve-Path $cutDir).Path)"
}
$worldPath = (Resolve-Path $World).Path
$root = Split-Path -Parent $worldPath
$name = Split-Path -Leaf $worldPath
$env:PEGASUS_MARKS = '1'
$env:PEGASUS_TRACE_UPLOADS = '1'
if ($NoDraw) { Remove-Item Env:PEGASUS_DRAW_EVERY_FRAME -ErrorAction SilentlyContinue } else { $env:PEGASUS_DRAW_EVERY_FRAME = '1' }
if ($Keep) { $null = New-Item -ItemType Directory -Force $Keep }

Add-Type -Namespace W182 -Name Times -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user);'
function Get-Busy { $i = 0L; $k = 0L; $u = 0L; $null = [W182.Times]::GetSystemTimes([ref]$i, [ref]$k, [ref]$u); [pscustomobject]@{ busy = $k + $u - $i; total = $k + $u } }
function Get-CpuByProcess {
  $h = @{}
  foreach ($p in Get-Process) { try { $h[$p.Id] = [pscustomobject]@{ name = $p.ProcessName; s = $p.TotalProcessorTime.TotalSeconds } } catch {} }
  $h
}
function Get-Outsiders { Get-Process browser, guidebrowser, pegasus, pegasus-server, pegasusserver -ErrorAction SilentlyContinue | Where-Object { -not $_.HasExited -and $_.Path -notlike 'C:\src\pegasus3d-wt-*' } }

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
    $waited = 0
    while ($outsiders = Get-Outsiders) {
      if ($waited % 60 -eq 0) { Write-Host "a browser outside the lane worktrees is running ($(@($outsiders | ForEach-Object { "$($_.Id) $($_.Path)" }) -join ', ')): waiting" }
      if ($waited -ge 600) { Write-Host 'still running after 600 s: not running'; exit 2 }
      Start-Sleep 5; $waited += 5
    }
    $a = Get-Busy; Start-Sleep -Milliseconds 1500; $b = Get-Busy
    $before = [math]::Round(100.0 * ($b.busy - $a.busy) / [math]::Max(1, $b.total - $a.total), 1)
    $alongside = @(Get-Process pegasus, pegasus-server, pegasusserver, browser, guidebrowser, conec, congo, ninja, cmake, link -ErrorAction SilentlyContinue | Where-Object { -not $_.HasExited } | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ' '
    $gpu = (& nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader 2>$null) -join ';'
    $arg = @('--world', $Url, '--keys-from', $worldPath, '--no-audio')
    if ($Headless) { $arg += @('--steps', '900') } else { $arg += @('--shot', $bmp) }
    $o = Join-Path $env:TEMP "stress-run-$PID.out"; $e = Join-Path $env:TEMP "stress-run-$PID.err"
    $procs0 = Get-CpuByProcess
    $t = Get-Busy
    $wall = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process $exe -ArgumentList $arg -RedirectStandardOutput $o -RedirectStandardError $e -PassThru -NoNewWindow
    $null = $p.Handle
    $hung = -not $p.WaitForExit($TimeoutSec * 1000)
    if ($hung) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
    $wall.Stop()
    $u = Get-Busy
    $procs1 = Get-CpuByProcess
    $mine = $p.TotalProcessorTime.TotalSeconds
    $capacity = ($u.total - $t.total) / 1e7
    $others = [math]::Round(100.0 * (($u.busy - $t.busy) / 1e7 - $mine) / [math]::Max(0.001, $capacity), 1)
    $top = @($procs1.GetEnumerator() | Where-Object { $_.Key -ne $p.Id } | ForEach-Object {
        $was = if ($procs0.ContainsKey($_.Key)) { $procs0[$_.Key].s } else { 0 }
        [pscustomobject]@{ name = $_.Value.name; d = $_.Value.s - $was } } | Sort-Object d -Descending | Select-Object -First 3 |
      ForEach-Object { '{0} {1:n1}s' -f $_.name, $_.d }) -join ', '
    $out = (Get-Content $o -Raw) + (Get-Content $e -Raw)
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
    $row.frames = & $ns 'frame times, zone 0: (\d+) frames'
    $row.a139 = & $ns 'by more than 8\.3 ms: \d+, 11\.1 ms: \d+, 13\.9 ms: (\d+)'
    $row.gapAllMs = & $ns 'render: \d+ frames; longest gap between frames ([\d.]+) ms'
    $row.shotGapMs = & $ns 'longest gap before the shot ([\d.]+) ms'
    $row.manifestMs = & $ns 'arrival: manifest of \d+ files in at \+(\d+) ms'
    $row.textMs = & $ns 'arrival: \d+ bytes of world in at \+(\d+) ms'
    $row.readyMs = & $ns 'loader: the builds within [\d.]+ m of the arrival are delivered (\d+) ms'
    $row.landedMs = & $ns 'all \d+ keys landed (\d+) ms'
    $row.wallS = [math]::Round($wall.Elapsed.TotalSeconds, 2)
    $row.cpuS = [math]::Round($mine, 1)
    $want = if ($out -match '(\d+) distinct mesh keys, (\d+) distinct material keys') { [int]$Matches[1] + [int]$Matches[2] } else { -1 }
    $resident = & $ns '(\d+) keys resident'
    $row.keys = "$resident/$want"
    $row.ok = ($out -match 'pegasus: ok') -and -not $hung
    $row.hung = $hung
    $row.keysOk = ($want -gt 0 -and $resident -ge $want -and $out -match 'all \d+ keys landed')
    $row.before = $before
    $row.others = $others
    $row.top = $top
    $row.alongside = $alongside
    $row.gpu = $gpu
    $row.loaded = ($before -gt $LoadPct -or $others -gt $LoadPct)
    [pscustomobject]$row
  }
  if ($Condition -eq 'warm') { Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue; $null = Run-Once '' }
  $rows = @()
  $clean = 0
  for ($r = 1; $clean -lt $Runs -and $r -le 2 * $Runs; $r++) {
    if ($Condition -ne 'warm') { Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue }
    $cached = @(Get-ChildItem $cacheDir -ErrorAction SilentlyContinue).Count
    $save = ''
    if ($Keep) { $save = Join-Path $Keep "$Condition-$r.txt" }
    $row = Run-Once $save
    $rows += $row
    if (-not $row.loaded) { $clean++ }
    $flags = @(); if ($row.loaded) { $flags += 'LOADED' }; if ($row.hung) { $flags += 'HUNG' }; if (-not $row.keysOk) { $flags += 'KEYS' }
    Write-Output ("run {0} {1:HH:mm:ss}: first {2}, near {3}, ten {4}, all {5} ms; gap {6} ms (whole run {7}, before shot {8}); up to all drawn over 8.3/11.1/13.9/16.7: {9}/{10}/{11}/{12}; frames {13}, over 13.9 in all {14}; manifest {15}, text {16}, ready {17}, landed {18} ms; keys {19}; ok {20}; wall {21} s, cpu {22} s; cache entries before {23}" -f `
      $r, (Get-Date), $row.firstMs, $row.nearMs, $row.tenMs, $row.allMs, $row.gapMs, $row.gapAllMs, $row.shotGapMs, $row.o83, $row.o111, $row.o139, $row.o167, $row.frames, $row.a139, $row.manifestMs, $row.textMs, $row.readyMs, $row.landedMs, $row.keys, $row.ok, $row.wallS, $row.cpuS, $cached)
    Write-Output ("      load: others {0}% before, {1}% during; top {2}; alongside [{3}]; gpu {4} {5}" -f $row.before, $row.others, $row.top, $row.alongside, $row.gpu, ($flags -join ' '))
  }
  function Median($v) { $s = @($v | Sort-Object); $n = $s.Count; if ($n % 2) { $s[($n - 1) / 2] } else { ($s[$n / 2 - 1] + $s[$n / 2]) / 2 } }
  $used = @($rows | Where-Object { -not $_.loaded -and $_.ok })
  $line = "MEDIAN $Condition of $($used.Count) clean of $($rows.Count) run ($Url)"
  if ($used.Count) {
    foreach ($k in 'firstMs', 'nearMs', 'tenMs', 'allMs', 'gapMs', 'gapAllMs', 'o83', 'o111', 'o139', 'o167', 'manifestMs', 'textMs', 'readyMs', 'landedMs', 'wallS') {
      $v = @($used | ForEach-Object { $_.$k })
      $s = @($v | Sort-Object)
      $line += "; $k " + (Median $v) + " (" + $s[0] + ".." + $s[-1] + ")"
    }
  }
  Write-Output $line
  Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue
}
finally {
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
}

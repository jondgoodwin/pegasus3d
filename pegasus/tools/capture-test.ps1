# By hand: it puts a console window on the screen and captures the desktop, so it cannot run unseen
# Covers: pegasus/src/panelcapture.cone, pegasus/src/panelproof.cone, pegasus/tools/capture-counter.ps1, pegasus/tools/fixtures/first.ddd
# W527: a captured window and the desktop on a part's surface (`pegasus --panel-proof capture`, src\panelcapture.cone), by the screencapture package.
# Opens a console that changes every 100 ms (capture-counter.ps1), captures it at 1600 x 1000 for about 40 s with the counter read back from
# the texture after every captured frame (PEGASUS_CAPTURE_VERIFY), and writes the window's shot. It then sets the count each frame showed
# against the time the counter drew it: how far behind the window the texture was. Then the desktop at 1280 x 720, a shorter run, with a shot.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\capture-test.ps1 [-Shots DIR] [-Seconds 40]
# The shots go to DIR (default build\drive); the lane's job saves them to the Sessions folder.
param([string]$Shots, [int]$Seconds = 40)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
if (-not $Shots) { $Shots = $out }
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

function Run-Proof($tag, $target, $size, $secs, $verify, $shot) {
  $log = Join-Path $out "capture-$tag.log"
  $sc = Join-Path $out "capture-$tag.txt"
  Remove-Item $shot -ErrorAction SilentlyContinue
  Set-Content $sc @("wait $($secs * 1000)", "shot $shot", 'wait 1500')
  $env:PEGASUS_XR_SIM = $sc
  $env:PEGASUS_CAPTURE = $target
  $env:PEGASUS_CAPTURE_SIZE = $size
  if ($verify) { $env:PEGASUS_CAPTURE_VERIFY = '1' }
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "capture-cache-$PID"
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--panel-proof', 'capture', '--world', 'tools\fixtures\first.ddd') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  Remove-Item Env:PEGASUS_XR_SIM, Env:PEGASUS_CAPTURE, Env:PEGASUS_CAPTURE_SIZE -ErrorAction SilentlyContinue
  Remove-Item Env:PEGASUS_CAPTURE_VERIFY -ErrorAction SilentlyContinue
  if (-not $p.WaitForExit(($secs + 90) * 1000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $tag" }
  $log
}

# ---- the changing window ----
$counterLog = Join-Path $out 'capture-counter.log'
$counter = Start-Process conhost.exe -ArgumentList @('pwsh', '-NoProfile', '-File', (Join-Path $here 'capture-counter.ps1'), '-Log', $counterLog, '-Seconds', ($Seconds + 40)) -PassThru
try {
  Start-Sleep -Seconds 4
  $log = Run-Proof 'window' 'PegasusCaptureCounter' '1600x1000' $Seconds $true (Join-Path $Shots 'capture-window-w527.bmp')
  $text = Get-Content $log
  Check 'window: the capture started' ($text | Select-String 'capture-proof: capturing PegasusCaptureCounter' -Quiet)
  $path = ($text | Select-String 'capture-proof: capturing' | Select-Object -First 1) -replace '.* by ', ''
  Write-Host "     path: $path"
  # the time each count was drawn
  $drawn = @{}
  Get-Content $counterLog | ForEach-Object { $f = $_ -split ' '; if ($f.Count -eq 2) { $drawn[[int]$f[0]] = [int64]$f[1] } }
  $seen = @($text | Select-String '^capture-seen: (-?\d+) at (\d+) ms ([\d.]+) cost-ms' | ForEach-Object {
    [pscustomobject]@{ n = [int]$_.Matches[0].Groups[1].Value; t = [int64]$_.Matches[0].Groups[2].Value; cost = [double]$_.Matches[0].Groups[3].Value } })
  $ok = @($seen | Where-Object { $_.n -ge 0 -and $drawn.ContainsKey($_.n) })
  Check "window: at least 300 captured frames ($($seen.Count))" ($seen.Count -ge 300)
  Check "window: the count was read from nearly every frame ($($ok.Count) of $($seen.Count))" ($seen.Count -gt 0 -and $ok.Count -ge 0.95 * $seen.Count)
  if ($ok.Count -gt 0) {
    $lag = @($ok | ForEach-Object { $_.t - $drawn[$_.n] } | Sort-Object)
    # frames the texture was behind the newest count drawn by then (a count is drawn each 100 ms)
    $behind = @($ok | ForEach-Object { $cur = $_.t; $newest = ($drawn.GetEnumerator() | Where-Object { $_.Value -le $cur } | Measure-Object -Property Key -Maximum).Maximum; $newest - $_.n })
    $med = $lag[[int]($lag.Count / 2)]
    Write-Host ("     the texture's count against the time the console drew it: median {0} ms behind, 90th {1} ms, worst {2} ms ({3} frames)" -f $med, $lag[[int]($lag.Count * 0.9)], $lag[-1], $lag.Count)
    Write-Host ("     frames showing the newest count drawn by then: {0}; one behind: {1}; more: {2}" -f @($behind | Where-Object { $_ -le 0 }).Count, @($behind | Where-Object { $_ -eq 1 }).Count, @($behind | Where-Object { $_ -gt 1 }).Count)
    Check 'window: the median frame shows a count drawn within 100 ms' ($med -le 100)
  }
  $sum = $text | Select-String '^capture-proof: (\d+) captured frames, mean ([\d.]+) ms' | Select-Object -Last 1
  if ($sum) { Write-Host "     $($sum.Line)" }
  Check 'window: the shot was written' (Test-Path (Join-Path $Shots 'capture-window-w527.bmp'))
  # ---- the desktop ----
  $log2 = Run-Proof 'desktop' 'desktop' '1280x720' 12 $false (Join-Path $Shots 'capture-desktop-w527.bmp')
  $t2 = Get-Content $log2
  Check 'desktop: the capture started' ($t2 | Select-String 'capture-proof: capturing .* \(monitor' -Quiet)
  $s2 = $t2 | Select-String '^capture-proof: (\d+) captured frames, mean ([\d.]+) ms' | Select-Object -Last 1
  if ($s2) { Write-Host "     $($s2.Line)" }
  Check 'desktop: the shot was written' (Test-Path (Join-Path $Shots 'capture-desktop-w527.bmp'))
} finally {
  if ($counter) { Stop-Process -Id $counter.Id -Force -ErrorAction SilentlyContinue }
}
if ($fail -gt 0) { Write-Host "capture-test: $fail FAILED"; exit 1 }
Write-Host 'capture-test: ok'

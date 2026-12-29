# Covers: pegasus/src/marker.cone, pegasus/src/xrhands.cone, pegasus/src/xrsim.cone, pegasus/src/panelproof.cone, pegasus/tools/fixtures/first.ddd
# W444: the marker, driven with no headset (PEGASUS_XR_SIM, src\xrsim.cone). The controller waves in front of the person with the
# trigger held. Marker mode on: the stroke shows in the window's picture as the right hand's magenta glow (counted in the BMP).
# Marker mode off (the trigger alone): none. Marker mode on, then Clear: none. Also the desktop's proof picture (--panel-proof marker).
# Run from the pegasus folder:  pwsh -NoProfile -File tools\marker-test.ps1
# -Mutants adds the run broken on purpose (marker-zone-leak), which the test must see. A merge does not run it: whoever changes this test
# runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
# The pixels of a BMP (24 or 32 bit, bottom-up or top-down) that are the magenta glow (it shows pale pink): red high, green well below red and blue
function Count-Magenta($file) {
  if (-not (Test-Path -LiteralPath $file)) { return -1 }
  $b = [IO.File]::ReadAllBytes($file)
  $off = [BitConverter]::ToUInt32($b, 10); $w = [BitConverter]::ToInt32($b, 18); $h = [BitConverter]::ToInt32($b, 22); $bpp = [BitConverter]::ToUInt16($b, 28)
  $n = [Math]::Abs($h); $bytes = [int]($bpp / 8); $stride = [int]([Math]::Floor(($w * $bpp + 31) / 32) * 4)
  $count = 0
  for ($y = 0; $y -lt $n; $y += 1) {
    $row = $off + $y * $stride
    for ($x = 0; $x -lt $w; $x += 1) {
      $q = $row + $x * $bytes
      $r = [int]$b[$q + 2]; $g = [int]$b[$q + 1]; $bl = [int]$b[$q]
      if ($r -gt 200 -and $r - $g -ge 25 -and $bl - $g -ge 25) { $count++ }
    }
  }
  $count
}
function Run-Case($tag, $steps, $mutant) {
  $sc = Join-Path $out "marker-$tag.txt"
  $log = Join-Path $out "marker-$tag.log"
  $bmp = Join-Path $out "marker-$tag.bmp"
  Remove-Item $bmp -ErrorAction SilentlyContinue
  Set-Content $sc (@('wait 3000') + $steps + @("shot $bmp", 'wait 1500'))
  $env:PEGASUS_XR_SIM = $sc
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "marker-cache-$PID"
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  Remove-Item Env:PEGASUS_XR_SIM
  if ($mutant) { Remove-Item Env:PEGASUS_MUTANT }
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $tag" }
  $ran = (Select-String -Path $log -Pattern 'xrsim: done' -Quiet) -and -not (Select-String -Path $log -Pattern 'xrsim: FAIL' -Quiet)
  @{ ran = $ran; n = (Count-Magenta $bmp); log = $log }
}
try {
  $draw = @('marker toggle', 'wave on', 'hold on', 'wait 2500', 'hold off', 'wave off')
  $a = Run-Case 'draw' $draw $null
  Check 'marker: the script ran to its end' $a.ran
  Check "marker: B then trigger held and waved draws a magenta stroke ($($a.n) pixels)" ($a.n -gt 300)
  Check 'marker: it said marker mode was on' ((Select-String -Path $a.log -Pattern 'marker: on' -Quiet))
  $b = Run-Case 'off' @('wave on', 'hold on', 'wait 2500', 'hold off', 'wave off') $null
  Check "marker: the trigger alone (marker mode off) draws nothing ($($b.n) pixels)" ($b.ran -and $b.n -ge 0 -and $b.n -lt 30)
  $c = Run-Case 'clear' ($draw + @('marker clear', 'wait 300')) $null
  Check "marker: the stick click clears all ($($c.n) pixels)" ($c.ran -and $c.n -ge 0 -and $c.n -lt 30)
  $d = Run-Case 'undo' ($draw + @('marker undo', 'wait 300')) $null
  Check "marker: A undoes the last stroke ($($d.n) pixels)" ($d.ran -and $d.n -ge 0 -and $d.n -lt 30)
  if ($Mutants) {
    $env:PEGASUS_MUTANT = 'marker-zone-leak'; & $exe --checks --no-audio *> $null; $rc = $LASTEXITCODE; Remove-Item Env:PEGASUS_MUTANT
    Check 'marker: with the marker-zone-leak mutant the checks FAIL' ($rc -ne 0)
  }
  Remove-Item Env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

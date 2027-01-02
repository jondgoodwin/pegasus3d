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
function Run-Case($tag, $steps, $mutant, $world = 'tools\fixtures\first.ddd') {
  $sc = Join-Path $out "marker-$tag.txt"
  $log = Join-Path $out "marker-$tag.log"
  $bmp = Join-Path $out "marker-$tag.bmp"
  Remove-Item $bmp -ErrorAction SilentlyContinue
  Set-Content $sc (@('wait 3000') + $steps + @("shot $bmp", 'wait 1500'))
  $env:PEGASUS_XR_SIM = $sc
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "marker-cache-$PID"
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', $world) -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  Remove-Item Env:PEGASUS_XR_SIM
  if ($mutant) { Remove-Item Env:PEGASUS_MUTANT }
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $tag" }
  $ran = (Select-String -Path $log -Pattern 'xrsim: done' -Quiet) -and -not (Select-String -Path $log -Pattern 'xrsim: FAIL' -Quiet)
  @{ ran = $ran; n = (Count-Magenta $bmp); log = $log }
}
try {
  # W783: the marker is Build's, so each case of it goes into Build first (the menu: You, Build this world)
  $build = @('menu', 'wait 800', 'aim menu You', 'pull', 'wait 800', 'aim menu Build this world', 'pull', 'wait 800', 'expect closed')
  $wave = @('wave on', 'hold on', 'wait 2500', 'hold off', 'wave off')
  $draw = $build + @('marker toggle') + $wave
  $a = Run-Case 'draw' $draw $null
  Check 'marker: the script ran to its end' $a.ran
  Check "marker: in Build, B then trigger held and waved draws a magenta stroke ($($a.n) pixels)" ($a.n -gt 300)
  Check 'marker: it said marker mode was on' ((Select-String -Path $a.log -Pattern 'marker: on' -Quiet))
  $b = Run-Case 'off' ($build + $wave) $null
  Check "marker: the trigger alone (marker mode off) draws nothing ($($b.n) pixels)" ($b.ran -and $b.n -ge 0 -and $b.n -lt 30)
  $c = Run-Case 'clear' ($draw + @('marker clear', 'wait 300')) $null
  Check "marker: the stick click clears all ($($c.n) pixels)" ($c.ran -and $c.n -ge 0 -and $c.n -lt 30)
  $d = Run-Case 'undo' ($draw + @('marker undo', 'wait 300')) $null
  Check "marker: A undoes the last stroke ($($d.n) pixels)" ($d.ran -and $d.n -ge 0 -and $d.n -lt 30)
  $e = Run-Case 'explore' (@('marker toggle', 'wait 300', 'expect marker off') + $wave) $null
  Check "marker: in Explore B turns no marker on, and nothing is drawn ($($e.n) pixels)" ($e.ran -and $e.n -ge 0 -and $e.n -lt 30)
  $f = Run-Case 'leave' ($build + @('marker toggle', 'expect marker on', 'menu', 'wait 800', 'aim menu You', 'pull', 'wait 800', 'aim menu Done building', 'pull', 'wait 800', 'expect closed', 'expect marker off') + $wave) $null
  Check "marker: leaving Build turns it off ($($f.n) pixels)" ($f.ran -and $f.n -ge 0 -and $f.n -lt 30)
  # W783: A held with the stick forward: the person rises while going forward (on the island: first.ddd has no land to jump from)
  $j = Run-Case 'jump' @('sticks 0 100 0 0 800', 'where', 'right a down', 'sticks 0 100 0 0 300', 'where', 'right a up', 'wait 1500') $null 'worlds\island.ddd'
  $at = @(Select-String -Path $j.log -Pattern 'xrsim: at (\S+) (\S+) (\S+) ' | ForEach-Object { ,@($_.Matches[0].Groups[1..3] | ForEach-Object { [double]$_.Value }) })
  $rose = 0.0; $went = 0.0
  if ($at.Count -eq 2) { $rose = $at[1][1] - $at[0][1]; $went = [Math]::Sqrt([Math]::Pow($at[1][0] - $at[0][0], 2) + [Math]::Pow($at[1][2] - $at[0][2], 2)) }
  Check "marker: A with the stick forward rises ($rose m) while going forward ($went m)" ($j.ran -and $rose -gt 0.15 -and $went -gt 0.15)
  if ($Mutants) {
    $env:PEGASUS_MUTANT = 'marker-zone-leak'; & $exe --checks --no-audio *> $null; $rc = $LASTEXITCODE; Remove-Item Env:PEGASUS_MUTANT
    Check 'marker: with the marker-zone-leak mutant the checks FAIL' ($rc -ne 0)
  }
  Remove-Item Env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

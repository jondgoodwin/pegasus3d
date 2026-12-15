# W446: the water scene's pictures move and repeat. Runs pegasus.exe --shot of worlds\pamela-water.ddd at steps 150, 210 and 270
# (W442's step-derived time: the clock of a shot is its step over STEP_HZ), twice each; passes when
#   - the three pictures differ from each other (the water moves), and
#   - the same step gives the same picture on both runs (reproducible).
# With -Mutant water-frozen (PEGASUS_MUTANT) the water gets no time, the pictures do not differ and the check must FAIL.
# Run from the repository root: pwsh -NoProfile -File pegasus\tools\water-moves.ps1 [-Out <folder>] [-Mutant <name>]
param($Out = "$env:TEMP\w446-moves", $Mutant = '', $Lane = 4399)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
. "$PSScriptRoot\testenv.ps1"   # W408/W490: the test window stays off the screen, and the test's own person file, never the person's
$exe = "$root\build\release\pegasus.exe"
New-Item -ItemType Directory -Force $Out | Out-Null
$env:PEGASUS_SHOT_BIG = '1'
if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant } else { Remove-Item env:PEGASUS_MUTANT -ErrorAction SilentlyContinue }
$view = '90,135,-20,0,95,-285,50'      # close on the fall and the pool at its foot, in centimetres
$lr = 'C:\src\zz-cone-module-tools\loaded-run.ps1'
function Take($name, $after, $v) {
  $file = "$Out\$name.png"
  Remove-Item $file -ErrorAction SilentlyContinue
  & pwsh -NoProfile -File $lr -LrBuild -LrLane $Lane $exe --world "$root\worlds\pamela-water.ddd" --shot $file --shot-view $v --shot-after $after | Out-Null
  if (-not (Test-Path $file)) { throw "no picture $file" }
  $file
}
# pixels of the scene (rows 110..619: not the window's fading chrome) that differ between two shots, by pegasus\tools\shotdiff.py
function Differ($a, $b) { $o = & python -I "$PSScriptRoot\shotdiff.py" $a $b; if ($o -match 'differing=(\d+) of (\d+)') { [int]$Matches[1] } else { throw "shotdiff: $o" } }
$f = @{}
foreach ($s in 150, 210, 270) { foreach ($run in 'a', 'b') { $f["$s$run"] = Take "f$s$run" $s $view } }
$ok = $true
$same = 50          # at most this many of 652800 scene pixels may differ between two runs of one step (a lone pixel was seen)
$moved = 6000       # at least this many must differ between two steps (about 1%)
foreach ($s in 150, 210, 270) { $n = Differ $f["${s}a"] $f["${s}b"]; Write-Output "step ${s}: $n pixels differ between two runs"; if ($n -gt $same) { Write-Output "FAIL: step $s differs between two runs"; $ok = $false } }
foreach ($p in @(@(150, 210), @(210, 270), @(150, 270))) { $n = Differ $f["$($p[0])a"] $f["$($p[1])a"]; Write-Output "steps $($p[0]) and $($p[1]): $n pixels differ"; if ($n -lt $moved) { Write-Output "FAIL: the pictures at steps $($p[0]) and $($p[1]) hardly differ (the water does not move)"; $ok = $false } }
if ($ok) { Write-Output "water-moves: ok (three different pictures, each the same on two runs)" }
exit $(if ($ok) { 0 } else { 1 })

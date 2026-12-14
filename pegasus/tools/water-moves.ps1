# W446: the water scene's pictures move and repeat. Runs pegasus.exe --shot of worlds\pamela-water.ddd at steps 150, 210 and 270
# (W442's step-derived time: the clock of a shot is its step over STEP_HZ), twice each; passes when
#   - the three pictures differ from each other (the water moves), and
#   - the same step gives the same picture on both runs (reproducible).
# With -Mutant water-frozen (PEGASUS_MUTANT) the water gets no time, the pictures do not differ and the check must FAIL.
# Run from the repository root: pwsh -NoProfile -File pegasus\tools\water-moves.ps1 [-Out <folder>] [-Mutant <name>]
param($Out = "$env:TEMP\w446-moves", $Mutant = '', $Lane = 4399)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
$exe = "$root\build\release\pegasus.exe"
New-Item -ItemType Directory -Force $Out | Out-Null
$env:PEGASUS_TEST_WINDOW = 'away'
$env:PEGASUS_SHOT_BIG = '1'
if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant } else { Remove-Item env:PEGASUS_MUTANT -ErrorAction SilentlyContinue }
$view = '90,135,-20,0,95,-285,50'      # close on the fall and the pool at its foot, in centimetres
$lr = 'C:\src\zz-cone-module-tools\loaded-run.ps1'
function Take($name, $after, $v) {
  $file = "$Out\$name.png"
  Remove-Item $file -ErrorAction SilentlyContinue
  & pwsh -NoProfile -File $lr -LrBuild -LrLane $Lane $exe --world "$root\worlds\pamela-water.ddd" --shot $file --shot-view $v --shot-after $after | Out-Null
  if (-not (Test-Path $file)) { throw "no picture $file" }
  (Get-FileHash $file).Hash
}
$h = @{}
foreach ($s in 150, 210, 270) { foreach ($run in 'a', 'b') { $h["$s$run"] = Take "f$s$run" $s $view } }
$ok = $true
foreach ($s in 150, 210, 270) { if ($h["${s}a"] -ne $h["${s}b"]) { Write-Output "FAIL: step $s differs between two runs"; $ok = $false } }
if ($h['150a'] -eq $h['210a'] -or $h['210a'] -eq $h['270a'] -or $h['150a'] -eq $h['270a']) { Write-Output "FAIL: the pictures at steps 150, 210, 270 are not all different (the water does not move)"; $ok = $false }
if ($ok) { Write-Output "water-moves: ok (three different pictures, each the same on two runs)" }
exit $(if ($ok) { 0 } else { 1 })

# Covers: tools/samesurface/*, pegasus/worlds/*, pegasus/marketplace/lighthouses/*, pegasus/marketplace/outdoors/*
# By hand: it compiles tools\samesurface and reads every world, so one world's old patch would stop every other world's change
# W675: no visible pair of surfaces of our worlds lies in the same place. tools\samesurface reads each world under pegasus\worlds;
# every pair it lists (by the two parts and the way the face looks) must be in fixtures\samesurface\hidden.txt, which holds only
# pairs a visitor cannot see (a world not named there must list nothing). A new one is a patch that flickers: move or shorten one of the two by 5 mm to 2 cm (worlds-and-scenes.md,
# "Two surfaces in one place flicker").
# Run from the repository's root:  pwsh -NoProfile -File pegasus\tools\worlds-samesurface-test.ps1  [-Tree <a tree whose worlds to read>]
param([string]$Tree = '')
$here = Split-Path -Parent $PSCommandPath
$root = Split-Path -Parent (Split-Path -Parent $here)
. (Join-Path $root 'tools\coneenv.ps1')
if (-not $Tree) { $Tree = $root }

Push-Location (Join-Path $root 'tools\samesurface')
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }
$built = $LASTEXITCODE
Pop-Location
if ($built -ne 0) { Write-Output "FAIL: tools\samesurface did not build (exit $built)"; exit 1 }
$exe = Join-Path $root 'tools\samesurface\build\release\samesurface.exe'

$allowed = [ordered]@{}
foreach ($line in Get-Content (Join-Path $here 'fixtures\samesurface\hidden.txt')) {
  if ($line -match '^\s*(#|$)') { continue }
  if ($line -match '^world (\S+)$') { $world = $Matches[1]; $allowed[$world] = [Collections.Generic.HashSet[string]]::new(); continue }
  [void]$allowed[$world].Add($line)
}

$fail = 0
$dir = (Resolve-Path (Join-Path $Tree 'pegasus\worlds')).Path
$worlds = @(Get-ChildItem $dir -Recurse -Filter *.ddd | Where-Object { $_.Name -notlike '*.state.ddd' } | Sort-Object FullName)
foreach ($w in $worlds) {
  $world = $w.FullName.Substring($dir.Length + 1).Replace('\', '/') -replace '\.ddd$', ''
  if (-not $allowed.Contains($world)) { $allowed[$world] = [Collections.Generic.HashSet[string]]::new() }
  $file = $w.FullName
  $out = @(& $exe --places $file)
  if ($LASTEXITCODE -ne 0) { Write-Host "FAIL ${world}: samesurface exit $LASTEXITCODE"; $fail++; continue }
  $new = [Collections.Generic.SortedSet[string]]::new()
  foreach ($l in $out) {
    if ($l -notmatch '^\s+[\d.]+ cm2\s+gap [\d.]+ mm\s+at \([^)]*\)\s+facing (.*?)  (\S+) / (\S+)$') { continue }
    $face, $a, $b = $Matches[1], $Matches[2], $Matches[3]                   # the next -match overwrites $Matches
    $way = if ($face -match '^[+-][xyz]$') { $face } else { 'sloped' }
    $key = "$a / $b | $way"
    if (-not $allowed[$world].Contains($key)) { [void]$new.Add($key) }
  }
  if ($new.Count) {
    Write-Host "FAIL ${world}: $($new.Count) pairs that a visitor may see"
    $new | ForEach-Object { Write-Host "  $_" }
    $fail++
  } else { Write-Host "ok   $world ($($allowed[$world].Count) hidden pairs allowed)" }
}
if ($fail) { Write-Output "worlds-samesurface-test: $fail worlds FAILED"; exit 1 }
Write-Output 'worlds-samesurface-test: passed'
exit 0

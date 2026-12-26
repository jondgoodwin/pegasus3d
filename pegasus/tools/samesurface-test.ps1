# Covers: tools/samesurface/*
# W674: tools\samesurface, on the small boxes of fixtures\samesurface\boxes.ddd (no window, no browser).
# What it must tell: a shared face of two colors, with its two paths; one texture placed otherwise; two sloped faces in one plane; two faces
# of one part. What it must only count: the same with one look. What it must not tell: faces 5 mm apart, back to back, touching at an edge, or
# overlapping by 2 cm2. The fixture says each case's size, so the areas are checked too.
# Run from the repository's root:  pwsh -NoProfile -File pegasus\tools\samesurface-test.ps1
$here = Split-Path -Parent $PSCommandPath
$root = Split-Path -Parent (Split-Path -Parent $here)
. (Join-Path $root 'tools\coneenv.ps1')
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

Push-Location (Join-Path $root 'tools\samesurface')
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }
$built = $LASTEXITCODE
Pop-Location
if ($built -ne 0) { Write-Output "FAIL: tools\samesurface did not build (exit $built)"; exit 1 }

$exe = Join-Path $root 'tools\samesurface\build\release\samesurface.exe'
$world = Join-Path $here 'fixtures\samesurface\boxes.ddd'

$pairs = @(& $exe $world)
Check 'the tool reads the world and exits 0' ($LASTEXITCODE -eq 0)
$pairs | ForEach-Object { Write-Host "  $_" }
# one line a pair of parts, the largest area first
$told = @($pairs | Where-Object { $_ -match '^\s+[\d.]+ cm2 ' } | ForEach-Object { $_ -replace '^\s+([\d.]+) cm2 .*  (\S+) / (\S+)$', '$1 $2 $3' })
$want = '7800.0 movedA movedB', '5000.0 slopeRed slopeBlue', '4800.0 sharedRed sharedBlue', '4800.0 joined joined'
Check 'it tells the pairs that differ, largest first, and no other' (($told -join '; ') -eq ($want -join '; '))
Check 'it gives a point on the shared face, in the world''s coordinates' `
  ([bool]($pairs -match '^\s+4800\.0 cm2  gap 0\.000 mm  at \(0\.\d{3}, 1\.000, 0\.\d{3}\)  sharedRed / sharedBlue$'))
Check 'those that look the same are counted: the one-color pair and the one texture alike' `
  ([bool]($pairs -match '^samesurface: 4 pairs of parts .* 2 that look the same \(8400\.0 cm2\), counted only$'))
Check 'faces 5 mm apart, back to back, touching at an edge or overlapping by 2 cm2 are not told' `
  (-not ($pairs -match '\b(apart|back|edge|small)(Red|Blue)\b'))
Check 'the default gap is one depth step at 10 m, printed with the arithmetic' `
  ([bool]($pairs -match 'gap 0\.060 mm \(one depth step at 10 m\).*0\.005 mm at 3 m, 0\.060 mm at 10 m, 0\.536 mm at 30 m'))

# one line a place: two places of movedA / movedB, on two planes that meet at an edge
$places = @(& $exe --places $world)
$moved = @($places | Where-Object { $_ -match '  movedA / movedB$' })
Check '--places gives each plane of movedA / movedB on its own line, with the way it faces' `
  ($moved.Count -eq 2 -and ($moved[0] -match '^\s+4800\.0 cm2 .*facing \+y ') -and ($moved[1] -match '^\s+3000\.0 cm2 .*facing -z '))

# a wider gap takes in the faces 5 mm apart
$wide = @(& $exe --gap 6 $world)
Check '--gap 6 takes in the faces 5 mm apart' ([bool]($wide -match '  apartRed / apartBlue$'))

if ($fail) { Write-Output "samesurface-test: $fail FAILED"; exit 1 }
Write-Output 'samesurface-test: passed'
exit 0

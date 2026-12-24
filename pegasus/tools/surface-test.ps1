# W548: a material's texture set and surface modifiers, driven through `pegasus.exe --checks` (src\surfacecheck.cone).
# The check passes; with the surface-drop-maps mutant (the upload leaves the maps out) it FAILS, and so does it with the mips-on-frame
# mutant (W554: the upload builds the chains itself, 3 builds on the render thread, 0 expected); with PEGASUS_SURFACE_SHOTS set it draws
# the plank siding on a flat quad offscreen, twice, and writes the two pictures (BMP) into build\drive. With no GPU the check says so and
# the mutant cannot fail: that case is told, not failed.
# Run from the repository root:  pwsh -NoProfile -File pegasus\tools\surface-test.ps1   (after pegasus\build.ps1)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
# pegasus --checks --no-audio in the pegasus folder; returns its exit code and the lines of its output that name the surface check
function Run-Checks($name) {
  $log = Join-Path $out "surface-$name.txt"
  $p = Start-Process -FilePath $exe -ArgumentList @('--checks', '--no-audio') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  $null = $p.Handle
  if ($p.WaitForExit(600000)) { $p.WaitForExit(); $rc = $p.ExitCode } else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124 }
  $line = (Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | Where-Object { $_ -match '^check surface:' } | Select-Object -First 1)
  [pscustomobject]@{ rc = $rc; line = [string]$line }
}
try {
  $a = Run-Checks 'plain'
  Check 'surface: the checks pass and the surface check says ok' ($a.rc -eq 0 -and $a.line -match ': ok$')
  $gpu = $a.line -notmatch 'no GPU'
  if ($gpu) {
    Check 'surface: with a GPU the maps and the modifiers were checked' ($a.line -match 'maps true, modifiers true')
    $env:PEGASUS_MUTANT = 'surface-drop-maps'; $m = Run-Checks 'mutant'; Remove-Item Env:PEGASUS_MUTANT
    Check 'surface: with the surface-drop-maps mutant the checks FAIL' ($m.rc -ne 0 -and $m.line -match 'maps false')
    Check 'surface: with a GPU the upload built no chain on the render thread' ($a.line -match 'chains built on the frame 0')
    $env:PEGASUS_MUTANT = 'mips-on-frame'; $c = Run-Checks 'mutant-mips'; Remove-Item Env:PEGASUS_MUTANT
    Check 'surface: with the mips-on-frame mutant the checks FAIL (3 chains built on the frame)' ($c.rc -ne 0 -and $c.line -match 'chains built on the frame 3')
    foreach ($f in 'planks.bmp', 'planks-island.bmp') { Remove-Item -LiteralPath (Join-Path $out $f) -ErrorAction SilentlyContinue }
    $env:PEGASUS_SURFACE_SHOTS = $out; $s = Run-Checks 'shots'; Remove-Item Env:PEGASUS_SURFACE_SHOTS
    Check 'surface: the two pictures are drawn' ($s.rc -eq 0 -and (Test-Path (Join-Path $out 'planks.bmp')) -and (Test-Path (Join-Path $out 'planks-island.bmp')))
    # W554: pegasus.exe itself gives its Loader the chain builder, and a shot waits for a world function's set: a cold pattern cache and
    # no --shot-after, so the shot has only the Loader's picture count to wait by. surface-plate.ddd is a grey sheet with holes cut
    # out over an orange board; without its set the sheet is solid white.
    $py = Join-Path $out 'holes.py'
    Set-Content $py @'
import sys
from PIL import Image
px = Image.open(sys.argv[1]).convert('RGB').crop((260, 150, 380, 250)).tobytes()
n = len(px) // 3
print(round(sum(1 for i in range(n) if px[3 * i] > 120 and px[3 * i] > 2 * px[3 * i + 2]) / n, 3))
'@
    function Shoot-Plate($name) {
      $env:PEGASUS_MESH_CACHE = Join-Path $out "surface-cache-$name"
      Remove-Item -Recurse -Force -LiteralPath $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
      $bmp = Join-Path $out "surface-$name.bmp"
      Remove-Item -LiteralPath $bmp -ErrorAction SilentlyContinue
      $p = Start-Process -FilePath $exe -ArgumentList @('--no-audio', '--world', 'worlds\surface-plate.ddd', '--shot', "`"$bmp`"") -WorkingDirectory $pg -RedirectStandardOutput "$bmp.log" -RedirectStandardError "$bmp.err" -PassThru -WindowStyle Hidden
      $null = $p.Handle
      if (-not $p.WaitForExit(600000)) { & taskkill /T /F /PID $p.Id *> $null }
      Remove-Item Env:PEGASUS_MESH_CACHE
      if (Test-Path $bmp) { [double](& python $py $bmp) } else { -1.0 }
    }
    $h = Shoot-Plate 'plate'
    Check "surface: pegasus.exe shows the baked plate with its holes (orange share $h)" ($h -gt 0.1 -and $h -lt 0.6)
    $env:PEGASUS_MUTANT = 'sets-unchained'; $u = Shoot-Plate 'plate-unchained'; Remove-Item Env:PEGASUS_MUTANT
    Check "surface: with the sets-unchained mutant the plate is solid (orange share $u)" ($u -ge 0 -and $u -lt 0.01)
  } else {
    Write-Host 'told: no GPU here, so the maps were not checked and the mutant cannot fail'
  }
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

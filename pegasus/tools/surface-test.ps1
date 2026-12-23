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
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl'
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
  } else {
    Write-Host 'told: no GPU here, so the maps were not checked and the mutant cannot fail'
  }
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

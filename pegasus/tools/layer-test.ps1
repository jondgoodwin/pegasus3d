# W571: light layers, driven through `pegasus.exe --checks` (src\layercheck.cone).
# The check passes; with the layers-ignored mutant (applyLights leaves a lamp's mask out) or look-layers-ignored (sceneLook leaves a
# look's layers out, W601) it FAILS. With no GPU the check says so and no mutant can fail: that case is told, not failed.
# Run from the repository root:  pwsh -NoProfile -File pegasus\tools\layer-test.ps1   (after pegasus\build.ps1)
# -Mutants adds the runs broken on purpose (layers-ignored, look-layers-ignored), which the test must see. A merge does not run them: whoever
# changes this test runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
# pegasus --checks --no-audio in the pegasus folder; returns its exit code and the lines of its output that hold the layer check's verdict
function Run-Checks($name) {
  $log = Join-Path $out "layers-$name.txt"
  $p = Start-Process -FilePath $exe -ArgumentList @('--checks', '--no-audio') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  $null = $p.Handle
  if ($p.WaitForExit(600000)) { $p.WaitForExit(); $rc = $p.ExitCode } else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124 }
  $line = (Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | Where-Object { $_ -match 'only the sphere on 2|the layers were not checked' } | Select-Object -First 1)
  [pscustomobject]@{ rc = $rc; line = [string]$line }
}
try {
  $a = Run-Checks 'plain'
  Check 'layers: the checks pass and the layer check says ok' ($a.rc -eq 0 -and $a.line -match ': ok$')
  $gpu = $a.line -notmatch 'not checked'
  if ($gpu) {
    if ($Mutants) {
      $env:PEGASUS_MUTANT = 'layers-ignored'; $m = Run-Checks 'mutant'; Remove-Item Env:PEGASUS_MUTANT
      Check 'layers: with the layers-ignored mutant the checks FAIL' ($m.rc -ne 0 -and $m.line -match 'FAILED')
      $env:PEGASUS_MUTANT = 'look-layers-ignored'; $n = Run-Checks 'mutant-look'; Remove-Item Env:PEGASUS_MUTANT
      Check 'layers: with the look-layers-ignored mutant the checks FAIL' ($n.rc -ne 0 -and $n.line -match 'FAILED')
    }
  } else {
    Write-Host 'told: no GPU here, so the layers were not checked and the mutant cannot fail'
  }
} catch { Write-Host "ERROR: $_"; $fail++ }
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

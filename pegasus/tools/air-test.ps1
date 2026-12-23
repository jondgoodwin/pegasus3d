# W568 Sky 4: a world's air (fog) from one record, driven through `pegasus.exe --checks` (src\aircheck.cone).
# Passes when the whole checks run exits 0 and its `check air:` line ends `ok` (five records map to the render settings field by field, a
# record that is off changes nothing, the island's land with no record has the island's air and another world none, setting the record
# twice rebuilds nothing more than switching the fog on does).
# Run from the repository root:  pwsh -NoProfile -File pegasus\tools\air-test.ps1   (after pegasus\build.ps1)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:PATH += ";C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$log = Join-Path $out 'air-checks.txt'
$p = Start-Process -FilePath $exe -ArgumentList @('--checks', '--no-audio') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
$null = $p.Handle
if ($p.WaitForExit(600000)) { $p.WaitForExit(); $rc = $p.ExitCode } else { & taskkill /T /F /PID $p.Id *> $null; $rc = 124 }
$line = [string](Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | Where-Object { $_ -match '^check air:' } | Select-Object -First 1)
$ok = ($rc -eq 0) -and $line.EndsWith(': ok')
if ($ok) { Write-Host 'ok   check air: ok (and the whole checks run passes)' } else { Write-Host "FAIL exit $rc; $line"; exit 1 }

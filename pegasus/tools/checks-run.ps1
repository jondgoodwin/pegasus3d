# Runs pegasus.exe --checks --no-audio headless (no window on the screen, no test world in the person's history) and passes its exit code back.
#   pwsh -NoProfile -File pegasus\tools\checks-run.ps1
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
if (-not $env:PEGASUS_BROWSER_FILE) { $env:PEGASUS_BROWSER_FILE = Join-Path $env:TEMP "checks-run-browser-$PID.txt" }
$p = Start-Process -NoNewWindow -Wait -PassThru -FilePath $exe -ArgumentList '--checks', '--no-audio' -WorkingDirectory (Resolve-Path (Join-Path $here '..\..')).Path
exit $p.ExitCode

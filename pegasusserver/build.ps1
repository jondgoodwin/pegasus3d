# Build pegasus-server (this folder) with the Cone compiler that CONE_ROOT names (default C:\src\cone): the server program, Sim in the server role with a Loader
# that builds only Sim's products, and the network (no Render, window, GPU, SDL of its own; sources in ..\pegasuscore).
# Congo names the executable for the package (pegasusserver.exe); it is copied to build\release\pegasus-server.exe.
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
$out = python "$snap\tools\congo\congo.py" build --release 2>&1
$code = $LASTEXITCODE
$out | Select-Object -Last 40
# a failed compile or link must fail the script (it once returned 0 after a failed link)
$built = ($code -eq 0)
if ($built -and (Test-Path build\release\pegasusserver.exe)) { Copy-Item build\release\pegasusserver.exe build\release\pegasus-server.exe -Force }
Pop-Location
if (-not $built) { Write-Output "BUILD FAILED (congo exit $code)"; exit 1 }

# Builds partbuild and runs its tests with the default Cone compiler (congo test --release in this folder).
# Exit code 1 when anything failed.  Pictures: set TEXELBAKE_PICTURES to a folder to get texelbake's BMPs and timings there.
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:CONE_DEPS = "$snap\deps"
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" test --release 2>&1 | Select-Object -Last 40
$code = $LASTEXITCODE
Pop-Location
if ($code -ne 0) { "FAILED: congo test (exit $code)"; exit 1 }
exit 0

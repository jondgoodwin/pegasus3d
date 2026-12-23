# Builds partbuild and runs its tests with the default Cone compiler (congo test --release in this folder), each test that has an
# expected output (tests\<name>.out; shapes.cone has none on master, so a bare 'congo test' fails on it).  Names given as arguments
# run only those.  Set TEXELBAKE_PICTURES to a folder to get texelbake's BMPs and texelbakebig's timings there.
# Exit code 1 when anything failed.
param([string[]]$Names = @())
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$env:CONE_DEPS = "$snap\deps"
if ($Names.Count -eq 0) { $Names = Get-ChildItem "$PSScriptRoot\tests\*.out" | ForEach-Object { $_.BaseName } | Sort-Object }
Push-Location $PSScriptRoot
$failed = 0
foreach ($n in $Names) {
    python "$snap\tools\congo\congo.py" test --release $n 2>&1 | Select-Object -Last 6
    if ($LASTEXITCODE -ne 0) { "FAILED: congo test $n (exit $LASTEXITCODE)"; $failed = 1 }
}
Pop-Location
exit $failed

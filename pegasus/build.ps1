# Build Pegasus (this folder) with the default Cone compiler; prints the last lines of the build
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"   # where congo finds the conescript package (tools\congo-home\config.toml)
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
$built = $LASTEXITCODE -eq 0
Pop-Location
# after a main checkout's build, the copy Quest Link starts is refreshed (tools\hub-refresh.ps1; a worktree's build changes nothing)
if ($built) { & "$PSScriptRoot\tools\hub-refresh.ps1" -Root "$PSScriptRoot\.." }

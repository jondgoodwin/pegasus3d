# Build Pegasus (this folder) with the Cone compiler that CONE_ROOT names (default C:\src\cone); prints the last lines of the build
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"   # where congo finds the conescript package (tools\congo-home\config.toml)
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
$out = python "$snap\tools\congo\congo.py" build --release 2>&1
$code = $LASTEXITCODE
$out | Select-Object -Last 40
# a failed compile or link must fail the script (it once returned 0 after a failed link)
$built = ($code -eq 0)
Pop-Location
# W293: the OpenXR loader goes beside the exe as SDL3.dll does (--xr needs it; the Khronos release's x64 loader, the same file the hub copy has)
$xrLoader = "C:\src\openxr\openxr_loader_windows-1.1.65\x64\bin\openxr_loader.dll"
if ($built) {
  if (Test-Path $xrLoader) { Copy-Item $xrLoader "$PSScriptRoot\build\release\" -Force; Write-Output "openxr_loader.dll copied beside pegasus.exe" }
  else { Write-Output "WARNING: no $xrLoader : --xr will not find the OpenXR loader (get openxr_loader_windows-1.1.65 from Khronos)" }
}
# after a main checkout's build, the copy Quest Link starts is refreshed (tools\hub-refresh.ps1; a worktree's build changes nothing)
if ($built) { & "$PSScriptRoot\tools\hub-refresh.ps1" -Root "$PSScriptRoot\.." }
if (-not $built) { Write-Output "BUILD FAILED (congo exit $code)"; exit 1 }

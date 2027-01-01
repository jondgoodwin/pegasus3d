# Build Pegasus (this folder) with the Cone compiler that tools\coneenv.ps1 names; prints the last lines of the build
. "$PSScriptRoot\..\tools\coneenv.ps1"
. "$PSScriptRoot\..\tools\waitmemory.ps1"
Wait-PegasusMemory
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
# A build installs nothing. tools\update.ps1 (from C:\src\pegasus3d) builds and installs Pegasus and its servers together.
if (-not $built) { Write-Output "BUILD FAILED (congo exit $code)"; exit 1 }

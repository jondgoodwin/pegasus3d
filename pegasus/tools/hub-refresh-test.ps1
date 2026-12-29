# Covers: pegasus/tools/hub-refresh.ps1, pegasus/tools/hub-edited.ps1
# W653: a scratch main checkout refreshes a scratch hub. The hub has marketplace beside worlds, keeps files of its own under each,
# and opens its island (which imports ../../marketplace/outdoors) with 0 problems. C:\src\pegasus-hub is never touched.
#   pwsh -NoProfile -File pegasus\tools\hub-refresh-test.ps1      (needs pegasus.exe built, release)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'testenv.ps1')                              # W408: the test window stays off the screen
$pegasus = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$release = (Resolve-Path (Join-Path $pegasus 'build\release')).Path
$dir = (New-Item -ItemType Directory -Force (Join-Path $env:TEMP "hub-refresh-test-$PID")).FullName
$root = Join-Path $dir 'root'
$hub = Join-Path $dir 'hub'
$wrong = @()
try {
  New-Item -ItemType Directory -Force "$root\.git", "$root\pegasus\build\release", "$hub\worlds", "$hub\marketplace" | Out-Null
  Copy-Item "$release\pegasus.exe", "$release\*.dll" "$root\pegasus\build\release"
  foreach ($f in 'data', 'fonts', 'worlds', 'marketplace') { Copy-Item (Join-Path $pegasus $f) "$root\pegasus" -Recurse }
  'kept' | Set-Content "$hub\worlds\only-in-hub.txt", "$hub\marketplace\only-in-hub.txt"
  & (Join-Path $PSScriptRoot 'hub-refresh.ps1') -Root $root -Hub $hub
  foreach ($f in 'worlds\only-in-hub.txt', 'marketplace\only-in-hub.txt', 'marketplace\outdoors.ddd') {
    if (-not (Test-Path "$hub\$f")) { $wrong += "the hub has no $f" }
  }
  $out = @(& "$hub\pegasus.exe" --world "$hub\worlds\island\island.ddd" --shot "$dir\island.bmp" --no-audio 2>&1 | ForEach-Object { "$_" })
  $code = $LASTEXITCODE
  if (($out -join "`n") -notmatch ' 0 problems, 0 parts dropped') { $wrong += 'the island did not open with 0 problems, 0 parts dropped' }
  if ($code -ne 0) { $wrong += "pegasus exited $code" }
  if ($wrong) { $out | Select-String 'problems|\.ddd:\d+:\d+: |cannot' | Select-Object -First 8 | ForEach-Object { Write-Output "     $_" } }
} finally { Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue }
if ($wrong) { $wrong | ForEach-Object { Write-Output "FAIL $_" }; exit 1 }
Write-Output 'hub-refresh-test: PASS'
exit 0

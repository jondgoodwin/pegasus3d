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
  New-Item -ItemType Directory -Force "$root\pegasus\build\release", "$hub\worlds", "$hub\marketplace" | Out-Null
  git init -q $root                                                     # a real repository: hub-edited.ps1 asks it what it has had
  Copy-Item "$release\pegasus.exe", "$release\*.dll" "$root\pegasus\build\release"
  foreach ($f in 'data', 'fonts', 'worlds', 'marketplace') { Copy-Item (Join-Path $pegasus $f) "$root\pegasus" -Recurse }
  'kept' | Set-Content "$hub\worlds\only-in-hub.txt", "$hub\marketplace\only-in-hub.txt"
  # two files both sides have. 'edited': the hub's text was never in the repository, so it is the person's and is kept.
  # 'old': the hub's text is what the repository had before, so it is brought up to date.
  foreach ($d in 'worlds', 'marketplace') {
    'as it was' | Set-Content "$root\pegasus\$d\probe-old.txt"
    git -C $root -c core.safecrlf=false add "pegasus/$d/probe-old.txt"
    Copy-Item "$root\pegasus\$d\probe-old.txt" "$hub\$d\probe-old.txt"
    'as it is now' | Set-Content "$root\pegasus\$d\probe-old.txt", "$root\pegasus\$d\probe-edited.txt"
    'changed in the hub' | Set-Content "$hub\$d\probe-edited.txt"
  }
  $said = @(& (Join-Path $PSScriptRoot 'hub-refresh.ps1') -Root $root -Hub $hub)
  $said | ForEach-Object { Write-Output $_ }
  foreach ($f in 'worlds\only-in-hub.txt', 'marketplace\only-in-hub.txt', 'marketplace\outdoors.ddd') {
    if (-not (Test-Path "$hub\$f")) { $wrong += "the hub has no $f" }
  }
  foreach ($d in 'worlds', 'marketplace') {
    if ((Get-Content "$hub\$d\probe-edited.txt" -Raw).Trim() -ne 'changed in the hub') { $wrong += "a file edited in the hub was overwritten: $d\probe-edited.txt" }
    if (-not ($said -match [regex]::Escape("  $d\probe-edited.txt"))) { $wrong += "the refresh did not name the file it kept: $d\probe-edited.txt" }
    if ((Get-Content "$hub\$d\probe-old.txt" -Raw).Trim() -ne 'as it is now') { $wrong += "a file the hub had not edited was not brought up to date: $d\probe-old.txt" }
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

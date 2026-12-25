# Covers: pegasus/marketplace/*, pegasus/worlds/island/*, conescript/src/expand.cone, conescript/src/imports.cone, conescript/src/worldfiles.cone, conescript/src/understand.cone, pegasuscore/src/loaderactor.cone, pegasuscore/src/worldfetch.cone
# W650: the island made of marketplace items, and every item's try-it world (marketplace\*\*\try\try.ddd, found, not listed), open off
# screen with 0 problems, 0 parts dropped, 0 parts left out and no picture that could not be read. One line each.
#   pwsh -NoProfile -File pegasus\tools\marketplace-test.ps1      (needs pegasus.exe built, release)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'testenv.ps1')                              # W408: the test window stays off the screen
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$exe = (Resolve-Path (Join-Path $root 'build\release\pegasus.exe')).Path
$worlds = @("$root\worlds\island\island.ddd") + @(Get-ChildItem "$root\marketplace\*\*\try\try.ddd" | ForEach-Object FullName)
if ($worlds.Count -lt 2) { Write-Output "FAIL no try-it world found under $root\marketplace"; exit 1 }
$dir = New-Item -ItemType Directory -Force (Join-Path $env:TEMP "marketplace-test-$PID")

# (the mesh cache is the usual one: it is written by rename, so several Pegasus at once may share it)
$atOnce = [Math]::Min(4, [Math]::Max(1, $(if ($env:PYTHON_CPU_COUNT) { [int]$env:PYTHON_CPU_COUNT } else { 4 })))
$clock = [Diagnostics.Stopwatch]::StartNew()
$results = $worlds | ForEach-Object -ThrottleLimit $atOnce -Parallel {
  $name = $_.Substring($using:root.Length + 1)
  $shot = Join-Path $using:dir "$($name.Replace('\', '-')).bmp"
  $out = @(& $using:exe --world $_ --shot $shot --no-audio 2>&1 | ForEach-Object { "$_" })
  $code = $LASTEXITCODE
  $all = $out -join "`n"
  $wrong = @()
  if ($all -match ' (\d+) problems, (\d+) parts dropped') {
    if ($Matches[1] -ne '0') { $wrong += "$($Matches[1]) problems" }
    if ($Matches[2] -ne '0') { $wrong += "$($Matches[2]) parts dropped" }
  } else { $wrong += 'the log has no count of problems' }
  if ($all -match 'after the builds: (\d+) parts left out') { if ($Matches[1] -ne '0') { $wrong += "$($Matches[1]) parts left out" } }
  else { $wrong += 'the log has no count of parts left out' }
  $unread = @($out -match '^loader: (imageFile|textured): |^loader: .* cannot be opened')
  if ($unread) { $wrong += "$($unread.Count) pictures or files that could not be read" }
  if ($code -ne 0) { $wrong += "pegasus exited $code" }
  if ($wrong) {
    $said = @($out -match '\.ddd:\d+:\d+: ') + $unread | Select-Object -First 5
    [pscustomobject]@{ ok = $false; line = (@("FAIL ${name}: $($wrong -join ', ')") + @($said | ForEach-Object { "     $_" })) -join "`n" }
  } else { [pscustomobject]@{ ok = $true; line = "PASS $name" } }
} | ForEach-Object { Write-Host $_.line; $_ }
Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
$failed = @($results | Where-Object { -not $_.ok }).Count
Write-Output "marketplace-test: $($worlds.Count) worlds, $failed failed, $([int]$clock.Elapsed.TotalSeconds) s, $atOnce at once"
if ($failed -or @($results).Count -ne $worlds.Count) { exit 1 }
exit 0

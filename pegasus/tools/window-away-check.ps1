# W408: fails if a script in pegasus\tools (or pegasus\strip-test.ps1) that starts pegasus.exe or guidebrowser.exe does not dot-source
# testenv.ps1 (which sets PEGASUS_TEST_WINDOW=away: the test's window stays off the screen), or if testenv.ps1 stopped setting it.
# Run:  pwsh -NoProfile -File pegasus\tools\window-away-check.ps1     (exit 0 = every script has it)
# -Root names another checkout (the check's own test points it at a changed copy).
param([string]$Root)
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
# By name: tools that are not tests. The hand-run ones are meant for the person's own screen; the others only copy or build.
$exceptions = @('run-chrome.bat', 'run-portal.bat', 'hub-refresh.ps1', 'build.ps1', 'desktop-watch.ps1')
$bad = 0
$env = Join-Path $Root 'pegasus\tools\testenv.ps1'
if (-not ((Test-Path $env) -and (Select-String -Path $env -Pattern "^\s*\`$env:PEGASUS_TEST_WINDOW\s*=\s*'away'" -Quiet))) {
  Write-Host "FAIL testenv.ps1 does not set PEGASUS_TEST_WINDOW = 'away'"; $bad++
}
$files = @(Get-ChildItem (Join-Path $Root 'pegasus\tools') -File | Where-Object { $_.Extension -in '.ps1', '.bat' }) +
         @(Get-ChildItem (Join-Path $Root 'pegasus') -File -Filter *.ps1)
$seen = 0
foreach ($f in $files) {
  if ($f.Name -in $exceptions -or $f.Name -eq 'testenv.ps1' -or $f.Name -eq 'window-away-check.ps1') { continue }
  if (-not (Select-String -Path $f.FullName -Pattern 'pegasus\.exe|guidebrowser\.exe' -Quiet)) { continue }
  $seen++
  $text = Get-Content -Raw $f.FullName
  # the dot-source must come before the first line that names the exe
  $lines = $text -split "`r?`n"
  $src = -1; $use = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($src -lt 0 -and $lines[$i] -match '^\s*\.\s+.*testenv\.ps1') { $src = $i }
    if ($use -lt 0 -and $lines[$i] -notmatch '^\s*#' -and $lines[$i] -match 'pegasus\.exe|guidebrowser\.exe') { $use = $i }
  }
  if ($src -lt 0 -or ($use -ge 0 -and $src -gt $use)) { Write-Host "FAIL $($f.Name): starts Pegasus without dot-sourcing testenv.ps1 first"; $bad++ }
}
Write-Host "window-away-check: $seen scripts start Pegasus, $bad failures"
if ($bad -gt 0) { exit 1 }
exit 0

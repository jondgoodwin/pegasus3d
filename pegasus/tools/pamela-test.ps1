# W468: Pamela's garden from the folders Jon starts Pegasus in (C:\src\incubator, and C:\ as well), with his launch file as it is.
# Neither folder has a worlds folder, so Find a world's list and the worlds it names are found beside the executable.
#   find: Ctrl+L, "pamela" typed, Enter (drive\pamela-find.drive) opens Pamela's garden from the list
#   card: the hub world's Pamela card (the 4th card: --card-press STEP,HOLD_MS,3) crosses to it
# Each run's log must show the list read from a path and "pamela.ddd: ... 0 parts dropped". A mutant PEGASUS_MUTANT=none is not needed:
# run from a folder with no worlds, the log shows what the list's path was.
# Run from anywhere:  pwsh -NoProfile -File pegasus\tools\pamela-test.ps1 [-Launch C:\src\incubator\portalhub.launch] [-Exe path]
param([string]$Launch = 'C:\src\incubator\portalhub.launch', [string]$Exe = '', [string[]]$Folders = @('C:\src\incubator', 'C:\'))
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
if (-not $Exe) { $Exe = Join-Path $pg 'build\release\pegasus.exe' }
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$env:PEGASUS_UI_SCALE = '1.0'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Run-Pegasus($name, $cwd, [string[]]$argv) {
  $log = Join-Path $out "$name.log"
  $p = Start-Process -NoNewWindow $Exe -ArgumentList $argv -WorkingDirectory $cwd -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit(150000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $name" }
  $log
}
$first = Join-Path $pg 'tools\fixtures\first.ddd'
$hub = Join-Path $pg 'tools\fixtures\cardshub.ddd'
foreach ($dir in $Folders) {
  $tag = ($dir -replace '[^A-Za-z0-9]', '_')
  $l = Run-Pegasus "pamela-find$tag" $dir @('--no-audio', '--launch', $Launch, '--world', $first, '--drive', (Join-Path $here 'drive\pamela-find.drive'), '--drive-log', "$out\pamela-find$tag.log", '--drive-dir', $out)
  Check "find from ${dir}: the directory was read" ((Select-String -Path $l -Pattern 'chrome: directory read from .*directory.txt: \d+ world' -Quiet))
  Check "find from ${dir}: Pamela's garden loaded whole" ((Select-String -Path $l -Pattern 'pamela.ddd: .* 0 parts dropped' -Quiet))
  $l = Run-Pegasus "pamela-card$tag" $dir @('--no-audio', '--launch', $Launch, '--world', $hub, '--steps', '1500', '--stand', '--card-press', '120,50,3')
  Check "card from ${dir}: crossed to Pamela's garden" ((Select-String -Path $l -Pattern 'completes: crossing to .*pamela.ddd' -Quiet))
  Check "card from ${dir}: Pamela's garden loaded whole" ((Select-String -Path $l -Pattern 'pamela.ddd: .* 0 parts dropped' -Quiet))
}
# as Jon starts it: no --world, so his launch file's own world, the server's hub (needs the internet). A list's local world must open from a
# web world too (14 Dec: it was read against the web world's address and answered 404)
$l = Run-Pegasus 'pamela-from-web' 'C:\src\incubator' @('--no-audio', '--launch', $Launch, '--drive', (Join-Path $here 'drive\pamela-find.drive'), '--drive-log', "$out\pamela-from-web.log", '--drive-dir', $out)
Check 'find from the server hub: the person was in a web world' ((Select-String -Path $l -Pattern 'loader: world https://.* 0 parts dropped' -Quiet))
Check 'find from the server hub: Pamela''s garden loaded whole' ((Select-String -Path $l -Pattern 'pamela.ddd: .* 0 parts dropped' -Quiet))
# the headset (a simulated one, PEGASUS_XR_SIM as xrsim-test.ps1): the beam on the hub's Pamela card, a trigger pull
$env:PEGASUS_XR_SIM = Join-Path $here 'drive\pamela-xr.xrsim'
$l = Run-Pegasus 'pamela-xr' 'C:\src\incubator' @('--no-audio', '--launch', $Launch, '--world', $hub)
Remove-Item Env:PEGASUS_XR_SIM
Check 'headset: the beam on the card crossed to Pamela''s garden' ((Select-String -Path $l -Pattern 'completes: crossing to .*pamela.ddd' -Quiet))
Check 'headset: Pamela''s garden loaded whole' ((Select-String -Path $l -Pattern 'pamela.ddd: .* 0 parts dropped' -Quiet))
if ($fail -gt 0) { Write-Host "$fail check(s) failed"; exit 1 }
Write-Host 'all passed'

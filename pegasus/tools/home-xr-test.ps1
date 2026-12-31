# Covers: pegasus/src/xrhands.cone, pegasus/src/xrpanel.cone, pegasus/src/xrscreens.cone, pegasus/src/xrsim.cone, pegasus/src/chrome.cone, pegasus/tools/drive/home.xrsim, pegasus/tools/fixtures/first.ddd, pegasus/tools/fixtures/home-list.txt, pegasus/worlds/island.ddd
# W490: Home from the simulated headset's menu (PEGASUS_XR_SIM, as xrsim-test.ps1): from tools\fixtures\first.ddd the menu's Home button takes the person
# to worlds\island.ddd and the island is let in, with a person file full of other history. Its own person file (testenv.ps1), never the person's.
# Usage: pwsh -NoProfile -File tools\home-xr-test.ps1   (exit 0 = ok)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$env:PEGASUS_DIRECTORY = Join-Path $here 'fixtures\home-list.txt'   # the home is the list's: worlds/island.ddd
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\home'
New-Item -ItemType Directory -Force $out | Out-Null
$log = Join-Path $out 'home-xr.log'
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'home-xr-person.txt'
Set-Content $env:PEGASUS_BROWSER_FILE @('history worlds/filler3.ddd', 'history worlds/filler2.ddd', 'history tools/fixtures/portalb.ddd', 'bookmark tools/fixtures/portala.ddd')
$env:PEGASUS_XR_SIM = Join-Path $here 'drive\home.xrsim'
$p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
Remove-Item Env:PEGASUS_XR_SIM -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
Check 'the headset script ran to its end' ((Select-String -Path $log -Pattern 'xrsim: done' -Quiet) -and -not (Select-String -Path $log -Pattern 'xrsim: FAIL' -Quiet))
Check 'Home crossed to the island' (Select-String -Path $log -Pattern 'player: crossing to [^ ]*island\.ddd' -Quiet)
Check 'the person was let into the island' (Select-String -Path $log -Pattern 'player: the person inhabits zone 1' -Quiet)
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

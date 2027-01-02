# Covers: pegasuscore/src/seat.cone, pegasuscore/src/simactor.cone, pegasuscore/src/walker.cone, pegasus/src/playeractor.cone, pegasus/src/renderactor.cone, pegasus/src/inputmap.cone, pegasus/data/input-bindings.map, pegasus/tools/drive/sit.xrsim, pegasus/tools/fixtures/sit.ddd
# The right B sits a person down on what is behind them and stands them up (W784), with no headset (PEGASUS_XR_SIM): the eye
# drawn goes through Player, Sim and Render.
# Usage: pwsh -NoProfile -File tools\sit-test.ps1   (exit 0 = ok)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\sit'
New-Item -ItemType Directory -Force $out | Out-Null
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'person.txt'
$log = Join-Path $out 'run.log'
$env:PEGASUS_XR_SIM = Join-Path $here 'drive\sit.xrsim'
$p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\sit.ddd') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
Remove-Item Env:PEGASUS_XR_SIM
$at = @{}; $name = ''
foreach ($line in Get-Content $log) {
  if ($line -match '^xrsim: (\w+)$' -and $Matches[1] -ne 'done') { $name = $Matches[1] }
  elseif ($line -match '^xrsim: at (\S+) (\S+) (\S+) yaw (\S+)') { $at[$name] = @{ x = [double]$Matches[1]; y = [double]$Matches[2]; z = [double]$Matches[3]; yaw = [double]$Matches[4] }; Write-Host "     $name $($Matches[1]) $($Matches[2]) $($Matches[3]) yaw $($Matches[4])" }
}
$script:fail = 0
function Ok($what, $ok) { Write-Host ("{0} {1}" -f $(if ($ok) { 'ok  ' } else { 'FAIL' }), $what); if (-not $ok) { $script:fail++ } }
function Near($v, $want, $by = 0.015) { [math]::Abs($v - $want) -le $by }
function Same($a, $b, $by = 0.01) { (Near $a.x $b.x $by) -and (Near $a.y $b.y $by) -and (Near $a.z $b.z $by) }
$done = [bool](Select-String -Path $log -Pattern '^xrsim: done' -Quiet)
Ok 'the script ran to its end with every reading and no failed step' ($done -and $at.Count -eq 8 -and -not (Select-String -Path $log -Pattern '^xrsim: FAILED' -Quiet))
if ($at.Count -eq 8) {
  $s = $at.start; $d = $at.seated
  Ok "seated, the eyes are 0.72 m over the chair's 0.46 m seat (y $($d.y))" (Near $d.y 1.18 0.02)
  Ok "seated, the eyes are over the middle of the seat, behind where they stood (z $($d.z))" ($d.z - $s.z -gt 0.35 -and $d.z - $s.z -lt 0.6 -and (Near $d.x $s.x))
  Ok 'the left stick moves nobody seated' (Same $at.stuck $d)
  Ok 'A does not jump seated' (Same $at.hopped $d)
  Ok 'standing puts the eyes back within 1 cm' (Same $at.stood $s)
  Ok "a head already low is not raised, and goes over the seat (y $($at.low.y))" ((Near $at.low.y 1.0) -and (Near $at.low.z $d.z 0.03))
  Ok "seated, a stick turn turns and moves nobody (yaw $($d.yaw) to $($at.turned.yaw))" ([math]::Abs($at.turned.yaw - $d.yaw) -gt 10 -and (Same $at.turned $d))
  Ok 'standing after the turn puts the eyes back' (Same $at.risen $s)
  Ok "a jump to a place leaves the person standing there (x $($at.there.x), y $($at.there.y))" ((Near $at.there.x 3) -and (Near $at.there.y $s.y) -and (Near $at.there.z 0))
}
if ($script:fail -gt 0) { Write-Host "$($script:fail) failed"; exit 1 }
Write-Host 'all ok'

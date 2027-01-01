# Covers: pegasus/src/renderactor.cone, pegasus/src/playeractor.cone, pegasus/src/xrsim.cone, pegasuscore/src/walker.cone, pegasuscore/src/simactor.cone, pegasus/tools/drive/room-steps.xrsim, pegasus/tools/fixtures/room-steps.ddd, pegasus/src/frametimes.cone, tools/frametimes.py
# Real steps move the person, with no headset (PEGASUS_XR_SIM, `realstep`): the eye drawn goes through Render, Player and Sim.
# The main run also says where its pictures' time went (PEGASUS_FRAME_TIMES, W771), and those lines are checked.
# Usage: pwsh -NoProfile -File tools\room-steps-test.ps1 [-Mutants]   (exit 0 = ok)
# -Mutants adds two runs that must FAIL: room-not-sent (the steps are drawn and never asked of the body, so the eyes pass the wall) and
# room-not-walked (the body refuses them all). A merge does not run them: whoever changes this test runs it once with -Mutants.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\roomsteps'
New-Item -ItemType Directory -Force $out | Out-Null
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'person.txt'
$script:fail = 0

# Runs the script once and gives the readings by name (x, y, z, yaw)
function Read-Run($tag, $mutant) {
  $log = Join-Path $out "$tag.log"
  $env:PEGASUS_XR_SIM = Join-Path $here 'drive\room-steps.xrsim'
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\room-steps.ddd') -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_XR_SIM; Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $at = @{}; $name = ''
  foreach ($line in Get-Content $log) {
    if ($line -match '^xrsim: (\w+)$' -and $Matches[1] -ne 'done') { $name = $Matches[1] }
    elseif ($line -match '^xrsim: at (\S+) (\S+) (\S+) yaw (\S+)') { $at[$name] = @{ x = [double]$Matches[1]; y = [double]$Matches[2]; z = [double]$Matches[3]; yaw = [double]$Matches[4] } }
  }
  @{ at = $at; done = [bool](Select-String -Path $log -Pattern '^xrsim: done' -Quiet) }
}

# Gives the checks that fail, as texts; each is printed when $say
function Test-Run($r, $say) {
  $bad = @()
  $a = $r.at
  function Ok($what, $ok) { if ($say) { Write-Host ("{0} {1}" -f $(if ($ok) { 'ok  ' } else { 'FAIL' }), $what) }; if (-not $ok) { $script:bad += $what } }
  $script:bad = @()
  Ok 'the script ran to its end with every reading' ($r.done -and $a.Count -eq 11)
  if ($a.Count -ne 11) { return $script:bad }
  function Near($v, $want) { [math]::Abs($v - $want) -le 0.015 }
  $s = $a.start
  Ok "2 m of real steps move the eye 2 m (z $($s.z) to $($a.open.z))" ((Near ($a.open.z - $s.z) -2.0) -and (Near $a.open.x $s.x))
  Ok "the eye stops short of the wall at z -3.5 (z $($a.wall.z))" ($a.wall.z -gt -3.5 -and $a.wall.z -lt -2.9)
  Ok "stepping 10 cm back moves the eye 10 cm at once (z $($a.back.z))" (Near ($a.back.z - $a.wall.z) 0.10)
  Ok "walking back out follows step for step (z $($a.clear.z))" (Near ($a.clear.z - $a.back.z) 1.50)
  Ok "over the table the eye goes in and stops (x $($a.table.x), the table from 2.0)" ($a.table.x -gt 2.0 -and $a.table.x -lt 2.45)
  Ok "1 m back off the table moves the eye 1 m (x $($a.off.x))" (Near ($a.off.x - $a.table.x) -1.0)
  Ok "the stick moves the same person on (z $($a.off.z) to $($a.stick.z))" ($a.stick.z -lt $a.off.z - 0.5 -and (Near $a.stick.x $a.off.x))
  Ok "a real step after the stick starts where the stick left (z $($a.mixed.z))" ((Near ($a.mixed.z - $a.stick.z) 0.50) -and (Near $a.mixed.x $a.stick.x))
  Ok "a stick turn moves nobody (yaw $($a.mixed.yaw) to $($a.turned.yaw))" ([math]::Abs($a.turned.yaw - $a.mixed.yaw) -gt 10 -and (Near $a.turned.x $a.mixed.x) -and (Near $a.turned.z $a.mixed.z))
  Ok "a real step after the turn is the room's own (x $($a.after.x))" ((Near ($a.after.x - $a.turned.x) -0.30) -and (Near $a.after.z $a.turned.z))
  $script:bad
}

# W771: the main run's times lines: each stage's figure in the longest picture adds up to that picture (so none was left
# open or never begun at some place the picture spends its time), and tools\frametimes.py reads them
function Test-Times {
  $log = Join-Path $out 'run.log'
  $bad = @()
  function Check($what, $ok) { Write-Host ("{0} {1}" -f $(if ($ok) { 'ok  ' } else { 'FAIL' }), $what); if (-not $ok) { $script:timesBad += $what } }
  $script:timesBad = @()
  $lines = @(Select-String -Path $log -Pattern 'frame \d+: times over' | ForEach-Object { $_.Line })
  Check "a times line is printed ($($lines.Count))" ($lines.Count -ge 1)
  foreach ($line in $lines) {
    if ($line -notmatch 'picture [\d.]+/([\d.]+); .*; cpu: (.*?); card: ') { Check "a times line reads: $line" $false; continue }
    $longest = [double]$Matches[1]
    $figures = @($Matches[2] -split ', ' | ForEach-Object { [double]($_ -replace '^.*/', '') })
    $sum = ($figures | Measure-Object -Sum).Sum
    Check "the longest picture's stages add up to it ($sum of $longest ms)" ([math]::Abs($sum - $longest) -le 0.1 * $figures.Count)
  }
  $said = (python (Join-Path $pg '..\tools\frametimes.py') $log) -join "`n"
  Check 'tools\frametimes.py reads the log and names card wait' ($LASTEXITCODE -eq 0 -and $said -match 'card wait')
  $script:timesBad
}

$env:PEGASUS_FRAME_TIMES = '1'
$r = Read-Run 'run' ''
Remove-Item Env:PEGASUS_FRAME_TIMES
$bad = @(Test-Run $r $true) + @(Test-Times)
$script:fail = $bad.Count
if ($Mutants) {
  foreach ($m in 'room-not-sent', 'room-not-walked') {
    $mr = Read-Run "mutant-$m" $m
    $mb = @(Test-Run $mr $false)
    if ($mr.done -and $mb.Count -gt 0) { Write-Host "ok   mutant $m fails: $($mb -join '; ')" }
    else { Write-Host "FAIL mutant $m was not caught"; $script:fail++ }
  }
}
if ($script:fail -gt 0) { Write-Host "$($script:fail) failed"; exit 1 }
Write-Host 'all ok'

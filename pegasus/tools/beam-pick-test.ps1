# Covers: pegasus/src/beampick.cone, pegasus/src/xrhands.cone, pegasus/src/renderactor.cone, pegasus/src/playeractor.cone, pegasus/src/xrsim.cone, pegasuscore/src/simactor.cone, pegasuscore/src/simhold.cone, pegasus/tools/fixtures/beam-cases.ddd, pegasus/tools/fixtures/beam-room.ddd, pegasus/tools/fixtures/beam-reach.ddd
# W773: the beam, the press, the grab and the click land on what is seen. Run from anywhere:
#   pwsh -NoProfile -File pegasus\tools\beam-pick-test.ps1
# Three worlds (tools\fixtures\beam-*.ddd), each run twice in a window: by a scripted headset (PEGASUS_XR_SIM), reading the
# beam's lines ("xrsim line:") and Sim's press lines, and by a scripted mouse (--drive). A press line says which part it
# found, how far off, and the ray it came along, which is how each is matched to its case. No timings.
# The mouse's clicks need the window's strip height, which depends on the display's scale: a first click on nearby ground is
# read back and the rest are worked out from its ray.
param([switch]$Keep)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$tmp = Join-Path $env:TEMP "beam-pick-test-$PID"
New-Item -ItemType Directory -Force (Join-Path $tmp 'textures') | Out-Null
Copy-Item (Join-Path $here 'fixtures\beam-*.ddd') $tmp
Copy-Item (Join-Path $pg 'worlds\mannequin.ddd') $tmp     # (`import "mannequin"` reads the file beside the world)
Copy-Item (Join-Path $pg 'worlds\textures\leaf.png') (Join-Path $tmp 'textures')
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "PASS $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

$eye = @(0.0, 1.6, 0.0)      # the start's eye (the mouse's ray leaves it)
$hand = @(0.0, 1.3, 0.0)     # the scripted right hand (the headset's ray leaves it)
$tanHalf = 0.5773503         # the camera's half field up and down (60 degrees)
function Unit($from, $to) {
  $d = @(($to[0] - $from[0]), ($to[1] - $from[1]), ($to[2] - $from[2]))
  $n = [Math]::Sqrt($d[0] * $d[0] + $d[1] * $d[1] + $d[2] * $d[2])
  @(($d[0] / $n), ($d[1] / $n), ($d[2] / $n))
}
# The distance from `from` to where the ray toward `to` meets the plane z = `z`
function ToPlane($from, $to, $z) {
  $d = Unit $from $to
  ($z - $from[2]) / $d[2]
}
function Dist($from, $to) { [Math]::Sqrt([Math]::Pow($to[0] - $from[0], 2) + [Math]::Pow($to[1] - $from[1], 2) + [Math]::Pow($to[2] - $from[2], 2)) }
function Cm($p) { "$([Math]::Round($p[0] * 100)) $([Math]::Round($p[1] * 100)) $([Math]::Round($p[2] * 100))" }

# Every press line of an xr log: its ray, and what it picked ("" for nothing)
function Presses($log) {
  if (-not (Test-Path $log)) { return @() }
  $out = @()
  foreach ($l in (Get-Content $log)) {
    if ($l -match 'sim: step \d+ press from \([^)]*\) along \(([-\d.]+), ([-\d.]+), ([-\d.]+)\) picks (.*)$') {
      $a = @([double]$Matches[1], [double]$Matches[2], [double]$Matches[3])
      $what = $Matches[4]
      $name = ''; $at = 0.0
      if ($what -match '^part \d+ \(([^)]*)\) at ([-\d.]+) m') { $name = $Matches[1] -replace '^[^.]*\.', ''; $at = [double]$Matches[2] }     # (without the world's name)
      $out += [pscustomobject]@{ Along = $a; Name = $name; At = $at }
    }
  }
  $out
}
# The presses whose ray goes from `from` toward `to`
function Toward($presses, $from, $to) {
  $d = Unit $from $to
  @($presses | Where-Object { [Math]::Abs($_.Along[0] - $d[0]) + [Math]::Abs($_.Along[1] - $d[1]) + [Math]::Abs($_.Along[2] - $d[2]) -lt 0.006 })
}
# The case's last beam line
function Beam($lines, $case) {
  $i = [Array]::IndexOf($lines, "xrsim: case $case")
  if ($i -lt 0) { return '' }
  $last = ''
  # (the line is printed only when it changes, so the one in force is the last before the next case)
  for ($j = 0; $j -lt $lines.Length; $j++) {
    if ($j -gt $i -and $lines[$j].StartsWith('xrsim: case ')) { break }
    if ($lines[$j].StartsWith('xrsim line: ')) { $last = $lines[$j] }
  }
  $last
}
function BeamAt($line) { if ($line -match '^xrsim line: ([\d.]+) m') { [double]$Matches[1] } else { -1.0 } }

function Run($name, $world, $extra, $envs) {
  $log = Join-Path $tmp "$name.log"
  $xr = Join-Path $tmp "$name.xr.log"
  Remove-Item $log, $xr -ErrorAction SilentlyContinue
  $env:PEGASUS_XR_LOG = $xr
  foreach ($k in $envs.Keys) { Set-Item "Env:$k" $envs[$k] }
  $p = Start-Process -NoNewWindow -PassThru $exe -ArgumentList (@('--no-audio', '--world', (Join-Path $tmp $world)) + $extra) -WorkingDirectory $pg `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  foreach ($k in $envs.Keys) { Remove-Item "Env:$k" }
  Remove-Item Env:PEGASUS_XR_LOG
  @{ p = $p; log = $log; xr = $xr }
}
function Finish($r) {
  if (-not $r.p.WaitForExit(120000)) { Stop-Process -Id $r.p.Id -Force; Write-Host "TIMEOUT $($r.log)" }
  $r.p.WaitForExit()
  $r.out = @(if (Test-Path $r.log) { Get-Content $r.log } else { @() })
  $r.presses = @(Presses $r.xr)
  $r.ok = ($r.p.ExitCode -eq 0)
  Check "$(Split-Path -Leaf $r.log): the run ended by itself, with no Vulkan validation error" ($r.ok -and -not (Select-String -Path "$($r.log).err" -Pattern 'Vulkan error' -Quiet))
}
function Xr($name, $world, $steps) {
  $sc = Join-Path $tmp "$name.xrsim"
  Set-Content $sc $steps
  $r = Run $name $world @() @{ PEGASUS_XR_SIM = $sc }
  Finish $r
  Check "$name`: the script ran to its end" ((@($r.out -match '^xrsim: done').Count -ge 1) -and (@($r.out -match 'xrsim: FAIL').Count -eq 0))
  $r
}
# One aim, and one pull a step after it (the press takes the answer to the ray of a frame or two before)
function AimPull($case, $to) { "say case $case", "aim at $(Cm $to)", 'wait 1200', 'pull', 'wait 500' }

# A mouse run: a calibration click on the ground first (its ray gives the window's strip height), then the targets as pixels
function Mouse($name, $world, $envs, $clicks) {
  $sc = Join-Path $tmp "$name.drive"
  $more = Join-Path $tmp "$name.more"
  Remove-Item $more -ErrorAction SilentlyContinue
  Set-Content $sc @('wait-log sim: world', 'wait 4000', 'click 1000 600', 'wait 1500', "more $more")
  $r = Run $name $world @('--drive', $sc, '--drive-log', (Join-Path $tmp "$name.log")) $envs
  $end = (Get-Date).AddSeconds(60)
  $first = $null
  while (-not $first -and (Get-Date) -lt $end -and -not $r.p.HasExited) {
    Start-Sleep -Milliseconds 300
    $first = @(Presses $r.xr)[0]
  }
  $lines = @()
  if ($first) {
    $ax = $first.Along[0] / (-$first.Along[2])
    $hpx = (2 * 1000 - 1280) * $tanHalf / $ax
    $top = 720 - $hpx
    foreach ($c in $clicks) {
      if ($c -is [string]) { $lines += $c; continue }
      $drag = $c -is [hashtable]      # @{ drag = point }: the button held on it, moved 80 pixels to the right and let go
      $to = if ($drag) { $c.drag } else { $c }
      $tx = ($to[0] - $eye[0]) / ($eye[2] - $to[2]); $ty = ($to[1] - $eye[1]) / ($eye[2] - $to[2])
      $px = [Math]::Round(($tx * $hpx / $tanHalf + 1280) / 2)
      $py = [Math]::Round($top + (1 - $ty / $tanHalf) / 2 * $hpx)
      if ($drag) { $lines += "down $px $py", 'wait 1500', "move $($px + 80) $py", 'wait 800', "up $($px + 80) $py" }
      else { $lines += "click $px $py" }
    }
  }
  Set-Content $more ($lines + 'wait 3000')
  Finish $r
  Check "$name`: the calibration click landed, and the script ran to its end" (($null -ne $first) -and (@($r.out -match '^drive: done').Count -ge 1))
  $r.presses = @($r.presses | Select-Object -Skip 1)
  $r
}

# ---- the cases world ----
$cases = [ordered]@{
  doorway  = @{ to = @(-6.9, 0.92, -10.9); part = 'behindDoor'; plane = -10.9 }
  leafhole = @{ to = @(-0.82, 1.5, -4.995); part = 'behindLeaf'; plane = -6.9 }
  leaf     = @{ to = @(-1.37, 1.5, -4.995); part = 'leafCard'; plane = -4.995 }
  glass    = @{ to = @(0.55, 1.3, -4.99); part = 'pane'; plane = -4.99 }
  water    = @{ to = @(3.3, 0.41, -4.6); part = 'poolWater' }     # (clear of the walking figure in front of the pool)
  body     = @{ to = @(1.7, 1.25, -2.95); part = 'stander.figure'; slack = 0.3 }
  beside   = @{ to = @(2.2, 1.4, -3.0); part = 'behindStander'; plane = -7.0 }
  # (1 km off, the pick's distance is good to some metres: its depth is read from a buffer with a near plane 2 cm off)
  far      = @{ to = @(300.0, 200.0, -999.0); part = 'farWall'; slack = 8.0 }
}
$walker = @(-1.5, 4.4, -7.0)
# the beam's distance (or the press's) the case must have
function Want($c, $from) { if ($c.plane) { ToPlane $from $c.to $c.plane } else { Dist $from $c.to } }
function Near($got, $want, $slack) { [Math]::Abs($got - $want) -le $slack }

$steps = @('wait 5000')
foreach ($k in $cases.Keys) { $steps += AimPull $k $cases[$k].to }
$steps += 'say case walker', "aim at $(Cm $walker)", 'wait 500'
foreach ($i in 1..24) { $steps += 'pull', 'wait 300' }
# the left hand's own ray: on the doorway while the right is on the pane. (Its first pull only makes it the pointing hand.)
$steps += 'say case left', "aim at $(Cm $cases.glass.to)", "leftaim at $(Cm $cases.doorway.to)", 'wait 1500', 'pull left', 'wait 800', 'pull left', 'wait 800'
$h = Xr 'cases-xr' 'beam-cases.ddd' $steps
foreach ($k in $cases.Keys) {
  $c = $cases[$k]
  $want = Want $c $hand
  $slack = if ($c.slack) { $c.slack } else { 0.06 }
  $line = Beam $h.out $k
  Check "headset $k`: the beam ends $([Math]::Round($want, 2)) m off, on a part, with a dot ($line)" ((Near (BeamAt $line) $want $slack) -and ($line -match 'part \d+, dot$'))
  $p = @(Toward $h.presses $hand $c.to)
  Check "headset $k`: the press names $($c.part) ($(($p | ForEach-Object { "$($_.Name) at $($_.At)" }) -join '; '))" ($p.Count -ge 1 -and $p[0].Name -like "$($c.part)*" -and (Near $p[0].At $want $slack))
}
$w = @(Toward $h.presses $hand $walker)
Check "headset walker: the moving body is pressed as it passes, and the wall behind it otherwise ($(($w.Name | Group-Object | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '))" `
  (@($w | Where-Object { $_.Name -like 'ring.turn.figure*' }).Count -ge 1 -and @($w | Where-Object { $_.Name -eq 'behindRing' }).Count -ge 1)
$left = @(Toward $h.presses $hand $cases.doorway.to)
Check "headset left hand: its pull presses what its own beam shows, through the doorway ($(($left | Select-Object -Last 1).Name))" (($left | Select-Object -Last 1).Name -eq 'behindDoor')

$clicks = @()
foreach ($k in $cases.Keys) { $clicks += , $cases[$k].to; $clicks += 'wait 500' }
foreach ($i in 1..24) { $clicks += , $walker; $clicks += 'wait 100' }
$m = Mouse 'cases-mouse' 'beam-cases.ddd' @{} $clicks
foreach ($k in $cases.Keys) {
  $c = $cases[$k]
  $slack = if ($c.slack) { $c.slack } else { 0.06 }
  $want = Want $c $eye
  $p = @(Toward $m.presses $eye $c.to)
  Check "mouse $k`: the click names $($c.part) $([Math]::Round($want, 2)) m off ($(($p | ForEach-Object { "$($_.Name) at $($_.At)" }) -join '; '))" ($p.Count -ge 1 -and $p[0].Name -like "$($c.part)*" -and (Near $p[0].At $want ($slack + 0.05)))
}
$w = @(Toward $m.presses $eye $walker)
Check "mouse walker: the moving body is clicked as it passes, and the wall behind it otherwise ($(($w.Name | Group-Object | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '))" `
  (@($w | Where-Object { $_.Name -like 'ring.turn.figure*' }).Count -ge 1 -and @($w | Where-Object { $_.Name -eq 'behindRing' }).Count -ge 1)

# ---- the room: one mesh, with the hand inside it ----
$room = [ordered]@{
  wall  = @{ to = @(-2.0, 1.5, -3.8); part = 'shell' }
  chest = @{ to = @(2.0, 0.6, -2.75); part = 'chest' }
}
$steps = @('wait 5000')
foreach ($k in $room.Keys) { $steps += AimPull $k $room[$k].to }
$h = Xr 'room-xr' 'beam-room.ddd' $steps
$m = Mouse 'room-mouse' 'beam-room.ddd' @{} @($room.wall.to, 'wait 500', $room.chest.to, 'wait 500')
foreach ($k in $room.Keys) {
  $c = $room[$k]
  $want = Dist $hand $c.to
  $line = Beam $h.out $k
  Check "headset room $k`: the beam ends $([Math]::Round($want, 2)) m off ($line)" ((Near (BeamAt $line) $want 0.06) -and ($line -match 'part \d+, dot$'))
  $p = @(Toward $h.presses $hand $c.to)
  Check "headset room $k`: the press names $($c.part)" ($p.Count -eq 1 -and $p[0].Name -eq $c.part)
  $p = @(Toward $m.presses $eye $c.to)
  Check "mouse room $k`: the click names $($c.part)" ($p.Count -eq 1 -and $p[0].Name -eq $c.part)
}

# ---- reach, the sky through a doorway, the grab, and two clicks before an answer ----
$far20 = @(-3.0, 1.5, -14.9); $any = @(0.0, 1.5, -14.9); $near2 = @(1.2, 1.5, -2.9); $sky = @(-5.0, 1.9, -6.0); $grab = @(5.2, 1.0, -6.3)
$steps = @('wait 5000') + (AimPull 'far20' $far20) + (AimPull 'any' $any) + (AimPull 'near2' $near2) + (AimPull 'sky' $sky) +
  @('say case grab', "aim at $(Cm $grab)", 'wait 1200', 'say case held', 'grip down', 'wait 800', 'grip up', 'wait 500')
$h = Xr 'reach-xr' 'beam-reach.ddd' $steps
$line = Beam $h.out 'far20'
Check "headset reach: 20 m, 15 m off: a dot ($line)" ((Near (BeamAt $line) (ToPlane $hand $far20 -14.9) 0.06) -and $line.EndsWith(', dot'))
$p = @(Toward $h.presses $hand $far20)
Check 'headset reach: 20 m, 15 m off: pressed' ($p.Count -eq 1 -and $p[0].Name -eq 'useFar20')
$line = Beam $h.out 'any'
Check "headset reach: no usableWithin, 15 m off: no dot ($line)" ((Near (BeamAt $line) (ToPlane $hand $any -14.9) 0.06) -and $line.EndsWith(', no dot'))
$p = @(Toward $h.presses $hand $any)
Check 'headset reach: no usableWithin, 15 m off: the press reaches nothing' ($p.Count -eq 1 -and $p[0].Name -eq '')
$line = Beam $h.out 'near2'
Check "headset reach: 2 m, 3 m off: no dot ($line)" ((Near (BeamAt $line) (ToPlane $hand $near2 -2.9) 0.06) -and $line.EndsWith(', no dot'))
$p = @(Toward $h.presses $hand $near2)
Check 'headset reach: 2 m, 3 m off: the press reaches nothing' ($p.Count -eq 1 -and $p[0].Name -eq '')
$line = Beam $h.out 'sky'
Check "headset sky through a doorway: the beam runs to the far plane ($line)" ($line -eq 'xrsim line: 4000.00 m, no part, no dot')
Check 'headset sky through a doorway: the pull presses nothing (no press is sent)' (@(Toward $h.presses $hand $sky).Count -eq 0)
$line = Beam $h.out 'grab'
Check "headset grab through a doorway: the beam is on the box behind, with a dot ($line)" ((Near (BeamAt $line) (Dist $hand $grab) 0.35) -and $line.EndsWith(', dot'))
Check "headset grab through a doorway: the grip takes that box ($(($h.out -match '^sim: holds ') -join '; '))" (@($h.out -match '^sim: holds beamReach\.grabBox').Count -eq 1 -and @($h.out -match '^sim: holds ').Count -eq 1)

# (late: the answers are read once a second or so, so both clicks are made before the first is answered)
$m = Mouse 'reach-mouse' 'beam-reach.ddd' @{ PEGASUS_BEAM_PICK = 'late' } @('wait 2500', $far20, $any, 'wait 3000', $near2, 'wait 2500', $sky, 'wait 2500')
$order = @($m.presses | Where-Object { $_.Name -ne '' } | ForEach-Object { $_.Name })
$a = @(Toward $m.presses $eye $far20); $b = @(Toward $m.presses $eye $any)
Check "mouse: two clicks before an answer each press their own part, in order ($($order -join ', '))" ($a.Count -eq 1 -and $a[0].Name -eq 'useFar20' -and $b.Count -eq 1 -and $b[0].Name -eq 'useAny' -and $order[0] -eq 'useFar20' -and $order[1] -eq 'useAny')
Check 'mouse reach: a part with no usableWithin is clicked 15 m off' ($b.Count -eq 1 -and $b[0].Name -eq 'useAny')
$p = @(Toward $m.presses $eye $near2)
Check 'mouse reach: 2 m, 3 m off: the click reaches nothing' ($p.Count -eq 1 -and $p[0].Name -eq '')
Check 'mouse sky through a doorway: the click presses nothing' (@(Toward $m.presses $eye $sky).Count -eq 0)

# The mouse's take, in Build (turned on from the menu, whose places are those at scale 1): the button held on the box seen
# through the doorway drags that box and writes it into the world's file (the test's own copy, so this run is the last)
$build = @('key esc', 'wait-log shell: menu open', 'wait 400', 'click 428 130', 'wait-log browser: menu You', 'wait 400', 'click 392 222',
  'wait-log shell: menu shut', 'wait 800')
$m = Mouse 'reach-take' 'beam-reach.ddd' @{ PEGASUS_UI_SCALE = '1.0' } ($build + @(@{ drag = $grab }, 'wait 1500'))
$moved = @($m.out -match '^sim: edit: .* moved to .* and written')
Check "mouse take through a doorway: the drag moves the box seen, not the wall round it ($($moved -join '; '))" ($moved.Count -eq 1 -and $moved[0] -match 'grabBox')

if (-not $Keep -and $fail -eq 0) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "logs: $tmp" }
if ($fail -eq 0) { Write-Host 'beam-pick-test: all passed'; exit 0 } else { Write-Host "beam-pick-test: $fail FAILED"; exit 1 }

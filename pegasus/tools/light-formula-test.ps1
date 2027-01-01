# Covers: pegasuscore/src/simactor.cone, pegasuscore/src/simslots.cone, pegasus/tools/fixtures/light-formula.ddd
# W671: a lamp's strength written as a formula (fixtures\light-formula.ddd). One run of the scripted walk, two refusals,
# then a server with a walking visitor and one that stands still: a lamp following `by: visitors` shows the same on both,
# one following `by: me` differs. Then `approach` of a strength (W676), in worlds the script writes: the same values as the
# long way, a target turned back never below 0, and `by: me` and `by: visitors` with a second server. Headless. Build first (pegasus\build.ps1 and pegasusserver\build.ps1).
#   pwsh tools\light-formula-test.ps1
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
foreach ($e in $exe, $srvExe) { if (-not (Test-Path -LiteralPath $e -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($e)) (build it)"; exit 1 } }

$world = [IO.Path]::GetFullPath((Join-Path $here 'fixtures\light-formula.ddd'))
$tmp = Join-Path $env:TEMP "light-formula-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Start-P($exeFile, $tag, $argv) {
  $so = Join-Path $tmp "$tag.out"
  $p = Start-Process $exeFile -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "$tag.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Invoke-World($tag, $file) {
  $r = Start-P $exe $tag @('--world', "`"$file`"", '--steps', '300', '--no-audio')
  if (-not $r.proc.WaitForExit(120000)) { Stop-Process -Id $r.proc.Id -Force }
  $r
}
# The values one lamp was set to, in order, as one machine's output says them
function Get-Lamp($out, $name) {
  @(Select-String -Path $out -Pattern "sim: lamp: step \d+, lightFormula\.$([regex]::Escape($name)) at (\S+)" |
    ForEach-Object { [double]$_.Matches[0].Groups[1].Value })
}
function Get-LampSteps($out, $name) {
  $at = @{}
  Select-String -Path $out -Pattern "sim: lamp: step (\d+), lightFormula\.$([regex]::Escape($name)) at (\S+)" |
    ForEach-Object { $at[[int]$_.Matches[0].Groups[1].Value] = [double]$_.Matches[0].Groups[2].Value }
  $at
}
function Test-Lamp($out, $name, [double[]]$want) {
  $got = Get-Lamp $out $name
  Check "$name goes $($want -join ', ') (it went $($got -join ', '))" (($got -join ',') -eq ($want -join ','))
}

try {
  # one machine, the whole walk: into the porch and out of it again
  $run = Invoke-World 'walk' $world
  Check 'the walk ran and ended' ($run.proc.ExitCode -eq 0)
  Check 'the world has no problems' ([bool](Select-String -Path $run.out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  Test-Lamp $run.out 'lamps.bool' @(100, 0)        # a calc of a bool; it starts at 0 and comes on
  Test-Lamp $run.out 'lamps.shared' @(40, 0)       # occupied(..., by: visitors) on a spot light
  Test-Lamp $run.out 'lamps.mine' @(50, 0)         # by: me
  Test-Lamp $run.out 'shade.tinted' @(40, 0)       # inside a tint of 0.5: the two multiply
  Test-Lamp $run.out 'shade.mineTinted' @(30, 0)   # by: me inside the tint
  Test-Lamp $run.out 'held.bulb' @(70, 0)          # a template's lantern given a condition
  Test-Lamp $run.out 'lamps.neg' @(3, 0, 3)        # -5 counts as 0
  Test-Lamp $run.out 'sun' @(5000, 20000, 5000)    # lux with no skyDome
  $dim = Get-Lamp $run.out 'lamps.dim'
  Check "dim glides: it starts at 20, passes through values between, reaches 100 and ends at 20" ($dim.Count -gt 1 -and $dim[0] -eq 20 -and $dim[-1] -eq 20 -and
    ($dim | Measure-Object -Maximum).Maximum -eq 100 -and @($dim | Where-Object { $_ -gt 30 -and $_ -lt 90 }).Count -gt 6)
  Check 'Render leaves a lamp at 0 out' ([bool](Select-String -Path $run.out -Pattern 'render: light: .* 2 lamps \(first 20\.000 cd\)' -Quiet))

  # a value a formula works out is printed only when PEGASUS_TRACE_VALUES is set, as testenv.ps1 sets it for the run above
  $env:PEGASUS_TRACE_VALUES = $null
  $quiet = Invoke-World 'quiet' $world
  $env:PEGASUS_TRACE_VALUES = '1'
  $traced = @(Select-String -Path $run.out -Pattern '^sim: step \d+, .* is now ').Count
  $told = @(Select-String -Path $quiet.out -Pattern '^sim: step \d+, .* is now ', '^sim: lamp:')
  Check "with PEGASUS_TRACE_VALUES unset no derive or lamp line is printed ($($told.Count) such lines; $traced is now lines with it set)" ($traced -gt 0 -and $told.Count -eq 0)
  Check 'that run ran and ended with pegasus: ok' ($quiet.proc.ExitCode -eq 0 -and [bool](Select-String -Path $quiet.out -Pattern '^pegasus: ok' -Quiet))

  # W676: `approach` of a light's strength gives what the long way gives, step by step
  $fade = Join-Path $tmp 'fade.ddd'
  # the target of `back` turns round at several points of the way up and of the way down (seconds, then the new target)
  $turns = @(0.5, 100), @(0.55, 0), @(0.6, 100), @(0.75, 0), @(0.9, 100), @(1.6, 0), @(1.65, 100), @(1.8, 0), @(1.95, 100),
    @(2.05, 0), @(3.0, 100), @(3.3, 0), @(3.35, 100), @(3.4, 0)
  $target = '0 candela'
  foreach ($t in $turns) { $target = "if now(world) > $($t[0]) { $($t[1]) candela } else { $target }" }
  Set-Content -LiteralPath $fade -Value @"
world lightFormula {
  material stone: matte(srgb(150, 140, 130));
  zone porch: sphere(radius: 1.6 m), at: (-1.2, 1, 3.6);
  part lamps: box(width: 0.1, height: 0.1, depth: 0.1), material: stone, at: (-1.2, 0.5, 3.6) {
    calc level: number = approach(if occupied(porch, by: visitors) { 1 } else { 0.2 });
    light long: pointLight(intensity: level * 100 candela, reach: 8 m), at: (0, 1, 0);
    light short: pointLight(intensity: approach(if occupied(porch, by: visitors) { 100 candela } else { 20 candela }), reach: 8 m), at: (0, 1.2, 0);
    light mine: pointLight(intensity: approach(if occupied(porch, by: me) { 50 candela } else { 0 candela }), reach: 8 m), at: (0, 1.6, 0);
    light shared: pointLight(intensity: approach(if occupied(porch, by: visitors) { 40 candela } else { 0 candela }), reach: 8 m), at: (0, 1.8, 0);
    light back: pointLight(intensity: approach($target), reach: 8 m), at: (0, 2, 0);
  }
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
"@
  $r = Invoke-World 'fade' $fade
  Check 'the fading world has no problems' ([bool](Select-String -Path $r.out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  # with no skyDome only one sunLight lights a world, so the short way and the long way each have a world
  $suns = @{
    short = @('', 'approach(if occupied(porch, by: visitors) { 20000 lux } else { 4000 lux })')
    long = @('calc level: number = approach(if occupied(porch, by: visitors) { 1 } else { 0.2 });', 'level * 20000 lux')
  }
  $sunRuns = @{}
  foreach ($way in 'short', 'long') {
    $sunFile = Join-Path $tmp "sun-$way.ddd"
    Set-Content -LiteralPath $sunFile -Value @"
world lightFormula {
  zone porch: sphere(radius: 1.6 m), at: (-1.2, 1, 3.6);
  $($suns[$way][0])
  light sun: sunLight(direction: (-0.4, 0.8, 0.45), lux: $($suns[$way][1]));
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
"@
    $sunRuns[$way] = (Invoke-World "sun-$way" $sunFile).out
  }
  $a = Get-LampSteps $r.out 'lamps.short'; $b = Get-LampSteps $r.out 'lamps.long'
  $va = 0.0; $vb = 0.0; $off = 0
  foreach ($step in 0..300) {
    if ($a.ContainsKey($step)) { $va = $a[$step] }
    if ($b.ContainsKey($step)) { $vb = $b[$step] }
    if ([Math]::Abs($va - $vb) -gt 0.01) { $off++ }
  }
  Check "the lamp in intensity: is the long way step by step ($($a.Count) steps set, $off differ)" ($a.Count -gt 20 -and $off -eq 0)
  # two runs: the walk may reach the porch a step apart, so what is compared is each value set, in order
  $a = @(Get-Lamp $sunRuns.short 'sun'); $b = @(Get-Lamp $sunRuns.long 'sun')
  $off = [Math]::Abs($a.Count - $b.Count)
  for ($i = 0; $i -lt [Math]::Min($a.Count, $b.Count); $i++) { if ([Math]::Abs($a[$i] - $b[$i]) -gt 0.01) { $off++ } }
  Check "the sun in lux: is the long way value by value ($($a.Count) and $($b.Count) values, $off differ)" ($a.Count -gt 20 -and $off -eq 0)
  $back = @(Get-Lamp $r.out 'lamps.back')
  $jump = 0.0; $turned = 0; $was = 0
  for ($i = 1; $i -lt $back.Count; $i++) {
    $d = $back[$i] - $back[$i - 1]
    $jump = [Math]::Max($jump, [Math]::Abs($d))
    if ($d -ne 0) { if ($was -and [Math]::Sign($d) -ne $was) { $turned++ }; $was = [Math]::Sign($d) }
  }
  $low = ($back | Measure-Object -Minimum).Minimum; $high = ($back | Measure-Object -Maximum).Maximum
  # a critically damped spring over 100 candela at 60 steps a second moves at most 6.8 a step
  Check "turned back on the way: $turned turns, between $low and $high, biggest step $jump, ends at $($back[-1])" ($turned -ge 8 -and $low -ge 0 -and $high -le 100 -and $jump -le 7 -and $back[-1] -eq 0)

  # a sun that asks for shadows casts them while it shines, and none at 0
  foreach ($lux in 100, 0) {
    $sunFile = Join-Path $tmp "sun$lux.ddd"
    Set-Content -LiteralPath $sunFile -Value @"
world s {
  zone porch: sphere(radius: 1.6 m), at: (50, 1, 1);
  light sun: sunLight(direction: (-0.4, 0.8, 0.45), lux: if occupied(porch, by: visitors) { 20000 lux } else { $lux lux }, castsShadow: true);
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
"@
    $r = Invoke-World "sun$lux" $sunFile
    $want = if ($lux) { 'true' } else { 'false' }
    Check "a sun at $lux lux: shadows $want" ([bool](Select-String -Path $r.out -Pattern "render: light: sun true lux $lux\.000 shadows $want" -Quiet))
  }

  # what is still refused
  $reach = Join-Path $tmp 'reach.ddd'
  Set-Content -LiteralPath $reach -Value @'
world r {
  zone porch: sphere(radius: 1.6 m), at: (-1.2, 1, 3.6);
  material stone: matte(srgb(150, 140, 130));
  part lamps: box(width: 0.1, height: 0.1, depth: 0.1), material: stone, at: (-1.2, 0.5, 3.6) {
    calc evening: bool = occupied(porch, by: visitors);
    light lit: pointLight(intensity: if evening { 10 candela } else { 0 candela }, reach: 8 m), at: (0, 1, 0);
    light far: pointLight(intensity: 10 candela, reach: if evening { 8 m } else { 2 m }), at: (0, 1.2, 0);
  }
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
'@
  $r = Invoke-World 'reach' $reach
  Check 'a formula on reach: is refused by name' ([bool](Select-String -Path $r.out -Pattern "'far' reads 'evening' on its line" -Quiet))
  $dome = Join-Path $tmp 'dome.ddd'
  Set-Content -LiteralPath $dome -Value @'
world d {
  zone porch: sphere(radius: 1.6 m), at: (-1.2, 1, 3.6);
  light sun: sunLight(direction: (-0.4, 0.8, 0.45), lux: if occupied(porch, by: visitors) { 20000 lux } else { 5000 lux });
  part sky: skyDome(sun: sun, aerosol: 0.15, ground: 0.3), at: around(camera, rotation: world);
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
'@
  $r = Invoke-World 'dome' $dome
  Check 'a formula on lux: under a skyDome is told' ([bool](Select-String -Path $r.out -Pattern "a formula on 'lux:' is not built in a world with a skyDome" -Quiet))

  # two visitors: one stands at the arrival, outside the porch, while the other walks into it
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-P $srvExe 'server' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.proc.HasExited -and -not ((Test-Path $server.out) -and (Select-String -Path $server.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  $stand = Start-P $exe 'stand' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '900', '--stand', '--no-audio')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $stand.proc.HasExited -and -not (Select-String -Path $stand.out -Pattern 'sim: lamp:' -Quiet)) { Start-Sleep -Milliseconds 150 }
  $walk = Start-P $exe 'walker' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '300', '--no-audio')
  Check 'the walking visitor ran its 300 steps and ended' ($walk.proc.WaitForExit(120000) -and $walk.proc.ExitCode -eq 0)
  Check 'the standing visitor ran its 900 steps and ended' ($stand.proc.WaitForExit(120000) -and $stand.proc.ExitCode -eq 0)
  foreach ($name in 'lamps.shared', 'shade.tinted', 'held.bulb') {
    $w = Get-Lamp $walk.out $name; $s = Get-Lamp $stand.out $name
    Check "by: visitors, $name is the same on both (walker $($w -join ', '); stander $($s -join ', '))" ($w.Count -ge 2 -and ($w -join ',') -eq ($s -join ','))
  }
  # the tint is the server's own and the strength this visitor's: they still multiply
  Test-Lamp $walk.out 'shade.mineTinted' @(30, 0)
  $w = Get-Lamp $walk.out 'lamps.mine'; $s = Get-Lamp $stand.out 'lamps.mine'
  Check "by: me, mine differs: the walker's comes on ($($w -join ', ')), the stander's never does ($($s -join ', '))" (($w -contains 50) -and -not @($s | Where-Object { $_ -gt 0 }).Count)

  # W676: the same inside `approach`: by: me is each visitor's own, by: visitors everyone's alike
  Stop-Process -Id $server.proc.Id -Force
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-P $srvExe 'server2' @('--port', "$port", '--world', "`"$fade`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.proc.HasExited -and -not ((Test-Path $server.out) -and (Select-String -Path $server.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  $stand = Start-P $exe 'stand2' @('--join', "127.0.0.1:$port", '--world', "`"$fade`"", '--steps', '900', '--stand', '--no-audio')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $stand.proc.HasExited -and -not (Select-String -Path $stand.out -Pattern 'sim: lamp:' -Quiet)) { Start-Sleep -Milliseconds 150 }
  $walk = Start-P $exe 'walker2' @('--join', "127.0.0.1:$port", '--world', "`"$fade`"", '--steps', '300', '--no-audio')
  Check 'fading: the walker ran and ended' ($walk.proc.WaitForExit(120000) -and $walk.proc.ExitCode -eq 0)
  Check 'fading: the stander ran and ended' ($stand.proc.WaitForExit(120000) -and $stand.proc.ExitCode -eq 0)
  $w = Get-Lamp $walk.out 'lamps.mine'; $s = Get-Lamp $stand.out 'lamps.mine'
  Check "by: me in approach: the walker's reaches $(($w | Measure-Object -Maximum).Maximum), the stander's stays at 0 ($($s -join ', '))" (($w | Measure-Object -Maximum).Maximum -eq 50 -and @($w | Where-Object { $_ -gt 5 -and $_ -lt 45 }).Count -gt 4 -and -not @($s | Where-Object { $_ -gt 0 }).Count)
  $w = Get-Lamp $walk.out 'lamps.shared'; $s = Get-Lamp $stand.out 'lamps.shared'
  Check "by: visitors in approach: walker to $(($w | Measure-Object -Maximum).Maximum) ($($w.Count) values), stander to $(($s | Measure-Object -Maximum).Maximum) ($($s.Count) values)" (($w | Measure-Object -Maximum).Maximum -eq 40 -and ($s | Measure-Object -Maximum).Maximum -eq 40 -and $w[-1] -eq $s[-1])
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed) { Write-Output "light-formula-test: FAIL ($failed)"; exit 1 }
Write-Output 'light-formula-test: PASS'
exit 0

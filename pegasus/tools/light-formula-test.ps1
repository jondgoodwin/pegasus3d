# Covers: pegasuscore/src/simactor.cone
# W671: a lamp's strength written as a formula (fixtures\light-formula.ddd). One run of the scripted walk, two refusals,
# then a server with a walking visitor and one that stands still: a lamp following `by: visitors` shows the same on both,
# one following `by: me` differs. Headless. Build first (pegasus\build.ps1 and pegasusserver\build.ps1).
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

  # a sun that asks for shadows casts them while it shines, and none at 0
  foreach ($lux in 100, 0) {
    $sunFile = Join-Path $tmp "sun$lux.ddd"
    Set-Content -LiteralPath $sunFile -Value @"
world s {
  zone porch: sphere(radius: 1.6 m), at: (50, 1, 1);
  light sun: sunLight(direction: (-0.4, 0.8, 0.45), lux: if occupied(porch, by: visitors) { 20000 lux } else { $lux lux }, castsShadow: true);
  folder arrivals { arrival start, at: (0, 0, 5), facing: (0, 0, -1); }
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
  folder arrivals { arrival start, at: (0, 0, 5), facing: (0, 0, -1); }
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
  folder arrivals { arrival start, at: (0, 0, 5), facing: (0, 0, -1); }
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
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed) { Write-Output "light-formula-test: FAIL ($failed)"; exit 1 }
Write-Output 'light-formula-test: PASS'
exit 0

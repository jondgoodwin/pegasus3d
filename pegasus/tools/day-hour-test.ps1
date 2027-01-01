# Covers: conescript/src/understand.cone, conescript/src/lower.cone, partbuild/src/tools.cone, pegasuscore/src/simrules.cone
# W741: a small world with a day of 24 minutes, its sun turned by the hour and its lamp lit by sky.duskHour and sky.dawnHour
# (the design's two lines, word for word). Runs it started at noon, dusk, midnight and dawn (the added time), checks the lamp's
# strength in each and takes a picture of each, and one run that crosses midnight. Headless. Build first (pegasus\build.ps1).
#   pwsh tools\day-hour-test.ps1 [-ShotDir <dir>]     -ShotDir keeps the four pictures there
param([string]$ShotDir = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($exe)) (build it)"; exit 1 }

$tmp = Join-Path $env:TEMP "day-hour-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
if ($ShotDir) { $ShotDir = (New-Item -ItemType Directory -Force $ShotDir).FullName } else { $ShotDir = $tmp }
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }

# The world, its clock started $added on from hour 0
function Invoke-Day($name, $added) {
  $file = Join-Path $tmp "$name.ddd"
  Set-Content -LiteralPath $file -Value @"
world day {
  folder materials { material stone: matte(srgb(150, 140, 130)); }
  let southPole: direction = (0, -0.707, 0.707);
  calc hourNow: number = hour(now(world) + $added, day: 24 min);
  calc rise: number = if hourNow > 12.0 { (hourNow - sky.duskHour) * 4 } else { (sky.dawnHour - hourNow) * 4 };
  calc lampLevel: number = if rise < 0.0 { 0.0 } else if rise > 1.0 { 1.0 } else { rise };
  calc skyTurn: angle = (hourNow - 12) * 15 deg;
  light sun: sunLight(direction: sunDirection(latitude: 45 deg, day: 288, hour: 12.0), castsShadow: true), rotation: rotation(skyTurn, about: southPole);
  part sky: skyDome(sun: sun, aerosol: 0.1, ground: 0.3), at: around(camera, rotation: world);
  part ground: box(width: 30, height: 0.2, depth: 30), material: materials.stone, at: (0, -0.1, 0);
  part post: box(width: 0.2, height: 2, depth: 0.2), material: materials.stone, at: (1, 1, 0) {
    light lamp: pointLight(intensity: lampLevel * 400 candela, temperature: 2400 K, reach: 8 m), at: (-0.5, 0.8, 0.5);
  }
  waypoint start, at: (0, 0, 6), facing: (0, 0.1, -1);
}
"@
  $out = Join-Path $tmp "$name.out"
  $argv = @('--world', "`"$file`"", '--shot', "`"$(Join-Path $ShotDir "$name.png")`"", '--shot-after', '60', '--shot-size', '640x360', '--no-audio')
  $p = Start-Process $exe -ArgumentList $argv -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp "$name.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force }
  Check "${name}: ran and ended" ($p.ExitCode -eq 0)
  Check "${name}: the world has no problems" ([bool](Select-String -Path $out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  Check "${name}: the picture was taken" (Test-Path (Join-Path $ShotDir "$name.png"))
  # the values the lamp was set to, in order (a lamp never set is at 0), left in $lamp: what is written out here is the checks
  $script:lamp = @(Select-String -Path $out -Pattern 'sim: lamp: step (\d+), day\.post\.lamp at (\S+)' | ForEach-Object {
    [pscustomobject]@{ step = [int]$_.Matches[0].Groups[1].Value; value = [double]$_.Matches[0].Groups[2].Value } })
}

try {
  Invoke-Day 'noon' '12 min'; $noon = $lamp
  Check "noon: the lamp is dark ($($noon.value -join ', '))" (-not @($noon | Where-Object { $_.value -gt 0 }).Count)
  # dusk at day 288 is hour 17.475: a minute of the clock is an hour of the day
  Invoke-Day 'dusk' '1056 s'; $dusk = $lamp
  Check "dusk: the lamp is coming up ($($dusk[0].value) to $($dusk[-1].value) candela)" ($dusk.Count -gt 1 -and $dusk[0].value -gt 0 -and $dusk[-1].value -lt 400 -and $dusk[-1].value -gt $dusk[0].value)
  Invoke-Day 'midnight' '0 s'; $night = $lamp
  Check "midnight: the lamp is lit at its full 400 at once ($($night[0].value) at step $($night[0].step))" ($night.Count -ge 1 -and $night[0].value -eq 400 -and $night[0].step -le 1 -and $night[-1].value -eq 400)
  # dawn is hour 6.525
  Invoke-Day 'dawn' '383 s'; $dawn = $lamp
  Check "dawn: the lamp is going down ($($dawn[0].value) to $($dawn[-1].value) candela)" ($dawn.Count -gt 1 -and $dawn[0].value -lt 400 -and $dawn[-1].value -gt 0 -and $dawn[-1].value -lt $dawn[0].value)
  Invoke-Day 'across' '1439 s'; $cross = $lamp
  Check "across midnight: the lamp stays lit ($($cross.Count) values)" ($cross.Count -ge 1 -and -not @($cross | Where-Object { $_.value -ne 400 }).Count)
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed) { Write-Output "day-hour-test: FAIL ($failed)"; exit 1 }
Write-Output 'day-hour-test: PASS'
exit 0

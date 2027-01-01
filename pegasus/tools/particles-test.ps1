# Covers: pegasus/src/particlefx.cone, pegasus/src/renderactor.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/simactor.cone, pegasuscore/src/loaderactor.cone, pegasus/tools/fixtures/particles.ddd, pegasus/tools/fixtures/smoke-moving.ddd, pegasus/tools/fixtures/smoke-star.png, pegasus/tools/fixtures/particle-sheet.ddd, pegasus/tools/fixtures/sheet-colors.png, pegasus/tools/fixtures/flame.png
# W762: the third fixture (fixtures\particle-sheet.ddd; make-sheets.py writes its two pictures): a sheet of frames, its first
# frame at the start of a particle's life and its last at the end; a sheet that does not divide and a picture on trails, told.
# W696: `particles(...)`. Pictures off screen of the fixture (the burner as the brief writes it and a smoky chimney): day,
# night, in fog, and the chimney already smoking at the first step; the burner drawing nothing while `burning` is false; two events
# when `emitting:` goes false and true again while the old particles finish; the headset path (the eye bench); the limits (5,000
# alive for one emitter, 20,000 drawn in all); a setting that changes told (W250), with a flame facing sideways; a visitor of
# pegasus-server timed by the server's clock; and a mutant (PEGASUS_MUTANT=emitting-ignored) the checks must catch. Build first
# (pegasus\build.ps1 and pegasusserver\build.ps1).
# W698: the second fixture (fixtures\smoke-moving.ddd): a car with a burner and a chimney, a burst, a swirl, a picture and smoke
# against a wall; mutants short-trail (no places kept), hard-smoke (the headset's depth not swapped for one readable as a texture),
# no-picture (no emitter is given its picture) and, on a world whose picture stops so another emitter takes its place in vfx,
# no-disc (the picture stays on that place).
#   pwsh tools\particles-test.ps1 [-Exe <pegasus.exe>] [-OutDir <dir>]   (exit 0 = all pass; the pictures are left in -OutDir)
param([string]$Exe = '', [string]$OutDir = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
if (-not $OutDir) { $OutDir = Join-Path $root 'build\particles-test' }
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { Write-Output "FAIL: no exe at $Exe (build it)"; exit 1 }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $OutDir 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $OutDir 'person.txt'
Set-Location $root
$script:failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }

$fixture = Join-Path $PSScriptRoot 'fixtures\particles.ddd'
$day = Get-Content -LiteralPath $fixture -Raw
function New-World($name, $text) { $f = Join-Path $OutDir "$name.ddd"; Set-Content -LiteralPath $f -Value $text; $f }
$night = New-World 'night' ($day -replace 'let clock: number = 12.0;', 'let clock: number = 23.0;' -replace 'let moonWay: direction = \([^)]*\);', 'let moonWay: direction = (0.504, 0.785, 0.361);')
$out = New-World 'out' ($day -replace 'var burning: bool = true;', 'var burning: bool = false;')
$again = New-World 'again' ($day -replace 'emitting: burning', 'emitting: now(world) < 1 || now(world) > 1.2')

# One picture of 'world' after 'step': its log, with every line of the run
function Invoke-Shot($tag, $world, $step, [string[]]$more = @(), $mutant = '') {
  $png = Join-Path $OutDir "$tag.png"
  $log = Join-Path $OutDir "$tag.log"
  Remove-Item -LiteralPath $png -ErrorAction SilentlyContinue
  $env:PEGASUS_MUTANT = $mutant
  $argv = @('--world', "`"$world`"", '--shot', "`"$png`"", '--shot-after', "$step", '--shot-size', '960x540', '--no-audio') + $more
  $p = Start-Process -FilePath $Exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -Force }
  $env:PEGASUS_MUTANT = ''
  [pscustomobject]@{ exit = $p.ExitCode; log = $log; png = $png; ok = (Test-Path -LiteralPath $png) }
}
# The count of particles the last line for part 'id' says were drawn (-1: no line)
function Get-Drawn($log) {
  $by = @{}
  Select-String -LiteralPath $log -Pattern 'render: particles: part (\d+) at .* (\d+) events, (\d+) particles drawn' | ForEach-Object {
    $by[[int]$_.Matches[0].Groups[1].Value] = [pscustomobject]@{ events = [int]$_.Matches[0].Groups[2].Value; drawn = [int]$_.Matches[0].Groups[3].Value }
  }
  # the flame is the first particles part declared, the smoke the second
  @($by.Keys | Sort-Object | ForEach-Object { $by[$_] })
}
function Format-Drawn($d) { ($d | ForEach-Object { "$($_.events) events $($_.drawn)" }) -join '; ' }

$fog = New-World 'fog' ($day -replace 'part ground:', "part haze: heightFog(density: 0.02 per m, falloff: 0.05 per m, base: 0 m);`n  part ground:")
$view = @('--shot-view', '30,200,820,30,320,0,55')
$r = Invoke-Shot 'day' $fixture 240 $view
Check "the world is read with no problem and no part left out (exit $($r.exit))" ($r.exit -eq 0 -and $r.ok -and [bool](Select-String -LiteralPath $r.log -Pattern ', 0 problems, 0 parts dropped' -Quiet))
$d = Get-Drawn $r.log
Check "the burner and the chimney both draw ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)
$full = if ($d.Count -eq 2) { $d[1].drawn } else { 0 }

$r = Invoke-Shot 'early' $fixture 2 $view
$d = Get-Drawn $r.log
Check "at step 2 the chimney already smokes, as much as at step 240 ($(Format-Drawn $d) against $full)" ($d.Count -eq 2 -and $full -gt 0 -and $d[1].drawn -ge $full * 0.8)

$r = Invoke-Shot 'night' $night 240 $view
$d = Get-Drawn $r.log
Check "by night both draw ($(Format-Drawn $d))" ($r.exit -eq 0 -and $d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'fog' $fog 240 $view
$d = Get-Drawn $r.log
Check "in fog both draw, and the picture is written ($(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $d.Count -eq 2 -and $d[0].drawn -gt 60 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'out' $out 120 $view
$d = Get-Drawn $r.log
Check "with burning false the burner draws 0 ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].drawn -eq 0 -and $d[1].drawn -gt 40)

$r = Invoke-Shot 'again' $again 80 $view
$d = Get-Drawn $r.log
Check "emitting false then true: the Sim says stopped, then started" ([bool](Select-String -LiteralPath $r.log -Pattern 'sim: particles: step \d+, \S*flame stopped emitting' -Quiet) -and [bool](Select-String -LiteralPath $r.log -Pattern 'sim: particles: step \d+, \S*flame started emitting' -Quiet))
Check "and Render draws two events ($(Format-Drawn $d))" ($d.Count -eq 2 -and $d[0].events -eq 2 -and $d[0].drawn -gt 60)

# the headset's path: the eye bench draws each eye and writes its picture
$env:PEGASUS_EYE_BENCH = '-20,170,450,0,230,0'
$env:PEGASUS_EYE_SIZE = '960,1056'
$env:PEGASUS_EYE_SHOT = Join-Path $OutDir 'eye'
$r = Invoke-Shot 'bench' $fixture 120 $view
$env:PEGASUS_EYE_BENCH = ''; $env:PEGASUS_EYE_SHOT = ''; $env:PEGASUS_EYE_SIZE = ''
$eyes = @(Get-ChildItem -LiteralPath $OutDir -Filter 'eye*' | Where-Object { $_.Extension -in '.png', '.bmp' })
Check "the eye bench draws them and writes its picture ($(($eyes | ForEach-Object Name) -join ', '))" ($r.exit -eq 0 -and $eyes.Count -gt 0)

# the limits: five more emitters behind the chimney, the nearest of them over 5,000 alive (its rate is cut), and a small one
# farthest of all. With the burner and the chimney the first three of 5,000 fit under 20,000; the fourth does not, and the
# small one behind it, which would fit, is left out with it. (vfx draws 1.2 times the number alive of these, for the glowing look's jitter on life.)
$more = @('  part m1: particles(rate: 6000/s, lasts: 1 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -5);',
  '  part m2: particles(rate: 5000/s, lasts: 1 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -10);',
  '  part m3: particles(rate: 5000/s, lasts: 1 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -15);',
  '  part m4: particles(rate: 5000/s, lasts: 1 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -20);',
  '  part m5: particles(rate: 10/s, lasts: 1 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -25);') -join "`n"
$many = New-World 'many' ($day -replace 'waypoint start', "$more`n  waypoint start")
$r = Invoke-Shot 'many' $many 120 $view
$d = Get-Drawn $r.log
Check 'over 5,000 alive for one emitter is told' ([bool](Select-String -LiteralPath $r.log, "$($r.log).err" -Pattern 'rate times lasts is over 5,000 alive' -Quiet))
Check "and its rate is cut ($(Format-Drawn $d))" ($d.Count -eq 7 -and $d[2].drawn -gt 4500 -and $d[2].drawn -le 6100)
Check 'over 20,000 the two farthest are left out, and said' ($d.Count -eq 7 -and $d[4].drawn -gt 4500 -and $d[5].drawn -eq 0 -and $d[6].drawn -eq 0 -and [bool](Select-String -LiteralPath $r.log -Pattern 'over 20000 to draw: 2 of the farthest' -Quiet))

# W698: a burst. From the start of the world it is one burst at the start, drawn while it lives and gone after; each time
# `emitting:` goes false and true again it is another
function New-PopWorld($name, $extra) { New-World $name ($day -replace 'waypoint start', "part pop: particles($extra, speed: 1 m/s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, 0);`n  waypoint start") }
$pop = New-PopWorld 'pop' 'burst: 300, lasts: 2 s'
$r = Invoke-Shot 'pop' $pop 60 $view
$d = Get-Drawn $r.log
Check "a burst with no rate:, from the start of the world, draws its 300 ($(Format-Drawn $d))" ($r.exit -eq 0 -and $d.Count -eq 3 -and $d[2].drawn -eq 300)
$r = Invoke-Shot 'pop-after' $pop 240 $view
$d = Get-Drawn $r.log
Check "and none once its life has passed, as a late arrival sees it ($(Format-Drawn $d))" ($d.Count -eq 3 -and $d[2].drawn -eq 0)
$r = Invoke-Shot 'pop-again' (New-PopWorld 'pop-again' 'emitting: now(world) < 1 || now(world) > 1.2, burst: 300, lasts: 2 s') 80 $view
$d = Get-Drawn $r.log
Check "and another each time emitting: goes true again ($(Format-Drawn $d))" ($d.Count -eq 3 -and $d[2].events -eq 2 -and $d[2].drawn -eq 600)
# bursts count in the limits: of one part's two bursts of 3,000 alive together the older is left out
$r = Invoke-Shot 'pop-part' (New-PopWorld 'pop-part' 'emitting: now(world) < 1 || now(world) > 1.2, burst: 3000, lasts: 10 s') 80 $view
$d = Get-Drawn $r.log
Check "bursts count in the 5,000 a part keeps alive ($(Format-Drawn $d))" ($d.Count -eq 3 -and $d[2].drawn -eq 3000 -and [bool](Select-String -LiteralPath $r.log -Pattern 'over 5000 alive for one part' -Quiet))
$bursts = @('  part m1: particles(burst: 6000, lasts: 10 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -5);') + (2..5 | ForEach-Object { "  part m$($_): particles(burst: 5000, lasts: 10 s, size: 5 cm, color: color(1, 1, 1)), at: (0, 3, -$($_ * 5));" }) -join "`n"
$r = Invoke-Shot 'pop-many' (New-World 'pop-many' ($day -replace 'waypoint start', "$bursts`n  waypoint start")) 60 $view
$d = Get-Drawn $r.log
Check "a burst over 5,000 is told and cut, and in the 20,000 the two farthest are left out ($(Format-Drawn $d))" ($d.Count -eq 7 -and $d[2].drawn -eq 5000 -and $d[5].drawn -eq 0 -and $d[6].drawn -eq 0 -and [bool](Select-String -LiteralPath $r.log, "$($r.log).err" -Pattern 'burst is over 5,000' -Quiet) -and [bool](Select-String -LiteralPath $r.log -Pattern 'over 20000 to draw: 2 of the farthest' -Quiet))

# a setting other than `emitting:` that changes (W250): the chimney's smoke reads a var, is told and left out; the burner,
# here facing sideways, draws. (A shot of a world with a part left out ends with exit 1.)
$held = New-World 'held' ($day -replace 'var burning: bool = true;', "var burning: bool = true;`n  var drift: speed = 0.9 m/s;" -replace 'speed: 0\.9 m/s, spread: 10 deg', 'speed: drift, spread: 10 deg' -replace 'facing: up, spread: 8 deg', 'facing: (1, 0, 0), spread: 8 deg')
$r = Invoke-Shot 'held' $held 120 $view
$d = Get-Drawn $r.log
Check "a setting that changes is told, and the rest works ($(Format-Drawn $d))" ($r.exit -eq 1 -and $r.ok -and $d.Count -eq 1 -and $d[0].drawn -gt 60 -and [bool](Select-String -LiteralPath $r.log, "$($r.log).err" -Pattern "reads 'drift' on its line" -Quiet))

# `rotation:` and a place that moves: the burner rides 0.5 m/s toward the chimney, tipped a quarter turn onto its side. Against the
# picture with the burner off (the same step, so the same smoke), nothing differs above the post, and the flame is beside it
# (the pictures are BMPs; a pixel in two each way is compared, the answer the mean difference of red, green and blue)
Add-Type -AssemblyName System.Drawing
function Get-Difference($a, $b, $x0, $y0, $x1, $y1) {
  $one = [System.Drawing.Bitmap]::new($a); $two = [System.Drawing.Bitmap]::new($b)
  $sum = 0.0; $n = 0
  for ($y = $y0; $y -lt $y1; $y += 2) { for ($x = $x0; $x -lt $x1; $x += 2) {
    $p = $one.GetPixel($x, $y); $q = $two.GetPixel($x, $y)
    $sum += ([math]::Abs($p.R - $q.R) + [math]::Abs($p.G - $q.G) + [math]::Abs($p.B - $q.B)) / 3; $n++ } }
  $one.Dispose(); $two.Dispose()
  [math]::Round($sum / $n, 2)
}
$moved = New-World 'moved' ($day -replace 'at: \(-1\.5, 2\.2, 0\);', 'at: (-1.5 m + now(world) * 0.5 m, 2.2, 0), rotation: rotation(-90 deg, about: (0, 0, 1));')
$r = Invoke-Shot 'moved' $moved 120 $view
$d = Get-Drawn $r.log
$off = Join-Path $OutDir 'out.png'
$above = 99; $beside = 0
if ($r.ok -and (Test-Path -LiteralPath $off)) { $above = Get-Difference $r.png $off 340 150 390 300; $beside = Get-Difference $r.png $off 430 305 550 360 }
Check "a turned, moving burner leaves nothing above the post ($above) and burns beside it ($beside)" ($r.exit -eq 0 -and $d.Count -eq 2 -and $d[0].drawn -gt 60 -and $above -lt 1 -and $beside -gt 3)

# a visitor of a shared world: its particles are timed by the server's clock, which has run at least 5 s before it joins,
# not by its own 30 steps
$srvExe = Join-Path $root '..\pegasusserver\build\release\pegasus-server.exe'
$hasServer = Test-Path -LiteralPath $srvExe -PathType Leaf
Check "the server is built ($srvExe)" $hasServer
# One picture of 'world' by a visitor, 5 s after pegasus-server began to serve it
function Invoke-Visit($tag, $world, [string[]]$more) {
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $srvLog = Join-Path $OutDir "$tag-server.log"
  Remove-Item -LiteralPath $srvLog -ErrorAction SilentlyContinue
  $server = Start-Process -FilePath $srvExe -ArgumentList @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names') -RedirectStandardOutput $srvLog -RedirectStandardError "$srvLog.err" -PassThru -NoNewWindow
  try {
    $end = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $end -and -not $server.HasExited -and -not ((Test-Path $srvLog) -and (Select-String -LiteralPath $srvLog -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
    Start-Sleep -Seconds 5
    Invoke-Shot $tag $world 30 ($more + @('--join', "127.0.0.1:$port"))
  }
  finally { if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force } }
}
if ($hasServer) {
  $r = Invoke-Visit 'visitor' $fixture $view
  $d = Get-Drawn $r.log
  $times = @(Select-String -LiteralPath $r.log -Pattern 'render: particles: part \d+ at (\S+) s: \d+ events, [1-9]\d* particles drawn' | ForEach-Object { [double]$_.Matches[0].Groups[1].Value })
  $latest = if ($times.Count) { ($times | Measure-Object -Maximum).Maximum } else { 0 }
  Check "a visitor's particles are timed by the server's clock (latest line at $latest s; $(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $latest -ge 5 -and $d.Count -eq 2 -and $d[1].drawn -gt 40)
}

# the mutant: `emitting:` ignored, so a burner that is off still burns
$r = Invoke-Shot 'mutant' $out 120 $view 'emitting-ignored'
$d = Get-Drawn $r.log
Check "PEGASUS_MUTANT=emitting-ignored is caught: the burner that is off draws $(Format-Drawn $d)" ($d.Count -eq 2 -and $d[0].drawn -gt 60)

# W698: smoke that stays behind, a burst, a swirl, a picture, whole curves and soft edges (fixtures\smoke-moving.ddd)
$car = Join-Path $PSScriptRoot 'fixtures\smoke-moving.ddd'
$carDay = Get-Content -LiteralPath $car -Raw
$carNight = New-World 'car-night' ($carDay -replace 'let clock: number = 12.0;', 'let clock: number = 23.0;' -replace 'let moonWay: direction = \([^)]*\);', 'let moonWay: direction = (0.504, 0.785, 0.361);')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fixtures\smoke-star.png') -Destination $OutDir -Force
$carView = @('--shot-view', '0,350,1400,0,300,0,55')
# the parts, in the order declared: flame, smoke (both on the car), pop (the burst), plain, curled, stars, against (the wall's)
$r = Invoke-Shot 'car-day' $car 360 $carView
$d = Get-Drawn $r.log
Check "the car's world has no problem, no part left out and no curve cut (exit $($r.exit))" ($r.exit -eq 0 -and $r.ok -and [bool](Select-String -LiteralPath $r.log -Pattern ', 0 problems, 0 parts dropped' -Quiet) -and -not (Select-String -LiteralPath $r.log, "$($r.log).err" -Pattern 'points of a' -Quiet))
Check "all seven emitters draw, the burst 300 of them ($(Format-Drawn $d))" ($d.Count -eq 7 -and ($d | Where-Object { $_.drawn -eq 0 }).Count -eq 0 -and $d[2].drawn -eq 300)
$kept = @(Select-String -LiteralPath $r.log -Pattern 'moving: (\d+) places kept' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value })
Check "the two emitters on the car keep their places ($($kept -join ', '))" ($kept.Count -eq 2 -and ($kept | Measure-Object -Minimum).Minimum -ge 20)
Check 'the picture of the stars came and is drawn' ([bool](Select-String -LiteralPath $r.log -Pattern 'render: particles: a picture, 64 x 64' -Quiet))
$carDayPng = $r.png
$r = Invoke-Shot 'car-nopicture' $car 360 $carView 'no-picture'
$apart = if ($r.ok) { Get-Difference $carDayPng $r.png 480 215 545 290 } else { 0 }
Check "PEGASUS_MUTANT=no-picture is caught: the stars are not where they were drawn ($apart)" ($r.exit -eq 0 -and $apart -gt 0.5)

# a picture that stops leaves its place in vfx to the next emitter, which must draw vfx's own glow again. Every frame is drawn, so
# that the place held the picture first; with only the shot's frame drawn, the next emitter gets a place that never held one
$swap = New-World 'swap' ($day -replace 'waypoint start', "part stars: particles(emitting: now(world) < 2, rate: 30/s, lasts: 1 s, speed: 1 m/s, size: 60 cm, color: color(1, 0.9, 0.3), picture: imageFile(`"smoke-star.png`")), at: (0, 3, -6);`n  part after: particles(rate: 30/s, lasts: 2 s, speed: 1 m/s, size: 60 cm, color: color(1, 0.9, 0.3)), at: (0, 3, -4);`n  waypoint start")
$fresh = Invoke-Shot 'swap-fresh' $swap 300 $view
$env:PEGASUS_DRAW_EVERY_FRAME = '1'
$held = Invoke-Shot 'swap-held' $swap 300 $view
$kept = Invoke-Shot 'swap-nodisc' $swap 300 $view 'no-disc'
$env:PEGASUS_DRAW_EVERY_FRAME = ''
$same = if ($fresh.ok -and $held.ok) { Get-Difference $fresh.png $held.png 420 140 540 290 } else { 99 }     # (clear of the
$apart = if ($fresh.ok -and $kept.ok) { Get-Difference $fresh.png $kept.png 420 140 540 290 } else { 0 }    #  HUD, not drawn here)
Check "an emitter that takes a stopped picture's place draws as in a place that never held one ($same, against $apart for PEGASUS_MUTANT=no-disc)" ($fresh.exit -eq 0 -and $held.exit -eq 0 -and $kept.exit -eq 0 -and $apart -gt 2 * $same + 0.05)
# a visitor who has just arrived has no history of the car: what was made before is drawn from the oldest place known
if ($hasServer) {
  $r = Invoke-Visit 'car-visitor' $car $carView
  $d = Get-Drawn $r.log
  Check "a visitor just arrived draws all of the moving smoke ($(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $d.Count -eq 7 -and $d[0].drawn -ge 140 -and $d[1].drawn -ge 140 -and [bool](Select-String -LiteralPath $r.log -Pattern 'places kept' -Quiet))
}

$r = Invoke-Shot 'car-night' $carNight 360 $carView
$d = Get-Drawn $r.log
Check "by night all seven draw ($(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $d.Count -eq 7 -and ($d | Where-Object { $_.drawn -eq 0 }).Count -eq 0)

# the mutant keeps no places, so the smoke rises over the car and goes with it, not along its path
$r = Invoke-Shot 'car-short' $car 360 $carView 'short-trail'
$apart = if ($r.ok) { Get-Difference $carDayPng $r.png 320 180 540 340 } else { 0 }
Check "PEGASUS_MUTANT=short-trail is caught: no places kept, and the smoke is not where the trail lies ($apart)" (-not (Select-String -LiteralPath $r.log -Pattern 'places kept' -Quiet) -and $apart -gt 1.5)

# the headset's path against a wall: with the depth read as a texture the smoke's edge is soft; the mutant leaves that out
function Invoke-WallEye($tag, $mutant) {
  $env:PEGASUS_EYE_BENCH = '1250,180,-50,850,100,-190'
  $env:PEGASUS_EYE_SIZE = '960,1056'
  $env:PEGASUS_EYE_SHOT = Join-Path $OutDir $tag
  $shot = Invoke-Shot $tag $car 360 @('--shot-view', '1250,180,-50,850,100,-190,55') $mutant
  $env:PEGASUS_EYE_BENCH = ''; $env:PEGASUS_EYE_SHOT = ''; $env:PEGASUS_EYE_SIZE = ''
  $shot
}
$soft = Invoke-WallEye 'car-wall' ''
$hard = Invoke-WallEye 'car-wallhard' 'hard-smoke'
$a = Join-Path $OutDir 'car-wall-0.bmp'; $b = Join-Path $OutDir 'car-wallhard-0.bmp'     # (the left eye: PEGASUS_EYE_SHOT's PREFIX-K.bmp)
$apart = if ((Test-Path -LiteralPath $a) -and (Test-Path -LiteralPath $b)) { Get-Difference $a $b 370 300 680 650 } else { 0 }
Check "PEGASUS_MUTANT=hard-smoke is caught: the eye's smoke at the wall differs from the soft one ($apart)" ($soft.exit -eq 0 -and $hard.exit -eq 0 -and $apart -gt 0.5)

# W750: rain and snow placed around(camera, rotation: world) with an offset overhead, drawn as `look: streaks`: seen
# standing and after the viewer has walked (--shot has a fixed eye, so --drive), and not brighter than the night round it
function New-Weather($name, $fall, $on, $clock = 12.0, $moon = '-0.404, -0.588, -0.700') {
  $drop = if ($fall -eq 'rain') { 'from: disc(radius: 9 m), rate: 1000/s, lasts: 1.5 s, speed: 8 m/s, facing: down, spread: 2 deg, size: 3 cm, color: color(0.78, 0.82, 0.88, 0.5)' }
    else { 'from: disc(radius: 10 m), rate: 400/s, lasts: 9 s, speed: 1 m/s, facing: down, spread: 20 deg, size: 7 cm, color: color(0.95, 0.96, 1, 0.85)' }
  New-World $name @"
world weather {
  let clock: number = $clock;
  let moonWay: direction = ($moon);
  material lawn: matte(srgb(90, 110, 60));
  material red: matte(srgb(170, 60, 50));
  light sun: sunLight(direction: sunDirection(latitude: 45 deg, day: 288, hour: clock), lux: 128000 lux, discSize: 1.26 deg, castsShadow: true);
  light moon: sunLight(direction: moonWay, discSize: 4 deg);
  part sky: skyDome(sun: sun, aerosol: 0.15, ground: 0.3), at: around(camera, rotation: world);
  part ground: box(width: 60 m, height: 0.1 m, depth: 60 m), material: lawn, at: (0, -0.05, 0);
  part post: box(width: 0.4 m, height: 2 m, depth: 0.4 m), material: red, at: (0, 0, 0);
  part fall: particles(emitting: $on, $drop, look: streaks), at: around(camera, rotation: world) + (0, 8, 0);
  waypoint start, at: (0, 0, 9), facing: (0, 0, -1), eye: 1.7 m;
}
"@
}
# The brightest pixel of a picture's rows $y0 to $y1
function Get-Brightest($a, $y0, $y1) {
  $one = [System.Drawing.Bitmap]::new($a)
  $max = 0.0
  for ($y = $y0; $y -lt $y1; $y += 2) { for ($x = 0; $x -lt $one.Width; $x += 2) {
    $p = $one.GetPixel($x, $y); $max = [math]::Max($max, ($p.R + $p.G + $p.B) / 3) } }
  $one.Dispose()
  [math]::Round($max, 1)
}
# A run of $world in a window: a picture standing, a walk forward, a picture again
function Invoke-Walk($tag, $world) {
  $dir = Join-Path $OutDir $tag
  New-Item -ItemType Directory -Force $dir | Out-Null
  Remove-Item "$dir\*" -ErrorAction SilentlyContinue
  $script = Join-Path $dir 'walk.drive'
  Set-Content $script "wait-log triangles:`nwait 3000`nshot standing.bmp`nkey w down`nwait 2500`nkey w up`nwait 200`nshot moved.bmp"
  $log = Join-Path $dir 'walk.log'
  $argv = @('--world', "`"$world`"", '--no-audio', '--drive', "`"$script`"", '--drive-log', "`"$log`"", '--drive-dir', "`"$dir`"")
  $p = Start-Process -FilePath $Exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(180000)) { Stop-Process -Id $p.Id -Force }
  [pscustomobject]@{ exit = $p.ExitCode; log = $log; standing = (Join-Path $dir 'standing.bmp'); moved = (Join-Path $dir 'moved.bmp') }
}
foreach ($fall in 'rain', 'snow') {
  $wet = Invoke-Shot $fall (New-Weather $fall $fall 'true') 120
  $dry = Invoke-Shot "$fall-dry" (New-Weather "$fall-dry" $fall 'false') 120
  $d = Get-Drawn $wet.log
  $seen = if ($wet.ok -and $dry.ok) { Get-Difference $wet.png $dry.png 0 0 960 180 } else { 0 }
  Check "$fall round the viewer, standing, is drawn ($(Format-Drawn $d)) and seen in the sky ($seen)" ($wet.exit -eq 0 -and $d.Count -eq 1 -and $d[0].drawn -gt 500 -and $seen -gt 1)
  $wet = Invoke-Walk "$fall-walk" (New-Weather "$fall-walk" $fall 'true')
  $dry = Invoke-Walk "$fall-walk-dry" (New-Weather "$fall-walk-dry" $fall 'false')
  $seen = 0
  if ((Test-Path $wet.moved) -and (Test-Path $dry.moved)) { $seen = Get-Difference $wet.moved $dry.moved 0 0 1280 240 }
  # (how far the walk goes varies with the run: rain read 0.92 to 1.08, and no rain at all reads near 0)
  Check "$fall round the viewer, after walking, is seen ($seen), its drops left where they were born" ($wet.exit -eq 0 -and $seen -gt 0.6-and [bool](Select-String -LiteralPath $wet.log -Pattern 'render: particles: .*, moving: ' -Quiet))
}
$wet = Invoke-Shot 'rain-night' (New-Weather 'rain-night' 'rain' 'true' 23.0 '0.504, 0.785, 0.361') 120
$dry = Invoke-Shot 'rain-night-dry' (New-Weather 'rain-night-dry' 'rain' 'false' 23.0 '0.504, 0.785, 0.361') 120
# (the night sky is nearly black, so lit drops stand out against it a little; glowing ones would outshine everything round them)
$drops = 999; $round = 0
if ($wet.ok -and $dry.ok) { $drops = Get-Brightest $wet.png 0 180; $round = Get-Brightest $dry.png 0 360 }
Check "rain at night is not brighter than its surroundings (brightest drop $drops, brightest round it $round, of 255)" ($wet.exit -eq 0 -and $drops -le $round)


# W752: a rate a formula gives: rain thickening from a tenth to all of it between 1 s and 7 s, taken up in new spells
function New-Storm($name, $storm) { New-World $name ((Get-Content -LiteralPath (New-Weather $name 'rain' 'true') -Raw) -replace 'rate: 1000/s', 'rate: storm * 1000/s' -replace 'let clock: number', "calc storm: number = $storm;`n  let clock: number") }
$ramp = New-Storm 'storm' 'if now(world) < 1 { 0.1 } else if now(world) < 7 { 0.1 + (now(world) - 1) * 0.15 } else { 1 }'
$dry = Invoke-Shot 'storm-dry' (New-Weather 'storm-dry' 'rain' 'false') 60
$low = Invoke-Shot 'storm-low' $ramp 60
$high = Invoke-Shot 'storm-high' $ramp 600
$dl = Get-Drawn $low.log; $dh = Get-Drawn $high.log
$seenLow = 0; $seenHigh = 0
if ($dry.ok -and $low.ok -and $high.ok) { $seenLow = Get-Difference $low.png $dry.png 0 0 960 180; $seenHigh = Get-Difference $high.png $dry.png 0 0 960 180 }
Check "rain that ramps is thin at first and thick later (drawn $(Format-Drawn $dl), then $(Format-Drawn $dh); seen $seenLow, then $seenHigh)" ($low.exit -eq 0 -and $high.exit -eq 0 -and $dl.Count -eq 1 -and $dh.Count -eq 1 -and $dl[0].drawn -gt 0 -and $dh[0].drawn -gt 4 * $dl[0].drawn -and $seenHigh -gt 2 * $seenLow)
$spells = @(Select-String -LiteralPath $high.log -Pattern 'sim: particles: step (\d+), \S*fall gives off (\S+) a second' | ForEach-Object { [pscustomobject]@{ step = [int]$_.Matches[0].Groups[1].Value; rate = [double]$_.Matches[0].Groups[2].Value } })
$most = @(Select-String -LiteralPath $high.log -Pattern 'render: particles: part \d+ at .* (\d+) events,' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Measure-Object -Maximum).Maximum
Check "in new spells, none once the rain holds ($($spells.Count) lines, the last at step $($spells[-1].step) of $($spells[-1].rate) a second; at most $most events)" ($spells.Count -gt 5 -and $spells.Count -le 17 -and $spells[-1].step -le 450 -and $spells[-1].rate -ge 950 -and $most -le 6)
Check 'and no particle is cut as it ramps' (-not (Select-String -LiteralPath $high.log -Pattern 'over 5000 alive for one part' -Quiet))
$none = Invoke-Shot 'storm-none' (New-Storm 'storm-none' '0 * now(world)') 120
$d = Get-Drawn $none.log
Check "at 0 nothing falls ($(Format-Drawn $d))" ($none.exit -eq 0 -and $none.ok -and @($d | Where-Object { $_.drawn -gt 0 }).Count -eq 0 -and [bool](Select-String -LiteralPath $none.log -Pattern ', 0 problems, 0 parts dropped' -Quiet))
if ($hasServer) {
  $r = Invoke-Visit 'storm-visitor' (New-Storm 'storm-visitor' 'if now(world) < 4 { now(world) / 4 } else { 1 }') @()
  $d = Get-Drawn $r.log
  Check "a late visitor draws the present spell of a ramped rain ($(Format-Drawn $d))" ($r.exit -eq 0 -and $r.ok -and $d.Count -eq 1 -and $d[0].events -eq 1 -and $d[0].drawn -gt 500)
}

# W762: the third fixture (fixtures\particle-sheet.ddd): the brief's two lines, a sheet of 32 colors on one particle, and the
# same image as one picture beside it
$sheetDir = Join-Path $PSScriptRoot 'fixtures'
foreach ($f in 'sheet-colors.png', 'flame.png') { Copy-Item -LiteralPath (Join-Path $sheetDir $f) -Destination $OutDir -Force }
$sheet = Get-Content -LiteralPath (Join-Path $sheetDir 'particle-sheet.ddd') -Raw
$sheetView = @('--shot-view', '0,150,600,0,150,0,50')
# The counts of the clearly red, green and blue pixels of the box (x0, y0) to (x1, y1) of a picture, and the mean height
# down the picture of the red ones and of the blue ones (0 when there are none)
function Get-Hues($png, $x0, $y0, $x1, $y1) {
  $bmp = [System.Drawing.Bitmap]::new($png)
  $red = 0; $green = 0; $blue = 0; $redDown = 0; $blueDown = 0
  for ($y = $y0; $y -lt $y1; $y += 2) { for ($x = $x0; $x -lt $x1; $x += 2) {
    $p = $bmp.GetPixel($x, $y)
    if ($p.R -gt 50 -and $p.R -gt 2 * $p.G -and $p.R -gt 2 * $p.B) { $red++; $redDown += $y }
    if ($p.G -gt 50 -and $p.G -gt 2 * $p.R) { $green++ }
    if ($p.B -gt 50 -and $p.B -gt 2 * $p.R -and $p.B -gt 2 * $p.G) { $blue++; $blueDown += $y } } }
  $bmp.Dispose()
  [pscustomobject]@{ red = $red; green = $green; blue = $blue; redAt = [int]($redDown / [Math]::Max(1, $red)); blueAt = [int]($blueDown / [Math]::Max(1, $blue)) }
}
$world = New-World 'sheet' $sheet
$r = Invoke-Shot 'sheet-first' $world 12 $sheetView
$late = Invoke-Shot 'sheet-last' $world 468 $sheetView
$loaded = [bool](Select-String -LiteralPath $r.log -Pattern ', 0 problems, 0 parts dropped' -Quiet)
Check "the sheet fixture is read with no problem (exit $($r.exit), $($late.exit))" ($r.exit -eq 0 -and $late.exit -eq 0 -and $r.ok -and $late.ok -and $loaded)
$young = $old = $all = [pscustomobject]@{ red = 0; green = 0; blue = 0 }
if ($r.ok -and $late.ok) {
  # the particle's place over the black wall, early and late; the whole picture to its right
  $young = Get-Hues $r.png 450 220 550 268; $old = Get-Hues $late.png 510 225 600 268
  $all = Get-Hues $late.png 685 218 800 325
}
Check "a sheet's first frame at the start of life is red (red $($young.red), blue $($young.blue))" ($young.red -gt 400 -and $young.blue -eq 0)
Check "and its last at the end is blue (red $($old.red), blue $($old.blue))" ($old.blue -gt 300 -and $old.red -eq 0)
Check "the same image as one picture is drawn whole beside it (red $($all.red), green $($all.green), blue $($all.blue))" ($all.red -gt 20 -and $all.green -gt 500 -and $all.blue -gt 20)
Check "and the right way up, its red (mean y $($all.redAt)) above its blue (mean y $($all.blueAt))" ($all.red -gt 20 -and $all.blue -gt 20 -and $all.redAt -lt $all.blueAt)
$told = New-World 'sheet-told' ($sheet -replace 'look: streaks,\s+variation: 0, picture: imageFile\("sheet-colors.png", columns: 8', 'look: streaks, variation: 0, picture: imageFile("sheet-colors.png", columns: 7' -replace 'look: glowing,\s+buoyancy', 'look: trails, buoyancy')
$r = Invoke-Shot 'sheet-told' $told 12 $sheetView
Check 'a sheet whose pixels do not divide, and a picture on trails, are told and the rest drawn' ($r.exit -eq 0 -and $r.ok -and [bool](Select-String -LiteralPath $r.log -Pattern 'do not divide into 7 columns and 4 rows' -Quiet) -and [bool](Select-String -LiteralPath $r.log, "$($r.log).err" -Pattern 'not drawn with look: trails' -Quiet) -and [bool](Select-String -LiteralPath $r.log -Pattern ', 0 parts dropped' -Quiet))

if ($script:failed) { Write-Output "particles-test: FAIL ($($script:failed))"; exit 1 }
Write-Output 'particles-test: PASS'
exit 0

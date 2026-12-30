# Covers: pegasuscore/src/simslots.cone, pegasuscore/src/simactor.cone, pegasus/tools/store-dump.py
# A formula on a part's place (W624), driven. Headless: no window. Build first (pegasus\build.ps1 and pegasusserver\build.ps1).
#   pwsh tools\at-formula-test.ps1 [-Mutant first-derive-late|formula-place-unsent|client-body-at-once]
# A. a whole run on the island: a solid part placed by the clock, one by a `var` and one by a `calc` on its zone. Each body is made where
#    the formula puts it (none is moved there at a great speed), and a scripted visitor who walks into the zone and out again takes the
#    calc's block up from 0.4 to 0.9 and back to 0.4 (PEGASUS_TRACE_BODY tells each body's place and speed). (W652) Also parts whose line
#    reads a value from outside them: a child of a group, a copy, a design's part, a path, a calc under a copy, and a child of the block
#    that follows its holder's bool. (W656) And a child of a group whose `at:` and `rotation:` multiply the world's `var` number: it moves
#    and turns when the walk into the zone sets the number.
# B. a server and a client: a part whose formula place or formula turn stays still after load is at that place on the client, and
#    (W649) its solid body is made there once, after the first shared snapshot, and is never moved.
# C. a server with a store: after more than 60 steps a part placed by the clock has no offset and no place stored.
# -Mutant runs every program with PEGASUS_MUTANT=NAME and the run must then FAIL: first-derive-late works the formulas out after the
# parts are declared, so the bodies are made at the written 0 and jump; formula-place-unsent gives the server where a formula put a part
# as the place a client already has, so B fails: the client is never told of a still one; client-body-at-once makes the client's
# bodies before that snapshot, so B fails.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = (Resolve-Path (Join-Path $here '..\build\release\pegasus.exe')).Path
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$dir = Join-Path $env:TEMP "at-formula-test-$PID"
$null = New-Item -ItemType Directory -Force $dir
$env:PEGASUS_MESH_CACHE = Join-Path $dir 'cache'
$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Start-P($program, $name, $argv) {
  $so = Join-Path $dir "$name.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $program -ArgumentList $argv -WorkingDirectory (Join-Path $here '..') -RedirectStandardOutput $so -RedirectStandardError (Join-Path $dir "$name.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Finish($c, $secs) {
  if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Host "TIMEOUT: pid $($c.proc.Id) did not exit in $secs s"; Stop-Process -Id $c.proc.Id -Force }
  if (Test-Path $c.out) { Get-Content $c.out -Raw } else { '' }
}
function Wait-Text($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }
function Write-World($name, $body) {
  $path = Join-Path $dir "$name.ddd"
  [IO.File]::WriteAllText($path, "world $name {`n  material stone: plain(srgb(150, 140, 130));`n$body  folder arrivals { arrival start, at: (-22, 0, 499), facing: (0, 0, -1); }`n}`n")
  $path
}
$island = "  part land: islandLand();`n  part sea: islandSea(), solid: false;`n"
function Box($name, $at, $rest) { "  part ${name}: box(width: 1, height: 1, depth: 1), material: stone, at: $at$rest`n" }

# ---------- A: the bodies, and the visitor's walk ----------
# The visitor walks 2.8 m from (-22, 499) toward -z in 2 s (steps 60 to 180). The zone is a ball of 0.8 m at z 497.6, centred 0.25 m below
# the eye while the block is down and 0.25 m above it while it is up, so it is as wide both ways; it is a part of the block.
# (solid as a stand-in box, whose body is made as soon as the part is declared: one solid in its own triangles is made only when the loader
# brings them, after Sim's first value anyway)
$solid = ', solid: box(width: 1, height: 1, depth: 1)'
# (the block stands in a group on the beach, so its own line is the brief's: at: (0, 0.4 + hop, 0))
$riser = "  part stand, at: (-19, 0, 497.6) {`n" + (Box 'riser' '(0, 0.4 + hop, 0)' ("$solid {`n    calc hop: length = if occupied(nearby, by: visitors) { 0.5 m } else { 0 m };`n    zone nearby: sphere(radius: 0.8 m), at: (-3, 1.45, 0);`n    calc inz: bool = occupied(nearby, by: visitors);`n    on entered(nearby, by: v) { open = 2; }`n  " + (Box 'flag' '(3, if inz { 3 } else { 0 }, 0)' "$solid;") + "  }")) + "  }`n"
$clocked = Box 'clocked' '(-16, 2 m + now(world) * 0.001 m, 495)' "$solid;"
$held = Box 'held' '(-28, base, 495)' "$solid { var base: length = 3 m; }"
# (W652) a child of a group reads the world's own `var` on its line: it is followed, not put in as the world is read
$gate = "  var raised: bool = true;`n  part gate, at: (-20, 0, 493) {`n" + (Box 'leaf' '(0, if raised { 3 } else { 1 }, 0)' "$solid;") + "  }`n"
# (W656) a child of a group reads the world's own `var` number in its place and its turn: the visitor's walk into the riser's zone
# makes it 2, so the slider goes 1 m along x and turns from 90 to 180 degrees, its own child going round with it
$door = "  var open: number = 1;`n  part door, at: (-12, 0, 493) {`n" + (Box 'slider' '(open * 1 m, 5, 0)' (", rotation: rotation(open * 90 deg)$solid {`n  " + (Box 'tip' '(2, 0, 0)' "$solid;") + "  }")) + "  }`n"
# ... and follows it as it changes, on an ordinary child, a copy and a part inside a design: a world 'calc' climbs 0.1 m a second
$climbers = "  calc rise: length = 3 m + now(world) * 0.1 m;`n  template tile: box(width: 1, height: 1, depth: 1), material: stone;`n  template pair {`n  " + (Box 'stepone' '(9, rise, 0)' "$solid;") + "  }`n  part yard, at: (-20, 0, 489) {`n" + (Box 'climbone' '(3, rise, 0)' "$solid;") + "    part liftone: tile, at: (5, rise, 0)$solid;`n    part d: pair;`n    part post {`n      calc up: length = 3 m + now(world) * 0.1 m;`n    }`n" + (Box 'bypath' '(11, post.up, 0)' "$solid;") + "    part lifttwo: tile, at: (13, 0, 0)$solid {`n      calc own: length = rise;`n  " + (Box 'undercalc' '(0, own, 0)' "$solid;") + "    }`n  }`n"
$whole = Write-World 'atwhole' ($island + $clocked + $held + $riser + $gate + $door + $climbers)
$env:PEGASUS_TRACE_BODY = '1'
$run = Start-P $exe 'whole' @('--no-audio', '--world', "`"$whole`"", '--steps', '300')
$out = Finish $run 120
Remove-Item Env:\PEGASUS_TRACE_BODY -ErrorAction SilentlyContinue
$lines = @($out -split "`r?`n")
Write-Output ($lines | Where-Object { $_ -match 'body (made|moving)|loader: world|refused' } | Select-Object -First 30)
function Bodies($what, $name) {
  foreach ($l in $lines) {
    if ($l -match "^sim: step (\d+), body ${what}: (?:[\w.]+\.)?$name at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\), speed ([-\d.]+)") {
      [pscustomobject]@{ step = [int]$Matches[1]; x = [double]$Matches[2]; y = [double]$Matches[3]; z = [double]$Matches[4]; speed = [double]$Matches[5] }
    }
  }
}
function Near($a, $b) { [Math]::Abs($a - $b) -lt 0.01 }
foreach ($case in @(@('clocked', -16, 2.0, 495, 'the part placed by the clock'), @('held', -28, 3.0, 495, 'the part placed by a var'), @('leaf', -20, 3.0, 493, 'the part placed by the world''s var, in a group'))) {
  $name, $x, $y, $z, $what = $case
  $made = @(Bodies 'made' $name)
  $fast = @(Bodies 'moving' $name | Where-Object { $_.speed -gt 1 })
  Check "$what has its body made at the formula's place ($x, $y, $z)" ($made.Count -ge 1 -and (Near $made[0].x $x) -and (Near $made[0].y $y) -and (Near $made[0].z $z))
  Check "$what is never moved at a great speed ($($fast.Count) moves over 1 m/s)" ($made.Count -ge 1 -and $fast.Count -eq 0)
}
foreach ($case in @(@('climbone', 'an ordinary child'), @('liftone', 'a copy'), @('stepone', 'a part inside a design'), @('bypath', 'a path to a holder''s calc, on an ordinary child,'), @('undercalc', 'a calc written under a copy, itself'))) {
  $name, $what = $case
  $made = @(Bodies 'made' $name)
  $last = @(Bodies 'moving' $name | Select-Object -Last 1)
  Check "$what reading the world's calc is made where it says and climbs after it" ($made.Count -ge 1 -and $last.Count -eq 1 -and (Near $made[0].y 3.0) -and $last[0].y -gt 3.2)
}
# (W652) a child reading a holder's bool that changes (the zone is taken, then left): it goes up 3 with the block's 0.9, and comes back
$flags = @(Bodies 'made' 'flag') + @(Bodies 'moving' 'flag')
$top = ($flags | Measure-Object y -Maximum).Maximum
Check "a child reading its holder's bool follows it up and down again (first $($flags[0].y), top $top, last $($flags[-1].y))" ($flags.Count -ge 2 -and (Near $flags[0].y 0.4) -and (Near $top 3.9) -and (Near $flags[-1].y 0.4))
foreach ($case in @(@('slider', -11, 493, -10, 493, 'moves 1 m'), @('tip', -11, 491, -12, 493, 'goes round with the turn'))) {
  $name, $x0, $z0, $x1, $z1, $what = $case
  $made = @(Bodies 'made' $name)
  $last = @(Bodies 'moving' $name | Select-Object -Last 1)
  $seen = if ($made.Count -ge 1 -and $last.Count -eq 1) { "($($made[0].x), $($made[0].z)) then ($($last[0].x), $($last[0].z))" } else { 'not seen' }
  Check "the $name $what when the world's var number changes from 1 to 2 $seen" ($made.Count -ge 1 -and $last.Count -eq 1 -and (Near $made[0].x $x0) -and (Near $made[0].z $z0) -and (Near $last[0].x $x1) -and (Near $last[0].z $z1))
}
$made = @(Bodies 'made' 'riser')
$moves = @(Bodies 'moving' 'riser')
$heights = @()
if ($made.Count -ge 1) { $heights += $made[0].y }
foreach ($m in $moves) { if (-not (Near $m.y $heights[-1])) { $heights += $m.y } }
Write-Output "riser heights in turn: $(($heights | ForEach-Object { $_.ToString('0.000') }) -join ', ')  (moves at steps $(($moves | ForEach-Object step) -join ', '))"
Check 'the block is down at 0.4 before the visitor comes, up at 0.9 while they are in the zone, and down at 0.4 after' ($heights.Count -eq 3 -and (Near $heights[0] 0.4) -and (Near $heights[1] 0.9) -and (Near $heights[2] 0.4))

# ---------- B: a server and a client ----------
# The turn: 90 degrees about +y takes the arm, 2 m along +x from the turned part, to 2 m along -z of it
$turned = "  part turned: box(width: 0.5, height: 0.5, depth: 0.5), material: stone, at: (-25, 3, 494), rotation: rotation(quarter) {`n    var quarter: angle = 90 deg;`n    part arm: box(width: 0.3, height: 0.3, depth: 0.3), material: stone, at: (2, 0, 0)$solid;`n  }`n"
# (W649) on the client: a solid part a var places, one inside a part a var places, one in a turned part, and one whose formula gives
# exactly the written 0
$mount = "  part mount, at: (-27, rise, 492) {`n    var rise: length = 3 m;`n" + (Box 'peg' '(1, 0, 0)' "$solid;") + "  }`n"
$flat = Box 'flat' '(-24, level, 497)' "$solid { var level: length = 0 m; }"
$netWorld = Write-World 'atnet' ($island + $held + $turned + $mount + $flat)
$port = Free-Udp
$srv = Start-P $srvExe 'server' @('--port', "$port", '--loopback', '--dev-names', '--world', "`"$netWorld`"", '--steps', '1800', '--until-empty')
if (-not (Wait-Text $srv.out "Serving on UDP port $port" 60)) { Write-Output 'FAIL: the server did not start'; $failed++ }
$env:PEGASUS_TRACE_BODY = '1'
$env:PEGASUS_PLACE_WAIT = '30'   # the bodies wait until step 30 at least, so the wait itself can be seen
$cl = Start-P $exe 'client' @('--no-audio', '--join', "127.0.0.1:$port", '--world', "`"$netWorld`"", '--steps', '240', '--stand')
$clOut = Finish $cl 90
Remove-Item Env:\PEGASUS_TRACE_BODY, Env:\PEGASUS_PLACE_WAIT -ErrorAction SilentlyContinue
$srvOut = Finish $srv 60
$clLines = @($clOut -split "`r?`n" | Where-Object { $_ -match 'final part' })
Write-Output $clLines
Write-Output @($srvOut -split "`r?`n" | Where-Object { $_ -match 'final part' })
function Shown($name, $x, $y, $z) {
  foreach ($l in $clLines) {
    if ($l -match "final part (?:[\w.]+\.)?$name at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)") { return ((Near ([double]$Matches[1]) $x) -and (Near ([double]$Matches[2]) $y) -and (Near ([double]$Matches[3]) $z)) }
  }
  $false
}
Check 'the client shows the part a var places at (-28, 3, 495)' (Shown 'held' -28 3 495)
Check 'the client shows the part a formula turns at (-25, 3, 494)' (Shown 'turned' -25 3 494)
Check 'the client shows the turned part''s arm at (-25, 3, 492), so the turn arrived' (Shown 'arm' -25 3 492)

$lines = @($clOut -split "`r?`n")
Write-Output @($lines | Where-Object { $_ -match 'body (made|moving)' } | Select-Object -First 20)
foreach ($case in @(@('held', -28, 3.0, 495, 'a part a var places'), @('peg', -26, 3.0, 492, 'a part inside one a var places'), @('arm', -25, 3.0, 492, 'a part in a turned one'), @('flat', -24, 0.0, 497, 'a part a formula puts at the written place'))) {
  $name, $x, $y, $z, $what = $case
  $made = @(Bodies 'made' $name)
  $moves = @(Bodies 'moving' $name)
  Check "on the client, $what has its body made once, at ($x, $y, $z) ($($made.Count) made)" ($made.Count -eq 1 -and (Near $made[0].x $x) -and (Near $made[0].y $y) -and (Near $made[0].z $z))
  $hidden = @($lines | Where-Object { $_ -match "^sim: step \d+, not drawn: (?:[\w.]+\.)?$name$" })
  Check "on the client, $what waits to step 30, not drawn till then ($($hidden.Count) steps)" ($hidden.Count -ge 1 -and $made.Count -ge 1 -and $made[0].step -ge 30)
  Check "on the client, $what is never moved ($($moves.Count) moves)" ($made.Count -ge 1 -and $moves.Count -eq 0)
}

# ---------- C: the store ----------
# The part an animator moves is the control: its offset is stored, so the store was written
$clock = Box 'clocked' '(-16, 2 m + now(world) * 0.001 m, 495)' ';'
$mover = (Box 'mover' '(-30, 3, 495)' ';') + "  on(created, start(keys(mover.offset, [key(sim(0 s), (0, 0, 0)), key(sim(1 s), (0, 0.25, 0))])));`n"
$storeWorld = Write-World 'atstore' ($island + $clock + $mover)
$db = Join-Path $dir 'world.db'
$port = Free-Udp
$srv = Start-P $srvExe 'store' @('--port', "$port", '--loopback', '--dev-names', '--world', "`"$storeWorld`"", '--store', "`"$db`"", '--steps', '300')
$srvOut = Finish $srv 90
$ran = [regex]::Match($srvOut, 'sim: (\d+) steps').Groups[1].Value
$rows = @(python (Join-Path $here 'store-dump.py') $db)
Write-Output "store after $ran steps:"; Write-Output ($rows | ForEach-Object { "  $_" })
Check 'the server ran more than 60 steps' ($ran -ne '' -and [int]$ran -gt 60)
Check 'the store holds the offset an animator wrote (the control)' (@($rows | Where-Object { $_ -match '^offset mover ' }).Count -eq 1)
Check 'the store holds no offset or place for the part the clock places' (@($rows | Where-Object { $_ -match '^(offset|pfield) clocked ' }).Count -eq 0)
Check 'the store''s only field is the clock''s, so no place is stored as a value either' (@($rows | Where-Object { $_ -match '^field ' } | Where-Object { $_ -notmatch '^field clock\.now ' }).Count -eq 0)

foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
if ($failed -gt 0) { Write-Output "FAILED: $failed (logs in $dir)"; exit 1 }
Remove-Item -Recurse -Force $dir
Write-Output 'ok'

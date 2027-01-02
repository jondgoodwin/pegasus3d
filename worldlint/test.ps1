# worldlint's tests: builds it, runs it on each small world of tests\ and compares what it prints and its exit code.
# Run from anywhere:  pwsh -NoProfile -File worldlint\test.ps1 [-NoBuild]
param([switch]$NoBuild)
$here = Split-Path -Parent $PSCommandPath
$root = Split-Path -Parent $here
. (Join-Path $root 'tools\coneenv.ps1')
$fail = 0

if (-not $NoBuild) {
  Push-Location $here
  python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }
  $built = $LASTEXITCODE
  Pop-Location
  if ($built -ne 0) { Write-Output "FAIL: worldlint did not build (exit $built)"; exit 1 }
}
$exe = Join-Path $here 'build\release\worldlint.exe'
$timer = [Diagnostics.Stopwatch]::StartNew()

# Runs worldlint with $Arguments from tests\ and compares its standard output, line by line, and its exit code
function Check([string]$What, [string[]]$Arguments, [int]$Code, [string[]]$Want) {
  $got = @(& $exe @Arguments 2>$null)
  $rc = $LASTEXITCODE
  if ($rc -eq $Code -and ($got -join "`n") -ceq ($Want -join "`n")) { Write-Host "ok   $What"; return }
  $script:fail++
  Write-Host "FAIL $What (exit $rc, expected $Code)"
  Write-Host '  got:'; $got | ForEach-Object { Write-Host "    $_" }
  Write-Host '  expected:'; $Want | ForEach-Object { Write-Host "    $_" }
}

$end = 'make one stand 5 mm to 2 cm proud of the other, or end it inside'
Push-Location (Join-Path $here 'tests')
try {
  $full = (Join-Path $here 'tests').Replace('\', '/')
  # one flicker line: where the first part is written, the pair and way, the gap, the area and the point
  function Flick([string]$At, [string]$Pair, [string]$Area, [string]$Point, [string]$Gap = '0.0') {
    "${At}: flicker: $Pair, $Gap mm apart, $Area cm2 at ($Point): $end"
  }

  Check 'clean, with a piece in a subfolder and an item with its picture' @('clean/clean.ddd') 0 @('worldlint: clean/clean.ddd: clean')
  # --obj writes the triangles and tells each part's mesh counts; without it (every other case) no count is told
  $obj = Join-Path ([IO.Path]::GetTempPath()) "worldlint-test-$PID.obj"
  $box = 'triangles 12, points 8, open edges 0, edges with 3+ faces 0, crossing edges 0'
  Check '--obj: the mesh counts' @('--obj', $obj, 'clean/clean.ddd') 0 @("stats: floor: $box", "stats: postOne.shaft: $box",
    "stats: lampOne.stand: $box", 'worldlint: clean/clean.ddd: clean')
  $lines = @(Get-Content $obj -ErrorAction SilentlyContinue)
  $groups = @($lines -like 'g *').Count; $faces = @($lines -like 'f *').Count
  if ($groups -eq 3 -and $faces -eq 36) { Write-Host 'ok   --obj: the file has each part and its triangles' }
  else { $fail++; Write-Host "FAIL --obj: the file has $groups parts and $faces triangles, expected 3 and 36" }
  Remove-Item $obj -ErrorAction SilentlyContinue
  Check 'mistakes in the main file, an imported file and the state file' @('mistakes/main.ddd') 1 @(
    "wing.ddd:2:91: expected ',' or ')' in the call, not 'roughness'",
    "mistakes/main.ddd:5:62: nothing named 'noSuchMaterial' is in reach here",
    "$full/mistakes/main.state.ddd:2:15: no field or property named 'nothingHeld' is in reach here",
    'worldlint: mistakes/main.ddd: 3 mistakes, 0 parts not built, 0 flicker')
  Check 'a part that cannot be built' @('unbuilt.ddd') 1 @(
    "unbuilt.ddd:4:3: part 'flat' left out: bevel: the width must be above 0",
    'worldlint: unbuilt.ddd: 0 mistakes, 1 part not built, 0 flicker')
  Check 'flowing refused, on a named material and on a shape with no length' @('flowing.ddd') 1 @(
    "flowing.ddd:2:3: material 'fall': flowing: a fall and mist have their own motion; it goes with water(kind: pool)",
    "flowing.ddd:3:3: material 'stopped': flowing: speed: must not be 0; a speed below 0 runs the other way",
    "flowing.ddd:7:3: part 'onBox' left out: flowing: this shape has no length of its own: a swept shape flows (loftAlong, sweepMesh, lathe), a box or a ball does not",
    'worldlint: flowing.ddd: 2 mistakes, 1 part not built, 0 flicker')
  Check 'a shape with a smoothing angle of its own' @('smooth.ddd') 0 @('worldlint: smooth.ddd: clean')
  Check 'a smoothing angle out of range' @('smoothover.ddd') 1 @(
    "smoothover.ddd:3:3: part 'drum' left out: smoothShaded: under must be an angle from 0 to 180 deg",
    'worldlint: smoothover.ddd: 0 mistakes, 1 part not built, 0 flicker')
  Check 'a missing picture' @('nopicture.ddd') 1 @(
    'nopicture.ddd:2:3: imageFile: nothing.png: the file could not be fetched',
    'worldlint: nopicture.ddd: 0 mistakes, 1 part not built, 0 flicker')
  Check 'a missing import' @('noimport.ddd') 1 @(
    "noimport.ddd:2:3: there is no file `"nothere`" to import: it would be $full/nothere.ddd",
    'worldlint: noimport.ddd: 1 mistake, 0 parts not built, 0 flicker')

  # a portal's arrival that fits two places of the far world is told; one that fits one place is not, nor are two imports
  # that each have a 'pier' while no written name asks for it
  Check 'a doubtful waypoint name, at the portal that writes it' @('doubt/door.ddd') 0 @(
    "doubt/door.ddd:4:5: the name 'pier' fits both east.pier and west.pier: a visitor arrives at the first",
    'worldlint: doubt/door.ddd: clean (1 doubtful name)')
  Check 'the same two piers with no written name' @('doubt/far.ddd') 0 @('worldlint: doubt/far.ddd: clean')

  # boxes.ddd says each case's size. Told: the pairs that differ, largest first. Not told: one look (oneLook, alike), 5 mm apart,
  # back to back, touching at an edge, 2 cm2.
  $slope = Flick 'boxes.ddd:37:3' 'slopeRed / slopeBlue, both sloped' 5000 '80.8, 0.8, 0.4'
  $shared = Flick 'boxes.ddd:13:3' 'sharedRed / sharedBlue, both facing +y' 4800 '0.4, 1.0, 0.7'
  $moved = Flick 'boxes.ddd:31:3' 'movedA / movedB, both facing +y' 4800 '60.7, 1.0, 0.3'
  $joined = Flick 'boxes.ddd:44:3' 'joined / joined, both facing +y' 4800 '90.6, 1.0, 0.7'
  $side = Flick 'boxes.ddd:31:3' 'movedA / movedB, both facing -z' 3000 '60.5, 0.8, 0.0'
  $apart = Flick 'boxes.ddd:19:3' 'apartRed / apartBlue, both facing +y' 4800 '20.4, 1.0, 0.7' '5.0'
  Check 'flicker: the cases of boxes.ddd' @('boxes.ddd') 3 @($slope, $shared, $moved, $joined, $side,
    'worldlint: boxes.ddd: 0 mistakes, 0 parts not built, 5 flicker')
  Check '--gap 6 takes in the faces 5 mm apart' @('--gap', '6', 'boxes.ddd') 3 @($slope, $shared, $apart, $moved, $joined, $side,
    'worldlint: boxes.ddd: 0 mistakes, 0 parts not built, 6 flicker')

  Check 'a hidden pair, said in an imported file' @('hidden.ddd') 0 @('worldlint: hidden.ddd: clean')
  Check '--since leaves out an old pair and tells a new one' @('--since', 'since/old.ddd', 'since/new.ddd') 3 @(
    (Flick 'since/new.ddd:6:3' 'newRed / newBlue, both facing +y' 2500 '4.9, 1.0, 0.1'),
    'worldlint: since/new.ddd: 0 mistakes, 0 parts not built, 1 flicker (1 old flicker left out)')

  # by address, from worldserve.py on this computer
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
  $listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop()
  $log = Join-Path ([IO.Path]::GetTempPath()) "worldlint-test-$PID"
  $server = Start-Process python -PassThru -NoNewWindow -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err" `
    -ArgumentList '-u', "`"$(Join-Path $root 'pegasus\tools\worldserve.py')`"", "`"$(Join-Path $here 'tests')`"", '--port', $port
  try {
    for ($i = 0; $i -lt 100 -and -not (Select-String -Path "$log.out" -Pattern 'serving' -Quiet -ErrorAction SilentlyContinue); $i++) {
      Start-Sleep -Milliseconds 100
    }
    $web = "http://127.0.0.1:$port/web"
    Check 'a world by address, with an import' @("$web/web.ddd") 0 @("worldlint: $web/web.ddd: clean")
    Check 'a web world naming files on the disk is refused' @("$web/disk.ddd") 1 @(
      "$web/disk.ddd:2:3: `"C:/Windows/win.ini`" is refused: a file from the web cannot name a file on this computer",
      "$web/disk.ddd:4:28: `"C:/Windows/nothing.png`" is refused: a file from the web cannot name a file on this computer",
      "worldlint: $web/disk.ddd: 2 mistakes, 0 parts not built, 0 flicker")
  } finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    $server.WaitForExit()
    Remove-Item "$log.out", "$log.err" -ErrorAction SilentlyContinue
  }

  Check 'a scene is read and told under its own name, one with no file cannot be read' @('scenes/main.ddd') 2 @(
    'worldlint: scenes/main.ddd: clean',
    'scenes/hall.ddd:2:64: nothing named ''noSuchMaterial'' is in reach here',
    'worldlint: scenes/hall.ddd: 1 mistake, 0 parts not built, 0 flicker',
    'worldlint: scenes/hall.ddd: line 3: a scene line does nothing when the file is opened as a scene')   # (missing.ddd: told on the error output, exit 2)
  Check 'a file that is not there' @('nothere.ddd') 2 @()
  Check 'no arguments, the usage on the error output' @() 2 @()
} finally { Pop-Location }

Write-Host ('{0:0.0} s after the build' -f $timer.Elapsed.TotalSeconds)
if ($fail) { Write-Output "worldlint test: $fail FAILED"; exit 1 }
Write-Output 'worldlint test: passed'
exit 0

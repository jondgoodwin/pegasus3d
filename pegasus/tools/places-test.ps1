# Covers: pegasus/src/playeractor.cone, pegasus/src/pegasus.cone, pegasus/src/renderactor.cone, pegasuscore/src/loaderactor.cone, pegasuscore/src/simactor.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/messages.cone, pegasus/tools/fixtures/places.ddd, pegasus/tools/fixtures/places-far.ddd, pegasus/tools/fixtures/places-door.ddd, pegasus/tools/fixtures/places-grab.ddd, pegasus/tools/fixtures/places-twin.ddd, pegasus/tools/fixtures/places-twin-far.ddd, pegasuscore/src/simhold.cone
# Named places: an address "x.ddd#name" opens at that waypoint; a name the world has not lands at the first
# one, with a line in the log; a jump moves the person there and back with no second load; a portal leads to the arrival
# it names; a jump closes a doorway that is open or being prepared. In a window, an address with "#name" typed on the portal's
# page while a doorway is being prepared closes it and jumps, the view dark in the middle; one typed in the menu's address
# field jumps too. In a headset with none (PEGASUS_XR_SIM), a thing held in the grip is let go before the person jumps.
# Usage: places-test.ps1 [-Mutant place-ignored | door-stays-open | no-fade | keeps-held]   (with a mutant the test must FAIL)
# Build first: pegasus (release).
param([string]$Mutant = "")
$out = Join-Path (Split-Path -Parent $PSScriptRoot) "build\run-places$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
. (Join-Path $PSScriptRoot 'testenv.ps1')
. (Join-Path $PSScriptRoot 'drive-lib.ps1')   # $pg, $exe, $fail, Check, Run-Script
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "places-test-cache-$PID"

function Invoke-Places($name, $address, $jumps, $more = @(), $run = @("--steps", "900")) {
  if ($jumps) { $env:PEGASUS_JUMP = $jumps }
  if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process -FilePath $exe -ArgumentList (@("--no-audio", "--world", $address) + $run + $more) -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_JUMP, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  @(Get-Content "$out\$name.log")
}

$a = Invoke-Places "address" "tools/fixtures/places.ddd#pier" "lodge,pier"
# (the imported pier's path has its file's name; the address names it by its own)
Check "the address opened at the pier" ([bool]($a -match "the person arrives at 'places-far.pier' \(60"))
Check "both waypoints are listed, the imported one too" ([bool]($a -match "lists 2 places: 'The lodge' \(lodge\) 'The pier' \(places-far.pier\)"))
Check "a jump reached the lodge and one came back" (@($a -match "player: jumped").Count -eq 2 -and [bool]($a -match "the person arrives at 'lodge' \(0") -and @($a -match "the person arrives at 'places-far.pier'").Count -ge 2)
Check "with the world read once" (@($a -match "loader: world .*places.ddd: \d+ parts").Count -eq 1)

$o = Invoke-Places "oldaddress" "tools/fixtures/places.ddd#arrivals.pier" $null    # W716: old word, goes
Check "an address written for the old arrivals folder still opens at the pier" ([bool]($o -match "the person arrives at 'places-far.pier' \(60"))    # W716: old word, goes

$u = Invoke-Places "unknown" "tools/fixtures/places.ddd#nowhere" $null
Check "an unknown name is told, and the person stays at the first" ([bool]($u -match "no waypoint named 'nowhere': the person is at the first one"))

$t = Invoke-Places "twin" "tools/fixtures/places-twin.ddd#pier" $null
Check "a short name that fits two places is told when someone arrives, at the first" ([bool]($t -match "the name 'pier' fits both places-far.pier and places-twin-far.pier") -and [bool]($t -match "the person arrives at 'places-far.pier' \(60"))
Check "a name that fits one place is told nothing" (@($a -match "fits both").Count -eq 0)

$d = Invoke-Places "portal" "tools/fixtures/places-door.ddd" $null @("--no-proximity", "--cross-at", "60")
Check "a portal led to the waypoint it names" ([bool]($d -match "the person arrives at 'places-far.pier' \(60"))

# a thing held when the person jumps: the grip takes the block at the lodge and keeps it, and the jump comes six seconds later
# (the script's end quits the program; a headless run has no rays, so this one opens an away window)
Set-Content "$out\grip.drive" @('wait 2000', 'aim at 0 120 350', 'grip down', 'wait 9000')
$env:PEGASUS_XR_SIM = "$out\grip.drive"
$g = Invoke-Places "grip" "tools/fixtures/places-grab.ddd" ",,,,,pier" @() @()
Remove-Item Env:PEGASUS_XR_SIM
$letGo = ($g | Select-String "sim: let go of .*block" | Select-Object -First 1).LineNumber
$jumped = ($g | Select-String "the person arrives at 'pier'" | Select-Object -First 1).LineNumber
Check "what the hand held was let go, and then the person jumped" ($letGo -and $jumped -and $letGo -lt $jumped)

# a doorway opened to another world (which is made late, so it is still being prepared) closes before a jump
$testPerson = $env:PEGASUS_BROWSER_FILE
$env:PEGASUS_BROWSER_FILE = "$out\door-person.txt"
Set-Content $env:PEGASUS_BROWSER_FILE @("bookmark tools/fixtures/portalb.ddd")
$env:PEGASUS_DOOR_AT = "20"
$env:PEGASUS_DOOR_SLOW = "8000"
$w = Invoke-Places "doorway" "tools/fixtures/places.ddd#pier" "lodge"
Remove-Item Env:PEGASUS_DOOR_AT, Env:PEGASUS_DOOR_SLOW
$env:PEGASUS_BROWSER_FILE = $testPerson      # W490: back to the test's own person file, never unset
$closed = ($w | Select-String "the doorway closes: the person jumps" | Select-Object -First 1).LineNumber
$jumped = ($w | Select-String "player: jumped" | Select-Object -First 1).LineNumber
Check "a doorway was open" ([bool]($w -match "a doorway opens to tools/fixtures/portalb.ddd"))
Check "it closed, and then the person jumped" ($closed -and $jumped -and $closed -lt $jumped)

# in a window, as a person does it: a doorway chosen on the portal's page (Ctrl+L), then, while it is being prepared, this
# world's address with a place typed there; then another such address typed in the menu's own address field. The fade is
# made long, so the middle picture is taken while it is dark
$fixtures = (Join-Path $PSScriptRoot 'fixtures') -replace '\\', '/'
Set-Content "$out\fade.drive" @(
  'wait-log arrival: all parts drawn', 'wait 500', 'key ctrl-l', 'wait-log browser: portal opened', 'wait 400',
  "type $fixtures/portalb.ddd", 'wait 300', 'key enter', 'wait-log a doorway opens to', 'wait 500', 'shot before.bmp',
  'key ctrl-l', 'wait 500', "type $fixtures/places.ddd#lodge", 'wait 300', 'key enter',
  'wait-log player: jumped', 'shot middle.bmp', 'wait 4500', 'shot after.bmp',
  'key esc', 'wait 800', 'key ctrl-l', 'wait 500', "type $fixtures/places.ddd#pier", 'wait 300', 'key enter',
  'wait 8000')
# (20 s: the second address is typed, at some 80 ms a key, while the far world is still not started)
$windowEnv = @{ PEGASUS_DOOR_SLOW = '20000'; PEGASUS_JUMP_FADE_MS = '3000' }
if ($Mutant) { $windowEnv.PEGASUS_MUTANT = $Mutant }
# a second window: the far world is loaded and the doorway stands open when the address is typed
Set-Content "$out\open.drive" @(
  'wait-log arrival: all parts drawn', 'wait 500', 'key ctrl-l', 'wait-log browser: portal opened', 'wait 400',
  "type $fixtures/portalb.ddd", 'wait 300', 'key enter', 'wait-log player: zone 1 lists', 'wait 2000',
  'key ctrl-l', 'wait 500', "type $fixtures/places.ddd#pier", 'wait 300', 'key enter',
  'wait-log player: jumped', 'wait 1000')
$openEnv = @{}
if ($Mutant) { $openEnv.PEGASUS_MUTANT = $Mutant }
$r = Run-Script @(
  @{ Name = 'fade'; World = "$fixtures/places.ddd#pier"; Script = "$out\fade.drive"; Env = $windowEnv }
  @{ Name = 'open'; World = "$fixtures/places.ddd"; Script = "$out\open.drive"; Env = $openEnv })
function Get-LineNumber($log, $pattern) { (Select-String -Path $log -Pattern $pattern | Select-Object -First 1).LineNumber }
$l = $r['fade'].Log
$closed = Get-LineNumber $l "the doorway closes: the person jumps"
$jumped = Get-LineNumber $l "player: jumped"
Check "a typed address with a place closed the doorway being prepared, and then jumped" ($closed -and $jumped -and $closed -lt $jumped -and (Lines $l 'player: zone 1 started').Count -eq 0 -and (Lines $l "the person arrives at 'lodge'").Count -ge 1)
$o = $r['open'].Log
$ready = Get-LineNumber $o "player: zone 1 lists"
$closed = Get-LineNumber $o "the doorway closes: the person jumps"
$jumped = Get-LineNumber $o "player: jumped"
Check "one closed an open doorway whose world was loaded, and then jumped" ($ready -and $closed -and $jumped -and $ready -lt $closed -and $closed -lt $jumped)
Check "one typed in the menu's address field jumped too, with the world read once" ((Lines $l 'player: jumped').Count -eq 2 -and (Lines $l "the person arrives at 'places-far.pier'").Count -ge 2 -and (Lines $l 'loader: world .*places\.ddd: \d+ parts').Count -eq 1)

# the mean brightness of a picture, 0 to 255 (-1: there is none), from every eighth pixel each way
Add-Type -AssemblyName System.Drawing
function Get-Brightness($path) {
  if (-not (Test-Path $path)) { return -1 }
  $b = [Drawing.Bitmap]::new($path)
  $sum = 0.0; $n = 0
  for ($y = 4; $y -lt $b.Height; $y += 8) { for ($x = 4; $x -lt $b.Width; $x += 8) { $c = $b.GetPixel($x, $y); $sum += ($c.R + $c.G + $c.B) / 3; $n++ } }
  $b.Dispose()
  $sum / $n
}
$bright = foreach ($shot in 'before', 'middle', 'after') { Get-Brightness "$out\fade\$shot.bmp" }
Write-Host ("     brightness before, middle, after the jump: {0:N1} {1:N1} {2:N1}" -f $bright[0], $bright[1], $bright[2])
Check "the view is dark in the middle of the jump and bright again after it" ($bright[0] -gt 40 -and $bright[1] -ge 0 -and $bright[1] -lt $bright[0] / 4 -and $bright[2] -gt $bright[0] / 2)

Write-Host "$fail failure(s)"
exit $fail

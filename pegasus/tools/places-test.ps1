# Covers: pegasus/src/playeractor.cone, pegasus/src/pegasus.cone, pegasuscore/src/simactor.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/messages.cone, pegasus/tools/fixtures/places.ddd, pegasus/tools/fixtures/places-far.ddd, pegasus/tools/fixtures/places-door.ddd
# Named places: an address "x.ddd#arrivals.name" opens at that arrival; a name the world has not lands at the first
# one, with a line in the log; a jump moves the person there and back with no second load; a portal leads to the arrival
# it names; a jump closes a doorway that is open or being prepared.
# Usage: places-test.ps1 [-Mutant place-ignored]   (with a mutant the test must FAIL)     Build first: pegasus (release).
param([string]$Mutant = "")
$pg = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')
$exe = Join-Path $pg "build\release\pegasus.exe"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "places-test-cache-$PID"
$out = Join-Path $pg "build\run-places$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

function Invoke-Places($name, $address, $jumps, $more = @()) {
  if ($jumps) { $env:PEGASUS_JUMP = $jumps }
  if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process -FilePath $exe -ArgumentList (@("--no-audio", "--world", $address, "--steps", "900") + $more) -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_JUMP, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  @(Get-Content "$out\$name.log")
}

$a = Invoke-Places "address" "tools/fixtures/places.ddd#arrivals.pier" "lodge,arrivals.pier"
# (the imported pier's path has its file's name; the address names it by its own)
Check "the address opened at the pier" ([bool]($a -match "the person arrives at 'arrivals.places-far.pier' \(60"))
Check "both arrivals are listed, the imported one too" ([bool]($a -match "lists 2 places: 'The lodge' \(arrivals.lodge\) 'The pier' \(arrivals.places-far.pier\)"))
Check "a jump reached the lodge and one came back" (@($a -match "player: jumped").Count -eq 2 -and [bool]($a -match "the person arrives at 'arrivals.lodge' \(0") -and @($a -match "the person arrives at 'arrivals.places-far.pier'").Count -ge 2)
Check "with the world read once" (@($a -match "loader: world .*places.ddd: \d+ parts").Count -eq 1)

$u = Invoke-Places "unknown" "tools/fixtures/places.ddd#arrivals.nowhere" $null
Check "an unknown name is told, and the person stays at the first" ([bool]($u -match "no arrival named 'arrivals.nowhere': the person is at the first one"))

$d = Invoke-Places "portal" "tools/fixtures/places-door.ddd" $null @("--no-proximity", "--cross-at", "60")
Check "a portal led to the arrival it names" ([bool]($d -match "the person arrives at 'arrivals.places-far.pier' \(60"))

# a doorway opened to another world (which is made late, so it is still being prepared) closes before a jump
$testPerson = $env:PEGASUS_BROWSER_FILE
$env:PEGASUS_BROWSER_FILE = "$out\door-person.txt"
Set-Content $env:PEGASUS_BROWSER_FILE @("bookmark tools/fixtures/portalb.ddd")
$env:PEGASUS_DOOR_AT = "20"
$env:PEGASUS_DOOR_SLOW = "8000"
$w = Invoke-Places "doorway" "tools/fixtures/places.ddd#arrivals.pier" "lodge"
Remove-Item Env:PEGASUS_DOOR_AT, Env:PEGASUS_DOOR_SLOW
$env:PEGASUS_BROWSER_FILE = $testPerson      # W490: back to the test's own person file, never unset
$closed = ($w | Select-String "the doorway closes: the person jumps" | Select-Object -First 1).LineNumber
$jumped = ($w | Select-String "player: jumped" | Select-Object -First 1).LineNumber
Check "a doorway was open" ([bool]($w -match "a doorway opens to tools/fixtures/portalb.ddd"))
Check "it closed, and then the person jumped" ($closed -and $jumped -and $closed -lt $jumped)

Write-Host "$fail failure(s)"
exit $fail

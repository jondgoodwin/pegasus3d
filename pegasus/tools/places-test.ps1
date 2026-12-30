# Covers: pegasus/src/playeractor.cone, pegasus/src/pegasus.cone, pegasuscore/src/simactor.cone, pegasuscore/src/worldimage.cone, pegasus/tools/fixtures/places.ddd
# Named places (Job A): an address "x.ddd#arrivals.name" opens at that arrival; a name the world has not lands at the first
# one, with a line in the log; a jump moves the person there and back with no second load.
# Usage: places-test.ps1 [-Mutant place-ignored]   (with a mutant the test must FAIL)     Build first: pegasus (release).
param([string]$Mutant = "")
$pg = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')
$exe = Join-Path $pg "build\release\pegasus.exe"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "places-test-cache-$PID"
$out = Join-Path $pg "build\run-places"
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

function Invoke-Places($name, $address, $jumps) {
  if ($jumps) { $env:PEGASUS_JUMP = $jumps }
  if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process -FilePath $exe -ArgumentList @("--no-audio", "--world", $address, "--steps", "600") -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_JUMP, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  @(Get-Content "$out\$name.log")
}

$a = Invoke-Places "address" "tools/fixtures/places.ddd#arrivals.pier" "lodge,arrivals.pier"
Check "the address opened at the pier" ([bool]($a -match "the person arrives at 'arrivals.pier' \(60"))
Check "both arrivals are listed, the imported one too" ([bool]($a -match "lists 2 places: 'The lodge' \(arrivals.lodge\) 'The pier' \(arrivals.pier\)"))
Check "a jump reached the lodge and one came back" (@($a -match "player: jumped").Count -eq 2 -and [bool]($a -match "the person arrives at 'arrivals.lodge' \(0") -and @($a -match "the person arrives at 'arrivals.pier'").Count -ge 2)
Check "with the world read once" (@($a -match "loader: world .*places.ddd: \d+ parts").Count -eq 1)

$u = Invoke-Places "unknown" "tools/fixtures/places.ddd#arrivals.nowhere" $null
Check "an unknown name is told, and the person stays at the first" ([bool]($u -match "no arrival named 'arrivals.nowhere': the person is at the first one"))

Write-Host "$fail failure(s)"
exit $fail

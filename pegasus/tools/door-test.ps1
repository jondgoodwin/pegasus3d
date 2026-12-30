# Covers: pegasus/src/playeractor.cone, pegasus/src/chrome.cone, pegasus/tools/fixtures/portala.ddd, pegasus/tools/fixtures/portalb.ddd
# Doorway test (W322): a headless browser opens the portal, chooses a marked local world and walks through the doorway.
# R: the person arrives at the place remembered for that world (3.0, 2.0 m), not at its arrival point (0, 6.0 m).
# H: with the world made 3 s late (PEGASUS_DOOR_SLOW), stepping in holds the person until it is ready.
# Usage: door-test.ps1 [-Mutant resume-at-arrival|door-lets-in-early]   (with a mutant the test must FAIL)
# Build first: pegasus (release).
param([string]$Mutant = "")
$pg = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$testPerson = $env:PEGASUS_BROWSER_FILE
$exe = Join-Path $pg "build\release\pegasus.exe"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "door-test-cache-$PID"
$out = Join-Path $pg "build\run-door$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

function Invoke-Door($name, $slowMs) {
  $env:PEGASUS_BROWSER_FILE = "$out\$name-person.txt"
  Set-Content $env:PEGASUS_BROWSER_FILE @("bookmark tools/fixtures/portalb.ddd", "place 3000 0 2000 0 tools/fixtures/portalb.ddd")
  $env:PEGASUS_DOOR_AT = "60"
  if ($slowMs -gt 0) { $env:PEGASUS_DOOR_SLOW = "$slowMs" }
  if ($Mutant -ne "") { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process -FilePath $exe -ArgumentList @("--no-audio", "--world", "tools/fixtures/portala.ddd", "--steps", "900") -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(120000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_DOOR_AT, Env:PEGASUS_DOOR_SLOW, Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $env:PEGASUS_BROWSER_FILE = $testPerson      # W490: back to the test's own person file (testenv.ps1), never unset: unset is the person's own
  @(Get-Content "$out\$name.log")
}

# Whether the lines say the person arrived within half a metre of (x, z) cm
function Test-Arrived($lines, $x, $z) {
  $m = $lines | Select-String "door run: arrived, feet (-?\d+) (-?\d+) cm" | Select-Object -First 1
  if (-not $m) { return $false }
  [Math]::Abs([int]$m.Matches[0].Groups[1].Value - $x) -le 50 -and [Math]::Abs([int]$m.Matches[0].Groups[2].Value - $z) -le 50
}

$r = Invoke-Door "resume" 0
Check "a doorway opened to the marked world" ([bool]($r -match "a doorway opens to tools/fixtures/portalb.ddd"))
Check "the person went through it" ([bool]($r -match "through the doorway"))
Check "and arrived at the remembered place" (Test-Arrived $r 300 200)

$h = Invoke-Door "held" 3000
$stepped = ($h | Select-String "stepped into the doorway" | Select-Object -First 1).LineNumber
$through = ($h | Select-String "through the doorway" | Select-Object -First 1).LineNumber
$crossed = $h | Select-String "player: crossing to tools/fixtures/portalb.ddd" | Select-Object -First 1
Check "the person stepped in, then went through" ($stepped -and $through -and $stepped -lt $through)
Check "only once the world was ready" ($crossed -and $crossed.Line -match ", ready\)")

Write-Host "$fail failure(s)"
exit $fail

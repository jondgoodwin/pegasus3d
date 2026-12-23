# W319, driven headless: the strip's stop and Back. Each stop case has a mutant that must fail it.
#   pwsh pegasus\strip-test.ps1        (after pegasus\build.ps1)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. "$PSScriptRoot\tools\testenv.ps1"   # W408: the test window stays off the screen
$env:PATH = "C:\libs\SDL3-3.4.16\lib\x64;$env:PATH"
$out = Join-Path $env:TEMP "pegasus-strip-test"
New-Item -ItemType Directory -Force $out | Out-Null
$env:PEGASUS_BROWSER_FILE = Join-Path $out "person.txt"
$bad = 0

function Invoke-Case($name, $vars, $more) {
  Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
  foreach ($k in $vars.Keys) { Set-Item "env:$k" $vars[$k] }
  try { $text = & .\build\release\pegasus.exe --world tools/fixtures/portala.ddd --cross-at 60 --steps 900 @more 2>&1 | Out-String }
  finally { foreach ($k in $vars.Keys) { Remove-Item "env:$k" } }
  Set-Content (Join-Path $out "$name.log") $text
  $text
}

# The person stays in the first world, and none of the second world's keys stay resident (the first world alone has 80)
function Test-Stayed($text) {
  # (a stop that comes before the crossing has begun building says "stopped before it began", one after says "cancelled ... zone 0 again": both leave the person here)
  ($text -match 'the person is in zone 0 again' -or $text -match 'the crossing is stopped before it began; the person stays') -and $text -notmatch 'the person inhabits zone' -and $text -match '\b80 keys resident'
}

function Confirm-Case($name, $ok) {
  if ($ok) { "strip-test ${name}: ok" } else { "strip-test ${name}: FAILED"; $script:bad = 1 }
}

$held = @{ PEGASUS_HOLD_ADMIT = '1'; PEGASUS_STOP_AT = '1' }
Confirm-Case 'stop, prepared' (Test-Stayed (Invoke-Case 'stop' $held @()))
Confirm-Case 'stop, while building' (Test-Stayed (Invoke-Case 'early' $held @('--no-proximity')))
Confirm-Case 'mutant stop-does-nothing fails it' (-not (Test-Stayed (Invoke-Case 'mut-stop' ($held + @{ PEGASUS_MUTANT = 'stop-does-nothing' }) @())))
# The far world's builds are held (PEGASUS_HOLD_FAR_BUILDS_MS, test only: without it they finish within 25 ms of a warm mesh cache, before
# the stop lands), so the stop comes first; the retired world must then deliver nothing, which its resident key count shows. The mutant
# retired-world-delivers lets the held builds run on and deliver.
# (no proximity: the far world is fetched at the mouth, step 709; the stop at 730 falls inside the 1.5 s hold, after the world was opened)
$slow = @{ PEGASUS_HOLD_ADMIT = '1'; PEGASUS_STOP_AT = '730'; PEGASUS_HOLD_FAR_BUILDS_MS = '1500' }
Confirm-Case 'stop, far builds held: the retired world delivers nothing' (Test-Stayed (Invoke-Case 'retired' $slow @('--no-proximity')))
Confirm-Case 'mutant retired-world-delivers fails it' (-not (Test-Stayed (Invoke-Case 'mut-retired' ($slow + @{ PEGASUS_MUTANT = 'retired-world-delivers' }) @('--no-proximity'))))
$back = Invoke-Case 'back' @{ PEGASUS_BACK_AT = '120' } @()
Confirm-Case 'back crosses to the first world, where the person left it' ($back -match 'back to where the person left' -and $back -match 'travels to tools/fixtures/portala\.ddd' -and $back -match 'inhabits zone 2')
"logs in $out"
exit $bad

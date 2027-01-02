# Covers: pegasuscore/src/simactor.cone, pegasus/src/xrhands.cone, pegasus/src/playeractor.cone
# Sim gives `nearby(visitors, ...)` the person's body and, from a headset, each hand (W790); the sim cases in --checks hand
# the rules their visitors themselves, so they don't see this wiring.
#   pwsh tools\nearby-visitors-test.ps1
# A world of small parts that each ask for a visitor from a place of their own and send a verb no part answers when one is
# there, run once on the desktop and once as a headset (PEGASUS_XR_SIM) whose controllers are held still at places:
#   body  beside the person's body: told in both runs
#   far   nowhere near: never told
#   right, left  inside the 6 cm sphere of that hand: told only in the headset's run
# Prints PASS or FAIL for each; exit 0 only if all passed.
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg 'build\release\pegasus.exe'
if (-not (Test-Path $exe)) { Write-Output "FAIL: $exe is missing: build it first"; exit 1 }

$tmp = Join-Path $env:TEMP "nearby-visitors-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'person.txt'
$world = Join-Path $tmp 'seen.ddd'
Set-Content -Path $world -Value @'
world seen {
  folder materials { material stone: matte(srgb(140, 140, 135)); }
  part body: box(width: 0.01, height: 0.01, depth: 0.01), material: materials.stone, at: (0.5, 0.8, 5) {
    on step(dt: duration) { each v in nearby(visitors, within: 30 cm) { self.sawBody(); } }
  }
  part far: box(width: 0.01, height: 0.01, depth: 0.01), material: materials.stone, at: (0, 1, -20) {
    on step(dt: duration) { each v in nearby(visitors, within: 1 m) { self.sawFar(); } }
  }
  part right: box(width: 0.01, height: 0.01, depth: 0.01), material: materials.stone, at: (0.3, 1.2, 4.2) {
    on step(dt: duration) { each v in nearby(visitors, within: 1 mm) { self.sawRight(); } }
  }
  part left: box(width: 0.01, height: 0.01, depth: 0.01), material: materials.stone, at: (-0.3, 1.2, 4.2) {
    on step(dt: duration) { each v in nearby(visitors, within: 1 mm) { self.sawLeft(); } }
  }
  waypoint start, at: (0, 0, 5), facing: (0, 0, -1);
}
'@
$script = Join-Path $tmp 'hands.xrsim'
Set-Content -Path $script -Value @'
wait 500
handat right 30 -40 80 0 0 0
handat left -30 -40 80 0 0 0
wait 4000
'@
$ok = $true
function Invoke-Seen($name, $headset, $steps) {
  $out = Join-Path $tmp "$name.log"
  if ($headset) { $env:PEGASUS_XR_SIM = $script } else { Remove-Item Env:PEGASUS_XR_SIM -ErrorAction SilentlyContinue }
  # a headset's run ends when its script does; the desktop's after $steps steps
  $more = if ($headset) { @() } else { @('--steps', "$steps") }
  $p = Start-Process -NoNewWindow -PassThru -FilePath $exe -ArgumentList (@('--world', "`"$world`"", '--no-audio') + $more) `
    -WorkingDirectory $pg -RedirectStandardOutput $out -RedirectStandardError "$out.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "FAIL: the $name run did not finish in 120 s"; $script:ok = $false }
  Remove-Item Env:PEGASUS_XR_SIM -ErrorAction SilentlyContinue
  @(Get-Content $out -ErrorAction SilentlyContinue)
}
function Test-Told($run, $told, $part, $verb, $want) {
  $n = @($told | Where-Object { $_ -match "unknown message '$verb' sent by $part to $part" }).Count
  if (($n -gt 0) -eq $want) { Write-Host "PASS: $run`: '$verb' told: $want" }
  else { Write-Host "FAIL: $run`: '$verb' told $n times, want told: $want"; $script:ok = $false }
}
$desk = Invoke-Seen 'desktop' $false 240
Test-Told 'desktop' $desk 'body' 'sawBody' $true
Test-Told 'desktop' $desk 'far' 'sawFar' $false
Test-Told 'desktop' $desk 'right' 'sawRight' $false
Test-Told 'desktop' $desk 'left' 'sawLeft' $false
$head = Invoke-Seen 'headset' $true 600
Test-Told 'headset' $head 'body' 'sawBody' $true
Test-Told 'headset' $head 'far' 'sawFar' $false
Test-Told 'headset' $head 'right' 'sawRight' $true
Test-Told 'headset' $head 'left' 'sawLeft' $true
if (-not $ok) { $head | Select-Object -Last 30 }
if ($ok) { Remove-Item -Recurse -Force $tmp; Write-Output 'nearby-visitors-test: all passed'; exit 0 }
Write-Output "nearby-visitors-test: failed (logs in $tmp)"
exit 1

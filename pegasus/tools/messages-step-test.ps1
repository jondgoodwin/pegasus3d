# Covers: pegasuscore/src/simactor.cone
# Sim's own step delivers messages (W590; the sim cases in --checks call SimRules directly, so they don't see Sim's wiring).
#   pwsh tools\messages-step-test.ps1
# A world whose part sends, from `on created()` and from `on entered(zone, by:)` of a zone around the arrival, a verb no part
# answers: each is told in one line, which only happens if Sim runs the queue in its react phase and senses who is inside.
# Prints PASS or FAIL for each; exit 0 only if both passed.
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg 'build\release\pegasus.exe'
if (-not (Test-Path $exe)) { Write-Output "FAIL: $exe is missing: build it first"; exit 1 }

$tmp = Join-Path $env:TEMP "messages-step-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$world = Join-Path $tmp 'steps.ddd'
Set-Content -Path $world -Value @'
world steps {
  folder materials { material stone: matte(srgb(140, 140, 135)); }
  part bell: box(width: 1, height: 1, depth: 1), material: materials.stone, at: (0, 0, 0) {
    zone porch: sphere(radius: 3 m), at: (0, 1, 5);
    on created() { self.greet(); }
    on entered(porch, by: v) { self.welcome(); }
  }
  folder arrivals { arrival start, at: (0, 0, 5), facing: (0, 0, -1); }
}
'@
$out = Join-Path $tmp 'out.log'
$p = Start-Process -NoNewWindow -PassThru -FilePath $exe -ArgumentList '--world', "`"$world`"", '--steps', '30', '--no-audio' `
  -WorkingDirectory $pg -RedirectStandardOutput $out -RedirectStandardError "$out.err"
$null = $p.Handle
if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Output 'FAIL: pegasus did not finish in 120 s' }
$told = @(Get-Content $out -ErrorAction SilentlyContinue)
$ok = $true
foreach ($verb in 'greet', 'welcome') {
  $lines = @($told | Where-Object { $_ -match "unknown message '$verb' sent by bell to bell" })
  if ($lines.Count -eq 1) { Write-Output "PASS: $($lines[0])" }
  else { $ok = $false; Write-Output "FAIL: $($lines.Count) lines for '$verb', want 1" }
}
if (-not $ok) { $told | Select-Object -Last 20 }
Remove-Item -Recurse -Force $tmp
if ($ok) { Write-Output 'messages-step-test: all passed'; exit 0 }
exit 1

# Covers: pegasus/src/strip.cone, pegasus/src/inputmap.cone, pegasus/src/surface.cone, pegasus/src/theme.cone, pegasus/src/drive.cone, pegasus/src/pegasus.cone
# Covers: pegasus/tools/drive-lib.ps1, pegasus/tools/drive/click.drive, pegasus/tools/drive/esc.drive, pegasus/tools/drive/fullview.drive, pegasus/tools/drive/look.drive, pegasus/tools/drive/reserved.drive, pegasus/tools/fixtures/clicks*.ddd, pegasus/tools/fixtures/first.ddd
# W333: the shell driven in real windows (pegasus.exe): full view, Esc, the right-drag look, the cursor's click, the reserved inputs.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-shell-test.ps1 [-Mutants]
# -Mutants adds the runs broken on purpose (pointer-captured, pick-centre), which the test must see. A merge does not run them: whoever
# changes this test runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$out = Join-Path (Split-Path -Parent $PSScriptRoot) 'build\drive-shell'
. (Join-Path $PSScriptRoot 'testenv.ps1')
. (Join-Path $PSScriptRoot 'drive-lib.ps1')

$first = 'tools\fixtures\first.ddd'
$clicks = Join-Path $here 'fixtures\clicks.ddd'
$fullview = "$here\drive\fullview.drive"
$esc = "$here\drive\esc.drive"
$look = "$here\drive\look.drive"
$click = "$here\drive\click.drive"
$reserved = "$here\drive\reserved.drive"
$windows = @(
  @{ Name = 'fullview'; World = $first; Script = $fullview }
  @{ Name = 'esc'; World = $first; Script = $esc }
  @{ Name = 'look'; World = $first; Script = $look }
  @{ Name = 'click'; World = $clicks; Script = $click }
  @{ Name = 'reserved'; World = $first; Script = $reserved; Env = @{ PEGASUS_INPUT_WORLD = 'key.escape=world.x;key.f11=world.x;primary=world.jump' } }
)
if ($Mutants) {
  # (their wait-logs give up after 60 s and the run is stopped)
  $windows += @{ Name = 'look-mutant'; World = $first; Script = $look; Broken = $true; Env = @{ PEGASUS_MUTANT = 'pointer-captured' } }
  $windows += @{ Name = 'click-mutant'; World = $clicks; Script = $click; Broken = $true; Env = @{ PEGASUS_MUTANT = 'pick-centre' } }
}
$r = Run-Script $windows

$l = $r['fullview'].Log
Check 'fullview: shot 0 is 1280x720' ((Lines $l 'fullview-0-normal.bmp \(1280x720\)').Count -eq 1)
Check 'fullview: F11 went to full view' ((Lines $l 'shell: full view on').Count -eq 1)
Check 'fullview: Esc left full view' ((Lines $l 'shell: esc does [34]') -join ',' -match 'does 4')
Check 'fullview: the window is 1280x720 again' ((Lines $l 'fullview-4-back.bmp \(1280x720\)').Count -eq 1)
# the line shows, then fades: the shots 1 and 2 differ in the line's box (top centre), shot 2 matches the world only
Add-Type -AssemblyName System.Drawing
function Box-Sum($file) {
  $b = [System.Drawing.Bitmap]::FromFile($file); $s = 0
  for ($x = 760; $x -lt 1160; $x += 4) { for ($y = 24; $y -lt 80; $y += 4) { $c = $b.GetPixel($x, $y); $s += $c.R + $c.G + $c.B } }
  $b.Dispose(); $s
}
$a = Box-Sum (Join-Path $out 'fullview\fullview-1-line.bmp'); $b2 = Box-Sum (Join-Path $out 'fullview\fullview-2-faded.bmp')
Check 'fullview: the line is drawn, then gone after its fade' ($a -ne $b2)

$l = $r['esc'].Log
Check 'esc: the menu opens, then closes (in that order)' ((Lines $l 'shell: (menu open|menu shut)') -join ',' -match 'menu open.*menu shut')
Check 'esc: the first Esc is 5 (open), the second 2 (close)' ((Lines $l 'shell: esc does') -join ',' -match 'does 5.*does 2')
# W407: the mouse stays free. Motion with no button held does not turn (the yaw in the step lines stays 0 up to "look on"); a right-drag does, and the release gives it back.
# (The shots are not compared by hash: the scene itself moves a little.)
function Yaws($log, $stopAt) {
  $y = @()
  foreach ($line in (Get-Content $log)) { if ($stopAt -and $line -match $stopAt) { break }; if ($line -match '^step \d+ feet .* yaw (-?[\d.]+)') { $y += [double]$Matches[1] } }
  $y
}
$l = $r['look'].Log
$free = @(Yaws $l 'shell: look on')
Check 'look: free motion did not turn the view (yaw 0 until the look began)' ($free.Count -ge 2 -and @($free | Where-Object { $_ -ne 0 }).Count -eq 0)
Check 'look: the right-drag turned it' (@(Yaws $l $null | Where-Object { $_ -ne 0 }).Count -ge 1)
Check 'look: the look began and ended' ((Lines $l 'shell: look (on|off)') -join ',' -match 'look on.*look off')
$l = $r['click'].Log
Check 'click: the left box, away from the centre, was pressed' ((Lines $l 'lift by \(0\.000, 0\.010, 0\.000\)').Count -ge 1)
Check 'click: the right box was pressed' ((Lines $l 'lift by \(0\.000, 0\.020, 0\.000\)').Count -ge 1)
$l = $r['reserved'].Log
Check 'reserved: the world was refused Esc' ((Lines $l 'input: refused: key.escape is a reserved input').Count -eq 1)
Check 'reserved: and F11 (not a slot)' ((Lines $l 'input: refused: key.f11').Count -eq 1)
Check 'reserved: a slot was bound' ((Lines $l 'input: the world binds primary').Count -eq 1)
Check 'reserved: Esc and F11 still did the shell''s' ((Lines $l 'shell: (esc does|full view)') -join ',' -match 'does 5.*does 2.*full view on.*does 4')
if ($Mutants) {
  Check 'look MUTANT pointer-captured: free motion turned the view, and the test sees it' (@(Yaws $r['look-mutant'].Log $null | Where-Object { $_ -ne 0 }).Count -ge 1)
  Check 'click MUTANT pick-centre: the run does not press the boxes (the test sees it)' ((Lines $r['click-mutant'].Log '^sim: step .*lift by').Count -eq 0)
}
Finish-Test

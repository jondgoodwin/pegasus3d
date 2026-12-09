# W333: the shell driven in a real window by injected SDL events (--drive, tools\drive\*.drive). Runs each script, reads the result from the log.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-test.ps1     (opens a real 1280x720 window for each script)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Run-Script($name, $world, $extra) {
  $log = Join-Path $out "$name.log"
  $p = Start-Process $exe -ArgumentList (@('--no-audio', '--world', $world, '--drive', (Join-Path $here "drive\$name.drive"), '--drive-log', $log, '--drive-dir', $out) + $extra) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $name" }
  Check "$name ran to its end" ((Test-Path $log) -and (Select-String -Path $log -Pattern 'drive: done' -Quiet) -and $p.ExitCode -eq 0)
  $log
}
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }

$l = Run-Script 'fullview' 'worlds\first.ddd' @()
Check 'fullview: shot 0 is 1280x720' ((Lines $l 'fullview-0-normal.bmp \(1280x720\)').Count -eq 1)
Check 'fullview: F11 went to full view' ((Lines $l 'shell: full view on').Count -eq 1)
Check 'fullview: Esc let the pointer go first, then left full view' ((Lines $l 'shell: esc does [34]') -join ',' -match 'does 3.*does 4')
Check 'fullview: the window is 1280x720 again' ((Lines $l 'fullview-4-back.bmp \(1280x720\)').Count -eq 1)
# the line shows, then fades: the shots 1 and 2 differ in the line's box (top centre), shot 2 matches the world only
Add-Type -AssemblyName System.Drawing
function Box-Sum($file) {
  $b = [System.Drawing.Bitmap]::FromFile($file); $s = 0
  for ($x = 760; $x -lt 1160; $x += 4) { for ($y = 24; $y -lt 80; $y += 4) { $c = $b.GetPixel($x, $y); $s += $c.R + $c.G + $c.B } }
  $b.Dispose(); $s
}
$a = Box-Sum (Join-Path $out 'fullview-1-line.bmp'); $b2 = Box-Sum (Join-Path $out 'fullview-2-faded.bmp')
Check 'fullview: the line is drawn, then gone after its fade' ($a -ne $b2)

$l = Run-Script 'esc' 'worlds\first.ddd' @()
Check 'esc: pointer released, then menu opens, then closes (in that order)' ((Lines $l 'shell: (pointer released|menu open|menu shut)') -join ',' -match 'pointer released.*menu open.*menu shut')
Check 'esc: the first Esc is 3 (release), the second 5 (open), the third 2 (close)' ((Lines $l 'shell: esc does') -join ',' -match 'does 3.*does 5.*does 2')
$l = Run-Script 'back' 'worlds\portala.ddd' @()
Check 'back: the person crossed to portalb' ((Lines $l 'player: crossing to').Count -ge 1)
Check 'back: the click on the strip went to Back (button 1)' ((Lines $l 'shell: strip button 1').Count -ge 1)
Check 'back: and the person came back to portala' ((Lines $l 'player: crossing to') -join ',' -match 'portalb.*portala')
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

# W450: a world opened from a local file follows the file. Run from anywhere:  pwsh -NoProfile -File pegasus\tools\watch-test.ps1
# 1. one run (a real window, --drive walks the person a little): a file written by another program (a temporary file renamed into place)
#    is shown within a second, in the same process, the person's feet and yaw as they were; a file that cannot be read is refused
#    and the world stays; the next good save reloads;
# 2. the browser's own write (the headset's grip-and-put-down, W443) does not reload;
# 3. --no-watch: a changed file is left alone.
# Stops what it starts; exit 0 only if every check passed.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$worlds = Join-Path $pg 'worlds'
$fixtures = Join-Path $worlds '..\tools\fixtures'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$tmp = Join-Path $env:TEMP "watch-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "PASS $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Lines($log, $pat) { if (Test-Path $log) { , @(Get-Content $log -ErrorAction SilentlyContinue | Where-Object { $_ -match $pat }) } else { , @() } }   # the comma keeps one line an array
function Save($path, $text) { $t = "$path.new"; [IO.File]::WriteAllText($t, $text); Move-Item -Force $t $path }   # as an editor does: a whole file renamed into place
# wait up to $ms for at least $n lines matching $pat; returns the milliseconds taken, or -1
function Wait-Lines($log, $pat, $n, $ms) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt $ms) { if ((Lines $log $pat).Count -ge $n) { return $sw.ElapsedMilliseconds }; Start-Sleep -Milliseconds 20 }
  -1
}
function Start-Run($log, $world, $extra) {
  Start-Process $exe -NoNewWindow -ArgumentList (@('--no-audio', '--world', $world, '--drive', (Join-Path $here 'drive\watch.drive'), '--drive-log', $log, '--drive-dir', $tmp) + $extra) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
}
$procs = @()
Push-Location $pg
try {
  $copy = Join-Path $tmp 'room.ddd'
  $orig = [IO.File]::ReadAllText((Join-Path $worlds 'room.ddd'))
  $moved = $orig.Replace('at: (0, 0, -8.1)', 'at: (0, 0, -7.9)')
  Check 'the test change is in the text' ($moved -ne $orig)

  # 1
  Copy-Item (Join-Path $worlds 'room.ddd') $copy
  $log = Join-Path $tmp 'a.log'
  $p = Start-Run $log $copy @(); $procs += $p
  Check 'the run is up and the person walked' ((Wait-Lines $log 'drive: ready' 1 120000) -ge 0)
  Start-Sleep -Milliseconds 1200
  Save $copy $moved
  $ms = Wait-Lines $log 'sim: the person is placed where they left' 1 5000
  Write-Host "     save to the world standing again: $ms ms (includes the 150 ms the file must hold still)"
  Check 'another program saved the file: the world was reloaded, within 1.5 s of the save' ($ms -ge 0 -and $ms -lt 1500)
  $said = Lines $log 'player: the world.s file changed'
  Check 'one reload said so' ($said.Count -eq 1)
  if ($said.Count -ge 1 -and (Lines $log 'sim: the person is placed where they left').Count -ge 1) {
    $a = [regex]::Match($said[0], 'stands at \(([-\d.e]+), ([-\d.e]+)\), yaw ([-\d.e]+)')
    $b = [regex]::Match((Lines $log 'sim: the person is placed where they left')[0], 'left \(([-\d.e]+), ([-\d.e]+)\), facing yaw ([-\d.e]+)')
    Check 'the person stands where they stood, facing the same way' ($a.Success -and $b.Success -and $a.Groups[1].Value -eq $b.Groups[1].Value -and $a.Groups[2].Value -eq $b.Groups[2].Value -and $a.Groups[3].Value -eq $b.Groups[3].Value)
    Write-Host "     before $($a.Value) ; after $($b.Value)"
    if (-not ($a.Success -and $b.Success)) { Write-Host "     said: $($said[0])"; Write-Host "     placed: $((Lines $log 'sim: the person is placed where they left')[0])" }
    Check 'the person is not at the arrival (the walk moved them)' ($a.Groups[2].Value -ne '0')
  }
  Check 'the same process is still the browser' (-not $p.HasExited)
  # a file that cannot be loaded: the world stays, and the person is told
  $before = (Lines $log 'sim: the person is placed where they left').Count
  # (the Loader is lenient: a bad part is dropped and the world still opens, with the problem banner; a toast is for a world it refuses whole,
  # such as one whose worldState pointer cannot be read)
  $movedText = $moved.TrimEnd()   # (W514: the world is a block, so the broken pointer goes in before its closing brace)
  Save $copy ($movedText.Substring(0, $movedText.Length - 1) + "  worldState(((`n}`n")
  $ms = Wait-Lines $log 'browser: toast: worldState could not be read' 1 5000
  Check 'a refused file: the toast names the Loader first error line' ($ms -ge 0)
  Write-Host ("     the toast came $ms ms after the save; log: " + ((Lines $log 'could not be joined|browser: toast') -join ' | '))
  Check 'a refused file: the world stays (same process, no second reload)' ((-not $p.HasExited) -and (Lines $log 'sim: the person is placed where they left').Count -eq $before)
  Save $copy $orig
  $ms = Wait-Lines $log 'sim: the person is placed where they left' ($before + 1) 5000
  Check 'the next good save reloads' ($ms -ge 0)
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }

  # 2: the browser's own write
  Copy-Item (Join-Path $worlds 'room.ddd') $copy -Force
  $sc = Join-Path $tmp 'grip.txt'
  Set-Content $sc @('wait 3000', 'aim at -240 50 -160', 'grip down', 'aim at -190 50 -150', 'wait 500', 'aim at -170 50 -140', 'wait 500', 'grip up', 'wait 2500', 'say moved', 'button y', 'wait 2500', 'say undone')
  $env:PEGASUS_XR_SIM = $sc
  $log = (& $exe --no-audio --world $copy 2>&1 | Out-String)
  Remove-Item Env:PEGASUS_XR_SIM
  Check 'own write: the move was written' (@($log -split "`n" | Where-Object { $_ -match 'sim: edit: .* and written' }).Count -eq 1)
  Check 'own write: the undo was written' (@($log -split "`n" | Where-Object { $_ -match 'the last move is undone' }).Count -eq 1)
  Check 'own write: neither made a reload' (@($log -split "`n" | Where-Object { $_ -match "the world.s file changed" }).Count -eq 0)

  # 3: --no-watch
  Copy-Item (Join-Path $worlds 'room.ddd') $copy -Force
  $log = Join-Path $tmp 'c.log'
  $p = Start-Run $log $copy @('--no-watch'); $procs += $p
  Check 'no-watch: the run is up' ((Wait-Lines $log 'drive: ready' 1 120000) -ge 0)
  Save $copy $moved
  Start-Sleep -Milliseconds 2000
  Check 'no-watch: the changed file is left alone' ((Lines $log "the world.s file changed").Count -eq 0)
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }

  # 4: going from one local world to another: the second world's file is taken as the world has it (nothing remembered of the first),
  # and a later save to it reloads once. (portala has a door to portalb in the same folder; --cross-at walks the person into it)
  $wd = Join-Path $tmp 'two'
  New-Item -ItemType Directory -Force $wd | Out-Null
  Copy-Item (Join-Path $fixtures 'portala.ddd') $wd
  Copy-Item (Join-Path $fixtures 'portalb.ddd') $wd
  $pb = Join-Path $wd 'portalb.ddd'
  $bText = [IO.File]::ReadAllText($pb)
  $bMoved = $bText.Replace('cap4: box(width: 1, height: 1, depth: 1), material: materials.glow, at: (0, 5.2, -22)', 'cap4: box(width: 1, height: 1, depth: 1), material: materials.glow, at: (0, 5.2, -21)')
  Check 'two worlds: the test change is in the text' ($bMoved -ne $bText)
  $log = Join-Path $tmp 'd.log'
  $p = Start-Process $exe -NoNewWindow -ArgumentList @('--no-audio', '--world', (Join-Path $wd 'portala.ddd'), '--cross-at', '60', '--drive', (Join-Path $here 'drive\watch-cross.drive'), '--drive-log', $log, '--drive-dir', $tmp) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $procs += $p
  Check 'two worlds: the person crossed into the second world' ((Wait-Lines $log 'player: the person inhabits zone 1' 1 120000) -ge 0)
  Start-Sleep -Milliseconds 3000
  Check 'two worlds: standing 3 s in the second world, its file is not taken for a change' ((Lines $log "the world.s file changed").Count -eq 0)
  Save $pb $bMoved
  $ms = Wait-Lines $log "the world.s file changed" 1 5000
  Check 'two worlds: a save to the second world reloads it' ($ms -ge 0)
  Start-Sleep -Milliseconds 2500
  Check 'two worlds: exactly one reload' ((Lines $log "the world.s file changed").Count -eq 1)
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($q in $procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
  foreach ($q in $procs) { $null = $q.WaitForExit(10000) }   # (gone before this script ends: merge-checks removes the .err file of this step at once)
  Pop-Location
}
if ($fail -eq 0) { Write-Host 'watch-test: all passed'; exit 0 } else { Write-Host "watch-test: $fail FAILED"; exit 1 }

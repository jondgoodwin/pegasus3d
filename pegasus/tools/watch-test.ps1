# Alone: it wants a saved file shown within 1.5 s
# Covers: pegasus/worlds/room.ddd, pegasus/src/playeractor.cone, pegasus/tools/drive/watch*.drive, pegasus/tools/shotdiff.py
# W450: a world opened from a local file follows the file. Run from anywhere:  pwsh -NoProfile -File pegasus\tools\watch-test.ps1
# 1. one run (a real window, --drive walks the person a little): a file written by another program (a temporary file renamed into place)
#    is shown within a second, in the same process, the person's feet and yaw as they were; a file that cannot be read is refused
#    and the world stays; the next good save reloads;
# 2. the browser's own write (the headset's grip-and-put-down, W443) does not reload;
# 3. --no-watch: a changed file is left alone;
# 4. a second world's file, after a crossing;
# 5. (W644) a world of several files and pictures: each file changed, two at once, an import added and taken away, a mistake and its
#    mending, a missing file then saved; 6. the menu's Reload reads the imported files again.
# PEGASUS_MUTANT=watch-main-only (only the main file watched, as before W644) must fail it.
# Stops what it starts; exit 0 only if every check passed.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$worlds = Join-Path $pg 'worlds'
$fixtures = Join-Path $worlds '..\tools\fixtures'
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
  # (the headset's grip drags only in Build, so the script turns building on first)
  Set-Content $sc @('wait 3000', 'menu', 'wait 800', 'aim menu You', 'pull', 'wait 800', 'aim menu Build this world', 'pull', 'wait 800', 'expect closed', 'aim at -240 50 -160', 'grip down', 'aim at -190 50 -150', 'wait 500', 'aim at -170 50 -140', 'wait 500', 'grip up', 'wait 2500', 'say moved', 'button y', 'wait 2500', 'say undone')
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

  # 5 (W644): a world in several files with pictures. The main file imports 'furniture' and 'lamps'; 'furniture' imports a third file
  # from another folder, parts\leg. Each change reloads once, is drawn (a shot after it differs) and leaves the person where they were
  $iw = Join-Path $tmp 'imp'
  New-Item -ItemType Directory -Force (Join-Path $iw 'main'), (Join-Path $iw 'parts') | Out-Null
  function Put($rel, $text) { Save (Join-Path $iw $rel) ($text.Replace("`r`n", "`n") + "`n") }
  function Png($rel, [int]$r, [int]$g, [int]$b) {
    $full = Join-Path $iw $rel
    python -I -c "import struct,sys,zlib`nw=h=8`nc=bytes(map(int,sys.argv[2:5]))`ndef ck(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))`nraw=(b'\0'+c*w)*h`nopen(sys.argv[1]+'.new','wb').write(b'\x89PNG\r\n\x1a\n'+ck(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+ck(b'IDAT',zlib.compress(raw))+ck(b'IEND',b''))" $full $r $g $b
    Move-Item -Force "$full.new" $full
  }
  function Box($name, $x, $colour, $height = 1) { "  part ${name}: box(width: 0.8, height: $height, depth: 0.4), at: ($x, 0, 0), material: matte(color($colour));" }
  function Sign($folder, $name, $picture, $x) {
    "  folder finishes$name { material face: [pbr(color: color(1, 1, 1), roughness: 1), textured(by: imageFile(`"$picture`"), size: 1 m)]; }`n  part ${name}: uvBox(box(width: 0.9, height: 1.2, depth: 0.1)), material: finishes$name.face, at: ($x, 0, -0.5);"
  }
  $mainText = "world imp {`n  part floor: box(width: 40, height: 0.1, depth: 40), at: (0, -0.1, 0), material: matte(color(0.4, 0.5, 0.4));`n  light sun: sunLight(direction: (0.2, 0.6, 0.75), color: color(1, 0.95, 0.88), lux: 70000 lux, castsShadow: true);`n  import `"furniture`";`n  import `"lamps`";`n$(Sign '' 'flag' 'flag.png' 2)`n  part card: box(width: 0.42, height: 0.3, depth: 0.024), material: matte(color(0.8, 0.8, 0.8)), at: (-0.7, 1.6, 2.5) {`n    portal(self, to: `"other.ddd`", as: card, title: `"Home`", preview: `"card.png`");`n  }`n  folder arrivals {`n    arrival start, at: (0, 0, 6), facing: (0, 0, -1);`n  }`n}"
  $table = "  import `"../parts/leg`";`n$(Box 'table' -2 '0.7, 0.2, 0.2')"
  $leg = "$(Box 'leg' -1 '0.2, 0.2, 0.7')`n$(Sign '' 'plank' 'wood.png' -3)"
  $lamp = Box 'lamp' 0.3 '0.9, 0.8, 0.2'
  Put 'main\world.ddd' $mainText
  Put 'main\furniture.ddd' $table
  Put 'main\lamps.ddd' $lamp
  Put 'main\extra.ddd' (Box 'extra' 1 '0.1, 0.8, 0.8')
  Put 'parts\leg.ddd' $leg
  Png 'main\flag.png' 200 30 30
  Png 'main\card.png' 200 200 30
  Png 'parts\wood.png' 30 160 30
  $step = 0
  $drive = Join-Path $tmp 'imp.drive'
  function Next-File($n) { Join-Path $tmp "step$n.drive" }
  Set-Content $drive @('wait 1500', 'key w down', 'wait 400', 'key w up', 'wait 2500', 'shot s0.bmp', 'say shot 0', "more $(Next-File 1)")
  $log = Join-Path $tmp 'e.log'
  $p = Start-Process $exe -NoNewWindow -ArgumentList @('--no-audio', '--world', (Join-Path $iw 'main\world.ddd'), '--drive', $drive, '--drive-log', $log, '--drive-dir', $tmp) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $procs += $p
  Check 'imports: the run is up' ((Wait-Lines $log 'drive: shot 0' 1 120000) -ge 0)
  Check 'imports: the files were imported' ((Lines $log 'loader: imported ').Count -eq 3)
  $reloads = 0
  function Differs($a, $b) {
    $s = python -I (Join-Path $here 'shotdiff.py') (Join-Path $tmp $a) (Join-Path $tmp $b) --tol 8
    if ($s -match 'differing=(\d+)') { [int]$Matches[1] } else { -1 }
  }
  function Shoot() {   # the next shot, from where the run stands; gives its name
    $script:step++
    $n = $script:step
    Set-Content "$(Next-File $n).new" @('wait 2500', "shot s$n.bmp", "say shot $n", "more $(Next-File ($n + 1))")
    Move-Item -Force "$(Next-File $n).new" (Next-File $n)
    $null = Wait-Lines $log "drive: shot $n$" 1 30000
    Start-Sleep -Milliseconds 300
    "s$n.bmp"
  }
  # 'change' is made, one reload follows, the picture differs from the last by more than $min pixels (with $min 0, for a file the
  # world no longer draws: by no more than two shots of one scene do), the person stands as before
  function Step-Change($what, $change, $min = 3000) {
    $last = "s$($script:step).bmp"
    & $change
    $script:reloads++
    $n = $script:reloads
    $ms = Wait-Lines $log 'sim: the person is placed where they left' $n 8000
    Check "imports: $what reloads" ($ms -ge 0)
    $new = Shoot
    $said = Lines $log 'player: the world.s file changed'
    Check "imports: $what makes exactly one reload ($($said.Count) of $n)" ($said.Count -eq $n)
    $d = Differs $last $new
    if ($min -gt 0) { Check "imports: $what is drawn ($d pixels differ)" ($d -ge $min) }
    else { Check "imports: $what changes nothing drawn ($d pixels differ)" ($d -ge 0 -and $d -lt 1000) }
    if ($said.Count -eq $n -and $ms -ge 0) {
      $a = [regex]::Match($said[$n - 1], 'stands at \(([-\d.e]+), ([-\d.e]+)\)')
      $b = [regex]::Match((Lines $log 'sim: the person is placed where they left')[$n - 1], 'left \(([-\d.e]+), ([-\d.e]+)\)')
      $far = [Math]::Sqrt([Math]::Pow([double]$a.Groups[1].Value - [double]$b.Groups[1].Value, 2) + [Math]::Pow([double]$a.Groups[2].Value - [double]$b.Groups[2].Value, 2))
      Check "imports: ${what}: the person stands within 5 cm of where they stood ($far m)" ($a.Success -and $b.Success -and $far -le 0.05)
    }
  }
  $control = Shoot
  Check "imports: two shots with nothing changed are the same ($(Differs 's0.bmp' $control) pixels differ)" ((Differs 's0.bmp' $control) -lt 1000)
  Step-Change 'the third file, in another folder' { Put 'parts\leg.ddd' "$(Box 'leg' -1 '0.2, 0.2, 0.7' 2.2)`n$(Sign '' 'plank' 'wood.png' -3)" }
  Step-Change 'the second imported file' { Put 'main\lamps.ddd' (Box 'lamp' 0.3 '0.9, 0.8, 0.2' 2) }
  Step-Change 'the imported file that imports another' { Put 'main\furniture.ddd' $table.Replace('at: (-2, 0, 0)', 'at: (-1.3, 0, 0)') }
  Step-Change 'the main file' { Put 'main\world.ddd' $mainText.Replace('color(0.4, 0.5, 0.4)', 'color(0.6, 0.3, 0.3)') }
  Step-Change 'two files at once' { Put 'main\furniture.ddd' $table.Replace('height: 1,', 'height: 1.8,'); Put 'main\lamps.ddd' (Box 'lamp' 0.3 '0.9, 0.4, 0.9' 2) }
  Step-Change 'an import added' { Put 'main\lamps.ddd' "  import `"extra`";`n$(Box 'lamp' 0.3 '0.9, 0.4, 0.9' 2)" }
  Step-Change 'the newly imported file' { Put 'main\extra.ddd' (Box 'extra' 1 '0.1, 0.8, 0.8' 2.5) }
  Step-Change 'an import taken away' { Put 'main\lamps.ddd' (Box 'lamp' 0.3 '0.9, 0.4, 0.9' 2) }
  Put 'main\extra.ddd' (Box 'extra' 1 '0.1, 0.8, 0.8' 0.5)
  Start-Sleep -Milliseconds 2000
  Check 'imports: a file no longer imported is not watched' ((Lines $log 'player: the world.s file changed').Count -eq $reloads)
  Step-Change "a picture in the imported file's folder" { Png 'parts\wood.png' 220 220 40 }
  Step-Change "a picture in the main file's folder" { Png 'main\flag.png' 40 40 220 }
  Step-Change "a card's preview picture" { Png 'main\card.png' 30 30 200 }
  Step-Change 'a mistake in an imported file' { Put 'parts\leg.ddd' "  part leg: nothing(1);`n$(Sign '' 'plank' 'wood.png' -3)" }
  Check 'imports: the mistake is told, in its file' ((Lines $log 'leg\.ddd:\d+:\d+: ').Count -ge 1)
  Step-Change 'the mistake mended' { Put 'parts\leg.ddd' "$(Box 'leg' -1 '0.2, 0.2, 0.7' 2.2)`n$(Sign '' 'plank' 'wood.png' -3)" }
  # a broken edit that loses an import: the file it imported stays watched
  Step-Change 'a mistake that loses an import' { Put 'main\furniture.ddd' '  part table: nothing(1);' }
  Step-Change 'the file the broken one imported' { Put 'parts\leg.ddd' "$(Box 'leg' -1 '0.2, 0.2, 0.7' 2.4)`n$(Sign '' 'plank' 'wood.png' -3)" } 0
  Step-Change 'the lost import brought back' { Put 'main\furniture.ddd' $table }
  Step-Change 'an import of a file that is not there' { Put 'main\lamps.ddd' "  import `"gone`";`n$(Box 'lamp' 0.3 '0.9, 0.4, 0.9' 3)" }
  Check 'imports: the missing file is told' ((Lines $log 'gone').Count -ge 1)
  Step-Change 'the missing file saved' { Put 'main\gone.ddd' (Box 'gone' 3.2 '0.95, 0.95, 0.95' 2.5) }
  Set-Content (Next-File ($script:step + 1)) @('say done')
  if (-not $p.WaitForExit(30000)) { Stop-Process -Id $p.Id -Force }

  # 6 (W644): the menu's Reload reads the imported files again (--no-watch: only the menu can bring the change)
  Put 'main\lamps.ddd' $lamp
  $drive = Join-Path $tmp 'menu.drive'
  Set-Content $drive @('wait 2500', 'shot m0.bmp', 'say shot 0', "more $(Join-Path $tmp 'changed.drive')")
  $log = Join-Path $tmp 'f.log'
  $env:PEGASUS_UI_SCALE = '1.0'
  $p = Start-Process $exe -NoNewWindow -ArgumentList @('--no-audio', '--no-watch', '--world', (Join-Path $iw 'main\world.ddd'), '--drive', $drive, '--drive-log', $log, '--drive-dir', $tmp) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $procs += $p
  Check 'menu reload: the run is up' ((Wait-Lines $log 'drive: shot 0' 1 120000) -ge 0)
  Put 'main\lamps.ddd' (Box 'lamp' 0.3 '0.1, 0.9, 0.9' 2.5)
  Set-Content (Join-Path $tmp 'changed.drive') @('wait 1000', 'key esc', 'wait-log shell: menu open', 'wait 500', 'click 428 130', 'wait 500', 'click 536 222', 'wait 4000', 'shot m1.bmp', 'say shot 1')
  Check 'menu reload: the world was read again' ((Wait-Lines $log 'drive: shot 1' 1 60000) -ge 0)
  Start-Sleep -Milliseconds 300
  Check 'menu reload: the imported files were read again' ((Lines $log 'loader: imported ').Count -eq 6)
  $d = Differs 'm0.bmp' 'm1.bmp'
  Check "menu reload: the change to an imported file is drawn ($d pixels differ)" ($d -ge 300 -and $d -lt 300000)   # (an open menu would differ in far more)
  Check 'menu reload: the watch did not do it' ((Lines $log 'player: the world.s file changed').Count -eq 0)
  if (-not $p.WaitForExit(30000)) { Stop-Process -Id $p.Id -Force }
  Remove-Item Env:PEGASUS_UI_SCALE
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($q in $procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
  foreach ($q in $procs) { $null = $q.WaitForExit(10000) }   # (gone before this script ends: merge-checks removes the .err file of this step at once)
  Pop-Location
}
if ($fail -eq 0) { Write-Host 'watch-test: all passed'; exit 0 } else { Write-Host "watch-test: $fail FAILED"; exit 1 }

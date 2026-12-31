# Covers: pegasus/worlds/gallery.ddd, pegasus/worlds/gallery.state.ddd, pegasuscore/src/simactor.cone, pegasuscore/src/netplay.cone
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# The boids shooting gallery (W228), a world run by pegasus-server that keeps what you did, end to end on loopback.
#   pwsh tools\gallery-test.ps1 [-Mutant NAME]
# The worlds are made in a temp folder: gallerya (portala.ddd, a local world with a door to galleryg) and galleryg (gallery.ddd,
# its rendering file pointing at the server, a door back), served over https on loopback while pegasus-server runs galleryg.
# What the clients see is read from the end-of-run "final part" lines: a bird's height (a bird waiting to be replaced is far
# under the ground) and which segments of the billboard stand lit.
# 1. the person crosses from gallerya into the gallery, shoots two birds (one of them again as it falls), crosses back; crossing in
#    again the two birds are still gone and the billboard says 002;
# 2. a second client, there from before the shots, sees the same: 48 birds up, 002, and every bird moves;
# 3. with the wait shortened (the world's text) a bird shot just before everyone leaves is flying again when someone next comes,
#    sooner than the wait could pass after their arrival, and the score stays; the world rested after 30 s of nobody and no sooner than
#    25 s after the last person left, so a quick crossing does not rest it (logged, under 0.3 s of CPU in 15 s), and resumed, its
#    clock `now` counting the rest (W434);
# 4. a restarted server starts the world again: 50 birds, 000.
# The parts run side by side, as three runs of this script (1-2, 3, 4; -Part), each with its own folder, server and port; what each
# said is printed when all have ended, in that order.
# -Mutant runs the server (or both) with PEGASUS_MUTANT=NAME; the run must then FAIL:
#    clock-stops-at-rest (`now` does not count the time the world rested; W434), snapshot-one-packet (a snapshot is one
#    packet, as before W228).
# Every run is --no-audio. Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '', [int]$Wait = 45, [string]$Part = '', [string]$Dir = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'
# Every client here is headless (--steps with no --shot): no window, nothing drawn, no GPU, so it may run beside a browser in use.

if ($Part -eq '') {
  # Start the three parts, wait for them, print what each said. Each has a folder under this one, so all of it goes at the end.
  $tmp = Join-Path $env:TEMP "gallery-test-$PID"
  New-Item -ItemType Directory -Force $tmp | Out-Null
  $parts = @()
  $failed = 0
  try {
    foreach ($n in '1', '3', '4') {
      $a = @('-NoProfile', '-File', "`"$PSCommandPath`"", '-Part', $n, '-Dir', "`"$(Join-Path $tmp "part$n")`"", '-Wait', "$Wait")
      if ($Mutant -ne '') { $a += @('-Mutant', $Mutant) }
      $so = Join-Path $tmp "part$n.log"
      $p = Start-Process (Get-Process -Id $PID).Path -ArgumentList $a -RedirectStandardOutput $so -RedirectStandardError "$so.err" -PassThru -WindowStyle Hidden
      $null = $p.Handle
      $parts += [pscustomobject]@{ name = $n; proc = $p; out = $so }
    }
    foreach ($r in $parts) {
      $r.proc.WaitForExit()
      $said = @(Get-Content $r.out)
      $said
      Get-Content "$($r.out).err"
      $bad = @($said -match '^FAIL').Count
      if ($r.proc.ExitCode -ne 0 -and $bad -eq 0) { "FAIL: part $($r.name) broke off (exit $($r.proc.ExitCode))"; $bad = 1 }
      $failed += $bad
    }
  }
  finally {
    # (a part still running here was interrupted: it goes with what it started)
    foreach ($r in $parts) { if (-not $r.proc.HasExited) { & taskkill /T /F /PID $r.proc.Id *> $null; $null = $r.proc.WaitForExit(10000) } }
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  }
  if ($failed -eq 0) { Write-Output 'gallery-test: all passed'; exit 0 } else { Write-Output "gallery-test: $failed FAILED"; exit 1 }
}

$tmp = $Dir
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'person.txt'   # each part its own
$certs = Join-Path $tmp 'certs'
New-Item -ItemType Directory -Force $tmp | Out-Null
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs, $proc = $null) {   # ends on the text, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; if ($proc -and $proc.HasExited) { return $false }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }

# The two worlds in $dir, the gallery's server on UDP $port, a shot bird replaced after $waitS seconds
function Make-Worlds($dir, $port, $waitS) {
  New-Item -ItemType Directory -Force $dir | Out-Null
  # (the door 3 m along the script's walk, so the crossing is over in about 200 of the hub's steps and later presses land in the gallery)
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: galleryg' -replace '(?m)^world portala\b', 'world gallerya' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'gallerya.ddd') -Value $a -NoNewline
  $door = "  part door: box(width: 1.2, height: 2.2, depth: 0.2), material: materials.board, at: (0, 0, 8.4) {`n    portal(self, to: gallerya, waypoint: start, arrive: instant, mouth: 0.9 m, near: 2 m);`n  }`n"
  $g = (Get-Content (Join-Path $worlds 'gallery.ddd') -Raw) -replace '(?m)^world gallery\b', 'world galleryg' -replace 'worldState\(file: "gallery\.state\.ddd"\)', "worldState(server: `"localhost:$port`")"
  $g = $g -replace '(?m)^  light sun:', ($door + '  light sun:')
  Set-Content -Path (Join-Path $dir 'galleryg.ddd') -Value $g -NoNewline
  $s = (Get-Content (Join-Path $worlds 'gallery.state.ddd') -Raw) -replace 'let wait = 300;', "let wait = $waitS;"
  Set-Content -Path (Join-Path $dir 'galleryg.state.ddd') -Value $s -NoNewline
}

function Start-Server($dir, $port, $tag) {
  $so = Join-Path $tmp "s-$tag.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/galleryg.ddd", '--loopback', '--dev-names') `
    -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$tag.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $script:procs += $p
  if (-not (Wait-Text $so "Serving on UDP port $port" 60 $p)) { Write-Host "FAIL: the server did not start: $srvExe (output: $so)"; exit 1 }
  [pscustomobject]@{ proc = $p; out = $so }
}

function Start-Client($tag, [string[]]$argv) {
  $so = Join-Path $tmp "c-$tag.out"
  $p = Start-Process $exe -ArgumentList (@('--no-audio') + $argv) -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "c-$tag.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Finish($c, $secs) {
  if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force }
  Get-Content $c.out -Raw
}

# What a client saw at its end: how many bird bodies it moved from their definition, how many are far underground, and the
# billboard's number (a segment is out when its bar stands back at z -14.06; -1 if a digit's lit segments spell nothing)
function Read-View($text) {
  $birds = [regex]::Matches($text, 'final part \S*flock\.b\[(\d+)\]\.body at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  $moved = @{}; $down = @{}
  foreach ($m in $birds) { $moved[$m.Groups[1].Value] = 1; if ([double]$m.Groups[3].Value -lt -500) { $down[$m.Groups[1].Value] = 1 } }
  $off = @{}
  foreach ($m in [regex]::Matches($text, 'final part \S*scoreboard\.digits\.s(\d)(\d)\.bar at \([-\d.]+, [-\d.]+, ([-\d.]+)\)')) {
    if ([double]$m.Groups[3].Value -lt -14.0) { $off["$($m.Groups[1].Value)$($m.Groups[2].Value)"] = 1 }
  }
  $shapes = @{ '012345' = 0; '12' = 1; '01346' = 2; '01236' = 3; '1256' = 4; '02356' = 5; '023456' = 6; '012' = 7; '0123456' = 8; '012356' = 9 }
  $score = 0
  foreach ($d in 0..2) {
    $lit = -join (0..6 | Where-Object { -not $off.ContainsKey("$d$_") })
    if ($shapes.ContainsKey($lit)) { $score = $score * 10 + $shapes[$lit] } else { $score = -1000 }
  }
  [pscustomobject]@{ moved = $moved.Count; down = $down.Count; downBirds = @($down.Keys | Sort-Object); score = $score }
}
function Say-View($who, $v) { Write-Output "   $who sees: $($v.moved) birds moved from their definition, $($v.down) underground ($($v.downBirds -join ',')), billboard $($v.score)" }

try {
  $dir = Join-Path $tmp 'w'
  $udp = Free-Udp
  Make-Worlds $dir $udp 300
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"

  if ($Part -eq '1') {
  # --- 1 and 2
  $s = Start-Server $dir $udp 'keep'
  $watch = Start-Client 'watch' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '1500')
  $null = Wait-Text $watch.out 'sim: joined as person' 40
  $c1 = Start-Client 'shoot' @('--world', "$base/gallerya.ddd", '--steps', '1100', '--no-proximity', '--cross-at', '60', '--cross-back-at', '700',
    '--press-part', '400,flock.b[12].body', '--press-part', '430,flock.b[12].body', '--press-part', '520,flock.b[37].body')
  $t1 = Finish $c1 60
  Check 'the person crossed into the gallery and back out' (($t1 -match 'the person inhabits zone 1') -and ($t1 -match 'the person inhabits zone 2') -and ($t1 -match 'zone 1 retired'))
  Start-Sleep -Milliseconds 800
  $log = Get-Content $s.out -Raw
  $shot = @([regex]::Matches($log, 'shot is now b\[(\d+)\]') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
  Write-Output "   the server's rule ran for birds $($shot -join ',') ($(([regex]::Matches($log, 'shot is now \S+')).Count) clicks on birds)"
  # (a press goes to whatever bird is first along the ray, not always the one aimed at; the same bird twice scores once)
  Check 'two different birds were shot, one of them clicked twice' (($shot.Count -eq 2) -and (([regex]::Matches($log, 'shot is now \S+')).Count -eq 3))
  $c2 = Start-Client 'back' @('--world', "$base/gallerya.ddd", '--steps', '600', '--no-proximity', '--cross-at', '60')
  $v2 = Read-View (Finish $c2 60)
  Say-View 'the person, back again,' $v2
  Check 'crossing in again, the shot birds are still gone and the billboard says 002' (($v2.down -eq 2) -and ($v2.score -eq 2) -and (($v2.downBirds -join ',') -eq ($shot -join ',')))
  $vw = Read-View (Finish $watch 60)
  Say-View 'the second client' $vw
  Check 'the second client sees the same two gone and 002' (($vw.score -eq 2) -and (($vw.downBirds -join ',') -eq ($shot -join ',')))
  Check 'the second client sees all 50 birds move' ($vw.moved -eq 50)
  $wt = Get-Content $watch.out -Raw
  Check 'the second client''s part states hash as the server''s (0 differed)' (($wt -match 'check part hashes[^\r\n]*') -and ($wt -notmatch 'part states hash differently|check part hashes[^\r\n]*FAIL'))
  ($wt -split "`n") | Where-Object { $_ -match 'check part hashes' } | Select-Object -First 1 | ForEach-Object { Write-Output "   $_" }
  Check 'a client fetched the state file, to know what can be used' ([bool](Select-String -Path (Join-Path $tmp 'f.err') -Pattern 'galleryg.state' -Quiet))
  Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue

  }

  if ($Part -eq '3') {
  # --- 3: a world nobody is in rests after 30 s (no step functions, almost no CPU) and its clock goes on. The wait is $Wait s:
  # the shot bird lands at about 4 s, the shooter leaves at about 7 s, the world rests at about 37 s (by then `now` is about 37, short of the wait),
  # and a newcomer 60 s on finds the new bird flying, because `now` counted the rest. (PEGASUS_MUTANT=clock-stops-at-rest: it does not.)
  $dir3 = Join-Path $tmp 'w3'
  Make-Worlds $dir3 $udp $Wait
  Copy-Item (Join-Path $dir3 'galleryg.state.ddd') (Join-Path $dir 'galleryg.state.ddd') -Force
  $s3 = Start-Server $dir3 $udp 'wait'
  $c3 = Start-Client 'quick' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '420', '--press-part', '200,flock.b[5].body')
  $v3 = Read-View (Finish $c3 60)
  $left = Get-Date
  Say-View 'the shooter, leaving,' $v3
  Check 'the bird is gone and the billboard says 001 as the shooter leaves' (($v3.down -eq 1) -and ($v3.score -eq 1))
  $rested = Wait-Text $s3.out 'sim: world rests' 60
  $restAfter = ((Get-Date) - $left).TotalSeconds
  Write-Output ("   the world was seen to rest {0:N1} s after the shooter left" -f $restAfter)
  Check 'the world came to rest no sooner than 25 s after the shooter left (a quick crossing does not rest it)' ($rested -and $restAfter -ge 25)
  Start-Sleep -Seconds 5
  $cpu0 = (Get-Process -Id $s3.proc.Id).TotalProcessorTime.TotalSeconds
  Start-Sleep -Seconds 15
  $cpu1 = (Get-Process -Id $s3.proc.Id).TotalProcessorTime.TotalSeconds
  Write-Output ("   the resting server used {0:N2} s of CPU in 15 s ({1:N2}%)" -f ($cpu1 - $cpu0), (($cpu1 - $cpu0) / 15 * 100))
  Check 'the resting server uses under 0.3 s of CPU in 15 s (2%)' (($cpu1 - $cpu0) -lt 0.3)
  $rest = [int](60 - ((Get-Date) - $left).TotalSeconds)
  if ($rest -gt 0) { Start-Sleep -Seconds $rest }
  $c4 = Start-Client 'later' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '240')
  $v4 = Read-View (Finish $c4 60)
  Say-View "someone $([int]((Get-Date) - $left).TotalSeconds) s later (4 s of its own)," $v4
  Check "nobody was there for 60 s (the wait is $Wait s, the world rested): the new bird is flying, and the billboard still says 001" (($v4.down -eq 0) -and ($v4.moved -eq 50) -and ($v4.score -eq 1))
  $l3 = Get-Content $s3.out -Raw
  Check 'the server logged that the world rested and resumed' (($l3 -match 'sim: world rests') -and ($l3 -match 'sim: world resumes after'))
  Stop-Process -Id $s3.proc.Id -Force -ErrorAction SilentlyContinue

  }

  if ($Part -eq '4') {
  # --- 4: the same server program started again, after a bird was shot in it
  $dir3 = Join-Path $tmp 'w3'
  Make-Worlds $dir3 $udp $Wait
  Copy-Item (Join-Path $dir3 'galleryg.state.ddd') (Join-Path $dir 'galleryg.state.ddd') -Force
  $sb = Start-Server $dir3 $udp 'before'
  $cb = Start-Client 'before' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '420', '--press-part', '200,flock.b[5].body')
  $vb = Read-View (Finish $cb 60)
  Say-View 'before the restart, the shooter' $vb
  Check 'before the restart a bird is gone and the billboard says 001' (($vb.down -eq 1) -and ($vb.score -eq 1))
  Stop-Process -Id $sb.proc.Id -Force -ErrorAction SilentlyContinue
  $null = $sb.proc.WaitForExit(5000)
  $s4 = Start-Server $dir3 $udp 'restart'
  $c5 = Start-Client 'restart' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '240')
  $v5 = Read-View (Finish $c5 60)
  Say-View 'after a restart,' $v5
  Check 'a restarted server starts the world afresh: no bird gone, 000' (($v5.down -eq 0) -and ($v5.score -eq 0) -and ($v5.moved -eq 50))
  Stop-Process -Id $s4.proc.Id -Force -ErrorAction SilentlyContinue
  }
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:GALLERY_LOGS) { $keep = Join-Path $env:GALLERY_LOGS "part$Part"; New-Item -ItemType Directory -Force $keep | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $keep -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
exit [int]($failed -ne 0)

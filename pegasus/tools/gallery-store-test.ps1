# Covers: pegasus/worlds/gallery.ddd, pegasus/worlds/gallery.state.ddd, pegasuscore/src/namedstore.cone, pegasuscore/src/simactor.cone, worldstore/src/*.cone
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/store-dump.py, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# The boids shooting gallery's server comes back where it was, from its SQLite store (W311): gallery.ddd run by pegasus-server --store.
#   pwsh tools\gallery-store-test.ps1 [-Mutant NAME]
# gallery-store-test.ps1 ported to --store, with one part first:
# 0. a bird is shot and the server ends itself two steps after the shot is committed (PEGASUS_STORE_DIE); the store file, read
#    directly (store-dump.py), holds the bird's score word (a place field, committed in the shot's own step, with the grave landing). Restarted: the bird gone, 001.
# 1-3. as the journal test: two birds shot, kill, restart (twice): the same birds gone and 002.
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: place-checkpoint-only (place fields only at a
# checkpoint-only: part 0 fails), place-every-step (the W311 rule: part 4 fails), store-skip-recover (the old store is left unread).
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'

$tmp = Join-Path $env:TEMP "gallery-store-test-$PID"
$certs = Join-Path $tmp 'certs'
New-Item -ItemType Directory -Force $tmp | Out-Null
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
$procs = @()
$serial = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs, $proc = $null) {   # ends on the text, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; if ($proc -and $proc.HasExited) { return $false }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }

function Make-Worlds($dir, $port) {
  New-Item -ItemType Directory -Force $dir | Out-Null
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: galleryg' -replace '(?m)^world portala\b', 'world gallerya' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'gallerya.ddd') -Value $a -NoNewline
  $door = "  part door: box(width: 1.2, height: 2.2, depth: 0.2), material: materials.board, at: (0, 0, 8.4) {`n    portal(self, to: gallerya, waypoint: start, arrive: instant, mouth: 0.9 m, near: 2 m);`n  }`n"
  $g = (Get-Content (Join-Path $worlds 'gallery.ddd') -Raw) -replace '(?m)^world gallery\b', 'world galleryg' -replace 'worldState\(file: "gallery\.state\.ddd"\)', "worldState(server: `"localhost:$port`")"
  $g = $g -replace '(?m)^  light sun:', ($door + '  light sun:')
  Set-Content -Path (Join-Path $dir 'galleryg.ddd') -Value $g -NoNewline
  Copy-Item (Join-Path $worlds 'gallery.state.ddd') (Join-Path $dir 'galleryg.state.ddd')
}

function Start-Server($dir, $port, $db, $die) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  if ($die) { $env:PEGASUS_STORE_DIE = "$die" }
  $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/galleryg.ddd", '--loopback', '--dev-names', '--store', $db) `
    -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT, Env:\PEGASUS_STORE_DIE -ErrorAction SilentlyContinue
  $script:procs += $p
  $null = Wait-Text $so "Serving on UDP port $port" 60 $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Start-Client($tag, [string[]]$argv) {
  $script:serial++
  $so = Join-Path $tmp "c-$tag-$script:serial.out"
  $p = Start-Process $exe -ArgumentList (@('--no-audio') + $argv) -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "c-$tag-$script:serial.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Finish($c, $secs) {
  if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force }
  Get-Content $c.out -Raw
}
function Kill-Server($s) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) }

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
function Board-Now($udp, $tag) { $c = Start-Client $tag @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '300'); Read-View (Finish $c 60) }

try {
  $dir = Join-Path $tmp 'w'
  $jdir = Join-Path $tmp 'gallery.db'
  $udp = Free-Udp
  Make-Worlds $dir $udp
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"

  # --- 0: shoot one bird, the server ends itself two steps later; what is on disk then
  $db0 = Join-Path $tmp 'die.db'
  $s = Start-Server $dir $udp $db0 2
  $c0 = Start-Client 'die' @('--world', "$base/gallerya.ddd", '--steps', '1100', '--no-proximity', '--cross-at', '60', '--cross-back-at', '700', '--press-part', '400,flock.b[12].body')
  $null = $s.proc.WaitForExit(40000)
  Check 'part 0: the server ended itself after committing the shot' $s.proc.HasExited
  Kill-Server $s
  Stop-Process -Id $c0.proc.Id -Force -ErrorAction SilentlyContinue
  $rows = @(python (Join-Path $here 'store-dump.py') $db0)
  $rows | Where-Object { $_ -match '^field |^pfield flock\.b\[12\] (life|last)|^offset flock\.b\[12\]' } | ForEach-Object { "   on disk: $_" }
  Check 'part 0: on disk at the kill, the shot bird has its score word (life.z = 1)' (@($rows | Where-Object { $_ -match '^pfield flock\.b\[12\] life 2 \d+ 1\.0$' }).Count -eq 1)
  $s = Start-Server $dir $udp $db0 0
  $v = Board-Now $udp 'died'
  Say-View 'after the death and restart, a joiner' $v
  Check 'part 0: restarted, the shot bird is gone and the billboard says 001' (($v.down -eq 1) -and ($v.score -eq 1) -and (($v.downBirds -join ',') -eq '12'))
  Kill-Server $s

  # --- 1: shoot two birds
  $s = Start-Server $dir $udp $jdir 0
  $c1 = Start-Client 'shoot' @('--world', "$base/gallerya.ddd", '--steps', '1100', '--no-proximity', '--cross-at', '60', '--cross-back-at', '700',
    '--press-part', '400,flock.b[12].body', '--press-part', '430,flock.b[12].body', '--press-part', '520,flock.b[37].body')
  $null = Finish $c1 60
  Start-Sleep -Milliseconds 800
  $log = Get-Content $s.out -Raw
  $shot = @([regex]::Matches($log, 'shot is now b\[(\d+)\]') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
  Write-Output "   the server's rule ran for birds $($shot -join ',')"
  Check 'two different birds were shot' ($shot.Count -eq 2)
  Start-Sleep -Seconds 3       # past the checkpoint tier's second
  $v0 = Board-Now $udp 'before'
  Say-View 'before the kill, a joiner' $v0
  Check 'before the kill: the two birds gone and the billboard says 002' (($v0.down -eq 2) -and ($v0.score -eq 2) -and (($v0.downBirds -join ',') -eq ($shot -join ',')))
  Kill-Server $s

  # --- 2: started again on the same store
  $s2 = Start-Server $dir $udp $jdir 0
  Write-Output ("   " + (Get-Content $s2.out | Where-Object { $_ -match 'pegasus-server: store' } | Select-Object -First 1))
  $v1 = Board-Now $udp 'after'
  Say-View 'after the restart, a joiner' $v1
  Check 'after the kill and restart: the same two birds gone, the billboard says 002, the other 48 fly' (($v1.down -eq 2) -and ($v1.score -eq 2) -and (($v1.downBirds -join ',') -eq ($shot -join ',')) -and ($v1.moved -eq 50))
  Kill-Server $s2

  # --- 3: killed again at once and started a third time
  $s3 = Start-Server $dir $udp $jdir 0
  $v2 = Board-Now $udp 'third'
  Say-View 'after a second restart, a joiner' $v2
  Check 'after a second restart: still the same two gone and 002' (($v2.down -eq 2) -and ($v2.score -eq 2) -and (($v2.downBirds -join ',') -eq ($shot -join ',')))
  Kill-Server $s3

  # --- 4 (W425): no shot, no player: the birds only move, so the store commits only at its checkpoints (about one a second)
  $env:PEGASUS_STORE_TIMING = '2'      # the server says a line for each 2 commits
  $s4 = Start-Server $dir $udp (Join-Path $tmp 'quiet.db') 0
  Remove-Item Env:\PEGASUS_STORE_TIMING -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  $n0 = @(Get-Content $s4.out | Where-Object { $_ -match 'pegasus-server: store: 2 commits' }).Count
  Start-Sleep -Seconds 10                # 600 steps
  $n1 = @(Get-Content $s4.out | Where-Object { $_ -match 'pegasus-server: store: 2 commits' }).Count
  $commits = 2 * ($n1 - $n0)
  Write-Output "   quiet: $commits commits (to within 2) in 10 s, 600 steps"
  Get-Content $s4.out | Where-Object { $_ -match 'pegasus-server: store: 2 commits' } | Select-Object -Last 8 | ForEach-Object { "   $_" }
  Check 'part 4: over 600 quiet steps the store commits at most 600/60 + 2 times' ($commits -le 12)
  Kill-Server $s4

  # --- 5 (W434): a bird is shot, everyone leaves, the world rests (30 s), the server is killed while it rests: nothing is lost
  $s5 = Start-Server $dir $udp (Join-Path $tmp 'rest.db') 0
  $c5 = Start-Client 'shoot5' @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand', '--steps', '300', '--press-part', '100,flock.b[5].body')
  $null = Finish $c5 60
  $null = Wait-Text $s5.out 'sim: world rests' 60
  Start-Sleep -Seconds 3
  Check 'part 5: the world rested' ((Get-Content $s5.out -Raw) -match 'sim: world rests')
  Kill-Server $s5
  $s5b = Start-Server $dir $udp (Join-Path $tmp 'rest.db') 0
  $v5 = Board-Now $udp 'after5'
  Say-View 'after a kill while resting, a joiner' $v5
  Check 'part 5: killed while resting and restarted: the shot bird gone, the billboard says 001' (($v5.down -eq 1) -and ($v5.score -eq 1) -and ($v5.moved -eq 50))
  Kill-Server $s5b
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:STORE_LOGS) { New-Item -ItemType Directory -Force $env:STORE_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:STORE_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'gallery-store-test: all passed'; exit 0 } else { Write-Output "gallery-store-test: $failed FAILED"; exit 1 }

# Alone: a server and many clients in step, which the audit never ran beside the others
# Covers: pegasus/worlds/gallery.ddd, pegasus/worlds/gallery.state.ddd, pegasuscore/src/namedstore.cone, pegasuscore/src/simactor.cone, worldstore/src/*.cone
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/store-dump.py, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# A player's own state in the gallery (W313, a prototype): the `player` block of gallery.state.ddd, one store row per signed-in person.
#   pwsh tools\gallery-player-test.ps1 [-Mutant NAME]
# Two signed-in people (Ada, and Konner, the child's profile on her account: the signin test's way of making two statements) shoot
# birds in the gallery served with --store; a guest shoots one. Each client prints "sim: players: you<id> shotCount=N; client<id> ..."
# (the server's S_PLAYERS message), and the test reads the last such line. Parts:
# 1. Ada shoots 2, Konner 3, the guest 1: each client's line holds the right count for itself and for the others.
# 2. The server is killed hard while they are all connected, and started again on the same store: Ada and Konner rejoin and have
#    2 and 3 back (no confirmed shot lost); the store has rows for the two persons and none for the guest.
# 3. Ada leaves and rejoins: 2 again (and in the store).
# 4. The world's state file gets `field bestStreak: number = 0` in its player block, the server restarts: 2 and 3 back, bestStreak 0.
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: player-shared-array (one array for all: part 1),
# player-at-leave-only (rows written only at leave: part 2), player-drop-on-leave (the row dropped at leave: part 3).
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg 'build\release\pegasus.exe'
$srvExe = Join-Path $root 'pegasusserver\build\release\pegasus-server.exe'
$accExe = Join-Path $root 'accountservice\build\debug\accountservice.exe'
$worlds = Join-Path $pg 'worlds'
$fixtures = Join-Path $worlds '..\tools\fixtures'

# a program not built fails the run: without it nothing is checked
$missing = @($exe, $srvExe, $accExe | Where-Object { -not (Test-Path $_) })
if ($missing) { $missing | ForEach-Object { Write-Output "FAIL: $_ is missing: build it first" }; exit 1 }

$tmp = Join-Path $env:TEMP "gallery-player-test-$PID"
$certs = Join-Path $tmp 'certs'
New-Item -ItemType Directory -Force $tmp | Out-Null
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
$procs = @()
$serial = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }

function Make-Worlds($dir, $port, $extraField) {
  New-Item -ItemType Directory -Force $dir | Out-Null
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: galleryg' -replace '(?m)^world portala\b', 'world gallerya' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'gallerya.ddd') -Value $a -NoNewline
  $door = "  part door: box(width: 1.2, height: 2.2, depth: 0.2), material: materials.board, at: (0, 0, 8.4) {`n    portal(self, to: gallerya, waypoint: start, arrive: instant, mouth: 0.9 m, near: 2 m);`n  }`n"
  $g = (Get-Content (Join-Path $worlds 'gallery.ddd') -Raw) -replace '(?m)^world gallery\b', 'world galleryg' -replace 'worldState\(file: "gallery\.state\.ddd"\)', "worldState(server: `"localhost:$port`")"
  $g = $g -replace '(?m)^  light sun:', ($door + '  light sun:')
  Set-Content -Path (Join-Path $dir 'galleryg.ddd') -Value $g -NoNewline
  $s = Get-Content (Join-Path $worlds 'gallery.state.ddd') -Raw
  if ($extraField) { $s = $s -replace '(?m)^(  field shotCount: [^\r\n]*)', "`$1`n  field bestStreak: number = 0, mutable: true;" }
  Set-Content (Join-Path $dir 'galleryg.state.ddd') $s -NoNewline
}

function Start-Server($dir, $port, $db, $keys) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/galleryg.ddd", '--loopback', '--store', $db, '--world-id', 'test-world', '--account-keys', $keys, '--allow-guests') `
    -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $script:procs += $p
  $null = Wait-Text $so "Serving on UDP port $port" 30
  [pscustomobject]@{ proc = $p; out = $so }
}
# A signed-in (or guest) shooter: 'presses' are step,part pairs; it stays 'steps' steps
function Start-Shooter($tag, $signin, [string[]]$presses, $steps) {
  $script:serial++
  $so = Join-Path $tmp "c-$tag-$script:serial.out"
  $argv = @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "$base/galleryg.ddd", '--steps', "$steps", '--stand', '--world-id', 'test-world') + $signin
  foreach ($p in $presses) { $argv += @('--press-part', $p) }
  $p = Start-Process $exe -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "c-$tag-$script:serial.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Finish($c, $secs) { if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force } }
function Kill-P($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; $null = $p.WaitForExit(5000) }
# The last "sim: players:" line of a client's output: its own values, and the others'
function Players($c) {
  $line = @(Get-Content $c.out | Where-Object { $_ -match '^sim: players:' }) | Select-Object -Last 1
  $mine = @{}; $others = @()
  if ($line) { foreach ($m in [regex]::Matches($line, '(you|client)\d+((?: \w+=[-\d.e]+)+);')) {
    $vals = @{}; foreach ($kv in [regex]::Matches($m.Groups[2].Value, '(\w+)=([-\d.e]+)')) { $vals[$kv.Groups[1].Value] = [double]$kv.Groups[2].Value }
    if ($m.Groups[1].Value -eq 'you') { $mine = $vals } else { $others += , $vals } } }
  [pscustomobject]@{ line = $line; mine = $mine; others = $others }
}
function Count-Of($vals, $name) { if ($vals.ContainsKey($name)) { $vals[$name] } else { -1 } }

function Start-P($name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$tmp\$name.log" -RedirectStandardError "$tmp\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}

try {
  # --- the account service, the holder Ada, her child's profile Konner (as signin-test.ps1)
  $aport = Get-Random -Minimum 8500 -Maximum 8900
  Set-Content "$tmp\first-party.txt" @('# our own worlds', 'test-world')
  $acc = Start-P 'account' $accExe @("$aport", "$tmp\accounts.db", '--first-party', "$tmp\first-party.txt")
  $null = Wait-Text "$tmp\account.log" 'isten|serving|port' 15
  $url = "http://127.0.0.1:$aport"
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe; $psi.WorkingDirectory = $pg; $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.Arguments = "--no-audio --signin ada@example.org --account-url $url --signin-dir `"$tmp\dirA`""
  $inEnc = [Console]::InputEncoding; [Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
  $si = [System.Diagnostics.Process]::Start($psi)
  [Console]::InputEncoding = $inEnc
  $siOut = $si.StandardOutput.ReadToEndAsync()
  if (-not (Wait-Text "$tmp\account.log" 'the code for ada@example.org is \d{6}\s*$' 20)) { Write-Output 'FAIL: no code printed'; exit 1 }
  $code = (Select-String -Path "$tmp\account.log" -Pattern 'the code for ada@example.org is (\d{6})').Matches[0].Groups[1].Value
  $cb = [System.Text.Encoding]::ASCII.GetBytes("$code`nAda L`nadult`n"); $si.StandardInput.BaseStream.Write($cb, 0, $cb.Length); $si.StandardInput.BaseStream.Flush(); $si.StandardInput.Close()
  if (-not $si.WaitForExit(30000)) { Stop-Process -Id $si.Id -Force }
  $add = Start-P 'addprofile' $exe @('--no-audio', '--add-profile', 'Konner', '--age-band', 'under13', '--account-url', $url, '--signin-dir', "$tmp\dirA")
  $null = $add.WaitForExit(30000)
  Invoke-WebRequest "$url/jwks.json" -OutFile "$tmp\jwks.json" -UseBasicParsing
  Check 'the account and its child profile exist' (Select-String -Path "$tmp\addprofile.log" -Pattern 'added the profile Konner' -Quiet)

  $dir = Join-Path $tmp 'w'
  $db = Join-Path $tmp 'gallery.db'
  $udp = Free-Udp
  Make-Worlds $dir $udp $false
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 50 -and $fport -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"
  $ada = @('--account-url', $url, '--signin-dir', "$tmp\dirA")
  $konner = @('--account-url', $url, '--signin-dir', "$tmp\dirA", '--profile', 'Konner')
  $guest = @('--signin-dir', "$tmp\dirG", '--guest')

  # --- 1: three shooters at once; a refresh token is spent once, so each signed-in client starts after the one before kept its new one
  $s = Start-Server $dir $udp $db "$tmp\jwks.json"
  $cA = Start-Shooter 'ada' $ada @('400,flock.b[12].body', '520,flock.b[37].body') 9000
  $null = Wait-Text $s.out 'signed in as' 40
  Start-Sleep -Milliseconds 1500
  $cK = Start-Shooter 'konner' $konner @('420,flock.b[5].body', '540,flock.b[20].body', '660,flock.b[21].body') 9000
  $null = Wait-Text $s.out 'Konner' 40
  $cG = Start-Shooter 'guest' $guest @('600,flock.b[44].body') 9000
  Start-Sleep -Seconds 40
  $pa = Players $cA; $pk = Players $cK; $pg2 = Players $cG
  Write-Output "   Ada's last line: $($pa.line)"
  Write-Output "   Konner's last line: $($pk.line)"
  Write-Output "   the guest's last line: $($pg2.line)"
  Check 'part 1: Ada has 2 on her own client' ((Count-Of $pa.mine 'shotCount') -eq 2)
  Check 'part 1: Konner has 3 on his own client' ((Count-Of $pk.mine 'shotCount') -eq 3)
  Check 'part 1: Ada sees Konner with 3 and the guest with 1' ((@($pa.others | Where-Object { (Count-Of $_ 'shotCount') -eq 3 }).Count -eq 1) -and (@($pa.others | Where-Object { (Count-Of $_ 'shotCount') -eq 1 }).Count -eq 1))
  Check 'part 1: Konner sees Ada with 2' ((@($pk.others | Where-Object { (Count-Of $_ 'shotCount') -eq 2 }).Count -eq 1) -or [bool](Select-String -Path $cK.out -Pattern 'client1 shotCount=2' -Quiet))   # Ada may have left before Konner's last line
  Check 'part 1: the guest counted its own 1' ((Count-Of $pg2.mine 'shotCount') -eq 1)

  # --- 2: the server is killed hard with all three connected, and started again on the same store
  Kill-P $s.proc
  foreach ($c in @($cA, $cK, $cG)) { Kill-P $c.proc }
  $rows = @(python (Join-Path $here 'store-dump.py') $db)
  $rows | Where-Object { $_ -match '^player ' } | ForEach-Object { "   on disk: $_" }
  Check 'part 2: at the kill the store holds a row for the two persons and none for the guest' (@($rows | Where-Object { $_ -match '^player ' }).Count -eq 2 -and @($rows | Where-Object { $_ -match '^player \S+ shotCount \d+ ' } | ForEach-Object { ($_ -split ' ')[1] } | Sort-Object -Unique).Count -eq 2)
  $s = Start-Server $dir $udp $db "$tmp\jwks.json"
  $cA = Start-Shooter 'ada2' $ada @() 400
  $null = Wait-Text $s.out 'signed in as' 40
  Start-Sleep -Milliseconds 1500
  $cK = Start-Shooter 'konner2' $konner @() 400
  Finish $cA 60; Finish $cK 60
  $pa = Players $cA; $pk = Players $cK
  Write-Output "   after the restart, Ada: $($pa.line)"
  Check 'part 2: restarted, Ada has her 2 and Konner his 3 back' (((Count-Of $pa.mine 'shotCount') -eq 2) -and ((Count-Of $pk.mine 'shotCount') -eq 3))

  # --- 3: Ada leaves (her client ended above) and rejoins on the same running server; Konner stays
  $cK = Start-Shooter 'konner3' $konner @() 700
  $null = Wait-Text $s.out 'Konner' 40
  Start-Sleep -Milliseconds 1500
  $cA = Start-Shooter 'ada3' $ada @() 300
  Finish $cA 60
  $pa = Players $cA
  Check 'part 3: Ada left and rejoined: her 2 are back' ((Count-Of $pa.mine 'shotCount') -eq 2)
  Finish $cK 60
  Kill-P $s.proc

  # --- 4: the state file gets `field bestStreak` in the player block, the server restarts on a copy of the store
  Make-Worlds $dir $udp $true
  $s = Start-Server $dir $udp $db "$tmp\jwks.json"
  $cA = Start-Shooter 'ada4' $ada @() 400
  $null = Wait-Text $s.out 'signed in as' 40
  Start-Sleep -Milliseconds 1500
  $cK = Start-Shooter 'konner4' $konner @() 400
  Finish $cA 60; Finish $cK 60
  $pa = Players $cA; $pk = Players $cK
  Write-Output "   after the upgrade, Ada: $($pa.line)"
  Check 'part 4: after the added field, the counts are back (2 and 3) and bestStreak is 0' (((Count-Of $pa.mine 'shotCount') -eq 2) -and ((Count-Of $pk.mine 'shotCount') -eq 3) -and ((Count-Of $pa.mine 'bestStreak') -eq 0) -and ((Count-Of $pk.mine 'bestStreak') -eq 0))
  Kill-P $s.proc

  # --- 5 (W402, W395's slow-commit case): the store's commit takes 3 s (PEGASUS_STORE_SLOW_MS), and Ada shoots a bird (her third).
  #     5a: the server is killed after the shot and before its commit: the shooter must never have been shown 3, and on rejoin has 2.
  #     5b: the server is killed after the commit: the shooter was shown 3, and on rejoin the 3 stands.
  #     (-Mutant players-before-commit: the count goes to the shooter at once: 5a fails.)
  function Max-Own($c) {
    $best = -1
    foreach ($l in @(Get-Content $c.out | Where-Object { $_ -match '^sim: players:' })) { foreach ($m in [regex]::Matches($l, 'you\d+ shotCount=([-\d.e]+)')) { $v = [double]$m.Groups[1].Value; if ($v -gt $best) { $best = $v } } }
    $best
  }
  function Shoot-Slow($tag, $waitAfterReceivedMs) {
    $env:PEGASUS_STORE_SLOW_MS = '3000'; $env:PEGASUS_NETDIAG = '1'
    $s = Start-Server $dir $udp $db "$tmp\jwks.json"
    Remove-Item Env:\PEGASUS_STORE_SLOW_MS, Env:\PEGASUS_NETDIAG -ErrorAction SilentlyContinue
    $c = Start-Shooter $tag $ada @('400,flock.b[3].body') 9000
    $got = Wait-Text $s.out 'presslog received' 90
    Start-Sleep -Milliseconds $waitAfterReceivedMs
    $seen = Max-Own $c
    Kill-P $s.proc; Kill-P $c.proc
    [pscustomobject]@{ got = $got; seen = $seen }
  }
  function Rejoin-Count($tag) {
    $s = Start-Server $dir $udp $db "$tmp\jwks.json"
    $c = Start-Shooter $tag $ada @() 400
    Finish $c 60
    Kill-P $s.proc
    Count-Of (Players $c).mine 'shotCount'
  }
  Make-Worlds $dir $udp $false
  $r = Shoot-Slow 'ada5a' 800
  Write-Output "   5a: the press arrived: $($r.got); the highest own count shown before the kill: $($r.seen)"
  Check '5a: the shot reached the server' $r.got
  Check '5a: killed after the shot and before its commit: the shooter was never shown 3' ($r.seen -eq 2)
  $n = Rejoin-Count 'ada5a2'
  Write-Output "   5a: after the rejoin Ada has $n"
  Check '5a: on rejoin the count has not gone up (2)' ($n -eq 2)
  $r = Shoot-Slow 'ada5b' 6000
  Write-Output "   5b: the press arrived: $($r.got); the highest own count shown before the kill: $($r.seen)"
  Check '5b: killed after the commit: the shooter was shown 3' ($r.got -and $r.seen -eq 3)
  $n = Rejoin-Count 'ada5b2'
  Write-Output "   5b: after the rejoin Ada has $n"
  Check '5b: on rejoin the count stands (3)' ($n -eq 3)
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:STORE_LOGS) { New-Item -ItemType Directory -Force $env:STORE_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err'), (Join-Path $tmp '*.log') $env:STORE_LOGS -Force }
  if (-not $env:KEEP_TMP) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue } else { Write-Output "kept $tmp" }
}
if ($failed -eq 0) { Write-Output 'gallery-player-test: all passed'; exit 0 } else { Write-Output "gallery-player-test: $failed FAILED"; exit 1 }

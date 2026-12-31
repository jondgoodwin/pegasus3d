# Covers: pegasuscore/src/namedstore.cone, pegasuscore/src/journalmigrate.cone, pegasuscore/src/simactor.cone, worldstore/src/*.cone, pegasus/worlds/chess.ddd, pegasus/worlds/chess.state.ddd
# Covers: pegasus/tools/fixtures/chess-journal*/*, pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# The chess world's server comes back where it was, from its SQLite store (W311): journal-test.ps1 ported to pegasus-server --store.
#   pwsh tools\store-test.ps1 [-Mutant NAME]
# A. moves played, the server killed by its id, started again on the same store: the board equals the board before, move for move;
#    more moves, killed again, all there.
# B. a kill in the middle of a game's moves: after the restart the board is a whole number of the moves played, in order.
# F2. (W318) a pick-up and its put-down sent in one step still make the move (mutant presses-bunched fails it).
# E. without --store a restarted server starts the board afresh.
# H. (W387) an old journal folder beside a store file not yet there is read into it once (fixtures\chess-journal, a log only;
#    fixtures\chess-journal-snap, with snapshots): the board is its six moves, the folder is renamed journal.migrated-<time>.
# (The retired journal test's C and D were about the journal's own files; the SQLite engine does that now.)
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: store-skip-recover (the old store is left unread),
# journal-migrate-empty (the old journal is read and left out of the new store).
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'

$tmp = Join-Path $env:TEMP "store-test-$PID"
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

# A server on 'port' with the store file 'db' (empty: none)
function Start-Server($dir, $port, $db) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $a = @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/chessg.ddd", '--loopback', '--dev-names')
  if ($db -ne '') { $a += @('--store', $db) }
  $env:PEGASUS_PRESS_TOO_LATE_MS = '1000'   # W394: the world's created rules wait this long for the people in the store to come back; nobody does here
  $p = Start-Process $srvExe -ArgumentList $a -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT, Env:\PEGASUS_PRESS_TOO_LATE_MS -ErrorAction SilentlyContinue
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
  if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)" | Out-Host; Stop-Process -Id $c.proc.Id -Force }
  Get-Content $c.out -Raw
}
function Kill-Server($s) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) }

function Moves-Args($from, $moves) {
  $a = @(); $step = $from
  foreach ($m in $moves) {
    $a += @('--press-part', "$step,pieces.$($m[0]).body"); $step += 15
    $a += @('--press-part', "$step,squares.sq[$($m[1])]"); $step += 15
  }
  $a
}
function Spot-Of($square) { '{0:0.00},{1:0.00}' -f (-1.75 + 0.5 * ($square % 8)), (1.75 - 0.5 * [math]::Floor($square / 8)) }
function Expected($moves) { $h = @{}; foreach ($m in $moves) { $h[$m[0]] = Spot-Of $m[1] }; $h }
function Read-Board($text) {
  $h = @{}
  foreach ($m in [regex]::Matches($text, 'final part \S*?pieces\.(\S+?)\.body at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')) {
    $h[$m.Groups[1].Value] = '{0:0.00},{1:0.00}' -f [double]$m.Groups[2].Value, [double]$m.Groups[4].Value
  }
  $h
}
function Same($seen, $want) {
  if ($seen.Count -ne $want.Count) { return $false }
  foreach ($k in $want.Keys) { if ($seen[$k] -ne $want[$k]) { return $false } }
  $true
}
function Say-Board($who, $seen, $want) {
  $wrong = @($want.Keys | Where-Object { $seen[$_] -ne $want[$_] } | Sort-Object | ForEach-Object { "$_ at $($seen[$_]) not $($want[$_])" })
  $extra = @($seen.Keys | Where-Object { -not $want.ContainsKey($_) } | Sort-Object)
  Write-Output "   $who sees $($seen.Count) pieces moved (expected $($want.Count))$(if ($wrong) { '; wrong: ' + ($wrong -join ', ') })$(if ($extra) { '; unexpected: ' + ($extra -join ', ') })"
}
# How many of the first moves of 'moves' the board 'seen' is exactly (-1: it is no prefix of them)
function Prefix-Of($seen, $moves) {
  for ($k = $moves.Count; $k -ge 0; $k--) { if (Same $seen (Expected @($moves[0..($k - 1)] | Where-Object { $_ }))) { return $k } }
  -1
}
# A joining client's board: it joins, stands, and reads what the server says
function Board-Now($join, $tag) { $c = Start-Client $tag ($join + @('--steps', '240')); $t = Finish $c 60; Read-Board $t }
$game = @(@('wp[4]', 28), @('bp[4]', 36), @('whiteKnight2', 21), @('blackKnight', 42), @('whiteBishop2', 34), @('blackBishop', 41),
          @('wp[3]', 27), @('bp[3]', 35), @('whiteQueen', 31), @('blackQueen', 39))        # ten moves; no two pieces to one square

try {
  $dir = Join-Path $tmp 'w'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $udp = Free-Udp
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: chessg' -replace '(?m)^world portala\b', 'world chessa' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'chessa.ddd') -Value $a -NoNewline
  $g = (Get-Content (Join-Path $worlds 'chess.ddd') -Raw) -replace '(?m)^world chess\b', 'world chessg' -replace 'worldState\(file: "chess\.state\.ddd"\)', "worldState(server: `"localhost:$udp`")"
  $g = $g -replace 'eye: 3\.2 m', 'eye: 24 m'
  Set-Content -Path (Join-Path $dir 'chessg.ddd') -Value $g -NoNewline
  Copy-Item (Join-Path $worlds 'chess.state.ddd') (Join-Path $dir 'chessg.state.ddd')
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"
  $join = @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand')

  # --- A: six moves, kill, restart, the same board; four more, kill, restart, all ten
  $j1 = Join-Path $tmp 'j1.db'
  $s = Start-Server $dir $udp $j1
  $c = Start-Client 'play' ($join + @('--steps', '500') + (Moves-Args 120 $game[0..5]))
  $null = Finish $c 90
  $before = Board-Now $join 'before'
  Say-Board 'before the kill' $before (Expected $game[0..5])
  Check 'before the kill the board is the six moves played' (Same $before (Expected $game[0..5]))
  Kill-Server $s
  Write-Output "   store after six moves: $((Get-Item $j1).Length) bytes"
  $s = Start-Server $dir $udp $j1
  Write-Output ("   " + (Get-Content $s.out | Where-Object { $_ -match 'pegasus-server: store' } | Select-Object -First 1))
  $after = Board-Now $join 'after'
  Say-Board 'after the restart' $after $before
  Check 'after killing the server and starting it again on the same store, the board equals the board before, move for move' (Same $after $before)
  $c = Start-Client 'play2' ($join + @('--steps', '400') + (Moves-Args 120 $game[6..9]))
  $null = Finish $c 90
  Kill-Server $s
  $s = Start-Server $dir $udp $j1
  $after2 = Board-Now $join 'after2'
  Say-Board 'after the second restart' $after2 (Expected $game)
  Check 'moves played after a recovery are kept across a second kill: all ten moves stand' (Same $after2 (Expected $game))
  Kill-Server $s

  # --- H (W387): an old journal folder (written by the retired --journal, after six moves) beside a store file not yet there is
  #     read into it once: the board is the six moves, the folder is kept as journal.migrated-<time>, and a restart still has them
  #     (a snapshot lists every part by its number, so it only fits the world as it was then: with its waypoint in a folder of the
  #     old word, which counts as a part)
  $then = $g -replace '(?m)^  waypoint (start,.*;)', "  folder arrivals {`n    arrival `$1`n  }"
  foreach ($fx in @('chess-journal', 'chess-journal-snap')) {
    if ($fx -eq 'chess-journal-snap') { Set-Content -Path (Join-Path $dir 'chessg.ddd') -Value $then -NoNewline }
    $hd = Join-Path $tmp "h-$fx"
    New-Item -ItemType Directory -Force $hd | Out-Null
    Copy-Item -Recurse (Join-Path $here "fixtures\$fx") (Join-Path $hd 'journal')
    $jh = Join-Path $hd 'world.db'
    $s = Start-Server $dir $udp $jh
    Write-Output ("   " + (Get-Content $s.out | Where-Object { $_ -match 'old journal' } | Select-Object -First 2) -join ' / ')
    $mig = Board-Now $join 'migrated'
    Say-Board "H $fx, after the migration" $mig (Expected $game[0..5])
    Check "H $fx : the old journal's six moves stand in the new store" (Same $mig (Expected $game[0..5]))
    Check "H $fx : the journal folder is kept as journal.migrated-*, not as journal" ((@(Get-ChildItem $hd -Directory -Filter 'journal.migrated-*').Count -eq 1) -and -not (Test-Path (Join-Path $hd 'journal')))
    Kill-Server $s
    $s = Start-Server $dir $udp $jh
    $mig2 = Board-Now $join 'migrated2'
    Check "H $fx : a restart on the store alone has the same board" (Same $mig2 (Expected $game[0..5]))
    Kill-Server $s
  }
  Set-Content -Path (Join-Path $dir 'chessg.ddd') -Value $g -NoNewline

  # --- B: killed in the middle of the moves
  $j2 = Join-Path $tmp 'j2.db'
  $s = Start-Server $dir $udp $j2
  $c = Start-Client 'mid' ($join + @('--steps', '900') + (Moves-Args 120 $game))
  $null = Wait-Text $c.out 'sim: joined as person' 40
  # inside the ten moves: wait (up to 90 s) until the server has applied the fourth move's pick-up, not a fixed time (a busy machine missed 4 s)
  $null = Wait-Text $s.out 'press applied who=.* seq=7 step' 90
  Kill-Server $s
  Stop-Process -Id $c.proc.Id -Force -ErrorAction SilentlyContinue
  $s = Start-Server $dir $udp $j2
  $mid = Board-Now $join 'mid'
  # A move is two committed steps (W283: picked up, then put down), so the kill may leave the next piece picked up, standing
  # over its own square: that one piece is left out of the comparison
  $k = Prefix-Of $mid $game
  if ($k -lt 0) {
    for ($j = $game.Count - 1; $j -ge 0 -and $k -lt 0; $j--) {
      $next = $game[$j][0]; $rest = @{}; foreach ($n in $mid.Keys) { if ($n -ne $next) { $rest[$n] = $mid[$n] } }
      if ($mid.ContainsKey($next) -and $mid[$next] -ne (Spot-Of $game[$j][1]) -and (Prefix-Of $rest $game) -eq $j) { $k = $j; Write-Output "   (and $next is picked up, at $($mid[$next]))" }
    }
  }
  if ($k -lt 0) { Write-Output ("   board: " + (($mid.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)@$($_.Value)" }) -join ' ')) }
  Write-Output "   after a kill in the middle of the moves, the board holds the first $k moves"
  Check 'a kill in the middle of a game leaves a whole number of the moves played, in order, and more than two' ($k -ge 3)
  Kill-Server $s

  # --- F (W312, W346 over the store): a fresh world: its created rule has no piece held, so nothing moves
  $j3 = Join-Path $tmp 'j3.db'
  $s = Start-Server $dir $udp $j3
  $fresh = Board-Now $join 'fresh'
  Write-Output "   a new world after a client's 240 steps: $($fresh.Count) pieces away from the file"
  Check 'a new chess world on a store: no part moves' ($fresh.Count -eq 0)
  Kill-Server $s

  # --- F2 (W318, the brief's case F): each pick-up leaves the client in the same step as its put-down, as a stall delivers them;
  #     the server admits one press of a person a step, so the move is still made (-Mutant presses-bunched must fail this)
  $j6 = Join-Path $tmp 'j6.db'
  $s = Start-Server $dir $udp $j6
  $together = @(); $kk = 0
  foreach ($m in $game[0..2]) { $at = 120 + 30 * $kk++; $together += @('--press-part', "$at,pieces.$($m[0]).body", '--press-part', "$at,squares.sq[$($m[1])]") }
  $null = Finish (Start-Client 'together' ($join + @('--steps', '300') + $together)) 90
  $tg = Board-Now $join 'together2'
  Say-Board 'after clicks sent in pairs' $tg (Expected $game[0..2])
  Check 'a pick-up and its put-down that reach the server together still make the move' (Same $tg (Expected $game[0..2]))
  Kill-Server $s

  # --- G: killed between pick-up and put-down; the world's created rule, run on the start from the store, puts the piece back
  $j4 = Join-Path $tmp 'j4.db'
  $s = Start-Server $dir $udp $j4
  $piece = $game[0][0]
  $c = Start-Client 'hold' ($join + @('--steps', '400') + (Moves-Args 120 @(, $game[0])) + @('--press-part', "200,pieces.$piece.body"))
  $null = Finish $c 90
  Kill-Server $s
  $s = Start-Server $dir $udp $j4
  $back = Board-Now $join 'back'
  Say-Board 'after the restart' $back (Expected @(, $game[0]))
  Check 'after the restart from the store the held piece rests on its square (the board is the one move)' (Same $back (Expected @(, $game[0])))
  # and at the height a moved piece rests at (the same piece in A's board before the kill), not still lifted
  function Height-Of($tag) { [regex]::Match((Get-Content (Get-ChildItem $tmp -Filter "c-$tag-*.out" | Select-Object -Last 1).FullName -Raw), "pieces\.$([regex]::Escape($piece))\.body at \([-\d.]+, ([-\d.]+),").Groups[1].Value }
  $y = Height-Of 'back'; $rest = Height-Of 'before'
  Write-Output "   the client shows the piece's body at y $y (a moved piece rests at y $rest)"
  Check 'after the restart from the store the held piece is down, at the height a moved piece rests at' ($y -ne '' -and $rest -ne '' -and [math]::Abs([double]$y - [double]$rest) -lt 0.01)
  Kill-Server $s
  $s = Start-Server $dir $udp $j4
  $c = Start-Client 'empty' ($join + @('--steps', '300', '--press-part', "120,squares.sq[44]"))   # a square clicked with nothing held
  $null = Finish $c 60
  $again = Board-Now $join 'again'
  Check 'a second restart changes nothing: the same board, and a click on a square moves no piece' (Same $again $back)
  Kill-Server $s

  # --- G2: a piece that never moved, picked up, then the kill: after the restart no piece is away from the file
  $j5 = Join-Path $tmp 'j5.db'
  $s = Start-Server $dir $udp $j5
  $c = Start-Client 'hold2' ($join + @('--steps', '300', '--press-part', "120,pieces.whiteQueen.body"))
  $null = Finish $c 90
  Kill-Server $s
  $s = Start-Server $dir $udp $j5
  $home2 = Board-Now $join 'home'
  Write-Output "   never-moved piece picked up, killed, restarted: $($home2.Count) pieces away from the file"
  Check 'a piece that never moved and was held at the kill is back where the file puts it' ($home2.Count -eq 0)
  Kill-Server $s

  # --- E: no store
  $s = Start-Server $dir $udp ''
  $c = Start-Client 'nj' ($join + @('--steps', '300') + (Moves-Args 120 $game[0..1]))
  $null = Finish $c 60
  Kill-Server $s
  $s = Start-Server $dir $udp ''
  $nj = Board-Now $join 'nj2'
  Check 'without --store a restarted server starts the board afresh (the old path)' ($nj.Count -eq 0)
  Kill-Server $s
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:STORE_LOGS) { New-Item -ItemType Directory -Force $env:STORE_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:STORE_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'store-test: all passed'; exit 0 } else { Write-Output "store-test: $failed FAILED"; exit 1 }

# Alone: a server killed at exact moments, which the audit never ran beside the others
# Covers: pegasuscore/src/simactor.cone, pegasuscore/src/netplay.cone, pegasuscore/src/namedstore.cone, worldstore/src/storewriter.cone, pegasus/worlds/chess.ddd, pegasus/worlds/chess.state.ddd
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# A press is applied exactly once across a server crash (W321): the chess world's server on --store, killed by its own env var
# between a press's arrival and its commit (PEGASUS_PRESS_DIE_BEFORE=N) or after the commit and before the acknowledgement
# (PEGASUS_PRESS_DIE_AFTER=N); the client (--reconnect) dials again and sends its unacknowledged presses again.
#   pwsh -NoProfile -File pegasus\tools\press-once-test.ps1
# One move is two presses: seq 1 picks the piece up, seq 2 puts it down.
# A. die before the commit of seq 2: after the restart the move stands, and the server logs show "press applied seq=2" once.
#    Mutant (client PEGASUS_MUTANT=press-no-resend): the move is lost.
# B. die after the commit of seq 2, before the acknowledgement: the move stands once, "press applied seq=2" once (the resend is dropped).
#    Client mutant press-resend-all: the same. With that and the server's press-no-dedupe: "press applied seq=2" twice (the mutant's failure shows).
# C. the server is down longer than the press may be held: not sent again, the notice is said, the move does not happen.
#    Mutant (client press-resend-stale): it is sent again and the move happens.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
# -Mutants adds the runs broken on purpose (press-no-resend, created-no-wait, press-no-dedupe, press-resend-stale, writer-ack-early,
# press-mark-early), which the test must see. A merge does not run them: whoever changes this test runs it once with -Mutants and puts the
# log in their report. (press-resend-all, on the client of B's second run, is not one of them: it is how the server's drop is checked.)
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'

$tmp = Join-Path $env:TEMP "press-once-test-$PID"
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
function With-Env($vars, [scriptblock]$what) {
  foreach ($k in $vars.Keys) { Set-Item "Env:\$k" $vars[$k] }
  try { & $what } finally { foreach ($k in $vars.Keys) { Remove-Item "Env:\$k" -ErrorAction SilentlyContinue } }
}

# A server on 'port' with the store file 'db'; 'vars' are its environment
function Start-Server($dir, $port, $db, $vars = @{}) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  $a = @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/chessg.ddd", '--loopback', '--dev-names', '--store', $db)
  $p = With-Env $vars { Start-Process $srvExe -ArgumentList $a -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden }
  $script:procs += $p
  $null = Wait-Text $so "Serving on UDP port $port" 30
  [pscustomobject]@{ proc = $p; out = $so }
}
function Start-Client($tag, [string[]]$argv, $vars = @{}) {
  $script:serial++
  $so = Join-Path $tmp "c-$tag-$script:serial.out"
  $p = With-Env $vars { Start-Process $exe -ArgumentList (@('--no-audio') + $argv) -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "c-$tag-$script:serial.err") -PassThru -WindowStyle Hidden }
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Finish($c, $secs) {
  if (-not $c.proc.WaitForExit($secs * 1000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)" | Out-Host; Stop-Process -Id $c.proc.Id -Force }
  Get-Content $c.out -Raw
}
function Kill-Server($s) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) }

function Moves-Args($from, $moves, $together = $false) {
  $a = @(); $step = $from
  foreach ($m in $moves) {
    $a += @('--press-part', "$step,pieces.$($m[0]).body"); if (-not $together) { $step += 15 }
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
function Board-Now($join, $tag) { $c = Start-Client $tag ($join + @('--steps', '240')); $t = Finish $c 60; Read-Board $t }
function Applied-Count($servers, $seq) {
  $n = 0
  foreach ($s in $servers) { $n += @(Select-String -Path $s.out -Pattern "press applied who=.* seq=$seq step" -ErrorAction SilentlyContinue).Count }
  $n
}
$move = @(, @('wp[4]', 28))

# One case: a server with 'srvVars' runs a client playing one move (--reconnect, 'cliVars'); when the server ends by its own
# hand it is started again after 'downSecs' on the same store, with 'srvVars2'. Returns the board the client's own final
# read sees, the board a fresh client sees, and the servers.
function Run-Case($name, $srvVars, $cliVars, $downSecs, $srvVars2 = @{}, $together = $false) {
  $db = Join-Path $tmp "$name.db"
  $s1 = Start-Server $script:dir $script:udp $db $srvVars
  $c = Start-Client $name ($script:join + @('--reconnect', '--steps', '900') + (Moves-Args 120 $move $together)) $cliVars
  $null = $s1.proc.WaitForExit(60000)
  if (-not $s1.proc.HasExited) { Write-Output "   the server did not end by its own hand ($name)"; Kill-Server $s1 }
  Start-Sleep -Seconds $downSecs
  $s2 = Start-Server $script:dir $script:udp $db $srvVars2
  $text = Finish $c 150
  $board = Board-Now $script:join "$name-after"
  Kill-Server $s2
  [pscustomobject]@{ board = $board; text = $text; servers = @($s1, $s2) }
}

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
  for ($i = 0; $i -lt 50 -and $fport -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"
  $join = @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand')
  $want = Expected $move
  $long = @{ PEGASUS_PRESS_TOO_LATE_MS = '120000' }    # a restart takes seconds: only case C wants a press to go stale

  # --- A: die before the commit of the put-down
  $r = Run-Case 'a' @{ PEGASUS_PRESS_DIE_BEFORE = '2' } $long 1 $long
  Say-Board 'A' $r.board $want
  Check 'A: after a crash before the commit, the rejoined client sends the press again and the move stands' (Same $r.board $want)
  Check 'A: the put-down was applied once (one "press applied seq=2" in the two servers'' logs)' ((Applied-Count $r.servers 2) -eq 1)
  if ($Mutants) {
    $m = @{ PEGASUS_PRESS_TOO_LATE_MS = '120000'; PEGASUS_MUTANT = 'press-no-resend' }
    $r = Run-Case 'am' @{ PEGASUS_PRESS_DIE_BEFORE = '2' } $m 1 $long
    Say-Board 'A mutant press-no-resend' $r.board $want
    Check 'A mutant (no resend): the move is lost, so this test sees the loss' (-not (Same $r.board $want))

    $r = Run-Case 'an' @{ PEGASUS_PRESS_DIE_BEFORE = '2' } $long 1 @{ PEGASUS_MUTANT = 'created-no-wait'; PEGASUS_PRESS_TOO_LATE_MS = '120000' }
    Say-Board 'A mutant created-no-wait' $r.board $want
    Check 'A mutant (created rules at once after the restart): the held piece is put back, the re-sent put-down finds nothing held, the move is lost' (-not (Same $r.board $want))
  }

  # --- B: die after the commit, before the acknowledgement
  $r = Run-Case 'b' @{ PEGASUS_PRESS_DIE_AFTER = '2' } $long 1 $long
  Say-Board 'B' $r.board $want
  Check 'B: after a crash after the commit, the move stands' (Same $r.board $want)
  Check 'B: the put-down was applied once' ((Applied-Count $r.servers 2) -eq 1)
  $m = @{ PEGASUS_PRESS_TOO_LATE_MS = '120000'; PEGASUS_MUTANT = 'press-resend-all' }
  $r = Run-Case 'bs' @{ PEGASUS_PRESS_DIE_AFTER = '2' } $m 1 $long
  Check 'B: a client that sends every held press again, the server drops the repeat: applied once, the move stands' ((Applied-Count $r.servers 2) -eq 1 -and (Same $r.board $want))
  if ($Mutants) {
    $r = Run-Case 'bm' @{ PEGASUS_PRESS_DIE_AFTER = '2' } $m 1 @{ PEGASUS_MUTANT = 'press-no-dedupe'; PEGASUS_PRESS_TOO_LATE_MS = '120000' }
    Write-Output "   B mutant: put-down applied $(Applied-Count $r.servers 2) times"
    Check 'B mutant (no duplicate check): the put-down is applied twice, so this test sees it' ((Applied-Count $r.servers 2) -eq 2)
  }

  # --- C: a press held too long is not sent again, and the person is told
  $short = @{ PEGASUS_PRESS_TOO_LATE_MS = '1500' }
  $r = Run-Case 'c' @{ PEGASUS_PRESS_DIE_BEFORE = '1' } $short 5
  Say-Board 'C' $r.board $want
  Check 'C: a press older than its limit is not sent again: no press applied, no piece moved' ((Applied-Count $r.servers 1) -eq 0 -and $r.board.Count -eq 0)
  Check 'C: the client says the last action did not go through' ($r.text -match "notice: your last action didn't go through")
  if ($Mutants) {
    $m = @{ PEGASUS_PRESS_TOO_LATE_MS = '1500'; PEGASUS_MUTANT = 'press-resend-stale' }
    $r = Run-Case 'cm' @{ PEGASUS_PRESS_DIE_BEFORE = '1' } $m 5
    Check 'C mutant (resend a stale press): it is sent and the move happens, so this test sees it' (Same $r.board $want)
  }

  # --- D (W394): the holder does not come back. The store has an `applied` row (the pick-up), so after the restart the world's
  # `created` rules wait out the resume window, then put the held piece back on its square. A client that comes after the window
  # sees nothing moved. Mutant (server created-no-wait): the rules run at once, with no wait logged.
  function Run-Holder($name, $srvVars2) {
    $db = Join-Path $tmp "$name.db"
    $s1 = Start-Server $script:dir $script:udp $db @{ PEGASUS_PRESS_DIE_AFTER = '1' }
    $c = Start-Client $name ($script:join + @('--steps', '600') + (Moves-Args 120 $script:move))      # no --reconnect: it does not come back
    $null = $s1.proc.WaitForExit(60000)
    if (-not $s1.proc.HasExited) { Write-Output "   the server did not end by its own hand ($name)"; Kill-Server $s1 }
    $null = Finish $c 60
    $s2 = Start-Server $script:dir $script:udp $db $srvVars2
    Start-Sleep -Seconds 5                                           # past the window of 3 s
    $board = Board-Now $script:join "$name-after"
    Kill-Server $s2
    [pscustomobject]@{ board = $board; servers = @($s1, $s2) }
  }
  $win = @{ PEGASUS_PRESS_TOO_LATE_MS = '3000' }
  $r = Run-Holder 'd' $win
  Say-Board 'D' $r.board @{}
  Check 'D: the restarted server says its created rules wait for people to come back' (@(Select-String -Path $r.servers[1].out -Pattern 'created rules wait 3000 ms for people to come back').Count -eq 1)
  Check 'D: the holder did not come back, so after the window the created rules ran' (@(Select-String -Path $r.servers[1].out -Pattern 'created rules run: the window has passed').Count -eq 1)
  Check 'D: the held piece is back on its square (nothing moved)' ($r.board.Count -eq 0)
  if ($Mutants) {
    $win2 = @{ PEGASUS_PRESS_TOO_LATE_MS = '3000'; PEGASUS_MUTANT = 'created-no-wait' }
    $r = Run-Holder 'dm' $win2
    Check 'D mutant (created at once): no wait is logged, so this test sees it' (@(Select-String -Path $r.servers[1].out -Pattern 'created rules wait').Count -eq 0)
  }

  # --- E (W386): the commit is slow (PEGASUS_STORE_SLOW_MS=3000), and the server dies 3 steps after the put-down was applied, before its
  # commit landed (PEGASUS_PRESS_DIE_LATE=2). Nobody was told it was kept, so the client sends it again: the move stands, once.
  # Mutant (server writer-ack-early): the client is told at once, does not send again, and the move is lost.
  $r = Run-Case 'e' @{ PEGASUS_PRESS_DIE_LATE = '2'; PEGASUS_STORE_SLOW_MS = '3000' } $long 1 $long
  Say-Board 'E' $r.board $want
  Check 'E: a crash after the press was applied but before its commit: the press is sent again and the move stands' (Same $r.board $want)
  Check 'E: the put-down was acknowledged once only (after its commit)' ((Applied-Count $r.servers 2) -eq 1)
  if ($Mutants) {
    $r = Run-Case 'em' @{ PEGASUS_PRESS_DIE_LATE = '2'; PEGASUS_STORE_SLOW_MS = '3000'; PEGASUS_MUTANT = 'writer-ack-early' } $long 1 $long
    Say-Board 'E mutant writer-ack-early' $r.board $want
    Check 'E mutant (told before the commit): the move is lost, so this test sees it' (-not (Same $r.board $want))
  }

  # --- H (W402): the pick-up and the put-down leave the client in the same step; the server admits one press of a person a step, so the
  # put-down waits for the next one. The server dies after the pick-up's commit (PEGASUS_PRESS_DIE_AFTER=1), while the put-down waits:
  # the put-down was not applied, so it must not be recorded as applied: the client sends it again and the move stands.
  # (A mutant that records a waiting press as applied on arrival survived this case: its record lands in the commit of the step the press runs in.)
  # The death is timed by the step, not the clock: PEGASUS_PRESS_DIE_COMMIT=1 ends the server right after the commit of the step that applied the
  # pick-up, before the next step, so the put-down is always still waiting. Mutant (server press-mark-early): the put-down's mark was
  # committed with the pick-up's step, the client is not asked to send it again, and the move is lost.
  # The server admits each press 3 steps late (PEGASUS_PRESS_LAG=3, as a stall would), so the put-down has arrived, and waits, when the pick-up is applied.
  $r = Run-Case 'h' @{ PEGASUS_PRESS_DIE_COMMIT = '1'; PEGASUS_PRESS_LAG = '3' } $long 1 $long $true
  Say-Board 'H' $r.board $want
  Check 'H: a crash right after the pick-up'' commit, while the put-down waits for its step: it is sent again and the move stands' (Same $r.board $want)
  Check 'H: the server died by the hook (not by luck)' (@(Select-String -Path $r.servers[0].out -Pattern 'right after its commit \(PEGASUS_PRESS_DIE_COMMIT\)').Count -eq 1)
  if ($Mutants) {
    $r = Run-Case 'hm' @{ PEGASUS_PRESS_DIE_COMMIT = '1'; PEGASUS_PRESS_LAG = '3'; PEGASUS_MUTANT = 'press-mark-early' } $long 1 $long $true
    Say-Board 'H mutant press-mark-early' $r.board $want
    Check 'H mutant (a waiting press marked applied on arrival): the move is lost, so this test sees it' (-not (Same $r.board $want))
  }
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:PRESS_LOGS) { New-Item -ItemType Directory -Force $env:PRESS_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:PRESS_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'press-once-test: all passed'; exit 0 } else { Write-Output "press-once-test: $failed FAILED"; exit 1 }

# Alone: it counts the steps a server drops as late
# Covers: worldstore/src/*.cone, pegasuscore/src/namedstore.cone, pegasuscore/src/simactor.cone, pegasus/worlds/chess.ddd, pegasus/worlds/chess.state.ddd
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# The world store's writer (W386): the step does not wait for the disk, and a clean stop commits what was queued.
#   pwsh -NoProfile -File pegasus\tools\writer-test.ps1
# F. a disk made slow on purpose (PEGASUS_STORE_SLOW_MS=200 per commit) does not slow the step: the same run with and without the delay
#    drops about the same number of steps as late (a stall of the step would drop some per commit).
#    Mutant (server sim-waits-for-commit): the step waits for each commit, and drops more.
# G. a clean stop commits what was queued: the server ends at its step 600 while a commit of a late move (3 s each) is still on;
#    after a restart on the same store the move stands. Mutant (server writer-skip-close): it does not, and the move is lost.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
# -Mutants adds the runs broken on purpose (sim-waits-for-commit, writer-skip-close), which the test must see. A merge does not run them:
# whoever changes this test runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'

$tmp = Join-Path $env:TEMP "writer-test-$PID"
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
function Start-Server($dir, $port, $db, $vars = @{}, [string[]]$more = @()) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  $a = @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/chessg.ddd", '--loopback', '--dev-names', '--store', $db) + $more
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
function Run-Case($name, $srvVars, $cliVars, $downSecs, $srvVars2 = @{}) {
  $db = Join-Path $tmp "$name.db"
  $s1 = Start-Server $script:dir $script:udp $db $srvVars
  $c = Start-Client $name ($script:join + @('--reconnect', '--steps', '900') + (Moves-Args 120 $move)) $cliVars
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

  function Late-Of($file) { if ((Get-Content $file -Raw) -match 'sim: (\d+) steps, (\d+) dropped as late') { [int]$Matches[2] } else { -1 } }
  function Run-Steady($name, $vars, $moveFrom) {
    $db = Join-Path $tmp "$name.db"
    $s1 = Start-Server $script:dir $script:udp $db $vars @('--steps', '600')
    $c = Start-Client $name ($script:join + @('--steps', '900') + (Moves-Args $moveFrom $script:move))
    $null = $s1.proc.WaitForExit(90000)
    if (-not $s1.proc.HasExited) { Write-Output "   the server did not end by its own hand ($name)"; Kill-Server $s1 }
    $null = Finish $c 60
    [pscustomobject]@{ db = $db; server = $s1; late = (Late-Of $s1.out) }
  }
  $r0 = Run-Steady 'f0' @{} 120
  $r1 = Run-Steady 'f1' @{ PEGASUS_STORE_SLOW_MS = '200' } 120
  Write-Output "   F: dropped as late: no delay $($r0.late), 200 ms per commit $($r1.late)"
  Check 'F: both runs ended with their step count line' ($r0.late -ge 0 -and $r1.late -ge 0)
  Check 'F: a 200 ms commit does not stall the step (no more than 2 more steps dropped than without it)' ($r1.late -le $r0.late + 2)
  if ($Mutants) {
    $r2 = Run-Steady 'f2' @{ PEGASUS_STORE_SLOW_MS = '200'; PEGASUS_MUTANT = 'sim-waits-for-commit' } 120
    Write-Output "   F mutant: dropped as late $($r2.late)"
    Check 'F mutant (the step waits for the commit): steps are dropped, so this test sees it' ($r2.late -gt $r0.late + 2)
  }

  function Run-Stop($name, $vars) {
    $r = Run-Steady $name $vars 470
    $s2 = Start-Server $script:dir $script:udp $r.db @{}
    $board = Board-Now $script:join "$name-after"
    Kill-Server $s2
    [pscustomobject]@{ board = $board; server = $r.server }
  }
  $r = Run-Stop 'g' @{ PEGASUS_STORE_SLOW_MS = '3000' }
  Say-Board 'G' $r.board $want
  Check 'G: the server said its store was closed' (@(Select-String -Path $r.server.out -Pattern 'sim: store closed, \d+ commits').Count -eq 1)
  Check 'G: after a clean stop with a commit still on, the move stands' (Same $r.board $want)
  if ($Mutants) {
    $r = Run-Stop 'gm' @{ PEGASUS_STORE_SLOW_MS = '3000'; PEGASUS_MUTANT = 'writer-skip-close' }
    Say-Board 'G mutant writer-skip-close' $r.board $want
    Check 'G mutant (no commit at close): the move is lost, so this test sees it' (-not (Same $r.board $want))
  }
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:WRITER_LOGS) { New-Item -ItemType Directory -Force $env:WRITER_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:WRITER_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'writer-test: all passed'; exit 0 } else { Write-Output "writer-test: $failed FAILED"; exit 1 }

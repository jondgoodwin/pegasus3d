# Covers: pegasus/worlds/chess.ddd, pegasus/worlds/chess.state.ddd, pegasuscore/src/partsync.cone, pegasuscore/src/simactor.cone
# Covers: pegasus/tools/fixtures/portala.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# The shared chessboard (W229): chess.ddd run by pegasus-server keeps where the pieces were put, end to end on loopback.
#   pwsh tools\chess-test.ps1 [-Mutant NAME]
# The worlds are made in a temp folder: chessa (portala.ddd, a local world with a door to chessg) and chessg (chess.ddd, its
# rendering file pointing at the server, a door back), served over https on loopback while pegasus-server runs chessg.
# What a client sees is read from its end-of-run "final part" lines: the pieces it shows away from where the file puts them.
# A piece moved to square (file, rank) stands at x = -1.75 + 0.5 file, z = 1.75 - 0.5 rank, whatever it stood on before.
# 1. a second client, there from the start, moves one piece; the person crosses from chessa, moves three, crosses out;
#    crossing in again, the person sees all four where they were left, and so does the second client;
# 2. all 32 pieces are moved (more than one snapshot packet holds), then someone joins for the first time and
#    sees every one of them on its square;
# 3. everyone leaves; someone comes later and finds the board as it was left;
# 4. a restarted server starts the board again: every piece at home.
# -Mutant runs the server with PEGASUS_MUTANT=NAME; the run must then FAIL: pieces-forgotten (the server starts the board
#    again once nobody is there); no-hover (a picked piece does not lift); no-drop (a placed piece forgets its drop and stays
#    4 cm up); to-keeps-now (W290: a level glide keeps the mid-lift height, so a quick place lands low).
# Every client is headless (--steps with no --shot): no window, nothing drawn, no GPU. Every run is --no-audio. Prints PASS or
# FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'

$tmp = Join-Path $env:TEMP "chess-test-$PID"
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

function Start-Server($dir, $port, $tag) {
  $so = Join-Path $tmp "s-$tag.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/chessg.ddd", '--loopback', '--dev-names') `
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
  if (-not $c.proc.WaitForExit($secs * 1000)) {
    Write-Output "   TIMEOUT pid $($c.proc.Id) after $secs s; its output so far ends:" | Out-Host
    if (Test-Path $c.out) { Get-Content $c.out -Tail 6 | ForEach-Object { Write-Output "     $_" | Out-Host } }
    Stop-Process -Id $c.proc.Id -Force
  }
  Get-Content $c.out -Raw
}

# Presses that move each of 'moves' (piece, square number = 8 rank + file), from step 'from', 15 steps apart
function Moves-Args($from, $moves) {
  $a = @(); $step = $from
  foreach ($m in $moves) {
    $a += @('--press-part', "$step,pieces.$($m[0]).body"); $step += 15
    $a += @('--press-part', "$step,squares.sq[$($m[1])]"); $step += 15
  }
  $a
}
# Where each moved piece must stand: "x,z" by the piece's name
function Spot-Of($square) { '{0:0.00},{1:0.00}' -f (-1.75 + 0.5 * ($square % 8)), (1.75 - 0.5 * [math]::Floor($square / 8)) }
function Expected($moves) { $h = @{}; foreach ($m in $moves) { $h[$m[0]] = Spot-Of $m[1] }; $h }
# What a client saw at its end: each piece it shows away from its place in the file, "x,z" by name
function Read-Board($text) {
  $h = @{}
  foreach ($m in [regex]::Matches($text, 'final part \S*?pieces\.(\S+?)\.body at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')) {
    $h[$m.Groups[1].Value] = '{0:0.00},{1:0.00}' -f [double]$m.Groups[2].Value, [double]$m.Groups[4].Value
  }
  $h
}
# The height a client shows a piece at in its end-of-run "final part" lines, or $null if it shows it nowhere
function Read-Y($text, $piece) {
  $m = [regex]::Match($text, 'final part \S*?pieces\.' + [regex]::Escape($piece) + '\.body at \(([-\d.]+), ([-\d.]+), ([-\d.]+)\)')
  if ($m.Success) { [double]$m.Groups[2].Value } else { $null }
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
function Hashes-Agree($text) { ($text -match 'check part hashes[^\r\n]*') -and ($text -notmatch 'part states hash differently|check part hashes[^\r\n]*FAIL') }

# the moves (piece, square): all 32 pieces in all, each to an empty square
$first = @(, @('wp[7]', 31))                                          # the second client: h2 to h4
$three = @(@('wp[0]', 24), @('whiteKnight', 18), @('bp[7]', 39))      # the person: a2 to a4, the knight b1 to c3, h7 to h5
# every other piece of the 32, each to one of the squares of ranks 3 to 6 not yet used
$all = @((0..7 | ForEach-Object { "wp[$_]" }) + (0..7 | ForEach-Object { "bp[$_]" }))
foreach ($c in 'white', 'black') { foreach ($k in 'Rook', 'Knight', 'Bishop', 'Queen', 'King', 'Bishop2', 'Knight2', 'Rook2') { $all += "$c$k" } }
$used = @($first + $three | ForEach-Object { $_[1] })
$moved = @($first + $three | ForEach-Object { $_[0] })
$free = @(16..47 | Where-Object { $used -notcontains $_ })
$rest = @($all | Where-Object { $moved -notcontains $_ })
$many = @(0..($rest.Count - 1) | ForEach-Object { , @($rest[$_], $free[$_]) })

try {
  $dir = Join-Path $tmp 'w'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $udp = Free-Udp
  # (the door 3 m along the script's walk, so the crossing is over early and later presses land in the chess world)
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: chessg' -replace '(?m)^world portala\b', 'world chessa' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'chessa.ddd') -Value $a -NoNewline
  $door = "  part door: box(width: 1.2, height: 2.2, depth: 0.2), material: materials.frame, at: (0, 0, 8.4) {`n    portal(self, to: chessa, waypoint: start, arrive: instant, mouth: 0.9 m, near: 2 m);`n  }`n"
  $g = (Get-Content (Join-Path $worlds 'chess.ddd') -Raw) -replace '(?m)^world chess\b', 'world chessg' -replace 'worldState\(file: "chess\.state\.ddd"\)', "worldState(server: `"localhost:$udp`")"
  $g = $g -replace '(?m)^  light sun:', ($door + '  light sun:')
  # (the test's eye is high above the arrival, so a scripted press reaches every piece and square: from 3.2 m the front pieces hide some)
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

  # --- 1: two clients and the crossing
  $s = Start-Server $dir $udp 'keep'
  $watch = Start-Client 'watch' ($join + @('--steps', '1500') + (Moves-Args 120 $first))
  $null = Wait-Text $watch.out 'sim: joined as person' 40
  $c1 = Start-Client 'move' (@('--world', "$base/chessa.ddd", '--steps', '900', '--no-proximity', '--cross-at', '60', '--cross-back-at', '600') + (Moves-Args 360 $three))
  $t1 = Finish $c1 60
  Check 'the person crossed into the chess world and back out' (($t1 -match 'the person inhabits zone 1') -and ($t1 -match 'the person inhabits zone 2') -and ($t1 -match 'zone 1 retired'))
  $want = Expected ($first + $three)
  $c2 = Start-Client 'back' @('--world', "$base/chessa.ddd", '--steps', '600', '--no-proximity', '--cross-at', '60')
  $b2 = Read-Board (Finish $c2 60)
  Say-Board 'the person, back again,' $b2 $want
  Check 'crossing in again, the four moved pieces stand where they were put' (Same $b2 $want)
  $tw = Finish $watch 60
  $bw = Read-Board $tw
  Say-Board 'the second client' $bw $want
  Check 'the second client, there throughout, sees the same board' (Same $bw $want)
  Check 'the second client''s part states hash as the server''s' (Hashes-Agree $tw)

  # --- 2: every piece moved, then a first-time joiner
  $c3 = Start-Client 'many' ($join + @('--steps', '1140') + (Moves-Args 120 $many))
  $null = Finish $c3 90
  $want = Expected ($first + $three + $many)
  $c4 = Start-Client 'late' ($join + @('--steps', '240'))
  $t4 = Finish $c4 60
  $b4 = Read-Board $t4
  Say-Board 'someone joining later' $b4 $want
  Check "someone joining later sees all $($want.Count) moved pieces on their squares" (Same $b4 $want)
  Check 'the later joiner''s part states hash as the server''s' (Hashes-Agree $t4)
  $log = Get-Content $s.out -Raw
  Write-Output "   the server ran $(([regex]::Matches($log, ' glides to ')).Count) glides"
  ($log -split "`n") | Where-Object { $_ -match 'shared snapshot to person' } | Select-Object -Last 1 | ForEach-Object { Write-Output "   $($_.Trim())" }

  # --- 3: nobody there for a while
  Start-Sleep -Seconds 5
  $c5 = Start-Client 'after' ($join + @('--steps', '240'))
  $b5 = Read-Board (Finish $c5 60)
  Say-Board 'someone coming to an empty world' $b5 $want
  Check 'with everyone gone and then someone back, the board is as it was left' (Same $b5 $want)
  Check 'a client fetched the state file, to know what can be used' ([bool](Select-String -Path (Join-Path $tmp 'f.err') -Pattern 'chessg.state' -Quiet))
  Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue
  $null = $s.proc.WaitForExit(5000)

  # --- 4: the same server program started again
  $s4 = Start-Server $dir $udp 'restart'
  $c6 = Start-Client 'restart' ($join + @('--steps', '240'))
  $t6 = Finish $c6 60
  $b6 = Read-Board $t6
  Say-Board 'after a restart,' $b6 @{}
  Check 'a restarted server starts the board afresh: every piece at home' (($b6.Count -eq 0) -and ($t6 -match 'sim: joined as person'))

  # --- 5 (W283): a picked piece lifts 4 cm and the place brings it down; the run ends while a piece is held
  $c7 = Start-Client 'placed' ($join + @('--steps', '300') + (Moves-Args 120 @(, @('wp[4]', 36))))
  $y7 = Read-Y (Finish $c7 60) 'wp[4]'
  Write-Output "   a pawn picked and placed stands at y $y7 (the board is at 0.1)"
  Check 'a placed piece stands on the board: y 0.1, the lift undone' ($null -ne $y7 -and [math]::Abs($y7 - 0.1) -lt 0.003)
  $c8 = Start-Client 'held' ($join + @('--steps', '300', '--press-part', '120,pieces.wp[5].body'))
  $y8 = Read-Y (Finish $c8 60) 'wp[5]'
  Write-Output "   a pawn picked and held stands at y $y8 (the board is at 0.1, the lift 0.04)"
  Check 'a picked piece, still held when the run ends, is lifted 4 cm: y 0.14' ($null -ne $y8 -and [math]::Abs($y8 - 0.14) -lt 0.003)
  # --- 6 (W290): placed 0.05 s (3 steps) after the pick, while the lift is still running: the level glide keeps the lift's
  #     height, so the drop still lands on the board (the mutant to-keeps-now keeps the mid-lift height: the piece lands low)
  $c9 = Start-Client 'quick' ($join + @('--steps', '300', '--press-part', '120,pieces.wp[3].body', '--press-part', '123,squares.sq[35]'))
  $y9 = Read-Y (Finish $c9 60) 'wp[3]'
  Write-Output "   a pawn placed 0.05 s after the pick stands at y $y9 (the board is at 0.1)"
  Check 'a piece placed while its lift is running still lands on the board: y 0.1' ($null -ne $y9 -and [math]::Abs($y9 - 0.1) -lt 0.003)
  Stop-Process -Id $s4.proc.Id -Force -ErrorAction SilentlyContinue
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:CHESS_LOGS) { New-Item -ItemType Directory -Force $env:CHESS_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:CHESS_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'chess-test: all passed'; exit 0 } else { Write-Output "chess-test: $failed FAILED"; exit 1 }

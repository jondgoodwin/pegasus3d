# The chess world's server comes back where it was (W278): chess.ddd run by pegasus-server --journal, killed and started again, end to end on loopback.
#   pwsh tools\journal-test.ps1 [-Mutant NAME]
# Built from chess-test.ps1's world (chessg, served over https on loopback; every client headless). What a client sees is read from
# its end-of-run "final part" lines, the pieces it shows away from where the file puts them. A piece moved to square (file, rank)
# stands at x = -1.75 + 0.5 file, z = 1.75 - 0.5 rank.
# A. N moves played, the server process killed by its id, started again on the same journal folder, a client joins: the board
#    equals the board before the kill, move for move; more moves are played, killed again, and all are there.
# B. a kill in the middle of a game's moves: after the restart the board is a whole number of the moves played, in order.
# C. the server dies after writing its second snapshot and before rotating the log (PEGASUS_JOURNAL_DIE): the restart has the
#    four moves; with that newest snapshot then damaged, the restart falls back to the first snapshot and the log, same board.
# D. a torn last record (the log file cut inside its last record): the restart has everything before it, drops the step, and the
#    journal goes on working: a later move is kept across another restart.
# E. without --journal a restarted server starts the board afresh (the old path, unchanged).
# F. (W312) a new world: its created rule moves no part and commits nothing.
# G. (W312) killed between a pick-up and its put-down: the created rule puts the piece back and clears `held`; a second restart changes
#    nothing.
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: journal-skip-recover (the server leaves the old journal unread),
# created-glide-dropped (G: a created rule's glide is not started). fresh-held (F) is the test's own: the served world starts with a piece held.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
#
# (W318) Case A runs with PEGASUS_NETDIAG and says, for every move whose piece is not where it should be after a restart, which of
# two things happened, from the records: cause 1, the click never became a move (not sent, not received, or the rules made no
# glide of it), or cause 2, the server applied the move and the journal lost it (no record on disk, or on disk and not recovered).
# -CaseA runs case A alone. -Mutant journal-skip-commit (one landed move never written) must be reported as cause 2.
param([string]$Mutant = '', [switch]$CaseA)
$here = Split-Path -Parent $PSCommandPath
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'

$tmp = Join-Path $env:TEMP "journal-test-$PID"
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

# A server on 'port' with the journal folder 'jdir' (empty: none); 'die' sets PEGASUS_JOURNAL_DIE
function Start-Server($dir, $port, $jdir, $every, $die) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  if ($die) { $env:PEGASUS_JOURNAL_DIE = '1' }
  $a = @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/chessg.ddd", '--loopback')
  if ($jdir -ne '') { $a += @('--journal', $jdir, '--journal-snapshot-every', "$every") }
  $p = Start-Process $srvExe -ArgumentList $a -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
  Remove-Item Env:\PEGASUS_JOURNAL_DIE -ErrorAction SilentlyContinue
  $script:procs += $p
  if (-not (Wait-Text $so "Serving on UDP port $port" 30)) { Write-Host "FAIL: the server did not start: $srvExe (output: $so)"; exit 1 }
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
# (W312) A client that never joined shows an untouched board, which would pass a "nothing moved" check: try again, and give up loudly
function Board-Now($join, $tag) {
  foreach ($try in 1..3) {
    $c = Start-Client $tag ($join + @('--steps', '240')); $t = Finish $c 60
    if ("$t" -match 'sim: joined as person') { return Read-Board $t }
    Write-Output "   (${tag}: the client did not join, try $try)" | Out-Host
  }
  throw "$tag`: no client joined in three tries"
}
function Journal-Size($jdir) { [int](Get-ChildItem $jdir -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum }
# The server's "pegasus-server: journal ..." line. The server is still running, so its redirected output fills as it starts: wait (up
# to 30 s) for the line to be there whole (ending in a newline) rather than read the file once and find it not yet written (flake, 4 Dec).
function Journal-Line($s) {
  for ($w = 0; $w -lt 300; $w++) {
    $txt = ''; try { $fs = [System.IO.File]::Open($s.out, 'Open', 'Read', 'ReadWrite'); try { $txt = (New-Object System.IO.StreamReader $fs).ReadToEnd() } finally { $fs.Close() } } catch { }   # shared: the server still has it open
    $l = ($txt -split "`n") | Select-Object -SkipLast 1 | Where-Object { $_ -match 'pegasus-server: journal' } | Select-Object -First 1
    if ($l) { return $l }
    Start-Sleep -Milliseconds 100
  }
  $null
}
# The records of a journal's logs, in order (crc u32, length u32, lsn u64, kind u32, then the data); a field record (kind 1) has its
# value, a landing (2) or checkpointed offset (3) its slot and offset
function Journal-Records($jdir) {
  foreach ($f in Get-ChildItem $jdir -File -Filter 'log-*.wal' -ErrorAction SilentlyContinue | Sort-Object Name) {
    $fs = [System.IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite'); $ms = New-Object System.IO.MemoryStream; $fs.CopyTo($ms); $fs.Close()   # shared: a server may have it open
    $b = $ms.ToArray(); $o = 0
    while ($o + 20 -le $b.Length) {
      $l = [int][BitConverter]::ToUInt32($b, $o + 4); if ($o + 20 + $l -gt $b.Length) { break }
      $kind = [BitConverter]::ToUInt32($b, $o + 16); $d = $o + 20     # unsigned: worldjournal's own records use kinds past Int32
      $r = [pscustomobject]@{ kind = $kind; slot = -1; v = $null; value = $null }
      if ($kind -eq 1) { $r.value = [BitConverter]::ToDouble($b, $d + 4) }
      if ($kind -eq 2 -or $kind -eq 3) { $r.slot = [int][BitConverter]::ToUInt32($b, $d); $r.v = @(0, 1, 2 | ForEach-Object { [BitConverter]::ToDouble($b, $d + 4 + 8 * $_) }) }
      $r
      $o += 20 + $l
    }
  }
}
function Newest($jdir, $pat) { Get-ChildItem $jdir -File -Filter $pat | Sort-Object Name | Select-Object -Last 1 }

# The highest lsn the journal folder holds: its newest snapshot's, and the whole records of its log segments
function Disk-Lsns($jdir) {
  $have = @{}; $snap = [uint64]0
  foreach ($f in @(Get-ChildItem $jdir -File -Filter 'snap-*.snap')) { $n = [Convert]::ToUInt64($f.BaseName.Substring(5), 16); if ($n -gt $snap) { $snap = $n } }
  foreach ($f in @(Get-ChildItem $jdir -File -Filter 'log-*.wal')) {
    $b = [System.IO.File]::ReadAllBytes($f.FullName); $o = 0
    while ($o + 20 -le $b.Length) { $l = [int][BitConverter]::ToUInt32($b, $o + 4); if ($o + 20 + $l -gt $b.Length) { break }; $have[[BitConverter]::ToUInt64($b, $o + 8)] = $true; $o += 20 + $l }
  }
  [pscustomobject]@{ snap = $snap; records = $have }
}
# Each of 'moves' as the records of one server run tell it: the client's log, the server's, the journal as the kill left it
# ('disk'), the boards the server sent before the kill ('shown') and the board after the restart ('after')
function Classify($moves, $clientOut, $serverOut, $disk, $shown, $after) {
  $cl = @(Get-Content $clientOut); $sl = @(Get-Content $serverOut)
  foreach ($m in $moves) {
    $piece = [regex]::Escape("pieces.$($m[0]).body"); $square = [regex]::Escape("squares.sq[$($m[1])]")
    $want = (Spot-Of $m[1]); $x, $z = $want -split ','
    if ($after[$m[0]] -eq $want) { continue }
    $sent = @(@($piece, $square) | ForEach-Object { $re = "^presslog sent step \d+ part .*$_"; @($cl -match $re).Count })
    $got = @(@($piece, $square) | ForEach-Object { $re = "^presslog received step (\d+) part .*$_"; $hit = @($sl -match $re) | Select-Object -First 1; if ($hit -match $re) { $Matches[1] } else { '-' } })
    # (the piece's LAST glide is what the server applied: an earlier one to the square, overridden since, is no loss)
    $glide = $null; $last = $null
    foreach ($line in $sl) {
      if ($line -match "^presslog glide step (\d+) slot (\d+) part \S*pieces\.$([regex]::Escape($m[0]))\.\S* to (\S+) (\S+)") {
        $last = @{ step = [int]$Matches[1]; slot = $Matches[2]; x = [double]$Matches[3]; z = [double]$Matches[4] }
      }
    }
    if ($last -and [math]::Abs($last.x - [double]$x) -lt 0.05 -and [math]::Abs($last.z - [double]$z) -lt 0.05) { $glide = $last }
    $out = $shown | ForEach-Object { $_[$m[0]] -eq $want }
    $facts = "clicks sent $($sent -join '/'), received at server step $($got -join '/'), snapshot held the move: $(@($out) -join '/'), after restart at $($after[$m[0]])"
    if (-not $glide) {
      $why = if ($sent[0] -eq 0 -or $sent[1] -eq 0) { 'the client did not send both clicks as aimed' }
             elseif ($got[0] -eq '-' -or $got[1] -eq '-') { 'the server did not receive both clicks' }
             elseif ($got[0] -eq $got[1]) { 'both clicks reached the server in one step: the put-down saw nothing held' }
             else { 'received, but the rules started no glide to the square' }
      "CLASS cause1: $($m[0]) to $($m[1]): $why; $facts"
      continue
    }
    $lsns = @($sl | ForEach-Object { if ($_ -match "^presslog commit step (\d+) slot $($glide.slot) lsn (\d+)" -and [int]$Matches[1] -eq $glide.step) { [uint64]$Matches[2] } })
    $onDisk = @($lsns | Where-Object { $disk.records.ContainsKey($_) -or $_ -le $disk.snap })
    $where = if ($lsns.Count -eq 0) { 'no commit record was written' } elseif ($onDisk.Count -lt $lsns.Count) { "commit lsn $($lsns -join ',') is not on disk" } else { "commit lsn $($lsns -join ',') is on disk but was not recovered" }
    "CLASS cause2: $($m[0]) to $($m[1]): applied at server step $($glide.step), $where (disk snapshot lsn $($disk.snap)); $facts"
  }
}
function Report-Classes($lines, $board, $want) {
  foreach ($l in @($lines)) { if ($l) { Write-Output "   $l" } }
  if (-not (Same $board $want) -and -not @($lines | Where-Object { $_ })) { Write-Output '   CLASS neither: the board differs and no move of this run is away from its square' }
}

$game = @(@('wp[4]', 28), @('bp[4]', 36), @('whiteKnight2', 21), @('blackKnight', 42), @('whiteBishop2', 34), @('blackBishop', 41),
          @('wp[3]', 27), @('bp[3]', 35), @('whiteQueen', 31), @('blackQueen', 39))        # ten moves; no two pieces to one square

try {
  $dir = Join-Path $tmp 'w'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $udp = Free-Udp
  $a = (Get-Content (Join-Path $worlds 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: chessg' -replace '(?m)^part portala\b', 'part chessa' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'chessa.ddd') -Value $a -NoNewline
  $g = (Get-Content (Join-Path $worlds 'chess.ddd') -Raw) -replace '(?m)^part chess\b', 'part chessg' -replace 'worldState\(file: "chess\.state\.ddd"\)', "worldState(server: `"localhost:$udp`")"
  $g = $g -replace 'eye: 3\.2 m', 'eye: 24 m'
  Set-Content -Path (Join-Path $dir 'chessg.ddd') -Value $g -NoNewline
  Copy-Item (Join-Path $worlds 'chess.state.ddd') (Join-Path $dir 'chessg.state.ddd')
  if ($Mutant -eq 'fresh-held') {
    (Get-Content (Join-Path $dir 'chessg.state.ddd') -Raw) -replace 'field held: part = None', 'field held: part = pieces.whiteQueen' | Set-Content (Join-Path $dir 'chessg.state.ddd') -NoNewline
  }
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"
  $join = @('--join', "127.0.0.1:$udp", '--world-from-server', '--stand')

  # --- A: six moves, kill, restart, the same board; four more, kill, restart, all ten
  $j1 = Join-Path $tmp 'j1'
  $env:PEGASUS_NETDIAG = '1'
  $s = Start-Server $dir $udp $j1 8 $false
  $s1 = $s
  $c = Start-Client 'play' ($join + @('--steps', '500') + (Moves-Args 120 $game[0..5]))
  $c1 = $c
  $played = Read-Board (Finish $c 90)
  $before =Board-Now $join 'before'
  Say-Board 'before the kill' $before (Expected $game[0..5])
  Check 'before the kill the board is the six moves played' (Same $before (Expected $game[0..5]))
  Kill-Server $s
  Write-Output "   journal after six moves: $(Journal-Size $j1) bytes in $((Get-ChildItem $j1 -File).Count) files"
  $disk1 = Disk-Lsns $j1
  $s = Start-Server $dir $udp $j1 8 $false
  $s2 = $s
  $rec = Journal-Line $s
  Write-Output "   $rec"
  $after = Board-Now $join 'after'
  $classes1 = @(Classify $game[0..5] $c1.out $s1.out $disk1 @($played, $before) $after)
  Report-Classes $classes1 $after (Expected $game[0..5])
  if (-not (Same $before $after) -and (Same $after (Expected $game[0..5]))) { Write-Output '   CLASS neither: the restart has all six moves; the board read before the kill did not' }
  Say-Board 'after the restart' $after $before
  Check 'after killing the server and starting it again on the same journal, the board equals the board before, move for move' (Same $after $before)
  $c = Start-Client 'play2' ($join + @('--steps', '400') + (Moves-Args 120 $game[6..9]))
  $c2 = $c
  $played2 = Read-Board (Finish $c 90)
  Kill-Server $s
  $disk2 = Disk-Lsns $j1
  $s = Start-Server $dir $udp $j1 8 $false
  $after2 = Board-Now $join 'after2'
  $classes2 = @(Classify $game[6..9] $c2.out $s2.out $disk2 @(, $played2) $after2)
  Report-Classes $classes2 $after2 $(if ($classes1) { $after2 } else { Expected $game })   # (a first-half loss is already classified)
  Say-Board 'after the second restart' $after2 (Expected $game)
  Check 'moves played after a recovery are kept across a second kill: all ten moves stand' (Same $after2 (Expected $game))
  Kill-Server $s
  Remove-Item Env:\PEGASUS_NETDIAG

  if (-not $CaseA) {
  # --- B: killed in the middle of the moves
  $j2 = Join-Path $tmp 'j2'
  $s = Start-Server $dir $udp $j2 8 $false
  $c = Start-Client 'mid' ($join + @('--steps', '900') + (Moves-Args 120 $game))
  $null = Wait-Text $c.out 'sim: joined as person' 40
  Start-Sleep -Seconds 7
  Kill-Server $s
  Stop-Process -Id $c.proc.Id -Force -ErrorAction SilentlyContinue
  $s = Start-Server $dir $udp $j2 8 $false
  $mid = Board-Now $join 'mid'
  $k = Prefix-Of $mid $game
  Write-Output "   after a kill in the middle of the moves, the board holds the first $k moves"
  if ($k -lt 0) { Write-Output "   the board seen: $(($mid.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join '  ')" }
  Check 'a kill in the middle of a game leaves a whole number of the moves played, in order, and more than two' ($k -ge 3)
  Kill-Server $s

  # --- C: dead after a snapshot and before the log is rotated; then the newest snapshot damaged
  $j3 = Join-Path $tmp 'j3'
  $s = Start-Server $dir $udp $j3 4 $true
  $c = Start-Client 'snap' ($join + @('--steps', '600') + (Moves-Args 120 $game[0..4]))
  $null = $s.proc.WaitForExit(30000)
  Stop-Process -Id $c.proc.Id -Force -ErrorAction SilentlyContinue
  Write-Output "   the server ended by itself: $($s.proc.HasExited) (exit $(if ($s.proc.HasExited) { $s.proc.ExitCode }))"
  $snaps = @(Get-ChildItem $j3 -File -Filter 'snap-*.snap')
  Write-Output "   snapshots on disk: $($snaps.Name -join ', ')"
  $s = Start-Server $dir $udp $j3 4 $false
  $c3 = Board-Now $join 'snapdie'
  Say-Board 'after dying beside a snapshot' $c3 (Expected $game[0..1])
  Check 'a death after a snapshot was written and before the log was rotated: the restart has the moves committed' ((Prefix-Of $c3 $game) -ge 2)
  Kill-Server $s
  $newest = Newest $j3 'snap-*.snap'
  $len = $newest.Length
  $fs = [System.IO.File]::Open($newest.FullName, 'Open', 'ReadWrite'); $fs.SetLength([int]($len / 2)); $fs.Close()
  $s = Start-Server $dir $udp $j3 4 $false
  $c3b = Board-Now $join 'snapbad'
  $k3 = Prefix-Of $c3b $game
  Write-Output "   with the newest snapshot cut in half, the restart has the first $k3 moves (before: $(Prefix-Of $c3 $game))"
  Check 'a damaged newest snapshot: the restart uses the previous snapshot and the log, and has the same board' (($k3 -eq (Prefix-Of $c3 $game)) -and ($k3 -ge 2))
  Kill-Server $s

  # --- D: a torn last record
  $j4 = Join-Path $tmp 'j4'
  $s = Start-Server $dir $udp $j4 100 $false
  $c = Start-Client 'torn' ($join + @('--steps', '400') + (Moves-Args 120 $game[0..3]))
  $null = Finish $c 90
  Kill-Server $s
  $log = Newest $j4 'log-*.wal'
  # A move is more than one committed step (W283: the piece is picked up in one step and put down in a later one), so the last
  # step is the put-down, not the whole move. The cut goes inside the last record of the file, found by walking the records
  # (crc u32, length u32, lsn u64, kind u32 = 20 bytes, then the data), whatever its size; the restart must drop that step whole.
  # What stands is then the first three moves, and the fourth piece either still at home or picked up, never at its square.
  $j4full = Join-Path $tmp 'j4full'
  Copy-Item $j4 $j4full -Recurse
  $b = [System.IO.File]::ReadAllBytes($log.FullName); $o = 0; $lastAt = -1; $lastLen = 0
  while ($o + 20 -le $b.Length) { $l = [int][BitConverter]::ToUInt32($b, $o + 4); if ($o + 20 + $l -gt $b.Length) { break }; $lastAt = $o; $lastLen = 20 + $l; $o += 20 + $l }
  Check 'the log ends on a whole record to cut (the walk of the records reaches the end of the file)' ($lastAt -ge 0 -and $lastAt + $lastLen -eq $b.Length)
  $fs = [System.IO.File]::Open($log.FullName, 'Open', 'ReadWrite'); $fs.SetLength($lastAt + [int][math]::Floor($lastLen / 2)); $fs.Close()
  Write-Output "   the log is $($b.Length) bytes; its last record starts at $lastAt and is $lastLen bytes; cut at $($lastAt + [int][math]::Floor($lastLen / 2))"
  $s = Start-Server $dir $udp $j4 100 $false
  $rec = Journal-Line $s
  Write-Output "   $rec"
  Check 'the restart says it dropped torn bytes' ($rec -match '\b[1-9]\d* torn bytes dropped')
  $t = Board-Now $join 'torn'
  $fourth = $game[3][0]; $target = Spot-Of $game[3][1]
  $t3 = @{}; foreach ($k in $t.Keys) { if ($k -ne $fourth) { $t3[$k] = $t[$k] } }
  Say-Board 'after the torn record' $t (Expected $game[0..2])
  Check 'a torn last record is dropped whole and everything before it is kept: the first three moves stand, the fourth piece is not on its square' ((Same $t3 (Expected $game[0..2])) -and $t[$fourth] -ne $target)
  $c = Start-Client 'torn2' ($join + @('--steps', '300') + (Moves-Args 120 @(, $game[4])))
  $null = Finish $c 60
  Kill-Server $s
  $s = Start-Server $dir $udp $j4 100 $false
  $t2 = Board-Now $join 'torn2'
  $t4 = @{}; foreach ($k in $t2.Keys) { if ($k -ne $fourth) { $t4[$k] = $t2[$k] } }
  Say-Board 'after a later move and another restart' $t2 (Expected (@($game[0..2]) + @(, $game[4])))
  Check 'the journal goes on after a torn record: a later move is kept across another restart' ((Same $t4 (Expected (@($game[0..2]) + @(, $game[4])))) -and $t2[$fourth] -ne $target)
  Kill-Server $s
  # the control: the same journal untouched has the fourth piece on its square, so the check above tells a dropped step from an applied one
  $s = Start-Server $dir $udp $j4full 100 $false
  $tf = Board-Now $join 'untorn'
  Say-Board 'the untouched copy' $tf (Expected $game[0..3])
  Check 'the control: the same journal without the cut has all four moves, the fourth piece on its square' (Same $tf (Expected $game[0..3]))
  Kill-Server $s

  # --- E: no journal
  $s = Start-Server $dir $udp '' 0 $false
  $c = Start-Client 'nj' ($join + @('--steps', '300') + (Moves-Args 120 $game[0..1]))
  $null = Finish $c 60
  Kill-Server $s
  $s = Start-Server $dir $udp '' 0 $false
  $nj = Board-Now $join 'nj2'
  Check 'without --journal a restarted server starts the board afresh (the old path)' ($nj.Count -eq 0)
  Kill-Server $s

  # --- F (W312): a fresh world: its created rule has no piece held, so nothing moves and nothing is committed
  $j6 = Join-Path $tmp 'j6'
  $s = Start-Server $dir $udp $j6 1000 $false
  $fresh = Board-Now $join 'fresh'
  $recs = @(Journal-Records $j6)
  Write-Output "   a new world after a client's 240 steps: $($fresh.Count) pieces away from the file, $($recs.Count) records in the journal"
  Check 'a new chess world: no part moves and nothing is committed' ($fresh.Count -eq 0 -and $recs.Count -eq 0)
  Kill-Server $s

  # --- G (W312): killed between pick-up and put-down; the world's created rule puts the piece back
  $j7 = Join-Path $tmp 'j7'
  $s = Start-Server $dir $udp $j7 1000 $false
  $piece = $game[0][0]
  $c = Start-Client 'hold' ($join + @('--steps', '400') + (Moves-Args 120 @(, $game[0])) + @('--press-part', "200,pieces.$piece.body"))
  $null = Finish $c 90
  Kill-Server $s
  $land = @(Journal-Records $j7 | Where-Object { $_.kind -eq 2 })
  $slot = $land[-1].slot
  $lifted = $land[-1].v
  $rest = @($land | Where-Object { $_.slot -eq $slot })[-2].v
  $heldBefore = @(Journal-Records $j7 | Where-Object { $_.kind -eq 1 })[-1].value
  Write-Output "   at the kill: held = $heldBefore, the piece's offset ($($lifted -join ', ')), before the pick-up ($($rest -join ', '))"
  Check 'at the kill the piece is held and lifted 4 cm' ($heldBefore -ge 0 -and [math]::Abs($lifted[1] - $rest[1] - 0.04) -lt 1e-6)
  $s = Start-Server $dir $udp $j7 1000 $false
  $back = Board-Now $join 'back'
  $after = @(Journal-Records $j7 | Where-Object { $_.kind -eq 2 -and $_.slot -eq $slot })[-1].v
  $heldAfter = @(Journal-Records $j7 | Where-Object { $_.kind -eq 1 })[-1].value
  $off = ((0..2 | ForEach-Object { [math]::Abs($after[$_] - $rest[$_]) }) | Measure-Object -Maximum).Maximum
  $y = [regex]::Match((Get-Content (Get-ChildItem $tmp -Filter 'c-back-*.out' | Select-Object -Last 1).FullName -Raw), "pieces\.$([regex]::Escape($piece))\.body at \([-\d.]+, ([-\d.]+),").Groups[1].Value
  Write-Output "   after the restart: held = $heldAfter, offset ($($after -join ', ')), off by $off; the client shows its body at y $y"
  Say-Board 'after the restart' $back (Expected @(, $game[0]))
  Check 'after the restart the piece rests on its square (offset as before the pick-up, within 1e-6) and held is None' ($off -le 1e-6 -and $heldAfter -eq -1 -and (Same $back (Expected @(, $game[0]))))
  $count = @(Journal-Records $j7).Count
  Kill-Server $s
  $s = Start-Server $dir $udp $j7 1000 $false
  $c = Start-Client 'empty' ($join + @('--steps', '300', '--press-part', "120,squares.sq[44]"))   # a square clicked with nothing held
  $null = Finish $c 60
  $again = Board-Now $join 'again'
  Write-Output "   after a second restart and a click on an empty square: $(@(Journal-Records $j7).Count) records (was $count)"
  Check 'a second restart changes nothing: the same board, no new record, and a click on a square moves no piece' ((Same $again $back) -and @(Journal-Records $j7).Count -eq $count)
  Kill-Server $s

  # --- G2 (W312): a piece that never moved, picked up, then the kill: after the restart no piece is away from the file
  $j8 = Join-Path $tmp 'j8'
  $s = Start-Server $dir $udp $j8 1000 $false
  $c = Start-Client 'hold2' ($join + @('--steps', '300', '--press-part', "120,pieces.whiteQueen.body"))
  $null = Finish $c 90
  Kill-Server $s
  $s = Start-Server $dir $udp $j8 1000 $false
  $home2 = Board-Now $join 'home'
  $line = [regex]::Match((Get-Content (Get-ChildItem $tmp -Filter 'c-home-*.out' | Select-Object -Last 1).FullName -Raw), 'final part \S*?pieces\.\S+ at [^\r\n]*').Value
  Write-Output "   never-moved piece picked up, killed, restarted: $($home2.Count) pieces away from the file $line"
  Check 'a piece that never moved and was held at the kill is back where the file puts it' ($home2.Count -eq 0)
  Kill-Server $s

  # --- H (W318): each pick-up leaves the client in the same step as its put-down, as a stall delivers them
  $s = Start-Server $dir $udp '' 8 $false
  $together = @(); $k = 0
  foreach ($m in $game[0..2]) { $at = 120 + 30 * $k++; $together += @('--press-part', "$at,pieces.$($m[0]).body", '--press-part', "$at,squares.sq[$($m[1])]") }
  $null = Finish (Start-Client 'together' ($join + @('--steps', '300') + $together)) 90
  $tg = Board-Now $join 'together2'
  Say-Board 'after clicks sent in pairs' $tg (Expected $game[0..2])
  Check 'a pick-up and its put-down that reach the server together still make the move' (Same $tg (Expected $game[0..2]))
  Kill-Server $s
  }
}
catch { Check "the test ran to its end (it stopped at line $($_.InvocationInfo.ScriptLineNumber): $_)" $false }
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:JOURNAL_LOGS) { New-Item -ItemType Directory -Force $env:JOURNAL_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $env:JOURNAL_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'journal-test: all passed'; exit 0 } else { Write-Output "journal-test: $failed FAILED"; exit 1 }

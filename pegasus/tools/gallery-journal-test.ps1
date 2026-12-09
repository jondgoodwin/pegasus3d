# The boids shooting gallery's server comes back where it was (W278, step 3): gallery.ddd run by pegasus-server --journal, killed, started again.
#   pwsh tools\gallery-journal-test.ps1 [-Mutant NAME]
# Built from gallery-test.ps1 (same worlds, helpers and reading of a client's end-of-run "final part" lines).
# 1. a person crosses into the gallery and shoots two birds (one of them clicked twice); stays three seconds more than the
#    checkpoint tier's second (the billboard's score is a place field, checkpointed, not committed: a kill within a second of the
#    shot could lose the score; a bird being gone is a committed field and is not lost at all).
# 2. the server process is killed by its id and started again on the same journal folder; a client joins: the same two birds
#    are gone and the billboard says 002; the other 48 move.
# 3. a second kill straight after the restart (nothing new written) and a third start: still the same.
# -Mutant runs every server with PEGASUS_MUTANT=NAME; the run must then FAIL: journal-skip-recover (the old journal is left unread).
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'

$tmp = Join-Path $env:TEMP "gallery-journal-test-$PID"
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

function Make-Worlds($dir, $port) {
  New-Item -ItemType Directory -Force $dir | Out-Null
  $a = (Get-Content (Join-Path $worlds 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: galleryg' -replace '(?m)^part portala\b', 'part gallerya' -replace 'at: \(16, 0, 5\.6\)', 'at: (3, 0, 5.6)'
  Set-Content -Path (Join-Path $dir 'gallerya.ddd') -Value $a -NoNewline
  $door = "  part door: box(x: -0.6 ..= 0.6, y: 0 ..= 2.2, z: -0.1 ..= 0.1), material: materials.board, at: (0, 0, 8.4)`n    portal(self, to: gallerya, arrival: start, arrive: instant, mouth: 0.9 m, near: 2 m)`n"
  $g = (Get-Content (Join-Path $worlds 'gallery.ddd') -Raw) -replace '(?m)^part gallery\b', 'part galleryg' -replace 'worldState\(file: "gallery\.state\.ddd"\)', "worldState(server: `"localhost:$port`")"
  $g = $g -replace '(?m)^  part sun:', ($door + '  part sun:')
  Set-Content -Path (Join-Path $dir 'galleryg.ddd') -Value $g -NoNewline
  Copy-Item (Join-Path $worlds 'gallery.state.ddd') (Join-Path $dir 'galleryg.state.ddd')
}

function Start-Server($dir, $port, $jdir) {
  $script:serial++
  $so = Join-Path $tmp "s-$script:serial.out"
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$script:base/galleryg.ddd", '--loopback, --dev-names', '--journal', $jdir, '--journal-snapshot-every', '200') `
    -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$script:serial.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:\PEGASUS_MUTANT -ErrorAction SilentlyContinue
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
  $jdir = Join-Path $tmp 'journal'
  $udp = Free-Udp
  Make-Worlds $dir $udp
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 50 -and $fport -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $script:base = "https://127.0.0.1:$fport"

  # --- 1: shoot two birds
  $s = Start-Server $dir $udp $jdir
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
  $bytes = [int](Get-ChildItem $jdir -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  Write-Output "   journal: $bytes bytes"
  Kill-Server $s

  # --- 2: started again on the same journal
  $s2 = Start-Server $dir $udp $jdir
  Write-Output ("   " + (Get-Content $s2.out | Where-Object { $_ -match 'pegasus-server: journal' } | Select-Object -First 1))
  $v1 = Board-Now $udp 'after'
  Say-View 'after the restart, a joiner' $v1
  Check 'after the kill and restart: the same two birds gone, the billboard says 002, the other 48 fly' (($v1.down -eq 2) -and ($v1.score -eq 2) -and (($v1.downBirds -join ',') -eq ($shot -join ',')) -and ($v1.moved -eq 50))
  Kill-Server $s2

  # --- 3: killed again at once and started a third time
  $s3 = Start-Server $dir $udp $jdir
  $v2 = Board-Now $udp 'third'
  Say-View 'after a second restart, a joiner' $v2
  Check 'after a second restart: still the same two gone and 002' (($v2.down -eq 2) -and ($v2.score -eq 2) -and (($v2.downBirds -join ',') -eq ($shot -join ',')))
  Kill-Server $s3
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'gallery-journal-test: all passed'; exit 0 } else { Write-Output "gallery-journal-test: $failed FAILED"; exit 1 }

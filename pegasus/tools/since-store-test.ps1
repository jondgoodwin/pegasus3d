# Covers: pegasuscore/src/namedstore.cone, worldstore/src/*.cone
# A moment saved and read back by the server's SQLite store (W592). Headless. Build first (pegasus\build.ps1 and
# pegasusserver\build.ps1).
#   pwsh tools\since-store-test.ps1
# Guide 2's hop with a second moment: the first click plays the hop and writes `mark`, the second plays it again and
# writes `mark` back to `never`, so the store holds both a played hop's moment and a `never` written as a value. The
# server is killed by its id and started again on the same file: what it reads back is printed, and a second restart
# reads the same.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }

$tmp = Join-Path $env:TEMP "since-store-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$failed = 0
$done = $false
$procs = @()
$serial = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs, $proc) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; if ($proc.HasExited) { return $false }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }
function Start-P($exeFile, $tag, $argv) {
  $script:serial++
  $so = Join-Path $tmp "$tag-$script:serial.out"
  $p = Start-Process $exeFile -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "$tag-$script:serial.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Start-Server($world, $port, $db) {
  $env:PEGASUS_PRESS_TOO_LATE_MS = '1000'   # W394: nobody in the store comes back
  $s = Start-P $srvExe 's' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names', '--store', "`"$db`"")
  Remove-Item Env:\PEGASUS_PRESS_TOO_LATE_MS -ErrorAction SilentlyContinue
  $null = Wait-Text $s.out "Serving on UDP port $port" 60 $s.proc
  $s
}
function Kill-Server($s) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) }
# The fields the server says it read back: name -> the text of its value
function Stored($s) {
  $h = @{}
  foreach ($l in Get-Content $s.out) { if ($l -match '^store: field (\S+) = (.+)$') { $h[$Matches[1]] = $Matches[2].Trim() } }
  $h
}
function Shown($h) { ($h.Keys | Sort-Object | ForEach-Object { "$_ = $($h[$_])" }) -join ', ' }

try {
  $world = Join-Path $tmp 'hopstore.ddd'
  [IO.File]::WriteAllText($world, @'
world hopstore {
  material stone: matte(srgb(150, 140, 130));
  part ball: box(width: 0.8, height: 0.8, depth: 0.8), material: stone, at: (0, 0.4 + hop, 0) {
    let hopShape = curve(0 s: 0 m, 0.3 s: 0.3 m, 0.6 s: 0 m);
    var hoppedAt: moment = never;
    var mark: moment = never;
    var clicks: number = 0;
    calc hop: length = hopShape(since(hoppedAt));
    on clicked() { hoppedAt = now(); mark = if clicks == 0 { now() } else { never }; clicks = clicks + 1; }
  }
  folder arrivals { arrival start, at: (0, 0, 2.5), facing: (0, 0, -1); }
}
'@)
  $udp = Free-Udp
  $db = Join-Path $tmp 'hop.db'
  $join = @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "`"$world`"", '--stand')

  $s = Start-Server $world $udp $db
  $c = Start-P $exe 'c' ($join + @('--steps', '360', '--press-part', '120,ball', '--press-part', '220,ball'))
  if (-not $c.proc.WaitForExit(90000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force }
  Kill-Server $s
  # the step the second press was applied at, at 60 steps a second: what `hoppedAt` was written with
  $pressed = 0
  foreach ($l in Get-Content $s.out) { if ($l -match '^sim: press applied .* seq=2 step=(\d+)') { $pressed = [int]$Matches[1] } }

  $s = Start-Server $world $udp $db
  $first = Stored $s
  Write-Output "   read back: $(Shown $first)"
  Kill-Server $s
  Check 'both clicks were kept' ($first['ball.clicks'] -eq '2' -or $first['ball.clicks'] -eq '2.0')
  Check "the moment of the second hop is read back (pressed at step $pressed)" ($pressed -gt 0 -and $first['ball.hoppedAt'] -match '^\d' -and
    [Math]::Abs([double]$first['ball.hoppedAt'] - $pressed / 60.0) -lt 0.05)
  Check 'a `never` is read back as `never`' ($first['ball.mark'] -eq '-inf')

  $s = Start-Server $world $udp $db
  $second = Stored $s
  Kill-Server $s
  Check 'a second restart reads the same values' ((Shown $first) -ne '' -and (Shown $second) -eq (Shown $first))
  $done = $true
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  # the logs are kept where STORE_LOGS says, and after a failure in any case, under build\
  $keep = if ($env:STORE_LOGS) { $env:STORE_LOGS } elseif ($failed -or -not $done) { Join-Path $here "..\build\since-store-test\$PID" }
  if ($keep) { New-Item -ItemType Directory -Force $keep | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $keep -Force; Write-Output "logs kept in $([IO.Path]::GetFullPath($keep))" }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'since-store-test: all passed'; exit 0 } else { Write-Output "since-store-test: $failed FAILED"; exit 1 }

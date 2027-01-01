# Covers: pegasuscore/src/grown.cone
# W747: a plant's `grown:` on a server with a store. Headless. Build first (pegasus\build.ps1 and pegasusserver\build.ps1).
# About two minutes, most of it a world with nobody in it.
#   pwsh tools\grown-test.ps1
# A click sows a plant that grows in 300 s. The server is killed by its id while it grows and started again on the same
# file: its first step must have the age the stored moment gives, not one counted from the restart. Then it is left empty
# until it has rested, and a visitor wakes it: the first step after must count the rest. The level is read from the
# server's trace line. (That a client who arrives late has the number is `pegasus --checks`.)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }

$tmp = Join-Path $env:TEMP "grown-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$failed = 0
$done = $false
$procs = @()
$serial = 0
$seconds = 300      # how long the plant takes to grow
$full = 5120        # the level of a full-grown plant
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
  $env:PEGASUS_TRACE_PART = 'sprout'
  $s = Start-P $srvExe 's' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names', '--store', "`"$db`"")
  Remove-Item Env:\PEGASUS_PRESS_TOO_LATE_MS, Env:\PEGASUS_TRACE_PART -ErrorAction SilentlyContinue
  $null = Wait-Text $s.out "Serving on UDP port $port" 60 $s.proc
  $s
}
function Kill-Server($s) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) }
function Run-Client($argv) {
  $c = Start-P $exe 'c' $argv
  if (-not $c.proc.WaitForExit(90000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force }
}
# The server's trace lines so far: the plant's level at each step, in order
function Levels($lines) { @(foreach ($l in $lines) { if ($l -match '^trace: step .* grown (\d+)\s*$') { [int]$Matches[1] } }) }

try {
  $world = Join-Path $tmp 'growing.ddd'
  [IO.File]::WriteAllText($world, @"
world growing {
  material stone: matte(srgb(150, 140, 130));
  species s: tree(height: 2 m, bark: stone);
  var sown: bool = false;
  var planted: moment = never;
  part bed: box(width: 0.8, height: 0.8, depth: 0.8), material: stone, at: (0, 0.4, 0) {
    on clicked() { planted = now(); sown = true; }
  }
  part sprout: plant(species: s, grown: if sown { since(planted) / $seconds s } else { 0 }), at: (3, 0, 0);
  waypoint start, at: (0, 0, 2.5), facing: (0, 0, -1);
}
"@)
  $udp = Free-Udp
  $db = Join-Path $tmp 'growing.db'
  $join = @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "`"$world`"", '--stand')

  # sown at step 120 of the visitor's 900, so some 13 s grown when the server is killed
  $s = Start-Server $world $udp $db
  Run-Client ($join + @('--steps', '900', '--press-part', '120,bed'))
  Kill-Server $s
  $before = Levels (Get-Content $s.out)
  $atKill = if ($before.Count) { $before[-1] } else { -1 }
  Write-Output "   level 0 before the click, $atKill when the server was killed"
  Check 'the plant starts at nothing and grows after the click' ($before.Count -gt 0 -and $before[0] -eq 0 -and $atKill -gt 100 -and $atKill -lt $full)

  # started again: the age comes from the stored moment (the clock is committed once a second, so a little of it may be lost)
  $s = Start-Server $world $udp $db
  $null = Wait-Text $s.out '^trace: step .* grown ' 30 $s.proc
  $after = Levels (Get-Content $s.out)
  $first = if ($after.Count) { $after[0] } else { -1 }
  Write-Output "   level $first at the first step after the restart"
  Check 'a restarted server has at once the age the stored moment gives' ([Math]::Abs($first - $atKill) -le 40)

  # left empty until the world rests, then some 40 s more, then a visitor wakes it
  $null = Wait-Text $s.out 'sim: world rests' 60 $s.proc
  Start-Sleep -Seconds 40
  Run-Client ($join + @('--steps', '60'))
  $lines = @(Get-Content $s.out)
  Kill-Server $s
  $woke = -1
  $slept = 0.0
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^sim: world resumes after ([\d.]+) s') { $woke = $i; $slept = [double]$Matches[1]; break } }
  $rested = if ($woke -gt 0) { Levels $lines[0..($woke - 1)] } else { @() }
  $resumed = if ($woke -ge 0) { Levels $lines[$woke..($lines.Count - 1)] } else { @() }
  $atRest = if ($rested.Count) { $rested[-1] } else { -1 }
  $atWake = if ($resumed.Count) { $resumed[0] } else { -1 }
  $due = $atRest + [int]($slept * $full / $seconds)
  Write-Output "   level $atRest as the world rested, $atWake at the first step $slept s later (due $due)"
  Check 'after a rest the first step has the age that counts the rest' ($slept -gt 30 -and $atRest -ge 0 -and [Math]::Abs($atWake - $due) -le 20)
  $done = $true
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  # the logs are kept where GROWN_LOGS says, and after a failure in any case, under build\
  $keep = if ($env:GROWN_LOGS) { $env:GROWN_LOGS } elseif ($failed -or -not $done) { Join-Path $here "..\build\grown-test\$PID" }
  if ($keep) { New-Item -ItemType Directory -Force $keep | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $keep -Force; Write-Output "logs kept in $([IO.Path]::GetFullPath($keep))" }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'grown-test: all passed'; exit 0 } else { Write-Output "grown-test: $failed FAILED"; exit 1 }

# A portal from a local world into a world run by pegasus-server (W161), end to end on loopback. Run from anywhere:
#   pwsh tools\portal-server-test.ps1 [-Runs 3] [-Latency]
# The worlds are made in a temp folder from portala.ddd and portalb.ddd: portalsa (local, a door to portalsb) and portalsb (whose
# rendering file points to a server, `worldState(server: "HOST:N")`, with its state in portalsb.state.ddd), served over https
# on loopback (a self-signed certificate) while pegasus-server runs portalsb from that folder (--world-dir, --world-url).
# 1. a second client already in portalsb; the person crosses from portalsa: the crossing completes, the person is admitted by the
#    server, the second client sees them arrive, and `check part hashes` reports 0 differences;
# 2. the server's state file is read by the server and not fetched by the client (no request for it in the file server's log);
# 3. a refused join (the server's definition differs from the rendering the client fetched) cancels the crossing back into A, with the
#    reason said once;
# 4. a server that is not there cancels the crossing the same way;
# 5. -Latency: the time from the mouth to B's first frame and to the first frame the person controls, cold and prepared, with the join's
#    own round trip (the client's C_ADMIT to the server's S_ADMITTED) shown apart. -Runs each; medians.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
#    -ServerHost: how the pointer writes the server's host (W162): 'localhost' (the default), '127.0.0.1', or any name that reaches this machine.
#    Every run is made with --no-audio.
param([int]$Runs = 3, [switch]$Latency, [string]$ServerHost = 'localhost')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }

$tmp = Join-Path $env:TEMP "portal-server-test-$PID"
$dir = Join-Path $tmp 'w'
New-Item -ItemType Directory -Force $dir | Out-Null
$certs = Join-Path $tmp 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs, $proc = $null) {   # ends on the text, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; if ($proc -and $proc.HasExited) { return $false }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }
# every bad-pointer case's output goes to a file (case-NAME.out) in $tmp, and in $env:PST_LOGS too when that names a folder, so a failing case shows what pegasus printed
function Log-Case($name, $text) {
  Set-Content -Path (Join-Path $tmp "case-$name.out") -Value $text
  if ($env:PST_LOGS) { New-Item -ItemType Directory -Force $env:PST_LOGS | Out-Null; Set-Content -Path (Join-Path $env:PST_LOGS "case-$PID-$name.out") -Value $text }
}
# Runs pegasus on a world until the loader has said what became of it (refused: "The world does not open"; opened: its "loader: world ... parts" line), then a second more, and stops it.
# A fixed short --steps ends the run before a slow fetch answers (under load, 20 steps, a third of a second, end before the https answer comes): this waits on the outcome instead.
# No outcome in $limit seconds is said loudly in the output ("NO OUTCOME"), which fails the case's checks.
function Run-Outcome($url, $limit = 40) {
  $so = Join-Path $tmp "ro-$([guid]::NewGuid().ToString('N')).out"
  $p = Start-Process $exe -ArgumentList @('--no-audio', '--world', $url, '--steps', '3600') -RedirectStandardOutput $so -RedirectStandardError "$so.err" -PassThru -WindowStyle Hidden
  $got = Wait-Text $so 'The world does not open|loader: world \S+: \d+ parts' $limit
  if ($got) { Start-Sleep -Milliseconds 1000 }
  Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
  $null = $p.WaitForExit(5000)
  $t = (Get-Content $so -Raw -ErrorAction SilentlyContinue) + (Get-Content "$so.err" -Raw -ErrorAction SilentlyContinue)
  if (-not $got) { $t += "NO OUTCOME: the loader said nothing of the world in $limit s`n" }
  $t
}
function Median($v) { $s = @($v | Sort-Object); if ($s.Count -eq 0) { return [double]::NaN }; $s[[int][math]::Floor(($s.Count - 1) / 2)] }
function Figure($text, $pat) { $m = [regex]::Match($text, $pat); if ($m.Success) { [double]$m.Groups[1].Value } else { [double]::NaN } }

# The worlds: A's door leads to portalsb; B's rendering file names its server
function Make-Worlds($serverPort, $dirOut) {
  $a = (Get-Content (Join-Path $fixtures 'portala.ddd') -Raw) -replace 'to: portalb\b', 'to: portalsb' -replace '(?m)^world portala\b', 'world portalsa'
  Set-Content -Path (Join-Path $dirOut 'portalsa.ddd') -Value $a -NoNewline
  $b = (Get-Content (Join-Path $fixtures 'portalb.ddd') -Raw) -replace '(?m)^world portalb\b', 'world portalsb' -replace 'to: portala\b', 'to: portalsa'
  $b = $b -replace '(?m)^(world portalsb[^\r\n]*)', "`$1`n  worldState(server: `"${ServerHost}:$serverPort`");"
  Set-Content -Path (Join-Path $dirOut 'portalsb.ddd') -Value $b -NoNewline
  Set-Content -Path (Join-Path $dirOut 'portalsb.state.ddd') -Value "// portalsb's state (W161): what only its server may know`nfield held: part = None, mutable: true;`neach p in pillars.parts {`n  on(clicked(p), set(held, p));`n}`n"
}
$procs = @()
try {
  $udp = Free-Udp
  Make-Worlds $udp $dir
  $out = Join-Path $tmp 'f.out'; $err = Join-Path $tmp 'f.err'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $base = "https://127.0.0.1:$fport"

  function Start-Server($folder, $port, $tag) {
    $so = Join-Path $tmp "s-$tag.out"
    $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $folder, '--world-url', "$base/portalsb.ddd", '--loopback', '--dev-names', '--steps', '3600') `
      -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$tag.err") -PassThru -WindowStyle Hidden
    $script:procs += $p
    if (-not (Wait-Text $so "Serving on UDP port $port" 60 $p)) { Write-Host "FAIL: the server did not start: $srvExe (output: $so)"; exit 1 }
    [pscustomobject]@{ proc = $p; out = $so }
  }
  # --- 1 and 2: the crossing, with a second client already in B
  $s = Start-Server $dir $udp 'one'
  Check 'the server is up on the pointer''s port' (Wait-Text $s.out "Serving on UDP port $udp" 60)
  $second = Start-Process $exe -ArgumentList @('--no-audio', '--join', "127.0.0.1:$udp", '--world-from-server', '--steps', '900') -RedirectStandardOutput (Join-Path $tmp 'c2.out') -RedirectStandardError (Join-Path $tmp 'c2.err') -PassThru -WindowStyle Hidden
  $procs += $second
  Check 'the second client is in B' (Wait-Text (Join-Path $tmp 'c2.out') 'sim: joined as person' 40)
  $o = & $exe --no-audio --world "$base/portalsa.ddd" --steps 900 --no-proximity --cross-at 60 2>&1 | Out-String
  Set-Content -Path (Join-Path $tmp 'c1.out') -Value $o
  Check 'the far world was started as a client of the pointer''s server' ($o -match "as a client of ${ServerHost}:$udp")
  Check 'the crossing completed: the server admitted the person, Player inhabits zone 1, zone 0 retired' (($o -match 'admitted a person in zone 1') -and ($o -match 'the person inhabits zone 1') -and ($o -match 'zone 0 retired'))
  Check 'the first client''s checks pass' (($o -match 'check part hashes[^\r\n]*: ok') -or ($o -match 'check part hashes: .*0 (differ|different)'))
  ($o -split "`n") | Where-Object { $_ -match 'check part hashes|player: crossing|admitted|first frame drawn from zone 1' } | Select-Object -First 8 | ForEach-Object { Write-Output "   $_" }
  $null = $second.WaitForExit(40000)
  $c2 = Get-Content (Join-Path $tmp 'c2.out') -Raw
  Check 'the second client saw the person arrive' ($c2 -match 'saw up to [1-9]\d* others')
  Check 'the server admitted two people (the second client and the crossing person)' ((@(Select-String -Path $s.out -Pattern 'sim: person \d+ admitted|sim: person \d+ joined').Count -ge 2))
  Check 'the client never fetched the state file' (-not (Select-String -Path $err -Pattern 'portalsb.state' -Quiet))
  Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue

  # --- 3: a refused join: the server runs a folder whose portalsb has one more part than the rendering the client fetched
  $dir2 = Join-Path $tmp 'w2'
  Copy-Item -Recurse $dir $dir2
  $port2 = Free-Udp
  Make-Worlds $port2 $dir2
  $p = Join-Path $dir2 'portalsb.ddd'; $w = (Get-Content $p -Raw).TrimEnd(); Set-Content -Path $p -Value ($w.Substring(0, $w.Length - 1) + "  light extraLamp: pointLight(reach: 4 m, color: color(1, 0.8, 0.5), intensity: 100 candela, source: 0.03 m), at: (0, 1, 0);`n}`n") -NoNewline   # (a light, put before the world's closing brace)
  # the client fetches $dir's portalsb (with port $udp): the server listens there, reading the changed copy
  $s2 = Start-Server $dir2 $udp 'two'
  Check 'the second server is up' (Wait-Text $s2.out "Serving on UDP port $udp" 60)
  $o3 = & $exe --no-audio --world "$base/portalsa.ddd" --steps 900 --no-proximity --cross-at 60 2>&1 | Out-String
  Check 'a refused join cancels back into A' (($o3 -match 'player: the crossing is cancelled; the person is in zone 0 again') -and ($o3 -notmatch 'the person inhabits zone 1'))
  Check 'the reason is said once' ((@($o3 -split "`n" | Where-Object { $_ -match 'player: the world could not be joined' }).Count) -eq 1)
  ($o3 -split "`n") | Where-Object { $_ -match 'could not be joined|cancelled|REFUSED|differs' } | Select-Object -First 4 | ForEach-Object { Write-Output "   $_" }
  Stop-Process -Id $s2.proc.Id -Force -ErrorAction SilentlyContinue

  # --- 4: no server there at all
  $env:PEGASUS_CROSS_LIMIT_MS = '20000'
  $o4 = & $exe --no-audio --world "$base/portalsa.ddd" --steps 1500 --no-proximity --cross-at 60 2>&1 | Out-String
  Remove-Item Env:\PEGASUS_CROSS_LIMIT_MS
  Check 'an unreachable server cancels back into A' (($o4 -match 'the crossing is cancelled; the person is in zone 0 again') -and ($o4 -notmatch 'the person inhabits zone 1'))
  ($o4 -split "`n") | Where-Object { $_ -match 'could not be joined|cancelled|not joined' } | Select-Object -First 3 | ForEach-Object { Write-Output "   $_" }

  # --- 4b: the return trip: A to B (server), then through B's door back into A; the server then holds no person
  $s5 = Start-Server $dir $udp 'back'
  $null = Wait-Text $s5.out "Serving on UDP port $udp" 60
  $o5 = & $exe --no-audio --world "$base/portalsa.ddd" --steps 1500 --no-proximity --cross-at 60 --cross-back-at 120 2>&1 | Out-String
  Check 'the person crossed into the server''s world and back: Player inhabits zone 2 (a new zone of portalsa) and zone 1 is retired' (($o5 -match 'the person inhabits zone 1') -and ($o5 -match 'the person inhabits zone 2') -and ($o5 -match 'zone 1 retired'))
  Start-Sleep -Milliseconds 800
  $srv5 = Get-Content $s5.out -Raw
  Check 'the server saw the person leave, and holds none' (($srv5 -match 'net server: person \d+ left') -and ($srv5 -match 'sim: person \d+ admitted'))
  ($o5 -split "`n") | Where-Object { $_ -match 'player: crossing|inhabits|retired' } | Select-Object -First 8 | ForEach-Object { Write-Output "   $_" }
  Stop-Process -Id $s5.proc.Id -Force -ErrorAction SilentlyContinue

  # --- 6 (W162): a portal named by a relative URL, and by a full https URL to the loopback file server
  $aText = Get-Content (Join-Path $dir 'portalsa.ddd') -Raw
  foreach ($case in @(@('rel', 'portalsb.ddd'), @('dots', 'sub/../portalsb.ddd'), @('root', '/portalsb.ddd'), @('full', "$base/portalsb.ddd"))) {
    $s6 = Start-Server $dir $udp "urls-$($case[0])"     # (a fresh server for each: one runs 3600 steps, a minute)
    $null = Wait-Text $s6.out "Serving on UDP port $udp" 60
    $a6 = $aText -replace 'to: portalsb\b', ('to: "' + $case[1] + '"')
    Set-Content -Path (Join-Path $dir "portalsa-$($case[0]).ddd") -Value $a6 -NoNewline
    $o6 = & $exe --no-audio --world "$base/portalsa-$($case[0]).ddd" --steps 900 --no-proximity --cross-at 60 2>&1 | Out-String
    $ok6 = ($o6 -match 'the person inhabits zone 1') -and ($o6 -match [regex]::Escape("zone 1 started for the world $base/portalsb.ddd"))
    Check "a portal to: ""$($case[1])"" crosses (the far world is $base/portalsb.ddd)" $ok6
    if (-not $ok6) { ($o6 -split "`n") | Where-Object { $_ -match 'player:|loader:|REFUSED|joined|cannot' } | Select-Object -First 12 | ForEach-Object { Write-Output "   $_" } }
    Stop-Process -Id $s6.proc.Id -Force -ErrorAction SilentlyContinue
  }

  # --- 7 (W162): an address that cannot be parsed is refused with its reason, and the world is not run whole in its place
  $bad = @(@('nohost', 'an address is host:port'), @('host:', 'no port after'), @('host:99999', 'the port is 1 to 65535'), @(':80', 'no host before'), @('300.1.1.1:80', '0 to 255'), @('1.2.3:80', 'four numbers'))
  $n = 0
  foreach ($b in $bad) {
    $n++
    $text = (Get-Content (Join-Path $dir 'portalsb.ddd') -Raw) -replace 'worldState\(server: "[^"]*"\)', ('worldState(server: "' + $b[0] + '")')
    Set-Content -Path (Join-Path $dir "bad$n.ddd") -Value $text -NoNewline
    $o7 = Run-Outcome "$base/bad$n.ddd"
    Log-Case "bad$n" $o7
    Check "the pointer ""$($b[0])"" is refused (reason: $($b[1]))" (($o7 -match [regex]::Escape($b[1])) -and ($o7 -match 'The world does not open') -and ($o7 -notmatch 'sim: step'))
  }
  # a pointer written the old way, or with something that is not text, is refused too
  foreach ($old in @('worldState(server: localhost, port: 5000)', 'worldState(server: 127.0.0.1:5000)', 'worldState(server: "localhost:5000" "x")')) {
    $n++
    $text = (Get-Content (Join-Path $dir 'portalsb.ddd') -Raw) -replace 'worldState\(server: "[^"]*"\)', $old
    Set-Content -Path (Join-Path $dir "bad$n.ddd") -Value $text -NoNewline
    $o7 = Run-Outcome "$base/bad$n.ddd"
    Log-Case "bad$n" $o7
    Check "the pointer $old is not run whole" (($o7 -match 'The world does not open') -and ($o7 -notmatch 'sim: step'))
  }
  # a crossing into a world whose pointer is bad is cancelled with the reason, not run whole
  # the mutant that runs a world with a bad pointer whole must be caught by the checks above (the world opens: no refusal)
  $env:PEGASUS_MUTANT = 'run-bad-pointer'
  $om = Run-Outcome "$base/bad1.ddd"
  Remove-Item Env:\PEGASUS_MUTANT
  Log-Case 'mutant' $om
  Check 'the mutant run-bad-pointer is caught (the world opens when it should not)' (($om -notmatch 'The world does not open') -and ($om -match 'loader: world'))
  Set-Content -Path (Join-Path $dir 'portalsa-bad.ddd') -Value ($aText -replace 'to: portalsb\b', 'to: "bad1.ddd"') -NoNewline
  $env:PEGASUS_CROSS_LIMIT_MS = '4000'
  $o8 = & $exe --no-audio --world "$base/portalsa-bad.ddd" --steps 900 --no-proximity --cross-at 60 2>&1 | Out-String
  Remove-Item Env:\PEGASUS_CROSS_LIMIT_MS
  ($o8 -split "`n") | Where-Object { $_ -match 'player:|loader:' } | Select-Object -First 8 | ForEach-Object { Write-Output "   $_" }
  Check 'a crossing into a world with a bad pointer is cancelled, with the reason said' (($o8 -match 'an address is host:port') -and ($o8 -match 'the crossing is cancelled') -and ($o8 -notmatch 'the person inhabits zone 1'))

  # --- 5: latency
  if ($Latency) {
    $table = @()
    foreach ($mode in @('cold', 'ask')) {
      $flags = if ($mode -eq 'cold') { @('--no-proximity', '--cross-at', '60') } else { @('--no-proximity', '--prepare-at', '60', '--cross-at', '660') }
      $first = @(); $ctl = @(); $join = @()
      for ($r = 1; $r -le $Runs; $r++) {
        Remove-Item -Recurse -Force $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
        $s3 = Start-Server $dir $udp "lat-$mode-$r"
        $null = Wait-Text $s3.out "Serving on UDP port $udp" 60
        $oo = & $exe --no-audio --world "$base/portalsa.ddd" --steps 1500 @flags 2>&1 | Out-String
        $first += (Figure $oo 'first frame drawn from zone 1: (\d+) us') / 1000
        $ctl += (Figure $oo 'first frame that is not the zone left: [a-z ]+, (\d+) us') / 1000
        $join += (Figure $oo 'the join answered in (\d+) us') / 1000
        Write-Output ("  {0,-5} run {1}: first frame of B {2,7:N1} ms, first non-A frame {3,7:N1} ms, join {4,6:N1} ms" -f $mode, $r, $first[-1], $ctl[-1], $join[-1])
        Stop-Process -Id $s3.proc.Id -Force -ErrorAction SilentlyContinue
      }
      $table += [pscustomobject]@{ mode = $mode; runs = $Runs; firstB = ('{0:N1}' -f (Median $first)); nonA = ('{0:N1}' -f (Median $ctl)); join = ('{0:N1}' -f (Median $join)) }
    }
    Write-Output 'ms from the step that sensed the mouth (the join: its own round trip): medians'
    $table | Format-Table -AutoSize | Out-String | Write-Output
  }
}
catch { Write-Output "FAIL: the test stopped early: $_"; $failed++ }
finally {
  foreach ($p in $procs) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'all passed'; exit 0 } else { Write-Output "$failed FAILED"; exit 1 }

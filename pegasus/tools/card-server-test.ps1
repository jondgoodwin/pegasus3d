# Covers: pegasus/src/crossing.cone, pegasus/src/playeractor.cone, pegasuscore/src/simactor.cone, pegasuscore/src/netplay.cone
# Covers: pegasus/tools/fixtures/cardshub.ddd, pegasus/tools/fixtures/cardsb.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# A portal card to a world run by pegasus-server (W198), end to end on loopback: the card admits the person and the Home card releases them;
# and a prepared zone the server drops (PEGASUS_PREPARED_LIMIT_STEPS shortens its 60 s) is prepared again by the next hover or click, and the
# crossing completes. Worlds are made in a temp folder from cardshub.ddd and cardsb.ddd. Run from anywhere:  pwsh tools\card-server-test.ps1
# Every run is silent (--no-audio). Prints ok/FAIL; stops what it started; exit 0 only if all passed.
# -Mutants adds the run broken on purpose (zone-starts-spent), which the test must see. A merge does not run it: whoever changes this test
# runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$fixtures = Join-Path $worlds '..\tools\fixtures'
$tmp = Join-Path $env:TEMP "card-server-test-$PID"
$dir = Join-Path $tmp 'w'
New-Item -ItemType Directory -Force $dir | Out-Null
$certs = Join-Path $tmp 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$fails = 0
function Expect($name, $ok) { if ($ok) { Write-Output "  ok   $name" } else { Write-Output "  FAIL $name"; $script:fails++ } }
function Wait-Text($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; Start-Sleep -Milliseconds 150 }
  $false
}
$udp = (New-Object System.Net.Sockets.UdpClient 0); $port = $udp.Client.LocalEndPoint.Port; $udp.Close()
$a = (Get-Content (Join-Path $fixtures 'cardshub.ddd') -Raw) -replace '(?m)^world cardshub\b', 'world cardsa' -replace 'to: cardsb\b', 'to: cardsserver' -replace 'to: "https://localhost:@PORT@/cardsb.ddd"', 'to: cardsserver'
Set-Content (Join-Path $dir 'cardsa.ddd') $a -NoNewline
$b = (Get-Content (Join-Path $fixtures 'cardsb.ddd') -Raw) -replace '(?m)^world cardsb\b', 'world cardsserver' -replace 'to: cardshub\b', 'to: cardsa' -replace 'at: \(0, 0.97, 2.5\)', 'at: (0, 0.97, 5.0)' -replace 'at: \(0, 0, 2.4\)', 'at: (0, 0, 4.9)'
$b = $b -replace '(?m)^(world cardsserver[^\r\n]*)', "`$1`n  worldState(server: `"localhost:$port`");"
Set-Content (Join-Path $dir 'cardsserver.ddd') $b -NoNewline
Set-Content (Join-Path $dir 'cardsserver.state.ddd') "// state: what only the server may know`nfield held: part = None, mutable: true;`neach p in pillars.parts {`n  on(clicked(p), set(held, p));`n}`n"
foreach ($f in 'cardshub.preview.png', 'cardsb.preview.png') { Copy-Item (Join-Path $fixtures $f) $dir }
$procs = @()
try {
  $out = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) -RedirectStandardOutput $out -RedirectStandardError "$out.err" -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 50 -and $fport -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $base = "https://127.0.0.1:$fport"
  function Start-Server($tag, $limit) {
    $so = Join-Path $tmp "s-$tag.out"
    $env:PEGASUS_PREPARED_LIMIT_STEPS = $limit
    $p = Start-Process $srvExe -ArgumentList @('--port', "$port", '--world-dir', $dir, '--world-url', "$base/cardsserver.ddd", '--loopback', '--dev-names', '--steps', '7200') -RedirectStandardOutput $so -RedirectStandardError "$so.err" -PassThru -WindowStyle Hidden
    $env:PEGASUS_PREPARED_LIMIT_STEPS = ''
    $script:procs += $p
    if (-not (Wait-Text $so "Serving on UDP port $port" 30)) { Write-Host "FAIL: the server did not start: $srvExe (output: $so)"; exit 1 }
    [pscustomobject]@{ proc = $p; out = $so }
  }
  # 1. the card admits the person; the Home card releases them
  $s = Start-Server 'one' ''
  $o = & $exe --no-audio --world "$base/cardsa.ddd" --steps 1800 --stand --card-press '100,0,0' --card-press '500,50,0' --card-press '1,50,0' 2>&1 | Out-String
  Set-Content (Join-Path $tmp 'one.txt') $o
  ($o -split "`n") | Where-Object { $_ -match "player: (card|crossing to|the person inhabits|zone \d+ started)|could not be joined" } | ForEach-Object { Write-Output "    $($_.Trim())" }
  Expect 'the server card crossed and the person was admitted (Player inhabits zone 1)' (($o -match "as a client of localhost:$port") -and ($o -match 'the person inhabits zone 1'))
  Start-Sleep -Milliseconds 800
  $so1 = Get-Content (Join-Path $tmp 's-one.out') -Raw
  Expect 'the server admitted the person' ($so1 -match 'sim: person \d+ admitted')
  Expect 'the Home card released them: the server saw the person leave' ($so1 -match 'net server: person \d+ left')
  Expect 'the way back placed the person in front of the card they took, facing out of it' (($o -match 'the way back: placed where the person left') -and ($o -match 'placed where they left \(-0\.28, -0\.3\), facing yaw 3\.14'))
  Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue
  # 2. the server drops a prepared zone nobody entered (after 300 steps, 5 s); hovering again prepares it again; the click crosses
  $s = Start-Server 'two' '300'
  $o = & $exe --no-audio --world "$base/cardsa.ddd" --steps 2400 --stand --card-press '100,0,0' --card-press '1000,0,0' --card-press '1300,50,0' 2>&1 | Out-String
  Set-Content (Join-Path $tmp 'two.txt') $o
  ($o -split "`n") | Where-Object { $_ -match "player: (card|crossing to|the person inhabits|zone \d+ started|the world could not)" } | ForEach-Object { Write-Output "    $($_.Trim())" }
  $started = [regex]::Matches($o, 'player: zone \d+ started for the world \S+cardsserver').Count
  Expect 'the dropped zone was prepared again by the next hover (the zone was started twice)' ($started -ge 2)
  Expect 'and the click crossed into it' (($o -match 'completes: crossing to') -and ($o -match 'the person inhabits zone [1-9]'))
  Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue
  # 3. W206: a session has no limit on zone starts. A prepared zone the server drops, a crossing that is cancelled (a card to a world that is
  # not there), then eight crossings, four of them by a Home card, ending in a Home that works. cardsa is rewritten as this run's hub: card 0
  # a local world (cardsd), card 1 the server's world, card 2 a world that is not there. (The server world's Home card leads to cardsa.)
  # PEGASUS_MUTANT=zone-starts-spent never gets a start back after the session's first three: the same run must then fail.
  # (--cross-back-at never fires; it gives each later zone 900 steps, 15 s, in place of 300. W793: the card to the missing world is
  # cancelled as soon as its Loader refuses it, so its zone, which never gets a world to hold at, is retired before it can end the run.)
  $m =(Get-Content (Join-Path $fixtures 'cardshub.ddd') -Raw) -replace '(?m)^world cardshub\b', 'world cardsa' -replace 'to: cardsb, as: card, title: "Desert"', 'to: cardsd, as: card, title: "Desert"' `
    -replace 'to: "https://localhost:@PORT@/cardsb.ddd"', 'to: cardsserver' -replace 'to: cardsb, as: card, title: "Far card"', 'to: nowhere, as: card, title: "Nowhere"' -replace 'at: \(0, 0.97, -4.5\)', 'at: (0, 1.15, -1.0)'   # the card's middle stays at 1.3: a Guide 1 box stands on its origin
  Set-Content (Join-Path $dir 'cardsa.ddd') $m -NoNewline
  $d = (Get-Content (Join-Path $fixtures 'cardsb.ddd') -Raw) -replace '(?m)^world cardsb\b', 'world cardsd' -replace 'to: cardshub\b', 'to: cardsa' -replace 'at: \(0, 0.97, 2.5\)', 'at: (0, 0.97, 5.0)' -replace 'at: \(0, 0, 2.4\)', 'at: (0, 0, 4.9)'
  Set-Content (Join-Path $dir 'cardsd.ddd') $d -NoNewline
  $plan = @('100,0,1', '600,50,2', '700,50,0', '1,50,0', '1,50,1', '1,50,0', '1,50,0', '1,50,0', '1,50,1', '1,50,0')
  $flags = @($plan | ForEach-Object { '--card-press'; $_ })
  foreach ($mutant in @(''; if ($Mutants) { 'zone-starts-spent' })) {
    $tag = if ($mutant) { 'many-mutant' } else { 'many' }
    $s = Start-Server $tag '300'
    $env:PEGASUS_MUTANT = $mutant
    $o = & $exe --no-audio --world "$base/cardsa.ddd" --steps 3600 --stand --cross-back-at 100000 @flags 2>&1 | Out-String
    $code = $LASTEXITCODE
    $env:PEGASUS_MUTANT = ''
    Set-Content (Join-Path $tmp "$tag.txt") $o
    $crossed = [regex]::Matches($o, 'player: the person inhabits zone ').Count
    $homes = [regex]::Matches($o, "player: card 'Home' completes").Count
    $held = @([regex]::Matches($o, 'retired \((\d+) zones? held\)') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object)[-1]
    $last = ($o -split "`n" | Where-Object { $_ -match "player: (card '.*' completes|the person inhabits zone|no start is left)" } | Select-Object -Last 2 | ForEach-Object { $_.Trim() }) -join ' / '
    Write-Output "    run $tag (exit $code): $crossed crossings, $homes by Home, most zones held after a retirement $held, ends: $last"
    $good = ($crossed -eq 8) -and ($homes -eq 4) -and ($o -notmatch 'no start is left') -and ($last -match "'Home' completes.*the person inhabits zone")
    if (-not $mutant) {
      Expect 'a prepared zone the server dropped, and a crossing to a world that is not there cancelled' (($o -match 'the world could not be joined: .*prepared connection') -and ($o -match 'the crossing is cancelled'))
      Expect 'then eight crossings, four of them by Home, ending with a Home that works' $good
      Expect 'the zones left are let go: Player holds at most 5 after any retirement' (($null -ne $held) -and ($held -le 5))
      Expect 'the run exits cleanly' (($code -eq 0) -and ($o -match 'pegasus: ok'))
    } else {
      Expect 'MUTANT zone-starts-spent: the same run runs out of starts (the test sees it)' ((-not $good) -and ($o -match 'no start is left'))
    }
    Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue
  }
}
finally { foreach ($q in $procs) { Stop-Process -Id $q.Id -Force -ErrorAction SilentlyContinue } }
Write-Output "card-server-test: $fails failure(s); runs saved in $tmp"
exit ([int]($fails -gt 0))

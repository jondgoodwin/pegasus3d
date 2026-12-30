# Covers: pegasuscore/src/cards.cone, pegasus/src/playeractor.cone, pegasus/src/crossing.cone
# Covers: pegasus/tools/fixtures/cards*.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# Portal cards (W198): crossing with a card, both ways, prepared and cold; the click, the reach and what pointing may prepare; the bound on
# prepared worlds (W206). Serves a copy of worlds\
# (cardshub.ddd with @PORT@ made the server's port; its "Desert elsewhere" card is pointed at a second server, so it is another origin: the same
# host, another port. A web world may not name another address on this computer, such as localhost from 127.0.0.1) over https on
# loopback with a self-signed certificate, and drives the headless person's pointer with --card-press STEP,HOLD_MS,INDEX (cards in the
# order cardshub.ddd writes them: 0 Desert (same origin), 1 Desert elsewhere (another origin: crosses on a click like any card, but is not prepared by pointing), 2 Far card (4.5 m
# away)).
# Run from anywhere:  pwsh tools\card-test.ps1 [-Exe path\to\pegasus.exe]
# -Mutants adds the runs broken on purpose (card-hover-contacts, card-needs-hold), which the test must see. A merge does not run them: whoever
# changes this test runs it once with -Mutants and puts the log in their report.
param([string]$Exe = '', [switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
if (-not $Exe) { $Exe = Join-Path $here '..\build\release\pegasus.exe' }
$worlds = Join-Path $here '..\worlds'
$fixtures = Join-Path $worlds '..\tools\fixtures'
$tmp = Join-Path $env:TEMP "card-test-$PID"
New-Item -ItemType Directory -Force "$tmp\w" | Out-Null
foreach ($f in 'cardshub.ddd', 'cardsb.ddd', 'cardshub.preview.png', 'cardsb.preview.png') { Copy-Item (Join-Path $fixtures $f) "$tmp\w\$f" }
$server = $null; $server2 = $null; $fails = 0
function Expect($name, $ok, $detail) { if ($ok) { Write-Output "  ok   $name" } else { Write-Output "  FAIL $name  $detail"; $script:fails++ } }
try {
  $certs = Join-Path $tmp 'certs'
  $null = & (Join-Path $here 'selfsigned.ps1') $certs
  $out = Join-Path $tmp 's.out'; $err = Join-Path $tmp 's.err'
  $server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), "$tmp\w", '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] } }
  if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }
  $out2 = Join-Path $tmp 's2.out'
  $server2 = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), "$tmp\w", '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out2 -RedirectStandardError (Join-Path $tmp 's2.err') -PassThru -WindowStyle Hidden
  $port2 = 0
  for ($i = 0; $i -lt 50 -and $port2 -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out2) -and ((Get-Content $out2 -Raw) -match 'on (\d+)')) { $port2 = [int]$Matches[1] } }
  if ($port2 -eq 0) { Write-Output 'the second server did not start'; exit 3 }
  (Get-Content "$tmp\w\cardshub.ddd" -Raw).Replace('https://localhost:@PORT@/', "https://127.0.0.1:$port2/").Replace('@PORT@', "$port") | Set-Content "$tmp\w\cardshub.ddd" -NoNewline
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
  $base = "https://127.0.0.1:$port"
  function Run($label, [string[]]$flags, [string]$mutant = '', [string]$steps = '1500') {
    Remove-Item -Recurse -Force $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
    $env:PEGASUS_MUTANT = $mutant
    $o = & $Exe --no-audio --world "$base/cardshub.ddd" --steps $steps --stand @flags 2>&1 | Out-String
    $env:PEGASUS_MUTANT = ''
    Set-Content (Join-Path $tmp "$label.txt") $o
    Write-Host "run $label (exit $LASTEXITCODE)"
    Write-Host (($o -split "`n" | Where-Object { $_ -match 'player: (card|not preparing|zone \d+ started|the way back|crossing to|the person inhabits)|crossing: first frame' } | ForEach-Object { '    ' + $_.Trim() }) -join "`n")
    return $o
  }
  $o = Run 'same-cold' @('--no-proximity', '--card-press', '120,50,0')
  Expect 'same-origin card crosses on a plain press, cold' (($o -match 'completes: crossing to') -and ($o -match 'not prepared')) ''
  $o = Run 'same-prepared' @('--card-press', '100,0,0', '--card-press', '500,50,0')   # (a hover with no press at step 100: the world is prepared by pointing at it)
  Expect 'same-origin card, prepared by pointing at it' (($o -match 'completes: crossing to') -and ($o -match 'crossing to cardsb.ddd \(prepared, ready\)')) ''
  $o = Run 'away-cold' @('--no-proximity', '--card-press', '120,50,1')
  Expect 'another origin: a plain click crosses, cold' (($o -match "completes: crossing to https://127\.0\.0\.1:$port2/") -and ($o -match 'the person inhabits zone 1')) ''
  $o = Run 'away-click' @('--card-press', '120,60,1')
  $clicked = $o.IndexOf('completes: crossing to'); $started = $o.IndexOf('player: zone 1 started')
  Expect 'another origin: pointed at, nothing is prepared before the click; the 60 ms click crosses' (($clicked -ge 0) -and ($started -gt $clicked) -and ($o -match 'the person inhabits zone 1')) ''
  $o = Run 'away-hover' @('--card-press', '120,0,1')
  Expect 'another origin: pointing alone prepares nothing and does not cross' (($o -match "is pointed at") -and ($o -match 'not preparing') -and ($o -notmatch 'player: zone \d+ started') -and ($o -notmatch 'completes: crossing to')) ''
  if ($Mutants) {
    $o = Run 'away-hover-mutant' @('--card-press', '120,0,1') 'card-hover-contacts'
    Expect 'MUTANT card-hover-contacts: pointing prepares another origin (the test sees it)' ($o -match 'player: zone \d+ started') ''
    $o = Run 'away-click-mutant' @('--card-press', '120,60,1') 'card-needs-hold'
    Expect 'MUTANT card-needs-hold: a 60 ms click does not cross (the test sees it)' ($o -notmatch 'completes: crossing to') ''
  }
  $o = Run 'far' @('--card-press', '120,900,2')
  Expect 'a card 4.5 m away cannot be pressed' (($o -notmatch 'is pointed at') -and ($o -notmatch 'completes: crossing to')) ''
  # (the way back by the Home card is checked in card-server-test.ps1, whose run goes on after the first crossing)
  Expect 'the runs exit cleanly' ($o -notmatch 'FAILED') ''
  # W206: five cards to five worlds, each pointed at in turn: three are held prepared, the oldest gives way (and says so), and the first,
  # which gave way, is still crossed into by a press. (The long session of crossings is card-server-test.ps1's part 3.)
  $hub = Get-Content (Join-Path $fixtures 'cardshub.ddd') -Raw
  $cut = $hub.IndexOf('  part cardDesert'); $end = $hub.IndexOf('  light sun:')
  $cards = ''
  $at = '(-0.45, 0.97, -1.0)', '(0, 0.97, -1.0)', '(0.45, 0.97, -1.0)', '(-0.25, 1.3, -1.0)', '(0.25, 1.3, -1.0)'   # (the old boxes' centres, less half their height: a box stands on its bottom)
  for ($n = 0; $n -lt 5; $n++) {
    $cards += "  part card${n}: box(width: 0.42, height: 0.3, depth: 0.024), material: materials.frame, at: $($at[$n]) {`n    portal(self, to: cardsm${n}, as: card, title: `"World $n`", preview: `"cardsb.preview.png`");`n  }`n"
    Set-Content "$tmp\w\cardsm${n}.ddd" ((Get-Content (Join-Path $fixtures 'cardsb.ddd') -Raw) -replace '(?m)^world cardsb\b', "world cardsm${n}") -NoNewline
  }
  Set-Content "$tmp\w\cardsmany.ddd" (($hub.Substring(0, $cut) + $cards + $hub.Substring($end)) -replace '(?m)^world cardshub\b', 'world cardsmany') -NoNewline
  Remove-Item -Recurse -Force $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
  $o = & $Exe --no-audio --world "$base/cardsmany.ddd" --steps 1800 --stand --card-press '100,0,0' --card-press '200,0,1' --card-press '300,0,2' --card-press '400,0,3' --card-press '500,0,4' --card-press '700,50,0' 2>&1 | Out-String
  $code = $LASTEXITCODE
  Set-Content (Join-Path $tmp 'many.txt') $o
  Write-Host "run many (exit $code)"
  Write-Host (($o -split "`n" | Where-Object { $_ -match 'gives way|retired \(|no start|player: (card .* completes|crossing to|the person inhabits)' } | ForEach-Object { '    ' + $_.Trim() }) -join "`n")
  $held = @([regex]::Matches($o, 'retired \((\d+) zones? held\)') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object)[-1]
  Expect 'a fourth prepared world makes the oldest give way, said each time' (([regex]::Matches($o, 'gives way: 3 worlds are prepared already').Count -eq 3) -and ($o -notmatch 'no start is left')) ''
  Expect 'the one that gave way is still crossed into' (($o -match "card 'World 0' completes") -and ($o -match 'the person inhabits zone [1-9]')) ''
  Expect 'the zones given way are let go: at most 4 held after a retirement' (($null -ne $held) -and ($held -le 4) -and ($code -eq 0)) "held $held exit $code"
}
finally {
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
  if ($server2) { Stop-Process -Id $server2.Id -Force -ErrorAction SilentlyContinue }
}
Write-Output "card-test: $fails failure(s); runs saved in $tmp"
exit ([int]($fails -gt 0))

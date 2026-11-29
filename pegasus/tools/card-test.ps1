# Portal cards (W198): crossing with a card, both ways, prepared and cold; the hold and the reach; the way back. Serves a copy of worlds\
# (cardshub.ddd with @PORT@ made the server's port, so its "Desert elsewhere" card is another origin: localhost, not 127.0.0.1) over https on
# loopback with a self-signed certificate, and drives the headless person's pointer with --card-press STEP,HOLD_MS,INDEX (cards in the
# order cardshub.ddd writes them: 0 Desert (same origin), 1 Desert elsewhere (another origin: needs the 0.4 s hold), 2 Far card (4.5 m away)).
# Run from anywhere:  pwsh tools\card-test.ps1 [-Exe path\to\pegasus.exe]
param([string]$Exe = '')
$here = Split-Path -Parent $PSCommandPath
if (-not $Exe) { $Exe = Join-Path $here '..\build\release\pegasus.exe' }
$worlds = Join-Path $here '..\worlds'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$tmp = Join-Path $env:TEMP "card-test-$PID"
New-Item -ItemType Directory -Force "$tmp\w" | Out-Null
foreach ($f in 'cardshub.ddd', 'cardsb.ddd', 'cardshub.preview.png', 'cardsb.preview.png') { Copy-Item (Join-Path $worlds $f) "$tmp\w\$f" }
$server = $null; $fails = 0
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
  (Get-Content "$tmp\w\cardshub.ddd" -Raw).Replace('@PORT@', "$port") | Set-Content "$tmp\w\cardshub.ddd" -NoNewline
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
    Write-Host (($o -split "`n" | Where-Object { $_ -match 'player: (card|the hold|the way back|crossing to|the person inhabits)|crossing: first frame' } | ForEach-Object { '    ' + $_.Trim() }) -join "`n")
    return $o
  }
  $o = Run 'same-cold' @('--no-proximity', '--card-press', '120,50,0')
  Expect 'same-origin card crosses on a plain press, cold' (($o -match 'completes: crossing to') -and ($o -match 'not prepared') -and ($o -notmatch 'the hold begins')) ''
  $o = Run 'same-prepared' @('--card-press', '100,0,0', '--card-press', '500,50,0')   # (a hover with no press at step 100: the world is prepared by pointing at it)
  Expect 'same-origin card, prepared by pointing at it' (($o -match 'completes: crossing to') -and ($o -match 'crossing to cardsb.ddd \(prepared, ready\)')) ''
  $o = Run 'away-cold' @('--no-proximity', '--card-press', '120,700,1')
  Expect 'another origin: needs the hold, crosses when it completes' (($o -match 'the hold begins') -and ($o -match 'completes: crossing to')) ''
  $o = Run 'away-short' @('--card-press', '120,200,1')
  Expect 'another origin: held 0.2 s does not cross' (($o -match 'the hold begins') -and ($o -match 'let go early') -and ($o -notmatch 'completes: crossing to') -and ($o -notmatch 'player: crossing to')) ''
  $o = Run 'away-click-mutant' @('--card-press', '120,60,1') 'card-click-crosses'
  Expect 'MUTANT card-click-crosses: a 60 ms click crosses (the test sees it)' ($o -match 'completes: crossing to') ''
  $o = Run 'away-click' @('--card-press', '120,60,1')
  Expect 'another origin: a 60 ms click does not cross' ($o -notmatch 'completes: crossing to') ''
  $o = Run 'far' @('--card-press', '120,900,2')
  Expect 'a card 4.5 m away cannot be pressed' (($o -notmatch 'is pointed at') -and ($o -notmatch 'completes: crossing to')) ''
  $o = Run 'back' @('--no-proximity', '--card-press', '120,50,0', '--card-press', '1,50,0') '' '4000'   # (the second press is made as soon as the far zone's cards are in)
  Expect 'the home card takes the person back, placed where they left' (($o -match 'the way back: placed where the person left') -and ($o -match 'placed where they left \(-0\.28') -and (([regex]::Matches($o, 'completes: crossing to')).Count -eq 2)) ''
  Expect 'the runs exit cleanly' ($o -notmatch 'FAILED') ''
}
finally {
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
}
Write-Output "card-test: $fails failure(s); runs saved in $tmp"
exit ([int]($fails -gt 0))

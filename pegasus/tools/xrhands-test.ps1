# W479: the headset's hands, driven with no headset (PEGASUS_XR_SIM, src\xrsim.cone; the simulator goes through handsRay as Render does).
#   pwsh -NoProfile -File tools\xrhands-test.ps1 [-Mutant NAME]
# Worlds are made in a temp folder: hub.ddd (cardshub, its "Elsewhere" card to galleryg) and galleryg.ddd (the gallery with ONE still
# bird, 3.5 m up, run by pegasusserver). Local files over https on loopback; nothing from the live site.
#   1 menu:    the left hand on the beam to a menu option (4 cm off it): the pull does the option, the menu stays; X opens the menu,
#              Go to a world opens the list, a left-trigger pull does an option; marker on then X: menu open, marker off, a pull
#              reaches the world (no stroke); Pamela's garden pulled and entered without scrolling
#   2 Jon's path: marker on with B, the Elsewhere card pulled and held (left hand away): it crosses, no stroke is drawn, the marker is
#              off on the far side, and a pull on the bird there brings it down (the server logs `shot is now`)
#   3 building: the Build row on, then a crossing: the mode is Using
#   4 reload:   the menu's Reload in a shared world (W635): the menu shuts and the person is joined to the server again
#   5 keep:     the menu's Reload in a local world keeps the person's place and facing
# -Mutant NAME runs the client with PEGASUS_MUTANT=NAME (pen-takes-cards, marker-stays, build-follows, summon-not-a-pull,
# pointer-one-frame, reload-forgets-place): the run must then FAIL. Every run is --no-audio and the window is away. Exit 0 only if all passed.
param([string]$Mutant = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$srvExe = Join-Path $pg '..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe))"; exit 1 }
$worlds = Join-Path $pg 'worlds'
$tmp = Join-Path $env:TEMP "xrhands-test-$PID"
$certs = Join-Path $tmp 'certs'
New-Item -ItemType Directory -Force $tmp | Out-Null
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$failed = 0
$procs = @()
$checked = 0
$wantChecks = 12     # a run that breaks off part-way must not read as a pass
function Check($what, $ok) { $script:checked++; if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs, $proc = $null) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; if ($proc -and $proc.HasExited) { return $false }; Start-Sleep -Milliseconds 150 }
  $false
}
function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }
function Has($log, $pattern) { (Test-Path -LiteralPath $log) -and (Select-String -Path $log -Pattern $pattern -Quiet) }
function Count($log, $pattern) { if (Test-Path -LiteralPath $log) { @(Select-String -Path $log -Pattern $pattern).Count } else { 0 } }

function Make-Worlds($dir, $port, $base) {
  New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($f in 'cardsb.ddd', 'cardsb.preview.png') { Copy-Item (Join-Path $pg 'tools\fixtures\' + $f) $dir -Force }
  foreach ($f in 'pamela.ddd', 'pamela.preview.png') { Copy-Item (Join-Path $worlds $f) $dir -Force }
  $h = (Get-Content (Join-Path $pg 'tools\fixtures\cardshub.ddd') -Raw) -replace 'https://localhost:@PORT@/cardsb\.ddd', "$base/galleryg.ddd"
  Set-Content -Path (Join-Path $dir 'hub.ddd') -Value $h -NoNewline
  $g = (Get-Content (Join-Path $worlds 'gallery.ddd') -Raw) -replace '(?m)^world gallery\b', 'world galleryg' -replace 'worldState\(file: "gallery\.state\.ddd"\)', "worldState(server: `"localhost:$port`")"
  $one = "    part b0: bird(velocity: (0, 0, 0)), at: (0, 3.5, 0);`n"
  $g2 = [regex]::Replace($g, '(?s)    each i in 0 \.\.< 50 \{.*?\r?\n    \}\r?\n', $one)
  if ($g2 -eq $g) { Write-Output 'FAIL: the gallery text did not have the bird loop'; exit 1 }
  Set-Content -Path (Join-Path $dir 'galleryg.ddd') -Value $g2 -NoNewline
  # the flock's rule flies even a lone bird off towards its home at 3 m/s: here it hovers, so the beam has something to hit. What a
  # click does to it, and its fall, are the gallery's own rules, unchanged
  $s = Get-Content (Join-Path $worlds 'gallery.state.ddd') -Raw
  $s2 = ([regex]'set\(b\.place, b\.place \+ v \* dt\);').Replace($s, 'set(b.place, b.place);', 1)
  if ($s2 -eq $s) { Write-Output 'FAIL: the gallery state did not have the line that moves a bird'; exit 1 }
  Set-Content -Path (Join-Path $dir 'galleryg.state.ddd') -Value $s2 -NoNewline
}

try {
  $dir = Join-Path $tmp 'w'
  $udp = Free-Udp
  New-Item -ItemType Directory -Force $dir | Out-Null
  $fo = Join-Path $tmp 'f.out'
  $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $dir, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $fo -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
  $procs += $file
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $fo) -and ((Get-Content $fo -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
  $base = "https://127.0.0.1:$fport"
  Make-Worlds $dir $udp $base

  function Start-Server($tag) {
    $so = Join-Path $tmp "s-$tag.out"
    $p = Start-Process $srvExe -ArgumentList @('--port', "$udp", '--world-dir', $dir, '--world-url', "$base/galleryg.ddd", '--loopback', '--dev-names') `
      -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "s-$tag.err") -PassThru -WindowStyle Hidden
    $script:procs += $p
    if (-not (Wait-Text $so "Serving on UDP port $udp" 60 $p)) { Write-Output "FAIL: the server did not start (output: $so)"; exit 1 }
    [pscustomobject]@{ proc = $p; out = $so }
  }
  # One client run: the script's steps, the hub as its world, the headset simulator on. Returns the log's path.
  function Run-Case($tag, [string[]]$steps, [string]$world = 'hub.ddd') {
    $sc = Join-Path $tmp "c-$tag.txt"; $log = Join-Path $tmp "c-$tag.out"
    Set-Content $sc (@('wait 3000') + $steps)      # the end of the script quits Pegasus; a `done` line stops the script and does not
    $env:PEGASUS_XR_SIM = $sc
    $env:PEGASUS_BROWSER_FILE = Join-Path $tmp "person-$tag.txt"      # never the person's own bookmarks and history
    if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
    $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', (Join-Path $dir $world)) -WorkingDirectory $pg `
      -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
    Remove-Item Env:PEGASUS_XR_SIM; Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
    $script:procs += $p
    if (-not $p.WaitForExit(150000)) { Stop-Process -Id $p.Id -Force; Write-Host "   TIMEOUT: $tag" }
    $log
  }
  function Ran($log) { (Has $log 'xrsim: done') -and -not (Has $log 'xrsim: FAIL') }

  $srv = Start-Server 'a'

  # --- 1: the menu
  # (a) the left hand 4 cm from the beam to the world strip (Travel): the pull does the option, the menu is not shut
  $l = Run-Case 'menu' @('button x', 'wait 800', 'expect menu', 'lefthand near 4', 'aim menu Travel', 'pull', 'wait 1500', 'expect menu')
  Check '1a the left hand 4 cm off the beam: the pull does the option (Travel opens)' ((Ran $l) -and (Has $l 'browser: menu Travel'))
  # (b) a left-trigger pull on an option does that option
  $l = Run-Case 'left' @('button x', 'wait 800', 'expect menu', 'aim menu Travel', 'pull left', 'wait 1500', 'expect menu')
  Check '1b a left-trigger pull on an option does it' ((Ran $l) -and (Has $l 'browser: menu Travel'))
  # (c) marker on, then X: the menu opens and the marker is off; then a pull reaches the world, no stroke
  $l = Run-Case 'markx' @('marker toggle', 'expect marker on', 'button x', 'wait 800', 'expect menu', 'expect marker off', 'button x', 'wait 800', 'expect closed',
    'aim at 0 350 0', 'pull', 'wait 800', 'expect marker off')
  Check '1c marker on, then X: the menu opens, the marker is off, a pull afterwards draws nothing' ((Ran $l) -and ((Count $l 'marker: stroke') -eq 0))
  # (d) Pamela's garden pulled without scrolling
  $l = Run-Case 'pamela' @('button x', 'wait 800', 'aim menu Travel', 'pull', 'wait 800', 'aim menu Showcase', 'pull', 'wait 800', 'aim menu Pamela', 'pull', 'wait 6000',
    'aim at 0 120 -150', 'pull', 'wait 6000')
  Check '1d Pamela''s garden is pulled in Showcase without scrolling, its doorway opens, and a pull on that goes in' ((Ran $l) -and (Has $l 'a doorway opens to .*pamela\.ddd') -and (Has $l 'player: crossing to .*pamela\.ddd') -and (Has $l 'player: the person inhabits zone 1'))
  # (e) Travel's star keeps the world as a favourite and leaves the menu open
  $l = Run-Case 'mark' @('button x', 'wait 800', 'expect menu', 'aim menu Travel', 'pull', 'wait 800', 'aim menu Favorite this world', 'pull', 'wait 800', 'expect menu')
  Check '1e the star keeps the world and leaves the menu open' ((Ran $l) -and (Has $l 'browser: bookmarked'))

  # --- 2: Jon's path
  $l = Run-Case 'jon' @('button b', 'wait 300', 'expect marker on', 'aim at 28 112 -100', 'hold on', 'wait 3000', 'hold off', 'aim away', 'wait 12000',
    'expect marker off', 'aim at 0 350 0', 'pull', 'wait 2500')
  $so = $srv.out
  Check '2a the card pulled and held with the marker on: it crosses to the gallery' ((Has $l 'completes: crossing to .*galleryg') -or (Has $l 'completes: crossing to .*gallery'))
  Check '2b no stroke is drawn' ((Count $l 'marker: stroke') -eq 0)
  Check '2c the marker is off on the far side' ((Has $l 'marker: off \(crossing\)') -and (Ran $l))
  Check '2d a pull on the bird there brings it down (the server logs the shot)' (Wait-Text $so 'shot is now' 10)

  # --- 3: Building on, then a crossing
  $l = Run-Case 'build' @('button x', 'wait 800', 'aim menu Build', 'pull', 'wait 800', 'button x', 'wait 800', 'aim at 28 112 -100', 'pull', 'wait 6000')
  Check '3 Building on, then a crossing: the mode is Using' (Has $l 'browser: mode Using \(a crossing ends Building\)')

  # --- 4: the menu's Reload in a shared world (W635): the person crosses in, walks, pulls Reload, and is joined again
  # (the card's crossing is what joins the server: a world opened with --world runs by itself)
  $l = Run-Case 'reload' @('aim at 28 112 -100', 'pull', 'wait 6000', 'stick up 700', 'wait 2500', 'button x', 'wait 800', 'expect menu', 'aim menu Reload', 'pull', 'wait 7000', 'expect closed', 'wait 2500')
  # Where they stand is not asserted: the server places a joined person at the arrival, and a client cannot ask for another place
  Check '4 Reload in a shared world shuts the menu (expect closed) and joins the server again' ((Ran $l) -and ((Count $l 'sim: joined as person') -ge 2))

  # --- 5: the menu's Reload in a local world (W635) keeps the person's place and facing. The sim cannot turn, so the world's
  # arrival is turned to face +x while the person stands: a Reload that lost the facing would arrive facing it
  Copy-Item (Join-Path $dir 'pamela.ddd') (Join-Path $dir 'reload.ddd')
  $go = (Join-Path $tmp 'c-keep.go.txt').Replace('\', '/')
  $sc = Join-Path $tmp 'c-keep.txt'; $log = Join-Path $tmp 'c-keep.out'
  Set-Content $sc @('wait 3000', 'stick up 1500', 'wait 2500', 'say before', "more $go")
  $env:PEGASUS_XR_SIM = $sc
  $env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'person-keep.txt'
  if ($Mutant -ne '') { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--world', (Join-Path $dir 'reload.ddd')) -WorkingDirectory $pg `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  Remove-Item Env:PEGASUS_XR_SIM; Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $procs += $p
  $placeRx = '^step \d+ feet \(([^)]*)\) yaw (\S+)'
  $before = $null
  if (Wait-Text $log 'xrsim: before' 90 $p) {
    $before = @(Select-String -Path $log -Pattern $placeRx)[-1].Matches[0].Groups
    $w = Get-Content (Join-Path $dir 'reload.ddd') -Raw
    Set-Content (Join-Path $dir 'reload.ddd') $w.Replace('at: (-8, 0, 3.3), facing: (0, 0, -1)', 'at: (-8, 0, 3.3), facing: (1, 0, 0)') -NoNewline
    Set-Content "$go.tmp" @('button x', 'wait 800', 'expect menu', 'aim menu Reload', 'pull', 'wait 7000', 'expect closed', 'wait 2500')
    Move-Item "$go.tmp" $go
  }
  if (-not $p.WaitForExit(150000)) { Stop-Process -Id $p.Id -Force; Write-Host '   TIMEOUT: keep' }
  $kept = $false
  if ($before) {
    $after = @(Select-String -Path $log -Pattern $placeRx)[-1].Matches[0].Groups
    $a = $before[1].Value -split ', '; $b = $after[1].Value -split ', '
    $moved = [Math]::Sqrt([Math]::Pow([double]$a[0] - [double]$b[0], 2) + [Math]::Pow([double]$a[2] - [double]$b[2], 2))
    $turned = [Math]::Abs([double]$before[2].Value - [double]$after[2].Value)
    $walked = [Math]::Abs([double]$a[2] - 3.3)      # (they left the arrival, so staying put is not arriving again)
    Write-Host "   Reload: moved $moved m, turned $turned rad, from $walked m past the arrival"
    $kept = $moved -le 0.05 -and $turned -le 0.02 -and $walked -gt 0.5
  }
  Check '5 Reload in a local world keeps the person within 5 cm, facing the same way, with the menu shut' ((Ran $log) -and $kept -and (Has $log 'placed where they left'))
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($env:XRHANDS_LOGS) { New-Item -ItemType Directory -Force $env:XRHANDS_LOGS | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err'), (Join-Path $tmp '*.txt') $env:XRHANDS_LOGS -Force }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($checked -ne $wantChecks) { Write-Output "FAIL: $checked of $wantChecks checks ran"; $failed++ }
if ($failed -eq 0) { Write-Output 'xrhands-test: all passed'; exit 0 } else { Write-Output "xrhands-test: $failed FAILED"; exit 1 }

# Covers: pegasuscore/src/netplay.cone, pegasuscore/src/partsync.cone, pegasuscore/src/simactor.cone, pegasusserver/src/pegasusserver.cone, pegasus/tools/fixtures/first.ddd
# Two-client loopback tests (W117, W125): a server and headless clients, as processes. Build first (build.ps1); output goes to build\run-<scenario>. Usage: net-test.ps1 loop|loss|glide|glideloss|avatar|rejoin|refuse [world]
param([string]$Scenario = "loop", [string]$World = "tools\fixtures\first.ddd", [string]$Tag = "", [string]$AfterSteps = "60", [string]$ServerExe = "", [switch]$NoCache)
# -NoCache (NB7): no mesh cache, so each client builds every part itself (with PEGASUS_NATIVE=1, as native code) instead of reading what
# the server's or another client's build left. PEGASUS_NATIVE and PEGASUS_MESH_HASHES in the environment reach every process.
# run (W635): A walks, runs, walks and runs (PEGASUS_RUN_AT) with packets lost, B only walks; A's prediction must agree with the server
# and it must be corrected no more often than B. The mutant server-ignores-run (PEGASUS_MUTANT) must fail it.
# The script exits 1 on any DIFFER, and when a client of the scenario never got as far as comparing: its part hashes and its prediction
# both checked against the server and found "ok" (refuse: the client's REFUSED line instead).
# The server is pegasus-server (W149; ..\..\pegasusserver\build.ps1 builds it); -ServerExe names another (a pegasus.exe is run as `--serve`, the old way)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg "build\release\pegasus.exe"
if ($ServerExe -eq "") { $ServerExe = Join-Path $pg "..\pegasusserver\build\release\pegasusserver.exe" }
if (-not (Test-Path -LiteralPath $ServerExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($ServerExe)) (build pegasusserver)"; exit 1 }
$oldServe = $ServerExe -like "*\pegasus.exe"
# Its own mesh cache for this run, removed after (a cache shared with another lane's run changes what a run does; W156)
$cacheDir = Join-Path $env:TEMP "net-test-cache-$PID"
$env:PEGASUS_MESH_CACHE = if ($NoCache) { "off" } else { $cacheDir }
$out = Join-Path $pg "build\run-$Scenario$Tag"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Force -ErrorAction SilentlyContinue
$procs = @()
function Start-P($name, $argv) {
  $which = if ($name -eq "server") { $ServerExe } else { $exe }
  if ($name -ne "server") { $argv = @("--no-audio") + $argv }   # silent: no client of this test makes a sound (W162)
  $p = Start-Process -FilePath $which -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p
  $p
}
$bad = 0   # checks that did not hold
function Verdict([string]$line, $ok) { if (-not $ok) { $script:bad++ }; Write-Host "${line}: $(if ($ok) { 'MATCH' } else { 'DIFFER' })" }
function Said($name, $pattern) { [bool](Select-String -Path "$out\$name.log" -Pattern $pattern -Quiet -ErrorAction SilentlyContinue) }
function Wait-Line($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) {
    if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }
    Start-Sleep -Milliseconds 100
  }
  $false
}
function Wait-Exit($p, $secs) { if (-not $p.WaitForExit($secs * 1000)) { Write-Host "TIMEOUT: pid $($p.Id) did not exit in $secs s"; Stop-Process -Id $p.Id -Force } }

$port = 47117
if ($Scenario -eq "solid") {
  # W518: A walks straight ahead (-z) at one solid part and is stopped by it, on the server and in A's own prediction. -Tag names the kind of
  # solid: box, sphere, cylinder (a stand-in each), mesh (no stand-in: the part's own triangles) or free (no part). $env:SOLID_Y is the beach's height there.
  $stand = switch ($Tag) { "box" { "solid: box(width: 1.5, height: 2, depth: 0.6)" } "sphere" { "solid: sphere(radius: 0.8)" } "cylinder" { "solid: cylinder(radius: 0.5, height: 2)" } default { "" } }
  if (-not $env:SOLID_Y) { $env:SOLID_Y = "0.5" }
  # the island's land (a world with none has no solid physics: its body walks the plane it started on) and its beach arrival, the part 1.5 m ahead of it
  $blocker = if ($Tag -eq "free") { "" } else { "  part blocker: box(width: 1.5, height: 3, depth: 0.6), material: materials.stone, at: (-22, $(if ($Tag -eq 'sphere') { [double]$env:SOLID_Y + 0.5 } else { $env:SOLID_Y }), 497.5)$(if ($stand) { ", $stand" });`n" }
  $worldText = "world solidwalk {`n  folder materials { material stone: physical(color: srgb(150, 140, 130), roughness: 0.8); }`n  part land: islandLand();`n  part sea: islandSea(), solid: false;`n  folder arrivals { arrival start, at: (-22, 0, 499), facing: (0, 0, -1); }`n$blocker}`n"
  $World = "$out\solid.ddd"
  [IO.File]::WriteAllText($World, $worldText)
  $port = Get-Random -Minimum 47200 -Maximum 48900
}
if ($Scenario -eq "lamp") {
  $World = "worlds\lamp.ddd"                                  # the scenario's own world, whatever the argument says (W145)
  $port = Get-Random -Minimum 47200 -Maximum 48900            # not the port another lane's server may hold
}
$srvArgs = @($(if ($oldServe) { "--serve" } else { "--port" }), "$port", "--loopback", "--world", $World)
if (-not $oldServe) { $srvArgs += "--dev-names" }
$target = "127.0.0.1:$port"
switch ($Scenario) {
  "loop" { $srvArgs += @("--steps", "1800", "--until-empty") }
  "loss" { $srvArgs += @("--steps", "1800", "--until-empty", "--impair", "50", "20", "10") }
  "glide" { $srvArgs += @("--steps", "1800", "--until-empty") }
  "light" { $srvArgs += @("--steps", "1800", "--until-empty"); $env:PEGASUS_LIGHT_CHANGE = "400:sun:25000" }
  "lamp" { $srvArgs += @("--steps", "480") }       # W145: lamp.ddd; A walks into the lantern's area (B stands away); the server ends while A is still there
  "avatar" { $srvArgs += @("--steps", "1800", "--until-empty") }
  "glideloss" { $srvArgs += @("--steps", "1800", "--until-empty", "--impair", "50", "20", "10") }
  "rejoin" { $srvArgs += @("--steps", "900") }
  "solid" { $srvArgs += @("--steps", "1200", "--until-empty") }
  "crowd" { $srvArgs += @("--steps", "1800", "--until-empty") }   # W518: eight clients walk at once (the server's step time with 8 walkers)
  "fly" { $srvArgs += @("--steps", "1500", "--until-empty") }  # W200: A flies (PEGASUS_FLY_AT) and lands; B stands and watches
  "refuse" { $srvArgs += @("--steps", "400") }
  "run" { $srvArgs += @("--steps", "1500", "--until-empty", "--impair", "10", "20", "10") }   # W635: 1 packet in 100 lost
}
$srv = Start-P "server" $srvArgs
Remove-Item Env:PEGASUS_LIGHT_CHANGE -ErrorAction SilentlyContinue   # only the server changes a light
if (-not (Wait-Line "$out\server.log" "Serving on UDP port" 20)) { Write-Host "server did not start"; Stop-Process -Id $srv.Id -Force; exit 1 }
if ($Scenario -eq "loss" -or $Scenario -eq "glideloss" -or $Scenario -eq "run") {
  if (-not (Wait-Line "$out\server.log" "Relay: port" 5)) { Write-Host "no relay"; exit 1 }
  $rp = (Select-String -Path "$out\server.log" -Pattern "Relay: port (\d+)").Matches[0].Groups[1].Value
  $target = "127.0.0.1:$rp"
}
$cl = @("--join", $target, "--world", $World)
if ($Scenario -eq "glide" -or $Scenario -eq "glideloss") {
  # B stands and watches; A presses the white rook (a1) and then the square e4; the rook glides there
  $b = Start-P "clientB" ($cl + @("--steps", "640", "--stand"))
  Start-Sleep -Milliseconds 1500
  $a = Start-P "clientA" ($cl + @("--steps", "520", "--press", "220,-175,175", "--press", "270,25,25"))
  Start-Sleep -Milliseconds 500
  $c = Start-P "clientC" ($cl + @("--shot", "$out\clientC.bmp", "--shot-after", "330"))
  Wait-Exit $a 60; Wait-Exit $b 60; Wait-Exit $c 60; Wait-Exit $srv 60
} elseif ($Scenario -eq "avatar") {
  # A walks toward the board; C stands at the start and shoots what it sees (A drawn as the world's avatar)
  $a = Start-P "clientA" ($cl + @("--steps", "420"))
  Start-Sleep -Milliseconds 1500
  $c = Start-P "clientC" ($cl + @("--stand", "--shot", "$out\clientC.bmp", "--shot-after", $AfterSteps))
  Wait-Exit $a 60; Wait-Exit $c 60; Wait-Exit $srv 60
} elseif ($Scenario -eq "loop" -or $Scenario -eq "loss" -or $Scenario -eq "light") {
  $b = Start-P "clientB" ($cl + @("--steps", "520", "--stand"))
  Start-Sleep -Milliseconds 1500
  $a = Start-P "clientA" ($cl + @("--steps", "420"))
  Wait-Exit $a 60; Wait-Exit $b 60; Wait-Exit $srv 60
} elseif ($Scenario -eq "lamp") {
  $b = Start-P "clientB" ($cl + @("--steps", "420", "--stand"))
  Start-Sleep -Milliseconds 1000
  $a = Start-P "clientA" ($cl + @("--steps", "520"))
  Wait-Exit $a 60; Wait-Exit $b 60; Wait-Exit $srv 60
} elseif ($Scenario -eq "fly") {
  # A climbs, travels and comes down against the server (its prediction must agree with the server's body at every acknowledged
  # sample: "check prediction" and "check fly" in clientA's log); B stands. The mutant server-ignores-fly (PEGASUS_MUTANT on the server) must fail A
  $b = Start-P "clientB" ($cl + @("--steps", "900", "--stand"))
  Start-Sleep -Milliseconds 1500
  $env:PEGASUS_FLY_AT = "100"
  $a = Start-P "clientA" ($cl + @("--steps", "800", "--stand"))
  Remove-Item Env:PEGASUS_FLY_AT -ErrorAction SilentlyContinue
  Wait-Exit $a 90; Wait-Exit $b 90; Wait-Exit $srv 90
} elseif ($Scenario -eq "run") {
  $b = Start-P "clientB" ($cl + @("--steps", "600"))
  Start-Sleep -Milliseconds 1500
  $env:PEGASUS_RUN_AT = "100"
  $a = Start-P "clientA" ($cl + @("--steps", "520", "--stand"))
  Remove-Item Env:PEGASUS_RUN_AT -ErrorAction SilentlyContinue
  Wait-Exit $a 90; Wait-Exit $b 90; Wait-Exit $srv 90
} elseif ($Scenario -eq "crowd") {
  # eight clients each walk forward from the start (they do not collide with each other); the server's summary line gives its step time
  $cs = @(); foreach ($n in "A", "B", "C", "D", "E", "F", "G", "H") { $cs += Start-P "client$n" ($cl + @("--steps", "420")); Start-Sleep -Milliseconds 400 }
  $peak = 0L; $end = (Get-Date).AddSeconds(240)
  while (-not $srv.HasExited -and (Get-Date) -lt $end) { try { $srv.Refresh(); $peak = [Math]::Max($peak, $srv.PeakWorkingSet64) } catch { }; Start-Sleep -Milliseconds 200 }
  foreach ($c in $cs) { Wait-Exit $c 120 }; Wait-Exit $srv 30
  Write-Host ("MEMORY server peak working set: {0:N1} MB" -f ($peak / 1MB))
} elseif ($Scenario -eq "solid") {
  $a = Start-P "clientA" ($cl + @("--steps", "520"))
  Wait-Exit $a 90; Wait-Exit $srv 90
} elseif ($Scenario -eq "rejoin") {
  $a1 = Start-P "clientA1" ($cl + @("--steps", "200"))
  Wait-Exit $a1 40
  $a2 = Start-P "clientA2" ($cl + @("--steps", "200"))
  Wait-Exit $a2 40; Wait-Exit $srv 60
} elseif ($Scenario -eq "refuse") {
  $a = Start-P "clientA" @("--join", $target, "--parts40", "--steps", "200")
  Wait-Exit $a 40; Wait-Exit $srv 60
}
foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
foreach ($f in Get-ChildItem "$out\*.log") {
  Write-Host "== $($f.Name)"
  Get-Content $f | Select-String -Pattern "^(check|net |sim: |pegasus:|Serving|Relay|REFUSED|loader:|render: light)" | ForEach-Object { $_.Line }
}
foreach ($p in $procs) { Write-Host "exit pid $($p.Id): $($p.ExitCode)" }
# glide scenarios: every client must end with each moved part where the server has it
if ($Scenario -like "glide*") {
  $srvParts = @(Get-Content "$out\server.log" | Select-String -Pattern "^net server: final part (.*)$" | ForEach-Object { $_.Matches[0].Groups[1].Value })
  foreach ($n in "clientA", "clientB", "clientC") {
    $got = @(Get-Content "$out\$n.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^net client: person \d+ final part (.*)$" | ForEach-Object { $_.Matches[0].Groups[1].Value })
    if ($n -eq "clientC") { continue }
    $same = ($got.Count -eq $srvParts.Count) -and (($got -join "|") -eq ($srvParts -join "|"))
    Verdict "GLIDE-CHECK $n final parts [$($got -join '; ')] vs server [$($srvParts -join '; ')]" ($same -and $srvParts.Count -gt 0)
  }
}
# light scenario (W142): the server changes the sun's lux at its step 400; each client's Render must end with the server's light
if ($Scenario -eq "light") {
  $srvLight = (Get-Content "$out\server.log" | Select-String -Pattern "^sim: light: (.*?), \d+ look changes").Matches | Select-Object -First 1
  Write-Host "LIGHT-CHECK server: $($srvLight.Groups[1].Value)"
  foreach ($n in "clientA", "clientB") {
    $r = (Get-Content "$out\$n.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^render: light: (.*)$").Matches | Select-Object -First 1
    $s = (Get-Content "$out\$n.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^sim: light: (.*?), \d+ look changes").Matches | Select-Object -First 1
    $lux = [regex]::Match($srvLight.Groups[1].Value, "lux ([\d.]+)").Groups[1].Value
    $rlux = [regex]::Match($r.Groups[1].Value, "lux ([\d.]+)").Groups[1].Value
    $slux = [regex]::Match($s.Groups[1].Value, "lux ([\d.]+)").Groups[1].Value
    # 25000 is what the server changed the sun to: all three still at the old light would agree too
    Verdict "LIGHT-CHECK $n render: $($r.Groups[1].Value) | sim: $($s.Groups[1].Value)" (($lux -eq "25000.000") -and ($lux -eq $rlux) -and ($lux -eq $slux))
  }
}
# lamp scenario (W145, W152): lamp.ddd's `near` lives on the client (`lives: client`, derived from `me`), so each client runs the derive
# of the glass's tint for its own visitor and the server runs none and sends none. Client A walks into the lantern's area and B stands
# away: A's lamp is lit (400 cd) and B's is not (0 cd, the tint 0 its derive wrote at the start), while the server's lamp is as the
# world defined it (400 cd, no tint change, no look change). The shared part hashes still match, as the tint is on no shared state.
if ($Scenario -eq "solid") {
  # the client's body and the server's end at the same feet, and the part stopped it (a free walk ends at z -2.8; the part's near face is at -2.2 or less)
  $sf = [regex]::Match((Get-Content "$out\server.log" | Select-String -Pattern "person 1 left: .* feet (\([^)]*\))").Line, "feet (\([^)]*\))").Groups[1].Value
  $cf = [regex]::Match((Get-Content "$out\clientA.log" | Select-String -Pattern "final feet (\([^)]*\))").Line, "final feet (\([^)]*\))").Groups[1].Value
  $z = [double](($sf.Trim("()") -split ",")[2])
  Verdict "SOLID-CHECK $Tag server feet $sf, client feet $cf, stopped by the part (a free walk ends at z 496.2, the part's face is at 497.8)" (($sf -ne "") -and ($sf -eq $cf) -and (($Tag -eq 'free') -or ($z -gt 497.8)))
}
if ($Scenario -eq "lamp") {
  $srvLamp = (Get-Content "$out\server.log" | Select-String -Pattern "^sim: light: .*?(\d+) lamps \(first ([\d.]+) cd\)").Matches | Select-Object -First 1
  $cd = $srvLamp.Groups[2].Value
  $sch = [regex]::Match((Get-Content "$out\server.log" | Select-String -Pattern "^sim: light: .* (\d+) look changes").Line, "(\d+) look changes").Groups[1].Value
  $stints = (Get-Content "$out\server.log" | Select-String -Pattern 'tint set to').Count
  Verdict "LAMP-CHECK server: lamp $cd cd, $stints tint changes, $sch look changes" (([double]$cd -eq 400) -and ($stints -eq 0) -and ($sch -eq '0'))
  foreach ($n in @(@("clientA", "400", 2), @("clientB", "0", 1))) {
    $name = $n[0]; $want = $n[1]; $wantChanges = $n[2]
    $r = (Get-Content "$out\$name.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^render: light: .*?\(first ([\d.]+) cd\)").Matches | Select-Object -First 1
    $s = (Get-Content "$out\$name.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^sim: light: .*?\(first ([\d.]+) cd\)").Matches | Select-Object -First 1
    $ch = [regex]::Match((Get-Content "$out\$name.log" | Select-String -Pattern "^sim: light: .* (\d+) look changes").Line, "(\d+) look changes").Groups[1].Value
    $hash = (Get-Content "$out\$name.log" | Select-String -Pattern "^check part hashes: .*differed: ok").Count
    $good = ([double]$r.Groups[1].Value -eq [double]$want) -and ([double]$s.Groups[1].Value -eq [double]$want) -and ($ch -eq "$wantChanges") -and ($hash -eq 1)
    Verdict "LAMP-CHECK $name render $($r.Groups[1].Value) cd | sim $($s.Groups[1].Value) cd, $ch look changes, part hashes $(if ($hash -eq 1) { 'match' } else { 'DIFFER' }) (wanted $want cd, $wantChanges changes)" $good
  }
}
Remove-Item -Recurse -Force $cacheDir -ErrorAction SilentlyContinue
if ($Scenario -eq "run") {
  # W635: each client's line says whether its prediction agreed with the server, and how often it was corrected
  $said = @{}
  foreach ($n in "clientA", "clientB") {
    $said[$n] = (Get-Content "$out\$n.log" -ErrorAction SilentlyContinue | Select-String -Pattern "^check prediction: .*?(\d+) corrections.*: (ok|FAILED)$").Matches | Select-Object -First 1
  }
  $good = $said.clientA -and $said.clientB -and ($said.clientA.Groups[2].Value -eq "ok") -and ([int]$said.clientA.Groups[1].Value -le [int]$said.clientB.Groups[1].Value)
  Verdict "RUN-CHECK runner $($said.clientA.Groups[1].Value) corrections, walker $($said.clientB.Groups[1].Value)" $good
}
# Did the comparisons happen? A client that crashed, was refused or never joined prints no DIFFER
$compared = switch ($Scenario) {
  "avatar" { "clientA" }
  "solid" { "clientA" }
  "rejoin" { "clientA1", "clientA2" }
  "crowd" { "A", "B", "C", "D", "E", "F", "G", "H" | ForEach-Object { "client$_" } }
  "refuse" { }
  default { "clientA", "clientB" }
}
foreach ($n in $compared) {
  if (-not (Said $n '^check part hashes: [1-9]\d* shared snapshots compared, 0 differed: ok$')) { Write-Host "FAIL ${n}: its part hashes were not compared with the server's and found the same"; $bad++ }
  if (-not (Said $n '^check prediction: .*: ok$')) { Write-Host "FAIL ${n}: its prediction was not checked against the server and found ok"; $bad++ }
}
if ($Scenario -eq "fly" -and -not (Said "clientA" '^check fly: .*: ok$')) { Write-Host "FAIL clientA: check fly did not say ok"; $bad++ }
# clientC only watches and takes its picture: it compares nothing, so it must have joined, ended well and written the picture
if ($Scenario -like "glide*" -or $Scenario -eq "avatar") {
  if (-not ((Said "clientC" '^sim: joined as person') -and (Said "clientC" '^pegasus: ok$') -and (Test-Path "$out\clientC.bmp"))) { Write-Host "FAIL clientC: it did not join, end well and take its picture"; $bad++ }
}
if ($Scenario -eq "refuse" -and -not (Said "clientA" '^REFUSED by the server: this server runs another world')) { Write-Host "FAIL clientA: it was not refused for running another world"; $bad++ }
if ($bad -gt 0) { Write-Host "NET TEST $Scenario FAILED ($bad)"; exit 1 }
Write-Host "NET TEST $Scenario PASSED"
exit 0

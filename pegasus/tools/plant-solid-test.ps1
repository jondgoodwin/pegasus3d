# Covers: pegasuscore/src/simactor.cone, pegasuscore/src/walker.cone, pegasuscore/src/worldimage.cone, pegasuscore/src/loadercore.cone, pegasuscore/src/loaderactor.cone, partbuild/src/plantplan.cone
# W749: what a growing plant blocks with and is touched by follows its growth, on a server and its clients. Headless. Build
# first (pegasus\build.ps1 and pegasusserver\build.ps1). About a minute.
#   pwsh tools\plant-solid-test.ps1
# A tree grows from nothing. Presses straight down tell what each place picks (the client's own `presslog` line): nothing at
# level 0, nothing beside the seedling though the full tree would be there, the seedling on it; a second client that joins
# while it is a seedling picks the same, and its join completes. The tree is then full grown at once where that person
# stands, and they are pushed out of its trunk. A second tree grows over 10 s: the server swaps its body at each step and
# never holds more than one shape for it.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }

$tmp = Join-Path $env:TEMP "plant-solid-test-$PID"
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
function Start-Server($world, $port) {
  $env:PEGASUS_TRACE_BODY = '1'
  $s = Start-P $srvExe 's' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names')
  Remove-Item Env:\PEGASUS_TRACE_BODY -ErrorAction SilentlyContinue
  $null = Wait-Text $s.out "Serving on UDP port $port" 60 $s.proc
  $s
}
function Kill-P($s) { if (-not $s.proc.HasExited) { Stop-Process -Id $s.proc.Id -Force -ErrorAction SilentlyContinue; $null = $s.proc.WaitForExit(5000) } }
function Run-Client($argv) {
  $env:PEGASUS_NETDIAG = '1'; $env:PEGASUS_TRACE_BODY = '1'
  $c = Start-P $exe 'c' $argv
  Remove-Item Env:\PEGASUS_NETDIAG, Env:\PEGASUS_TRACE_BODY -ErrorAction SilentlyContinue
  if (-not $c.proc.WaitForExit(90000)) { Write-Output "   TIMEOUT pid $($c.proc.Id)"; Stop-Process -Id $c.proc.Id -Force }
  Get-Content $c.out
}
# What each of a client's presses picked, in order: the part's name, or none
function Picks($lines) { @(foreach ($l in $lines) { if ($l -match '^presslog sent step \d+ part (?:\w+\.)?(\w+)\s*$') { $Matches[1] } }) }

try {
  $world = Join-Path $tmp 'seedling.ddd'
  [IO.File]::WriteAllText($world, @"
world seedling {
  material stone: matte(srgb(150, 140, 130));
  species s: tree(height: 12 m, bark: stone);
  var sown: bool = false;
  var grownUp: bool = false;
  part bed: box(width: 0.8, height: 0.8, depth: 0.8), material: stone, at: (0, 0.4, 0) {
    on clicked() { sown = true; }
  }
  part sprout: plant(species: s, grown: if grownUp { 1 } else if sown { 0.04 } else { 0 }), at: (4, 0, 0) {
    on clicked() { grownUp = true; }
  }
  waypoint start, at: (4, 0, 0.05), facing: (0, 0, -1);
}
"@)
  $udp = Free-Udp
  $join = @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "`"$world`"", '--stand')
  $s = Start-Server $world $udp

  # at level 0: the place the plant will be picks nothing; then the bed is pressed, which sows it
  $a = Run-Client ($join + @('--steps', '240', '--press', '90,400,0', '--press', '150,0,0'))
  $picks = Picks $a
  Write-Output "   the first client's presses picked: $($picks -join ', ')"
  Check 'at level 0 a press where the plant will be picks nothing' ($picks.Count -eq 2 -and $picks[0] -eq 'none' -and $picks[1] -eq 'bed')

  # a client that joins while it is a seedling: beside it nothing, on it the plant, which grows it full; beside it then hits
  $b = Run-Client ($join + @('--steps', '420', '--press', '150,500,0', '--press', '210,400,0', '--press', '360,500,0'))
  $picks = Picks $b
  Write-Output "   the client that joined mid-growth picked: $($picks -join ', ')"
  Check 'the client that joined mid-growth completes its join' (@($b | Where-Object { $_ -match '^sim: joined as person' }).Count -eq 1)
  Check 'a press 1 m beside a seedling misses it' ($picks.Count -ge 1 -and $picks[0] -eq 'none')
  Check 'a press on the seedling hits it' ($picks.Count -ge 2 -and $picks[1] -eq 'sprout')
  Check 'full grown, the press beside it hits it: its box followed' ($picks.Count -eq 3 -and $picks[2] -eq 'sprout')
  Check 'the client pushed itself out of the trunk that grew round it' (@($b | Where-Object { $_ -match 'body pushed a walker out: (?:\w+\.)?sprout' }).Count -ge 1)
  Kill-P $s
  $srv = @(Get-Content $s.out)
  Check 'the server pushed the person out of the trunk that grew round them' (@($srv | Where-Object { $_ -match 'body pushed a walker out: (?:\w+\.)?sprout' }).Count -ge 1)

  # a whole growth, one step each half second: the body is made again at each, and one shape is held for it
  $world = Join-Path $tmp 'growing.ddd'
  [IO.File]::WriteAllText($world, @"
world growing {
  material stone: matte(srgb(150, 140, 130));
  species s: tree(height: 6 m, bark: stone);
  var planted: moment = never;
  var sown: bool = false;
  part bed: box(width: 0.8, height: 0.8, depth: 0.8), material: stone, at: (0, 0.4, 0) {
    on clicked() { planted = now(); sown = true; }
  }
  part sprout: plant(species: s, grown: if sown { since(planted) / 10 s } else { 0 }), at: (4, 0, 0);
  waypoint start, at: (0, 0, 2.5), facing: (0, 0, -1);
}
"@)
  $udp = Free-Udp
  $join = @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "`"$world`"", '--stand')
  $s = Start-Server $world $udp
  $c = Run-Client ($join + @('--steps', '900', '--press', '90,0,0'))
  Kill-P $s
  foreach ($side in @(@('server', @(Get-Content $s.out)), @('client', $c))) {
    $who = $side[0]
    $made = @($side[1] | Where-Object { $_ -match 'body made: (?:\w+\.)?sprout .*, shapes (\d+)' })
    $most = ($made | ForEach-Object { [int]([regex]::Match($_, 'shapes (\d+)').Groups[1].Value) } | Measure-Object -Maximum).Maximum
    Write-Output "   over a whole growth the $who made the plant's body $($made.Count) times, holding at most $most shape(s) (the bed's is one)"
    Check "the $who swaps the body step by step (at least 18 bodies) and holds one shape for the plant" ($made.Count -ge 18 -and $made.Count -le 22 -and $most -le 2)
  }
  # from nothing to full grown at once with a person standing where the trunk is: pushed out, they can walk away (this
  # client walks forward, toward -z, for two seconds from step 60)
  $world = Join-Path $tmp 'jumping.ddd'
  [IO.File]::WriteAllText($world, @"
world jumping {
  material stone: matte(srgb(150, 140, 130));
  species s: tree(height: 20 m, bark: stone);
  var sown: bool = false;
  part bed: box(width: 0.8, height: 0.8, depth: 0.8), material: stone, at: (0, 0.4, 0) {
    on clicked() { sown = true; }
  }
  part sprout: plant(species: s, grown: if sown { 1 } else { 0 }), at: (4, 0, 0);
  waypoint start, at: (4, 0, -0.05), facing: (0, 0, -1);
}
"@)
  $udp = Free-Udp
  $s = Start-Server $world $udp
  $c = Run-Client @('--no-audio', '--join', "127.0.0.1:$udp", '--world', "`"$world`"", '--steps', '300', '--press', '40,0,0')
  Kill-P $s
  $end = @(foreach ($l in $c) { if ($l -match '^sim: the person ends at \((-?[\d.]+), (-?[\d.]+)\)') { [double]$Matches[1], [double]$Matches[2] } })
  Write-Output "   the person who stood in the trunk's place walked to ($($end -join ', ')); the plant is at (4, 0)"
  Check 'grown from nothing to full at once round a person: they are pushed out' (@($c | Where-Object { $_ -match 'body pushed a walker out: (?:\w+\.)?sprout' }).Count -ge 1)
  Check 'and they walk away' ($end.Count -eq 2 -and [Math]::Sqrt([Math]::Pow($end[0] - 4, 2) + [Math]::Pow($end[1], 2)) -gt 2)
  $done = $true
}
finally {
  foreach ($p in $procs) { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  # the logs are kept where PLANT_SOLID_LOGS says, and after a failure in any case, under build\
  $keep = if ($env:PLANT_SOLID_LOGS) { $env:PLANT_SOLID_LOGS } elseif ($failed -or -not $done) { Join-Path $here "..\build\plant-solid-test\$PID" }
  if ($keep) { New-Item -ItemType Directory -Force $keep | Out-Null; Copy-Item (Join-Path $tmp '*.out'), (Join-Path $tmp '*.err') $keep -Force; Write-Output "logs kept in $([IO.Path]::GetFullPath($keep))" }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'plant-solid-test: all passed'; exit 0 } else { Write-Output "plant-solid-test: $failed FAILED"; exit 1 }

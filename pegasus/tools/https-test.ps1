# Covers: webfetch/src/webfetch.cone, pegasuscore/src/worldfetch.cone, pegasuscore/src/netplay.cone, pegasus/tools/fixtures/first.ddd, pegasus/tools/splitworld.py, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# Worlds over https, end to end on loopback with a self-signed certificate (tools\selfsigned.ps1; pegasus trusts it only through its
# test switch PEGASUS_TEST_TRUST_CA). Run from anywhere:  pwsh tools\https-test.ps1
# 1. first.ddd and the split world (cut from first.ddd as the test starts) open over https, cold (a fresh cache) and warm (the cache filled): the run's checks pass, and the
#    split world's second open fetches the manifest and no file;
# 2. a certificate that is not the trusted one, and no trust switch at all (the system's roots do not know it), each refuse the fetch:
#    the refusal is said once, the world does not open, and no file is fetched;
# 3. connected play: a server runs the world from its https address, a client with no copy of it (--world-from-server) is told the
#    address in the Welcome, fetches the world from there itself, and joins (the definition-sum check holds it to the server's).
# The real-internet figures are tools\arrival-test.ps1 -Url. Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$serverExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'    # the server is its own program (W149)
if (-not (Test-Path -LiteralPath $serverExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($serverExe)) (build pegasusserver)"; exit 1 }

# The split world is cut here, from tools\fixtures\first.ddd, into a folder of this test's own under the build folder (the pieces are not
# checked in; splitworld.py writes the sizes and hashes of the bytes it cuts). That folder is served as the worlds folder: first.ddd
# and its state file beside split\first.world.
$worlds = Join-Path $here '..\build\tests\https-test-worlds'
Remove-Item -Recurse -Force $worlds -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $worlds | Out-Null
foreach ($f in 'first.ddd', 'first.state.ddd') { Copy-Item (Join-Path $here "..\tools\fixtures\$f") $worlds }
python (Join-Path $here 'splitworld.py') (Join-Path $worlds 'first.ddd') (Join-Path $worlds 'split') first | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Output 'FAIL: splitworld.py could not cut tools\fixtures\first.ddd'; exit 1 }
$firstFiles = @(Get-Content (Join-Path $worlds 'split\first.world') | Where-Object { $_ -match '^\S+ \d+ ' }).Count
Write-Output "cut tools\fixtures\first.ddd into $firstFiles files in $((Resolve-Path (Join-Path $worlds 'split')).Path)"

$tmp = Join-Path $env:TEMP "https-test-$PID"
$certs = Join-Path $tmp 'certs'
New-Item -ItemType Directory -Force $tmp | Out-Null
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$failed = 0
function Check($what, $good) { if ($good) { Write-Output "PASS $what" } else { Write-Output "FAIL $what"; $script:failed++ } }
# Lines of $text that match $pat, case-sensitively: the refusal line is "REFUSED", and the audio line's "0 commands refused" is not it
# (a case-insensitive match counted both, and failed all four refusal tests once Audio printed that line; W156)
function Count($text, $pat) { @($text -split "`n" | Where-Object { $_ -cmatch $pat }).Count }

$out = Join-Path $tmp 's.out'; $err = Join-Path $tmp 's.err'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), (Resolve-Path $worlds).Path, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
$srvPegasus = $null
try {
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) {
    Start-Sleep -Milliseconds 100
    if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] }
  }
  if ($port -eq 0) { Write-Output 'the server did not start'; exit 3 }
  $base = "https://127.0.0.1:$port"
  $cache = Join-Path $tmp 'cache'
  $env:PEGASUS_MESH_CACHE = $cache
  function Open($path, $local, $extra = @()) {
    (& $exe --no-audio --world "$base/$path" --keys-from (Join-Path $worlds $local) --steps 300 @extra 2>&1 | Out-String)
  }
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'

  # 1
  foreach ($w in @(@('first.ddd', 'first.ddd'), @('split/first.world', 'split\first.world'))) {
    Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
    $cold = Open $w[0] $w[1]
    $okCold = (($cold -match 'with TLS \(certificate verified\)') -and ($cold -match 'jobs started nearest first: yes: ok') -and ($cold -match 'check resident keys: \d+ \(want \d+\), \d+ released: ok'))
    Check "$($w[0]) over https, cold: answered with TLS, the run's checks pass" $okCold
    if (-not $okCold) { $cold -split "`n" | Where-Object { $_ -match 'fetch:|arrival:|loader:|check |nearest' } | Select-Object -First 12 | ForEach-Object { Write-Output "   $_" } }
    $warm = Open $w[0] $w[1]
    $okWarm = ($warm -match 'jobs started nearest first: yes: ok') -and ($warm -match '0 built')
    if ($w[0] -like '*.world') { $okWarm = $okWarm -and ($warm -match "arrival: $firstFiles files: $firstFiles kept, 0 fetched") }
    Check "$($w[0]) over https, warm: nothing built$(if ($w[0] -like '*.world') { ', every file kept, none fetched' })" $okWarm
    if (-not $okWarm) { $warm -split "`n" | Where-Object { $_ -match 'arrival: \d+ files|mesh cache:|fetch:' } | ForEach-Object { Write-Output "   $_" } }
  }

  # --world takes the address on its own (no local copy named for a key count): the run exits ok
  Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
  $null = & $exe --no-audio --world "$base/split/first.world" --steps 300 2>&1
  Check '--world with an https address and nothing else: exit 0' ($LASTEXITCODE -eq 0)

  # 2
  foreach ($case in @(@('another certificate than the trusted one', (Join-Path $certs 'other.pem')), @('no trust switch (the system roots)', ''))) {
    foreach ($w in @('first.ddd', 'split/first.world')) {
      if ($case[1]) { $env:PEGASUS_TEST_TRUST_CA = $case[1] } else { Remove-Item Env:PEGASUS_TEST_TRUST_CA -ErrorAction SilentlyContinue }
      Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
      $o = Open $w ($w -replace '/', '\')
      $okRef = ((Count $o 'REFUSED') -eq 1 -and -not ($o -match 'answered over') -and -not ($o -match 'parts declared'))
      Check "$w with $($case[0]): refused and said once, the world not opened" $okRef
      if (-not $okRef) { $o -split "`n" | Where-Object { $_ -match 'fetch:|arrival:|parts declared|REFUSED|loader:' } | Select-Object -First 8 | ForEach-Object { Write-Output "   $_" } }
    }
  }
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'

  # 3
  Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
  $srvOut = Join-Path $tmp 'srv.out'
  $u = New-Object System.Net.Sockets.UdpClient 0; $udp = $u.Client.LocalEndPoint.Port; $u.Close()   # a free port: two lanes may run this at once
  $srvPegasus = Start-Process $serverExe -ArgumentList @('--port', "$udp", '--world-dir', (Join-Path $worlds 'split'), '--world-url', "$base/split/first.world", '--loopback', '--dev-names', '--until-empty', '--steps', '900') `
    -RedirectStandardOutput $srvOut -RedirectStandardError (Join-Path $tmp 'srv.err') -PassThru -WindowStyle Hidden
  Start-Sleep -Seconds 4
  if (-not ((Test-Path $srvOut) -and (Select-String -Path $srvOut -Pattern 'Serving on UDP port' -Quiet))) { Write-Output "FAIL: the server did not start: $serverExe"; exit 1 }
  $env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache-client'
  $c = & $exe --no-audio --join "127.0.0.1:$udp" --world-from-server --steps 400 2>&1 | Out-String
  Check 'connected: the client (no copy of the world) was told the address, fetched from there, and joined' (($c -match "the server runs the world at $([regex]::Escape($base))/split/first.world") -and ($c -match 'answered over') -and ($c -match 'sim: joined as person 1') -and ($c -match 'check join: .*: ok'))
  Check 'connected: the client opened no file on its disk (no --world was given)' (-not ($c -match 'cannot be read'))
}
finally {
  Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
  if ($srvPegasus) { Stop-Process -Id $srvPegasus.Id -Force -ErrorAction SilentlyContinue }
}
if ($failed -eq 0) { Write-Output 'all passed'; exit 0 } else { Write-Output "$failed FAILED"; exit 1 }

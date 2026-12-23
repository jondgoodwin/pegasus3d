# A server that reads its world from a folder (W160), end to end on loopback. Run from anywhere:  pwsh tools\folder-test.ps1 [-Url ADDRESS]
# The folder is pegasus\tools\fixtures; clients fetch the world from -Url (default: the folder itself, served on loopback), over https:
# 1. the folder-served server: a client with no copy of the world (--world-from-server) is told the address, fetches from there,
#    and joins; its checks pass and `check part hashes` reports 0 differences;
# 2. a file of the folder changes (a copy of the folder is used for this): a NEW instance starts from it on the next port, the running
#    instance 0 keeps its definition (a client with the old definition still joins it and its checks pass);
# 3. a client with the old definition (from the address, which the copy no longer matches) is refused by the new instance, with the
#    reason said on the server's side and on the client's.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Url = '')   # left out: this tree's own first.ddd over loopback https; give Jon's server (https://ddd.jondgoodwin.com/pegasus/tools/fixtures/first.ddd) to test the published copy
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasusserver.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$worlds = (Resolve-Path (Join-Path $here 'fixtures')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }
$name = if ($Url) { Split-Path -Leaf $Url } else { 'first.ddd' }
$tmp = Join-Path $env:TEMP "w160-folder-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$failed = 0
$ran = 0
function Check($what, $ok) { $script:ran++; if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; Start-Sleep -Milliseconds 150 }
  $false
}
$procs = @()
try {
  if (-not $Url) {
    # no -Url: the folder's own first.ddd, served over https on loopback, so the test checks this tree's worlds and not a published copy
    $certs = Join-Path $tmp 'certs'
    $null = & (Join-Path $here 'selfsigned.ps1') $certs
    $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
    $fout = Join-Path $tmp 'f.out'
    $file = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $worlds, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
      -RedirectStandardOutput $fout -RedirectStandardError (Join-Path $tmp 'f.err') -PassThru -WindowStyle Hidden
    $procs += $file
    $fport = 0
    for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $file.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $fout) -and ((Get-Content $fout -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
    if ($fport -eq 0) { Write-Output 'FAIL: the file server did not start'; exit 3 }
    $Url = "https://127.0.0.1:$fport/first.ddd"
    $name = Split-Path -Leaf $Url
  }
  # 1
  $port1 = 0                                         # the system chooses (a port picked at random can be another run's), read from the log
  $s1 = Start-Process $srvExe -ArgumentList @('--port', "$port1", '--world-dir', $worlds, '--world-url', $Url, '--loopback', '--dev-names', '--until-empty', '--steps', '1800') `
    -RedirectStandardOutput "$tmp\s1.out" -RedirectStandardError "$tmp\s1.err" -PassThru -WindowStyle Hidden
  $procs += $s1
  Check 'folder server: serving' (Wait-Text "$tmp\s1.out" 'Serving on UDP port \d+' 30)   # (the whole line: the log is read while it is written)
  if (-not (Select-String -Path "$tmp\s1.out" -Pattern 'Serving on UDP port \d+' -Quiet)) { Write-Output "FAIL: the server did not start: $srvExe"; exit 1 }
  $port1 = [int](Select-String -Path "$tmp\s1.out" -Pattern 'Serving on UDP port (\d+)' | Select-Object -First 1).Matches[0].Groups[1].Value
  $c =& $exe --join "127.0.0.1:$port1" --world-from-server --steps 400 2>&1 | Out-String
  Check 'folder server: the client was told the address, fetched from there, and joined' (($c -match [regex]::Escape("the server runs the world at $Url")) -and ($c -match 'answered over') -and ($c -match 'sim: joined as person 1'))
  Check 'folder server: client checks pass, 0 part-hash differences' (($c -match 'check join: .*: ok') -and ($c -match 'check part hashes: .*0 (differ|different)' -or $c -match 'check part hashes[^\r\n]*: ok'))
  if ($c -notmatch 'sim: joined as person 1') {
    Write-Output '   --- client output (not joined) ---'; ($c -split "`n") | Where-Object { $_ -notmatch '^step ' } | Select-Object -Last 25 | ForEach-Object { Write-Output "   $_" }
    Write-Output '   --- server output ---'; Get-Content "$tmp\s1.out" | Where-Object { $_ -notmatch '^step ' } | Select-Object -Last 15 | ForEach-Object { Write-Output "   $_" }
  }
  if ($c -notmatch 'check part hashes') { Write-Output '   (no "check part hashes" line in the client output)' }
  else { ($c -split "`n") | Where-Object { $_ -match 'check part hashes|check join' } | ForEach-Object { Write-Output "   $_" } }
  $null = $s1.WaitForExit(60000)

  # 2 and 3: a copy of the folder whose world gains a part while the server runs
  $copy = Join-Path $tmp 'worlds'
  Copy-Item -Recurse $worlds $copy
  $port2 = 0
  $s2 = Start-Process $srvExe -ArgumentList @('--port', "$port2", '--world-dir', $copy, '--world-url', $Url, '--loopback', '--dev-names') `
    -RedirectStandardOutput "$tmp\s2.out" -RedirectStandardError "$tmp\s2.err" -PassThru -WindowStyle Hidden
  $procs += $s2
  $up2 = Wait-Text "$tmp\s2.out" 'Serving on UDP port \d+' 30
  Check 'changing folder: instance 0 serving' $up2
  if (-not $up2) {
    Write-Output "   --- server 2 output (exited: $($s2.HasExited)) ---"; Get-Content "$tmp\s2.out" | Select-Object -Last 12 | ForEach-Object { Write-Output "   $_" }
    Write-Output '   --- server 2 errors ---'; Get-Content "$tmp\s2.err" | Select-Object -Last 8 | ForEach-Object { Write-Output "   $_" }
  }
  $port2 = [int](Select-String -Path "$tmp\s2.out" -Pattern 'Serving on UDP port (\d+)' | Select-Object -First 1).Matches[0].Groups[1].Value
  $before = (Select-String -Path "$tmp\s2.out" -Pattern 'sim: world .*, (\d+) parts' | Select-Object -First 1)
  $p = Join-Path $copy $name; $w = (Get-Content $p -Raw).TrimEnd(); Set-Content -Path $p -Value ($w.Substring(0, $w.Length - 1) + "  light extraLamp: pointLight(reach: 4 m, color: color(1, 0.8, 0.5), intensity: 100 candela, source: 0.03 m), at: (0, 1, 0);`n}`n") -NoNewline   # (a light, put before the world's closing brace)
  Check 'changing folder: a new instance starts from the changed file' (Wait-Text "$tmp\s2.out" 'instance 1 starts from it' 20)
  # instance 1 is up when its own world line and its own "Serving" line are in the log (a machine under load takes its time)
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and (@(Select-String -Path "$tmp\s2.out" -Pattern 'sim: world .*, \d+ parts').Count -lt 2 -or @(Select-String -Path "$tmp\s2.out" -Pattern 'Serving on UDP port \d+').Count -lt 2)) { Start-Sleep -Milliseconds 200 }
  $worldLines = @(Select-String -Path "$tmp\s2.out" -Pattern 'sim: world .*, (\d+) parts')
  $n0 = if ($worldLines.Count -ge 1) { [int]$worldLines[0].Matches[0].Groups[1].Value } else { -1 }
  $n1 = if ($worldLines.Count -ge 2) { [int]$worldLines[1].Matches[0].Groups[1].Value } else { -1 }
  Check "changing folder: the new instance has the new part ($n0 parts in instance 0, $n1 in instance 1)" ($n0 -gt 0 -and $n1 -eq $n0 + 1)
  $servings = @(Select-String -Path "$tmp\s2.out" -Pattern 'Serving on UDP port (\d+)')
  $p1 = if ($servings.Count -ge 2) { [int]$servings[1].Matches[0].Groups[1].Value } else { 0 }
  Check "changing folder: instance 1 listens on its own port ($p1)" ($p1 -gt 0 -and $p1 -ne $port2)
  # the running instance keeps its definition: a client with the old definition joins it and its checks pass
  $c0 = & $exe --join "127.0.0.1:$port2" --world-from-server --steps 300 2>&1 | Out-String
  Check 'changing folder: the running instance 0 is unchanged (a client with the old definition joins it, checks pass)' (($c0 -match 'sim: joined as person 1') -and ($c0 -match 'check join: .*: ok'))
  # 3: the old definition meets the new instance: refused with the reason on both sides
  $c1 = & $exe --join "127.0.0.1:$p1" --world-from-server --steps 300 2>&1 | Out-String
  Check 'different definition: the client is not joined and says why' (($c1 -notmatch 'sim: joined as') -and ($c1 -match "description differs"))
  Start-Sleep -Milliseconds 500
  Check 'different definition: the server says why' (Select-String -Path "$tmp\s2.out" -Pattern "world differs from this server's" -Quiet)
  ($c1 -split "`n") | Where-Object { $_ -match 'differs|REFUSED' } | Select-Object -First 2 | ForEach-Object { Write-Output "   client: $_" }
  Select-String -Path "$tmp\s2.out" -Pattern "differs" | Select-Object -First 2 | ForEach-Object { Write-Output "   server: $($_.Line)" }
}
catch { Write-Output "FAIL: the test stopped early: $_"; $failed++ }
finally {
  foreach ($p in $procs) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($ran -lt 10) { Write-Output "FAIL: only $ran of 10 checks ran"; $failed++ }
if ($failed -eq 0) { Write-Output 'all passed'; exit 0 } else { Write-Output "$failed FAILED"; exit 1 }

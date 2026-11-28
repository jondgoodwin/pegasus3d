# A server that reads its world from a folder (W160), end to end on loopback. Run from anywhere:  pwsh tools\folder-test.ps1 [-Url ADDRESS]
# The folder is pegasus\worlds; clients fetch the world from -Url (default Jon's server), over https:
# 1. the folder-served server: a client with no copy of the world (--world-from-server) is told the address, fetches from there,
#    and joins; its checks pass and `check part hashes` reports 0 differences;
# 2. a file of the folder changes (a copy of the folder is used for this): a NEW instance starts from it on the next port, the running
#    instance 0 keeps its definition (a client with the old definition still joins it and its checks pass);
# 3. a client with the old definition (from the address, which the copy no longer matches) is refused by the new instance, with the
#    reason said on the server's side and on the client's.
# Prints PASS or FAIL for each; stops what it started; exit 0 only if all passed.
param([string]$Url = 'https://ddd.jondgoodwin.com/pegasus/worlds/first.ddd')
$here = Split-Path -Parent $PSCommandPath
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
$worlds = (Resolve-Path (Join-Path $here '..\worlds')).Path
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }
$name = Split-Path -Leaf $Url
$tmp = Join-Path $env:TEMP "w160-folder-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$failed = 0
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Wait-Text($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }; Start-Sleep -Milliseconds 150 }
  $false
}
$procs = @()
try {
  # 1
  $port1 = Get-Random -Minimum 47300 -Maximum 47800
  $s1 = Start-Process $srvExe -ArgumentList @('--port', "$port1", '--world-dir', $worlds, '--world-url', $Url, '--loopback', '--until-empty', '--steps', '1800') `
    -RedirectStandardOutput "$tmp\s1.out" -RedirectStandardError "$tmp\s1.err" -PassThru -WindowStyle Hidden
  $procs += $s1
  Check 'folder server: serving' (Wait-Text "$tmp\s1.out" 'Serving on UDP port' 30)
  $c = & $exe --join "127.0.0.1:$port1" --world-from-server --steps 400 2>&1 | Out-String
  Check 'folder server: the client was told the address, fetched from there, and joined' (($c -match [regex]::Escape("the server runs the world at $Url")) -and ($c -match 'answered over') -and ($c -match 'sim: joined as person 1'))
  Check 'folder server: client checks pass, 0 part-hash differences' (($c -match 'check join: .*: ok') -and ($c -match 'check part hashes: .*0 (differ|different)' -or $c -match 'check part hashes[^\r\n]*: ok'))
  if ($c -notmatch 'check part hashes') { Write-Output '   (no "check part hashes" line in the client output)' }
  else { ($c -split "`n") | Where-Object { $_ -match 'check part hashes|check join' } | ForEach-Object { Write-Output "   $_" } }
  $null = $s1.WaitForExit(60000)

  # 2 and 3: a copy of the folder whose world gains a part while the server runs
  $copy = Join-Path $tmp 'worlds'
  Copy-Item -Recurse $worlds $copy
  $port2 = Get-Random -Minimum 47800 -Maximum 48300
  $s2 = Start-Process $srvExe -ArgumentList @('--port', "$port2", '--world-dir', $copy, '--world-url', $Url, '--loopback') `
    -RedirectStandardOutput "$tmp\s2.out" -RedirectStandardError "$tmp\s2.err" -PassThru -WindowStyle Hidden
  $procs += $s2
  Check 'changing folder: instance 0 serving' (Wait-Text "$tmp\s2.out" 'Serving on UDP port' 30)
  $before = (Select-String -Path "$tmp\s2.out" -Pattern 'sim: world .*, (\d+) parts' | Select-Object -First 1)
  Add-Content -Path (Join-Path $copy $name) -Value "  part extraLamp: pointLight(reach: 4 m, color: color(1, 0.8, 0.5), intensity: 100 candela, source: 0.03 m), at: (0, 1, 0)"
  Check 'changing folder: a new instance starts from the changed file' (Wait-Text "$tmp\s2.out" 'instance 1 starts from it' 20)
  $second = Wait-Text "$tmp\s2.out" "sim: world .*, \d+ parts" 20
  Start-Sleep -Seconds 4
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
finally {
  foreach ($p in $procs) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed -eq 0) { Write-Output 'all passed'; exit 0 } else { Write-Output "$failed FAILED"; exit 1 }

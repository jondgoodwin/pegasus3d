# Covers: pegasus/worlds/room.ddd, pegasuscore/src/worldedit.cone, pegasuscore/src/simhold.cone, pegasuscore/src/simactor.cone, pegasus/src/xrhands.cone, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# W443: picking a part up and moving it writes the world's file. Run from anywhere:  pwsh -NoProfile -File pegasus\tools\pickmove-test.ps1
# 1. headset (PEGASUS_XR_SIM, xrsim.cone): the right grip down on a part under the beam takes it, the beam carries it, grip up writes the
#    file (the diff is one line); the left Y undoes it (the file is byte for byte as it was);
# 2. refusals say why (the log line "sim: edit: refused:", which is also the toast text Player draws): a part whose `at:` is worked out,
#    and a world fetched over https (a loopback server with a self-signed certificate, as https-test.ps1 has).
# Stops what it starts; exit 0 only if every check passed.
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$pg = Split-Path -Parent $here
$exe = Join-Path $pg 'build\release\pegasus.exe'
$worlds = Join-Path $pg 'worlds'
$tmp = Join-Path $env:TEMP "pickmove-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "PASS $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Count($text, $pat) { @($text -split "`n" | Where-Object { $_ -match $pat }).Count }
Push-Location $pg
$server = $null
try {
  # 1: the headset
  $copy = Join-Path $tmp 'room.ddd'
  Copy-Item (Join-Path $worlds 'room.ddd') $copy
  $before = [IO.File]::ReadAllBytes($copy)
  $sc = Join-Path $tmp 'grip.txt'
  # (the headset's grip drags only in Build, so the script turns building on first)
  $build = @('wait 3000', 'menu', 'wait 800', 'aim menu You', 'pull', 'wait 800', 'aim menu Build this world', 'pull', 'wait 800', 'expect closed')
  Set-Content $sc ($build + @('aim at -240 50 -160', 'grip down', 'aim at -190 50 -150', 'wait 500', 'aim at -170 50 -140', 'wait 500', 'grip up', 'wait 800', 'say moved', 'button y', 'wait 800', 'say undone'))
  $env:PEGASUS_XR_SIM = $sc
  $log = (& $exe --no-audio --world $copy 2>&1 | Out-String)
  Remove-Item Env:PEGASUS_XR_SIM
  Check 'headset: grip up wrote one move ("sim: edit: ... and written")' ((Count $log 'sim: edit: .* moved to .* and written') -eq 1)
  Check 'headset: the left Y said the move is undone' ((Count $log 'the last move is undone') -eq 1)
  Check 'headset: the file is byte for byte as it was after the undo' ([Linq.Enumerable]::SequenceEqual($before, [IO.File]::ReadAllBytes($copy)))
  Check 'headset: the script ran to its end' ((Count $log 'xrsim: done') -ge 1 -and (Count $log 'xrsim: FAIL') -eq 0)
  if (-not ((Count $log 'xrsim: done') -ge 1)) { $log -split "`n" | Select-String 'xrsim|sim: edit' | Select-Object -Last 12 | ForEach-Object { Write-Host "     $_" } }
  # the same run again, stopped before the undo: the file differs from the original in exactly one line
  Set-Content $sc ($build + @('aim at -240 50 -160', 'grip down', 'aim at -190 50 -150', 'wait 500', 'aim at -170 50 -140', 'wait 500', 'grip up', 'wait 800'))
  $env:PEGASUS_XR_SIM = $sc
  $null = (& $exe --no-audio --world $copy 2>&1 | Out-String)
  Remove-Item Env:PEGASUS_XR_SIM
  $a = [IO.File]::ReadAllLines((Join-Path $worlds 'room.ddd')); $b = [IO.File]::ReadAllLines($copy)
  $diff = @(0..([Math]::Min($a.Length, $b.Length) - 1) | Where-Object { $a[$_] -ne $b[$_] })
  Check 'headset: without the undo the file differs from the original in exactly one line (same line count)' ($a.Length -eq $b.Length -and $diff.Count -eq 1)
  if ($diff.Count -eq 1) { Write-Host "     line $($diff[0] + 1): $($a[$diff[0]].Trim())  ->  $($b[$diff[0]].Trim())" }

  # 2a: an `at:` that is worked out
  Copy-Item (Join-Path $worlds 'room.ddd') $copy -Force
  $log = (& $exe --no-audio --world $copy --steps 200 --drag-part '100,crateCalc,50,0' 2>&1 | Out-String)
  Check 'refusal: a calculated `at:` gives the refusal text in the log' ((Count $log 'sim: edit: refused: ') -ge 1)
  if ((Count $log 'sim: edit: refused: ') -ge 1) { Write-Host ("     " + (($log -split "`n" | Where-Object { $_ -match 'sim: edit: refused' } | Select-Object -First 1).Trim())) }
  Check 'refusal: the file is untouched' ([Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes((Join-Path $worlds 'room.ddd')), [IO.File]::ReadAllBytes($copy)))

  # 2b: an https world
  $certs = Join-Path $tmp 'certs'
  $null = & (Join-Path $here 'selfsigned.ps1') $certs
  $out = Join-Path $tmp 's.out'
  $server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), (Resolve-Path $worlds).Path, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
    -RedirectStandardOutput $out -RedirectStandardError (Join-Path $tmp 's.err') -PassThru -WindowStyle Hidden
  $port = 0
  for ($i = 0; $i -lt 50 -and $port -eq 0; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $out) -and ((Get-Content $out -Raw) -match 'on (\d+)')) { $port = [int]$Matches[1] } }
  if ($port -eq 0) { Check 'https: the file server started' $false } else {
    $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
    $log = (& $exe --no-audio --world "https://127.0.0.1:$port/room.ddd" --steps 200 --drag-part '100,shelf19,50,0' 2>&1 | Out-String)
    Remove-Item Env:PEGASUS_TEST_TRUST_CA
    Check 'refusal: an https world says it is not a file on this disk' ((Count $log 'sim: edit: refused: this world is not a file on this disk') -ge 1)
  }
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
  Pop-Location
}
if ($fail -eq 0) { Write-Host 'pickmove-test: all passed'; exit 0 } else { Write-Host "pickmove-test: $fail FAILED"; exit 1 }

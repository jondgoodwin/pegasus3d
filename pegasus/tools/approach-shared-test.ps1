# Covers: pegasuscore/src/simactor.cone, pegasus/tools/fixtures/guide2-examples.ddd
# `approach` on a visitor's own machine (W660): a server and one joined visitor on Guide 2's examples. The visitor's
# scripted walk passes the lantern, whose tint reads `by: me`, so the visitor's client Sim works it out on its own step
# clock: it must brighten to 1.4 and dim back to 1, and the server must make no tint of it. Headless. Build first
# (pegasus\build.ps1 and pegasusserver\build.ps1).
#   pwsh tools\approach-shared-test.ps1
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }

$world = [IO.Path]::GetFullPath((Join-Path $here 'fixtures\guide2-examples.ddd'))
$tmp = Join-Path $env:TEMP "approach-shared-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Start-P($exeFile, $tag, $argv) {
  $so = Join-Path $tmp "$tag.out"
  $p = Start-Process $exeFile -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "$tag.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}

try {
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-P $srvExe 'server' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.proc.HasExited -and -not ((Test-Path $server.out) -and (Select-String -Path $server.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  $client = Start-P $exe 'client' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '300', '--no-audio')
  Check 'the visitor ran its 300 steps and ended' ($client.proc.WaitForExit(120000) -and $client.proc.ExitCode -eq 0)
  $tints = @(Select-String -Path $client.out -Pattern 'sim: tint: step (\d+), lantern tint set to (\S+)' | ForEach-Object { [double]$_.Matches[0].Groups[2].Value })
  $top = ($tints | Measure-Object -Maximum).Maximum
  Write-Output "visitor: $($tints.Count) tint lines, the highest $top, the last $($tints[-1])"
  Check 'the lantern glides up to 1.4 on the visitor''s machine' ($top -eq 1.4 -and @($tints | Where-Object { $_ -gt 1.05 -and $_ -lt 1.35 }).Count -gt 3)
  Check 'and back down to 1 as they leave' ($tints.Count -gt 0 -and $tints[-1] -eq 1)
  Check 'the server makes no tint of it' (-not (Select-String -Path $server.out -Pattern 'sim: tint:' -Quiet))
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
if ($failed) { Write-Output "approach-shared-test: FAIL ($failed)"; exit 1 }
Write-Output 'approach-shared-test: PASS'
exit 0

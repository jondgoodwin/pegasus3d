# Covers: pegasuscore/src/worldimage.cone, pegasuscore/src/simrules.cone, pegasuscore/src/simactor.cone, pegasus/tools/fixtures/sound.ddd
# Sound 1: `sound` lines (fixtures\sound.ddd). One run of the scripted walk on one machine, then a server: a visitor who stands,
# one who walks into the porch and puts the burner out, and one who joins after. It judges by the log: a sound whose loudness a
# formula gives says each change. The test makes its own WAV files, beside a copy of the world. Headless. Build first
# (pegasus\build.ps1 and pegasusserver\build.ps1).
#   pwsh tools\sound-test.ps1 [-Keep]      (-Keep leaves the world, its WAV files and the logs, and says where)
param([switch]$Keep)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
foreach ($e in $exe, $srvExe) { if (-not (Test-Path -LiteralPath $e -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($e)) (build it)"; exit 1 } }

$tmp = Join-Path $env:TEMP "sound-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
$world = Join-Path $tmp 'sound.ddd'
Copy-Item -LiteralPath (Join-Path $here 'fixtures\sound.ddd') -Destination $world

# A mono 16-bit WAV of `seconds` of a tone at `hz`
function New-Wav($path, $hz, $seconds) {
  $rate = 22050
  $n = [int]($rate * $seconds)
  $m = New-Object IO.MemoryStream
  $w = New-Object IO.BinaryWriter $m
  $w.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $w.Write([int](36 + 2 * $n)); $w.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
  $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]$rate); $w.Write([int](2 * $rate)); $w.Write([int16]2); $w.Write([int16]16)
  $w.Write([Text.Encoding]::ASCII.GetBytes('data')); $w.Write([int](2 * $n))
  for ($i = 0; $i -lt $n; $i++) { $w.Write([int16](8000 * [Math]::Sin(2 * [Math]::PI * $hz * $i / $rate))) }
  $w.Flush()
  [IO.File]::WriteAllBytes($path, $m.ToArray())
}
New-Wav (Join-Path $tmp 'burner.wav') 220 1
New-Wav (Join-Path $tmp 'wind.wav') 440 1

$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Start-P($exeFile, $tag, $argv) {
  $so = Join-Path $tmp "$tag.out"
  $p = Start-Process $exeFile -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "$tag.err") -PassThru -WindowStyle Hidden
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
# The values one sound's loudness (or one lamp's strength) was set to, in order, as one machine's output says them
function Get-Said($out, $what, $name) {
  @(Select-String -Path $out -Pattern "sim: $($what): step \d+, soundTest\.$([regex]::Escape($name)) at (\S+)" |
    ForEach-Object { [Math]::Round([double]$_.Matches[0].Groups[1].Value, 3) })
}
function Test-Said($out, $what, $name, [double[]]$want) {
  $got = Get-Said $out $what $name
  Check "$name goes $($want -join ', ') (it went $($got -join ', '))" (($got -join ',') -eq ($want -join ','))
}
function Start-Server($tag, $port) {
  $s = Start-P $srvExe $tag @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $s.proc.HasExited -and -not ((Test-Path $s.out) -and (Select-String -Path $s.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  $s
}

try {
  # one machine, the whole walk: into the porch and out of it again
  $run = Start-P $exe 'walk' @('--world', "`"$world`"", '--steps', '300', '--no-audio')
  if (-not $run.proc.WaitForExit(120000)) { Stop-Process -Id $run.proc.Id -Force }
  Check 'the walk ran and ended' ($run.proc.ExitCode -eq 0)
  Check 'the world has no problems, and nothing is left out' ([bool](Select-String -Path $run.out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  Test-Said $run.out 'sound' 'post.roar' @(0)                # the rule puts the burner out: from 1 to 0, and it stays out
  Test-Said $run.out 'sound' 'near' @(0.25, 1, 0.25)         # follows who is in the porch
  Test-Said $run.out 'sound' 'loud' @(0.5, 4, 0.5)           # 7 is held to 4
  Test-Said $run.out 'sound' 'shade.tinted' @(0.8, 1, 0.8)   # a tint of 0.5 above leaves a sound alone
  Test-Said $run.out 'sound' 'shade.still' @()
  Test-Said $run.out 'lamp' 'shade.lamp' @(20, 40, 20)       # ... and still dims a lamp

  # a server: one visitor stands at the arrival, one walks into the porch, and one joins when the burner is out
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-Server 'server' $port
  $stand = Start-P $exe 'stand' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '900', '--stand', '--no-audio')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $stand.proc.HasExited -and -not ((Test-Path $stand.out) -and (Select-String -Path $stand.out -Pattern 'sim: sound:' -Quiet))) { Start-Sleep -Milliseconds 150 }
  $walk = Start-P $exe 'walker' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '300', '--no-audio')
  Check 'the walking visitor ran its 300 steps and ended' ($walk.proc.WaitForExit(120000) -and $walk.proc.ExitCode -eq 0)
  $late = Start-P $exe 'late' @('--join', "127.0.0.1:$port", '--world', "`"$world`"", '--steps', '200', '--stand', '--no-audio')
  Check 'the late visitor ran and ended' ($late.proc.WaitForExit(120000) -and $late.proc.ExitCode -eq 0)
  Check 'the standing visitor ran its 900 steps and ended' ($stand.proc.WaitForExit(120000) -and $stand.proc.ExitCode -eq 0)
  $s = Get-Said $stand.out 'sound' 'post.roar'
  Check "the visitor who stands hears the burner go out (it went $($s -join ', '))" ($s.Count -ge 1 -and $s[-1] -eq 0)
  $l = Get-Said $late.out 'sound' 'post.roar'
  Check "one who joins late hears it out (it went $($l -join ', '))" ($l.Count -ge 1 -and $l[-1] -eq 0 -and -not @($l | Where-Object { $_ -ne 0 }).Count)
  $t = Get-Said $stand.out 'sound' 'shade.tinted'
  Check "the server's tint leaves the sound alone ($($t -join ', '))" ($t.Count -ge 1 -and -not @($t | Where-Object { $_ -ne 0.8 -and $_ -ne 1 }).Count)
  Check 'the server fetches no WAV' (-not (Select-String -Path $server.out -Pattern 'loader: sound|\.wav' -Quiet))
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($Keep) { Write-Output "kept: $tmp" } else { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}
if ($failed) { Write-Output "sound-test: $failed FAILED"; exit 1 }
Write-Output 'sound-test: all passed'

# Covers: pegasus/src/audiocore.cone, pegasus/src/audioactor.cone, pegasus/src/zonesinks.cone, pegasus/src/playeractor.cone, pegasus/src/renderactor.cone, pegasuscore/src/loaderactor.cone, pegasuscore/src/messages.cone, pegasus/tools/fixtures/sounddoora.ddd, pegasus/tools/fixtures/sounddoorb.ddd
# Sound follows the picture (W738): two worlds joined by portals, each with its own recording. The log names the first world's sound
# before a crossing and the second's after it, and never the second's while it is only prepared; a jump dims the mix and brings it
# back with the picture; twenty crossings end with no more sounds in the mixer than after the second; a recording that fails, is
# mended and is read again is heard. The test makes its own WAV files, beside a copy of the worlds. Headless, nothing on the
# speakers. Build first (pegasus\build.ps1).
#   pwsh tools\sound-portal-test.ps1 [-Mutant sound-any-world] [-Keep]      (with a mutant the test must FAIL)
param([string]$Mutant = '', [switch]$Keep)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($exe)) (build it)"; exit 1 }
$exe = (Resolve-Path $exe).Path

$tmp = Join-Path $env:TEMP "sound-portal-test-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'cache'
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'browser.ddd'
foreach ($w in 'sounddoora.ddd', 'sounddoorb.ddd') { Copy-Item -LiteralPath (Join-Path $here "fixtures\$w") -Destination (Join-Path $tmp $w) }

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
New-Wav (Join-Path $tmp 'sounddoora.wav') 220 1
New-Wav (Join-Path $tmp 'sounddoorb.wav') 440 1

# The loudness of each 50 ms of the left ear of a stereo WAV (16-bit or float)
function Get-Windows($path) {
  $b = [IO.File]::ReadAllBytes($path)
  $pos = 12; $bits = 16; $rate = 48000
  while ($pos + 8 -le $b.Length) {
    $id = [Text.Encoding]::ASCII.GetString($b, $pos, 4)
    $size = [BitConverter]::ToInt32($b, $pos + 4)
    if ($id -eq 'fmt ') { $rate = [BitConverter]::ToInt32($b, $pos + 12); $bits = [BitConverter]::ToInt16($b, $pos + 22) }
    if ($id -eq 'data') { break }
    $pos += 8 + $size + ($size % 2)
  }
  $wide = [int]($bits / 8)
  $frames = [int]($rate / 20)
  for ($s = $pos + 8; $s + 2 * $wide * $frames -le $b.Length; $s += 2 * $wide * $frames) {
    $sum = 0.0
    for ($i = 0; $i -lt $frames; $i += 4) {
      $at = $s + 2 * $wide * $i
      $v = if ($bits -eq 32) { [BitConverter]::ToSingle($b, $at) } else { [BitConverter]::ToInt16($b, $at) / 32768.0 }
      $sum += $v * $v
    }
    [Math]::Sqrt($sum / ($frames / 4))
  }
}

$failed = 0
$procs = @()
function Check($what, $ok) { if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
function Start-P($tag, $argv) {
  $so = Join-Path $tmp "$tag.out"
  if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant }
  $p = Start-Process $exe -ArgumentList $argv -RedirectStandardOutput $so -RedirectStandardError (Join-Path $tmp "$tag.err") -PassThru -WindowStyle Hidden
  Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $script:procs += $p
  [pscustomobject]@{ proc = $p; out = $so }
}
function Get-Log($run) { if (Test-Path $run.out) { @(Get-Content $run.out) } else { @() } }
# The first line of `log` that matches, counted from 0 (-1: none)
function Find-Line($log, $pattern) { for ($i = 0; $i -lt $log.Count; $i++) { if ($log[$i] -match $pattern) { return $i } }; -1 }
# Waits until `run` has printed `count` lines that match, or ends, or `seconds` pass
function Wait-Lines($run, $pattern, $count, $seconds) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) {
    if (@(Get-Log $run | Where-Object { $_ -match $pattern }).Count -ge $count) { return $true }
    if ($run.proc.HasExited) { break }
    Start-Sleep -Milliseconds 200
  }
  @(Get-Log $run | Where-Object { $_ -match $pattern }).Count -ge $count
}
# The number the Loader gave the recording `name`
function Get-Sound($log, $name) { $m = @($log | Select-String "loader: sound $([regex]::Escape($name)) is sound (\d+)"); if ($m.Count) { $m[0].Matches[0].Groups[1].Value } else { 'none' } }
$a = "`"$(Join-Path $tmp 'sounddoora.ddd')`""

try {
  # one crossing, the far world prepared well before it
  $run = Start-P 'cross' @('--world', $a, '--steps', '100000', '--cross-at', '240', '--no-watch')
  Check 'the crossing ran and ended' ($run.proc.WaitForExit(120000) -and $run.proc.ExitCode -eq 0)
  $log = Get-Log $run
  $first = Get-Sound $log 'sounddoora.wav'; $second = Get-Sound $log 'sounddoorb.wav'
  $crossed = Find-Line $log 'player: crossing to sounddoorb'
  $loaded = Find-Line $log 'loader: sound sounddoorb\.wav is sound'
  $heardFirst = Find-Line $log "audio: zone 0 hears sound $first$"
  $heardSecond = Find-Line $log "audio: zone \d+ hears sound $second$"
  Check "the first world's sound is heard before the crossing (line $heardFirst, the crossing at $crossed)" ($heardFirst -ge 0 -and $crossed -gt $heardFirst)
  Check "the second's recording is in the mixer while it is only prepared (line $loaded)" ($loaded -ge 0 -and $loaded -lt $crossed)
  Check "the second's is heard after the crossing and not before (line $heardSecond)" ($crossed -ge 0 -and $heardSecond -gt $crossed -and $log[$heardSecond] -match 'audio: zone 1 ')
  Check "the first's is not heard again after the crossing" (-not @($log | Select-Object -Skip ([Math]::Max($crossed, 0)) | Where-Object { $_ -match "hears sound $first$" }).Count)

  # a jump: the mix dims with the picture and comes back
  $env:PEGASUS_JUMP = ',,far'
  $env:PEGASUS_JUMP_FADE_MS = '1000'
  $wav = Join-Path $tmp 'jump.wav'
  $env:PEGASUS_AUDIO_WAV = $wav
  $run = Start-P 'jump' @('--world', $a, '--steps', '480', '--no-proximity', '--no-watch')
  Check 'the jump ran and ended' ($run.proc.WaitForExit(120000) -and $run.proc.ExitCode -eq 0)
  Remove-Item Env:PEGASUS_JUMP, Env:PEGASUS_JUMP_FADE_MS, Env:PEGASUS_AUDIO_WAV
  $log = Get-Log $run
  $m = @($log | Select-String 'audio: the mix fell to (\S+) with the picture and is back')
  $fell = if ($m.Count) { [double]$m[0].Matches[0].Groups[1].Value } else { 1.0 }
  Check "the jump was made, and the mix fell to $fell with the picture and came back" ([bool]($log -match 'player: jumped') -and $fell -lt 0.05)
  $rms = @(if (Test-Path $wav) { Get-Windows $wav })
  $loud = ($rms | Measure-Object -Maximum).Maximum
  $quiet = @(for ($i = 0; $i -lt $rms.Count; $i++) { if ($rms[$i] -lt 0.05 * $loud) { $i } })
  $middle = @($quiet | Where-Object { $i = $_; @($rms[0..$i] | Where-Object { $_ -gt 0.7 * $loud }).Count -and @($rms[$i..($rms.Count - 1)] | Where-Object { $_ -gt 0.7 * $loud }).Count })
  Check ("the mix written to a file is loud, then silent, then loud again (loudest {0:N4}, {1} silent windows between)" -f $loud, $middle.Count) ($loud -gt 0.01 -and $middle.Count -ge 1)

  # twenty crossings back and forth
  $run = Start-P 'twenty' @('--world', $a, '--steps', '100000', '--cross-at', '60', '--cross-back-at', '30', '--no-watch')
  $got = Wait-Lines $run 'audio: the sound turns to zone ' 21 300
  Start-Sleep -Seconds 1
  if (-not $run.proc.HasExited) { Stop-Process -Id $run.proc.Id -Force -ErrorAction SilentlyContinue; [void]$run.proc.WaitForExit(10000) }
  $log = Get-Log $run
  $turns = @($log | Select-String 'audio: the sound turns to zone (\d+);').Count
  Check "the sound turned to a new world twenty times ($turns turns)" ($got)
  # the sounds in the mixer, as last said before the sound turned to the world after the `n`th crossing
  function Get-Held($log, $n) {
    $held = -1; $turn = 0
    foreach ($line in $log) {
      if ($line -match 'audio: the sound turns to zone') { $turn++; if ($turn -gt $n + 1) { break } }
      if ($line -match '(\d+) (sounds )?in (the mixer|it)$') { $held = [int]$Matches[1] }
    }
    $held
  }
  $after2 = Get-Held $log 2; $after20 = Get-Held $log 20
  Check "after twenty crossings the mixer holds $after20 sounds, after the second $after2" ($after2 -ge 1 -and $after20 -ge 1 -and $after20 -le $after2)
  Check 'sounds left the mixer as worlds were left' ([bool]($log -match 'audio: \d+ sounds left the mixer'))

  # a recording that is missing, then mended, then read again when the world is reloaded
  $late = Join-Path $tmp 'late.ddd'
  $text = Get-Content -LiteralPath (Join-Path $tmp 'sounddoora.ddd') -Raw
  Set-Content -LiteralPath $late -Value ($text -replace 'sound hum:', "sound late: soundFile(`"late.wav`"), heardTo: everywhere;`n  sound hum:")
  $run = Start-P 'mended' @('--world', "`"$late`"", '--steps', '100000', '--no-proximity')
  $told = Wait-Lines $run 'soundFile: late\.wav' 1 60
  New-Wav (Join-Path $tmp 'late.wav') 330 1
  Start-Sleep -Milliseconds 500
  Add-Content -LiteralPath $late -Value '// mended'
  $heard = Wait-Lines $run 'loader: sound late\.wav is sound' 1 60
  $n = Get-Sound (Get-Log $run) 'late.wav'
  $heard = $heard -and (Wait-Lines $run "audio: zone \d+ hears sound $n$" 1 30)
  Check 'the missing recording was told' $told
  Check 'mended and read again, it is heard' $heard
  if (-not $run.proc.HasExited) { [void]$run.proc.WaitForExit(30000) }
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  if ($Keep) { Write-Output "kept: $tmp" } else { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}
if ($failed) { Write-Output "sound-portal-test: $failed FAILED"; exit 1 }
Write-Output 'sound-portal-test: all passed'

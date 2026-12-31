# Covers: pegasus/src/pipelinefile.cone, pegasus/src/renderactor.cone, pegasuscore/src/meshcache.cone
# W733: Pegasus keeps its compiled shaders, end to end. Run from anywhere:  pwsh tools\pipeline-cache-test.ps1
# Its own cache folder. Off screen on the fixture world: a first start writes the file; a second reads it, says so, and does not
# write it; a file cut short still starts and is replaced; a cache folder that can't be made, and a file that can't be replaced,
# still start. Then a window kept off the screen: with no file it shows that Pegasus is starting, with one it does not.
# Prints the time from each program's start to "arrival: opened", and PASS or FAIL; exit 0 only if all passed.
# Also: reading the file counts as using it, and over the cache's size limit an old pipeline file goes and this run's stays.
# PEGASUS_MUTANT=pipelines-unkept (the file is never given to the device), =pipelines-untouched (a read is not a use) and
# =cache-ignore-holds must each fail it.
param([switch]$DriverCacheOff)   # __GL_SHADER_DISK_CACHE=0 for these runs: NVIDIA's own cache does not answer first
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $here '..\build\release\pegasus.exe'
$world = Join-Path $here 'fixtures\first.ddd'
$tmp = Join-Path $env:TEMP "w733-pipelines-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$cache = Join-Path $tmp 'cache'
$env:PEGASUS_MESH_CACHE = $cache
$env:PEGASUS_BROWSER_FILE = Join-Path $tmp 'person.txt'
if ($DriverCacheOff) { $env:__GL_SHADER_DISK_CACHE = '0' }
$failed = 0
$ran = 0
function Check($what, $ok) { $script:ran++; if ($ok) { Write-Output "PASS: $what" } else { Write-Output "FAIL: $what"; $script:failed++ } }
$runs = 0
# One start of Pegasus: what it printed, how it ended, and the time from its start to "arrival: opened" (the same clock)
function Start-Once($what, [switch]$window) {
  $script:runs++
  $out = Join-Path $tmp "run$($script:runs).out"
  $extra = if ($window) { @('--no-audio', '--drive', "`"$drive`"", '--drive-log', "`"$out`"", '--drive-dir', "`"$tmp`"") } else { @('--shot', "`"$(Join-Path $tmp "run$($script:runs).png")`"") }   # (--steps has no GPU)
  $t0 = [Diagnostics.Stopwatch]::GetTimestamp() * (1e9 / [Diagnostics.Stopwatch]::Frequency)
  $p = Start-Process $exe -ArgumentList (@('--world', "`"$world`"") + $extra) -NoNewWindow -PassThru `
    -RedirectStandardOutput $out -RedirectStandardError "$out.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(120000)) { Stop-Process -Id $p.Id -Force; Write-Host "  $what did not end in 120 s" }
  $text = (Get-Content $out -Raw) + (Get-Content "$out.err" -Raw)
  $since = { param($pattern) if ($text -match $pattern) { [math]::Round(([double]$Matches[1] - $t0) / 1e6) } else { -1 } }
  [pscustomobject]@{ text = $text; code = $p.ExitCode; openedMs = (& $since 'arrival: opened at (\d+) ns')
    startingMs = (& $since 'starting shown in the window at (\d+) ns'); line = [regex]::Match($text, 'render: pipeline cache: read[^\r\n]*|render: pipeline cache: off[^\r\n]*').Value }
}
function Say($what, $r) { Write-Host "  $what : start to 'arrival: opened' $($r.openedMs) ms; $($r.line)" }
function Kept { @(Get-ChildItem $cache -Filter 'pipelines-*.bin' -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer }) }
function Fine($r) { $r.code -eq 0 -and $r.openedMs -ge 0 -and $r.text -match 'render: pipeline cache: ' -and $r.text -notmatch 'Vulkan error|VUID' }

$a = Start-Once 'first start'
Say 'without the file' $a
Check 'a first start ends well and reads nothing' ((Fine $a) -and $a.line -match 'read 0 bytes;')
$files = Kept
Check 'a first start writes one file' ($files.Count -eq 1 -and $files[0].Length -gt 0)
if ($files.Count -ne 1) { Write-Output "FAIL: no file to go on with"; Write-Output $a.text; exit 1 }
$file = $files[0].FullName
$size = $files[0].Length
# A write makes a new file in the old one's place (another file ID); a read only sets the file's time, which eviction goes by
function FileId($path) { (fsutil file queryfileid $path) -join '' }
$id = FileId $file
(Get-Item $file).LastWriteTimeUtc = [DateTime]::UtcNow.AddDays(-2)

$b = Start-Once 'second start'
Say 'with the file' $b
Check 'a second start reads the file and says so' ((Fine $b) -and $b.line -match "read $size bytes;")
$again = Get-Item $file
Check 'a second start, adding nothing, does not write it' ((FileId $file) -eq $id -and $again.Length -eq $size)
Check 'reading the file counts as using it: its time is new' ($again.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddHours(-1))

# The cache's size limit: an old driver's file that takes the folder over it goes, and this run's own stays. The other file is
# dated tomorrow, so this run's own is the least recently used and would go first if the Loader did not hold it
$other = Join-Path $cache "pipelines-$('0' * 48).bin"
$big = [IO.File]::Create($other)
$big.SetLength(600MB)
$big.Close()
(Get-Item $other).LastWriteTimeUtc = [DateTime]::UtcNow.AddDays(1)
$h = Start-Once 'a folder over its limit'
Check 'a folder over its limit: an old pipeline file goes' ((Fine $h) -and -not (Test-Path $other))
Check 'and the one in use stays' ((Test-Path $file) -and (FileId $file) -eq $id)
Remove-Item $other -Force -ErrorAction SilentlyContinue
if (-not (Test-Path $file)) { $null = Start-Once 'writing it again' }

$bytes = [IO.File]::ReadAllBytes($file)
[IO.File]::WriteAllBytes($file, $bytes[0..([int]($bytes.Length / 2))])
$c = Start-Once 'cut short'
Say 'cut short' $c
Check 'a file cut short: starts, and does not use it' ((Fine $c) -and $c.line -match 'bytes \(not used\)')
Check 'a file cut short is replaced by a whole one' ((Get-Item $file).Length -gt $bytes.Length / 2 + 1)
$d = Start-Once 'after the cut'
Check 'and the next start uses it' ((Fine $d) -and $d.line -match 'read [1-9]\d* bytes;')

Remove-Item $file -Force
$null = New-Item -ItemType Directory $file      # a folder where the file goes: it can be neither read nor replaced
$e = Start-Once 'a folder in its place'
Check 'a file that cannot be written: starts, and says it could not write' ((Fine $e) -and $e.line -match 'read 0 bytes;' -and $e.text -match 'pipeline cache: could not write')
Remove-Item $file -Recurse -Force

$blocked = Join-Path $tmp 'a-file'
Set-Content $blocked 'not a folder'
$env:PEGASUS_MESH_CACHE = Join-Path $blocked 'cache'
$f = Start-Once 'a cache folder that cannot be made'
Check 'a cache folder that cannot be made: starts' ((Fine $f) -and $f.text -match 'pipeline cache: could not write')

$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'window-cache'
$drive = Join-Path $tmp 'until-drawn.drive'
Set-Content $drive 'wait-log arrival: all parts drawn'     # the window is closed once the world is wholly drawn
$w1 = Start-Once 'a window, no file' -window
Say 'window without the file' $w1
Write-Host "  window without the file : start to 'starting shown in the window' $($w1.startingMs) ms"
Check 'a window with no file shows that Pegasus is starting, before the world is opened' ((Fine $w1) -and $w1.startingMs -ge 0 -and $w1.startingMs -lt $w1.openedMs)
$w2 = Start-Once 'a window with the file' -window
Say 'window with the file' $w2
Check 'a window with the file does not' ((Fine $w2) -and $w2.startingMs -lt 0 -and $w2.line -match 'read [1-9]\d* bytes;')

# Written once the world is wholly drawn, not only at the end: the file is there while Pegasus still runs, and a killed Pegasus
# leaves it whole
$env:PEGASUS_MESH_CACHE = Join-Path $tmp 'killed-cache'
$stay = Join-Path $tmp 'stay.drive'
Set-Content $stay @('wait-log arrival: all parts drawn', 'wait 50000')
$out = Join-Path $tmp 'killed.out'
$p = Start-Process $exe -ArgumentList @('--world', "`"$world`"", '--no-audio', '--drive', "`"$stay`"", '--drive-log', "`"$out`"", '--drive-dir', "`"$tmp`"") `
  -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError "$out.err"
$end = (Get-Date).AddSeconds(40)
$there = $false
while (-not $there -and (Get-Date) -lt $end -and -not $p.HasExited) {
  Start-Sleep -Milliseconds 100
  $there = @(Get-ChildItem $env:PEGASUS_MESH_CACHE -Filter 'pipelines-*.bin' -ErrorAction SilentlyContinue).Count -eq 1
}
$running = -not $p.HasExited
if ($running) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
Check 'the file is written while Pegasus still runs' ($there -and $running)
$k = Start-Once 'after a killed program'
Check 'and after that Pegasus is killed, the next start uses it' ((Fine $k) -and $k.line -match 'read [1-9]\d* bytes;')

Write-Output "$($ran - $failed) of $ran checks passed"
if ($failed -eq 0) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Output "runs kept in $tmp" }
exit $(if ($failed -eq 0 -and $ran -gt 0) { 0 } else { 1 })

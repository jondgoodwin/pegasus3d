# Covers: pegasuscore/src/simactor.cone, pegasuscore/src/simrules.cone, pegasuscore/src/partsync.cone, pegasus/src/renderactor.cone, pegasus/src/glowhandles.cone, conescript/src/expand.cone, conescript/src/understand.cone, pegasus/tools/fixtures/glow.ddd
# W740: a material's glow strength follows a formula. Pictures of fixtures\glow.ddd before and after its rule changes what the
# strengths read, then of a shared world, by a visitor who joins late. Headless. Build first (pegasus\build.ps1 and
# pegasusserver\build.ps1).
#   pwsh tools\glow-formula-test.ps1 [-KeepDir <folder for the pictures>]
param([string]$KeepDir = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
Add-Type -AssemblyName System.Drawing
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
foreach ($e in $exe, $srvExe) { if (-not (Test-Path -LiteralPath $e -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($e)) (build it)"; exit 1 } }

$world = [IO.Path]::GetFullPath((Join-Path $here 'fixtures\glow.ddd'))
$tmp = if ($KeepDir) { $KeepDir } else { Join-Path $env:TEMP "glow-test-$PID" }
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
# The red and green of each box in a picture, by the box's name: the mean of 9 by 9 texels at the middle of its front face
function Get-Picture($tag, $file, $after, $more) {
  $png = Join-Path $tmp "$tag.png"
  $argv = @('--world', "`"$file`"", '--shot', "`"$png`"", '--shot-after', "$after", '--shot-size', '960x540', '--shot-view', '0,75,300,0,75,0,55', '--no-audio') + $more
  $r = Start-P $exe $tag $argv
  if (-not $r.proc.WaitForExit(120000)) { Stop-Process -Id $r.proc.Id -Force }
  $lum = @{}
  if (Test-Path $png) {
    $bm = [System.Drawing.Bitmap]::new($png)
    $boxes = @{ a = -1.35, 296; b = -0.9, 296; c = -0.45, 296; n = 0, 296; lit200 = 0.45, 296; lit20 = 0.9, 296
      z = -0.9, 208; m = -0.45, 208; one = 0, 208; two = 0.45, 208 }
    foreach ($name in $boxes.Keys) {
      $x = [int](480 + $boxes[$name][0] * 173.3); $y = $boxes[$name][1]; $sum = 0.0
      foreach ($i in -4..4) { foreach ($j in -4..4) { $p = $bm.GetPixel($x + $i, $y + $j); $sum += 0.2126 * $p.R + 0.7152 * $p.G + 0.0722 * $p.B } }
      $lum[$name] = [Math]::Round($sum / 81, 1)
    }
    $bm.Dispose()
  }
  Write-Host "  $tag $(($lum.Keys | Sort-Object | ForEach-Object { "$_=$($lum[$_])" }) -join ' ')"
  [pscustomobject]@{ out = $r.out; lum = $lum }
}
function Test-Darker($p, $one, $other) { Check "$one ($($p.lum[$one])) is darker than $other ($($p.lum[$other]))" ($p.lum[$one] -lt $p.lum[$other] - 4) }
function Test-Same($p, $one, $other) { Check "$one ($($p.lum[$one])) is drawn as $other ($($p.lum[$other]))" ($p.lum.Count -and [Math]::Abs($p.lum[$one] - $p.lum[$other]) -le 2) }
# The glow lines of a run: the writes and the materials made, in all and after the first
function Get-Glow($p) {
  $lines = @(Select-String -Path $p.out -Pattern 'render: glow: (\d+) writes, (\d+) materials made' | ForEach-Object { [pscustomobject]@{ writes = [int]$_.Matches[0].Groups[1].Value; made = [int]$_.Matches[0].Groups[2].Value } })
  Write-Host "  glow lines: $(($lines | ForEach-Object { "$($_.writes)w/$($_.made)m" }) -join ' ')"
  $lines
}

try {
  $on = Get-Picture 'before' $world 60 @()
  Check 'the world has no problems' ([bool](Select-String -Path $on.out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  Test-Same $on 'a' 'lit200'; Test-Same $on 'b' 'lit200'; Test-Same $on 'c' 'lit200'; Test-Same $on 'one' 'lit200'
  Test-Same $on 'n' 'lit20'                              # the copy's setting is not yet on
  Test-Darker $on 'two' 'one'                            # two copies, two strengths
  Test-Darker $on 'm' 'z'                                # the paint glows over its colour

  $off = Get-Picture 'after' $world 400 @()              # the rule at 4 s has changed what the strengths read
  Test-Same $off 'a' 'lit20'; Test-Same $off 'b' 'lit20'; Test-Same $off 'c' 'lit20'; Test-Same $off 'one' 'lit20'
  Test-Same $off 'n' 'lit200'                            # the copy follows the setting
  Test-Same $off 'z' 'm'                                 # the glow is out and the part's own colour is as it was
  Test-Darker $off 'two' 'one'
  $glow = @(Get-Glow $off)
  Check 'materials are made only at the start' ($glow.Count -ge 2 -and @($glow | Select-Object -Skip 1 | Where-Object { $_.made -gt 0 }).Count -eq 0)
  Check 'nothing is written on a frame where no strength changed' ($glow.Count -le 3)
  # a, b and one change together, so one card material holds the three of them
  Check 'parts that change together share a material (5 strengths or fewer at once)' (($glow | Measure-Object made -Sum).Sum -le 4)

  # a strength that moves on every step: the card material is written in place, and nothing else is made or uploaded
  $fade = Get-Picture 'fade' ([IO.Path]::GetFullPath((Join-Path $here 'fixtures\glow-fade.ddd'))) 240 @()
  $glow = @(Get-Glow $fade)
  Check "a moving strength writes on most steps ($(@($glow | Where-Object { $_.writes -gt 0 }).Count) frames wrote)" (@($glow | Where-Object { $_.writes -gt 0 }).Count -ge 60)
  Check 'while it moves no material is made' (@($glow | Select-Object -Skip 1 | Where-Object { $_.made -gt 0 }).Count -eq 0)
  Check 'while it moves no mesh and no material is uploaded' ([bool](Select-String -Path $fade.out -Pattern 'bytes uploaded over 1 frames' -Quiet))

  # a shared world, joined by a visitor after the rule has run
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-P $srvExe 'server' @('--port', "$port", '--world', "`"$world`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.proc.HasExited -and -not ((Test-Path $server.out) -and (Select-String -Path $server.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  Start-Sleep -Seconds 6      # the rule has run before the visitor joins
  $late = Get-Picture 'late' $world 120 @('--join', "127.0.0.1:$port")
  Test-Same $late 'a' 'lit20'; Test-Same $late 'n' 'lit200'; Test-Same $late 'z' 'm'; Test-Darker $late 'two' 'one'
  Check "the visitor's part states match the server's" (-not (Select-String -Path $late.out -Pattern 'MISMATCH' -Quiet))
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  if (-not $KeepDir) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}
if ($failed) { Write-Output "glow formula test: $failed FAILED"; exit 1 }
Write-Output 'glow formula test: all passed'

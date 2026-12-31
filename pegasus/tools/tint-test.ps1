# Covers: pegasuscore/src/simactor.cone, pegasuscore/src/simrules.cone, pegasuscore/src/partsync.cone, pegasus/src/sceneparts.cone, pegasus/tools/fixtures/tint.ddd
# W739: a part's tint dims or brightens its colour and glow in the picture, and what is inside it takes it too. Pictures of
# fixtures\tint.ddd before and after its rule changes the field the tints read, then of a shared world, by a visitor who joins
# late, with one tint the server works out and one inside it that reads `me`. Headless. Build first (pegasus\build.ps1 and
# pegasusserver\build.ps1).
#   pwsh tools\tint-test.ps1 [-KeepDir <folder for the pictures>]
param([string]$KeepDir = '')
$here = Split-Path -Parent $PSCommandPath
. (Join-Path $here 'testenv.ps1')   # W408: the test window stays off the screen
Add-Type -AssemblyName System.Drawing
$exe = Join-Path $here '..\build\release\pegasus.exe'
$srvExe = Join-Path $here '..\..\pegasusserver\build\release\pegasus-server.exe'
foreach ($e in $exe, $srvExe) { if (-not (Test-Path -LiteralPath $e -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $([IO.Path]::GetFullPath($e)) (build it)"; exit 1 } }

$world = [IO.Path]::GetFullPath((Join-Path $here 'fixtures\tint.ddd'))
$tmp = if ($KeepDir) { $KeepDir } else { Join-Path $env:TEMP "tint-test-$PID" }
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
# The brightness of each box in a picture, by the box's name: the mean of 9 by 9 texels at the middle of its front face
function Get-Picture($tag, $file, $after, $more) {
  $png = Join-Path $tmp "$tag.png"
  $argv = @('--world', "`"$file`"", '--shot', "`"$png`"", '--shot-after', "$after", '--shot-size', '960x540', '--shot-view', '0,75,300,0,75,0,55', '--no-audio') + $more
  $r = Start-P $exe $tag $argv
  if (-not $r.proc.WaitForExit(120000)) { Stop-Process -Id $r.proc.Id -Force }
  $lum = @{}
  if (Test-Path $png) {
    $bm = [System.Drawing.Bitmap]::new($png)
    $boxes = @{ a = -1.35, 296; b = -0.9, 296; c = -0.45, 296; g = 0, 296; d = 0.45, 296; e = 0.9, 296; h = 1.35, 296
      outer = -0.9, 208; inner = -0.45, 208; quarter = 0, 208; half = 0.45, 208 }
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
function Test-Lamp($p, $want) { Check "the lamp inside is $want cd" ([bool](Select-String -Path $p.out -Pattern "render: light: .*1 lamps \(first $want\.000 cd\)" -Quiet)) }

try {
  $on = Get-Picture 'tinted' $world 60 @()
  Check 'the world has no problems' ([bool](Select-String -Path $on.out -Pattern ', 0 problems, 0 parts dropped' -Quiet))
  Test-Darker $on 'b' 'c'; Test-Darker $on 'c' 'a'       # glowing: 0.02, 0.2, none
  Test-Darker $on 'a' 'g'                                # glowing, 2
  Test-Darker $on 'e' 'd'; Test-Darker $on 'd' 'h'       # matte: 0.02, none, 2
  Test-Same $on 'inner' 'quarter'; Test-Same $on 'outer' 'half'; Test-Darker $on 'inner' 'outer'
  Test-Lamp $on 20

  $off = Get-Picture 'ruled' $world 400 @()              # the rule at 4 s has set f to 0: every tint 1
  foreach ($n in 'b', 'c', 'g') { Test-Same $off $n 'a' }
  foreach ($n in 'e', 'h', 'outer', 'inner', 'quarter', 'half') { Test-Same $off $n 'd' }
  Check "the rule changes the picture (b $($on.lum['b']) to $($off.lum['b']))" ($off.lum['b'] -gt $on.lum['b'] + 4)
  Test-Lamp $off 80

  # a shared world, the rule left out: `inner` reads `me`, the tint over it is the server's
  $shared = Join-Path $tmp 'shared.ddd'
  $text = (Get-Content -Raw $world) -replace '(?m)^\s*when now\(world\) > 4 \{ f = 0; \}\r?\n', ''
  $text = $text -replace "(part inner: [^\n]*tint: )if f > 0 \{ 0\.5 \} else \{ 1 \}", '$1if occupied(near, by: me) { 0.5 } else { 1 }'
  $text = $text -replace '(?m)^(\s*var f: number = 1;)', "`$1`n  zone near: sphere(radius: 2 m), at: (0, 1, 3);"
  Set-Content -LiteralPath $shared -Value $text
  $u = New-Object System.Net.Sockets.UdpClient 0; $port = $u.Client.LocalEndPoint.Port; $u.Close()
  $server = Start-P $srvExe 'server' @('--port', "$port", '--world', "`"$shared`"", '--loopback', '--dev-names')
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end -and -not $server.proc.HasExited -and -not ((Test-Path $server.out) -and (Select-String -Path $server.out -Pattern "Serving on UDP port $port" -Quiet))) { Start-Sleep -Milliseconds 150 }
  Start-Sleep -Seconds 3      # the tints are long written before the visitor joins
  $late = Get-Picture 'late' $shared 120 @('--join', "127.0.0.1:$port")
  Test-Darker $late 'b' 'c'; Test-Darker $late 'c' 'a'; Test-Darker $late 'e' 'd'; Test-Darker $late 'd' 'h'
  Test-Same $late 'outer' 'half'; Test-Same $late 'inner' 'quarter'
  Test-Lamp $late 20
  Check "the visitor's part states match the server's" (-not (Select-String -Path $late.out -Pattern 'MISMATCH' -Quiet))
}
finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  if (-not $KeepDir) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}
if ($failed) { Write-Output "tint test: $failed FAILED"; exit 1 }
Write-Output 'tint test: all passed'

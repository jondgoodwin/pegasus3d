# W564: two shots of tools\fixtures\around.ddd from two eyes that look the same way. The blue ball is placed
# around(camera, rotation: world): it must sit at the same pixels in both. The red ball is placed in the world: it must move.
# Usage: pwsh -NoProfile -File tools\around-shot.ps1 [-Exe <pegasus.exe>] [-OutDir <dir>]   (exit 0 = blue stays, red moves)
param([string]$Exe = '', [string]$OutDir = '')
. (Join-Path $PSScriptRoot 'testenv.ps1')      # (first: the window stays away, and the test's own person file)
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $Exe) { $Exe = Join-Path $root 'build\release\pegasus.exe' }
if (-not $OutDir) { $OutDir = Join-Path $root 'build\around' }
New-Item -ItemType Directory -Force $OutDir | Out-Null
Set-Location $root
# eye and point looked at, in centimetres, and the field of view: the two shots look along -z, from x = 0 and x = 150 cm
$views = @{ a = '0,150,0,0,150,-100,60'; b = '150,150,0,150,150,-100,60' }
# the first run is a first visit, which shows the controls card; it is taken again, so that only the eye differs between the two pictures
foreach ($n in 'a', 'a', 'b') {
  $p = Start-Process -FilePath $Exe -ArgumentList @('--world', 'tools/fixtures/around.ddd', '--shot', "`"$OutDir\around-$n.bmp`"", '--shot-view', $views[$n], '--no-audio') -NoNewWindow -PassThru -RedirectStandardOutput "$OutDir\around-$n.log"
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id; Write-Output "FAIL: pegasus shot $n timed out"; exit 1 }
  if ($p.ExitCode -ne 0) { Write-Output "FAIL: pegasus shot $n exited $($p.ExitCode)"; exit 1 }
}
# where each colour is, by the middle of its pixels: blue must keep its place, red must move by many pixels
$py = @'
import sys
from PIL import Image
def centre(path, test):
    im = Image.open(path).convert('RGB'); w, h = im.size; xs = []; ys = []
    for y in range(h):
        for x in range(w):
            r, g, b = im.getpixel((x, y))
            if test(r, g, b): xs.append(x); ys.append(y)
    return (sum(xs) / len(xs), sum(ys) / len(ys), len(xs)) if xs else None
blue = lambda r, g, b: b > r + 50 and b > g + 40     # (the picture is exposed dark: the balls are told by hue, not brightness)
red = lambda r, g, b: r > g + 50 and r > b + 40
ba, bb = centre(sys.argv[1], blue), centre(sys.argv[2], blue)
ra, rb = centre(sys.argv[1], red), centre(sys.argv[2], red)
print('blue', ba, bb, 'red', ra, rb)
ok = ba and bb and ra and rb and abs(ba[0] - bb[0]) < 2 and abs(ba[1] - bb[1]) < 2 and abs(ra[0] - rb[0]) > 20
sys.exit(0 if ok else 1)
'@
$r = python -c $py "$OutDir\around-a.bmp" "$OutDir\around-b.bmp"
$code = $LASTEXITCODE
Write-Output $r
if ($code -eq 0) { Write-Output 'PASS: the blue ball follows the eye, the red ball stays in the world'; exit 0 } else { Write-Output 'FAIL: blue moved, or red did not'; exit 1 }

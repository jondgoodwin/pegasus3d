# Covers: pegasus/worlds/surface-images.ddd, pegasus/worlds/surface-imagehost.ddd, pegasuscore/src/imagefile.cone, pegasuscore/src/loaderactor.cone, partbuild/src/surfacetools.cone, pegasus/src/renderactor.cone
# Covers: pegasus/tools/drive/w552-shots.drive, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# W552 (from W445's test): image files on surfaces. 1: surface-images.ddd shot: the toast names the missing and the oversized image,
# the good ones are not named, the textured floor is not flat, the boxes with the missing and the oversized image are a plain colour;
# with PEGASUS_MUTANT=image-ignored the floor comes out flat; an edited image shows when the world reloads. 2: a served world fetches its
# image from its own address, and another host's image that cannot be had (a name with no address) is named. 3: the images world opened again after another world says its problems
# again. Run (after pegasus\build.ps1):  pwsh -NoProfile -File pegasus\tools\w552-test.ps1   BMPs in pegasus\build\w552
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\w552'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
# a fresh mesh cache of its own, so a run neither reads old entries nor leaves any in the user's
$env:PEGASUS_MESH_CACHE = Join-Path $out 'cache'
Remove-Item -Recurse -Force $env:PEGASUS_MESH_CACHE -ErrorAction SilentlyContinue
function Check($name, $ok) { if ($ok) { Write-Output "ok: $name" } else { Write-Output "FAIL: $name"; $script:fail++ } }
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'person.txt'
Remove-Item (Join-Path $out 'surface-images.bmp') -ErrorAction SilentlyContinue
$log = Join-Path $out 'images.log'
$p = Start-Process $exe -ArgumentList @('--no-audio', '--world', 'worlds\surface-images.ddd', '--drive', (Join-Path $here 'drive\w552-shots.drive'), '--drive-log', $log, '--drive-dir', $out) -WorkingDirectory $pg `
  -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: the images run timed out'; $fail++ }
$text = Get-Content $log -Raw
Check 'the missing image is named, with why' ($text -match 'imageFile: textures/lost\.png: the file could not be fetched')
Check 'the oversized image is named, with why' ($text -match 'imageFile: textures/big\.png' -and $text -match 'over the limit')
Check 'no good image is named as a problem' (-not ($text -match 'thatch\.png:|stone\.png:|tile\.png:'))
# the floor region (bottom third of the shot): how much it varies; a floor of a plain colour is flat
$py = @'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('L'); w, h = im.size
# (right of the hint card a first visit shows at the lower left)
reg = im.crop((w * 42 // 100, h * 8 // 10, w - 100, h * 95 // 100)); rw, rh = reg.size; px = reg.tobytes()
tot = 0
for y in range(rh):
    row = px[y * rw:(y + 1) * rw]
    tot += sum(abs(row[i + 1] - row[i]) for i in range(rw - 1))
print(round(tot / (rh * (rw - 1)), 2))
'@
Set-Content (Join-Path $out 'spread.py') $py
$bmp = Join-Path $out 'surface-images.bmp'
$s1 = if (Test-Path $bmp) { [double](& python (Join-Path $out 'spread.py') $bmp) } else { -1.0 }
Write-Output "floor spread with images: $s1"
Check 'the textured floor varies' ($s1 -gt 1)
# the front faces of the two boxes, read from the first run's shot (the served run below writes over it): a plain colour, red and green
Set-Content (Join-Path $out 'boxes.py') @'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB'); w, h = im.size
for name, x0, x1 in (('missing', 0.16, 0.30), ('oversized', 0.67, 0.81)):
    reg = im.crop((int(w * x0), int(h * 0.46), int(w * x1), int(h * 0.57))); rw, rh = reg.size; px = reg.load()
    spread = sum(abs(sum(px[x + 1, y]) - sum(px[x, y])) / 3 for y in range(rh) for x in range(rw - 1)) / (rh * (rw - 1))
    r, g, b = [sum(px[x, y][c] for y in range(rh) for x in range(rw)) / (rw * rh) for c in range(3)]
    print(name, round(spread, 2), round(r), round(g), round(b))
'@
$boxes = @{}
if (Test-Path $bmp) { foreach ($l in (& python (Join-Path $out 'boxes.py') $bmp)) { $f = $l -split ' '; $boxes[$f[0]] = @([double]$f[1], [int]$f[2], [int]$f[3], [int]$f[4]) } }
foreach ($n in 'missing', 'oversized') {
  $v = $boxes[$n]; Write-Output "the $n image's box: spread $($v[0]), colour $($v[1]) $($v[2]) $($v[3])"
}
$m = $boxes['missing']; $o = $boxes['oversized']
Check 'the box with the missing image is a plain red' ($m -and $m[0] -lt 0.5 -and $m[1] -gt $m[2] + 40)
Check 'the box with the oversized image is a plain green' ($o -and $o[0] -lt 0.5 -and $o[2] -gt $o[1] + 40)
# the check's own proof: with no image's set sent the floor must come out flat
$ig = Join-Path $out 'ignored'
New-Item -ItemType Directory -Force $ig | Out-Null
Remove-Item (Join-Path $ig 'surface-images.bmp') -ErrorAction SilentlyContinue
$ilog = Join-Path $ig 'ignored.log'
$env:PEGASUS_MUTANT = 'image-ignored'
$p = Start-Process $exe -ArgumentList @('--no-audio', '--world', 'worlds\surface-images.ddd', '--drive', (Join-Path $here 'drive\w552-shots.drive'), '--drive-log', $ilog, '--drive-dir', $ig) -WorkingDirectory $pg `
  -RedirectStandardOutput $ilog -RedirectStandardError "$ilog.err" -PassThru -WindowStyle Hidden
Remove-Item Env:\PEGASUS_MUTANT
if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: the mutant run timed out'; $fail++ }
$ibmp = Join-Path $ig 'surface-images.bmp'
$s2 = if (Test-Path $ibmp) { [double](& python (Join-Path $out 'spread.py') $ibmp) } else { -1.0 }
Write-Output "floor spread with the mutant image-ignored: $s2"
Check 'the mutant image-ignored leaves the floor flat (so the shot check fails on it)' ($s2 -ge 0 -and $s2 -lt 0.3)
# an edited image shows on reload (W607): a copy of the world, whose floor image gets other bytes under the same name while it is open
$rl = Join-Path $out 'reload'
Remove-Item -Recurse -Force $rl -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force (Join-Path $rl 'textures') | Out-Null
Copy-Item (Join-Path $pg 'worlds\surface-images.ddd') $rl
Copy-Item (Join-Path $pg 'worlds\textures\*') (Join-Path $rl 'textures')
$rsteps = Join-Path $rl 'reload.drive'
Set-Content $rsteps @('wait-log loader: imageFile: textures/big.png', 'wait 2500', 'shot reload-1.bmp', "wait-log player: the world's file changed", 'wait 6000', 'shot reload-2.bmp')
$rlog = Join-Path $rl 'reload.log'
$p = Start-Process $exe -ArgumentList @('--no-audio', '--world', (Join-Path $rl 'surface-images.ddd'), '--drive', $rsteps, '--drive-log', $rlog, '--drive-dir', $rl) -WorkingDirectory $pg `
  -RedirectStandardOutput $rlog -RedirectStandardError "$rlog.err" -PassThru -WindowStyle Hidden
$first = Join-Path $rl 'reload-1.bmp'
for ($i = 0; $i -lt 1500 -and -not $p.HasExited -and -not (Test-Path $first); $i++) { Start-Sleep -Milliseconds 100 }
Start-Sleep -Milliseconds 500
& python -c "import sys; from PIL import Image; Image.new('RGB', (64, 64), (20, 40, 230)).save(sys.argv[1])" (Join-Path $rl 'textures\tile.png')
if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: the reload run timed out'; $fail++ }
# the floor's mean colour in the region the spread reads
Set-Content (Join-Path $out 'mean.py') @'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB'); w, h = im.size
reg = im.crop((w * 42 // 100, h * 8 // 10, w - 100, h * 95 // 100)); n = reg.size[0] * reg.size[1]
print(*[round(sum(reg.getchannel(c).tobytes()) / n) for c in range(3)])
'@
$second = Join-Path $rl 'reload-2.bmp'
$c1 = if (Test-Path $first) { [int[]]((& python (Join-Path $out 'mean.py') $first) -split ' ') }
$c2 = if (Test-Path $second) { [int[]]((& python (Join-Path $out 'mean.py') $second) -split ' ') }
Write-Output "floor colour before the image was edited: $c1; after the reload: $c2"
Check 'an edited image shows on reload (the floor turns blue)' ($c1 -and $c2 -and $c2[2] -gt $c2[0] + 60 -and $c1[2] -le $c1[0])
# 2: a served world
$certs = Join-Path $out 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$sOut = Join-Path $out 's.out'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), (Join-Path $pg 'worlds'), '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $sOut -RedirectStandardError (Join-Path $out 's.err') -PassThru -WindowStyle Hidden
try {
  $port = $null
  for ($i = 0; $i -lt 50 -and -not $port; $i++) { Start-Sleep -Milliseconds 200; if ((Get-Content $sOut -Raw -ErrorAction SilentlyContinue) -match ' on (\d{3,5})') { $port = $Matches[1] } }
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  $hlog = Join-Path $out 'host.log'
  $p = Start-Process $exe -ArgumentList @('--no-audio', '--world', "https://127.0.0.1:$port/surface-imagehost.ddd", '--drive', (Join-Path $here 'drive\w552-shots.drive'), '--drive-log', $hlog, '--drive-dir', $out) -WorkingDirectory $pg `
    -RedirectStandardOutput $hlog -RedirectStandardError "$hlog.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: served run timed out'; $fail++ }
  Start-Sleep -Milliseconds 500
  $served = (Get-Content $sOut, (Join-Path $out 's.err') -Raw -ErrorAction SilentlyContinue) -join "`n"
  Check 'the served world fetched its image from its own address' ($served -match 'textures/stone\.png')
  Check "another host's image that cannot be had is named, with why" ((Get-Content $hlog -Raw) -match 'imageFile: https://other\.example/x\.png: the file could not be fetched')
  # 3: the images world, another world through a typed doorway, then Back: the images world says its problems again
  $steps = Join-Path $out 'again.drive'
  Set-Content $steps @('wait-log loader: imageFile: textures/big.png', 'wait 1500', 'key ctrl-l', 'wait-log browser: portal opened', 'wait 400',
    "type https://127.0.0.1:$port/surface-imagehost.ddd", 'wait 300', 'key enter', 'wait-log player: a doorway opens to', 'wait-log shell: door up', 'wait 500',
    'key w down', 'wait-log player: through the doorway', 'key w up', 'wait 3000', 'shot again-1-second.bmp',
    'key lalt down', 'key left', 'key lalt up', 'wait 8000', 'shot again-2-back.bmp')
  $alog = Join-Path $out 'again.log'
  $p = Start-Process $exe -ArgumentList @('--no-audio', '--world', "https://127.0.0.1:$port/surface-images.ddd", '--drive', $steps, '--drive-log', $alog, '--drive-dir', $out) -WorkingDirectory $pg `
    -RedirectStandardOutput $alog -RedirectStandardError "$alog.err" -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: the there-and-back run timed out'; $fail++ }
  $again = Get-Content $alog -Raw
  Check 'there and back: every step of the drive ran' ($again -match 'drive: done' -and -not ($again -match 'drive: FAILED'))
  foreach ($n in 'textures/lost\.png', 'textures/big\.png') {
    $c = [regex]::Matches($again, "loader: imageFile: $n").Count
    Check "there and back: $n is said on each opening (said $c times)" ($c -eq 2)
  }
} finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
if ($fail -eq 0) { Write-Output 'w552-test: ok'; exit 0 } else { Write-Output "w552-test: $fail FAILED"; exit 1 }

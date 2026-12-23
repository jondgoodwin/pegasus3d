# Covers: pegasus/worlds/surface-images.ddd, pegasus/worlds/surface-imagehost.ddd
# W552 (from W445's test): image files on surfaces. 1: surface-images.ddd shot: the toast names the missing and the oversized image, the
# good ones are not named, the textured floor is not flat; 2: a served world fetches its image from its own address and another host's
# image is refused; 3: the images world opened again after another world says its problems again. Run (after pegasus\build.ps1):  pwsh -NoProfile -File pegasus\tools\w552-test.ps1   BMPs in pegasus\build\w552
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
reg = im.crop((100, h * 8 // 10, w - 100, h * 95 // 100)); rw, rh = reg.size; px = reg.tobytes()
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
  Check 'the other host was never asked (the server saw no request for it, the world says it refused it)' ((-not ($served -match 'other\.example')) -and ((Get-Content $hlog -Raw) -match 'other\.example/x\.png'))
  # 3: the images world, another world through a typed doorway, then Back: the images world says its problems again
  $steps = Join-Path $out 'again.drive'
  Set-Content $steps @('wait-log loader: imageFile: textures/big.png', 'wait 1500', 'key ctrl-l', 'wait-log browser: portal opened', 'wait 400',
    "type https://127.0.0.1:$port/surface-imagehost.ddd", 'wait 300', 'key enter', 'wait-log player: a doorway opens to', 'wait-log shell: door up', 'wait 500',
    'key w down', 'wait-log player: through the doorway', 'key w up', 'wait 3000', 'shot again-1-second.bmp',
    'click 20 16', 'wait-log shell: strip button 1', 'wait 8000', 'shot again-2-back.bmp')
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

# W429: the shots the W427 and W409 lanes left: the key hint over a world, the menu and the portal at 1.25, and the strip over an https world.
# Run from anywhere (after pegasus\build.ps1):  pwsh -NoProfile -File pegasus\tools\w429-shots.ps1 [-Scale 1.25] [-Big]    BMPs go to pegasus\build\w429
param([string]$Scale = '1.25', [switch]$Big)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$env:PEGASUS_UI_SCALE = $Scale
if ($Big) { $env:PEGASUS_DRIVE_BIG = '1' }
$exe = Join-Path $pg 'build\release\pegasus.exe'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl'
$out = Join-Path $pg 'build\w429'
New-Item -ItemType Directory -Force $out | Out-Null
$certs = Join-Path $out 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
# a fresh person file: the key hint shows on the first entry
$env:PEGASUS_BROWSER_FILE = Join-Path $out 'person.txt'
Remove-Item $env:PEGASUS_BROWSER_FILE -ErrorAction SilentlyContinue
$p = Start-Process $exe -ArgumentList @('--no-audio', '--world', 'tools\fixtures\first.ddd', '--drive', (Join-Path $here 'drive\w429-shots.drive'), '--drive-log', (Join-Path $out 'shots.log'), '--drive-dir', $out) -WorkingDirectory $pg `
  -RedirectStandardOutput (Join-Path $out 'shots.log') -RedirectStandardError (Join-Path $out 'shots.log.err') -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit(90000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: shots drive timed out' }
$sOut = Join-Path $out 's.out'
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), (Join-Path $pg 'tools\fixtures'), '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $sOut -RedirectStandardError (Join-Path $out 's.err') -PassThru -WindowStyle Hidden
try {
  $port = $null
  for ($i = 0; $i -lt 50 -and -not $port; $i++) { Start-Sleep -Milliseconds 200; if ((Get-Content $sOut -Raw -ErrorAction SilentlyContinue) -match ' on (\d{3,5})') { $port = $Matches[1] } }
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem'
  $p = Start-Process $exe -ArgumentList @('--no-audio', '--world', "https://127.0.0.1:$port/first.ddd", '--drive', (Join-Path $here 'drive\w429-https.drive'), '--drive-log', (Join-Path $out 'https.log'), '--drive-dir', $out) -WorkingDirectory $pg `
    -RedirectStandardOutput (Join-Path $out 'https.log') -RedirectStandardError (Join-Path $out 'https.log.err') -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(90000)) { Stop-Process -Id $p.Id -ErrorAction SilentlyContinue; Write-Output 'FAIL: https drive timed out' }
} finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
Get-ChildItem $out -Filter *.bmp | ForEach-Object { Write-Output $_.FullName }

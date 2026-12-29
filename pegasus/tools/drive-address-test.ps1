# Covers: pegasus/src/chrome.cone, pegasus/src/menuscreens.cone, webfetch/src/webfetch.cone, pegasuscore/src/worldfetch.cone, pegasus/src/theme.cone, pegasus/src/drive.cone, pegasus/src/playeractor.cone
# Covers: pegasus/tools/drive-lib.ps1, pegasus/tools/drive/showcase.drive, pegasus/tools/drive/home.drive, pegasus/tools/drive/typed-*.drive, pegasus/tools/drive/local-door*.drive, pegasus/tools/fixtures/first.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# W628: the menu's cards open their worlds wherever Pegasus was started (pegasus.exe), and a full path typed in the address field opens that world.
# The start folder is empty (no worlds in it); the web world is served by worldserve.py over https with a throwaway certificate.
# Run from the pegasus folder:  pwsh -NoProfile -File tools\drive-address-test.ps1 [-Mutants]
# -Mutants adds the run broken on purpose (portal-opens-local: a portal's 'to' is taken as written), which the test must see. A merge does
# not run it: whoever changes this test runs it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$out = Join-Path (Split-Path -Parent $PSScriptRoot) 'build\drive-address'
. (Join-Path $PSScriptRoot 'testenv.ps1')
. (Join-Path $PSScriptRoot 'drive-lib.ps1')

$showcase = "$here\drive\showcase.drive"
$homeScript = "$here\drive\home.drive"   # ($home is PowerShell's own)
$empty = Join-Path $out 'empty-start'
New-Item -ItemType Directory -Force $empty | Out-Null
$first = Join-Path $here 'fixtures\first.ddd'
function Door($log) { (Lines $log 'a doorway opens to') -join ',' }
$certs = Join-Path $out 'certs'
$null = & (Join-Path $here 'selfsigned.ps1') $certs
$sOut = Join-Path $out 'serve.out'
Remove-Item $sOut -ErrorAction SilentlyContinue
$there = Join-Path $out 'a world\there.ddd'     # a world on this computer, in a folder with a space in its name
New-Item -ItemType Directory -Force (Split-Path $there) | Out-Null
Copy-Item (Join-Path $here 'fixtures\portalb.ddd') $there -Force
$typed = $there -replace '\\', '/'
# the served folder: first.ddd, and portala.ddd with its door's 'to' naming that file on this computer
$webRoot = Join-Path $out 'webroot'
New-Item -ItemType Directory -Force $webRoot | Out-Null
Copy-Item (Join-Path $here 'fixtures\first*.ddd') $webRoot -Force
$portal = Get-Content (Join-Path $here 'fixtures\portala.ddd') -Raw
$portal.Replace('to: portalb', "to: `"$typed`"") | Set-Content (Join-Path $webRoot 'local-door.ddd')
$portal.Replace('to: portalb', "to: `"file:///$typed`"") | Set-Content (Join-Path $webRoot 'local-door-file.ddd')
$portal.Replace('to: portalb', "to: `"$there`"") | Set-Content (Join-Path $webRoot 'local-door-backslash.ddd')
$server = Start-Process python -ArgumentList @('-u', (Join-Path $here 'worldserve.py'), $webRoot, '--port', '0', '--tls', (Join-Path $certs 'cert.pem'), (Join-Path $certs 'key.pem')) `
  -RedirectStandardOutput $sOut -RedirectStandardError (Join-Path $out 'serve.err') -PassThru -NoNewWindow
try {
  $port = $null
  for ($i = 0; $i -lt 50 -and -not $port; $i++) { Start-Sleep -Milliseconds 200; if ((Get-Content $sOut -Raw -ErrorAction SilentlyContinue) -match ' on (\d{3,5})') { $port = $Matches[1] } }
  $trust = @{ PEGASUS_TEST_TRUST_CA = Join-Path $certs 'cert.pem' }
  $web = "https://127.0.0.1:$port/first.ddd"
  # A: a full path, in a folder with a space in its name, typed in the menu's address field; then Back
  $typedPath = Join-Path $out 'typed-path.drive'
  Set-Content $typedPath @('wait-log arrival: all parts drawn', 'wait 300', 'key esc', 'wait-log shell: menu open', 'wait 400', 'key ctrl-l', 'wait 500',
    "type $typed", 'wait 300', 'shot typed-path.bmp', 'key enter', 'wait-log player: the person inhabits zone 1', 'wait 2000',
    'key esc', 'wait 800', 'click 680 130', 'wait 600', 'click 352 198', 'wait 6000', 'shot typed-back.bmp')
  # a typed path that is not there says what a missing local world says
  $typedMissing = Join-Path $out 'typed-missing.drive'
  Set-Content $typedMissing @('wait-log arrival: all parts drawn', 'wait 300', 'key esc', 'wait-log shell: menu open', 'wait 400', 'key ctrl-l', 'wait 500',
    "type $($typed -replace 'there\.ddd', 'gone.ddd')", 'wait 300', 'key enter', 'wait-log cannot be opened', 'wait 1000')
  # a web world's own door to a file on this computer (it is there): the loader asks the web for it and opens no local file
  $localDoor = Join-Path $out 'local-door.drive'
  Set-Content $localDoor @('wait-log arrival: all parts drawn', 'wait 1500', 'key right down', 'wait 800', 'key right up', 'wait 500', 'key w down',
    'wait-log could not be fetched', 'key w up', 'wait 2000')
  $doors = 'local-door', 'local-door-file', 'local-door-backslash'     # the drive path with '/', the file:/// form, and with '\'
  $windows = @(
    @{ Name = 'showcase'; World = $first; Script = $showcase; Cwd = $empty }
    @{ Name = 'home'; World = $first; Script = $homeScript; Cwd = $empty }
    @{ Name = 'showcase-web'; World = $web; Script = $showcase; Cwd = $empty; Env = $trust }
    @{ Name = 'typed-path'; World = $web; Script = $typedPath; Cwd = $empty; Env = $trust }
    @{ Name = 'typed-missing'; World = $web; Script = $typedMissing; Cwd = $empty; Env = $trust }
  )
  foreach ($door in $doors) { $windows += @{ Name = $door; World = "https://127.0.0.1:$port/$door.ddd"; Script = $localDoor; Cwd = $empty; Env = $trust } }
  if ($Mutants) {
    # the mutant portal-opens-local: the loader is given the file on this computer, and the check below sees it
    $mutantSteps = Join-Path $out 'local-door-mutant.drive'
    Set-Content $mutantSteps @('wait-log arrival: all parts drawn', 'wait 1500', 'key right down', 'wait 800', 'key right up', 'wait 500', 'key w down', 'wait-log player: crossing to', 'wait 5000', 'key w up')
    $windows += @{ Name = 'local-door-mutant'; World = "https://127.0.0.1:$port/local-door.ddd"; Script = $mutantSteps; Cwd = $empty; Broken = $true; Env = $trust + @{ PEGASUS_MUTANT = 'portal-opens-local' } }
  }
  $r = Run-Script $windows

  foreach ($card in 'showcase', 'home') {
    $l = $r[$card].Log
    Check "${card} from an empty start folder: a doorway to the island, and through it" ((Door $l) -match 'opens to [A-Za-z]:.*island\.ddd' -and (Lines $l '^player: through the doorway').Count -ge 1)
  }
  $l = $r['showcase-web'].Log
  Check 'showcase from a web world: the doorway is to the island file on this computer, and through it' ((Door $l) -match 'opens to [A-Za-z]:.*island\.ddd' -and (Lines $l '^player: through the doorway').Count -ge 1)
  $l = $r['typed-path'].Log
  $went = Lines $l "browser's panel travels to"
  Check 'typed path: the person went to the local world and arrived' (($went -join ',') -match ([regex]::Escape($typed)) -and (Lines $l '^player: the person inhabits zone 1').Count -ge 1)
  Check 'typed path: Back returned to the web world' ($went.Count -eq 2 -and $went[-1] -match [regex]::Escape($web))
  Check 'typed path that is not there: it cannot be opened' ((Lines $r['typed-missing'].Log 'loader: .*gone\.ddd cannot be opened').Count -ge 1)
  foreach ($door in $doors) {
    $l = $r[$door].Log
    Check "${door}: a web world's door to a local file is fetched from the web, which fails" ((Lines $l 'https://127\.0\.0\.1:\d+/.*there\.ddd could not be fetched').Count -ge 1)
    # (the sim's own line names the door's 'to' as written; what matters is what the loader and the zone were given)
    $asked = @(Lines $l '^(player: zone|loader:|fetch:).*there\.ddd')
    Check "${door}: the file on this computer was not opened" ($asked.Count -ge 1 -and @($asked | Where-Object { $_ -notmatch 'https://127\.0\.0\.1' }).Count -eq 0 -and (Lines $l '^player: the person inhabits zone').Count -eq 0)
  }
  if ($Mutants) {
    Check 'local-door MUTANT portal-opens-local: the loader was given the local file, and the test sees it' (@(Lines $r['local-door-mutant'].Log '^(player: zone|loader:|fetch:).*there\.ddd' | Where-Object { $_ -notmatch 'https://' }).Count -ge 1)
  }
} finally {
  Stop-Process -Id $server.Id -ErrorAction SilentlyContinue
}
Finish-Test

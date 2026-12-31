# Covers: pegasus/src/pegasus.cone, pegasus/src/chrome.cone, pegasus/src/launch.cone, pegasus/src/renderactor.cone, pegasus/tools/testenv.ps1, pegasuscore/src/loaderactor.cone, pegasus/tools/fixtures/first.ddd, pegasus/tools/fixtures/portala.ddd, pegasus/tools/fixtures/home-list.txt, pegasus/worlds/island.ddd
# W717: `pegasus --home` opens the person's home world (the Home button's: their file's `home ADDRESS`, else the list of worlds'
# [Home]); --world wins over it; it works from a launch file; a home that cannot be opened is said on the screen. With neither flag
# Pegasus starts as before. Also: the Vulkan validation layer is off unless PEGASUS_VALIDATE (testenv.ps1 sets it).
# Every run is off screen or in an away window, silent, with its own person file. Usage: pwsh -NoProfile -File tools\home-start-test.ps1
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
. (Join-Path $here 'testenv.ps1')
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\home-start'
New-Item -ItemType Directory -Force $out | Out-Null
$testPerson = $env:PEGASUS_BROWSER_FILE
# the tests' own list of worlds: its [Home] is worlds/island.ddd
$env:PEGASUS_DIRECTORY = Join-Path $here 'fixtures\home-list.txt'
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Has($log, $pat) { [bool](Select-String -Path $log -Pattern $pat -Quiet) }
# One run: its own person file (the lines given; none: no file), its log, the exit code
function Start-Run($name, $person, $argv) {
  $log = Join-Path $out "$name.log"
  $file = Join-Path $out "$name-person.txt"
  Remove-Item $log, "$log.err", $file, (Join-Path $out "$name.bmp") -ErrorAction SilentlyContinue
  if ($person) { Set-Content $file $person }
  $env:PEGASUS_BROWSER_FILE = $file
  $p = Start-Process -NoNewWindow -FilePath $exe -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $null = $p.Handle
  $env:PEGASUS_BROWSER_FILE = $testPerson
  if (-not $p.WaitForExit(300000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $name" }
  $p.WaitForExit()
  [pscustomobject]@{ Log = $log; Code = $p.ExitCode }
}
function Shot-Args($name) { @('--no-audio', '--shot', "`"$(Join-Path $out "$name.bmp")`"", '--shot-size', '320x180') }
$first = 'home tools/fixtures/first.ddd'

$r = Start-Run 'home-line' @($first) (@('--home') + (Shot-Args 'home-line'))
Check '--home with a home line: opens that world' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: home is tools/fixtures/first\.ddd$'))
Check '--home with a home line: the run had the validation layer on (testenv.ps1)' (Has $r.Log '^render: Vulkan validation layer on')

$r = Start-Run 'home-none' @() (@('--home') + (Shot-Args 'home-none'))
Check '--home with no home line: opens the list''s home' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: home is .*worlds[\\/]island\.ddd$'))

# The list's home isn't there: the next world of the list is opened and the log says so. A list that gives no home: no world
$list = $env:PEGASUS_DIRECTORY
$env:PEGASUS_DIRECTORY = Join-Path $out 'gone-list.txt'
Set-Content $env:PEGASUS_DIRECTORY @('[Home] no-such/home.ddd', 'First | tools/fixtures/first.ddd | A test world')
$r = Start-Run 'list-gone' @() (@('--home') + (Shot-Args 'list-gone'))
Check 'the list''s home missing: the next world is opened' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: home is tools/fixtures/first\.ddd$'))
Check 'the list''s home missing: the log says so' (Has $r.Log '^chrome: the list''s home no-such/home\.ddd isn''t there: home is tools/fixtures/first\.ddd$')
$env:PEGASUS_DIRECTORY = Join-Path $out 'empty-list.txt'
Set-Content $env:PEGASUS_DIRECTORY '# no worlds'
$r = Start-Run 'list-empty' @() (@('--home') + (Shot-Args 'list-empty'))
Check 'no home anywhere: starts with no world, and says why' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: --home: no home is set') -and -not (Has $r.Log '^arrival: opened at'))
$env:PEGASUS_DIRECTORY = $list

$r = Start-Run 'home-world' @($first) (@('--home', '--world', 'tools\fixtures\portala.ddd') + (Shot-Args 'home-world'))
Check '--world with --home: a line says --world wins' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: --home and --world were both given: --world wins$'))
Check '--world with --home: the home is not asked for' (-not (Has $r.Log '^pegasus: home is'))

$launch = Join-Path $out 'home.launch'
Set-Content $launch @("log $out\launch-logs", "browser --home --no-audio --shot `"$(Join-Path $out 'launch.bmp')`" --shot-size 320x180")
$r = Start-Run 'launch' @($first) @('--launch', "`"$launch`"")
Check 'a launch file''s browser line: --home opens the home world' ($r.Code -eq 0 -and (Has $r.Log '^pegasus: home is tools/fixtures/first\.ddd$'))

$saved = $env:PEGASUS_VALIDATE
Remove-Item Env:PEGASUS_VALIDATE
$r = Start-Run 'plain' @($first) (Shot-Args 'plain')
$env:PEGASUS_VALIDATE = $saved
Check 'no --home, no --world: the built-in scene, as before' ($r.Code -eq 0 -and -not (Has $r.Log '^pegasus: home is') -and -not (Has $r.Log '^arrival: opened at'))
Check 'started plainly: the validation layer is off' (Has $r.Log '^render: Vulkan validation layer off')

# A home that cannot be opened: a window (away) says so, and no other world takes its place
$drive = Join-Path $out 'gone.drive'
Set-Content $drive @('wait-log player: notice: Could not open', 'wait 700', 'shot gone.bmp')
$r = Start-Run 'gone' @('home tools/fixtures/no-such-home.ddd') @('--home', '--no-audio', '--drive', "`"$drive`"", '--drive-log', "`"$(Join-Path $out 'gone.log')`"", '--drive-dir', "`"$out`"")
Check 'a home that cannot be opened: said on the screen' ((Has $r.Log 'drive: done') -and (Has $r.Log '^player: notice: Could not open tools/fixtures/no-such-home\.ddd'))

$drive = Join-Path $out 'folder.drive'
Set-Content $drive @('wait-log player: notice: Could not open', 'wait 100')
$r = Start-Run 'folder' @('home tools/fixtures') @('--home', '--no-audio', '--drive', "`"$drive`"", '--drive-log', "`"$(Join-Path $out 'folder.log')`"", '--drive-dir', "`"$out`"")
Check 'a home that is a folder: said on the screen' ((Has $r.Log 'drive: done') -and (Has $r.Log '^player: notice: Could not open tools/fixtures$'))

if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'

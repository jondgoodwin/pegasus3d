# Tests of tools\pick-checks.ps1, because a wrong pick fails silently (a change then merges unchecked). A small tree of its own in
# the temp folder, in this process. Run: pwsh -NoProfile -File tools\pick-checks-test.ps1   (exit 0 = every rule picks as it says)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'pick-checks.ps1')
$tree = Join-Path ([IO.Path]::GetTempPath()) "pick-checks-test-$PID"
function Add-File([string]$Path, [string]$Text = '') { $f = Join-Path $tree $Path; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; Set-Content -LiteralPath $f $Text }
Add-File 'pegasus/worlds/a.ddd' 'world a { textured(by: imageFile("textures/t.png")) }'
Add-File 'pegasus/worlds/b.ddd' 'world b { worldState(file: "b.state.ddd"); }'
Add-File 'pegasus/worlds/textures/t.png'
Add-File 'pegasus/worlds/directory.txt'
Add-File 'guidebrowser/worlds/g.ddd'
Add-File 'tools/mesh-hashes/g.txt'
Add-File 'pegasus/tools/a-test.ps1' "# Covers: pegasus/worlds/a.ddd`n& pegasus.exe tools\fixtures\f.ddd"
Add-File 'pegasus/tools/b-test.ps1' "& pegasus.exe; & pegasus-server.exe; helper.py"
Add-File 'pegasus/tools/x-live-test.ps1' 'f.ddd'
Add-File 'pegasus/tools/slow-test.ps1' "# Covers: pegasus/worlds/b.ddd`n# By hand: needs a person"
Add-File 'pegasus/tools/window-away-check.ps1'
Add-File 'pegasus/tools/helper.py'
Add-File 'pegasus/tools/alone.py'
Add-File 'pegasus/tools/fixtures/f.ddd'
Add-File 'accountservice/door-mail-test.ps1'

$script:bad = 0
# the picks as one line, empty parts left out
function Format-Picks($p) {
  @(if ($p.Whole) { 'whole' }
    foreach ($k in 'Worlds', 'Conformance', 'Tests', 'ByHand', 'Checks', 'Build') { if ($p.$k.Count) { "$k=$(@($p.$k | ForEach-Object { ($_ -split '/')[-1] }) -join ',')" } }) -join ' '
}
function Check([string]$Name, [string[]]$Changed, [string]$Want) {
  $got = Format-Picks (Get-CheckPicks $Changed $tree)
  if ($got -ceq $Want) { "ok    $Name" } else { "FAIL  ${Name}: picked '$got', expected '$Want'"; $script:bad++ }
}
$all = 'Checks=pegasus,server Build=accountservice,pegasus,server'
Check 'no change picks nothing' @() ''
Check 'documents pick nothing' @('README.md', 'pegasus/doc/x.txt', 'examples/old.acn', 'LICENSE') ''
Check 'a world with a test' @('pegasus\worlds\a.ddd') 'Worlds=a Tests=a-test.ps1 Build=pegasus'
Check 'a state file opens its world; its test is by hand' @('pegasus/worlds/b.state.ddd', 'pegasus/worlds/b.ddd') 'Worlds=b ByHand=slow-test.ps1 Build=pegasus'
Check 'a texture opens the worlds that name it' @('pegasus/worlds/textures/t.png') 'Worlds=a Tests=a-test.ps1 Build=pegasus'
Check 'a deleted texture too' @('pegasus/worlds/textures/gone.png', 'pegasus/worlds/textures/t.png') "whole Worlds=a Tests=a-test.ps1 $all"
Check 'a world-folder file no world names' @('pegasus/worlds/directory.txt') "whole $all"
Check 'a guide world' @('guidebrowser/worlds/g.ddd') 'Conformance=g Build=guide,pegasus'
Check 'a guide world with its saved shapes' @('guidebrowser/worlds/g.ddd', 'tools/mesh-hashes/g.txt') 'Conformance=g Build=guide,pegasus'
Check 'a test script runs itself' @('pegasus/tools/b-test.ps1') 'Tests=b-test.ps1,window-away-check.ps1 Build=pegasus,server'
Check 'a helper: the tests that name it' @('pegasus/tools/helper.py') 'Tests=b-test.ps1,window-away-check.ps1 Build=pegasus,server'
Check 'a helper no test names' @('pegasus/tools/alone.py') 'Tests=window-away-check.ps1'
Check 'a fixture, with a live test by hand' @('pegasus/tools/fixtures/f.ddd') 'Tests=a-test.ps1,window-away-check.ps1 ByHand=x-live-test.ps1 Build=pegasus'
Check 'an unknown path' @('pegasus/new-thing.txt') "whole $all"
$acct = 'approved-live-test.ps1,device-live-test.ps1,register-live-test.ps1'
Check 'pegasus source' @('pegasus/src/pegasus.cone') 'Checks=pegasus Build=pegasus'
Check 'its data, fonts and build files too' @('pegasus/data/x.map', 'pegasus/fonts/f.ttf', 'pegasus/congo.toml', 'pegasus/build.ps1') 'Checks=pegasus Build=pegasus'
Check 'server source' @('pegasusserver/src/s.cone') 'Checks=server Build=server'
Check 'account service source' @('accountservice/src/a.cone') "Tests=$acct Build=accountservice"
Check 'an account test runs itself' @('accountservice/door-mail-test.ps1') 'Tests=door-mail-test.ps1 Build=accountservice'
Check 'its fake relay' @('accountservice/tools/fake-smtp.py') 'Tests=door-mail-test.ps1 Build=accountservice'
Check 'guide browser source' @('guidebrowser/src/g.cone') 'Tests=checkhashes.py Build=guide'
Check 'a guide shim' @('guidebrowser/shim/deskshim.c') 'Tests=checkhashes.py Build=guide'
Check 'island browser source' @('browser/src/b.cone') 'Checks=browser Build=browser'
Check 'the picker itself' @('tools/pick-checks.ps1') "whole Tests=pick-checks-test.ps1 $all"
Check 'testenv is machinery' @('pegasus/tools/testenv.ps1') "whole Tests=window-away-check.ps1 $all"
Check 'a mixed change: nothing lowers the whole check' @('README.md', 'conescript/src/x.cone', 'pegasus/worlds/a.ddd', 'guidebrowser/worlds/g.ddd') "whole Worlds=a Conformance=g Tests=a-test.ps1 Checks=pegasus,server Build=accountservice,guide,pegasus,server"
Remove-Item -LiteralPath $tree -Recurse -Force
if ($script:bad) { "pick-checks-test: $($script:bad) FAILED"; exit 1 }
'pick-checks-test: ok'
exit 0
